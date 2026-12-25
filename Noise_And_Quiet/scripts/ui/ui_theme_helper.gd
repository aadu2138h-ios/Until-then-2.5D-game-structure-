extends RefCounted

## Shared StyleBox and typography helpers for 1280x720 Until-Then-inspired UI panels and buttons.

const COL_BG_DARK := Color(0.055, 0.065, 0.105, 0.92)
const COL_BG_MID := Color(0.095, 0.110, 0.165, 0.94)
const COL_BORDER_MUTED := Color(0.38, 0.43, 0.56, 0.88)
const COL_BORDER_AMBER := Color(0.95, 0.75, 0.40, 0.95)
const COL_TEXT_MAIN := Color(0.95, 0.93, 0.89, 1.0)
const COL_TEXT_DIM := Color(0.70, 0.73, 0.80, 1.0)
const COL_TEXT_AMBER := Color(0.98, 0.78, 0.42, 1.0)
const COL_TEXT_CRIMSON := Color(0.96, 0.34, 0.38, 1.0)


static func make_panel_style(
	bg_color: Color = COL_BG_DARK,
	border_color: Color = COL_BORDER_MUTED,
	border_w: int = 1,
	pad_h: int = 12,
	pad_v: int = 8,
	corner_r: int = 4
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(corner_r)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func apply_button_styles(btn: Button, accent: bool = false, font_size: int = 15, pad_h: int = 14, pad_v: int = 6) -> void:
	var norm_border: Color = COL_BORDER_AMBER if accent else COL_BORDER_MUTED
	var norm_bg: Color = Color(0.20, 0.14, 0.09, 0.95) if accent else Color(0.08, 0.095, 0.145, 0.88)
	var hover_bg: Color = Color(0.30, 0.21, 0.12, 0.98) if accent else Color(0.16, 0.18, 0.27, 0.96)
	var press_bg: Color = Color(0.13, 0.09, 0.06, 0.98) if accent else Color(0.05, 0.06, 0.10, 0.98)

	btn.add_theme_stylebox_override("normal", make_panel_style(norm_bg, norm_border, 1, pad_h, pad_v, 4))
	btn.add_theme_stylebox_override("hover", make_panel_style(hover_bg, COL_BORDER_AMBER, 1, pad_h, pad_v, 4))
	btn.add_theme_stylebox_override("focus", make_panel_style(hover_bg, COL_BORDER_AMBER, 1, pad_h, pad_v, 4))
	btn.add_theme_stylebox_override("pressed", make_panel_style(press_bg, COL_BORDER_AMBER, 1, pad_h, pad_v, 4))
	btn.add_theme_stylebox_override("disabled", make_panel_style(Color(0.06, 0.06, 0.08, 0.65), Color(0.22, 0.24, 0.30, 0.55), 1, pad_h, pad_v, 4))

	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COL_TEXT_AMBER if accent else COL_TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.68, 1.0))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.92, 0.68, 1.0))
	btn.add_theme_color_override("font_pressed_color", COL_TEXT_AMBER)
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.47, 0.53, 0.75))


static func style_label(lbl: Label, size: int = 15, color: Color = COL_TEXT_MAIN) -> void:
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
