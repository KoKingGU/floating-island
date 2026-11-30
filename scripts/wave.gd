extends Node2D
## Белая волна меча: летит вперёд и оглушает врага.

## Скорость волны, время полёта и длительность оглушения.
const SPEED := 150.0
const LIFE := 1.7
const STUN := 0.65
const HIT_DISTANCE := 30.0

var _direction := Vector2.RIGHT
var _target: Node2D
var _damage := 40.0
var _time := 0.0
var _has_hit := false


func setup(direction: Vector2, target: Node2D, damage: float) -> void:
	_direction = direction.normalized()
	_target = target
	_damage = damage
	add_to_group("effects")


func _physics_process(delta: float) -> void:
	_time += delta
	position += _direction * SPEED * delta * Vector2(1.0, 0.8)
	if not _has_hit and _target != null and _target.can_be_hit():
		var to: Vector2 = _target.global_position - global_position
		to.y /= 0.8
		if to.length() < HIT_DISTANCE + _target.hurt_radius:
			_has_hit = _target.take_hit(_damage, _direction, STUN)
			if _has_hit:
				_time = maxf(_time, LIFE - 0.25)
	queue_redraw()
	if _time >= LIFE:
		queue_free()


func _draw() -> void:
	var alpha := clampf((LIFE - _time) / 0.35, 0.0, 1.0)
	var grow := 1.0 + 0.3 * clampf(_time / LIFE, 0.0, 1.0) + 0.04 * sin(_time * 30.0)
	# Три полумесяца: яркий впереди и два тающих следом.
	for trail in [2, 1, 0]:
		var radius: float = 40.0 * grow - trail * 5.0
		var back: Vector2 = -_direction * float(trail) * 15.0
		var centre := Vector2(-radius * 0.6, 0.0)
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in 21:
			var u := i / 20.0 * 2.0 - 1.0
			var a := u * 1.45
			var edge := centre + Vector2.from_angle(a) * radius
			outer.append(_place(edge, back))
			if i > 0 and i < 20:
				var thickness := radius * 0.38 * cos(u * PI / 2.0)
				inner.append(_place(centre + Vector2.from_angle(a) * (radius - thickness), back))
		var shape := outer.duplicate()
		inner.reverse()
		shape.append_array(inner)
		var strength: float = alpha * (1.0 - trail * 0.33)
		draw_colored_polygon(shape, Color(0.94, 0.95, 0.93, strength))
		draw_polyline(outer, Color(0.73, 0.77, 0.88, strength), 1.5)


func _place(point: Vector2, back: Vector2) -> Vector2:
	var turned := point.rotated(_direction.angle()) + back
	return Vector2(turned.x, turned.y * 0.8 - 22.0)
