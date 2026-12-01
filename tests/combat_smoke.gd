extends SceneTree
## Автопроверка боя для сборки на GitHub: бьёт босса каждым оружием,
## переключает оружие, делает добивание и возрождение.
## Запуск: godot --headless --path . --script res://tests/combat_smoke.gd

var _failed := false
var _main: Node
var _player: Node2D
var _boss: Node2D


func _initialize() -> void:
	_run()


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _wait(30)
	_player = _main.get_node("World/Player")
	_boss = _main.get_node("World/Boss")
	await _check_menu()
	_player.max_hp = 100000.0
	_player.hp = 100000.0
	var home := _player.global_position
	_main._on_skull_summoned()
	await _wait(30)

	# Руки: серия из четырёх ударов и усиленный.
	await _combo("hands", 4)
	await _charged("hands")

	_main._give_weapon("axe")
	_check(_player.weapon == "axe", "секира не взята в руки")
	await _combo("axe", 3)
	await _charged("axe")

	await _tap("weapon_1")
	_check(_player.weapon == "hands", "клавиша 1 не выбрала руки")
	await _tap("weapon_2")
	_check(_player.weapon == "axe", "клавиша 2 не выбрала секиру")
	await _tap("weapon_swap")
	_check(_player.weapon == "hands", "Q не вернула прошлое оружие")
	await _tap("weapon_swap")
	_check(_player.weapon == "axe", "Q не вернула секиру")

	# Кувырок посреди броска: секира должна вернуться сама.
	_player.stamina = _player.max_stamina
	_ready_boss()
	await _tap("attack")
	await _wait(30)
	await _tap("attack")
	await _wait(10)
	await _tap("dodge")
	await _wait(150)
	_check(not _player._weapon_away(), "брошенная секира не вернулась")

	# Добивание секирой.
	_ready_boss()
	_boss.hp = 1.0
	_boss.take_hit(10.0, Vector2.RIGHT, 0.0)
	await _wait(150)
	_check(_boss.is_downed(), "босс не упал")
	_player.global_position = _boss.global_position + Vector2(70.0, 0.0)
	await _wait(2)
	await _tap("finisher")
	for i in 30:
		await _tap("attack")
	await _wait(600)

	# Смерть и возрождение: оружие остаётся.
	_player.global_position = home
	_player._grace = 0.0
	_player.take_damage(1000000.0, home + Vector2(20.0, 0.0))
	await _wait(240)
	_main._on_respawn_requested()
	await _wait(90)
	_check(_player.has_weapon("axe"), "после возрождения пропала секира")

	print("COMBAT FAIL" if _failed else "COMBAT OK")
	quit(1 if _failed else 0)


## Главное меню, настройки и пауза.
func _check_menu() -> void:
	var menu: Node = _main.menu
	_check(menu.is_open() and paused, "при запуске не открылось главное меню")
	menu._show_page("settings")
	await process_frame
	menu._zoom.value = 2.0
	_check(is_equal_approx(_player.camera.zoom.x, 2.0), "зум из настроек не применился")
	var saved: RefCounted = menu.Settings.new()
	saved.load_file()
	_check(is_equal_approx(saved.zoom, 2.0), "настройки не сохранились")
	menu._reset_settings()
	_check(is_equal_approx(_player.camera.zoom.x, 1.3), "зум по умолчанию не вернулся")
	menu._show_page("controls")
	menu._show_page("main")
	menu.start_game()
	await _wait(2)
	_check(not menu.is_open() and not paused, "игра не началась")
	await _key(KEY_ESCAPE)
	_check(menu.is_open() and paused, "Esc не открыл паузу")
	await _key(KEY_ESCAPE)
	_check(not menu.is_open() and not paused, "Esc не закрыл паузу")


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


## Ставит живого босса справа от персонажа.
func _ready_boss() -> void:
	_boss.phase = 1
	_boss.hp = 600.0
	_boss._set_state(_boss.State.CHASE)
	_boss._pause = 1000.0
	_boss.global_position = _player.global_position + Vector2(52.0, 0.0)
	_player.face_towards(_boss.global_position)


func _combo(id: String, count: int) -> void:
	var start := _player.global_position
	for step in count:
		_player.global_position = start
		_ready_boss()
		await _tap("attack")
		await _wait(8)
		var kind := String(_player.sprite.animation)
		# Короткое окно серии: ждём конец удара и жмём снова.
		for i in 180:
			if _player.state == _player.State.NORMAL:
				break
			_boss._pause = 1000.0
			await physics_frame
		print(id, " удар ", step + 1, ": ", kind, ", урон ", 600.0 - _boss.hp)
		_check(kind.begins_with(id + "_"), "не та анимация: " + kind)
		_check(_boss.hp < 600.0, "удар не нанёс урона: " + kind)


func _charged(id: String) -> void:
	await _wait(60)
	_player.stamina = _player.max_stamina
	_ready_boss()
	Input.action_press("attack")
	await _wait(70)
	_ready_boss()
	Input.action_release("attack")
	for i in 120:
		_boss._pause = 1000.0
		await physics_frame
	print(id, " усиленный: урон ", 600.0 - _boss.hp)
	var expected := 90.0 if id == "axe" else 55.0
	_check(600.0 - _boss.hp >= expected - 0.1, "усиленный удар нанёс мало урона: " + id)


func _tap(action: String) -> void:
	await physics_frame
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failed = true
		print("ПРОВЕРКА НЕ ПРОЙДЕНА: ", text)
