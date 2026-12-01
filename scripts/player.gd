extends CharacterBody2D
## Персонаж: ходьба, бег, кувырок, удары (обычные и усиленные), здоровье,
## выносливость, получение урона, падение и возрождение.
## Точка (0, 0) узла — это ступни персонажа.

signal fell_down
signal died

enum State { NORMAL, ATTACKING, ROLLING, FALLING, DEAD, SPAWNING, CHARGING, HURT, CINEMATIC, DYING }

@export_group("Здоровье и выносливость")
@export var max_hp := 100.0
@export var max_stamina := 100.0
## Сколько выносливости восстанавливается в секунду и через сколько секунд после траты.
@export var stamina_regen := 32.0
@export var stamina_delay := 0.7
@export var run_cost := 14.0
@export var roll_cost := 22.0
@export var charged_cost := 30.0
## Неуязвимость после полученного удара.
@export var hurt_grace := 0.8

@export_group("Усиленный удар")
## Сколько держать кнопку удара до полного заряда.
@export var charge_time := 0.7
## Нажатие короче этого времени считается обычным ударом.
@export var tap_time := 0.16
@export var charge_walk_speed := 40.0

@export_group("Камера")
## Приближение камеры: меньше — видно больше карты. Заменяет Zoom у Camera2D.
## При запуске берётся из настроек игрока (меню «Настройки»).
@export var camera_zoom := 1.3
## Доля тряски камеры от 0 до 1 (тоже из настроек).
var shake_scale := 1.0

@export_group("Движение")

@export var walk_speed := 110.0
@export var run_speed := 175.0
@export var acceleration := 900.0
## Движение по вертикали чуть медленнее: камера смотрит на остров под углом.
@export var vertical_factor := 0.8
@export var fall_gravity := 650.0
@export var fall_time := 1.2
## Скорость кувырка в начале и в конце, и пауза перед следующим.
@export var roll_start_speed := 270.0
@export var roll_end_speed := 110.0
@export var roll_cooldown := 0.25
## Сколько секунд после удара можно нажать снова, чтобы продолжить серию.
@export var combo_window := 0.35
## Сила тряски камеры при усиленном ударе (0 — выключить).
@export var heavy_shake := 5.0

const Weapons := preload("res://scripts/weapons.gd")
const ThrownAxe := preload("res://scripts/thrown_axe.gd")
const Lightning := preload("res://scripts/lightning.gd")
const Effect := preload("res://scripts/effect.gd")
## Сколько цифровых клавиш выбирают оружие.
const WEAPON_KEYS := 9

var hp := 100.0
var stamina := 100.0
## Оружие, которое есть у персонажа (по порядку цифровых клавиш), и то, что в руках.
var weapons: Array[String] = ["hands"]
var weapon := "hands"
## Задаются из main.gd.
var boss: Node2D
var blood: Node2D
var world: Node2D
## Сдвиг камеры во время добивания.
var camera_focus := Vector2.ZERO

var _regen_timer := 0.0
var _exhausted := false
var _grace := 0.0
var _hurt_timer := 0.0
var _charge_timer := 0.0
var _charge_step := 0
var _charged := false
var _hit_done := false
var _impact_done := false
## Описание текущего удара из weapons.gd.
var _attack_move := {}
var _previous_weapon := ""
var _thrown: Node2D
var _thrown_done := false
var _death_tween: Tween
var _combo_step := 0
var _combo_queued := false
var _combo_timer := 0.0
var _shake := 0.0

## true, пока персонаж уклоняется. Пригодится, когда появятся враги и урон.
var is_invulnerable := false
var _roll_direction := Vector2.DOWN
var _roll_timer := 0.0
var _cooldown_timer := 0.0

## Контур земли в глобальных координатах. Задаётся из main.gd.
var walk_area := PackedVector2Array()

var state: State = State.NORMAL
var facing := "down"
var _fall_velocity := Vector2.ZERO
var _fall_timer := 0.0
var _spin := 0.0

const SPRITE_HOME := Vector2(0, -30)
## Кадры нарисованы в двойном разрешении, поэтому спрайт уменьшен вдвое.
const SPRITE_SCALE := Vector2(0.5, 0.5)
## Порядок по часовой стрелке, начиная с "вправо" (так растёт угол в Godot).
const DIRECTIONS: Array[String] = [
	"right", "down_right", "down", "down_left",
	"left", "up_left", "up", "up_right",
]
## Сколько секунд ждать перед сменой диагонали на прямое направление.
const DIAGONAL_RELEASE_TIME := 0.07

var _release_timer := 0.0

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shadow: Polygon2D = $Shadow
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	hp = max_hp
	stamina = max_stamina
	set_camera_zoom(camera_zoom)
	_setup_input()
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.play("idle_down")


func _physics_process(delta: float) -> void:
	_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)
	_combo_timer = maxf(_combo_timer - delta, 0.0)
	_grace = maxf(_grace - delta, 0.0)
	_update_shake(delta)
	_update_stamina(delta)
	if state in [State.NORMAL, State.CHARGING]:
		_check_weapon_keys()
	match state:
		State.NORMAL:
			_move(delta)
		State.ATTACKING:
			_attack(delta)
		State.ROLLING:
			_roll(delta)
		State.FALLING:
			_fall(delta)
		State.CHARGING:
			_charge(delta)
		State.HURT:
			_hurt(delta)
	_update_tint()
	queue_redraw()


func _move(delta: float) -> void:
	if _wants_roll():
		_start_roll()
		return
	if Input.is_action_just_pressed("attack") and not _weapon_away():
		# Нажали вовремя — следующий удар серии, иначе серия начинается заново.
		_start_charge((_combo_step + 1) % _combo().size() if _combo_timer > 0.0 else 0)
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var wants_run := Input.is_action_pressed("run") and not _exhausted and input != Vector2.ZERO
	var speed := run_speed if wants_run else walk_speed
	var target := input * speed * Vector2(1.0, vertical_factor)
	velocity = velocity.move_toward(target, acceleration * delta)
	# Колонны, стены, башня и камни останавливают персонажа здесь.
	move_and_slide()

	if input != Vector2.ZERO:
		_update_facing(input, delta)

	var real_speed := get_real_velocity().length()
	if input != Vector2.ZERO and real_speed > 8.0:
		var running := wants_run and real_speed > walk_speed * 1.1
		if running:
			_spend(run_cost * delta)
		sprite.play(("run_" if running else "walk_") + facing)
		var base_speed := run_speed if running else walk_speed
		sprite.speed_scale = clampf(real_speed / base_speed, 0.6, 1.3)
	else:
		sprite.play("idle_" + facing)
		sprite.speed_scale = 1.0

	if not _is_ground(global_position):
		_start_fall()


func _update_facing(input: Vector2, delta: float) -> void:
	var sector := wrapi(roundi(input.angle() / (PI / 4.0)), 0, 8)
	var wanted := DIRECTIONS[sector]
	# Когда отпускают две клавиши, одна почти всегда отпускается чуть раньше.
	# Задержка не даёт персонажу в этот миг развернуться из диагонали.
	if facing.contains("_") and not wanted.contains("_") and wanted in facing.split("_"):
		_release_timer += delta
		if _release_timer < DIAGONAL_RELEASE_TIME:
			return
	_release_timer = 0.0
	facing = wanted


func _facing_vector() -> Vector2:
	return Vector2.from_angle(DIRECTIONS.find(facing) * PI / 4.0)


## Есть ли это оружие у персонажа.
func has_weapon(id: String) -> bool:
	return id in weapons


## Новое оружие сразу берётся в руки.
func add_weapon(id: String) -> void:
	if not has_weapon(id):
		weapons.append(id)
	equip(id)


func equip(id: String) -> void:
	if id == weapon or not has_weapon(id):
		return
	_previous_weapon = weapon
	weapon = id
	_combo_step = 0
	_combo_timer = 0.0
	_combo_queued = false
	if state == State.CHARGING:
		state = State.NORMAL


## Цифры выбирают оружие по номеру, Q возвращает предыдущее.
func _check_weapon_keys() -> void:
	for i in mini(weapons.size(), WEAPON_KEYS):
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			equip(weapons[i])
			return
	if Input.is_action_just_pressed("weapon_swap") and weapons.size() > 1:
		var next := _previous_weapon
		if next == weapon or not has_weapon(next):
			next = weapons[(weapons.find(weapon) + 1) % weapons.size()]
		equip(next)


func _combo() -> Array:
	return Weapons.DATA[weapon]["combo"]


func _anim_name(kind: String) -> String:
	return weapon + "_" + kind + "_" + facing


## Секира ещё летит — бить ею нечем.
func _weapon_away() -> bool:
	return weapon == "axe" and is_instance_valid(_thrown)


func _start_attack(step: int, charged: bool = false) -> void:
	# Перед ударом можно повернуться в сторону нажатых клавиш.
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input != Vector2.ZERO:
		_release_timer = DIAGONAL_RELEASE_TIME
		_update_facing(input, 0.0)

	state = State.ATTACKING
	_combo_step = step % _combo().size()
	_combo_queued = false
	_combo_timer = 0.0
	_charged = charged
	_attack_move = Weapons.DATA[weapon]["charged"] if charged else _combo()[_combo_step]
	_hit_done = false
	_impact_done = false
	_thrown_done = false
	# Обычные удары бесплатны, выносливость тратит только усиленный.
	if charged:
		_spend(charged_cost)
	# В прыжке персонажа нельзя задеть, пока он не ударит о землю.
	is_invulnerable = _attack_move.has("jump")
	velocity *= 0.3
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME
	sprite.play(_anim_name(_attack_move["anim"]))
	sprite.frame = 0


func _attack(delta: float) -> void:
	var airborne: bool = _attack_move.has("jump") and not _impact_done
	# Кувырком можно прервать удар (но не прыжок).
	if not airborne and _wants_roll():
		_start_roll()
		return

	var has_next := _combo_step < _combo().size() - 1 and not _charged
	# Нажатие во время удара запоминается.
	if has_next and Input.is_action_just_pressed("attack"):
		_combo_queued = true
	if _combo_queued and sprite.frame >= int(_attack_move["chain"]) and not _weapon_away():
		_continue_combo()
		return

	var direction := _facing_vector()
	var striking: bool = sprite.frame in _attack_move["strike"]
	# Выпад не должен сталкивать персонажа с обрыва.
	if striking and _is_ground(global_position + direction * 14.0):
		velocity = direction * float(_attack_move["lunge"]) * Vector2(1.0, vertical_factor)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, acceleration * 1.5 * delta)
	move_and_slide()

	match String(_attack_move["type"]):
		"melee":
			if striking:
				_try_hit()
		"throw":
			_update_throw()
		"area":
			if not _impact_done and sprite.frame >= int(_attack_move["impact"]):
				_impact()
	_update_jump()
	if not _is_ground(global_position):
		_start_fall()


## Бросок: на третьем кадре секира вылетает, рука ждёт её возвращения.
func _update_throw() -> void:
	if not _thrown_done and sprite.frame >= 2:
		_thrown_done = true
		var direction := _facing_vector()
		_thrown = ThrownAxe.new()
		world.add_child(_thrown)
		_thrown.global_position = global_position + direction * Vector2(18.0, 14.0)
		_thrown.setup(self, direction, boss, float(_attack_move["damage"]))
	if sprite.frame >= 4 and is_instance_valid(_thrown) and not _thrown.is_queued_for_deletion():
		sprite.frame = 4
		sprite.speed_scale = 0.0
	else:
		sprite.speed_scale = 1.0


## Картинка поднимается над землёй, а тень остаётся внизу.
func _update_jump() -> void:
	if not _attack_move.has("jump"):
		return
	var heights: Array = _attack_move["jump"]
	var now := mini(sprite.frame, heights.size() - 1)
	var after := mini(now + 1, heights.size() - 1)
	var height := lerpf(heights[now], heights[after], sprite.frame_progress)
	if _impact_done:
		height = 0.0
	sprite.position = SPRITE_HOME + Vector2(0.0, -height)


## Удар о землю по области; у усиленного от него расходятся молнии.
func _impact() -> void:
	_impact_done = true
	is_invulnerable = false
	var direction := _facing_vector()
	var center := global_position + direction * float(_attack_move["offset"]) * Vector2(1.0, vertical_factor)
	var radius := float(_attack_move["radius"])
	add_shake(float(_attack_move["shake"]))
	var ring := Effect.new()
	ring.setup(Effect.Kind.RING, radius, 0.45)
	world.add_child(ring)
	ring.global_position = center
	if boss != null and boss.can_be_hit():
		var to: Vector2 = boss.global_position - center
		to.y /= vertical_factor
		if to.length() <= radius + boss.hurt_radius:
			boss.take_hit(float(_attack_move["damage"]), direction, 0.0)
	if _attack_move.has("bolt_radius"):
		_spawn_lightning(center, float(_attack_move["bolt_radius"]), boss, float(_attack_move["bolt_damage"]))


func _spawn_lightning(at: Vector2, radius: float, target: Node2D, damage: float) -> void:
	var lightning := Lightning.new()
	lightning.setup(radius, target, damage)
	world.add_child(lightning)
	lightning.global_position = at


## Если кнопку всё ещё держат, следующий удар начинает заряжаться.
func _continue_combo() -> void:
	if Input.is_action_pressed("attack"):
		_start_charge(_combo_step + 1)
	else:
		_start_attack(_combo_step + 1)


func _try_hit() -> void:
	if _hit_done or boss == null or not boss.can_be_hit():
		return
	var to: Vector2 = boss.global_position - global_position
	to.y /= vertical_factor
	var distance: float = to.length() - boss.hurt_radius
	if distance > float(_attack_move["reach"]):
		return
	var half_arc := deg_to_rad(float(_attack_move["arc"])) * 0.5
	if distance > 6.0 and absf(_facing_vector().angle_to(to)) > half_arc:
		return
	if boss.take_hit(float(_attack_move["damage"]), to.normalized(), 0.0):
		_hit_done = true
		add_shake(float(_attack_move["shake"]))


func _start_charge(step: int) -> void:
	state = State.CHARGING
	_charge_step = step
	_charge_timer = 0.0
	_combo_queued = false
	is_invulnerable = false
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME


func _charge(delta: float) -> void:
	if _wants_roll():
		_start_roll()
		return
	_charge_timer += delta
	if not Input.is_action_pressed("attack"):
		if _charge_timer >= charge_time and stamina > 0.0:
			_start_attack(0, true)
		else:
			_start_attack(_charge_step)
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input * charge_walk_speed * Vector2(1.0, vertical_factor)
	move_and_slide()
	if input != Vector2.ZERO:
		_update_facing(input, delta)

	if _charge_timer < tap_time:
		sprite.play("idle_" + facing)
	else:
		# Поза замаха; кольцо под ногами показывает заряд (см. _draw).
		var pose: Array = Weapons.DATA[weapon]["pose"]
		sprite.animation = _anim_name(pose[0])
		sprite.pause()
		sprite.frame = pose[1]
	if not _is_ground(global_position):
		_start_fall()


## Кольцо заряда под ногами.
func _draw() -> void:
	if state != State.CHARGING or _charge_timer < tap_time:
		return
	var share := clampf(_charge_timer / charge_time, 0.0, 1.0)
	var color: Color = Weapons.DATA[weapon]["color"]
	var full := share >= 1.0 and stamina > 0.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, 19.0, -PI / 2.0, -PI / 2.0 + TAU * share, 40, Color(color, 0.95), 2.5)
	if full:
		for i in 6:
			var angle := _charge_timer * 5.0 + i * TAU / 6.0
			var out := Vector2.from_angle(angle)
			draw_line(out * 22.0, out * (28.0 + 5.0 * sin(_charge_timer * 30.0 + i)), color, 1.5)


func _spend(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_regen_timer = stamina_delay
	if stamina <= 0.0:
		_exhausted = true


func _update_stamina(delta: float) -> void:
	_regen_timer = maxf(_regen_timer - delta, 0.0)
	if _regen_timer <= 0.0 and not (state == State.CHARGING and _charge_timer >= tap_time):
		stamina = minf(stamina + stamina_regen * delta, max_stamina)
	if stamina >= 25.0:
		_exhausted = false


func _update_tint() -> void:
	if not state in [State.NORMAL, State.ATTACKING, State.ROLLING, State.CHARGING, State.HURT]:
		return
	var tint := Color.WHITE
	if state == State.HURT:
		tint = Color(2.0, 0.6, 0.6)
	elif state == State.CHARGING and _charge_timer >= charge_time and stamina > 0.0:
		tint = Color.WHITE.lerp(Color(1.8, 1.9, 2.3), 0.5 + 0.5 * sin(_charge_timer * 22.0))
	elif _grace > 0.0 and int(_grace * 14.0) % 2 == 0:
		tint = Color(1.0, 1.0, 1.0, 0.45)
	sprite.modulate = tint


## Урон от босса и камней. Возвращает true, если удар прошёл.
func take_damage(amount: float, from: Vector2) -> bool:
	if is_invulnerable or _grace > 0.0 or not is_targetable():
		return false
	hp = maxf(hp - amount, 0.0)
	var away := (global_position - from).normalized()
	if away == Vector2.ZERO:
		away = Vector2.DOWN
	blood.burst(global_position, away, 22, 28.0, false)
	add_shake(7.0)
	_combo_timer = 0.0
	is_invulnerable = false
	sprite.position = SPRITE_HOME
	if hp <= 0.0:
		_start_death(away)
		return true
	state = State.HURT
	_hurt_timer = 0.24
	_grace = hurt_grace
	velocity = away * 190.0 * Vector2(1.0, vertical_factor)
	sprite.speed_scale = 1.0
	sprite.play("hurt_" + facing)
	return true


## Можно ли сейчас атаковать персонажа.
func is_targetable() -> bool:
	return state in [State.NORMAL, State.ATTACKING, State.ROLLING, State.CHARGING, State.HURT]


func _hurt(delta: float) -> void:
	_hurt_timer -= delta
	velocity = velocity.move_toward(Vector2.ZERO, 800.0 * delta)
	# Отбрасывание не сталкивает с обрыва.
	if not _is_ground(global_position + velocity.normalized() * 12.0):
		velocity = Vector2.ZERO
	move_and_slide()
	if _hurt_timer <= 0.0:
		state = State.NORMAL


func _start_death(away: Vector2) -> void:
	state = State.DYING
	velocity = Vector2.ZERO
	shadow.visible = false
	sprite.modulate = Color.WHITE
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME
	sprite.play("death_" + facing)
	blood.burst(global_position, away, 40, 30.0, false)
	_death_tween = create_tween()
	_death_tween.tween_interval(0.35)
	_death_tween.tween_callback(blood.burst.bind(global_position, away, 24, 14.0, false))
	_death_tween.tween_interval(0.35)
	_death_tween.tween_callback(blood.pool.bind(global_position, 30.0, false))
	_death_tween.tween_interval(1.6)
	_death_tween.tween_callback(_finish_death)


func _finish_death() -> void:
	state = State.DEAD
	died.emit()


func set_camera_zoom(value: float) -> void:
	camera_zoom = value
	camera.zoom = Vector2(value, value)


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func face_towards(point: Vector2) -> void:
	var to := point - global_position
	facing = DIRECTIONS[wrapi(roundi(to.angle() / (PI / 4.0)), 0, 8)]


## Управление персонажем во время добивания.
func start_cinematic() -> void:
	state = State.CINEMATIC
	velocity = Vector2.ZERO
	is_invulnerable = true
	_charged = false
	_drop_thrown()
	sprite.modulate = Color.WHITE
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME
	sprite.play("idle_" + facing)


## Удар во время добивания тем оружием, что в руках. big — завершающий.
func cinematic_swing(index: int, big: bool, target_point: Vector2) -> void:
	var data: Dictionary = Weapons.DATA[weapon]
	var kinds: Array = data["finisher"]
	var move: Dictionary = data["charged"] if big else {}
	var kind: String = move["anim"] if big else kinds[index % kinds.size()]
	sprite.speed_scale = 1.0
	sprite.play(_anim_name(kind))
	sprite.frame = 1
	if big:
		# Молнии здесь только для красоты: добивание уже решено.
		if move.has("bolt_radius"):
			sprite.frame = int(move["impact"]) - 2
			_spawn_lightning(target_point, float(move["bolt_radius"]) * 1.25, null, 0.0)
		else:
			sprite.frame = 0


func end_cinematic() -> void:
	state = State.NORMAL
	is_invulnerable = false
	_charged = false
	_grace = 1.0
	sprite.play("idle_" + facing)


func _drop_thrown() -> void:
	if is_instance_valid(_thrown):
		_thrown.queue_free()
	_thrown = null


func _update_shake(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, 28.0 * delta)
	var jolt := _shake * shake_scale
	camera.offset = camera_focus + Vector2(randf_range(-jolt, jolt), randf_range(-jolt, jolt))


func _wants_roll() -> bool:
	return Input.is_action_just_pressed("dodge") and _cooldown_timer <= 0.0 and stamina > 0.0


func _start_roll() -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input != Vector2.ZERO:
		_release_timer = DIAGONAL_RELEASE_TIME
		_update_facing(input, 0.0)
		_roll_direction = input.normalized()
	else:
		_roll_direction = _facing_vector()
	state = State.ROLLING
	is_invulnerable = true
	_spend(roll_cost)
	_combo_timer = 0.0
	_roll_timer = 0.0
	sprite.position = SPRITE_HOME
	sprite.speed_scale = 1.0
	sprite.play("roll_" + facing)


func _roll(delta: float) -> void:
	_roll_timer += delta
	var frames := sprite.sprite_frames
	var anim := sprite.animation
	var duration := frames.get_frame_count(anim) / frames.get_animation_speed(anim)
	var t := clampf(_roll_timer / duration, 0.0, 1.0)
	var speed := lerpf(roll_start_speed, roll_end_speed, t)
	velocity = _roll_direction * speed * Vector2(1.0, vertical_factor)
	# Стены и камни останавливают и во время кувырка, а с обрыва можно упасть.
	move_and_slide()
	if not _is_ground(global_position):
		_start_fall()


func _end_action() -> void:
	if state == State.ROLLING:
		_cooldown_timer = roll_cooldown
	elif not _charged and _combo_step < _combo().size() - 1:
		# Нажатие уже запомнено, но кадр "chain" не успел обработаться.
		if _combo_queued:
			_continue_combo()
			return
		_combo_timer = combo_window
	is_invulnerable = false
	_charged = false
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME
	state = State.NORMAL
	sprite.play("idle_" + facing)


func _on_animation_finished() -> void:
	if state == State.ATTACKING or state == State.ROLLING:
		_end_action()


func _is_ground(point: Vector2) -> bool:
	if walk_area.is_empty():
		return true
	return Geometry2D.is_point_in_polygon(point, walk_area)


func _start_fall() -> void:
	state = State.FALLING
	sprite.modulate = Color.WHITE
	_fall_timer = 0.0
	is_invulnerable = false
	sprite.position = SPRITE_HOME
	# Если ниже по экрану есть земля, значит это дальний край острова:
	# персонаж должен скрыться ЗА островом.
	var behind := false
	for distance in [12.0, 24.0, 40.0, 60.0]:
		if _is_ground(global_position + Vector2(0.0, distance)):
			behind = true
			break
	if behind:
		z_index = -5  # ниже узла WalkArea (-4), но выше фона (-10)

	_fall_velocity = Vector2(velocity.x * 0.7, velocity.y * 0.35 - 90.0)
	_spin = 3.5 if velocity.x >= 0.0 else -3.5
	velocity = Vector2.ZERO
	shadow.visible = false
	sprite.speed_scale = 1.4
	sprite.play("fall")


func _fall(delta: float) -> void:
	# Двигается только картинка. Тело и камера остаются у края обрыва.
	_fall_timer += delta
	_fall_velocity.y += fall_gravity * delta
	sprite.position += _fall_velocity * delta
	sprite.rotation += _spin * delta
	var t := clampf(_fall_timer / fall_time, 0.0, 1.0)
	sprite.scale = SPRITE_SCALE * lerpf(1.0, 0.45, t)
	sprite.modulate.a = 1.0 - smoothstep(0.55, 1.0, t)
	if t >= 1.0:
		state = State.DEAD
		sprite.visible = false
		fell_down.emit()


func respawn(point: Vector2) -> void:
	state = State.SPAWNING
	if _death_tween:
		_death_tween.kill()
	hp = max_hp
	stamina = max_stamina
	is_invulnerable = false
	_exhausted = false
	_grace = 1.2
	_charged = false
	_combo_timer = 0.0
	camera_focus = Vector2.ZERO
	_drop_thrown()
	global_position = point
	velocity = Vector2.ZERO
	z_index = 0
	facing = "down"
	sprite.visible = true
	sprite.rotation = 0.0
	sprite.scale = SPRITE_SCALE
	sprite.speed_scale = 1.0
	sprite.position = SPRITE_HOME + Vector2(0.0, -90.0)
	sprite.modulate = Color(2.2, 2.0, 1.6, 0.0)
	sprite.play("idle_down")
	shadow.visible = true
	camera.reset_smoothing()

	var tween := create_tween()
	tween.tween_property(sprite, "position", SPRITE_HOME, 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(sprite, "modulate", Color.WHITE, 0.55)
	# Лёгкое приседание при приземлении.
	tween.tween_property(sprite, "scale", SPRITE_SCALE * Vector2(1.18, 0.82), 0.07)
	tween.parallel().tween_property(sprite, "position", SPRITE_HOME + Vector2(0.0, 6.0), 0.07)
	tween.tween_property(sprite, "scale", SPRITE_SCALE, 0.12)
	tween.parallel().tween_property(sprite, "position", SPRITE_HOME, 0.12)
	tween.tween_callback(func() -> void: state = State.NORMAL)


func _setup_input() -> void:
	# physical_keycode работает и при русской раскладке клавиатуры.
	_add_action("move_left", [KEY_A, KEY_LEFT], JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0)
	_add_action("move_right", [KEY_D, KEY_RIGHT], JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0)
	_add_action("move_up", [KEY_W, KEY_UP], JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0)
	_add_action("move_down", [KEY_S, KEY_DOWN], JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0)
	_add_action("run", [KEY_SHIFT], JOY_BUTTON_RIGHT_SHOULDER)
	_add_action("attack", [KEY_J], JOY_BUTTON_X)
	_add_action("dodge", [KEY_SPACE], JOY_BUTTON_B)
	_add_action("finisher", [KEY_E], JOY_BUTTON_Y)
	_add_action("weapon_swap", [KEY_Q], JOY_BUTTON_LEFT_SHOULDER)
	for i in WEAPON_KEYS:
		_add_action("weapon_%d" % (i + 1), [KEY_1 + i])
	if not InputMap.action_get_events("attack").any(func(e: InputEvent) -> bool: return e is InputEventMouseButton):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", click)


func _add_action(action: String, keys: Array, button: int = -1, axis: int = -1, axis_value: float = 0.0) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for key in keys:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event(action, key_event)
	if button >= 0:
		var button_event := InputEventJoypadButton.new()
		button_event.button_index = button as JoyButton
		InputMap.action_add_event(action, button_event)
	if axis >= 0:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis as JoyAxis
		motion.axis_value = axis_value
		InputMap.action_add_event(action, motion)
