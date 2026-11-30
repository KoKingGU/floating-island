extends Node2D
## Короткие эффекты на земле и в воздухе: метка удара, ударная волна, белый полумесяц.

enum Kind { MARKER, RING, MOON }

var kind: Kind = Kind.RING
var radius := 40.0
var duration := 0.5
var angle := 0.0
var _time := 0.0


func setup(new_kind: Kind, new_radius: float, new_duration: float, new_angle: float = 0.0) -> void:
	kind = new_kind
	radius = new_radius
	duration = new_duration
	angle = new_angle
	if kind == Kind.MOON:
		z_index = 30
	else:
		# Выше земли и крови, но под персонажами.
		z_as_relative = false
		z_index = -2
	add_to_group("effects")


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _time >= duration:
		queue_free()


func _draw() -> void:
	var t := clampf(_time / duration, 0.0, 1.0)
	match kind:
		Kind.MARKER:
			# Предупреждение: сюда сейчас ударят.
			var pulse := 0.5 + 0.5 * sin(_time * 18.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, radius, Color(0.75, 0.12, 0.08, 0.18 + 0.12 * pulse))
			draw_circle(Vector2.ZERO, radius * t, Color(0.85, 0.2, 0.1, 0.25))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(1.0, 0.45, 0.25, 0.85), 1.5)
		Kind.RING:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			var grow := radius * (0.25 + 0.75 * sqrt(t))
			draw_arc(Vector2.ZERO, grow, 0.0, TAU, 48, Color(0.93, 0.85, 0.72, 1.0 - t), 5.0 * (1.0 - t) + 1.0)
			draw_arc(Vector2.ZERO, grow * 0.7, 0.0, TAU, 40, Color(0.6, 0.48, 0.38, 0.7 * (1.0 - t)), 3.0)
		Kind.MOON:
			var grow := radius * (0.55 + 0.45 * sqrt(t))
			var outer := PackedVector2Array()
			var inner := PackedVector2Array()
			for i in 25:
				var u := i / 24.0 * 2.0 - 1.0
				var a := u * 1.9
				var edge := Vector2(cos(a), sin(a)) * grow
				outer.append(edge.rotated(angle))
				if i > 0 and i < 24:
					var thickness := grow * 0.42 * (1.0 - t * 0.6) * cos(u * PI / 2.0)
					inner.append((edge * (1.0 - thickness / grow)).rotated(angle))
			var shape := outer.duplicate()
			inner.reverse()
			shape.append_array(inner)
			draw_colored_polygon(shape, Color(0.94, 0.94, 0.92, 1.0 - t * t))
			draw_polyline(outer, Color(0.74, 0.75, 0.82, 1.0 - t), 2.0)
