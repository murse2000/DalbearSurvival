class_name UIFit
extends RefCounted

## Centre a 1280x720 UI on any aspect ratio, with a full-bleed backdrop behind it.

const DESIGN := Vector2(1280, 720)
const PORTRAIT := Vector2(720, 1280)


static func wrap_menu(root: Control, backdrop_path: String = "res://assets/art/ui/menu_backdrop.png",
		design: Vector2 = DESIGN, shade: float = 0.35) -> void:
	if root.has_meta("ui_fit_done"):
		return
	root.set_meta("ui_fit_done", true)
	var old_children := root.get_children()

	var layer := CanvasLayer.new()
	layer.name = "MenuBackdrop"
	layer.layer = -10
	root.add_child(layer)
	var bg := TextureRect.new()
	bg.texture = load(backdrop_path)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.04, shade)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dim)

	var content := Control.new()
	content.name = "ResponsiveContent"
	content.size = design
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(content)
	for child in old_children:
		root.remove_child(child)
		content.add_child(child)

	fit_canvas_control(content, design)


static func fit_canvas_control(root: Control, design: Vector2 = DESIGN) -> void:
	var resized := Settings.display_bounds_changed
	var apply := func() -> void:
		var vp := Settings.display_bounds.size
		var s := minf(vp.x / design.x, vp.y / design.y)
		root.scale = Vector2(s, s)
		root.position = Settings.display_bounds.position + (vp - design * s) * 0.5
	apply.call()
	resized.connect(apply)
	# 설정 노드는 장면 전환 후에도 살아 있으므로 화면이 닫힐 때 연결을 끊는다.
	root.tree_exiting.connect(func(): resized.disconnect(apply), Object.CONNECT_ONE_SHOT)
