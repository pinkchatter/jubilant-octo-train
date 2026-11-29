class_name UiKit
extends RefCounted
## Shared look for the code-built UI.

const ACCENT := Color(1.0, 0.64, 0.28)
const TEXT := Color(0.95, 0.93, 0.88)
const MUTED := Color(0.72, 0.7, 0.66)
const PANEL := Color(0.06, 0.06, 0.08, 0.9)


static func panel_style(color := PANEL, radius := 10, margin := 20) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(1.0, 1.0, 1.0, 0.1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func panel() -> PanelContainer:
	var container := PanelContainer.new()
	container.add_theme_stylebox_override(&"panel", panel_style())
	return container


static func label(text: String, size := 18, color := TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override(&"font_size", size)
	node.add_theme_color_override(&"font_color", color)
	node.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	return node


static func button(text: String, min_size := Vector2(200, 44)) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = min_size
	node.add_theme_font_size_override(&"font_size", 18)
	node.add_theme_color_override(&"font_color", TEXT)
	node.add_theme_stylebox_override(&"normal", _button_style(Color(0.17, 0.17, 0.21)))
	node.add_theme_stylebox_override(&"hover", _button_style(Color(0.28, 0.25, 0.24)))
	node.add_theme_stylebox_override(&"pressed", _button_style(ACCENT.darkened(0.4)))
	var focus := _button_style(Color(0.0, 0.0, 0.0, 0.0))
	focus.border_color = ACCENT
	focus.set_border_width_all(2)
	node.add_theme_stylebox_override(&"focus", focus)
	return node


static func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	return style
