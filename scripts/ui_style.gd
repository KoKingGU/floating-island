extends RefCounted
## Оформление интерфейса в стиле руин: каменные рамки с мхом и золотистым кантом.
## Все картинки лежат в assets/ui.

const FONT: Font = preload("res://assets/ui/font.ttf")

const TEXT := Color(0.95, 0.91, 0.76)
const GOLD := Color(0.97, 0.80, 0.42)
const MUTED := Color(0.72, 0.74, 0.55)
const OUTLINE := Color(0.05, 0.08, 0.03)


## Растягиваемая рамка: углы не искажаются, края повторяются.
static func box(name: String, margin_x: float, margin_y: float,
		content_x: float = -1.0, content_y: float = -1.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/%s.png" % name)
	style.texture_margin_left = margin_x
	style.texture_margin_right = margin_x
	style.texture_margin_top = margin_y
	style.texture_margin_bottom = margin_y
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	if content_x >= 0.0:
		style.content_margin_left = content_x
		style.content_margin_right = content_x
	if content_y >= 0.0:
		style.content_margin_top = content_y
		style.content_margin_bottom = content_y
	return style


static func panel() -> StyleBoxTexture:
	return box("panel", 36.0, 36.0, 44.0, 36.0)


static func plate() -> StyleBoxTexture:
	return box("plate", 20.0, 20.0, 22.0, 12.0)


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = FONT
	result.default_font_size = 20

	result.set_color("font_color", "Label", TEXT)
	result.set_color("font_outline_color", "Label", OUTLINE)
	result.set_constant("outline_size", "Label", 6)

	result.set_stylebox("panel", "PanelContainer", panel())

	result.set_stylebox("normal", "Button", box("button", 30.0, 21.0, 34.0, 12.0))
	result.set_stylebox("hover", "Button", box("button_hover", 30.0, 21.0, 34.0, 12.0))
	result.set_stylebox("pressed", "Button", box("button_pressed", 30.0, 21.0, 34.0, 12.0))
	result.set_stylebox("focus", "Button", box("button_focus", 12.0, 12.0))
	result.set_color("font_color", "Button", TEXT)
	result.set_color("font_hover_color", "Button", Color(1.0, 0.95, 0.72))
	result.set_color("font_focus_color", "Button", Color(1.0, 0.95, 0.72))
	result.set_color("font_pressed_color", "Button", GOLD)
	result.set_color("font_hover_pressed_color", "Button", GOLD)
	result.set_color("font_outline_color", "Button", OUTLINE)
	result.set_constant("outline_size", "Button", 6)

	result.set_stylebox("slider", "HSlider", box("slider_track", 9.0, 9.0, 0.0, 12.0))
	result.set_stylebox("grabber_area", "HSlider", box("slider_fill", 9.0, 9.0, 0.0, 12.0))
	result.set_stylebox("grabber_area_highlight", "HSlider", box("slider_fill", 9.0, 9.0, 0.0, 12.0))
	result.set_icon("grabber", "HSlider", load("res://assets/ui/grabber.png"))
	result.set_icon("grabber_highlight", "HSlider", load("res://assets/ui/grabber_hover.png"))
	return result


## Текст с обводкой для интерфейса, который рисуется кодом.
static func text(canvas: CanvasItem, at: Vector2, line: String, size: int, color: Color = TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var outline := Color(OUTLINE, color.a)
	canvas.draw_string_outline(FONT, at, line, align, width, size, 6, outline)
	canvas.draw_string(FONT, at, line, align, width, size, color)
