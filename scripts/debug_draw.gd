extends Node2D
## F1: показывает край земли (зелёный), препятствия (красный) и ноги персонажа (жёлтый).


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var ground: Polygon2D = get_node("../WalkArea")
	_outline(ground.polygon, Color.GREEN)
	for child in get_node("../Obstacles").get_children():
		if child is CollisionPolygon2D:
			draw_colored_polygon(child.polygon, Color(1.0, 0.1, 0.1, 0.3))
			_outline(child.polygon, Color.RED)
	var player: Node2D = get_node("../World/Player")
	draw_circle(player.global_position + Vector2(0.0, -3.0), 7.0, Color(1.0, 1.0, 0.0, 0.5))
	draw_circle(player.global_position, 1.5, Color.WHITE)


func _outline(points: PackedVector2Array, color: Color) -> void:
	if points.size() < 2:
		return
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, 1.0)
