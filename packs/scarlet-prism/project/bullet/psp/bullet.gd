class_name Bullet extends AnimatedSprite2D
# One bullet: a sprite and its numbers. BulletManager moves it and tests its hits; there is no physics area.

enum Move {STRAIGHT, HOMING, DAMPING, SCRIPT}
enum Fx {NONE, GROW, SCRIPT}

var sprite: AnimatedSprite2D = null
var manager: BulletManager = null

var affiliation: int = 0
var damage: float = 1.0
var pull: Vector2 = Vector2.ZERO
var behaviour: BulletBehaviour = null
var is_ammo_generating: bool = false
var is_special_weapon: bool = false
var penetration: bool = false
var bullet_cancel_enemy_ref: Enemy = null
var skin: BulletSkin = null
var velocity: Vector2 = Vector2.ZERO
var ignore_oob: bool = false
var is_active: bool = false

# plain numbers for the manager's loop
var px: float = 0.0
var py: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
var hit_radius: float = 0.0
var grow: float = 1.0
var grow_speed: float = 0.0
var move_kind: int = Move.STRAIGHT
var fx_kind: int = Fx.NONE
var steer_time: float = 0.0
var align: bool = false
var inside_player: bool = false
var already_hit: Array = []
var fx: BulletFx = null

func set_is_active(v: bool) -> void:
	is_active = v

func configure(new_affiliation: int, new_damage: float, new_pull: Vector2, new_behaviour: BulletBehaviour,
		ammo_generating: bool, special_weapon: bool, new_penetration: bool, cancel_enemy: Enemy) -> void:
	affiliation = new_affiliation
	damage = new_damage
	pull = new_pull
	behaviour = new_behaviour
	is_ammo_generating = ammo_generating
	is_special_weapon = special_weapon
	penetration = new_penetration
	bullet_cancel_enemy_ref = cancel_enemy
	manager.on_configured(self)

# angle: 0 is up and it grows counterclockwise (BulletPatternHelper.get_angle_to_player)
func fire(pos: Vector2, speed: float, angle: float, new_skin: BulletSkin) -> void:
	px = pos.x
	py = pos.y
	vx = -sin(angle) * speed
	vy = -cos(angle) * speed
	velocity = Vector2(vx, vy)
	ignore_oob = false
	inside_player = false
	steer_time = 0.0
	grow = 1.0
	fx = null
	fx_kind = Fx.NONE
	if not already_hit.is_empty():
		already_hit.clear()
	if new_skin != skin:
		skin = new_skin
		align = new_skin.allign_y
		sprite_frames = new_skin.sprite_frames
		hit_radius = new_skin.hitbox.radius if new_skin.hitbox else 0.0
	position = pos
	rotation = -angle if align else 0.0
	scale = Vector2.ONE
	show()
	play("default")
	manager.on_fired(self)

func set_fx(new_fx: BulletFx) -> void:
	clear_fx()
	if new_fx == null:
		return
	fx = new_fx
	if new_fx is BulletAnimatedScale:
		# the game's effect grows the bullet from nothing to full size; done with numbers here
		fx_kind = Fx.GROW
		grow = 0.0
		grow_speed = new_fx.weight * 0.70710678
		scale = Vector2.ZERO
	else:
		fx_kind = Fx.SCRIPT
		new_fx._start(self)

func clear_fx() -> void:
	if fx_kind == Fx.SCRIPT:
		fx._reset(self)
	elif fx_kind == Fx.GROW:
		grow = 1.0
		scale = Vector2.ONE
	fx = null
	fx_kind = Fx.NONE
