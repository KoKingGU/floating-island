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

## Урон, дальность и ширина дуги (в градусах) для каждого удара серии.
const KNIFE_STATS: Array[Dictionary] = [
	{"damage": 14.0, "reach": 46.0, "arc": 120.0},
	{"damage": 18.0, "reach": 62.0, "arc": 70.0},
	{"damage": 35.0, "reach": 60.0, "arc": 160.0},
]
const KNIFE_CHARGED := {"damage": 60.0, "reach": 72.0, "arc": 220.0}
const SWORD_STATS: Array[Dictionary] = [
	{"damage": 22.0, "reach": 74.0, "arc": 140.0},
	{"damage": 28.0, "reach": 98.0, "arc": 70.0},
	{"damage": 50.0, "reach": 90.0, "arc": 170.0},
]
const SWORD_CHARGED := {"damage": 40.0, "reach": 96.0, "arc": 220.0}
const WAVE_DAMAGE := 45.0
## Выносливость за каждый удар серии.
const ATTACK_COSTS: Array[float] = [10.0, 12.0, 18.0]
const Wave := preload("res://scripts/wave.gd")

## Серия из трёх ударов по порядку.
##   anim   — начало имени анимации;
##   strike — кадры, во время которых персонаж делает выпад;
##   lunge  — скорость выпада;
##   chain  — с этого кадра уже может начаться следующий удар;
##   power  — сила удара (пригодится, когда появятся враги).
const COMBO: Array[Dictionary] = [
	{"anim": "attack", "strike": [2, 3], "lunge": 70.0, "chain": 4, "power": 1.0},
	{"anim": "thrust", "strike": [2, 3], "lunge": 210.0, "chain": 4, "power": 1.2},
	{"anim": "heavy", "strike": [5, 6], "lunge": 130.0, "chain": 99, "power": 2.5},
]
## Номер кадра, в котором бьёт усиленный удар.
const HEAVY_IMPACT_FRAME := 6

var hp := 100.0
var stamina := 100.0
var has_sword := false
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
var _wave_done := false
var _swing_anim := ""
var _death_tween: Tween
## Сила текущего удара.
var attack_power := 1.0
var _combo_step := 0
var _combo_queued := false
var _combo_timer := 0.0
var _shake := 0.0

## true, пока персонаж уклоняется. Пригодится, когда появятся враги и урон.
var is_invulnerable := false
var _roll_direction := Vector2.DOWN
var _roll_timer := 0.0
var _cooldown_timer := 0.0
## Белый полумесяц удара. Создаётся кодом в _setup_slash().
var _slash: AnimatedSprite2D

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

const SLASH_TEXTURE: Texture2D = preload("res://assets/slash.png")
## Порядок строк в slash.png.
const SLASH_ROWS: Array[String] = [
	"down", "down_right", "right", "up_right",
	"up", "up_left", "left", "down_left",
]

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shadow: Polygon2D = $Shadow
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	hp = max_hp
	stamina = max_stamina
	_setup_input()
	_setup_slash()
	sprite.frame_changed.connect(_sync_slash)
	sprite.animation_finished.connect(_on_animation_finished)
	sprite.play("idle_down")


func _physics_process(delta: float) -> void:
	_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)
	_combo_timer = maxf(_combo_timer - delta, 0.0)
	_grace = maxf(_grace - delta, 0.0)
	_update_shake(delta)
	_update_stamina(delta)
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


func _move(delta: float) -> void:
	if _wants_roll():
		_start_roll()
		return
	if Input.is_action_just_pressed("attack") and stamina > 0.0:
		# Нажали вовремя — следующий удар серии, иначе серия начинается заново.
		_start_charge((_combo_step + 1) % COMBO.size() if _combo_timer > 0.0 else 0)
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


func _start_attack(step: int, charged: bool = false) -> void:
	# Перед ударом можно повернуться в сторону нажатых клавиш.
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input != Vector2.ZERO:
		_release_timer = DIAGONAL_RELEASE_TIME
		_update_facing(input, 0.0)

	state = State.ATTACKING
	_combo_step = step
	_combo_queued = false
	_combo_timer = 0.0
	_charged = charged
	_hit_done = false
	_wave_done = false
	_spend(charged_cost if charged else ATTACK_COSTS[step])
	attack_power = 4.0 if charged else float(COMBO[step]["power"])
	velocity *= 0.3
	sprite.speed_scale = 1.0
	# Усиленный удар начинается сразу со вспышки: замах уже сделан во время заряда.
	_show_swing(COMBO[step]["anim"], 4 if charged else 0)


## Запускает анимацию удара вместе с белым полумесяцем.
func _show_swing(kind: String, first_frame: int) -> void:
	var direction := _facing_vector()
	var size := 1.0
	if has_sword:
		size = 1.7 if _charged else 1.45
	elif _charged:
		size = 1.35
	_slash.animation = kind + "_" + facing
	_slash.scale = Vector2(size, size)
	_slash.position = Vector2(direction.x * 14.0 * size, -24.0 + direction.y * 10.0 * size)
	# При ударе "от камеры" эффект рисуется позади персонажа.
	_slash.show_behind_parent = direction.y < -0.1
	_slash.visible = true
	_swing_anim = _weapon_prefix() + kind + "_" + facing
	sprite.play(_swing_anim)
	sprite.frame = first_frame
	_slash.frame = first_frame


func _weapon_prefix() -> String:
	return "sword_" if has_sword else ""


func _attack(delta: float) -> void:
	# Кувырком можно прервать удар.
	if _wants_roll():
		_start_roll()
		return

	var hit: Dictionary = COMBO[_combo_step]
	var has_next := _combo_step < COMBO.size() - 1 and not _charged
	# Нажатие во время удара запоминается.
	if has_next and Input.is_action_just_pressed("attack"):
		_combo_queued = true
	if _combo_queued and sprite.frame >= int(hit["chain"]) and stamina > 0.0:
		_continue_combo()
		return

	var direction := _facing_vector()
	var strike: Array = hit["strike"]
	# Выпад не должен сталкивать персонажа с обрыва.
	if sprite.frame in strike and _is_ground(global_position + direction * 14.0):
		velocity = direction * float(hit["lunge"]) * Vector2(1.0, vertical_factor)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, acceleration * 1.5 * delta)
	move_and_slide()
	if sprite.frame in strike:
		_try_hit()
	if _charged and has_sword and not _wave_done and sprite.frame >= HEAVY_IMPACT_FRAME:
		_spawn_wave()
	if not _is_ground(global_position):
		_start_fall()


## Если кнопку всё ещё держат, следующий удар начинает заряжаться.
func _continue_combo() -> void:
	if Input.is_action_pressed("attack"):
		_start_charge(_combo_step + 1)
	else:
		_start_attack(_combo_step + 1)


func _try_hit() -> void:
	if _hit_done or boss == null or not boss.can_be_hit():
		return
	var stats: Dictionary
	if _charged:
		stats = SWORD_CHARGED if has_sword else KNIFE_CHARGED
	else:
		stats = SWORD_STATS[_combo_step] if has_sword else KNIFE_STATS[_combo_step]
	var to: Vector2 = boss.global_position - global_position
	to.y /= vertical_factor
	var distance: float = to.length() - boss.hurt_radius
	if distance > float(stats["reach"]):
		return
	var half_arc := deg_to_rad(float(stats["arc"])) * 0.5
	if distance > 6.0 and absf(_facing_vector().angle_to(to)) > half_arc:
		return
	if boss.take_hit(float(stats["damage"]), to.normalized(), 0.0):
		_hit_done = true
		add_shake(5.0 if _charged else 2.0)


## Усиленный удар мечом выпускает волну, летящую вперёд.
func _spawn_wave() -> void:
	_wave_done = true
	var wave := Wave.new()
	world.add_child(wave)
	var direction := _facing_vector()
	wave.global_position = global_position + direction * Vector2(30.0, 24.0)
	wave.setup(direction, boss, WAVE_DAMAGE)


func _start_charge(step: int) -> void:
	state = State.CHARGING
	_charge_step = step
	_charge_timer = 0.0
	_combo_queued = false
	_slash.visible = false
	sprite.speed_scale = 1.0


func _charge(delta: float) -> void:
	if _wants_roll():
		_start_roll()
		return
	_charge_timer += delta
	if not Input.is_action_pressed("attack"):
		if _charge_timer >= charge_time:
			_start_attack(COMBO.size() - 1, true)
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
		# Поза замаха и белые искры, собирающиеся вокруг оружия.
		sprite.animation = _weapon_prefix() + "heavy_" + facing
		sprite.pause()
		sprite.frame = 3
		var direction := _facing_vector()
		var full := _charge_timer >= charge_time
		_slash.animation = "heavy_" + facing
		_slash.frame = 1 + int(_charge_timer * (20.0 if full else 11.0)) % 4
		_slash.scale = Vector2.ONE * (1.35 if full else 1.0)
		_slash.position = Vector2(direction.x * 14.0, -24.0 + direction.y * 10.0)
		_slash.show_behind_parent = false
		_slash.visible = true
	if not _is_ground(global_position):
		_start_fall()


func _spend(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_regen_timer = stamina_delay
	if stamina <= 0.0:
		_exhausted = true


func _update_stamina(delta: float) -> void:
	_regen_timer = maxf(_regen_timer - delta, 0.0)
	if _regen_timer <= 0.0 and state != State.CHARGING:
		stamina = minf(stamina + stamina_regen * delta, max_stamina)
	if stamina >= 25.0:
		_exhausted = false


func _update_tint() -> void:
	if not state in [State.NORMAL, State.ATTACKING, State.ROLLING, State.CHARGING, State.HURT]:
		return
	var tint := Color.WHITE
	if state == State.HURT:
		tint = Color(2.0, 0.6, 0.6)
	elif state == State.CHARGING and _charge_timer >= charge_time:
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
	_slash.visible = false
	_combo_timer = 0.0
	if hp <= 0.0:
		_start_death(away)
		return true
	state = State.HURT
	_hurt_timer = 0.24
	_grace = hurt_grace
	velocity = away * 190.0 * Vector2(1.0, vertical_factor)
	sprite.speed_scale = 1.0
	sprite.play("idle_" + facing)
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
	sprite.modulate = Color(1.0, 0.75, 0.75)
	sprite.play("idle_down")
	sprite.pause()
	blood.burst(global_position, away, 40, 30.0, false)
	blood.pool(global_position, 26.0, false)
	var side := 1.0 if away.x >= 0.0 else -1.0
	_death_tween = create_tween()
	_death_tween.tween_property(sprite, "rotation", side * PI / 2.0, 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_death_tween.parallel().tween_property(sprite, "position", Vector2(side * 18.0, -10.0), 0.45)
	_death_tween.tween_interval(0.8)
	_death_tween.tween_callback(_finish_death)


func _finish_death() -> void:
	state = State.DEAD
	died.emit()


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
	_slash.visible = false
	sprite.modulate = Color.WHITE
	sprite.speed_scale = 1.0
	sprite.play("idle_" + facing)


func cinematic_swing(kind: String, big: bool) -> void:
	_charged = big
	_show_swing(kind, 4 if big else 1)


func end_cinematic() -> void:
	state = State.NORMAL
	is_invulnerable = false
	_charged = false
	_grace = 1.0
	_slash.visible = false
	sprite.play("idle_" + facing)


func give_sword() -> void:
	has_sword = true


func _update_shake(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, 28.0 * delta)
	camera.offset = camera_focus + Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))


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
	_slash.visible = false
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
	elif not _charged and _combo_step < COMBO.size() - 1:
		# Нажатие уже запомнено, но кадр "chain" не успел обработаться.
		if _combo_queued and stamina > 0.0:
			_continue_combo()
			return
		_combo_timer = combo_window
	is_invulnerable = false
	_charged = false
	_slash.visible = false
	state = State.NORMAL
	sprite.play("idle_" + facing)


func _on_animation_finished() -> void:
	if state == State.ATTACKING or state == State.ROLLING:
		_end_action()


func _setup_slash() -> void:
	# slash.png: кадр 160×160, по 8 строк (направлений) на каждый удар серии.
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for hit_index in COMBO.size():
		var hit_name: String = COMBO[hit_index]["anim"]
		for row in SLASH_ROWS.size():
			var anim: String = hit_name + "_" + SLASH_ROWS[row]
			frames.add_animation(anim)
			for column in 10:
				var atlas := AtlasTexture.new()
				atlas.atlas = SLASH_TEXTURE
				var y: int = (hit_index * SLASH_ROWS.size() + row) * 160
				atlas.region = Rect2(column * 160, y, 160, 160)
				frames.add_frame(anim, atlas)
	_slash = AnimatedSprite2D.new()
	_slash.name = "Slash"
	_slash.sprite_frames = frames
	_slash.visible = false
	add_child(_slash)


func _sync_slash() -> void:
	# Кадр эффекта всегда совпадает с кадром удара.
	if not state in [State.ATTACKING, State.CINEMATIC] or String(sprite.animation) != _swing_anim:
		return
	_slash.frame = sprite.frame
	if (_charged or _combo_step == COMBO.size() - 1) and sprite.frame == HEAVY_IMPACT_FRAME:
		add_shake(heavy_shake * (1.5 if _charged else 1.0))


func _is_ground(point: Vector2) -> bool:
	if walk_area.is_empty():
		return true
	return Geometry2D.is_point_in_polygon(point, walk_area)


func _start_fall() -> void:
	state = State.FALLING
	sprite.modulate = Color.WHITE
	_fall_timer = 0.0
	is_invulnerable = false
	_slash.visible = false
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
	_slash.visible = false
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
	if not InputMap.action_get_events("attack").any(func(e: InputEvent) -> bool: return e is InputEventMouseButton):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", click)


func _add_action(action: String, keys: Array, button: JoyButton, axis: int = -1, axis_value: float = 0.0) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for key in keys:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event(action, key_event)
	var button_event := InputEventJoypadButton.new()
	button_event.button_index = button
	InputMap.action_add_event(action, button_event)
	if axis >= 0:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis as JoyAxis
		motion.axis_value = axis_value
		InputMap.action_add_event(action, motion)
