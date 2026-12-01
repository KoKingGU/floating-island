extends CanvasLayer
## Полоски здоровья и выносливости, здоровье босса, подсказки и сообщения.

const BOSS_NAME := "МУТАНТ-ПОЖИРАТЕЛЬ"
const Weapons := preload("res://scripts/weapons.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const HEART: Texture2D = preload("res://assets/ui/heart.png")
const LEAF: Texture2D = preload("res://assets/ui/leaf.png")
const SLOT: Texture2D = preload("res://assets/ui/slot.png")
const SLOT_SELECTED: Texture2D = preload("res://assets/ui/slot_selected.png")

## Нажата кнопка меню в углу экрана.
signal menu_pressed

var player: Node2D
var boss: Node2D
## Подсказка действия внизу экрана (пустая строка — скрыта).
var prompt := ""

var _screen: Control
var _message := ""
var _message_time := 0.0
var _player_ghost := 1.0
var _boss_ghost := 1.0
var _time := 0.0
var _plate: StyleBox
var _frame: StyleBox
var _frame_gold: StyleBox


func _ready() -> void:
	layer = 2
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.draw.connect(_draw_screen)
	add_child(_screen)
	_plate = UiStyle.plate()
	_frame = UiStyle.box("bar", 8.0, 8.0)
	_frame_gold = UiStyle.box("bar_gold", 8.0, 8.0)

	var button := Button.new()
	button.text = "Меню  (Esc)"
	button.theme = UiStyle.theme()
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.add_theme_font_size_override("font_size", 16)
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -196.0
	button.offset_right = -14.0
	button.offset_top = 12.0
	button.offset_bottom = 58.0
	button.pressed.connect(func() -> void: menu_pressed.emit())
	add_child(button)


func show_message(text: String, time: float = 3.0) -> void:
	_message = text
	_message_time = time


func _process(delta: float) -> void:
	_time += delta
	_message_time = maxf(_message_time - delta, 0.0)
	if player != null:
		var share: float = player.hp / player.max_hp
		_player_ghost = share if share > _player_ghost else move_toward(_player_ghost, share, delta * 0.35)
	if boss != null:
		var share: float = boss.hp / boss.max_hp
		_boss_ghost = share if share > _boss_ghost else move_toward(_boss_ghost, share, delta * 0.2)
	_screen.queue_redraw()


func _draw_screen() -> void:
	if player == null or boss == null:
		return
	var view := _screen.size
	_draw_status()
	# Босс.
	if boss.is_active():
		var width := 620.0
		var left := (view.x - width) / 2.0
		var y := view.y - 70.0
		var rage: bool = boss.phase == 1
		var title := BOSS_NAME + ("  —  ЯРОСТЬ" if rage else "")
		var tint := Color(1.0, 0.62, 0.35) if rage else UiStyle.GOLD
		_screen.draw_style_box(_plate, Rect2(left - 22.0, y - 40.0, width + 44.0, 72.0))
		UiStyle.text(_screen, Vector2(left, y - 10.0), title, 20, tint, HORIZONTAL_ALIGNMENT_CENTER, width)
		var fill := Color(0.85, 0.34, 0.12) if rage else Color(0.62, 0.16, 0.22)
		_bar(Rect2(left, y, width, 20.0), boss.hp / boss.max_hp, _boss_ghost, fill, _frame_gold)
		_screen.draw_rect(Rect2(left + width / 2.0 - 1.0, y + 3.0, 2.0, 14.0), UiStyle.GOLD)
	if prompt != "":
		var pulse := 0.75 + 0.25 * sin(_time * 7.0)
		_banner(prompt, view.y - 150.0, 26, Color(UiStyle.GOLD, pulse), 1.0)
	if _message_time > 0.0:
		var alpha := clampf(_message_time * 2.0, 0.0, 1.0)
		_banner(_message, 176.0, 22, Color(UiStyle.TEXT, alpha), alpha)


## Здоровье, выносливость и оружие в левом верхнем углу.
func _draw_status() -> void:
	var current: String = player.weapon
	var slots: int = player.weapons.size()
	_screen.draw_style_box(_plate, Rect2(10.0, 10.0, 378.0, 180.0))
	_screen.draw_texture(HEART, Vector2(26.0, 30.0))
	_bar(Rect2(52.0, 28.0, 316.0, 22.0), player.hp / player.max_hp, _player_ghost, Color(0.72, 0.15, 0.13), _frame)
	UiStyle.text(_screen, Vector2(52.0, 44.0), "%d / %d" % [ceili(player.hp), ceili(player.max_hp)], 13,
			UiStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 316.0)
	_screen.draw_texture(LEAF, Vector2(26.0, 56.0))
	var stamina: float = player.stamina / player.max_stamina
	var color := Color(0.46, 0.66, 0.2)
	if stamina < 0.2:
		color = Color(0.9, 0.6, 0.2).lerp(Color(0.6, 0.25, 0.1), 0.5 + 0.5 * sin(_time * 12.0))
	_bar(Rect2(52.0, 56.0, 260.0, 18.0), stamina, stamina, color, _frame)
	# Ячейки оружия с номерами клавиш; выбранное подсвечено.
	for i in slots:
		var data: Dictionary = Weapons.DATA[player.weapons[i]]
		var at := Vector2(26.0 + i * 66.0, 82.0)
		var chosen: bool = player.weapons[i] == current
		_screen.draw_texture(SLOT_SELECTED if chosen else SLOT, at)
		_screen.draw_texture_rect(data["icon"], Rect2(at + Vector2(6.0, 6.0), Vector2(48.0, 48.0)), false,
				Color.WHITE if chosen else Color(0.65, 0.65, 0.6, 0.8))
		UiStyle.text(_screen, at + Vector2(7.0, 18.0), str(i + 1), 13, UiStyle.GOLD)
	var title: String = Weapons.DATA[current]["name"]
	if slots > 1:
		title += "   ·   Q — сменить"
	UiStyle.text(_screen, Vector2(26.0, 168.0), title, 15)


## Полоска в каменной оправе; светлый «след» показывает недавний урон.
func _bar(area: Rect2, share: float, ghost: float, color: Color, frame: StyleBox) -> void:
	_screen.draw_style_box(frame, area)
	var inner := area.grow(-5.0)
	_screen.draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(ghost, 0.0, 1.0), inner.size.y)),
			Color(0.93, 0.82, 0.52))
	var filled := Vector2(inner.size.x * clampf(share, 0.0, 1.0), inner.size.y)
	_screen.draw_rect(Rect2(inner.position, filled), color)
	_screen.draw_rect(Rect2(inner.position, Vector2(filled.x, 3.0)), color.lightened(0.28))


## Надпись по центру на каменной табличке.
func _banner(line: String, y: float, size: int, color: Color, alpha: float) -> void:
	var width := UiStyle.FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var left := (_screen.size.x - width) / 2.0
	var area := Rect2(left - 30.0, y - size - 14.0, width + 60.0, size + 34.0)
	# Табличка плавно гаснет вместе с текстом.
	var board := UiStyle.plate()
	board.modulate_color = Color(1.0, 1.0, 1.0, alpha)
	_screen.draw_style_box(board, area)
	UiStyle.text(_screen, Vector2(left, y), line, size, color)
