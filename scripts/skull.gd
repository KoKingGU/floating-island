extends Node2D
## Череп в центре каменного круга. Щелчок по нему (или E рядом) призывает босса.
## Пока босс жив, черепа нет, поэтому призвать второго нельзя.

signal summoned
signal too_far

const TEXTURE: Texture2D = preload("res://assets/skull.png")
## С какого расстояния работает щелчок мышью.
const CLICK_DISTANCE := 190.0
## С какого расстояния работает клавиша E.
const KEY_DISTANCE := 75.0
## Область щелчка вокруг черепа.
const CLICK_AREA := Rect2(-30.0, -44.0, 60.0, 54.0)
const HOME := Vector2(0.0, -16.0)

var player: Node2D

## true — череп на месте и его можно нажать.
var _ready_to_press := true
var _time := 0.0
var _sprite: Sprite2D
var _tween: Tween


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.hframes = 2
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(1.5, 1.5)
	_sprite.position = HOME
	add_child(_sprite)


func can_press() -> bool:
	return _ready_to_press


func distance_to_player() -> float:
	return global_position.distance_to(player.global_position)


## Вернуть череп на место через delay секунд.
func return_after(delay: float) -> void:
	if _ready_to_press:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(delay)
	_tween.tween_callback(func() -> void:
		visible = true
		_sprite.scale = Vector2(1.5, 1.5)
		_sprite.position = HOME + Vector2(0.0, 18.0)
		_sprite.modulate = Color(2.0, 1.4, 2.6, 0.0))
	# Череп поднимается из земли.
	_tween.tween_property(_sprite, "position", HOME, 0.7) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_sprite, "modulate", Color.WHITE, 0.7)
	_tween.tween_callback(func() -> void: _ready_to_press = true)


func _process(delta: float) -> void:
	queue_redraw()
	if not _ready_to_press:
		return
	_time += delta
	var distance := distance_to_player()
	# Глаза разгораются, когда персонаж рядом.
	var near := distance < CLICK_DISTANCE
	_sprite.frame = 1 if near and sin(_time * 5.0) > -0.6 else 0
	_sprite.position = HOME + Vector2(0.0, sin(_time * 2.4) * 2.5)
	var hovered := CLICK_AREA.has_point(get_local_mouse_position())
	_sprite.modulate = Color(1.35, 1.2, 1.5) if hovered else Color.WHITE
	if distance < KEY_DISTANCE and Input.is_action_just_pressed("finisher"):
		_press()


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_press or not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and CLICK_AREA.has_point(get_local_mouse_position()):
		if distance_to_player() > CLICK_DISTANCE:
			too_far.emit()
		else:
			_press()


func _press() -> void:
	if not _ready_to_press or not player.is_targetable():
		return
	# Сразу закрыт для повторных нажатий.
	_ready_to_press = false
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_sprite, "modulate", Color(3.0, 1.6, 3.6, 0.0), 0.4)
	_tween.parallel().tween_property(_sprite, "scale", Vector2(2.3, 2.3), 0.4)
	_tween.tween_callback(func() -> void: visible = false)
	summoned.emit()


func _draw() -> void:
	if not _ready_to_press:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 24.0, Color(0.5, 0.2, 0.7, 0.18 + 0.1 * pulse))
	draw_arc(Vector2.ZERO, 27.0 + pulse * 3.0, 0.0, TAU, 40, Color(0.8, 0.5, 1.0, 0.55), 1.5)
