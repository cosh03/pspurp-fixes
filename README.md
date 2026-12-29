# Game fixes for PSPURP

Small changes that single games need to run on a PSP with [PSPURP](https://github.com/cosh03/pspurp). PSPURP reads the
list here, and when you add a game that has a fix here, it applies the fix by itself. The game's page says so and has a
switch to leave it out.

What is in here is data: changes to a game you have, never the game. You need your own copy.

## Games with a fix

| Fix | Game | Version | What it does |
|---|---|---|---|
| `scarlet-prism` | SCARLET PRISM by TheJohnyFeeD ([itch.io](https://thejohnyfeed.itch.io/scarlet-prism)) | 1.2 (Linux) | the bullets rebuilt for the PSP, aiming with the buttons, no online scoreboard |
| `hotline-miami` | Hotline Miami (Steam, Windows) | HotlineMiami_Original.exe | controls and button names for the PSP. Needs PSPURP 0.7 or newer |

## Make a fix

A fix is stored as a pack: one folder under `packs/`.

1. Get a PSPURP checkout next to this folder (`../pspurp`) and Python 3.10 or newer.
2. Make `packs/<id>/pack.json`. All keys and steps are in PSPURP's `docs/GAME-FIXES.md`; the packs here are examples.
   `files` names the original file by size and SHA-256, so the pack is only used for exactly that version.
3. For Godot games, get the project PSPURP works on: recover the original with
   [GDRE Tools](https://github.com/GDRETools/gdsdecomp) 2.7.4 (`gdre_tools --headless --recover=Game.pck --output=project`).
4. An edit names its line by a hash: `tools/fixes.py line project/player.gd 12`.
5. `tools/fixes.py check --project <id> project` tries all steps on a copy.
6. Convert the game with PSPURP and play it on a PSP. Then open a pull request.

Rules
- Do not put the game's code, pictures, sounds or texts into a pack. Name lines by hash, write replacements yourself.
  Short button hints ("Press the right trigger") may be quoted as far as needed to name the PSP's button instead.
- Only what this one game needs. A missing feature of the player belongs into PSPURP, where every game gets it.
- No C#, no libraries, no programs. `check` refuses them, PSPURP does too.
- `does` is what players read: one short sentence. Raise `version` with every change.

## Release (maintainer)

`tools/fixes.py check`, `build`, then `sign <key id> <key file>`, commit `dist/`, `index.json` and `index.signed` together.
PSPURP trusts only an index signed with a key it ships, and never goes back to a lower `serial`. The private key stays
outside every repo.

## Licence

The fixes and tools are free software under the GNU GPL, version 3 or later, like PSPURP (`LICENSE`). The games, their
names and everything in them belong to their authors; this project isn't connected with them. An author who doesn't want
a fix for their game here can open an issue, and it is removed.
