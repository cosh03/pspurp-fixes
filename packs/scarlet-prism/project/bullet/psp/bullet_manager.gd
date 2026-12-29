class_name BulletManager extends Node
# Owns every bullet: hands them out, moves them, tests their hits and takes them back.
# _physics_process is the hot loop: numbers in locals, no new objects for a bullet that flies straight,
# homes on the player or slows down (the game's behaviour scripts do the same sums with vectors).

const POOL_SIZE: int = 256
const FX_COUNT: int = 32
const FX_TIME: float = 0.16
const LARGEST_ENEMY_BULLET: float = 8.0
const LARGEST_PLAYER_BULLET: float = 18.0

@export var bullet_parent: Node2D = null
@export var enemy_bullet_skins: Dictionary = {}
@export var bullet_flash_gradient: Gradient = null
@export var muzzle_flash_texture: Texture2D = null
@export var board: Node2D = null

var game: Game = null
var pool: Array[Bullet] = []
var active: Array[Bullet] = []
var active_count: int = 0
var enemy_side: int = 0    # active bullets of the enemies
var player_side: int = 0

var breakers: BulletTargets = BulletTargets.new()
var enemies: BulletTargets = BulletTargets.new()

var watched_enemies: Dictionary = {}
var watched_behaviours: Dictionary = {}
var delete_requested: bool = false

var fx_sprites: Array[Sprite2D] = []
var fx_left: Array[float] = []
var fx_scale: Array[Vector2] = []
var fx_next: int = 0
var fx_running: int = 0
var last_flash: Vector2 = Vector2.INF
var last_flash_tick: int = -1
var tick: int = 0

func set_game_instance(new_game: Game) -> void:
	game = new_game

func get_game_instance() -> Game:
	return game

func init_pool() -> void:
	for i in POOL_SIZE:
		pool.append(instance_bullet())
	for i in FX_COUNT:
		var node: Sprite2D = Sprite2D.new()
		node.hide()
		bullet_parent.add_child(node)
		fx_sprites.append(node)
		fx_left.append(0.0)
		fx_scale.append(Vector2.ONE)

func instance_bullet() -> Bullet:
	var bullet: Bullet = Bullet.new()
	bullet.sprite = bullet
	bullet.manager = self
	bullet.hide()
	bullet_parent.add_child(bullet)
	return bullet

func get_bullet() -> Bullet:
	var bullet: Bullet = pool.pop_back() if not pool.is_empty() else instance_bullet()
	bullet.is_active = true
	active.append(bullet)
	active_count += 1
	return bullet

func get_bullet_skin(type: int) -> BulletSkin:
	return enemy_bullet_skins.get(type)

func get_active_bullets_count() -> int:
	return active_count

func on_configured(bullet: Bullet) -> void:
	if bullet.affiliation == Affiliation.Mode.ENEMY:
		enemy_side += 1
	elif bullet.affiliation == Affiliation.Mode.PLAYER:
		player_side += 1

	var enemy: Enemy = bullet.bullet_cancel_enemy_ref
	if enemy != null and not watched_enemies.has(enemy):
		watched_enemies[enemy] = true
		enemy.on_bullet_cancel.connect(on_bullet_cancel)

	var behaviour: BulletBehaviour = bullet.behaviour
	if behaviour == null or behaviour == BulletBehaviour.default_behaviour:
		bullet.move_kind = Bullet.Move.STRAIGHT
	elif behaviour is HomingBehaviour and bullet.affiliation == Affiliation.Mode.ENEMY:
		bullet.move_kind = Bullet.Move.HOMING
	elif behaviour is DampingBullet:
		bullet.move_kind = Bullet.Move.DAMPING
	else:
		bullet.move_kind = Bullet.Move.SCRIPT
		if not behaviour.request_deletion.is_connected(on_request_deletion):
			behaviour.request_deletion.connect(on_request_deletion)

func on_fired(bullet: Bullet) -> void:
	if bullet.skin.show_muzzle_flash:
		# a volley fires many bullets from one point: one flash is enough
		if last_flash_tick != tick or last_flash != bullet.position:
			last_flash_tick = tick
			last_flash = bullet.position
			show_fx(muzzle_flash_texture, bullet.position, Vector2.ONE)

func on_request_deletion() -> void:
	delete_requested = true

# An enemy died: its bullets go. Killed by a special weapon, each becomes a score item.
func on_bullet_cancel(enemy: Enemy, special_weapon: bool) -> void:
	for bullet in active:
		if bullet.is_active and bullet.bullet_cancel_enemy_ref == enemy:
			if special_weapon:
				bullet.velocity = Vector2(bullet.vx, bullet.vy)
				game.scoring.reward_bullet_cancel(bullet)
			destroy(bullet, true)

# The bullet stops now; the loop puts it back into the pool the next time it comes by.
func destroy(bullet: Bullet, with_fx: bool) -> void:
	if not bullet.is_active:
		return
	bullet.is_active = false
	active_count -= 1
	if bullet.affiliation == Affiliation.Mode.ENEMY:
		enemy_side -= 1
	elif bullet.affiliation == Affiliation.Mode.PLAYER:
		player_side -= 1
	bullet.hide()
	bullet.stop()
	if with_fx and bullet.skin.break_texture != null:
		show_fx(bullet.skin.break_texture.get_frame_texture("default", 0), bullet.position, bullet.skin.break_scale)

func recycle(bullet: Bullet) -> void:
	if bullet.fx_kind != Bullet.Fx.NONE:
		bullet.clear_fx()
	bullet.behaviour = null
	bullet.bullet_cancel_enemy_ref = null
	pool.append(bullet)

func show_fx(texture: Texture2D, pos: Vector2, size: Vector2) -> void:
	if texture == null or fx_sprites.is_empty():
		return
	var i: int = fx_next
	fx_next = (i + 1) % FX_COUNT
	var node: Sprite2D = fx_sprites[i]
	if fx_left[i] <= 0.0:
		fx_running += 1
	fx_left[i] = FX_TIME
	fx_scale[i] = size
	node.texture = texture
	node.position = pos
	node.scale = size
	node.modulate = Color.WHITE
	node.show()

func update_fx(delta: float) -> void:
	for i in FX_COUNT:
		var left: float = fx_left[i]
		if left > 0.0:
			left -= delta
			fx_left[i] = left
			var node: Sprite2D = fx_sprites[i]
			if left <= 0.0:
				fx_running -= 1
				node.hide()
			else:
				var part: float = left / FX_TIME
				node.scale = fx_scale[i] * part
				if bullet_flash_gradient != null:
					node.modulate = bullet_flash_gradient.sample(1.0 - part)

func collect_breakers() -> void:
	breakers.clear()
	for node in get_tree().get_nodes_in_group(Game.BULLET_BREAKER):
		if node.monitorable:
			breakers.add(node, LARGEST_ENEMY_BULLET)

func collect_enemies() -> void:
	enemies.clear()
	for enemy in game.enemy_manager.get_active_enemies():
		if enemy.monitorable and not enemy.is_dead:
			enemies.add(enemy, LARGEST_PLAYER_BULLET)

func hit_player(bullet: Bullet, player: Player) -> void:
	# hit() answers false when the player can't be hurt now; else it waits, so its answer is not a bool here
	var result = player.call("hit", bullet)
	if result is bool and not result:
		return
	destroy(bullet, false)

func hit_enemy(bullet: Bullet, enemy: Enemy) -> void:
	if enemy.is_dead or bullet.already_hit.has(enemy):
		return
	if bullet.penetration:
		bullet.already_hit.append(enemy)
	if not enemy.is_immune:
		if bullet.is_ammo_generating:
			game.ammo.on_ammo_generating_damage(bullet.damage)
		enemy.hit(bullet.damage, true, bullet.is_special_weapon)
	if bullet.is_active:
		game.hitspark_manager.animate_hitspark(bullet.position, bullet.velocity.angle())
		if not bullet.penetration:
			destroy(bullet, true)

func hit_breaker(bullet: Bullet) -> void:
	game.ammo.on_enemy_bullet_destroyed(bullet)
	destroy(bullet, true)

# first shape of the list that the bullet touches
func find_target(list: BulletTargets, x: float, y: float, radius: float, skip: Array) -> BulletTarget:
	var cx: int = int((x + BulletTargets.ORIGIN) * BulletTargets.CELL_SCALE)
	var cy: int = int((y + BulletTargets.ORIGIN) * BulletTargets.CELL_SCALE)
	if cx >= 0 and cy >= 0 and cx < BulletTargets.CELLS and cy < BulletTargets.CELLS:
		var link: int = list.head[cy * BulletTargets.CELLS + cx]
		while link >= 0:
			var target: BulletTarget = list.targets[list.link_target[link]]
			if target.touches(x, y, radius) and not skip.has(target.area):
				return target
			link = list.link_next[link]
	for target in list.big:
		if target.touches(x, y, radius) and not skip.has(target.area):
			return target
	return null

func _physics_process(delta: float) -> void:
	tick += 1
	if fx_running > 0:
		update_fx(delta)
	var i: int = active.size() - 1
	if i < 0 or game == null:
		return

	var has_breakers: bool = false
	if enemy_side > 0:
		collect_breakers()
		has_breakers = breakers.count > 0
	var has_enemies: bool = false
	if player_side > 0:
		collect_enemies()
		has_enemies = enemies.count > 0

	var player: Player = game.get_player()
	var player_x: float = player.global_position.x
	var player_y: float = player.global_position.y
	var player_radius: float = 0.0
	var player_there: bool = player.monitorable
	if player_there:
		for node in breakers.nodes_of(player):
			player_radius = node.shape.radius
			player_x = node.global_position.x
			player_y = node.global_position.y
	var aim: Vector2 = player.global_position
	var aim_x: float = aim.x
	var aim_y: float = aim.y

	var field: Rect2 = board.bullet_rect
	var left: float = field.position.x
	var top: float = field.position.y
	var right: float = left + field.size.x
	var bottom: float = top + field.size.y

	var last_damping: float = -1.0
	var damping_part: float = 0.0

	while i >= 0:
		var b: Bullet = active[i]
		if b.is_active:
			var kind: int = b.move_kind
			if kind != Bullet.Move.STRAIGHT:
				if kind == Bullet.Move.HOMING:
					var homing: HomingBehaviour = b.behaviour
					b.steer_time += delta
					if homing.stop_steering_after > 0.0 and b.steer_time >= homing.stop_steering_after:
						b.move_kind = Bullet.Move.STRAIGHT
					else:
						var speed: float = sqrt(b.vx * b.vx + b.vy * b.vy)
						if speed > 0.0:
							var tx: float = aim_x - b.px
							var ty: float = aim_y - b.py
							var dist: float = sqrt(tx * tx + ty * ty)
							if dist > 0.0:
								tx /= dist
								ty /= dist
							var steer: float = homing.steer * delta
							var nx: float = b.vx + (tx - b.vx / speed) * steer
							var ny: float = b.vy + (ty - b.vy / speed) * steer
							var length: float = sqrt(nx * nx + ny * ny)
							if length > 0.0:
								speed /= length
							b.vx = nx * speed
							b.vy = ny * speed
							b.velocity = Vector2(b.vx, b.vy)
							if b.align:
								b.rotation = atan2(b.vy, b.vx) + PI * 0.5
				elif kind == Bullet.Move.DAMPING:
					var slow: DampingBullet = b.behaviour
					var speed: float = sqrt(b.vx * b.vx + b.vy * b.vy)
					if slow.threshold > 0.0 and speed <= slow.threshold:
						destroy(b, true)
					elif speed > 0.0:
						if slow.damping != last_damping:
							last_damping = slow.damping
							damping_part = 1.0 - exp(-last_damping * delta)
						var new_speed: float = speed + (slow.damping_target - speed) * damping_part
						var part: float = new_speed / speed
						b.vx *= part
						b.vy *= part
						b.velocity = Vector2(b.vx, b.vy)
						if slow.threshold <= 0.0 and absf(new_speed - slow.damping_target) < 0.01:
							b.move_kind = Bullet.Move.STRAIGHT
				else:
					delete_requested = false
					var v: Vector2 = b.behaviour.process_behaviour(b, delta)
					b.velocity = v
					b.vx = v.x
					b.vy = v.y
					if b.align:
						b.rotation = atan2(v.y, v.x) + PI * 0.5
					if delete_requested:
						destroy(b, true)

			var x: float = b.px + b.vx * delta
			var y: float = b.py + b.vy * delta
			b.px = x
			b.py = y
			b.position = Vector2(x, y)

			if b.fx_kind != Bullet.Fx.NONE:
				if b.fx_kind == Bullet.Fx.GROW:
					var grown: float = b.grow + b.grow_speed * delta
					if grown >= 1.0:
						grown = 1.0
						b.fx_kind = Bullet.Fx.NONE
					b.grow = grown
					b.scale = Vector2(grown, grown)
				else:
					b.fx._process(b, delta)

			if (x < left or y < top or x > right or y > bottom) and not b.ignore_oob:
				destroy(b, false)
			elif b.is_active:
				if b.affiliation == Affiliation.Mode.ENEMY:
					if has_breakers and find_target(breakers, x, y, b.hit_radius * b.grow, b.already_hit) != null:
						hit_breaker(b)
					elif player_there:
						var dx: float = x - player_x
						var dy: float = y - player_y
						var near: float = b.hit_radius * b.grow + player_radius
						if dx * dx + dy * dy <= near * near:
							if not b.inside_player:
								b.inside_player = true
								hit_player(b, player)
						elif b.inside_player:
							b.inside_player = false
				elif has_enemies and b.affiliation == Affiliation.Mode.PLAYER:
					var target: BulletTarget = find_target(enemies, x, y, b.hit_radius * b.grow, b.already_hit)
					if target != null:
						hit_enemy(b, target.area)
		if not b.is_active:
			var last: Bullet = active.pop_back()
			if last != b:
				active[i] = last
			recycle(b)
		i -= 1
