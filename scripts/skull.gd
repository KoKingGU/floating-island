extends Node2D
## Столб с рунами, заросший корнями, в центре каменного круга.
## Щелчок по нему (или E рядом) призывает босса. Пока босс жив, столб скрыт
## под землёй, поэтому призвать второго нельзя.

signal summoned
signal too_far

const TEXTURE: Texture2D = preload("res://assets/pillar.png")
## С какого расстояния работает щелчок мышью.
const CLICK_DISTANCE := 190.0
## С какого расстояния работает клавиша E.
const KEY_DISTANCE := 75.0
## Область щелчка вокруг столба.
const CLICK_AREA := Rect2(-32.0, -96.0, 64.0, 108.0)
## Масштаб картинки и точка в ней, стоящая на земле (центр основания).
const SCALE := 1.5
const ANCHOR := Vector2(22.0, 64.0)

var player: Node2D

## true — столб на месте и его можно нажать.
var _ready_to_press := true
var _time := 0.0
var _sprite: Sprite2D
var _tween: Tween


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = false
	_sprite.region_enabled = true
	_sprite.scale = Vector2(SCALE, SCALE)
	add_child(_sprite)
	_set_rise(1.0)


## Насколько столб вышел из земли: 0 — скрыт, 1 — целиком.
## Нижняя часть обрезается, поэтому кажется, что он уходит под землю.
func _set_rise(amount: float) -> void:
	var size := TEXTURE.get_size()
	var cut := size.y * (1.0 - clampf(amount, 0.0, 1.0))
	_sprite.region_rect = Rect2(0.0, 0.0, size.x, size.y - cut)
	_sprite.position = Vector2(-ANCHOR.x, cut - ANCHOR.y) * SCALE


func can_press() -> bool:
	return _ready_to_press


func distance_to_player() -> float:
	return global_position.distance_to(player.global_position)


## Вернуть столб на место через delay секунд.
func return_after(delay: float) -> void:
	if _ready_to_press:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(delay)
	_tween.tween_callback(func() -> void:
		visible = true
		_set_rise(0.0)
		_sprite.modulate = Color(2.0, 1.4, 2.6))
	# Столб поднимается из земли.
	_tween.tween_method(_set_rise, 0.0, 1.0, 0.9) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_sprite, "modulate", Color.WHITE, 0.9)
	_tween.tween_callback(func() -> void: _ready_to_press = true)


func _process(delta: float) -> void:
	queue_redraw()
	if not _ready_to_press:
		return
	_time += delta
	var distance := distance_to_player()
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
	_tween.tween_property(_sprite, "modulate", Color(2.6, 1.5, 3.2), 0.2)
	_tween.tween_method(_set_rise, 1.0, 0.0, 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func() -> void: visible = false)
	summoned.emit()


func _draw() -> void:
	if not _ready_to_press:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 34.0, Color(0.5, 0.2, 0.7, 0.18 + 0.1 * pulse))
	draw_arc(Vector2.ZERO, 38.0 + pulse * 3.0, 0.0, TAU, 40, Color(0.8, 0.5, 1.0, 0.55), 1.5)
