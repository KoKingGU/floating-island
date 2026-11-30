extends CanvasLayer
## Подсказки по управлению и экран возрождения.

signal respawn_requested

@onready var death_screen: Control = $DeathScreen
@onready var respawn_button: Button = $DeathScreen/Center/Panel/Margin/Box/RespawnButton


func _ready() -> void:
	death_screen.visible = false
	respawn_button.pressed.connect(_respawn)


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
