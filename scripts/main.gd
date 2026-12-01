extends Node2D
## Связывает карту, персонажа, босса и интерфейс.

const Blood := preload("res://scripts/blood.gd")
const Boss := preload("res://scripts/boss.gd")
const Hud := preload("res://scripts/hud.gd")
const Finisher := preload("res://scripts/finisher.gd")
const WeaponItem := preload("res://scripts/weapon_item.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Skull := preload("res://scripts/skull.gd")
const Menu := preload("res://scripts/menu.gd")

## Где появляется босс (центр каменного круга). Можно вместо этого
## добавить в main.tscn узел Marker2D с именем BossSpawn.
const BOSS_SPOT := Vector2(776.0, 382.0)
## С какого расстояния можно начать добивание.
const FINISHER_DISTANCE := 125.0

@onready var walk_area: Polygon2D = $WalkArea
@onready var world: Node2D = $World
@onready var player = $World/Player
@onready var spawn_point: Marker2D = $SpawnPoint
@onready var debug_draw: Node2D = $DebugDraw
@onready var ui = $UI

var _boss: Boss
var _blood: Blood
var _hud: Hud
var _item: WeaponItem
var _skull: Skull
var menu: Menu
var _ground := PackedVector2Array()
var _finishing := false


func _ready() -> void:
	_ground = walk_area.global_transform * walk_area.polygon
	player.walk_area = _ground

	_blood = Blood.new()
	_blood.walk_area = _ground
	add_child(_blood)

	_boss = Boss.new()
	_boss.name = "Boss"
	world.add_child(_boss)
	var spot := BOSS_SPOT
	if has_node("BossSpawn"):
		spot = (get_node("BossSpawn") as Node2D).global_position
	_boss.setup(player, _blood, world, _ground, spot)
	_boss.died.connect(_on_boss_died)
	_boss.enraged.connect(func() -> void: _hud.show_message("Мутант впадает в ярость!"))

	_hud = Hud.new()
	_hud.player = player
	_hud.boss = _boss
	add_child(_hud)
	# Столб призыва стоит там, откуда вылезает босс.
	_skull = Skull.new()
	_skull.name = "SummonSkull"
	_skull.player = player
	world.add_child(_skull)
	_skull.global_position = spot
	_skull.summoned.connect(_on_skull_summoned)
	_skull.too_far.connect(func() -> void: _hud.show_message("Подойдите ближе к столбу", 1.5))

	# Экран возрождения должен быть поверх полосок и эффектов.
	ui.layer = 3

	player.boss = _boss
	player.blood = _blood
	player.world = world
	player.fell_down.connect(ui.show_death_screen.bind("Вы сорвались в пропасть"))
	player.died.connect(ui.show_death_screen.bind("Вы погибли"))
	ui.respawn_requested.connect(_on_respawn_requested)

	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	menu.started.connect(func() -> void:
		_hud.show_message("Коснитесь столба в каменном круге, чтобы призвать мутанта", 5.0))
	menu.settings_changed.connect(_apply_settings)
	# Пока открыто главное меню, полоски и подсказка не нужны.
	menu.toggled.connect(func(_open: bool) -> void: _update_overlay())
	_hud.menu_pressed.connect(menu.open_pause)
	# Камера должна менять зум и во время паузы.
	player.camera.process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_settings()
	menu.open_start()


func _apply_settings() -> void:
	player.set_camera_zoom(menu.settings.zoom)
	player.shake_scale = menu.settings.shake
	_update_overlay()


func _update_overlay() -> void:
	_hud.visible = not _finishing and not (menu.is_open() and menu.at_start)
	ui.set_hints(menu.settings.hints and not menu.is_open())


func _process(_delta: float) -> void:
	_hud.prompt = ""
	if _skull.can_press() and player.is_targetable():
		var distance := _skull.distance_to_player()
		if distance < Skull.KEY_DISTANCE:
			_hud.prompt = "E или щелчок по столбу — призвать мутанта"
		elif distance < Skull.CLICK_DISTANCE:
			_hud.prompt = "Щёлкните по столбу, чтобы призвать мутанта"

	if _boss.is_downed() and not _finishing and player.is_targetable():
		if player.global_position.distance_to(_boss.global_position) < FINISHER_DISTANCE:
			_hud.prompt = "E — ДОБИВАНИЕ"
			if Input.is_action_just_pressed("finisher"):
				_start_finisher()
		else:
			_hud.prompt = "Мутант повержен — подойдите и добейте"

	if is_instance_valid(_item) and _item.can_pick and player.is_targetable() \
			and player.global_position.distance_to(_item.global_position) < 26.0:
		_give_weapon(_item.weapon)
		_item.queue_free()
		_item = null


func _give_weapon(id: String) -> void:
	player.add_weapon(id)
	var title: String = Weapons.DATA[id]["name"]
	_hud.show_message("Получено: %s! Цифры — выбор оружия, Q — быстрая смена" % title, 5.0)


func _on_skull_summoned() -> void:
	# Второго босса призвать нельзя: только когда его нет или он убит.
	if not _boss.state in [Boss.State.HIDDEN, Boss.State.DEAD]:
		return
	_boss.reset()
	_boss.appear()
	_hud.show_message("Что-то поднимается из-под земли...", 2.5)


func _start_finisher() -> void:
	_finishing = true
	_hud.prompt = ""
	_hud.visible = false
	var finisher := Finisher.new()
	add_child(finisher)
	finisher.finished.connect(_on_finisher_finished)
	finisher.start(player, _boss, world, _ground)


func _on_finisher_finished(_multiplier: int) -> void:
	_finishing = false
	_update_overlay()


func _on_boss_died() -> void:
	_hud.show_message("Мутант убит!", 3.0)
	_skull.return_after(2.5)
	# Секира выпадает один раз: не нужна, если она уже у персонажа или лежит на земле.
	if player.has_weapon("axe") or is_instance_valid(_item):
		return
	_item = WeaponItem.new()
	world.add_child(_item)
	# Оружие падает перед тушей, на свободной земле.
	var landing := _boss.global_position
	for offset in [Vector2(0, 50), Vector2(-70, 20), Vector2(70, 20), Vector2(0, -45)]:
		if _boss.is_free(_boss.global_position + offset):
			landing = _boss.global_position + offset
			break
	_item.global_position = landing
	_item.setup("axe", _boss.global_position + Vector2(0.0, -50.0) - landing)


func _on_respawn_requested() -> void:
	if not _boss.state in [Boss.State.DYING, Boss.State.DEAD]:
		_boss.reset()
		_skull.return_after(0.0)
	player.respawn(spawn_point.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F1:
			debug_draw.visible = not debug_draw.visible
		elif event.physical_keycode == KEY_F2:
			# Для проверки: отнять у босса четверть здоровья.
			_boss.take_hit(Boss.MAX_HP * 0.25, Vector2.UP, 0.0)
		elif event.physical_keycode == KEY_F3:
			# Для проверки: сразу получить секиру.
			_give_weapon("axe")
