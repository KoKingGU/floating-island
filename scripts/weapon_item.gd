extends Node2D
## Оружие, выпавшее из босса. Подбирается, если подойти.

const Weapons := preload("res://scripts/weapons.gd")

## Какое оружие лежит (ключ из weapons.gd).
var weapon := "axe"
var can_pick := false
var _time := 0.0
var _sprite: Sprite2D


## from — откуда оружие вылетает (в координатах относительно места падения).
func setup(id: String, from: Vector2) -> void:
	weapon = id
	_sprite = Sprite2D.new()
	_sprite.texture = Weapons.DATA[id]["item"]
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = from
	add_child(_sprite)
	var tween := create_tween()
	tween.tween_property(_sprite, "position", Vector2(from.x * 0.4, -95.0), 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_sprite, "rotation", TAU * 2.0, 0.45)
	tween.tween_property(_sprite, "position", Vector2(0.0, -24.0), 0.45) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_sprite, "rotation", TAU * 3.0, 0.45)
	tween.tween_callback(func() -> void: can_pick = true)


func _process(delta: float) -> void:
	_time += delta
	if can_pick:
		_sprite.position = Vector2(0.0, -24.0 + sin(_time * 3.0) * 3.0)
		_sprite.modulate = Color.WHITE.lerp(Color(1.5, 1.8, 2.2), 0.5 + 0.5 * sin(_time * 5.0))
	queue_redraw()


func _draw() -> void:
	if not can_pick:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 20.0, Color(0.5, 0.85, 1.0, 0.22))
	draw_arc(Vector2.ZERO, 20.0 + sin(_time * 4.0) * 3.0, 0.0, TAU, 32, Color(0.75, 0.95, 1.0, 0.85), 1.5)
