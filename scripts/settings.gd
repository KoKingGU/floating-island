extends RefCounted
## Настройки игрока. Сохраняются в user://settings.cfg
## (в браузере — в памяти сайта, поэтому переживают перезагрузку страницы).

const PATH := "user://settings.cfg"
const SECTION := "settings"
const ZOOM_MIN := 1.0
const ZOOM_MAX := 2.5
const DEFAULT_ZOOM := 1.3
const DEFAULT_SHAKE := 1.0
const DEFAULT_HINTS := true

## Приближение камеры: меньше — видно больше карты.
var zoom := DEFAULT_ZOOM
## Сила тряски камеры от 0 до 1.
var shake := DEFAULT_SHAKE
## Показывать строку с подсказками по управлению.
var hints := DEFAULT_HINTS


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	zoom = clampf(float(file.get_value(SECTION, "zoom", DEFAULT_ZOOM)), ZOOM_MIN, ZOOM_MAX)
	shake = clampf(float(file.get_value(SECTION, "shake", DEFAULT_SHAKE)), 0.0, 1.0)
	hints = bool(file.get_value(SECTION, "hints", DEFAULT_HINTS))


func save_file() -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION, "zoom", zoom)
	file.set_value(SECTION, "shake", shake)
	file.set_value(SECTION, "hints", hints)
	file.save(PATH)


func reset() -> void:
	zoom = DEFAULT_ZOOM
	shake = DEFAULT_SHAKE
	hints = DEFAULT_HINTS
