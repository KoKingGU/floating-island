extends Node2D
## Камень, вылезающий из земли: сначала метка, потом удар.

const TEXTURE: Texture2D = preload("res://assets/rocks.png")
const Effect := preload("res://scripts/effect.gd")
const CELL := Vector2(40.0, 56.0)
const HIT_DISTANCE := 22.0

var _delay := 0.5
var _damage := 14.0
var _player: Node2D
var _time := 0.0
var _hit_done := false
var _sprite: Sprite2D


func setup(delay: float, damage: float, player: Node2D) -> void:
	_delay = delay
	_damage = damage
	_player = player
	add_to_group("hazard")
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(Vector2.ZERO, CELL)
	_sprite.scale = Vector2(1.5, 1.5)
	# Линия земли в кадре находится на высоте 46 пикселей.
	_sprite.position = Vector2(0.0, -27.0)
	_sprite.visible = false
	add_child(_sprite)
	var marker := Effect.new()
	marker.setup(Effect.Kind.MARKER, HIT_DISTANCE, delay)
	add_child(marker)


func _physics_process(delta: float) -> void:
	_time += delta
	var up := _time - _delay
	if up < 0.0:
		return
	var frame := 0
	if up < 0.07:
		frame = 1
	elif up < 0.17:
		frame = 2
	elif up < 1.1:
		frame = 3
	elif up < 1.28:
		frame = 4
	elif up < 1.5:
		frame = 5
	else:
		queue_free()
		return
	_sprite.visible = true
	_sprite.region_rect = Rect2(Vector2(frame * CELL.x, 0.0), CELL)
	# Камень ранит только пока вылезает.
	if not _hit_done and up < 0.25:
		var to: Vector2 = _player.global_position - global_position
		to.y /= 0.8
		if to.length() < HIT_DISTANCE:
			_hit_done = _player.take_damage(_damage, global_position)
