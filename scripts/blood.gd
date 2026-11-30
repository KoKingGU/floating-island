extends Node2D
## Кровь: летящие капли и следы на земле. Всё рисуется кодом.

const MAX_STAINS := 900
const MAX_DROPS := 600
const PLAYER_COLORS: Array[Color] = [Color(0.66, 0.05, 0.1), Color(0.48, 0.02, 0.07), Color(0.8, 0.1, 0.13)]
const ENEMY_COLORS: Array[Color] = [Color(0.45, 0.04, 0.14), Color(0.3, 0.02, 0.1), Color(0.6, 0.08, 0.18)]
## Сколько секунд следы остаются на земле.
const STAIN_TIME := 40.0

## Контур земли: за ним следы не остаются.
var walk_area := PackedVector2Array()

var _drops: Array[Dictionary] = []
var _stains: Array[Dictionary] = []
var _ground: Node2D
var _time := 0.0
var _redraw_timer := 0.0


func _ready() -> void:
	_ground = Node2D.new()
	_ground.z_as_relative = false
	_ground.z_index = -3
	add_child(_ground)
	_ground.draw.connect(_draw_ground)


## Брызги из точки на земле point в сторону direction, на высоте height.
func burst(point: Vector2, direction: Vector2, count: int, height: float, enemy: bool) -> void:
	var colors: Array[Color] = ENEMY_COLORS if enemy else PLAYER_COLORS
	for i in count:
		if _drops.size() >= MAX_DROPS:
			_drops.pop_front()
		var spread := direction.rotated(randf_range(-0.9, 0.9)) * randf_range(20.0, 150.0)
		_drops.append({
			"pos": point + Vector2(randf_range(-5.0, 5.0), randf_range(-3.0, 3.0)),
			"vel": spread * Vector2(1.0, 0.7),
			"h": height + randf_range(-8.0, 12.0),
			"vh": randf_range(10.0, 150.0),
			"size": float(randi_range(1, 3)),
			"color": colors.pick_random(),
		})


## Лужа на земле.
func pool(point: Vector2, radius: float, enemy: bool) -> void:
	var colors: Array[Color] = ENEMY_COLORS if enemy else PLAYER_COLORS
	for i in int(radius * 1.8):
		var offset := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * radius
		_add_stain(point + offset * Vector2(1.0, 0.45), float(randi_range(2, 6)), colors.pick_random(), randf() * 0.9)


func clear() -> void:
	_drops.clear()
	_stains.clear()
	queue_redraw()
	_ground.queue_redraw()


func _add_stain(point: Vector2, size: float, color: Color, delay: float) -> void:
	if not walk_area.is_empty() and not Geometry2D.is_point_in_polygon(point, walk_area):
		return
	if _stains.size() >= MAX_STAINS:
		_stains.pop_front()
	_stains.append({"pos": point.round(), "size": size, "color": color, "born": _time + delay})


func _process(delta: float) -> void:
	_time += delta
	var had_drops := not _drops.is_empty()
	for i in range(_drops.size() - 1, -1, -1):
		var drop: Dictionary = _drops[i]
		drop["vh"] = float(drop["vh"]) - 420.0 * delta
		drop["h"] = float(drop["h"]) + float(drop["vh"]) * delta
		drop["pos"] = Vector2(drop["pos"]) + Vector2(drop["vel"]) * delta
		if float(drop["h"]) <= 0.0:
			_add_stain(drop["pos"], float(drop["size"]) + 1.0, drop["color"], 0.0)
			_drops.remove_at(i)
	if had_drops:
		queue_redraw()
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.1
		_ground.queue_redraw()


func _draw() -> void:
	for drop in _drops:
		var at := Vector2(drop["pos"]) - Vector2(0.0, float(drop["h"]))
		var size := float(drop["size"])
		draw_rect(Rect2(at.round(), Vector2(size, size)), drop["color"])


func _draw_ground() -> void:
	for stain in _stains:
		var age := _time - float(stain["born"])
		if age < 0.0 or age > STAIN_TIME:
			continue
		var color: Color = stain["color"]
		color.a = 0.85 * clampf((STAIN_TIME - age) / 8.0, 0.0, 1.0)
		var size := float(stain["size"])
		_ground.draw_rect(Rect2(stain["pos"], Vector2(size * 1.5, size * 0.75)), color)
