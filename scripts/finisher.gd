extends CanvasLayer
## Добивание в духе "режима судьбы": мир темнеет и становится фиолетовым,
## быстрые нажатия удара наполняют шкалу судьбы, затем падает призрачный клинок.

signal finished(multiplier: int)

enum Step { INTRO, MASH, STRIKE, OUTRO }

const INTRO_TIME := 1.1
const MASH_TIME := 4.5
const STRIKE_TIME := 1.1
const OUTRO_TIME := 1.8
## Сколько добавляет к шкале одно нажатие.
const PRESS_VALUE := 0.075
## Во сколько раз камера приближается во время добивания.
const ZOOM_IN := 1.3
const Effect := preload("res://scripts/effect.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;
void fragment() {
	vec4 color = texture(screen_texture, SCREEN_UV);
	float grey = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	vec3 fate = vec3(grey) * vec3(0.82, 0.55, 1.2);
	float edge = distance(UV, vec2(0.5));
	vec3 result = mix(color.rgb, fate, amount * 0.85);
	result *= 1.0 - edge * edge * 1.5 * amount;
	COLOR = vec4(result, 1.0);
}
"""

var _player: Node2D
var _boss: Node2D
var _world: Node2D
var _step: Step = Step.INTRO
var _time := 0.0
var _gauge := 0.0
var _presses := 0
var _struck := false
var _flash := 0.0
var _material: ShaderMaterial
var _screen: Control
var _blade: Node2D
var _from := Vector2.ZERO
var _to := Vector2.ZERO


func start(player: Node2D, boss: Node2D, world: Node2D, walk_area: PackedVector2Array) -> void:
	_player = player
	_boss = boss
	_world = world
	layer = 1

	var tint := ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	tint.material = _material
	add_child(tint)

	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.draw.connect(_draw_screen)
	add_child(_screen)

	_blade = Node2D.new()
	_blade.z_index = 40
	_blade.draw.connect(_draw_blade)
	_world.add_child(_blade)
	_blade.global_position = _boss.global_position
	_blade.visible = false

	_player.start_cinematic()
	_boss.start_execution()
	# Персонаж встаёт сбоку от босса.
	_from = _player.global_position
	var side := 1.0 if _from.x >= _boss.global_position.x else -1.0
	_to = _boss.global_position + Vector2(side * 84.0, 6.0)
	if not Geometry2D.is_point_in_polygon(_to, walk_area):
		_to = _boss.global_position + Vector2(-side * 84.0, 6.0)
	if not Geometry2D.is_point_in_polygon(_to, walk_area):
		_to = _from


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(_flash - delta * 2.5, 0.0)
	var amount := 1.0
	var camera: Camera2D = _player.camera
	# Обычный зум берётся из настроек: их можно поменять и во время добивания.
	var zoom_normal: Vector2 = Vector2.ONE * _player.camera_zoom
	var zoom_close := zoom_normal * ZOOM_IN
	var focus: Vector2 = (_boss.global_position - _player.global_position) * 0.5 + Vector2(0.0, -16.0)
	match _step:
		Step.INTRO:
			var t := smoothstep(0.0, 1.0, _time / INTRO_TIME)
			amount = t
			_player.global_position = _from.lerp(_to, minf(t * 1.6, 1.0))
			_player.face_towards(_boss.global_position)
			camera.zoom = zoom_normal.lerp(zoom_close, t)
			_player.camera_focus = focus * t
			if _time >= INTRO_TIME:
				_next(Step.MASH)
				_blade.visible = true
		Step.MASH:
			_player.camera_focus = focus
			if Input.is_action_just_pressed("attack"):
				_press()
			if _time >= MASH_TIME or _gauge >= 1.0:
				_next(Step.STRIKE)
		Step.STRIKE:
			_player.camera_focus = focus
			if not _struck and _time >= 0.45:
				_strike()
			if _time >= STRIKE_TIME:
				_next(Step.OUTRO)
				_blade.visible = false
				_boss.die()
		Step.OUTRO:
			var t := smoothstep(0.0, 1.0, _time / OUTRO_TIME)
			amount = 1.0 - t
			camera.zoom = zoom_close.lerp(zoom_normal, t)
			_player.camera_focus = focus * (1.0 - t)
			if _time >= OUTRO_TIME:
				camera.zoom = zoom_normal
				_player.camera_focus = Vector2.ZERO
				_player.end_cinematic()
				_blade.queue_free()
				finished.emit(_multiplier())
				queue_free()
				return
	_material.set_shader_parameter("amount", amount)
	_blade.queue_redraw()
	_screen.queue_redraw()


func _next(step: Step) -> void:
	_step = step
	_time = 0.0


func _multiplier() -> int:
	return clampi(1 + int(_gauge * 4.0 + 0.001), 1, 5)


func _press() -> void:
	_presses += 1
	_gauge = minf(_gauge + PRESS_VALUE, 1.0)
	_player.face_towards(_boss.global_position)
	_player.cinematic_swing(_presses, false, _boss.global_position)
	var direction := Vector2.from_angle(randf() * TAU)
	_boss.execution_hit(direction, 14)
	_player.add_shake(4.0)
	_moon(randf_range(30.0, 55.0), randf() * TAU, 0.25)


func _strike() -> void:
	_struck = true
	_flash = 1.0
	_player.face_towards(_boss.global_position)
	_player.cinematic_swing(0, true, _boss.global_position)
	_player.add_shake(16.0)
	for i in 6:
		_boss.execution_hit(Vector2.from_angle(i * TAU / 6.0), 30)
	_moon(130.0, 0.0, 0.6)
	_moon(130.0, PI, 0.6)
	_moon(90.0, PI / 2.0, 0.5)


func _moon(radius: float, angle: float, time: float) -> void:
	var moon := Effect.new()
	moon.setup(Effect.Kind.MOON, radius, time, angle)
	_world.add_child(moon)
	moon.global_position = _boss.global_position + Vector2(0.0, -45.0)


## Огромный призрачный клинок над боссом: растёт вместе со шкалой.
func _draw_blade() -> void:
	var size := 0.55 + _gauge * 0.75
	var height := -170.0 + sin(_time * 5.0) * 4.0
	if _step == Step.STRIKE:
		height = lerpf(-210.0, -8.0, clampf((_time - 0.2) / 0.25, 0.0, 1.0))
	var tip := Vector2(0.0, height + 40.0 * size)
	var blade := PackedVector2Array([
		tip, tip + Vector2(-13, -24) * size, tip + Vector2(-11, -120) * size,
		tip + Vector2(11, -120) * size, tip + Vector2(13, -24) * size,
	])
	_blade.draw_colored_polygon(blade, Color(0.9, 0.88, 1.0, 0.75))
	_blade.draw_line(tip, tip + Vector2(0, -118) * size, Color(1, 1, 1, 0.95), 3.0)
	_blade.draw_rect(Rect2(tip + Vector2(-30, -128) * size, Vector2(60, 9) * size), Color(0.75, 0.5, 1.0, 0.85))
	_blade.draw_rect(Rect2(tip + Vector2(-4, -158) * size, Vector2(8, 30) * size), Color(0.6, 0.35, 0.9, 0.85))


func _draw_screen() -> void:
	var font := UiStyle.FONT
	var view := _screen.size
	if _flash > 0.0:
		_screen.draw_rect(Rect2(Vector2.ZERO, view), Color(1, 0.97, 1, _flash * 0.8))
	# Чёрные полосы, как в кино.
	var bar := 56.0 * (clampf(_time / 0.5, 0.0, 1.0) if _step == Step.INTRO else 1.0)
	if _step == Step.OUTRO:
		bar *= 1.0 - clampf(_time / OUTRO_TIME, 0.0, 1.0)
	_screen.draw_rect(Rect2(0, 0, view.x, bar), Color(0.04, 0.01, 0.07))
	_screen.draw_rect(Rect2(0, view.y - bar, view.x, bar), Color(0.04, 0.01, 0.07))
	match _step:
		Step.INTRO:
			_text(font, "РЕЖИМ СУДЬБЫ", 150.0, 52, Color(0.9, 0.75, 1.0, clampf(_time * 2.0, 0.0, 1.0)))
		Step.MASH:
			_text(font, "РВИ НИТЬ СУДЬБЫ!  Быстро жмите J / ЛКМ", 130.0, 30, Color(1, 0.95, 1))
			var width := 420.0
			var left := (view.x - width) / 2.0
			var y := view.y - 150.0
			_screen.draw_rect(Rect2(left - 3, y - 3, width + 6, 26), Color(0.1, 0.04, 0.16, 0.9))
			_screen.draw_rect(Rect2(left, y, width * _gauge, 20), Color(0.76, 0.4, 1.0))
			for i in range(1, 4):
				_screen.draw_rect(Rect2(left + width * i / 4.0 - 1, y, 2, 20), Color(1, 1, 1, 0.5))
			_screen.draw_rect(Rect2(left, y + 24, width * (1.0 - _time / MASH_TIME), 4), Color(1, 1, 1, 0.8))
			_text(font, "×%d" % _multiplier(), y - 18.0, 44 + int(_gauge * 16.0), Color(1.0, 0.85, 0.5))
		Step.OUTRO:
			var alpha := clampf((OUTRO_TIME - _time) * 2.0, 0.0, 1.0)
			_text(font, "СУДЬБА ИСПОЛНЕНА  ×%d" % _multiplier(), 150.0, 46, Color(1.0, 0.88, 0.6, alpha))


func _text(font: Font, text: String, y: float, font_size: int, color: Color) -> void:
	var at := Vector2(0.0, y)
	_screen.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, _screen.size.x, font_size, 10, Color(0.1, 0.02, 0.16, color.a))
	_screen.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, _screen.size.x, font_size, color)
