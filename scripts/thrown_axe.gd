extends Node2D
## Брошенная секира: летит вперёд, крутясь, и возвращается в руку.
## Бьёт врага один раз за бросок. Точка узла — место на земле под секирой.

const TEXTURE: Texture2D = preload("res://assets/axe_spin.png")
const FRAMES := 8
const OUT_SPEED := 330.0
const BACK_SPEED := 390.0
const DISTANCE := 150.0
const HIT_RADIUS := 18.0
const CATCH_DISTANCE := 14.0
## Если секира почему-то не долетела, через это время она всё равно в руке.
const MAX_TIME := 3.0
const VERTICAL := 0.8

var _owner_body: Node2D
var _target: Node2D
var _direction := Vector2.DOWN
var _damage := 0.0
var _travel := 0.0
var _time := 0.0
var _returning := false
var _hit_done := false
var _sprite: Sprite2D


func setup(owner_body: Node2D, direction: Vector2, target: Node2D, damage: float) -> void:
	_owner_body = owner_body
	_direction = direction
	_target = target
	_damage = damage
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.hframes = FRAMES
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(2.0, 2.0)
	_sprite.position = Vector2(0.0, -20.0)
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	_time += delta
	_sprite.frame = int(_time * 28.0) % FRAMES
	if _returning:
		var to := _owner_body.global_position - global_position
		var step := BACK_SPEED * delta
		if to.length() <= maxf(step, CATCH_DISTANCE) or _time > MAX_TIME:
			queue_free()
			return
		global_position += to.normalized() * step
	else:
		var step := OUT_SPEED * delta
		global_position += _direction * step * Vector2(1.0, VERTICAL)
		_travel += step
		if _travel >= DISTANCE:
			_returning = true
	_try_hit()
	queue_redraw()


func _try_hit() -> void:
	if _hit_done or _target == null or not _target.can_be_hit():
		return
	var to: Vector2 = _target.global_position - global_position
	to.y /= VERTICAL
	if to.length() > _target.hurt_radius + HIT_RADIUS:
		return
	if _target.take_hit(_damage, _direction, 0.0):
		_hit_done = true
		_returning = true
		_owner_body.add_shake(3.0)


func _draw() -> void:
	# Тень на земле.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 11.0, Color(0.08, 0.04, 0.08, 0.28))
