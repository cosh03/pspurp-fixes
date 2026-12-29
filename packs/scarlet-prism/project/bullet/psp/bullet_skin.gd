class_name BulletSkin extends Resource
# Look and hit circle of a bullet; the values come from the game's bullet/skin/*.tres.
# The numbers of Type are the keys of BulletManager.enemy_bullet_skins in game/game.tscn.

enum Type {
	ENEMY_BULLET_SMALL = 0,
	ENEMY_BULLET_MEDIUM = 1,
	ENEMY_BULLET_LONG = 2,
	ENEMY_BULLET_BIG = 3,
	ENEMY_BULLET_DOT = 4,
	PLAYER_BULLET_PISTOL = 100,
	PLAYER_BULLET_MISSILE_SUBBULLET = 101,
}

@export var sprite_frames: SpriteFrames = null
@export var death_freeze_frame_texture: Texture2D = null
@export var hitbox: Shape2D = null
@export var allign_y: bool = false
@export var show_muzzle_flash: bool = false
@export var break_texture: SpriteFrames = null
@export var break_scale: Vector2 = Vector2.ONE
