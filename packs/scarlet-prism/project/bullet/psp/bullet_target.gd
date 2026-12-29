class_name BulletTarget extends RefCounted
# One collision shape a bullet can hit, as numbers: a box (half size hx, hy) rounded by r, or a polygon.
# A circle is a box of size 0, a capsule a box of width 0.

var area: Area2D = null
var cx: float = 0.0
var cy: float = 0.0
var ax: float = 1.0
var ay: float = 0.0
var hx: float = 0.0
var hy: float = 0.0
var r: float = 0.0
var reach: float = 0.0
var points: PackedVector2Array = PackedVector2Array()

func read_shape(shape: Shape2D, xf: Transform2D) -> void:
	var sx: float = xf.x.length()
	var sy: float = xf.y.length()
	cx = xf.origin.x
	cy = xf.origin.y
	ax = xf.x.x / sx if sx > 0.0 else 1.0
	ay = xf.x.y / sx if sx > 0.0 else 0.0
	hx = 0.0
	hy = 0.0
	r = 0.0
	if not points.is_empty():
		points = PackedVector2Array()
	if shape is CircleShape2D:
		r = shape.radius * sx
	elif shape is CapsuleShape2D:
		r = shape.radius * sx
		hy = maxf(shape.height * 0.5 - shape.radius, 0.0) * sy
	elif shape is RectangleShape2D:
		hx = shape.size.x * 0.5 * sx
		hy = shape.size.y * 0.5 * sy
	reach = r + sqrt(hx * hx + hy * hy)

func read_polygon(polygon: PackedVector2Array, xf: Transform2D) -> void:
	cx = xf.origin.x
	cy = xf.origin.y
	reach = 0.0
	points = PackedVector2Array()
	for corner in polygon:   # (the player has no Transform2D * PackedVector2Array)
		var p: Vector2 = xf * corner
		points.append(p)
		reach = maxf(reach, Vector2(p.x - cx, p.y - cy).length())

func touches(x: float, y: float, radius: float) -> bool:
	var dx: float = x - cx
	var dy: float = y - cy
	var far: float = reach + radius
	if dx * dx + dy * dy > far * far:
		return false
	if not points.is_empty():
		return touches_polygon(x, y, radius)
	if hx == 0.0 and hy == 0.0:
		return true
	var lx: float = absf(dx * ax + dy * ay) - hx
	var ly: float = absf(dy * ax - dx * ay) - hy
	if lx < 0.0:
		lx = 0.0
	if ly < 0.0:
		ly = 0.0
	var near: float = r + radius
	return lx * lx + ly * ly <= near * near

func touches_polygon(x: float, y: float, radius: float) -> bool:
	var inside: bool = false
	var n: int = points.size()
	var a: Vector2 = points[n - 1]
	for i in n:
		var b: Vector2 = points[i]
		if (a.y > y) != (b.y > y) and x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		var ex: float = b.x - a.x
		var ey: float = b.y - a.y
		var len_sq: float = ex * ex + ey * ey
		var t: float = 0.0
		if len_sq > 0.0:
			t = clampf(((x - a.x) * ex + (y - a.y) * ey) / len_sq, 0.0, 1.0)
		var qx: float = a.x + ex * t - x
		var qy: float = a.y + ey * t - y
		if qx * qx + qy * qy <= radius * radius:
			return true
		a = b
	return inside
