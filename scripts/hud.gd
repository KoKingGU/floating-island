extends CanvasLayer
## Полоски здоровья и выносливости, здоровье босса, подсказки и сообщения.

const BOSS_NAME := "МУТАНТ-ПОЖИРАТЕЛЬ"
const Weapons := preload("res://scripts/weapons.gd")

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


func _ready() -> void:
	layer = 2
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.draw.connect(_draw_screen)
	add_child(_screen)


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
	var font := ThemeDB.fallback_font
	var view := _screen.size
	# Персонаж.
	_bar(Vector2(16, 50), Vector2(320, 18), player.hp / player.max_hp, _player_ghost, Color(0.78, 0.13, 0.18))
	_label(font, Vector2(24, 64), "ЗДОРОВЬЕ  %d" % ceili(player.hp), 13)
	var stamina: float = player.stamina / player.max_stamina
	var color := Color(0.46, 0.72, 0.34)
	if stamina < 0.2:
		color = Color(0.9, 0.6, 0.2).lerp(Color(0.6, 0.25, 0.1), 0.5 + 0.5 * sin(_time * 12.0))
	_bar(Vector2(16, 74), Vector2(260, 11), stamina, stamina, color)
	_draw_weapons(font)
	# Босс.
	if boss.is_active():
		var width := 620.0
		var left := (view.x - width) / 2.0
		var y := view.y - 48.0
		var rage: bool = boss.phase == 1
		var title := BOSS_NAME + ("  —  ЯРОСТЬ" if rage else "")
		var tint := Color(1.0, 0.6, 0.35) if rage else Color(0.96, 0.88, 1.0)
		_screen.draw_string_outline(font, Vector2(left, y - 8), title, HORIZONTAL_ALIGNMENT_CENTER, width, 20, 7, Color(0.1, 0.04, 0.1))
		_screen.draw_string(font, Vector2(left, y - 8), title, HORIZONTAL_ALIGNMENT_CENTER, width, 20, tint)
		var fill := Color(0.9, 0.34, 0.14) if rage else Color(0.62, 0.18, 0.4)
		_bar(Vector2(left, y), Vector2(width, 16), boss.hp / boss.max_hp, _boss_ghost, fill)
		_screen.draw_rect(Rect2(left + width / 2.0 - 1.0, y - 2.0, 2.0, 20.0), Color(1, 0.95, 0.85, 0.8))
	if prompt != "":
		var pulse := 0.75 + 0.25 * sin(_time * 7.0)
		_centered(font, prompt, view.y - 110.0, 30, Color(0.88, 0.65, 1.0, pulse))
	if _message_time > 0.0:
		_centered(font, _message, 170.0, 28, Color(1, 0.94, 0.82, clampf(_message_time * 2.0, 0.0, 1.0)))


## Ячейки оружия с номерами клавиш; выбранное подсвечено.
func _draw_weapons(font: Font) -> void:
	var cell := Vector2(52.0, 52.0)
	var current: String = player.weapon
	for i in player.weapons.size():
		var data: Dictionary = Weapons.DATA[player.weapons[i]]
		var at := Vector2(16.0 + i * (cell.x + 8.0), 94.0)
		var chosen: bool = player.weapons[i] == current
		var color: Color = data["color"]
		_screen.draw_rect(Rect2(at, cell), Color(0.13, 0.07, 0.11, 0.9 if chosen else 0.65))
		_screen.draw_texture_rect(data["icon"], Rect2(at + Vector2(2, 2), cell - Vector2(4, 4)), false,
				Color.WHITE if chosen else Color(0.6, 0.55, 0.6, 0.8))
		_screen.draw_rect(Rect2(at, cell), color if chosen else Color(0.45, 0.36, 0.42), false, 3.0 if chosen else 1.0)
		_label(font, at + Vector2(4.0, 14.0), str(i + 1), 13)
	var title: String = Weapons.DATA[current]["name"]
	if player.weapons.size() > 1:
		title += "   (Q — сменить)"
	_label(font, Vector2(16, 166), title, 15)


func _bar(at: Vector2, size: Vector2, share: float, ghost: float, color: Color) -> void:
	_screen.draw_rect(Rect2(at - Vector2(3, 3), size + Vector2(6, 6)), Color(0.13, 0.07, 0.11, 0.88))
	_screen.draw_rect(Rect2(at, Vector2(size.x * clampf(ghost, 0.0, 1.0), size.y)), Color(0.96, 0.82, 0.62))
	_screen.draw_rect(Rect2(at, Vector2(size.x * clampf(share, 0.0, 1.0), size.y)), color)


func _label(font: Font, at: Vector2, text: String, font_size: int) -> void:
	_screen.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.13, 0.06, 0.1))
	_screen.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 0.95, 0.88))


func _centered(font: Font, text: String, y: float, font_size: int, color: Color) -> void:
	var at := Vector2(0.0, y)
	_screen.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, _screen.size.x, font_size, 8, Color(0.12, 0.03, 0.14, color.a))
	_screen.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, _screen.size.x, font_size, color)
