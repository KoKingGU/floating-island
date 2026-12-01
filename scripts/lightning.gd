extends Node2D
## Удар молний от усиленной атаки секиры: голубое кольцо, ветвящиеся разряды,
## белая вспышка и трещины в земле. Через мгновение бьёт врага ещё раз.

const DURATION := 0.8
## Через сколько секунд после удара молнии наносят урон.
const HIT_DELAY := 0.18
## Земля видна под углом: круг выглядит эллипсом.
const SQUASH := 0.55
const BOLTS := 14
const DEEP := Color(0.1, 0.45, 1.0)
const CYAN := Color(0.35, 0.85, 1.0)
const PALE := Color(0.85, 0.98, 1.0)

var radius := 88.0
var _target: Node2D
var _damage := 0.0
var _time := 0.0
var _next_bolts := 0.0
var _hit_done := false
var _bolts: Array[PackedVector2Array] = []
var _arcs: Array[PackedVector2Array] = []
var _sky := PackedVector2Array()
var _cracks: Array[PackedVector2Array] = []
var _sparks: Array[Dictionary] = []
var _crack_layer: Node2D
var _glow_layer: Node2D
var _bolt_layer: Node2D
var _air_layer: Node2D


## target и damage можно не задавать — тогда это только эффект без урона.
func setup(new_radius: float, target: Node2D = null, damage: float = 0.0) -> void:
	radius = new_radius
	_target = target
	_damage = damage


func _ready() -> void:
	add_to_group("effects")
	_crack_layer = _layer(-3, false, _draw_cracks)
	_glow_layer = _layer(-2, true, _draw_glow)
	_bolt_layer = _layer(-2, false, _draw_bolts)
	_air_layer = _layer(20, false, _draw_air)
	for i in 9:
		var angle := i * TAU / 9.0 + randf_range(-0.25, 0.25)
		_cracks.append(_jagged(Vector2.ZERO, _ground(angle, radius * randf_range(0.45, 0.85)), 5, 6.0))
	for i in 34:
		var angle := randf() * TAU
		_sparks.append({
			"from": _ground(angle, radius * randf_range(0.1, 0.7)),
			"speed": _ground(angle, randf_range(30.0, 110.0)),
			"rise": randf_range(40.0, 150.0),
			"size": randf_range(1.0, 2.6),
		})
	_make_bolts()


func _layer(depth: int, additive: bool, painter: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_as_relative = false
	node.z_index = depth
	if additive:
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		node.material = blend
	node.draw.connect(painter)
	add_child(node)
	return node


func _ground(angle: float, length: float) -> Vector2:
	return Vector2(cos(angle), sin(angle) * SQUASH) * length


## Ломаная от одной точки до другой.
func _jagged(from: Vector2, to: Vector2, parts: int, spread: float) -> PackedVector2Array:
	var points := PackedVector2Array([from])
	var normal := (to - from).orthogonal().normalized()
	for i in range(1, parts):
		var u := float(i) / parts
		points.append(from.lerp(to, u) + normal * randf_range(-spread, spread))
	points.append(to)
	return points


func _make_bolts() -> void:
	_bolts.clear()
	_arcs.clear()
	var grow := clampf(_time / 0.14, 0.25, 1.0)
	for i in BOLTS:
		var angle := i * TAU / BOLTS + randf_range(-0.2, 0.2)
		var end := _ground(angle, radius * randf_range(0.65, 1.2) * grow)
		var bolt := _jagged(Vector2.ZERO, end, 7, 8.0)
		_bolts.append(bolt)
		# Ответвление от середины разряда.
		var start := bolt[randi_range(2, 4)]
		var side := angle + randf_range(0.4, 0.9) * (1.0 if randf() < 0.5 else -1.0)
		_arcs.append(_jagged(start, start + _ground(side, radius * randf_range(0.25, 0.5) * grow), 4, 5.0))
	# Разряд, бьющий в точку удара сверху.
	_sky = _jagged(Vector2(randf_range(-30.0, 30.0), -170.0), Vector2.ZERO, 11, 12.0)


func _process(delta: float) -> void:
	_time += delta
	_next_bolts -= delta
	if _next_bolts <= 0.0:
		_next_bolts = 0.055
		_make_bolts()
	if not _hit_done and _time >= HIT_DELAY:
		_strike()
	if _time >= DURATION:
		queue_free()
		return
	for layer in [_crack_layer, _glow_layer, _bolt_layer, _air_layer]:
		layer.queue_redraw()


func _strike() -> void:
	_hit_done = true
	if _target == null or _damage <= 0.0 or not _target.can_be_hit():
		return
	var to: Vector2 = _target.global_position - global_position
	to.y /= SQUASH
	if to.length() <= radius + _target.hurt_radius:
		_target.take_hit(_damage, to.normalized(), 0.0)


func _fade(start: float) -> float:
	return 1.0 - smoothstep(start, DURATION, _time)


func _draw_cracks() -> void:
	var alpha := _fade(0.5)
	_crack_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, SQUASH))
	_crack_layer.draw_circle(Vector2.ZERO, radius * 0.5, Color(0.07, 0.05, 0.09, 0.35 * alpha))
	_crack_layer.draw_set_transform(Vector2.ZERO)
	for crack in _cracks:
		_crack_layer.draw_polyline(crack, Color(0.08, 0.05, 0.08, 0.85 * alpha), 2.5)


func _draw_glow() -> void:
	var alpha := _fade(0.3)
	var grow := radius * (0.35 + 0.75 * sqrt(clampf(_time / 0.25, 0.0, 1.0)))
	_glow_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, SQUASH))
	for i in 4:
		_glow_layer.draw_circle(Vector2.ZERO, grow * (1.0 - i * 0.22), Color(DEEP, 0.13 * alpha))
	_glow_layer.draw_arc(Vector2.ZERO, grow, 0.0, TAU, 64, Color(DEEP, 0.45 * alpha), 12.0)
	_glow_layer.draw_arc(Vector2.ZERO, grow, 0.0, TAU, 64, Color(CYAN, 0.9 * alpha), 4.0)
	_glow_layer.draw_arc(Vector2.ZERO, grow * 0.97, 0.0, TAU, 64, Color(PALE, alpha), 1.5)
	var core := _fade(0.15)
	for i in 4:
		_glow_layer.draw_circle(Vector2.ZERO, (34.0 - i * 7.0) * (0.6 + 0.4 * core), Color(0.5, 0.8, 1.0, 0.35 * core))


func _draw_bolts() -> void:
	var alpha := _fade(0.4)
	for bolt in _bolts:
		_bolt_layer.draw_polyline(bolt, Color(DEEP, 0.4 * alpha), 7.0)
		_bolt_layer.draw_polyline(bolt, Color(CYAN, 0.95 * alpha), 3.0)
		_bolt_layer.draw_polyline(bolt, Color(1, 1, 1, alpha), 1.2)
	for arc in _arcs:
		_bolt_layer.draw_polyline(arc, Color(CYAN, 0.85 * alpha), 2.0)
		_bolt_layer.draw_polyline(arc, Color(PALE, alpha), 0.8)


func _draw_air() -> void:
	var flash := 1.0 - smoothstep(0.08, 0.32, _time)
	if flash > 0.0:
		_air_layer.draw_polyline(_sky, Color(DEEP, 0.4 * flash), 10.0)
		_air_layer.draw_polyline(_sky, Color(CYAN, 0.9 * flash), 4.5)
		_air_layer.draw_polyline(_sky, Color(1, 1, 1, flash), 2.0)
		_air_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.7))
		_air_layer.draw_circle(Vector2.ZERO, 20.0 * flash + 4.0, Color(CYAN, 0.55 * flash))
		_air_layer.draw_circle(Vector2.ZERO, 11.0 * flash + 2.0, Color(1, 1, 1, flash))
		_air_layer.draw_set_transform(Vector2.ZERO)
	var alpha := _fade(0.35)
	for spark in _sparks:
		var from: Vector2 = spark["from"]
		var speed: Vector2 = spark["speed"]
		var lift: float = spark["rise"] * _time - 160.0 * _time * _time
		var at := from + speed * _time + Vector2(0.0, -maxf(lift, 0.0))
		var size: float = spark["size"]
		_air_layer.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), Color(PALE, alpha))
