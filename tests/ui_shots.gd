extends SceneTree
## Снимки экранов интерфейса (нужен графический режим, не headless).
## Запуск: godot --path . --script res://tests/ui_shots.gd

const OUT := "res://build/shots"

var _main: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	# _ready срабатывает только после первого кадра.
	await process_frame
	await process_frame
	var menu: Node = _main.menu
	await _shot("1_title")
	menu._show_page("settings")
	await _shot("2_settings")
	menu._show_page("controls")
	await _shot("3_controls")
	menu._show_page("main")
	menu.start_game()
	_main._give_weapon("axe")
	_main._on_skull_summoned()
	await create_timer(4.0).timeout
	await _shot("4_game")
	menu.open_pause()
	await _shot("5_pause")
	menu.close()
	_main.ui.show_death_screen("Вы погибли")
	await create_timer(0.8).timeout
	await _shot("6_death")
	quit()


func _shot(name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("снимок ", name)
