#!/usr/bin/env python3
"""Check, build and sign the game fixes. The checks are PSPURP's own (pspurp/core/fix_pack.py), so what passes here passes there.

  fixes.py check [--project <pack id> <recovered project>]   all packs; with --project also try the steps on a copy of it
  fixes.py line <file> <number> [count]                      the hash an "edit" names a line by
  fixes.py build                                             dist/*.zip and index.json (after check)
  fixes.py keygen <file>                                     a new signing key; refused inside a git repo
  fixes.py sign <key id> <key file>                          index.json -> index.signed

PSPURP's checkout: --pspurp <dir>, $PSPURP, or ../pspurp. Needs Python 3.10+; keygen and sign also pycryptodomex.
"""
import argparse
import base64
import datetime
import hashlib
import io
import json
import os
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NOTES = ("README.md", "NOTES.md")          # for people: may lie in a pack's folder, stay out of the zip
INDEX_KEYS = ("id", "version", "format", "engine", "game", "game_version", "does", "needed", "files", "names")


def pspurp(path):
    for p in (path, os.environ.get("PSPURP"), ROOT.parent / "pspurp"):
        if p and (Path(p) / "pspurp" / "core" / "fix_pack.py").is_file():
            sys.path.insert(0, str(Path(p).resolve()))
            from pspurp.core import fix_pack, game_fixes
            return fix_pack, game_fixes
    sys.exit("No PSPURP checkout with game fixes found: give it with --pspurp <dir>.")


def pack_files(d):
    """{name in the zip: bytes} of a pack's folder."""
    out = {}
    for p in sorted(d.rglob("*")):
        if p.is_symlink():
            sys.exit(f"{p}: links aren't allowed")
        if p.is_file() and p.relative_to(d).as_posix() not in NOTES:
            out[p.relative_to(d).as_posix()] = p.read_bytes()
    return out


def zipped(files):
    """The same files always make the same zip."""
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for n in sorted(files):
            i = zipfile.ZipInfo(n, (2026, 1, 1, 0, 0, 0))
            i.compress_type, i.external_attr, i.create_system = zipfile.ZIP_DEFLATED, 0o100644 << 16, 3
            z.writestr(i, files[n])
    return b.getvalue()


def all_packs(fp):
    """[(folder, zip, pack)], every one checked; leaves the program with the list of what is wrong."""
    out, bad, known = [], [], {}
    for d in sorted(p for p in (ROOT / "packs").iterdir() if p.is_dir()):
        try:
            data = zipped(pack_files(d))
            pack = fp.read(data)
        except fp.PackError as e:
            bad.append(f"{d.name}: {e}")
            continue
        if pack.head["id"] != d.name:
            bad.append(f"{d.name}: its id is {pack.head['id']}, the folder must have the same name")
        for f in pack.head["files"]:
            if f["sha256"] in known:
                bad.append(f"{d.name}: {f['name']} is also a file of {known[f['sha256']]}")
            known[f["sha256"]] = d.name
        out.append((d, data, pack))
    if bad:
        sys.exit("\n".join(bad))
    return out


def check(fp, a):
    packs = all_packs(fp)
    for d, data, pack in packs:
        print(f"{d.name} {pack.head['version']}: ok, {len(pack.project)} steps, {len(data)} bytes")
    if a.project:
        pack = next((p for d, _, p in packs if d.name == a.project[0]), None)
        if pack is None:
            sys.exit(f"no pack {a.project[0]}")
        with tempfile.TemporaryDirectory() as t:
            work = Path(t) / "project"
            shutil.copytree(a.project[1], work)
            try:
                pack.apply_project(work)
            except fp.PackError as e:
                sys.exit(f"{a.project[0]}: {e}")
        print(f"{a.project[0]}: every step fits this project")


def old_index():
    try:
        return json.loads((ROOT / "index.json").read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {"serial": 0, "packs": []}


def build(fp, _a):
    old = old_index()
    before = {(p["id"], p["version"]): p["sha256"] for p in old["packs"]}
    (ROOT / "dist").mkdir(exist_ok=True)
    entries, bad = [], []
    for d, data, pack in all_packs(fp):
        h, sha = pack.head, hashlib.sha256(data).hexdigest()
        if before.get((h["id"], h["version"]), sha) != sha:
            bad.append(f"{d.name}: changed since version {h['version']} was built: raise \"version\" in its pack.json")
        url = f"dist/{h['id']}-{h['version']}.zip"
        entries.append(({**{k: h[k] for k in INDEX_KEYS}, "url": url, "size": len(data), "sha256": sha}, data))
    if bad:
        sys.exit("\n".join(bad))
    for e, data in entries:
        (ROOT / e["url"]).write_bytes(data)
    if [e for e, _ in entries] == old["packs"]:
        print(f"nothing changed: index {old['serial']} stays")
        return
    index = {"format": 1, "serial": old["serial"] + 1, "made": datetime.date.today().isoformat(), "packs": [e for e, _ in entries]}
    (ROOT / "index.json").write_text(json.dumps(index, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"index {index['serial']}: {len(entries)} packs. Now sign it.")


def keygen(path):
    from Cryptodome.PublicKey import ECC
    p = Path(path).expanduser().absolute()
    if any((q / ".git").exists() for q in p.resolve().parents):
        sys.exit("That is inside a git repo. Keep the key somewhere else.")
    key = ECC.generate(curve="ed25519")
    fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(key.seed.hex() + "\n")
    print(key.public_key().export_key(format="raw").hex())


def sign(fp, gf, key_id, path):
    from Cryptodome.Signature import eddsa
    key = eddsa.import_private_key(bytes.fromhex(Path(path).expanduser().read_text().strip()))
    body = (ROOT / "index.json").read_bytes()
    for e in gf.parse_index(body).packs:
        if hashlib.sha256((ROOT / e["url"]).read_bytes()).hexdigest() != e["sha256"]:
            sys.exit(f"{e['url']} isn't the file in the index: build again")
    if len(gf.parse_index(body).packs) != len(json.loads(body)["packs"]):
        sys.exit("PSPURP doesn't accept every pack in index.json")
    sig = base64.b64encode(eddsa.new(key, "rfc8032").sign(gf.SIGNED + body)).decode()
    blob = f"pspurp-fixes 1 {key_id} {sig}\n".encode() + body
    gf.verify(blob, {key_id: key.public_key().export_key(format="raw").hex()})
    (ROOT / "index.signed").write_bytes(blob)
    print(f"index.signed: {key_id}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pspurp")
    sub = ap.add_subparsers(dest="do", required=True)
    c = sub.add_parser("check")
    c.add_argument("--project", nargs=2, metavar=("ID", "DIR"))
    sub.add_parser("build")
    ln = sub.add_parser("line")
    ln.add_argument("file")
    ln.add_argument("number", type=int)
    ln.add_argument("count", type=int, nargs="?", default=1)
    k = sub.add_parser("keygen")
    k.add_argument("file")
    s = sub.add_parser("sign")
    s.add_argument("key_id")
    s.add_argument("file")
    a = ap.parse_args()
    if a.do == "line":
        lines = [x.rstrip("\r") for x in Path(a.file).read_text(encoding="utf-8").split("\n")]
        part = "\n".join(lines[a.number - 1:a.number - 1 + a.count])
        print(part, file=sys.stderr)
        print(hashlib.sha256(part.encode("utf-8")).hexdigest())
    elif a.do == "keygen":
        keygen(a.file)
    else:
        fp, gf = pspurp(a.pspurp)
        check(fp, a) if a.do == "check" else build(fp, a) if a.do == "build" else sign(fp, gf, a.key_id, a.file)


if __name__ == "__main__":
    main()
