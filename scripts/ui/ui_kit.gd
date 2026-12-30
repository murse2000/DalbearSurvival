class_name UIKit
extends RefCounted

const GOLD := Color(1.0, 0.816, 0.424)
const GOLD_L := Color(1.0, 0.929, 0.702)
const CREAM := Color(0.953, 0.902, 0.812)
const MUTED := Color(0.69, 0.76, 0.85)
const MINT := Color(0.55, 0.886, 0.729)
const CORAL := Color(0.92, 0.4, 0.38)
const RED := Color(0.85, 0.2, 0.22)
const BG := Color(0.047, 0.075, 0.114, 0.96)
const BG_SOFT := Color(0.063, 0.098, 0.145, 0.92)
const BORDER := Color(0.152, 0.235, 0.318)
const INK := Color(0.027, 0.039, 0.059)
const PURPLE := Color(0.62, 0.44, 0.9)

const SURFACE := Color("192940")
const EDGE := Color("426080")
static var _button_skins := {}


static func style(bg: Color, border: Color = BORDER, width: int = 2,
		margin: int = 0, radius: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = width
	s.border_width_top = width
	s.border_width_right = width
	s.border_width_bottom = width
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = margin
	s.content_margin_top = margin
	s.content_margin_right = margin
	s.content_margin_bottom = margin
	s.anti_aliasing = false
	return s


static func label(text: String, size: int, color: Color = CREAM, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel(bg: Color = BG, border: Color = BORDER, width: int = 2,
		margin: int = 0) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", style(bg, border, width, margin))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func set_panel_alert(p: Control, alert: bool) -> void:
	var box := p.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	box.border_color = CORAL if alert else MINT
	box.border_width_left = 4
	p.add_theme_stylebox_override("panel", box)


static func panel_container(bg: Color = BG, border: Color = BORDER, width: int = 2,
		margin: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border, width, margin))
	return p


static func icon(path: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func button(text: String, min_size: Vector2 = Vector2(220, 54)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 24)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	apply_tab_style(b, false)
	return b


# 모서리와 안쪽 광택은 원래 픽셀을 유지하고 가운데 면만 늘린다.
static func _button_skin(state: String, selected: bool) -> StyleBoxTexture:
	var key := state + ("_selected" if selected else "")
	if _button_skins.has(key):
		return _button_skins[key]
	var face := Color("ffca54") if selected else SURFACE
	var edge := Color("ffeb9a") if selected else Color("6587aa")
	var base := Color("a65b29") if selected else Color("10192e")
	var down := state == "pressed"
	if state == "hover":
		face = face.lightened(0.13)
		edge = GOLD_L if selected else MINT
	elif down:
		face = face.darkened(0.09)
		edge = GOLD_L if selected else MINT
	elif state == "disabled":
		face = Color("141e2c")
		edge = BORDER
		base = Color("101722")
	var image := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var top := 3 if down else 0
	for y in range(top, 24):
		for x in 24:
			var side := mini(x, 23 - x)
			var height := mini(y - top, 23 - y)
			var depth := mini(mini(side, height), floori((side + height - 4) * 0.5))
			if depth < 0:
				continue
			var pixel := face
			if depth == 0:
				pixel = INK
			elif y >= 20 and not down:
				pixel = base
			elif depth <= 2:
				pixel = edge
			elif selected and depth == 3:
				pixel = base
			elif y <= top + 5 and state != "disabled":
				pixel = face.lightened(0.17) if not down else base
			elif y >= 18:
				pixel = face.darkened(0.12)
			image.set_pixel(x, y, pixel)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, 10)
		box.set_content_margin(side, 0)
	box.content_margin_top = 2 if down else 0
	box.content_margin_bottom = 0 if down else 2
	_button_skins[key] = box
	return box


static func apply_tab_style(b: Button, selected: bool) -> void:
	var ink := INK if selected else CREAM
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_stylebox_override("normal", _button_skin("normal", selected))
	b.add_theme_stylebox_override("hover", _button_skin("hover", selected))
	b.add_theme_stylebox_override("pressed", _button_skin("normal" if selected and b.toggle_mode else "pressed", selected))
	if selected:
		b.add_theme_stylebox_override("hover_pressed", _button_skin("hover" if b.toggle_mode else "pressed", true))
	elif b.has_theme_stylebox_override("hover_pressed"):
		b.remove_theme_stylebox_override("hover_pressed")
	b.add_theme_stylebox_override("disabled", _button_skin("disabled", false))
	if not _button_skins.has("focus"):
		var focus := style(Color.TRANSPARENT, Color.WHITE, 2, 0, 7)
		focus.set_expand_margin_all(2)
		_button_skins["focus"] = focus
	b.add_theme_stylebox_override("focus", _button_skins["focus"])
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_focus_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_pressed_color", ink)
	b.add_theme_color_override("font_hover_pressed_color", ink)
	b.add_theme_color_override("font_disabled_color", MUTED)
	b.add_theme_color_override("icon_disabled_color", Color(0.7, 0.77, 0.86, 0.55))


static func place(c: Control, x: float, y: float, w: float, h: float) -> void:
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)


static func dimmer(alpha: float = 0.68) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.01, 0.018, 0.03, alpha)
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c
