class_name BulletFx extends RefCounted
# Base of the game's bullet effects (bullet/fx/*.gd). BulletManager calls these.

func _start(bullet: Bullet) -> void:
	pass

func _process(bullet: Bullet, delta: float) -> void:
	pass

func _reset(bullet: Bullet) -> void:
	pass
