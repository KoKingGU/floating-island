extends CharacterBody2D
## Мутант: появление, две фазы, удары лапами, прыжки, землетрясение,
## оглушение, добивание и смерть. Создаётся из main.gd.

signal died
signal enraged

enum State { HIDDEN, APPEAR, ROAR, CHASE, SWIPE, CROUCH, AIR, LAND, QUAKE, TRANSFORM, STUN, DOWNED, EXECUTED, DYING, DEAD }

# --- настройки ---
const MAX_HP := 600.0
## Расстояние от центра, на котором по боссу можно попасть.
const HURT_RADIUS := 36.0
## Значения для двух фаз: [слабая, усиленная].
const SPEED: Array[float] = [52.0, 88.0]
const PAUSE: Array[float] = [1.5, 0.8]
const SWIPE_WINDUP: Array[float] = [0.65, 0.42]
const SWIPE_RECOVER: Array[float] = [0.6, 0.3]
const SWIPE_DAMAGE: Array[float] = [16.0, 22.0]
const SWIPE_REACH := 90.0
const LEAP_WINDUP: Array[float] = [0.65, 0.42]
const LEAP_TIME := 0.75
const LEAP_DAMAGE: Array[float] = [22.0, 28.0]
const LEAP_RADIUS := 56.0
const LAND_RECOVER: Array[float] = [0.9, 0.5]
const QUAKE_WINDUP: Array[float] = [0.95, 0.65]
const ROCK_DAMAGE: Array[float] = [13.0, 16.0]

const SHEETS: Array[Texture2D] = [preload("res://assets/boss.png"), preload("res://assets/boss_rage.png")]
const Rock := preload("res://scripts/rock.gd")
const Effect := preload("res://scripts/effect.gd")
## Размер кадра и число столбцов в листе спрайтов.
const CELL := 176
const COLUMNS := 16
## Кадры исходной анимации для каждого действия (по 54 кадра на сторону).
const FRAMES := {
	"idle": [33, 34, 35, 36, 37, 38],
	"walk": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
	"swipe": [53, 32, 44, 44, 7, 8, 9, 10],
	"crouch": [24, 25, 26],
	"air": [27, 28, 29, 30],
	"land": [32, 25, 24],
	"quake": [39, 39, 43, 43, 44, 45, 49, 52],
	"roar": [39, 43, 39, 43, 39, 43],
	"stun": [44, 44, 25, 26],
	"downed": [45, 46, 47, 48],
}
const VIEWS: Array[String] = ["down", "up", "left", "right"]
## Появление и смерть лежат после всех сторон: по 10 кадров.
const APPEAR_START := 216
const DEATH_START := 226
## Точка спрайта: земля под боссом находится в (88, 134) кадра, масштаб 2.
const SPRITE_HOME := Vector2(0.0, -92.0)

var state: State = State.HIDDEN
var hp := MAX_HP
var max_hp := MAX_HP
var hurt_radius := HURT_RADIUS
## 0 — слабая фаза, 1 — усиленная.
var phase := 0
var home := Vector2.ZERO

var _player: Node2D
var _blood: Node2D
var _world: Node2D
var _walk_area := PackedVector2Array()
var _sprite: Sprite2D
var _shadow: Polygon2D
var _shape: CollisionShape2D
var _time := 0.0
var _pause := 1.0
var _aim := Vector2.DOWN
var _view := "down"
var _leap_from := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _chain := 0
var _done := false
var _stun_time := 0.0
var _flash := 0.0
var _last_attack := ""
var _marks: Node2D


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# Свой слой: персонаж не застревает в боссе, а босс упирается в камни и стены.
	collision_layer = 2
	collision_mask = 1
	_shadow = Polygon2D.new()
	var points := PackedVector2Array()
	for i in 20:
		var a := i / 20.0 * TAU
		points.append(Vector2(cos(a) * 52.0, sin(a) * 17.0))
	_shadow.polygon = points
	_shadow.color = Color(0.08, 0.04, 0.1, 0.35)
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.region_enabled = true
	_sprite.texture = SHEETS[0]
	_sprite.scale = Vector2(2.0, 2.0)
	_sprite.position = SPRITE_HOME
	add_child(_sprite)
	# Значки над головой рисуются поверх спрайта.
	_marks = Node2D.new()
	_marks.z_index = 20
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 18.0
	_shape.shape = circle
	_shape.position = Vector2(0.0, -6.0)
	add_child(_shape)


func setup(player: Node2D, blood: Node2D, world: Node2D, walk_area: PackedVector2Array, start: Vector2) -> void:
	_player = player
	_blood = blood
	_world = world
	_walk_area = walk_area
	home = start
	reset()


## Вернуть босса в начало боя.
func reset() -> void:
	global_position = home
	velocity = Vector2.ZERO
	hp = MAX_HP
	phase = 0
	z_index = 0
	_flash = 0.0
	_pause = 1.0
	_chain = 0
	_last_attack = ""
	_view = "down"
	_sprite.texture = SHEETS[0]
	_sprite.position = SPRITE_HOME
	_sprite.modulate = Color.WHITE
	visible = false
	_shadow.visible = false
	_shape.set_deferred("disabled", true)
	_set_state(State.HIDDEN)
	_clear_hazards()


func appear() -> void:
	if state != State.HIDDEN:
		return
	visible = true
	_set_state(State.APPEAR)
	_row("appear", 0)


## Идёт ли бой (нужна ли полоска здоровья).
func is_active() -> bool:
	return not state in [State.HIDDEN, State.DYING, State.DEAD]


func can_be_hit() -> bool:
	return state in [State.CHASE, State.SWIPE, State.CROUCH, State.LAND, State.QUAKE, State.STUN]


func is_downed() -> bool:
	return state == State.DOWNED


## Урон по боссу. stun — на сколько секунд оглушить.
func take_hit(amount: float, direction: Vector2, stun: float) -> bool:
	if not can_be_hit():
		return false
	hp -= amount
	_flash = 0.1
	_blood.burst(global_position, direction, int(8.0 + amount * 0.45), 42.0, true)
	if phase == 0 and hp <= MAX_HP * 0.5:
		hp = MAX_HP * 0.5
		_clear_hazards()
		_done = false
		_set_state(State.TRANSFORM)
	elif hp <= 0.0:
		hp = 0.0
		_clear_hazards()
		_blood.pool(global_position, 30.0, true)
		_set_state(State.DOWNED)
	elif stun > 0.0:
		_stun_time = stun
		_set_state(State.STUN)
	return true


# --- добивание ---
func start_execution() -> void:
	_set_state(State.EXECUTED)


func execution_hit(direction: Vector2, amount: int) -> void:
	_flash = 0.12
	_blood.burst(global_position, direction, amount, 44.0, true)


func die() -> void:
	_set_state(State.DYING)
	_shape.set_deferred("disabled", true)
	_blood.pool(global_position, 60.0, true)
	for i in 5:
		_blood.burst(global_position, Vector2.from_angle(i * TAU / 5.0), 30, 40.0, true)


func _set_state(new_state: State) -> void:
	state = new_state
	_time = 0.0
	# Прерванный прыжок (сброс боя) не должен оставить босса в воздухе.
	if new_state != State.AIR and _sprite != null:
		_sprite.position = SPRITE_HOME
	if new_state in [State.CHASE, State.ROAR, State.STUN, State.DOWNED, State.TRANSFORM]:
		velocity = Vector2.ZERO
		if _shape != null:
			_shape.set_deferred("disabled", false)
			_shadow.visible = true


func _physics_process(delta: float) -> void:
	if state == State.HIDDEN:
		return
	_time += delta
	_flash = maxf(_flash - delta, 0.0)
	match state:
		State.APPEAR:
			_do_appear()
		State.ROAR:
			_do_roar()
		State.CHASE:
			_do_chase(delta)
		State.SWIPE:
			_do_swipe()
		State.CROUCH:
			_do_crouch()
		State.AIR:
			_do_air()
		State.LAND:
			_do_land()
		State.QUAKE:
			_do_quake()
		State.TRANSFORM:
			_do_transform()
		State.STUN:
			_row("stun", int(_time * 10.0) % 4)
			if _time >= _stun_time:
				_pause = 0.25
				_set_state(State.CHASE)
		State.DOWNED:
			_row("downed", int(_time * 5.0) % 4)
		State.EXECUTED:
			_row("downed", int(_time * 2.0) % 4)
		State.DYING:
			_row("death", mini(int(_time / 0.2), 9))
			if _time >= 2.2:
				_set_state(State.DEAD)
				_shadow.visible = false
				z_index = -2
				died.emit()
	_update_tint()
	_push_player()


func _update_tint() -> void:
	var tint := Color.WHITE
	if _flash > 0.0:
		tint = Color(2.6, 2.3, 2.3)
	elif state == State.STUN:
		tint = Color(0.85, 0.95, 1.35)
	elif state == State.DOWNED:
		tint = Color.WHITE.lerp(Color(1.7, 1.0, 2.2), 0.5 + 0.5 * sin(_time * 6.0))
	_sprite.modulate = tint
	_marks.queue_redraw()


func _draw_marks() -> void:
	# Звёздочки при оглушении и знак судьбы над поверженным боссом.
	if state == State.STUN:
		for i in 3:
			var a := _time * 7.0 + i * TAU / 3.0
			var at := Vector2(cos(a) * 24.0, -132.0 + sin(a) * 7.0)
			_marks.draw_rect(Rect2(at - Vector2(3.0, 1.0), Vector2(6.0, 2.0)), Color(1.0, 0.95, 0.6))
			_marks.draw_rect(Rect2(at - Vector2(1.0, 3.0), Vector2(2.0, 6.0)), Color(1.0, 0.95, 0.6))
	elif state == State.DOWNED:
		var y := -142.0 + sin(_time * 5.0) * 4.0
		var gem := PackedVector2Array([Vector2(0, y - 12), Vector2(8, y), Vector2(0, y + 12), Vector2(-8, y)])
		_marks.draw_colored_polygon(gem, Color(0.75, 0.35, 1.0, 0.9))
		_marks.draw_polyline(gem + PackedVector2Array([gem[0]]), Color(1.0, 0.92, 1.0), 1.5)


# --- состояния ---
func _do_appear() -> void:
	_row("appear", mini(int(_time / 0.26), 9))
	_player.add_shake(2.5)
	if _time >= 2.6:
		_shadow.visible = true
		_shape.set_deferred("disabled", false)
		_ring(110.0, 0.7)
		_set_state(State.ROAR)


func _do_roar() -> void:
	_face_player()
	_row("roar", mini(int(_time / 0.2), 5) if _time < 1.2 else 5)
	if _time < 1.0:
		_player.add_shake(3.5)
	if _time >= 1.4:
		_pause = 0.6
		_set_state(State.CHASE)


func _do_chase(delta: float) -> void:
	_face_player()
	if not _player.is_targetable():
		_row("idle", int(_time * 8.0))
		return
	var to := _to_player()
	var distance := to.length()
	_pause -= delta
	if distance > 70.0:
		var step: Vector2 = to.normalized() * SPEED[phase] * Vector2(1.0, 0.8)
		# Босс не сходит с острова.
		velocity = step if _on_ground(global_position + step * 0.25) else Vector2.ZERO
		move_and_slide()
		_row("walk", int(_time * (12.0 if phase == 0 else 18.0)))
	else:
		velocity = Vector2.ZERO
		_row("idle", int(_time * 8.0))
	if _pause > 0.0:
		return
	if distance < 90.0:
		if randf() < 0.75 or _last_attack == "quake":
			_start_swipe(1 if phase == 0 else 2)
		else:
			_start_quake()
	elif distance > 110.0 or randf() < 0.02:
		if _last_attack == "leap" or randf() < 0.45:
			_start_quake()
		else:
			_start_leap(1 if phase == 0 else 2)


func _start_swipe(count: int) -> void:
	_chain = count - 1
	_done = false
	_last_attack = "swipe"
	_face_player()
	velocity = Vector2.ZERO
	_set_state(State.SWIPE)


func _do_swipe() -> void:
	var windup: float = SWIPE_WINDUP[phase]
	var recover: float = SWIPE_RECOVER[phase]
	if _time < windup:
		# В начале замаха босс ещё поворачивается за персонажем.
		if _time < windup * 0.65:
			_face_player()
		_row("swipe", mini(int(_time / windup * 4.0), 3))
	elif _time < windup + 0.18:
		_row("swipe", 4 if _time < windup + 0.08 else 5)
		var step := _aim * 150.0 * Vector2(1.0, 0.8)
		velocity = step if _on_ground(global_position + _aim * 24.0) else Vector2.ZERO
		move_and_slide()
		if not _done:
			_done = true
			var slash := Effect.new()
			slash.setup(Effect.Kind.MOON, 70.0, 0.22, _aim.angle())
			add_child(slash)
			slash.position = _aim * 26.0 + Vector2(0.0, -30.0)
			slash.modulate = Color(1.0, 0.72, 0.6) if phase == 1 else Color(0.9, 0.8, 1.0)
		var to := _to_player()
		if to.length() < SWIPE_REACH and (to.length() < 42.0 or absf(_aim.angle_to(to)) < 1.25):
			_player.take_damage(SWIPE_DAMAGE[phase], global_position)
	elif _time < windup + 0.18 + recover:
		_row("swipe", 6 if _time < windup + 0.18 + recover * 0.5 else 7)
	elif _chain > 0 and _player.is_targetable():
		_start_swipe(_chain)
	else:
		_pause = PAUSE[phase]
		_set_state(State.CHASE)


func _start_leap(count: int) -> void:
	_chain = count - 1
	_last_attack = "leap"
	_face_player()
	velocity = Vector2.ZERO
	_done = false
	_set_state(State.CROUCH)


func _do_crouch() -> void:
	var windup: float = LEAP_WINDUP[phase]
	_row("crouch", mini(int(_time / windup * 3.0), 2))
	# Метка показывает, куда босс приземлится.
	if not _done and _time >= windup * 0.45:
		_done = true
		_leap_from = global_position
		_leap_to = _free_spot(_player.global_position)
		var marker := Effect.new()
		marker.setup(Effect.Kind.MARKER, LEAP_RADIUS, windup * 0.55 + LEAP_TIME)
		_world.add_child(marker)
		marker.global_position = _leap_to
		_aim = (_leap_to - _leap_from).normalized()
		_pick_view(_aim)
	if _time >= windup:
		_shape.set_deferred("disabled", true)
		_set_state(State.AIR)


func _do_air() -> void:
	var t := clampf(_time / LEAP_TIME, 0.0, 1.0)
	_row("air", mini(int(t * 4.0), 3))
	global_position = _leap_from.lerp(_leap_to, t)
	_sprite.position = SPRITE_HOME + Vector2(0.0, -sin(t * PI) * 120.0)
	_shadow.scale = Vector2.ONE * (1.0 - 0.45 * sin(t * PI))
	if t >= 1.0:
		_shadow.scale = Vector2.ONE
		_shape.set_deferred("disabled", false)
		_set_state(State.LAND)
		_player.add_shake(9.0)
		_ring(LEAP_RADIUS * 1.7, 0.5)
		if _to_player().length() < LEAP_RADIUS:
			_player.take_damage(LEAP_DAMAGE[phase], global_position)
		if phase == 1:
			for i in 8:
				_rock(global_position + Vector2.from_angle(i * TAU / 8.0) * Vector2(88.0, 62.0), 0.4)


func _do_land() -> void:
	var recover: float = LAND_RECOVER[phase]
	_row("land", mini(int(_time / recover * 3.0), 2))
	if _chain > 0 and _time >= recover * 0.55 and _player.is_targetable():
		_start_leap(_chain)
	elif _time >= recover:
		_pause = PAUSE[phase]
		_set_state(State.CHASE)


func _start_quake() -> void:
	_last_attack = "quake"
	_face_player()
	velocity = Vector2.ZERO
	_done = false
	_set_state(State.QUAKE)


func _do_quake() -> void:
	var windup: float = QUAKE_WINDUP[phase]
	if _time < windup:
		_row("quake", mini(int(_time / windup * 5.0), 4))
		return
	if not _done:
		_done = true
		_player.add_shake(11.0)
		_ring(130.0, 0.6)
		_spawn_quake_rocks()
	var after := _time - windup
	_row("quake", 5 if after < 0.3 else (6 if after < 0.6 else 7))
	if after < 0.7:
		_player.add_shake(3.0)
	if after >= (1.2 if phase == 0 else 0.85):
		_pause = PAUSE[phase]
		_set_state(State.CHASE)


func _spawn_quake_rocks() -> void:
	var to: Vector2 = _player.global_position - global_position
	var direction := to.normalized()
	# Дорожка камней в сторону персонажа.
	var count := 6 if phase == 0 else 8
	for i in count:
		_rock(global_position + direction * (52.0 + i * 34.0), 0.25 + i * 0.12)
	# Камни вокруг того места, где стоит персонаж.
	for i in (3 if phase == 0 else 5):
		var near := Vector2(randf_range(-70.0, 70.0), randf_range(-48.0, 48.0))
		_rock(_player.global_position + near, 0.8 + i * 0.14)
	if phase == 1:
		# Два расходящихся кольца.
		for i in 9:
			_rock(global_position + Vector2.from_angle(i * TAU / 9.0) * Vector2(78.0, 56.0), 0.45)
		for i in 13:
			_rock(global_position + Vector2.from_angle(i * TAU / 13.0 + 0.2) * Vector2(140.0, 100.0), 1.05)


func _do_transform() -> void:
	_face_player()
	_row("roar", int(_time * 8.0) % 4 + 1)
	_player.add_shake(4.0)
	if not _done and _time >= 1.2:
		_done = true
		phase = 1
		_sprite.texture = SHEETS[1]
		_flash = 0.35
		_player.add_shake(12.0)
		_ring(170.0, 0.7)
		_blood.burst(global_position, Vector2.UP, 40, 50.0, true)
		enraged.emit()
		# Рёв отбрасывает персонажа, если он слишком близко.
		if _to_player().length() < 90.0:
			_player.take_damage(8.0, global_position)
	if _time >= 2.2:
		_pause = 0.4
		_set_state(State.CHASE)


# --- помощники ---
func _row(anim: String, frame: int) -> void:
	var index := 0
	if anim == "appear":
		index = APPEAR_START + frame
	elif anim == "death":
		index = DEATH_START + frame
	else:
		var list: Array = FRAMES[anim]
		index = VIEWS.find(_view) * 54 + int(list[frame % list.size()])
	_sprite.region_rect = Rect2((index % COLUMNS) * CELL, (index / COLUMNS) * CELL, CELL, CELL)


func _face_player() -> void:
	var to := _to_player()
	if to.length() > 1.0:
		_aim = to.normalized()
		_pick_view(_aim)


func _pick_view(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y) * 0.8:
		_view = "left" if direction.x < 0.0 else "right"
	else:
		_view = "down" if direction.y >= 0.0 else "up"


## Вектор до персонажа с учётом того, что камера смотрит под углом.
func _to_player() -> Vector2:
	var to: Vector2 = _player.global_position - global_position
	to.y /= 0.8
	return to


func _on_ground(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, _walk_area)


## Есть ли в точке место для босса: земля и никаких камней или стен.
func is_free(point: Vector2) -> bool:
	for offset in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 14), Vector2(0, -18)]:
		if not _on_ground(point + offset):
			return false
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	query.shape = circle
	query.transform = Transform2D(0.0, point + Vector2(0.0, -6.0))
	query.collision_mask = 1
	var excluded: Array[RID] = [get_rid()]
	excluded.append(_player.get_rid())
	query.exclude = excluded
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _free_spot(wanted: Vector2) -> Vector2:
	for i in 12:
		var point := wanted.lerp(home, i / 12.0)
		if is_free(point):
			return point
	return home


func _rock(point: Vector2, delay: float) -> void:
	if not _on_ground(point):
		return
	var rock := Rock.new()
	_world.add_child(rock)
	rock.global_position = point
	rock.setup(delay, ROCK_DAMAGE[phase], _player)


func _ring(radius: float, time: float) -> void:
	var ring := Effect.new()
	ring.setup(Effect.Kind.RING, radius, time)
	_world.add_child(ring)
	ring.global_position = global_position


func _clear_hazards() -> void:
	if not is_inside_tree():
		return
	get_tree().call_group("hazard", "queue_free")
	get_tree().call_group("effects", "queue_free")


## Мягко отодвигает персонажа, чтобы он не стоял внутри босса.
func _push_player() -> void:
	if state in [State.APPEAR, State.AIR, State.EXECUTED, State.DYING, State.DEAD] or not _player.is_targetable():
		return
	var to := _to_player()
	var overlap := 40.0 - to.length()
	if overlap <= 0.0:
		return
	var push := (to.normalized() if to.length() > 0.5 else Vector2.DOWN) * overlap * Vector2(1.0, 0.8)
	if _on_ground(_player.global_position + push * 2.0):
		_player.move_and_collide(push)
