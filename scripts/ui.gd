extends CanvasLayer
## Подсказки по управлению и экран возрождения.

signal respawn_requested

const UiStyle := preload("res://scripts/ui_style.gd")

@onready var death_screen: Control = $DeathScreen
@onready var respawn_button: Button = $DeathScreen/Center/Panel/Margin/Box/RespawnButton


func _ready() -> void:
	death_screen.visible = false
	respawn_button.pressed.connect(_respawn)
	_apply_style()


## Экран смерти и подсказка в том же стиле, что и меню.
func _apply_style() -> void:
	var theme := UiStyle.theme()
	var hint: Label = $Hint
	hint.theme = theme
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", UiStyle.MUTED)
	hint.add_theme_color_override("font_outline_color", UiStyle.OUTLINE)
	death_screen.theme = theme
	death_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	(death_screen as ColorRect).color = Color(0.05, 0.04, 0.01, 0.62)
	var panel: PanelContainer = $DeathScreen/Center/Panel
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	var title: Label = $DeathScreen/Center/Panel/Margin/Box/Title
	title.add_theme_color_override("font_color", UiStyle.GOLD)
	for state in ["normal", "hover", "pressed"]:
		respawn_button.add_theme_stylebox_override(state, theme.get_stylebox(state, "Button"))


func set_hints(shown: bool) -> void:
	($Hint as Label).visible = shown


func show_death_screen(title: String = "") -> void:
	if title != "":
		var label: Label = $DeathScreen/Center/Panel/Margin/Box/Title
		label.text = title
	death_screen.visible = true
	death_screen.modulate.a = 0.0
	create_tween().tween_property(death_screen, "modulate:a", 1.0, 0.35)
	respawn_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not death_screen.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_respawn()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_respawn()


func _respawn() -> void:
	if not death_screen.visible:
		return
	death_screen.visible = false
	respawn_button.release_focus()
	respawn_requested.emit()
