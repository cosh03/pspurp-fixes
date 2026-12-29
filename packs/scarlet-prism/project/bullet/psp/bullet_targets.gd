class_name BulletTargets extends RefCounted
# The shapes bullets are tested against in this tick, sorted into 32 px cells, so that a bullet only
# looks at the ones near it. Rebuilt every tick without making new objects.

const CELLS: int = 32
const CELL_SCALE: float = 1.0 / 32.0
const ORIGIN: float = 400.0   # cell 0 starts at -400 px; the bullets' field is -225 .. 495
const BIG: float = 96.0       # larger shapes (the railgun's beam) are tested by every bullet

var head: Array[int] = []        # cell -> first link, -1 = none
var link_next: Array[int] = []
var link_target: Array[int] = []
var links: int = 0
var used_cells: Array[int] = []
var used: int = 0

var targets: Array[BulletTarget] = []
var count: int = 0
var big: Array[BulletTarget] = []
var shape_nodes: Dictionary = {}   # area -> its shape nodes

func _init() -> void:
	for i in CELLS * CELLS:
		head.append(-1)

func clear() -> void:
	for i in used:
		head[used_cells[i]] = -1
	used = 0
	links = 0
	count = 0
	if not big.is_empty():
		big.clear()

func nodes_of(area: Area2D) -> Array:
	if shape_nodes.has(area):
		return shape_nodes[area]
	if shape_nodes.size() > 256:   # areas that were freed since
		shape_nodes.clear()
	var found: Array = []
	for child in area.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			found.append(child)
	shape_nodes[area] = found
	return found

# bullet_radius: the largest one that will be tested
func add(area: Area2D, bullet_radius: float) -> void:
	for node in nodes_of(area):
		if node.disabled:
			continue
		if count >= targets.size():
			targets.append(BulletTarget.new())
		var target: BulletTarget = targets[count]
		if node is CollisionPolygon2D:
			target.read_polygon(node.polygon, node.global_transform)
		else:
			target.read_shape(node.shape, node.global_transform)
		target.area = area
		insert(target, bullet_radius)

func insert(target: BulletTarget, bullet_radius: float) -> void:
	var index: int = count
	count += 1
	if target.reach > BIG:
		big.append(target)
		return
	var far: float = target.reach + bullet_radius
	var x0: int = clampi(int((target.cx - far + ORIGIN) * CELL_SCALE), 0, CELLS - 1)
	var x1: int = clampi(int((target.cx + far + ORIGIN) * CELL_SCALE), 0, CELLS - 1)
	var y0: int = clampi(int((target.cy - far + ORIGIN) * CELL_SCALE), 0, CELLS - 1)
	var y1: int = clampi(int((target.cy + far + ORIGIN) * CELL_SCALE), 0, CELLS - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var cell: int = y * CELLS + x
			if head[cell] < 0:
				if used >= used_cells.size():
					used_cells.append(cell)
				else:
					used_cells[used] = cell
				used += 1
			if links >= link_next.size():
				link_next.append(head[cell])
				link_target.append(index)
			else:
				link_next[links] = head[cell]
				link_target[links] = index
			head[cell] = links
			links += 1
