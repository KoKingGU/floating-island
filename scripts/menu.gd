extends CanvasLayer
## Главное меню, пауза, настройки и список управления.
## Пока меню открыто, игра стоит на паузе. Создаётся из main.gd.

## Нажата кнопка «Играть» в главном меню.
signal started
## Меню открылось или закрылось.
signal toggled(open: bool)
## Изменились настройки.
signal settings_changed

const UiStyle := preload("res://scripts/ui_style.gd")
const Settings := preload("res://scripts/settings.gd")

const CONTROLS: Array = [
	["Идти", "WASD или стрелки"],
	["Бежать", "Shift"],
	["Удар", "J или левая кнопка мыши"],
	["Усиленный удар", "удерживать удар и отпустить"],
	["Уклонение", "Пробел"],
	["Выбор оружия", "1, 2"],
	["Быстрая смена оружия", "Q"],
	["Призыв босса и добивание", "E"],
	["Пауза", "Esc или P"],
]

var settings := Settings.new()
## true, пока открыто главное меню (до начала игры).
var at_start := false

var _root: Control
var _dim: ColorRect
var _pages := {}
var _page := "main"
var _title: Label
var _subtitle: Label
var _play: Button
var _to_title: Button
var _zoom: HSlider
var _zoom_value: Label
var _shake: HSlider
var _shake_value: Label
var _hints: Button
var _fullscreen: Button


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings.load_file()


func _ready() -> void:
	_root = Control.new()
	_root.theme = UiStyle.theme()
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	_build_main()
	_build_settings()
	_build_controls()
	_root.visible = false


## Главное меню при запуске игры.
func open_start() -> void:
	at_start = true
	_open()


## Меню паузы во время игры.
func open_pause() -> void:
	at_start = false
	_open()


func is_open() -> bool:
	return _root.visible


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	get_tree().paused = false
	toggled.emit(false)


## Кнопка «Играть» или «Продолжить».
func start_game() -> void:
	var first := at_start
	at_start = false
	close()
	if first:
		started.emit()


func _open() -> void:
	_root.visible = true
	get_tree().paused = true
	_title.text = "ПАРЯЩИЙ ОСТРОВ" if at_start else "ПАУЗА"
	_subtitle.visible = at_start
	_play.text = "Играть" if at_start else "Продолжить"
	_to_title.visible = not at_start
	_show_page("main")
	toggled.emit(true)


func _show_page(page: String) -> void:
	_page = page
	for key in _pages:
		(_pages[key] as Control).visible = key == page
	# В настройках фон светлее, чтобы был виден зум камеры.
	_dim.color = Color(0.02, 0.05, 0.02, 0.2 if page == "settings" else 0.6)
	var first: Control = {"main": _play, "settings": _zoom, "controls": _pages["controls"].get_meta("back")}[page]
	first.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		if not (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
			return
	elif event.physical_keycode != KEY_ESCAPE and event.physical_keycode != KEY_P:
		return
	if not is_open():
		open_pause()
	elif _page != "main":
		_show_page("main")
	elif not at_start:
		close()
	get_viewport().set_input_as_handled()


# --- построение страниц ---

## Страница — каменная рамка по центру экрана. Возвращает список для содержимого.
func _make_page(key: String, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(width, 0.0)
	center.add_child(frame)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	frame.add_child(list)
	_pages[key] = center
	return list


func _label(parent: Node, text: String, size: int, color: Color = UiStyle.TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Node, text: String, action: Callable, width: float = 340.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 54.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _gap(parent: Node, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size = Vector2(0.0, height)
	parent.add_child(space)


func _build_main() -> void:
	var list := _make_page("main", 520.0)
	_title = _label(list, "", 40, UiStyle.GOLD)
	_subtitle = _label(list, "руины над бездной", 18, UiStyle.MUTED)
	_gap(list, 8.0)
	_play = _button(list, "Играть", start_game)
	_button(list, "Настройки", _show_page.bind("settings"))
	_button(list, "Управление", _show_page.bind("controls"))
	_to_title = _button(list, "В главное меню", _restart)


## Игра начинается заново и открывается главное меню.
func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


## Строка настройки: название слева, элемент справа.
func _row(parent: Node, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var label := _label(row, title, 20, UiStyle.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	label.custom_minimum_size = Vector2(220.0, 0.0)
	return row


func _slider(parent: Node, title: String, from: float, to: float, step: float) -> Array:
	var row := _row(parent, title)
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.custom_minimum_size = Vector2(260.0, 40.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := _label(row, "", 20, UiStyle.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	value.custom_minimum_size = Vector2(70.0, 0.0)
	return [slider, value]


func _build_settings() -> void:
	var list := _make_page("settings", 680.0)
	_label(list, "НАСТРОЙКИ", 32, UiStyle.GOLD)
	_gap(list, 4.0)
	var zoom := _slider(list, "Зум камеры", Settings.ZOOM_MIN, Settings.ZOOM_MAX, 0.1)
	_zoom = zoom[0]
	_zoom_value = zoom[1]
	var shake := _slider(list, "Тряска камеры", 0.0, 1.0, 0.1)
	_shake = shake[0]
	_shake_value = shake[1]
	_hints = _button(_row(list, "Подсказки управления"), "", _toggle_hints, 260.0)
	_fullscreen = _button(_row(list, "Полный экран"), "", _toggle_fullscreen, 260.0)
	_gap(list, 4.0)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	list.add_child(buttons)
	_button(buttons, "По умолчанию", _reset_settings, 260.0)
	_button(buttons, "Назад", _show_page.bind("main"), 220.0)
	_refresh_settings()
	_zoom.value_changed.connect(func(value: float) -> void:
		settings.zoom = value
		_apply_settings())
	_shake.value_changed.connect(func(value: float) -> void:
		settings.shake = value
		_apply_settings())


func _build_controls() -> void:
	var list := _make_page("controls", 680.0)
	_label(list, "УПРАВЛЕНИЕ", 32, UiStyle.GOLD)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_child(grid)
	for line in CONTROLS:
		_label(grid, line[0], 18, UiStyle.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
		_label(grid, line[1], 18, UiStyle.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_gap(list, 4.0)
	(_pages["controls"] as Control).set_meta("back", _button(list, "Назад", _show_page.bind("main"), 260.0))


func _refresh_settings() -> void:
	_zoom.set_value_no_signal(settings.zoom)
	_shake.set_value_no_signal(settings.shake)
	_zoom_value.text = "%.1f" % settings.zoom
	_shake_value.text = "%d%%" % roundi(settings.shake * 100.0)
	_hints.text = "Показаны" if settings.hints else "Скрыты"
	var mode := DisplayServer.window_get_mode()
	_fullscreen.text = "Включён" if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else "Выключен"


func _apply_settings() -> void:
	_refresh_settings()
	settings.save_file()
	settings_changed.emit()


func _toggle_hints() -> void:
	settings.hints = not settings.hints
	_apply_settings()


func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_fullscreen.text = "Выключен" if full else "Включён"


func _reset_settings() -> void:
	settings.reset()
	_apply_settings()
