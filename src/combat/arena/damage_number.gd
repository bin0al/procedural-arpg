class_name DamageNumber
extends Label3D
## A number that rises from a hit and fades, for tuning damage by eye.

const LIFETIME: float = 0.8
const RISE_SPEED: float = 1.6

var _age: float = 0.0


func setup(value: String, color: Color) -> void:
	text = value
	modulate = color
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	font_size = 44
	outline_size = 10
	pixel_size = 0.01


func _process(delta: float) -> void:
	_age += delta
	position.y += RISE_SPEED * delta
	var alpha: float = clampf(1.0 - _age / LIFETIME, 0.0, 1.0)
	modulate.a = alpha
	outline_modulate.a = alpha
	if _age >= LIFETIME:
		queue_free()
