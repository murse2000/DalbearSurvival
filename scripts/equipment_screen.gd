extends Control

## Armory hub: character paper-doll, slot grid and inventory.

const SLOT_CARD_SIZE := Vector2(72, 72)
const GearComparison := preload("res://scripts/ui/gear_comparison.gd")
const PAPER_PANEL_POS := Vector2(36, 140)
const PAPER_PANEL_SIZE := Vector2(668, 548)
const INV_PANEL_POS := Vector2(724, 140)
const INV_PANEL_SIZE := Vector2(520, 548)
const INV_CELL := 64.0
const INV_GAP := 6

const DOLL_SLOTS := {
	"helmet": Vector2(28, 60),
	"chest": Vector2(28, 156),
	"pants": Vector2(28, 252),
	"boots": Vector2(28, 348),
	"gloves": Vector2(568, 100),
	"cape": Vector2(568, 206),
	"necklace": Vector2(568, 312),
	"main": Vector2(166, 448),
	"secondary": Vector2(254, 448),
	"ring1": Vector2(342, 448),
	"ring2": Vector2(430, 448),
}

var _args: PackedStringArray
var _slot_cards := {}
var _filter_buttons := {}
var _filter := "all"
enum GearState { ALL, LOCKED, ENHANCED, SAVED, EQUIPPED, UNKNOWN, FRIENDS }
var _friend_index := {}
var _detail_friends: Label
enum GearOrder { RARITY, POWER, LEVEL, RECENT }
var _state_filter: OptionButton
var _sort_order: OptionButton
# 방향 전환으로 장면을 다시 만들 때만 사용하고 다음 진입에는 남기지 않는다.
static var _rotation_view := {}
var _selected_uid := ""
var _dismantle_btn: Button
var _dismantle_snapshot := {}
var _message_timer := 0.0
var _paper_time := 0.0

var _shards_label: Label
var _inventory_count: Label
var _power_label: Label
var _message: Label
var _scroll: ScrollContainer
var _inv_grid: GridContainer
var _paper_character: TextureRect
var _paper_glow: TextureRect
var _paper_hint: Label
var _detail_panel: Panel
var _detail_icon: TextureRect
var _detail_glow: TextureRect
var _detail_name: Label
var _detail_type: Label
var _detail_stats: RichTextLabel
var _detail_weapon: Label
var _action_row: HBoxContainer
var _legendary_effects: Array = []
var _portrait := false
var _paper_pos := PAPER_PANEL_POS
var _inv_pos := INV_PANEL_POS
var _reloading := false
var _best_btn: Button
var _prefer_goal := false
var _bulk_btn: Button
var _loadout_btn: Button
var _lock_btn: Button
var _compare_btn: Button
var _bulk_modal: Control
var _enhance_modal: Control
var _enhance_uid := ""
var _enhance_snapshot: Dictionary = {}
var _enhance_level := 0
var _enhance_cost := 0
var _enhance_title: Label
var _enhance_levels: Label
var _enhance_stats: Label
var _enhance_scroll: ScrollContainer
var _enhance_price: Label
var _enhance_confirm: Button
var _enhance_cancel: Button
var _enhance_origin: Button
var _weapon_step: Button
var _weapon_target := 0
var _loadout_modal: Control
var _loadout_list: Control
var _loadout_review: Control
var _loadout_scroll: ScrollContainer
var _loadout_origin: Button
var _loadout_close: Button
var _loadout_notice: Label
var _bulk_desc: Label
var _bulk_preview := {}
var _bulk_items := {}
var _bulk_excluded := {}
var _bulk_list: VBoxContainer
var _bulk_scroll: ScrollContainer
var _bulk_all: Button
var _bulk_confirm: Button
var _bulk_rare: Button
var _loadout_labels: Array = []
var _bulk_candidates := 0
var _bulk_value := 0
var _paper_frame: Panel
var _drag_layer: CanvasLayer
var _drag_ghost: TextureRect
var _drag_goal: Label
var _drag_uid := ""
var _drag_start := Vector2.ZERO
var _drag_moved := 0.0
var _drag_hover_slot := ""
var _inv_cells: Array = []
var _press_uid := ""
var _press_pos := Vector2.ZERO
var _press_scroll := 0
var _press_active := false
var _swipe_pending := false
var _swipe_active := false
var _swipe_start := Vector2.ZERO
var _swipe_start_scroll := 0


func _is_portrait() -> bool:
	var size := get_viewport_rect().size
	return size.y > size.x


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_args = Game.development_args()
	Audio.play_theme(Audio.CAMP)
	Audio.set_music_volume(-18.0, 1.0)
	Audio.set_music_pitch(1.0)
	_portrait = _is_portrait()
	if _portrait:
		# Two 1280x720 panels stacked at 1:1 so their text keeps its design size.
		_paper_pos = Vector2(26, 140)
		_inv_pos = Vector2(100, 706)
	_build()
	UIFit.wrap_menu(self, "res://assets/art/ui/menu_backdrop.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN)
	_build_drag_layer()
	get_viewport().size_changed.connect(_on_viewport_resized)
	var view := _rotation_view
	_rotation_view = {}
	var focus_uid := Game.inventory_focus_uid
	Game.inventory_focus_uid = ""
	if not view.is_empty():
		_filter = view["filter"]
		_state_filter.select(view["state"])
		_sort_order.select(view["order"])
		_selected_uid = view["uid"]
	elif not focus_uid.is_empty() and not Game.item_by_uid(focus_uid).is_empty():
		_selected_uid = focus_uid
		Game.mark_item_seen(focus_uid)
	_refresh_all()
	if not view.is_empty():
		_restore_rotation_view(view)
	elif not focus_uid.is_empty():
		for entry in _inv_cells:
			if entry.uid == focus_uid:
				_scroll.ensure_control_visible.call_deferred(entry.cell)
				break
		if _action_row.get_child_count() > 0:
			var first := _action_row.get_child(0) as Button
			if first != null and not first.disabled:
				first.grab_focus()
	if "--capture-equipment" in _args:
		_capture()
	if "--capture-equipment-detail" in _args:
		_capture_detail()
	if "--test-equipment" in _args:
		_test_equipment.call_deferred()
	if "--test-drag" in _args:
		_test_drag.call_deferred()
	if "--test-scroll" in _args:
		_test_scroll.call_deferred()
	if "--test-gear-qol" in _args:
		_test_gear_qol.call_deferred()
	if "--capture-bulk" in _args:
		_capture_bulk.call_deferred()
	if "--capture-loadout" in _args:
		_capture_loadout.call_deferred()


func _build_drag_layer() -> void:
	_drag_layer = CanvasLayer.new()
	_drag_layer.layer = 60
	add_child(_drag_layer)
	_drag_ghost = TextureRect.new()
	_drag_ghost.visible = false
	_drag_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drag_ghost.stretch_mode = TextureRect.STRETCH_SCALE
	_drag_ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_drag_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.add_child(_drag_ghost)
	_drag_goal = UIKit.label("", 15, UIKit.MINT, 2)
	_drag_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drag_goal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drag_goal.size = Vector2(196, 32)
	_drag_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_goal.add_theme_stylebox_override("normal", UIKit.style(UIKit.BG, UIKit.GOLD, 1, 0, 6))
	_drag_goal.hide()
	_drag_ghost.add_child(_drag_goal)


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	_reload_for_rotation.call_deferred()


func _reload_for_rotation() -> void:
	if not is_inside_tree() or get_tree().current_scene != self or _is_portrait() == _portrait:
		_reloading = false
		return
	# 드래그와 분해·강화 확정 입력은 새 화면에 넘기지 않는다.
	_rotation_view = {
		"filter": _filter, "state": _state_filter.selected, "order": _sort_order.selected,
		"uid": _selected_uid, "scroll": _scroll.scroll_vertical,
	}
	if _bulk_modal.visible:
		_rotation_view["bulk"] = _selected_bulk_items()
		_rotation_view["bulk_items"] = _bulk_items
		_rotation_view["rare"] = _bulk_rare.button_pressed
		_rotation_view["excluded"] = _bulk_excluded.duplicate()
		_rotation_view["bulk_scroll"] = _bulk_scroll.scroll_vertical
	elif _loadout_modal.visible:
		if is_instance_valid(_loadout_review) and _loadout_origin == _best_btn:
			_rotation_view["auto_scroll"] = _loadout_scroll.scroll_vertical
			_rotation_view["prefer_goal"] = _prefer_goal
		elif is_instance_valid(_loadout_review) and _loadout_origin == _compare_btn:
			_rotation_view["compare_slot"] = _loadout_review.get_meta("target_slot")
			_rotation_view["compare_scroll"] = _loadout_scroll.scroll_vertical
		elif not _dismantle_snapshot.is_empty():
			_rotation_view["dismantle"] = true
		else:
			_rotation_view["loadouts"] = true
	elif _enhance_modal.visible:
		_rotation_view["enhance_level"] = _enhance_level
	if get_tree().reload_current_scene() != OK:
		_rotation_view = {}
		_reloading = false
		_show_message("화면 방향을 변경하지 못했습니다.", UIKit.CORAL)


func _restore_rotation_view(view: Dictionary) -> void:
	_scroll.set_deferred("scroll_vertical", view["scroll"])
	if view.has("bulk"):
		_bulk_rare.set_pressed_no_signal(view["rare"])
		_bulk_excluded.assign(view["excluded"])
		# 회전 중 추가되거나 내용이 바뀐 장비는 직접 선택해야 한다.
		_exclude_changed_bulk_items(view["bulk"], view["bulk_items"])
		_refresh_bulk(_bulk_rare.button_pressed)
		_bulk_modal.show()
		_bulk_scroll.set_deferred("scroll_vertical", view["bulk_scroll"])
		_bulk_rare.grab_focus()
	elif view.has("auto_scroll"):
		_on_best_pressed(bool(view.get("prefer_goal", false)))
		if is_instance_valid(_loadout_scroll):
			_loadout_scroll.set_deferred("scroll_vertical", view["auto_scroll"])
	elif view.has("compare_slot"):
		_review_selected(view["compare_slot"])
		if is_instance_valid(_loadout_scroll):
			_loadout_scroll.set_deferred("scroll_vertical", view["compare_scroll"])
	elif view.has("dismantle"):
		_request_dismantle()
	elif view.has("loadouts"):
		_open_loadout_modal(true)
	elif view.has("enhance_level"):
		_enhance_selected(view["enhance_level"])


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := TextureRect.new()
	bg.texture = load("res://assets/art/ui/camp.png")
	if _portrait:
		bg.position = Vector2(-180, -14)
		bg.size = Vector2(1080, 1308)
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		bg.position = Vector2(-26, -14)
		bg.size = Vector2(1332, 748)
		bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.04, 0.8)
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var over := UIKit.label("ARMORY  ·  DALBEAR.COM", 13, UIKit.MINT)
	over.position = Vector2(26, 20) if _portrait else Vector2(56, 26)
	add_child(over)
	var title := UIKit.label("장비 & 인벤토리", 40 if _portrait else 46, UIKit.GOLD, 7)
	title.position = Vector2(24, 34) if _portrait else Vector2(52, 42)
	add_child(title)
	var sub := UIKit.label("장비를 선택해 장착하거나 달빛 조각으로 강화하세요.", 14 if _portrait else 16, UIKit.CREAM)
	sub.position = Vector2(26, 92) if _portrait else Vector2(56, 98)
	add_child(sub)

	var back := UIKit.button("← 돌아가기", Vector2(164, 42))
	back.position = Vector2(540, 22) if _portrait else Vector2(1074, 30)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_go_back)
	add_child(back)

	var shard_panel := UIKit.panel(Color(0.06, 0.09, 0.13, 0.96), UIKit.GOLD.darkened(0.45), 1)
	if _portrait:
		UIKit.place(shard_panel, 500, 68, 194, 36)
	else:
		UIKit.place(shard_panel, 916, 84, 308, 40)
	add_child(shard_panel)
	var shard_icon := UIKit.icon("res://assets/art/ui/icon_moon.png", 20)
	UIKit.place(shard_icon, 12, 8 if _portrait else 10, 20, 20)
	shard_panel.add_child(shard_icon)
	_shards_label = UIKit.label("", 16, UIKit.GOLD)
	UIKit.place(_shards_label, 38, 6 if _portrait else 8, 150 if _portrait else 258, 24)
	_shards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shard_panel.add_child(_shards_label)

	var header_line := ColorRect.new()
	header_line.color = Color(0.85, 0.68, 0.35, 0.28)
	header_line.position = Vector2(26, 130) if _portrait else Vector2(36, 126)
	header_line.size = Vector2(668, 1) if _portrait else Vector2(1208, 1)
	header_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_line)

	_build_equipment_panel()
	_build_inventory_panel()

	_message = UIKit.label("", 14, UIKit.MINT)
	_message.position = Vector2(26, 1262) if _portrait else Vector2(36, 696)
	_message.size = Vector2(668, 18) if _portrait else Vector2(1208, 20)
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_message)
	_build_utility_modals()


func _build_equipment_panel() -> void:
	var panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.95), UIKit.BORDER, 2)
	panel.position = _paper_pos
	panel.size = PAPER_PANEL_SIZE
	add_child(panel)

	var title := UIKit.label("장착 장비", 22, UIKit.GOLD, 4)
	title.position = Vector2(16, 8)
	panel.add_child(title)
	var friends_btn := UIKit.button("친구들", Vector2(104, 26))
	friends_btn.position = Vector2(330, 7)
	friends_btn.add_theme_font_size_override("font_size", 12)
	friends_btn.pressed.connect(_open_characters)
	panel.add_child(friends_btn)
	_power_label = UIKit.label("", 12, UIKit.MINT)
	_power_label.position = Vector2(466, 12)
	_power_label.size = Vector2(186, 20)
	_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(_power_label)
	var hairline := ColorRect.new()
	hairline.color = Color(0.85, 0.68, 0.35, 0.2)
	hairline.position = Vector2(16, 34)
	hairline.size = Vector2(636, 1)
	hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hairline)

	_build_character_frame(panel)

	for slot in EquipmentData.SLOT_ORDER:
		_make_slot_card(panel, slot, DOLL_SLOTS[slot])


func _build_character_frame(parent: Control) -> void:
	var frame := UIKit.panel(Color(0.032, 0.052, 0.082, 0.98),
		UIKit.GOLD.darkened(0.38), 2)
	UIKit.place(frame, 184, 44, 300, 350)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	_paper_frame = frame

	var corner := ColorRect.new()
	corner.color = Color(0.85, 0.68, 0.35, 0.25)
	corner.position = Vector2(2, 2)
	corner.size = Vector2(296, 2)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(corner)

	_paper_glow = TextureRect.new()
	_paper_glow.texture = load("res://assets/art/fx/glow_gold.png")
	_paper_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_paper_glow.position = Vector2(20, 10)
	_paper_glow.size = Vector2(260, 260)
	_paper_glow.modulate = Color(1, 0.86, 0.48, 0.16)
	_paper_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_paper_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_paper_glow)

	var shadow := TextureRect.new()
	shadow.texture = load("res://assets/art/char/shadow.png")
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	shadow.position = Vector2(96, 226)
	shadow.size = Vector2(108, 34)
	shadow.modulate = Color(1, 1, 1, 0.48)
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shadow)

	_paper_character = TextureRect.new()
	_paper_character.texture = CharacterData.portrait(Game.selected_character)
	_paper_character.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper_character.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_paper_character.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_paper_character.position = Vector2(54, 18)
	_paper_character.size = Vector2(192, 216)
	_paper_character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_paper_character)
	var emblem := preload("res://scripts/ui/bear_emblem.gd").new()
	emblem.setup(Game.selected_character, Vector2(22, 38), 3.0)
	_paper_character.add_child(emblem)
	emblem.greet()

	var ch := Game.character_data()
	var name_label := UIKit.label(String(ch.get("name", "달베어")), 22, UIKit.GOLD, 4)
	name_label.position = Vector2(0, 244)
	name_label.size = Vector2(300, 26)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(name_label)
	var sub := UIKit.label("%s · 장비 11슬롯" % String(ch.get("tag", "MOON GUARDIAN")), 10, UIKit.MINT)
	sub.position = Vector2(0, 272)
	sub.size = Vector2(300, 16)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(sub)
	_paper_hint = UIKit.label("장비를 슬롯으로 끌어 장착", 10, UIKit.MUTED)
	_paper_hint.position = Vector2(0, 302)
	_paper_hint.size = Vector2(300, 16)
	_paper_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(_paper_hint)
	var hint2 := UIKit.label("장착한 무기로 다음 런을 시작합니다", 9, Color(0.47, 0.56, 0.64))
	hint2.position = Vector2(0, 320)
	hint2.size = Vector2(300, 14)
	hint2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(hint2)


func _make_slot_card(parent: Control, slot: String, pos: Vector2) -> void:
	var card := UIKit.panel(Color(0.06, 0.095, 0.14, 0.96), UIKit.BORDER, 2)
	card.position = pos
	card.size = SLOT_CARD_SIZE
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(card)

	var glow := TextureRect.new()
	glow.texture = load("res://assets/art/fx/glow_gold.png")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.position = Vector2(-4, -10)
	glow.size = Vector2(80, 80)
	glow.pivot_offset = Vector2(40, 40)
	glow.modulate = Color(1.0, 0.84, 0.42, 0.32)
	var gmat := CanvasItemMaterial.new()
	gmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = gmat
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.visible = false
	card.add_child(glow)

	var icon := UIKit.icon(_empty_slot_icon(slot), 48)
	UIKit.place(icon, 12, 8, 48, 48)
	card.add_child(icon)

	var level_badge := UIKit.panel(Color(0.02, 0.032, 0.052, 0.96), UIKit.BORDER, 1)
	UIKit.place(level_badge, 39, 47, 29, 17)
	level_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(level_badge)
	var level_label := UIKit.label("", 8, UIKit.GOLD)
	UIKit.place(level_label, 0, 2, 29, 13)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_badge.add_child(level_label)

	var rarity_band := ColorRect.new()
	rarity_band.position = Vector2(0, 68)
	rarity_band.size = Vector2(SLOT_CARD_SIZE.x, 4)
	rarity_band.visible = false
	rarity_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(rarity_band)

	var slot_label := UIKit.label(String(EquipmentData.SLOT_LABELS.get(slot, slot)), 10, UIKit.MUTED)
	slot_label.position = Vector2(pos.x, pos.y + 74)
	slot_label.size = Vector2(SLOT_CARD_SIZE.x, 15)
	slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(slot_label)

	card.gui_input.connect(_on_slot_input.bind(slot))
	card.mouse_entered.connect(_on_slot_hover.bind(slot, true))
	card.mouse_exited.connect(_on_slot_hover.bind(slot, false))
	_slot_cards[slot] = {
		"root": card, "icon": icon, "level_badge": level_badge,
		"level_label": level_label, "slot_label": slot_label,
		"rarity_band": rarity_band, "glow": glow,
	}


func _empty_slot_icon(slot: String) -> String:
	if slot == "secondary":
		return "res://assets/art/ui/icon_satellite.png"
	if slot == "main":
		return "res://assets/art/ui/icon_moon_shot.png"
	if slot in EquipmentData.RING_SLOTS:
		return "res://assets/art/ui/icon_equip_ring.png"
	return String(EquipmentData.ICON_PATHS.get(slot, EquipmentData.ICON_PATHS["helmet"]))


func _inventory_option(panel: Control, pos: Vector2, width: float, entries: Array) -> OptionButton:
	var option := OptionButton.new()
	option.position = pos
	option.custom_minimum_size = Vector2(width, 26)
	option.add_theme_font_size_override("font_size", 12)
	UIKit.apply_tab_style(option, false)
	for entry in entries:
		option.add_item(entry)
	option.get_popup().add_theme_font_size_override("font_size", 16)
	option.get_popup().add_theme_constant_override("v_separation", 14)
	option.item_selected.connect(_on_inventory_option)
	panel.add_child(option)
	return option


func _build_inventory_panel() -> void:
	var panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.95), UIKit.BORDER, 2)
	panel.position = _inv_pos
	panel.size = INV_PANEL_SIZE
	add_child(panel)

	var title := UIKit.label("인벤토리", 20, UIKit.GOLD, 4)
	title.position = Vector2(16, 8)
	panel.add_child(title)
	_sort_order = _inventory_option(panel, Vector2(122, 5), 114, [
		"등급순", "전투력순", "레벨순", "최근 획득순"])
	_inventory_count = UIKit.label("", 11, UIKit.MUTED)
	_inventory_count.position = Vector2(240, 11)
	_inventory_count.size = Vector2(150, 20)
	_inventory_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(_inventory_count)

	_best_btn = UIKit.button("자동 장착", Vector2(104, 26))
	_best_btn.position = Vector2(400, 5)
	_best_btn.add_theme_font_size_override("font_size", 11)
	_best_btn.pressed.connect(_on_best_pressed)
	panel.add_child(_best_btn)

	_bulk_btn = UIKit.button("일괄 분해", Vector2(98, 24))
	_bulk_btn.position = Vector2(16, 66)
	_bulk_btn.add_theme_font_size_override("font_size", 10)
	_bulk_btn.pressed.connect(_open_bulk_modal)
	panel.add_child(_bulk_btn)
	_loadout_btn = UIKit.button("로드아웃", Vector2(98, 24))
	_loadout_btn.position = Vector2(120, 66)
	_loadout_btn.add_theme_font_size_override("font_size", 10)
	_loadout_btn.pressed.connect(_open_loadout_modal)
	panel.add_child(_loadout_btn)
	var recent := UIKit.button("새 장비", Vector2(112, 24))
	recent.position = Vector2(224, 66)
	recent.add_theme_font_size_override("font_size", 11)
	recent.toggle_mode = true
	recent.pressed.connect(_on_filter_pressed.bind("new"))
	panel.add_child(recent)
	_filter_buttons["new"] = recent
	_state_filter = _inventory_option(panel, Vector2(342, 65), 162, [
		"모든 상태", "잠금 장비", "강화 장비", "로드아웃 저장", "장착 중", "획득 레벨 미상", "친구 저장 전체"])
	_friend_index = Game.remembered_gear_index()
	# 마지막 장비를 분해한 뒤 회전해도 같은 친구가 선택되도록 순서를 고정한다.
	for id in CharacterData.ORDER:
		if id == Game.selected_character:
			continue
		_state_filter.add_item("%s 저장" % CharacterData.display_name(id))
		_state_filter.set_item_metadata(_state_filter.item_count - 1, id)

	var filters := HBoxContainer.new()
	filters.position = Vector2(16, 38)
	filters.size = Vector2(360, 24)
	filters.add_theme_constant_override("separation", 6)
	panel.add_child(filters)
	for entry in [
		["all", "전체", 62], ["armor", "방어", 58], ["weapon", "무기", 56],
		["accessory", "악세", 58], ["gacha", "가챠", 62],
	]:
		var key := String(entry[0])
		var b := UIKit.button(String(entry[1]), Vector2(float(entry[2]), 24))
		b.add_theme_font_size_override("font_size", 10)
		b.toggle_mode = true
		b.button_pressed = key == _filter
		b.pressed.connect(_on_filter_pressed.bind(key))
		filters.add_child(b)
		_filter_buttons[key] = b

	var legend := UIKit.label("✓ 장착  ·  ♡ 친구 저장", 9, UIKit.GOLD)
	legend.position = Vector2(372, 40)
	legend.size = Vector2(116, 20)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(legend)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(20, 96)
	_scroll.size = Vector2(448, 252)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(_scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 11)
	margin.add_theme_constant_override("margin_right", 11)
	margin.add_theme_constant_override("margin_top", 0)
	_scroll.add_child(margin)
	_inv_grid = GridContainer.new()
	_inv_grid.columns = 6
	_inv_grid.add_theme_constant_override("h_separation", INV_GAP)
	_inv_grid.add_theme_constant_override("v_separation", INV_GAP)
	margin.add_child(_inv_grid)

	_detail_panel = UIKit.panel(Color(0.06, 0.095, 0.14, 0.97), UIKit.BORDER, 2)
	UIKit.place(_detail_panel, 16, 360, 488, 172)
	panel.add_child(_detail_panel)

	_detail_glow = TextureRect.new()
	_detail_glow.texture = load("res://assets/art/fx/glow_gold.png")
	_detail_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_detail_glow.position = Vector2(-8, -12)
	_detail_glow.size = Vector2(76, 76)
	_detail_glow.pivot_offset = Vector2(38, 38)
	_detail_glow.modulate = Color(1.0, 0.84, 0.42, 0.34)
	var detail_mat := CanvasItemMaterial.new()
	detail_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_detail_glow.material = detail_mat
	_detail_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_glow.visible = false
	_detail_panel.add_child(_detail_glow)

	_detail_icon = UIKit.icon("res://assets/art/ui/icon_equip_chest.png", 40)
	UIKit.place(_detail_icon, 8, 8, 40, 40)
	_detail_panel.add_child(_detail_icon)

	_detail_name = UIKit.label("", 17, UIKit.CREAM, 3)
	UIKit.place(_detail_name, 56, 3, 230, 24)
	_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_detail_name.mouse_filter = Control.MOUSE_FILTER_PASS
	_detail_panel.add_child(_detail_name)
	_compare_btn = UIKit.button("출전 비교", Vector2(86, 26))
	UIKit.place(_compare_btn, 292, 3, 86, 26)
	_compare_btn.add_theme_font_size_override("font_size", 12)
	_compare_btn.pressed.connect(_review_selected)
	_detail_panel.add_child(_compare_btn)
	_lock_btn = UIKit.button("잠금", Vector2(84, 22))
	UIKit.place(_lock_btn, 386, 4, 84, 22)
	_lock_btn.add_theme_font_size_override("font_size", 10)
	_lock_btn.visible = false
	_lock_btn.pressed.connect(_toggle_lock_selected)
	_detail_panel.add_child(_lock_btn)
	_detail_type = UIKit.label("", 10, UIKit.MUTED)
	UIKit.place(_detail_type, 56, 26, 420, 16)
	_detail_panel.add_child(_detail_type)
	_detail_stats = RichTextLabel.new()
	_detail_stats.bbcode_enabled = true
	_detail_stats.scroll_active = false
	_detail_stats.fit_content = true
	_detail_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_stats.add_theme_font_override("normal_font", load("res://assets/fonts/Galmuri11.ttf"))
	_detail_stats.add_theme_font_size_override("normal_font_size", 10)
	_detail_stats.add_theme_constant_override("line_separation", 0)
	UIKit.place(_detail_stats, 56, 42, 420, 62)
	_detail_panel.add_child(_detail_stats)
	_detail_weapon = UIKit.label("", 10, UIKit.GOLD)
	UIKit.place(_detail_weapon, 56, 106, 420, 13)
	_detail_panel.add_child(_detail_weapon)

	_action_row = HBoxContainer.new()
	_action_row.position = Vector2(8, 122)
	_action_row.size = Vector2(472, 32)
	_action_row.add_theme_constant_override("separation", 6)
	_detail_panel.add_child(_action_row)
	_detail_friends = UIKit.label("", 11, UIKit.MINT)
	UIKit.place(_detail_friends, 10, 154, 468, 16)
	_detail_friends.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_friends.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_child(_detail_friends)


func _build_utility_modals() -> void:
	_build_enhance_modal()
	_bulk_modal = Control.new()
	_bulk_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bulk_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_bulk_modal.visible = false
	add_child(_bulk_modal)
	var bulk_dim := UIKit.dimmer(0.76)
	_bulk_modal.add_child(bulk_dim)
	var bw := 660.0 if _portrait else 560.0
	var bh := 860.0 if _portrait else 610.0
	var bp := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99), UIKit.GOLD, 2)
	bp.position = Vector2(30, 210) if _portrait else Vector2(360, 55)
	bp.size = Vector2(bw, bh)
	bp.mouse_filter = Control.MOUSE_FILTER_STOP
	_bulk_modal.add_child(bp)
	var btitle := UIKit.label("일괄 분해", 28 if _portrait else 26, UIKit.GOLD, 5)
	btitle.position = Vector2(24, 18)
	bp.add_child(btitle)
	_bulk_desc = UIKit.label("", 14, UIKit.CREAM)
	_bulk_desc.position = Vector2(26, 64)
	_bulk_desc.size = Vector2(bw - 52, 90 if _portrait else 70)
	_bulk_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bp.add_child(_bulk_desc)
	_bulk_rare = UIKit.button("희귀 포함", Vector2(222, 48))
	_bulk_rare.position = Vector2(26, 144)
	_bulk_rare.toggle_mode = true
	_bulk_rare.add_theme_font_size_override("font_size", 16)
	_bulk_rare.toggled.connect(_refresh_bulk)
	bp.add_child(_bulk_rare)
	_bulk_all = UIKit.button("전체 제외", Vector2(165, 48))
	_bulk_all.position = Vector2(bw - 191, 144)
	_bulk_all.add_theme_font_size_override("font_size", 16)
	_bulk_all.pressed.connect(_toggle_all_bulk)
	bp.add_child(_bulk_all)
	_bulk_scroll = ScrollContainer.new()
	_bulk_scroll.position = Vector2(26, 206)
	_bulk_scroll.size = Vector2(bw - 52, bh - 298)
	_bulk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bulk_scroll.follow_focus = true
	bp.add_child(_bulk_scroll)
	_bulk_list = VBoxContainer.new()
	_bulk_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bulk_list.add_theme_constant_override("separation", 6)
	_bulk_scroll.add_child(_bulk_list)
	var confirm_y := bh - 72.0
	var confirm := UIKit.button("분해 실행", Vector2(190, 50))
	_bulk_confirm = confirm
	confirm.position = Vector2(26, confirm_y)
	confirm.add_theme_font_size_override("font_size", 18)
	confirm.pressed.connect(_review_bulk)
	bp.add_child(confirm)
	var cancel := UIKit.button("취소", Vector2(140, 50))
	cancel.position = Vector2(bw - 166, confirm_y)
	cancel.add_theme_font_size_override("font_size", 17)
	cancel.pressed.connect(func(): _bulk_modal.visible = false)
	bp.add_child(cancel)

	_loadout_modal = Control.new()
	_loadout_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loadout_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_loadout_modal.visible = false
	add_child(_loadout_modal)
	var load_dim := UIKit.dimmer(0.76)
	_loadout_modal.add_child(load_dim)
	var lw := 660.0 if _portrait else 640.0
	var lh := 520.0 if _portrait else 430.0
	var lp := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99), UIKit.GOLD, 2)
	lp.position = Vector2(30, 380) if _portrait else Vector2(320, 145)
	lp.size = Vector2(lw, lh)
	lp.mouse_filter = Control.MOUSE_FILTER_STOP
	_loadout_modal.add_child(lp)
	_loadout_list = lp
	var ltitle := UIKit.label("로드아웃", 28 if _portrait else 26, UIKit.GOLD, 5)
	ltitle.position = Vector2(24, 18)
	lp.add_child(ltitle)
	var lsub := UIKit.label("", 15, UIKit.MUTED)
	_loadout_notice = lsub
	lsub.position = Vector2(26, 58)
	lp.add_child(lsub)
	_loadout_labels.clear()
	for i in 3:
		var row_y := 100.0 + float(i) * (104.0 if _portrait else 84.0)
		var name := UIKit.label("로드아웃 %d" % (i + 1), 18, UIKit.CREAM)
		name.position = Vector2(26, row_y)
		lp.add_child(name)
		var info := UIKit.label("", 14, UIKit.MUTED)
		info.position = Vector2(26, row_y + 26)
		info.size = Vector2(lw - 380, 46)
		info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lp.add_child(info)
		_loadout_labels.append(info)
		var save := UIKit.button("저장", Vector2(84, 50))
		save.position = Vector2(lw - 338, row_y - 2)
		save.add_theme_font_size_override("font_size", 16)
		save.pressed.connect(_review_loadout.bind(i, "save", save))
		lp.add_child(save)
		var load := UIKit.button("불러오기", Vector2(116, 50))
		load.position = Vector2(lw - 244, row_y - 2)
		load.add_theme_font_size_override("font_size", 16)
		load.pressed.connect(_review_loadout.bind(i, "apply", load))
		lp.add_child(load)
		var remove := UIKit.button("삭제", Vector2(92, 50))
		remove.position = Vector2(lw - 118, row_y - 2)
		remove.add_theme_font_size_override("font_size", 16)
		remove.pressed.connect(_review_loadout.bind(i, "clear", remove))
		lp.add_child(remove)
	var close_y := (lh - 58.0)
	var close := UIKit.button("닫기", Vector2(160, 44))
	_loadout_close = close
	close.position = Vector2((lw - 160) * 0.5, close_y)
	close.add_theme_font_size_override("font_size", 17)
	close.pressed.connect(func(): _loadout_modal.visible = false)
	lp.add_child(close)


func _bulk_rarities() -> Array:
	return ["common", "rare"] if _bulk_rare.button_pressed else ["common"]


func _selected_bulk_items() -> Dictionary:
	var selected := _bulk_preview.duplicate()
	for uid in _bulk_excluded:
		selected.erase(uid)
	return selected


func _update_bulk_total() -> void:
	var selected := _selected_bulk_items()
	_bulk_candidates = selected.size()
	_bulk_value = 0
	for amount in selected.values():
		_bulk_value += int(amount)
	_bulk_confirm.disabled = selected.is_empty()
	_bulk_confirm.text = "선택 %d개 분해" % _bulk_candidates
	_bulk_all.disabled = _bulk_preview.is_empty()
	_bulk_all.text = "전체 제외" if _bulk_candidates == _bulk_preview.size() else "전체 선택"
	_bulk_desc.text = "%d / %d개 선택  ·  조각 +%d  →  보유 %d개  ·  눌러서 선택 변경\n장착·잠금·전용·로드아웃·미확인·친구별 저장 장비는 보호됩니다.\n강화 장비와 획득 레벨 미상인 Lv.2 이상 장비는 개별 분해만 가능합니다." % [
		_bulk_candidates, _bulk_preview.size(), _bulk_value, Game.shards + _bulk_value]


func _toggle_all_bulk() -> void:
	var exclude := _bulk_candidates == _bulk_preview.size()
	for row in _bulk_list.get_children():
		if row is Button:
			var uid: String = row.get_meta("uid")
			if exclude:
				_bulk_excluded[uid] = true
			else:
				_bulk_excluded.erase(uid)
			_style_bulk_row(row, not exclude)
	_update_bulk_total()


func _style_bulk_row(row: Button, selected: bool) -> void:
	row.set_pressed_no_signal(selected)
	row.text = ("[분해]  " if selected else "[제외]  ") + String(row.get_meta("caption"))
	UIKit.apply_tab_style(row, selected)


func _toggle_bulk_row(selected: bool, row: Button) -> void:
	var uid: String = row.get_meta("uid")
	if selected:
		_bulk_excluded.erase(uid)
	else:
		_bulk_excluded[uid] = true
	_style_bulk_row(row, selected)
	_update_bulk_total()


func _open_bulk_modal() -> void:
	_bulk_excluded.clear()
	_bulk_scroll.scroll_vertical = 0
	_bulk_rare.set_pressed_no_signal(false)
	_refresh_bulk(false)
	_bulk_modal.visible = true
	_bulk_rare.grab_focus()
	Audio.play_click()


func _refresh_bulk(include_rare: bool) -> void:
	UIKit.apply_tab_style(_bulk_rare, include_rare)
	_bulk_rare.text = "희귀 포함  ·  켜짐" if include_rare else "희귀 포함  ·  꺼짐"
	for child in _bulk_list.get_children():
		_bulk_list.remove_child(child)
		child.queue_free()
	_bulk_preview = Game.bulk_dismantle_preview(_bulk_rarities())
	_bulk_items = {}
	for item in Game.inventory:
		var uid := String(item.get("uid", ""))
		if not _bulk_preview.has(uid):
			continue
		_bulk_items[uid] = item.duplicate(true)
		var row := UIKit.button("", Vector2(0, 60 if _portrait else 52))
		row.toggle_mode = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.clip_text = true
		row.add_theme_font_size_override("font_size", 18 if _portrait else 16)
		row.set_meta("uid", uid)
		row.set_meta("caption", "%s  ·  조각 +%d  ·  Lv.%d  %s" % [
			EquipmentData.rarity_name(String(item.get("rarity", "common"))), _bulk_preview[uid],
			item.get("level", 1), EquipmentData.item_name(item)])
		_style_bulk_row(row, not _bulk_excluded.has(uid))
		row.toggled.connect(_toggle_bulk_row.bind(row))
		_bulk_list.add_child(row)
	if _bulk_preview.is_empty():
		_bulk_list.add_child(UIKit.label("분해할 수 있는 장비가 없습니다.", 17, UIKit.MUTED))
	_update_bulk_total()


func _review_bulk() -> void:
	var selected := _selected_bulk_items()
	var rare: Array[String] = []
	if _bulk_rare.button_pressed:
		for item in Game.inventory:
			var uid := String(item.get("uid", ""))
			if selected.has(uid) and item.get("rarity") == "rare":
				rare.append("Lv.%d  %s  ·  조각 +%d" % [item.get("level", 1), EquipmentData.item_name(item), selected[uid]])
	if rare.is_empty():
		_confirm_bulk()
		return
	var notices: Array[Dictionary] = [{"text": "분해할 희귀 장비 %d개" % rare.size(), "color": UIKit.CORAL}]
	var summary := "달빛 조각  %d → %d  (+%d)" % [Game.shards, Game.shards + _bulk_value, _bulk_value]
	var note := "일반 %d개와 희귀 %d개를 함께 분해합니다." % [selected.size() - rare.size(), rare.size()]
	if selected.size() == rare.size():
		note = "희귀 장비 %d개를 분해합니다." % rare.size()
	_show_review_panel(_bulk_confirm, "일괄 분해  ·  되돌릴 수 없습니다", note,
		"%d개 분해" % selected.size(), summary, UIKit.MINT, notices, rare, _confirm_bulk.bind(selected, Game.shards))


func _exclude_changed_bulk_items(prices: Dictionary, items: Dictionary) -> bool:
	var latest := Game.bulk_dismantle_preview(_bulk_rarities())
	var changed := prices != latest
	for item in Game.inventory:
		var uid := String(item.get("uid", ""))
		if latest.has(uid) and (prices.get(uid) != latest[uid] or items.get(uid) != item):
			_bulk_excluded[uid] = true
			changed = true
	return changed


func _confirm_bulk(reviewed: Dictionary = {}, balance: int = 0) -> void:
	if not reviewed.is_empty():
		if not is_instance_valid(_loadout_review) or _loadout_origin != _bulk_confirm:
			return
		_close_loadout_review()
		if reviewed != _selected_bulk_items() or balance != Game.shards:
			_update_bulk_total()
			_bulk_desc.text = "선택한 장비나 보유 조각이 바뀌었습니다. 다시 확인하세요.\n" + _bulk_desc.text
			return
	# 개수와 총액이 같더라도 미리 본 장비가 바뀌면 다시 확인받는다.
	var rarities_now := _bulk_rarities()
	if _exclude_changed_bulk_items(_bulk_preview, _bulk_items):
		_refresh_bulk("rare" in rarities_now)
		_bulk_desc.text = "분해 대상이 바뀌었습니다. 갱신된 목록을 확인하세요.\n" + _bulk_desc.text
		return
	var selected := _selected_bulk_items()
	if selected.is_empty():
		return
	var result := Game.bulk_dismantle(rarities_now, selected)
	if not result["ok"]:
		_bulk_desc.text = String(result["message"]) + "\n선택한 장비는 그대로 유지됩니다."
		return
	_bulk_modal.visible = false
	_bulk_btn.grab_focus()
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.MUTED)
	_refresh_all()


func _open_loadout_modal(restoring: bool = false) -> void:
	_refresh_loadouts()
	_loadout_notice.text = "장비와 진화 목표를 함께 저장합니다. 불러올 때는 장비만 적용할 수도 있습니다."
	_loadout_modal.visible = true
	_loadout_close.grab_focus()
	if not restoring:
		Audio.play_click()


func _refresh_loadouts() -> void:
	for i in _loadout_labels.size():
		var label: Label = _loadout_labels[i]
		var suffix := " · 현재 친구" if not Game.loadouts[i].is_empty() and String(Game.loadouts[i].get("character", "")) == Game.selected_character else ""
		label.text = Game.loadout_summary(i) + suffix
		label.add_theme_color_override("font_color", UIKit.MUTED if Game.loadouts[i].is_empty() else UIKit.MINT)


func _loadout_item_text(uid: String) -> String:
	if uid.is_empty():
		return "비어 있음"
	var item := Game.item_by_uid(uid)
	if item.is_empty():
		return "보유하지 않은 장비"
	return "%s %s Lv.%d" % [EquipmentData.rarity_name(String(item.get("rarity", "common"))),
		EquipmentData.item_name(item), item.get("level", 1)]


func _review_loadout(index: int, action: String, origin: Button) -> void:
	var saved: Dictionary = Game.loadouts[index].duplicate(true)
	if action == "save" and saved.is_empty():
		_save_loadout(index)
		return
	if saved.is_empty():
		_loadout_notice.text = "로드아웃 %d에 저장된 장비가 없습니다." % (index + 1)
		return
	var current := Game.equipped.duplicate()
	var before: Dictionary = saved.get("slots", {})
	var after := current
	var goal := Game.starting_evolution_goal
	var saved_goal = saved.get("goal")
	var saved_name := Game.loadout_goal_name(saved_goal) if saved_goal is String else "미저장"
	var goal_name := Game.loadout_goal_name(goal)
	var change_goal := false
	var title := "덮어쓰기"
	var note := "현재 조합으로 덮어쓰기\n진화 목표  %s → %s" % [saved_name, goal_name]
	if action == "apply":
		var preview := Game.preview_loadout(index)
		if not preview["ok"]:
			_loadout_notice.text = String(preview["message"])
			return
		before = current
		after = preview["layout"]
		title = "적용"
		change_goal = preview.goal != goal
		note = "진화 목표 유지 · " + goal_name
		if change_goal:
			note = "목표 포함 시  %s → %s" % [goal_name, saved_name]
			if not String(preview.goal).is_empty():
				var needed := Player.evolution_material_count(preview.goal, Player.starting_weapon_levels(after))
				note += "\n저장 목표 진화 재료 %d장 필요" % needed
	elif action == "clear":
		title = "삭제"
		note = "저장한 조합만 삭제합니다. 현재 장비와 목표는 유지됩니다.\n저장 목표 · " + saved_name
	elif current.is_empty():
		_loadout_notice.text = "저장할 장비를 먼저 장착하세요."
		return
	var changes := _slot_changes(before, after, action)
	var goal_differs: bool = change_goal or (action == "save" and saved_goal != goal)
	if changes.is_empty() and not goal_differs and action != "clear" and String(saved.get("character", "")) == Game.selected_character:
		_loadout_notice.text = "로드아웃 %d 적용 시 바뀌는 장비나 목표가 없습니다." % (index + 1)
		return
	var owner_name := CharacterData.display_name(String(saved.get("character", "dal")))
	if action == "save":
		owner_name += " → " + CharacterData.display_name(Game.selected_character)
	var commit := _commit_loadout_review.bind(index, action, saved, current, Game.selected_character, goal, false)
	var with_goal := Callable()
	if change_goal:
		with_goal = _commit_loadout_review.bind(index, action, saved, current, Game.selected_character, goal, true)
		if changes.is_empty():
			commit = with_goal
			with_goal = Callable()
			title = "목표 변경"
			note = note.replace("목표 포함 시", "장비 유지 · 목표 변경")
	_show_equipment_review(origin, "로드아웃 %d %s" % [index + 1, title], owner_name + "  ·  " + note,
		title, action, before, after, changes, commit, with_goal)


func _slot_changes(before: Dictionary, after: Dictionary, action: String) -> Array[String]:
	var changes: Array[String] = []
	for slot in EquipmentData.SLOT_ORDER:
		var old_uid := String(before.get(slot, ""))
		var new_uid := String(after.get(slot, ""))
		if action == "clear":
			if not old_uid.is_empty():
				changes.append("%s  ·  %s" % [EquipmentData.SLOT_LABELS[slot], _loadout_item_text(old_uid)])
		elif old_uid != new_uid:
			changes.append("%s  ·  %s\n    → %s" % [EquipmentData.SLOT_LABELS[slot], _loadout_item_text(old_uid), _loadout_item_text(new_uid)])
	return changes


func _effect_changes(before: Dictionary, after: Dictionary, optional_goal: bool) -> Array[Dictionary]:
	var notes := GearComparison.starting_changes(Player.starting_loadout(before), Player.starting_loadout(after))
	var previous_weapons := GearComparison.starting_weapons(before)
	var next_weapons := GearComparison.starting_weapons(after)
	if previous_weapons != next_weapons:
		notes.append({"text": "현재 무기  ·  %s\n출전 무기  ·  %s" % [previous_weapons, next_weapons], "color": UIKit.GOLD_L})
	var goal := GearComparison.goal_change(before, after)
	if not goal.is_empty():
		if optional_goal:
			goal.text = "장비만 적용 시 · " + String(goal.text)
		notes.append(goal)
	var id := Game.selected_character
	var previous := Game.signature_count_in(before, id)
	var target := Game.signature_count_in(after, id)
	if EquipmentData.set_bonus_for(id, previous) != EquipmentData.set_bonus_for(id, target):
		var summary := "%s  ·  %d개 → %d개\n기존  %s\n변경  %s" % [EquipmentData.set_name(id), previous, target,
			EquipmentData.set_bonus_text(id, previous) if previous >= 2 else "효과 없음",
			EquipmentData.set_bonus_text(id, target) if target >= 2 else "효과 없음"]
		notes.append({"text": summary, "color": UIKit.CORAL if target < previous else UIKit.MINT})
	return notes


func _show_equipment_review(origin: Button, heading: String, note: String, title: String,
		action: String, before: Dictionary, after: Dictionary, changes: Array[String], commit: Callable,
		with_goal: Callable = Callable()) -> void:
	var power := Game.loadout_power(before)
	var summary := "저장 장비 %d개  ·  전투력 %d" % [before.size(), power]
	var summary_color := UIKit.MINT
	if action != "clear":
		var target := Game.loadout_power(after)
		summary = "변경 %d칸  ·  전투력 %d → %d  (%+d)" % [changes.size(), power, target, target - power]
		if target < power:
			summary_color = UIKit.CORAL
	var notices: Array[Dictionary] = []
	if action in ["auto", "apply", "single"]:
		notices = _effect_changes(before, after, with_goal.is_valid())
	_show_review_panel(origin, heading, note, title, summary, summary_color, notices, changes, commit, with_goal)


func _show_review_panel(origin: Button, heading: String, note: String, title: String,
		summary: String, summary_color: Color, notices: Array[Dictionary], changes: Array[String], commit: Callable,
		with_goal: Callable = Callable()) -> void:
	_loadout_modal.show()
	Audio.play_click()
	_loadout_origin = origin
	_loadout_list.hide()
	var panel := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99), UIKit.GOLD, 2)
	_loadout_review = panel
	_loadout_modal.add_child(panel)
	var height := 820 if _portrait else 600
	UIKit.place(panel, 40 if _portrait else 320, 230 if _portrait else 60, 640, height)
	var header := UIKit.label(heading, 25, UIKit.GOLD)
	UIKit.place(header, 24, 20, 590, 38)
	panel.add_child(header)
	var description := UIKit.label(note, 16, UIKit.CREAM)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIKit.place(description, 24, 68, 590, 48)
	panel.add_child(description)
	var totals := UIKit.label(summary, 19, summary_color)
	UIKit.place(totals, 24, 118, 590, 32)
	panel.add_child(totals)
	var scroll := ScrollContainer.new()
	_loadout_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.place(scroll, 24, 164, 592, height - 262)
	panel.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)
	for detail in notices:
		var notice := UIKit.label(detail["text"], 17, detail["color"])
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(notice)
	var lines := UIKit.label("\n\n".join(changes), 17, UIKit.CREAM)
	lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(lines)
	var cancel := UIKit.button("돌아가기", Vector2(204, 56))
	cancel.position = Vector2(24, height - 78)
	cancel.pressed.connect(_close_loadout_review)
	panel.add_child(cancel)
	var confirm := UIKit.button(title + " 확정", Vector2(332, 56))
	if origin == _best_btn and changes.is_empty():
		confirm.text = "현재 장착 중"
		confirm.disabled = true
	confirm.position = Vector2(284, height - 78)
	confirm.pressed.connect(commit)
	panel.add_child(confirm)
	if with_goal.is_valid():
		cancel.custom_minimum_size.x = 150
		cancel.size.x = 150
		confirm.text = "장비만 적용"
		confirm.custom_minimum_size.x = 188
		confirm.size.x = 188
		confirm.position.x = 190
		var both := UIKit.button("목표 포함 적용", Vector2(222, 56))
		both.position = Vector2(394, height - 78)
		both.pressed.connect(with_goal)
		panel.add_child(both)
	cancel.grab_focus()


func _close_loadout_review() -> void:
	_loadout_review.hide()
	_loadout_review.queue_free()
	_loadout_review = null
	_loadout_scroll = null
	_loadout_list.show()
	if _loadout_origin in [_best_btn, _bulk_confirm, _compare_btn] or not _dismantle_snapshot.is_empty():
		_dismantle_snapshot = {}
		_loadout_modal.hide()
	if is_instance_valid(_loadout_origin):
		_loadout_origin.grab_focus()


func _commit_loadout_review(index: int, action: String, saved: Dictionary, current: Dictionary,
		character: String, goal: String, include_goal: bool) -> void:
	if not is_instance_valid(_loadout_review):
		return
	_close_loadout_review()
	if saved != Game.loadouts[index] or current != Game.equipped or character != Game.selected_character or goal != Game.starting_evolution_goal:
		_refresh_loadouts()
		_loadout_notice.text = "장비나 친구, 진화 목표가 변경되었습니다. 다시 확인하세요."
		return
	match action:
		"save": _save_loadout(index)
		"apply": _apply_loadout(index, include_goal)
		"clear": _clear_loadout(index)


func _save_loadout(index: int) -> void:
	var result := Game.save_loadout(index)
	_loadout_notice.text = String(result["message"])
	Audio.play_click()
	_refresh_loadouts()
	_refresh_all()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)


func _apply_loadout(index: int, include_goal: bool) -> void:
	var result := Game.apply_loadout(index, include_goal)
	_loadout_notice.text = String(result["message"])
	Audio.play_click()
	_refresh_loadouts()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_all()


func _clear_loadout(index: int) -> void:
	var result := Game.clear_loadout(index)
	_loadout_notice.text = String(result["message"])
	Audio.play_click()
	_refresh_loadouts()
	_refresh_all()
	_show_message(String(result.get("message", "")), UIKit.MUTED)


func _refresh_all() -> void:
	_legendary_effects.clear()
	var keep_scroll := 0
	if _scroll != null:
		keep_scroll = _scroll.scroll_vertical
	if _shards_label != null:
		_shards_label.text = "달빛 조각  %d" % Game.shards
	if _power_label != null:
		_power_label.text = "전투력 %d" % Game.equipment_power()
	_refresh_slots()
	_sync_filters()
	_build_inventory()
	_refresh_detail()
	if _scroll != null:
		_scroll.scroll_vertical = keep_scroll


func _refresh_slots() -> void:
	for slot in EquipmentData.SLOT_ORDER:
		var refs: Dictionary = _slot_cards.get(slot, {})
		if refs.is_empty():
			continue
		var item := Game.equipped_item(slot)
		var card: Panel = refs["root"]
		var icon: TextureRect = refs["icon"]
		var level_badge: Panel = refs["level_badge"]
		var level_label: Label = refs["level_label"]
		var slot_label: Label = refs["slot_label"]
		var rarity_band: ColorRect = refs["rarity_band"]
		var glow: TextureRect = refs["glow"]
		var selected := false
		if item.is_empty():
			icon.texture = load(_empty_slot_icon(slot))
			icon.modulate = Color(1, 1, 1, 0.22)
			level_badge.visible = false
			rarity_band.visible = false
			glow.visible = false
			slot_label.add_theme_color_override("font_color", Color(0.46, 0.53, 0.6))
			card.add_theme_stylebox_override("panel",
				UIKit.style(Color(0.035, 0.052, 0.078, 0.94), UIKit.BORDER, 2, 0))
			card.tooltip_text = "%s 슬롯 · 비어 있음" % String(EquipmentData.SLOT_LABELS.get(slot, slot))
		else:
			var accent := EquipmentData.display_color(item)
			var rarity_accent := EquipmentData.rarity_color(String(item.get("rarity", "common")))
			var legendary := EquipmentData.is_legendary(item)
			selected = String(item.get("uid", "")) == _selected_uid
			icon.texture = load(EquipmentData.item_icon(item))
			icon.modulate = Color.WHITE
			level_badge.visible = true
			level_badge.add_theme_stylebox_override("panel",
				UIKit.style(Color(0.02, 0.032, 0.052, 0.96), rarity_accent.darkened(0.25), 1, 0))
			level_label.text = "Lv.%d" % int(item.get("level", 1))
			level_label.add_theme_color_override("font_color", rarity_accent)
			rarity_band.visible = true
			rarity_band.color = rarity_accent
			glow.visible = legendary
			if legendary:
				_legendary_effects.append({"node": glow, "phase": randf() * TAU, "base": 0.32})
			slot_label.add_theme_color_override("font_color", UIKit.GOLD if selected else rarity_accent.lightened(0.2))
			card.add_theme_stylebox_override("panel", UIKit.style(
				Color(0.09, 0.13, 0.18, 0.98) if selected else Color(0.06, 0.095, 0.14, 0.96),
				UIKit.GOLD if selected else (rarity_accent.lightened(0.15) if legendary else accent.darkened(0.2)),
				3 if (selected or legendary) else 2, 0))
			card.tooltip_text = "%s\n%s · %s · Lv.%d\n%s" % [
				EquipmentData.item_name(item),
				EquipmentData.type_label(item),
				EquipmentData.rarity_name(String(item.get("rarity", "common"))),
				int(item.get("level", 1)),
				"  ·  ".join(EquipmentData.stat_lines(item)),
			]
			var affinity := EquipmentData.affinity_label(item)
			if affinity != "":
				card.tooltip_text += "\n" + affinity
	_update_paper_profile()


func _update_paper_profile() -> void:
	if _paper_glow == null:
		return
	var char_color := CharacterData.color(Game.selected_character)
	var equipped_count := 0
	for slot in EquipmentData.SLOT_ORDER:
		var item := Game.equipped_item(slot)
		if not item.is_empty():
			equipped_count += 1
	_paper_glow.modulate = Color(char_color.r, char_color.g, char_color.b, 0.18)
	if _paper_hint != null:
		if _selected_uid != "":
			var item := Game.item_by_uid(_selected_uid)
			if not item.is_empty():
				_paper_hint.text = "%s · Lv.%d" % [
					EquipmentData.item_name(item), int(item.get("level", 1)),
				]
			else:
				_paper_hint.text = "장비를 슬롯으로 끌어 장착"
		else:
			_paper_hint.text = "장비를 슬롯으로 끌어 장착 · %d/11" % equipped_count


func _on_slot_hover(slot: String, hovered: bool) -> void:
	var refs: Dictionary = _slot_cards.get(slot, {})
	if refs.is_empty():
		return
	var card: Panel = refs["root"]
	var item := Game.equipped_item(slot)
	if hovered:
		if item.is_empty():
			_paper_hint.text = "%s 슬롯 · 비어 있음" % String(EquipmentData.SLOT_LABELS.get(slot, slot))
		else:
			_paper_hint.text = "%s · Lv.%d" % [
				EquipmentData.item_name(item), int(item.get("level", 1)),
			]
	else:
		_update_paper_profile()
	if item.is_empty():
		card.add_theme_stylebox_override("panel", UIKit.style(
			Color(0.07, 0.10, 0.14, 0.96) if hovered else Color(0.035, 0.052, 0.078, 0.94),
			UIKit.GOLD.darkened(0.5) if hovered else UIKit.BORDER, 2, 0))
		return
	var accent := EquipmentData.display_color(item)
	var selected := String(item.get("uid", "")) == _selected_uid
	card.add_theme_stylebox_override("panel", UIKit.style(
		Color(0.115, 0.16, 0.21, 0.99) if hovered else (Color(0.09, 0.13, 0.18, 0.98) if selected else Color(0.06, 0.095, 0.14, 0.96)),
		UIKit.GOLD if selected else (accent if hovered else accent.darkened(0.2)),
		3 if selected else 2, 0))


func _on_slot_input(event: InputEvent, slot: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var item := Game.equipped_item(slot)
		if item.is_empty():
			_filter = EquipmentData.group_of(_item_slot_for_equipment_slot(slot))
			_state_filter.select(GearState.ALL)
			_on_inventory_option()
			_show_message("빈 슬롯입니다. 인벤토리에서 장비를 선택하세요.", UIKit.MUTED)
		else:
			_select_item(String(item.get("uid", "")))


func _item_slot_for_equipment_slot(slot: String) -> String:
	if slot in EquipmentData.WEAPON_SLOTS:
		return "weapon"
	if slot in EquipmentData.RING_SLOTS:
		return "ring"
	return slot


func _sync_filters() -> void:
	for key in _filter_buttons.keys():
		var b: Button = _filter_buttons[key]
		b.set_pressed_no_signal(String(key) == _filter)
		UIKit.apply_tab_style(b, b.button_pressed)


func _on_filter_pressed(group: String) -> void:
	_filter = "all" if group == "new" and _filter == "new" else group
	if group == "all" or group == "new":
		_state_filter.select(GearState.ALL)
	_on_inventory_option()


func _on_inventory_option(_index: int = -1) -> void:
	_refresh_all()
	if _selected_uid != "" and not _inv_cells.any(func(entry): return entry["uid"] == _selected_uid):
		_selected_uid = ""
		_refresh_slots()
		_refresh_detail()
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _matches_gear_state(item: Dictionary) -> bool:
	match _state_filter.selected:
		GearState.LOCKED:
			return bool(item.get("locked", false))
		GearState.ENHANCED:
			return item.has("acquired_level") and int(item.get("level", 1)) > int(item["acquired_level"])
		GearState.SAVED:
			return Game.saved_loadout_number(String(item["uid"])) > 0
		GearState.EQUIPPED:
			return Game.is_item_equipped(String(item["uid"]))
		GearState.UNKNOWN:
			return not item.has("acquired_level") and Game.bulk_level_protected(item)
		GearState.FRIENDS:
			return _friend_index.has(item["uid"])
	if _state_filter.selected > GearState.FRIENDS:
		var friend_id = _state_filter.get_item_metadata(_state_filter.selected)
		return friend_id in _friend_index.get(item["uid"], [])
	return true


func _build_inventory() -> void:
	if _inv_grid == null:
		return
	_inv_cells.clear()
	for child in _inv_grid.get_children():
		_inv_grid.remove_child(child)
		child.queue_free()
	var items: Array = []
	var unseen := 0
	for item in Game.inventory:
		if not item is Dictionary:
			continue
		var is_new := bool(item.get("new_acquired", false))
		if is_new:
			unseen += 1
		if _filter == "new":
			if not is_new:
				continue
		elif _filter == "gacha":
			if not bool(item.get("gacha_only", false)):
				continue
		elif _filter != "all" and EquipmentData.group_of(String(item.get("slot", ""))) != _filter:
			continue
		if _matches_gear_state(item):
			items.append(item)
	_filter_buttons["new"].text = "새 장비  %d" % unseen
	var scores := {}
	if _sort_order.selected == GearOrder.RECENT:
		items.reverse()
	else:
		# 전투력 계산은 비교 횟수와 무관하게 장비마다 한 번만 한다.
		for item in items:
			scores[item.uid] = EquipmentData.item_power(item)
		items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var power_a := float(scores[a.uid])
			var power_b := float(scores[b.uid])
			if _sort_order.selected == GearOrder.POWER and power_a != power_b:
				return power_a > power_b
			var la := int(a.get("level", 1))
			var lb := int(b.get("level", 1))
			if _sort_order.selected == GearOrder.LEVEL and la != lb:
				return la > lb
			var ra := EquipmentData.RARITY_ORDER.find(String(a.get("rarity", "common")))
			var rb := EquipmentData.RARITY_ORDER.find(String(b.get("rarity", "common")))
			if ra != rb:
				return ra > rb
			if la != lb:
				return la > lb
			return power_a > power_b if power_a != power_b else String(a.uid) < String(b.uid)
		)
	if _inventory_count != null:
		_inventory_count.text = "모두 확인했어요" if _filter == "new" and unseen == 0 else "%d / %d개" % [items.size(), Game.inventory.size()]
		if items.is_empty() and _state_filter.selected != GearState.ALL:
			_inventory_count.text = "조건에 맞는 장비 없음"
			if _state_filter.selected >= GearState.FRIENDS and _filter == "all":
				_inventory_count.text = "저장된 장비 없음"
	for item in items:
		var cell := _make_inventory_cell(item, roundi(scores[item.uid]) if _sort_order.selected == GearOrder.POWER else -1)
		_inv_grid.add_child(cell)
		_inv_cells.append({"uid": String(item.get("uid", "")), "cell": cell})
	var filled := maxi(24, items.size())
	for i in range(items.size(), filled):
		_inv_grid.add_child(_make_empty_cell())


func _make_inventory_cell(item: Dictionary, power: int = -1) -> Panel:
	var rarity_id := String(item.get("rarity", "common"))
	var accent := EquipmentData.display_color(item)
	var rarity_accent := EquipmentData.rarity_color(rarity_id)
	var type_accent := EquipmentData.type_color(item)
	var uid := String(item.get("uid", ""))
	var selected := uid == _selected_uid
	var equipped := Game.is_item_equipped(uid)
	var legendary := EquipmentData.is_legendary(item)
	var can_use := not EquipmentData.is_signature(item) or EquipmentData.item_character(item) == Game.selected_character
	var border := rarity_accent
	if equipped:
		border = UIKit.GOLD
	elif legendary:
		border = rarity_accent.lightened(0.2)
	var bg := Color(0.055, 0.082, 0.115, 0.96)
	if selected:
		bg = Color(0.09, 0.13, 0.18, 0.98)
	elif equipped:
		bg = Color(0.075, 0.10, 0.135, 0.98)
	var cell := UIKit.panel(bg, border, 3 if (equipped or legendary) else 2)
	cell.custom_minimum_size = Vector2(INV_CELL, INV_CELL)
	cell.clip_contents = true
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if legendary:
		var glow := TextureRect.new()
		glow.texture = load("res://assets/art/fx/glow_gold.png")
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		glow.position = Vector2(-2, -8)
		glow.size = Vector2(68, 68)
		glow.pivot_offset = Vector2(34, 34)
		glow.modulate = Color(1.0, 0.84, 0.42, 0.32)
		var gmat := CanvasItemMaterial.new()
		gmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = gmat
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(glow)
		_legendary_effects.append({"node": glow, "phase": randf() * TAU, "base": 0.32})

	var icon := UIKit.icon(EquipmentData.item_icon(item), 40)
	UIKit.place(icon, 12, 4, 40, 40)
	icon.modulate = Color(1, 1, 1, 0.38) if not can_use else Color.WHITE
	cell.add_child(icon)

	# Type badge (헬/장/흉/각/부/망/무/반/목) so silhouettes never blur together.
	var badge := UIKit.panel(type_accent.darkened(0.62), type_accent, 1)
	UIKit.place(badge, 2, 1, 18, 16)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(badge)
	var badge_label := UIKit.label(EquipmentData.item_short(item), 10, type_accent.lightened(0.35))
	UIKit.place(badge_label, 0, 2, 18, 12)
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(badge_label)

	var level_badge := UIKit.panel(Color(0.02, 0.032, 0.052, 0.96), rarity_accent.darkened(0.25), 1)
	UIKit.place(level_badge, 33, 37, 29, 14)
	level_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(level_badge)
	var badge_text := str(power) if power >= 0 else "Lv.%d" % int(item.get("level", 1))
	var level_label := UIKit.label(badge_text, 8, UIKit.MINT if power >= 0 else rarity_accent)
	UIKit.place(level_label, 0, 1, 29, 12)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_badge.add_child(level_label)
	var friends: Array = _friend_index.get(uid, [])
	if not friends.is_empty():
		var shared := UIKit.label("♡%d" % friends.size(), 10, UIKit.MINT, 2)
		UIKit.place(shared, 3, 37, 28, 14)
		shared.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(shared)

	# Rarity band with its name, readable at a glance.
	var band := ColorRect.new()
	band.color = rarity_accent
	band.position = Vector2(0, 52)
	band.size = Vector2(INV_CELL, 12)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(band)
	var band_label := UIKit.label(EquipmentData.rarity_name(rarity_id), 8,
		Color(0.06, 0.05, 0.08) if rarity_accent.get_luminance() > 0.5 else Color(0.96, 0.97, 1.0))
	UIKit.place(band_label, 0, 0, INV_CELL, 12)
	band_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	band_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	band_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(band_label)

	if bool(item.get("new_acquired", false)):
		var new_label := UIKit.label("NEW", 8, UIKit.MINT, 2)
		UIKit.place(new_label, 2, 14, 28, 12)
		new_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(new_label)
	if equipped:
		var check := UIKit.label("✓", 13, UIKit.GOLD, 3)
		UIKit.place(check, 46, 0, 16, 16)
		check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(check)
	if bool(item.get("locked", false)):
		var lock_label := UIKit.label("잠", 9, UIKit.GOLD)
		UIKit.place(lock_label, 44, 16, 18, 14)
		lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(lock_label)

	var affinity := EquipmentData.affinity_label(item)
	var tooltip := "%s\n%s · %s · Lv.%d\n%s" % [
		EquipmentData.item_name(item),
		EquipmentData.type_label(item),
		EquipmentData.rarity_name(rarity_id),
		int(item.get("level", 1)),
		"  ·  ".join(EquipmentData.stat_lines(item)),
	]
	if equipped:
		tooltip = "[장착 중]\n" + tooltip
	if not friends.is_empty():
		tooltip += "\n친구 저장  ·  " + ", ".join(Game.remembered_gear_users(uid))
	if bool(item.get("locked", false)):
		tooltip = "[잠금]\n" + tooltip
	if power >= 0:
		tooltip += "\n장비 전투력 %d" % power
	if Game.bulk_level_protected(item):
		tooltip += "\n획득 Lv.%d → 현재 Lv.%d" % [item.acquired_level, item.level] if item.has("acquired_level") else "\n획득 레벨 미상 · 일괄 분해 보호"
	if affinity != "":
		tooltip += "\n" + affinity
		if not can_use:
			tooltip += " · 사용 불가"
	cell.tooltip_text = tooltip
	cell.gui_input.connect(_on_cell_input.bind(uid))
	cell.mouse_entered.connect(_on_cell_hover.bind(cell, item, true))
	cell.mouse_exited.connect(_on_cell_hover.bind(cell, item, false))
	return cell


func _make_empty_cell() -> Panel:
	var cell := UIKit.panel(Color(0.038, 0.058, 0.086, 0.7), Color(0.11, 0.16, 0.21, 0.8), 1)
	cell.custom_minimum_size = Vector2(INV_CELL, INV_CELL)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cell


func _on_cell_hover(cell: Panel, item: Dictionary, hovered: bool) -> void:
	if not is_instance_valid(cell):
		return
	if _paper_hint != null:
		if hovered:
			_paper_hint.text = "%s · Lv.%d" % [
				EquipmentData.item_name(item), int(item.get("level", 1)),
			]
		else:
			_update_paper_profile()
	var uid := String(item.get("uid", ""))
	var selected := uid == _selected_uid
	var accent := EquipmentData.display_color(item)
	cell.add_theme_stylebox_override("panel", UIKit.style(
		Color(0.115, 0.16, 0.21, 0.99) if hovered else (Color(0.09, 0.13, 0.18, 0.98) if selected else Color(0.055, 0.082, 0.115, 0.96)),
		UIKit.GOLD if selected else (accent if hovered else accent.darkened(0.2)),
		2, 0))


func _on_cell_input(event: InputEvent, uid: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_item(uid)


func _select_item(uid: String) -> void:
	_selected_uid = uid
	Game.mark_item_seen(uid)
	_refresh_all()


func _refresh_detail() -> void:
	if _action_row == null:
		return
	_detail_friends.text = ""
	for child in _action_row.get_children():
		_action_row.remove_child(child)
		child.queue_free()
	var item := Game.item_by_uid(_selected_uid)
	if item.is_empty():
		_selected_uid = ""
		_detail_icon.texture = load("res://assets/art/ui/icon_equip_chest.png")
		_detail_icon.modulate = Color(1, 1, 1, 0.24)
		_detail_name.text = "장비를 선택하세요"
		_detail_name.tooltip_text = ""
		_compare_btn.hide()
		_detail_name.add_theme_color_override("font_color", UIKit.MUTED)
		_detail_type.text = "캐릭터 주변 슬롯이나 오른쪽 격자에서 장비를 선택하세요."
		_detail_stats.text = ""
		_detail_weapon.text = ""
		if _lock_btn != null:
			_lock_btn.visible = false
		if _detail_glow != null:
			_detail_glow.visible = false
		_update_paper_profile()
		return

	var rarity_id := String(item.get("rarity", "common"))
	var accent := EquipmentData.display_color(item)
	var item_slot := String(item.get("slot", ""))
	var lv := int(item.get("level", 1))
	var cap := EquipmentData.max_level(item)
	var affinity := EquipmentData.affinity_label(item)
	var can_use := affinity == "" or EquipmentData.item_character(item) == Game.selected_character
	_compare_btn.visible = can_use
	_detail_icon.texture = load(EquipmentData.item_icon(item))
	_detail_icon.modulate = Color.WHITE if can_use else Color(1, 1, 1, 0.42)
	var legendary := EquipmentData.is_legendary(item)
	_detail_glow.visible = legendary
	if legendary:
		_legendary_effects = _legendary_effects.filter(func(e: Dictionary) -> bool:
			return e.get("node") != _detail_glow)
		_legendary_effects.append({"node": _detail_glow, "phase": randf() * TAU, "base": 0.34})
	_detail_name.text = EquipmentData.item_name(item)
	_detail_name.tooltip_text = _detail_name.text
	_detail_name.add_theme_color_override("font_color", accent)
	var equipped_slot := Game.equipped_slot_of(_selected_uid)
	var equipped_text := "  ·  장착" if equipped_slot != "" else ""
	var affinity_text := ""
	if affinity != "":
		affinity_text = "  ·  " + affinity
		if not can_use:
			affinity_text += " · 사용 불가"
	_detail_weapon.tooltip_text = ""
	_detail_type.text = "%s  ·  %s  ·  Lv.%d / %d%s%s" % [
		EquipmentData.type_label(item), EquipmentData.rarity_name(rarity_id), lv, cap,
		equipped_text, affinity_text,
	]
	var effect_text := EquipmentData.effect_text(item)
	if effect_text != "":
		_detail_type.text += "  ·  " + effect_text
	var item_locked := Game.item_locked(_selected_uid)
	if item_locked:
		_detail_type.text += "  ·  잠금"
	if _lock_btn != null:
		_lock_btn.visible = true
		_lock_btn.text = "잠금 해제" if item_locked else "잠금"
	if Game.is_item_equipped(_selected_uid):
		_detail_stats.text = _plain_stats_bbcode(item)
	else:
		_detail_stats.text = _comparison_bbcode(item, Game.equipped_item(_compare_slot_for(item)))
	if affinity != "":
		var set_character := EquipmentData.item_character(item)
		var set_pieces := Game.signature_set_count(set_character)
		_detail_weapon.text = "%s 전용 · %s %d/3%s" % [
			CharacterData.display_name(set_character),
			EquipmentData.set_name(set_character), set_pieces,
			" · 세트 효과" if set_pieces >= 2 else "",
		]
		_detail_weapon.tooltip_text = EquipmentData.set_bonus_text(set_character, set_pieces)
	elif item_slot == "weapon":
		_detail_weapon.text = "시작 무기 Lv.%d" % EquipmentData.starting_weapon_level(item)
	else:
		_detail_weapon.text = "장비 레벨이 오르면 능력치가 상승합니다."
	if item_slot == "weapon":
		var next := EquipmentData.next_weapon_upgrade(item)
		if next > 0:
			var plan := EquipmentData.enhancement_plan(item, next, Game.shards)
			_detail_weapon.text += " · 장비 Lv.%d → 시작 Lv.%d (◈%d)" % [
				next, EquipmentData.starting_weapon_level(plan["item"]), plan["cost"]]
		else:
			_detail_weapon.text += " · 시작 레벨 최대"

	if not can_use:
		var locked := _action_button("다른 친구 전용", 160)
		locked.disabled = true
		_action_row.add_child(locked)
	elif item_slot in ["weapon", "ring"]:
		for target in EquipmentData.target_slots(item_slot):
			var label := String(EquipmentData.SLOT_LABELS.get(target, target))
			var is_here: bool = equipped_slot == String(target)
			var b := _action_button("✓ %s" % label if is_here else label, 116 if item_slot == "weapon" else 100)
			if item_slot == "weapon":
				if is_here:
					b.text = "%s 해제" % label
				var delta := _weapon_goal_delta(_selected_uid, target, is_here)
				if delta != 0:
					b.text += " · 재료 %+d장" % delta
					b.add_theme_color_override("font_color", UIKit.CORAL if delta > 0 else UIKit.MINT)
			b.pressed.connect(_on_target_pressed.bind(_selected_uid, target, is_here))
			_action_row.add_child(b)
	else:
		var is_here: bool = equipped_slot == item_slot
		var b := _action_button("✓ 장착" if is_here else "장착", 100)
		b.pressed.connect(_on_target_pressed.bind(_selected_uid, item_slot, is_here))
		_action_row.add_child(b)

	var enhance_text := "최대 레벨" if lv >= cap else "강화 ◈%d" % EquipmentData.enhance_cost(item)
	var enhance := _action_button(enhance_text, 126)
	enhance.disabled = lv >= cap
	_enhance_origin = enhance
	enhance.pressed.connect(_enhance_selected)
	_action_row.add_child(enhance)

	var dismantle_text := "분해"
	var saved := Game.saved_loadout_number(_selected_uid)
	if saved > 0:
		dismantle_text = "로드아웃 %d" % saved
	var dismantle := _action_button(dismantle_text, 86)
	_dismantle_btn = dismantle
	var friends := Game.remembered_gear_users(_selected_uid)
	if not friends.is_empty():
		_detail_friends.text = "친구 저장  ·  " + ", ".join(friends)
		dismantle.tooltip_text = "마지막 장비로 기억한 친구  ·  " + ", ".join(friends)
	dismantle.disabled = equipped_slot != "" or EquipmentData.is_signature(item) \
		or item_locked or saved > 0
	dismantle.pressed.connect(_request_dismantle)
	_action_row.add_child(dismantle)
	_update_paper_profile()


func _action_button(text: String, width: float) -> Button:
	var b := UIKit.button(text, Vector2(width, 30))
	b.add_theme_font_size_override("font_size", 11)
	return b


func _compare_slot_for(item: Dictionary) -> String:
	var uid := String(item.get("uid", ""))
	var item_slot := String(item.get("slot", ""))
	if item_slot == "weapon":
		var occupied := Game.equipped_slot_of(uid)
		var wid := String(item.get("weapon_id", ""))
		for slot in EquipmentData.WEAPON_SLOTS:
			if String(slot) == occupied:
				continue
			var cur := Game.equipped_item(String(slot))
			if not cur.is_empty() and String(cur.get("weapon_id", "")) == wid:
				return String(slot)
		return _weakest_slot(EquipmentData.WEAPON_SLOTS, occupied)
	if item_slot == "ring":
		return _weakest_slot(EquipmentData.RING_SLOTS, Game.equipped_slot_of(uid))
	return item_slot


func _weakest_slot(slots: Array, skip: String) -> String:
	var best := ""
	var best_power := INF
	for slot in slots:
		if String(slot) == skip:
			continue
		var cur := Game.equipped_item(String(slot))
		var power := EquipmentData.item_power(cur) if not cur.is_empty() else -1.0
		if power < best_power:
			best_power = power
			best = String(slot)
	return best if best != "" else String(slots[0])


func _delta_text(key: String, delta: float) -> String:
	match key:
		"max_hp", "pickup", "power":
			return "%+d" % int(round(delta))
		"armor", "regen":
			return "%+.1f" % delta
	return "%+.1f%%" % (delta * 100.0)


func _plain_stats_bbcode(item: Dictionary) -> String:
	var lines: Array = []
	for key in EquipmentData.STAT_ORDER:
		var stats := EquipmentData.stats_for(item)
		if stats.has(key):
			lines.append(EquipmentData.stat_line(key, float(stats[key])))
	return "\n".join(lines)


func _comparison_bbcode(item: Dictionary, current: Dictionary) -> String:
	var lines: Array = []
	var power := EquipmentData.item_power(item)
	var current_power := 0.0 if current.is_empty() else EquipmentData.item_power(current)
	if current.is_empty():
		lines.append("[color=#93a3b4]전투력[/color] %d" % int(round(power)))
	else:
		var pd := power - current_power
		var pcol := "#7ee08a" if pd >= 0.0 else "#ff7a72"
		lines.append("[color=#93a3b4]전투력[/color] %d [color=%s](%s)[/color]" % [
			int(round(power)), pcol, _delta_text("power", pd),
		])
	for row in EquipmentData.stat_compare(item, current):
		var text := EquipmentData.stat_line(String(row["key"]), float(row["value"]))
		var delta := float(row["delta"])
		if absf(delta) > 0.0005:
			# 공격 대기 감소율도 클수록 유리하며, 표기할 때만 실제 대기시간 방향으로 바꾼다.
			var col := "#7ee08a" if delta > 0.0 else "#ff7a72"
			var shown := -delta if bool(row["lower_better"]) else delta
			text += "  [color=%s](%s)[/color]" % [col, _delta_text(String(row["key"]), shown)]
		lines.append(text)
	return "\n".join(lines)


func _weapon_goal_delta(uid: String, target: String, remove: bool) -> int:
	var goal := Game.starting_evolution_goal
	if goal.is_empty():
		return 0
	var layout: Dictionary
	if remove:
		layout = Game.equipped.duplicate()
		layout.erase(target)
	else:
		var preview := Game.preview_equip(uid, target)
		if not preview["ok"]:
			return 0
		layout = preview["layout"]
	# 마지막 무기를 해제하면 달곰의 기본 무기로 출전하는 규칙까지 반영한다.
	var current := Player.evolution_material_count(goal, Player.starting_weapon_levels())
	return Player.evolution_material_count(goal, Player.starting_weapon_levels(layout)) - current


func _review_selected(target: String = "") -> void:
	var item := Game.item_by_uid(_selected_uid)
	if item.is_empty() or is_instance_valid(_loadout_review):
		return
	var before := Game.equipped.duplicate()
	var occupied := Game.equipped_slot_of(_selected_uid)
	var candidates := {}
	var unavailable := ""
	for slot in EquipmentData.target_slots(item["slot"]):
		if slot == occupied:
			var removed := before.duplicate()
			removed.erase(slot)
			candidates[slot] = removed
		else:
			var preview := Game.preview_equip(_selected_uid, slot)
			if preview.ok:
				candidates[slot] = preview.layout
			else:
				unavailable = "%s 제외 · %s" % [EquipmentData.SLOT_LABELS[slot], preview.message]
	if candidates.is_empty():
		_show_message(unavailable, UIKit.CORAL)
		return
	if not candidates.has(target):
		target = occupied if not occupied.is_empty() else _compare_slot_for(item)
	if not candidates.has(target):
		target = candidates.keys()[0]
	var after: Dictionary = candidates[target]
	var action := "해제" if target == occupied else ("장착" if occupied.is_empty() else "이동")
	if occupied.is_empty() and before.has(target):
		action = "교체"
	var title := "%s %s" % [EquipmentData.SLOT_LABELS[target], action]
	var note := "%s  ·  %s\n%s" % [CharacterData.display_name(Game.selected_character), _loadout_item_text(_selected_uid),
			"장비·세트·영구 강화 반영  ·  일일 도전 및 전투 중 강화 제외" if unavailable.is_empty() else unavailable]
	var commit := _confirm_selected.bind(_selected_uid, target, target == occupied, before, Game.selected_character)
	_show_equipment_review(_compare_btn, "출전 비교  ·  " + title, note, title, "single",
			before, after, _slot_changes(before, after, "single"), commit)
	_loadout_review.set_meta("target_slot", target)
	for other in candidates:
		if other != target:
			var label := "%s 비교" % EquipmentData.SLOT_LABELS[other]
			_add_review_switch(label, _review_selected.bind(other))


func _confirm_selected(uid: String, target: String, remove: bool, before: Dictionary, character: String) -> void:
	if not is_instance_valid(_loadout_review) or _loadout_origin != _compare_btn:
		return
	_close_loadout_review()
	if uid != _selected_uid or character != Game.selected_character or before != Game.equipped:
		_show_message("장비나 친구가 변경되었습니다. 다시 확인하세요.", UIKit.CORAL)
		return
	_on_target_pressed(uid, target, remove)


func _on_target_pressed(uid: String, target: String, currently_equipped: bool) -> void:
	var result: Dictionary
	if currently_equipped:
		if not Game.equipped.has(target):
			result = {"ok": false, "message": "해제할 장비가 없습니다."}
		elif Game.unequip_slot(target):
			result = {"ok": true, "message": "%s을(를) 해제했습니다." % String(EquipmentData.SLOT_LABELS.get(target, target))}
		else:
			result = {"ok": false, "message": Game.EQUIPMENT_SAVE_ERROR}
	else:
		result = Game.equip_item(uid, target)
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_all()


func _build_enhance_modal() -> void:
	_enhance_modal = Control.new()
	_enhance_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_enhance_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_enhance_modal.hide()
	add_child(_enhance_modal)
	_enhance_modal.add_child(UIKit.dimmer(0.76))
	var panel := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99), UIKit.GOLD, 2)
	UIKit.place(panel, 40 if _portrait else 320, 330 if _portrait else 50, 640, 620)
	_enhance_modal.add_child(panel)
	_enhance_title = UIKit.label("", 24, UIKit.GOLD, 4)
	_enhance_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIKit.place(_enhance_title, 26, 22, 588, 38)
	panel.add_child(_enhance_title)
	_enhance_levels = UIKit.label("", 24, UIKit.MINT)
	_enhance_levels.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(_enhance_levels, 24, 74, 592, 40)
	panel.add_child(_enhance_levels)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	UIKit.place(controls, 26, 122, 588, 54)
	panel.add_child(controls)
	for option in [["한 단계", 0], ["− 1", -1], ["+ 1", 1], ["가능 최대", 2]]:
		var button := UIKit.button(option[0], Vector2(96, 54))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(_change_enhance_level.bind(option[1]))
		controls.add_child(button)
	_weapon_step = UIKit.button("", Vector2(126, 54))
	_weapon_step.add_theme_font_size_override("font_size", 15)
	_weapon_step.add_theme_constant_override("line_spacing", 0)
	_weapon_step.pressed.connect(func():
		_change_enhance_level(0, _weapon_target)
		Audio.play_click()
	)
	controls.add_child(_weapon_step)
	_enhance_scroll = ScrollContainer.new()
	UIKit.place(_enhance_scroll, 26, 196, 588, 226)
	_enhance_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_enhance_scroll)
	_enhance_stats = UIKit.label("", 19, UIKit.CREAM)
	_enhance_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enhance_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enhance_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enhance_stats.add_theme_constant_override("line_spacing", 6)
	_enhance_scroll.add_child(_enhance_stats)
	_enhance_price = UIKit.label("", 19, UIKit.CREAM)
	_enhance_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(_enhance_price, 24, 442, 592, 70)
	panel.add_child(_enhance_price)
	_enhance_cancel = UIKit.button("취소", Vector2(212, 62))
	_enhance_cancel.position = Vector2(26, 528)
	_enhance_cancel.pressed.connect(_close_enhance)
	panel.add_child(_enhance_cancel)
	_enhance_confirm = UIKit.button("강화 확정", Vector2(356, 62))
	_enhance_confirm.position = Vector2(258, 528)
	_enhance_confirm.pressed.connect(_confirm_enhance)
	panel.add_child(_enhance_confirm)


func _refresh_enhance_focus() -> void:
	var focus_buttons := _weapon_step.get_parent().get_children()
	if not _weapon_step.visible:
		focus_buttons.erase(_weapon_step)
	var count := focus_buttons.size()
	focus_buttons.append(_enhance_cancel)
	if not _enhance_confirm.disabled:
		focus_buttons.append(_enhance_confirm)
	for i in focus_buttons.size():
		var button: Button = focus_buttons[i]
		button.focus_next = button.get_path_to(focus_buttons[(i + 1) % focus_buttons.size()])
		button.focus_previous = button.get_path_to(focus_buttons[i - 1])
		if i < count:
			button.focus_neighbor_left = button.get_path_to(focus_buttons[(i + count - 1) % count])
			button.focus_neighbor_right = button.get_path_to(focus_buttons[(i + 1) % count])
			button.focus_neighbor_bottom = button.get_path_to(_enhance_cancel)
			button.focus_neighbor_top = button.get_path_to(_enhance_cancel)
		else:
			button.focus_neighbor_top = button.get_path_to(focus_buttons[0 if button == _enhance_cancel else count - 1])
			button.focus_neighbor_bottom = button.focus_neighbor_top
			var other := _enhance_confirm if button == _enhance_cancel else _enhance_cancel
			button.focus_neighbor_left = button.focus_neighbor_top if other.disabled else button.get_path_to(other)
			button.focus_neighbor_right = button.focus_neighbor_left


func _enhance_selected(restored_level: int = 0) -> void:
	var item := Game.item_by_uid(_selected_uid)
	if item.is_empty() or int(item.get("level", 1)) >= EquipmentData.max_level(item):
		return
	_enhance_uid = _selected_uid
	_enhance_snapshot = {
		"item": item.duplicate(true), "balance": Game.shards,
		"character": Game.selected_character, "layout": Game.equipped.duplicate(),
	}
	_weapon_target = EquipmentData.next_weapon_upgrade(item)
	_weapon_step.visible = _weapon_target > 0
	if _weapon_step.visible:
		var plan := EquipmentData.enhancement_plan(item, _weapon_target, Game.shards)
		_weapon_step.text = "시작 Lv.%d로\n◈ %d" % [EquipmentData.starting_weapon_level(plan["item"]), plan["cost"]]
	_enhance_title.text = "장비 강화  ·  " + EquipmentData.item_name(item)
	_enhance_modal.show()
	_change_enhance_level(0, restored_level)
	_enhance_cancel.grab_focus()


func _enhance_preview_current() -> bool:
	if _enhance_snapshot.is_empty():
		return false
	if _enhance_uid == _selected_uid and _enhance_snapshot["item"] == Game.item_by_uid(_enhance_uid) \
			and _enhance_snapshot["balance"] == Game.shards and _enhance_snapshot["layout"] == Game.equipped \
			and _enhance_snapshot["character"] == Game.selected_character:
		return true
	_close_enhance()
	_refresh_all()
	_show_message("장비, 편성 또는 보유 조각이 바뀌었습니다. 강화를 다시 확인하세요.", UIKit.CORAL)
	return false


func _change_enhance_level(action: int, restored_level: int = 0) -> void:
	if not _enhance_preview_current():
		return
	var item: Dictionary = _enhance_snapshot["item"]
	var level := int(item.get("level", 1))
	var cap := EquipmentData.max_level(item)
	if restored_level > 0:
		_enhance_level = restored_level
	elif action == 0:
		_enhance_level = level + 1
	elif action == 2:
		_enhance_level = int(EquipmentData.enhancement_plan(item, cap, Game.shards)["affordable"])
	else:
		_enhance_level += action
	_enhance_level = clampi(_enhance_level, level + 1, cap)
	var plan := EquipmentData.enhancement_plan(item, _enhance_level, Game.shards)
	var upgraded: Dictionary = plan["item"]
	_enhance_cost = int(plan["cost"])
	_enhance_levels.text = "Lv.%d  →  Lv.%d    /    최대 %d" % [level, _enhance_level, cap]
	var lines := PackedStringArray()
	if Game.is_item_equipped(_enhance_uid):
		# 실제 편성을 유지한 채 강화 대상 한 개만 교체한 출전 수치를 비교한다.
		var current := Player.starting_loadout()
		var projected := Player.starting_loadout(Game.equipped, upgraded)
		var changes := GearComparison.starting_changes(current, projected)
		for change in changes:
			lines.append(change.text)
		if changes.is_empty() and current.weapons == projected.weapons:
			lines.append("현재 출전 능력치는 표시 단위에서 동일합니다.")
	else:
		lines.append("미장착 · 현재 편성의 출전 능력치는 바뀌지 않습니다.")
	lines.append("장비 전투력  %d → %d" % [roundi(EquipmentData.item_power(item)), roundi(EquipmentData.item_power(upgraded))])
	if String(item.get("slot", "")) == "weapon":
		var start := EquipmentData.starting_weapon_level(item)
		var finish := EquipmentData.starting_weapon_level(upgraded)
		lines.append("시작 무기  Lv.%d → Lv.%d" % [start, finish])
		var goal := Game.starting_evolution_goal
		if not goal.is_empty() and goal == item.get("weapon_id") and finish > start:
			var levels := {}
			levels[goal] = start
			var before := Player.evolution_material_count(goal, levels)
			levels[goal] = finish
			var after := Player.evolution_material_count(goal, levels)
			lines.append("장착 시 %s 진화 재료  %d장 → %d장" % [GameData.EVOLUTIONS[goal]["name"], before, after])
	for row in EquipmentData.stat_compare(upgraded, item):
		var key := String(row["key"])
		lines.append("%s  →  %s" % [EquipmentData.stat_line(key, row["current"]), EquipmentData.stat_line(key, row["value"])])
	_enhance_stats.text = "\n".join(lines)
	_enhance_scroll.scroll_vertical = 0
	var balance := Game.shards - _enhance_cost
	_enhance_price.text = "달빛 조각  %d 보유  ·  %d 소모\n" % [Game.shards, _enhance_cost]
	_enhance_price.text += "강화 후 %d개 보유" % balance if balance >= 0 else "%d개 부족" % -balance
	_enhance_price.add_theme_color_override("font_color", UIKit.MINT if balance >= 0 else UIKit.CORAL)
	_enhance_confirm.disabled = balance < 0
	if _weapon_step.visible:
		UIKit.apply_tab_style(_weapon_step, _enhance_level == _weapon_target)
	_refresh_enhance_focus()
	_enhance_confirm.text = "Lv.%d 강화 확정" % _enhance_level
	if restored_level == 0:
		Audio.play_click()


func _close_enhance() -> void:
	_enhance_modal.hide()
	_enhance_uid = ""
	_enhance_snapshot.clear()
	if is_instance_valid(_enhance_origin) and _enhance_origin.is_visible_in_tree() and not _enhance_origin.disabled:
		_enhance_origin.grab_focus()


func _confirm_enhance() -> void:
	if not _enhance_modal.visible or _enhance_confirm.disabled or not _enhance_preview_current():
		return
	_enhance_confirm.disabled = true
	var result := Game.enhance_item(_enhance_uid, _enhance_level, _enhance_cost)
	if result.get("save_failed", false):
		_enhance_price.text = "%s\n목표 Lv.%d  ·  조각 %d개 필요" % [Game.EQUIPMENT_SAVE_ERROR, _enhance_level, _enhance_cost]
		_enhance_price.add_theme_color_override("font_color", UIKit.CORAL)
		_enhance_confirm.disabled = false
		_enhance_confirm.text = "다시 시도"
		_enhance_cancel.grab_focus()
		return
	_close_enhance()
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_all()


func _toggle_lock_selected() -> void:
	if _selected_uid == "":
		return
	var result := Game.toggle_item_lock(_selected_uid)
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_all()


func _request_dismantle() -> void:
	if not is_instance_valid(_dismantle_btn) or _dismantle_btn.disabled or _loadout_modal.visible:
		return
	var target := Game.item_by_uid(_selected_uid)
	if target.is_empty():
		_show_message("장비를 찾을 수 없습니다.", UIKit.CORAL)
		_refresh_all()
		return
	var friends := Game.remembered_gear_users(_selected_uid)
	var value := EquipmentData.dismantle_value(target)
	_dismantle_snapshot = {"item": target.duplicate(true), "friends": friends, "balance": Game.shards}
	var notices: Array[Dictionary] = []
	if not friends.is_empty():
		notices.append({"text": "다음 친구의 저장 장비에서 사라집니다  ·  " + ", ".join(friends), "color": UIKit.CORAL})
	if Game.bulk_level_protected(target):
		var warning := "획득 레벨 기록이 없어 강화 여부를 알 수 없습니다."
		if target.has("acquired_level"):
			warning = "강화한 장비입니다  ·  획득 Lv.%d → 현재 Lv.%d" % [target["acquired_level"], target["level"]]
		notices.append({"text": warning, "color": UIKit.CORAL})
	var details: Array[String] = ["장비 전투력  %d" % roundi(EquipmentData.item_power(target))]
	if String(target.get("slot", "")) == "weapon":
		details.append("시작 무기  Lv.%d" % EquipmentData.starting_weapon_level(target))
	var effect := EquipmentData.effect_text(target)
	if not effect.is_empty():
		details.append("고유 효과  ·  " + effect)
	details.append(_plain_stats_bbcode(target))
	var summary := "달빛 조각  %d → %d  (+%d)" % [Game.shards, Game.shards + value, value]
	_show_review_panel(_dismantle_btn, "장비 분해  ·  되돌릴 수 없습니다", _loadout_item_text(_selected_uid),
		"분해", summary, UIKit.MINT, notices, details, _confirm_dismantle)


func _confirm_dismantle() -> void:
	if _dismantle_snapshot.is_empty():
		return
	var snapshot := _dismantle_snapshot
	_close_loadout_review()
	if snapshot["item"] != Game.item_by_uid(_selected_uid) or snapshot["balance"] != Game.shards \
			or snapshot["friends"] != Game.remembered_gear_users(_selected_uid):
		_show_message("장비나 보유 조각이 변경되었습니다. 다시 확인하세요.", UIKit.CORAL)
		_refresh_all()
		return
	var result := Game.dismantle_item(_selected_uid)
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	if bool(result.get("ok", false)):
		_selected_uid = ""
	_refresh_all()


func _show_message(text: String, color: Color = UIKit.MINT) -> void:
	if _message == null:
		return
	_message.text = text
	_message.add_theme_color_override("font_color", color)
	_message_timer = 2.6


func _process(delta: float) -> void:
	var motion := Settings.animation_scale_value()
	_paper_time += delta * motion
	if _paper_character != null:
		_paper_character.position.y = 18.0 + roundf(sin(_paper_time * 1.7) * 2.0 * motion)
	if _paper_glow != null:
		var glow_color := _paper_glow.modulate
		glow_color.a = 0.16 + sin(_paper_time * 1.3) * 0.025 * motion
		_paper_glow.modulate = glow_color
	if _message_timer > 0.0:
		_message_timer = maxf(0.0, _message_timer - delta)
		if _message_timer <= 0.0 and _message != null:
			_message.text = ""
	for effect in _legendary_effects:
		var node: CanvasItem = effect.get("node")
		if not is_instance_valid(node):
			continue
		var pulse := (0.5 + 0.5 * sin(_paper_time * 2.6 + float(effect.get("phase", 0.0)))) * motion
		node.modulate.a = float(effect.get("base", 0.3)) + pulse * 0.22
		node.scale = Vector2.ONE * (1.0 + pulse * 0.06)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_enhance_modal) and _enhance_modal.visible:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			_enhance_scroll.scroll_vertical += 150 if event.keycode == KEY_PAGEDOWN else -150
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			_enhance_scroll.scroll_vertical += 150 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -150
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			_close_enhance()
			get_viewport().set_input_as_handled()
		return
	if _bulk_modal != null and _bulk_modal.visible and not _loadout_modal.visible:
		var cancel_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
		var cancel_pad: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
		if cancel_key or cancel_pad:
			_bulk_modal.visible = false
			_bulk_btn.grab_focus()
			get_viewport().set_input_as_handled()
		return
	if _loadout_modal != null and _loadout_modal.visible:
		if is_instance_valid(_loadout_review):
			var direction := 0
			if event is InputEventKey and event.pressed and event.keycode in [KEY_UP, KEY_DOWN]:
				direction = 1 if event.keycode == KEY_DOWN else -1
			elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
				direction = 1 if event.button_index == JOY_BUTTON_DPAD_DOWN else -1
			if direction != 0:
				var switch_plan := _loadout_review.get_node_or_null("SwitchPlan") as Button
				if switch_plan != null:
					if direction < 0 and _loadout_scroll.scroll_vertical == 0 and not switch_plan.has_focus():
						switch_plan.grab_focus()
						get_viewport().set_input_as_handled()
						return
					if direction > 0 and switch_plan.has_focus():
						return
				_loadout_scroll.scroll_vertical += direction * 72
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			if is_instance_valid(_loadout_review):
				_close_loadout_review()
			else:
				_loadout_modal.visible = false
				_loadout_btn.grab_focus()
			get_viewport().set_input_as_handled()
		return
	if _drag_uid != "":
		if event is InputEventMouseMotion:
			_drag_move(event.position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_drag_release(event.position)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_go_back()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C:
			_open_characters()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_swipe_pending = _inventory_swipe_zone(event.position)
			_swipe_active = false
			if _swipe_pending:
				_swipe_start = event.position
				_swipe_start_scroll = _scroll.scroll_vertical
		else:
			_swipe_pending = false
			_swipe_active = false
		return
	if event is InputEventScreenDrag:
		if _swipe_pending:
			_update_swipe_scroll(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_swipe_pending = _inventory_swipe_zone(event.position)
			_swipe_active = false
			if _swipe_pending:
				_swipe_start = event.position
				_swipe_start_scroll = _scroll.scroll_vertical
			var uid := _cell_uid_at(event.position)
			if uid != "":
				# Do not take the press: the scroll container may still scroll.
				# The drag starts only once the pointer moves without scrolling.
				_press_active = true
				_press_uid = uid
				_press_pos = event.position
				_press_scroll = _scroll.scroll_vertical if _scroll != null else 0
		else:
			_press_active = false
			_swipe_pending = false
			_swipe_active = false
		return
	if event is InputEventMouseMotion:
		if _swipe_pending or _swipe_active:
			if _update_swipe_scroll(event.position):
				return
		if _press_active and _drag_uid == "":
			var scrolled: bool = _scroll != null and _scroll.scroll_vertical != _press_scroll
			if scrolled:
				_press_active = false
				return
			if event.position.distance_to(_press_pos) > 14.0:
				_drag_begin(_press_uid, _press_pos)
				if _drag_uid != "":
					_drag_move(event.position)
					get_viewport().set_input_as_handled()
				else:
					_press_active = false


func _inventory_swipe_zone(pos: Vector2) -> bool:
	if _scroll == null or not _can_scroll_inventory():
		return false
	return _scroll.get_global_rect().has_point(pos)


func _can_scroll_inventory() -> bool:
	if _scroll == null:
		return false
	var bar := _scroll.get_v_scroll_bar()
	return bar != null and bar.max_value > bar.page + 0.5


func _update_swipe_scroll(pos: Vector2) -> bool:
	if not _swipe_pending or _scroll == null:
		return false
	var delta := pos - _swipe_start
	if not _swipe_active:
		if absf(delta.y) < 12.0 or absf(delta.y) <= absf(delta.x):
			return false
		_swipe_active = true
		if _drag_uid != "":
			_drag_uid = ""
			_drag_ghost.visible = false
	if _swipe_active and _press_active and _press_uid != "" and _slot_at(pos) != "":
		_swipe_pending = false
		_swipe_active = false
		_press_active = false
		_drag_begin(_press_uid, _press_pos)
		if _drag_uid != "":
			_drag_move(pos)
			get_viewport().set_input_as_handled()
			return true
		return false
	var scale_y := absf(_scroll.get_global_transform_with_canvas().get_scale().y)
	if scale_y < 0.001:
		scale_y = 1.0
	_scroll.scroll_vertical = _swipe_start_scroll - int(delta.y / scale_y)
	get_viewport().set_input_as_handled()
	return true


func _cell_uid_at(pos: Vector2) -> String:
	for entry in _inv_cells:
		var cell: Control = entry.get("cell")
		if is_instance_valid(cell) and cell.is_visible_in_tree() and cell.get_global_rect().has_point(pos):
			return String(entry.get("uid", ""))
	return ""


func _slot_at(pos: Vector2) -> String:
	for slot in _slot_cards.keys():
		var card: Control = _slot_cards[slot]["root"]
		if is_instance_valid(card) and card.get_global_rect().has_point(pos):
			return String(slot)
	return ""


func _drag_begin(uid: String, pos: Vector2) -> void:
	var item := Game.item_by_uid(uid)
	if item.is_empty():
		return
	if EquipmentData.is_signature(item) and EquipmentData.item_character(item) != Game.selected_character:
		_show_message("다른 친구 전용 장비입니다.", UIKit.CORAL)
		return
	_drag_uid = uid
	_drag_start = pos
	_drag_moved = 0.0
	_drag_hover_slot = ""
	_drag_goal.hide()
	_drag_ghost.texture = load(EquipmentData.item_icon(item))
	_drag_ghost.size = Vector2(64, 64)
	_drag_ghost.position = pos - Vector2(32, 32)
	_drag_ghost.visible = true


func _drag_move(pos: Vector2) -> void:
	_drag_moved = maxf(_drag_moved, pos.distance_to(_drag_start))
	_drag_ghost.position = pos - _drag_ghost.size * 0.5
	var slot := _slot_at(pos)
	if slot != _drag_hover_slot:
		if _drag_hover_slot != "":
			_on_slot_hover(_drag_hover_slot, false)
		_drag_hover_slot = slot
		_drag_goal.hide()
		if slot in EquipmentData.WEAPON_SLOTS:
			var delta := _weapon_goal_delta(_drag_uid, slot, false)
			if delta != 0:
				_drag_goal.text = "목표 진화 재료 %+d장" % delta
				_drag_goal.add_theme_color_override("font_color", UIKit.CORAL if delta > 0 else UIKit.MINT)
				_drag_goal.show()
		if slot != "":
			_on_slot_hover(slot, true)
	if _drag_goal.visible:
		var left := clampf(pos.x - 98.0, 0.0, get_viewport_rect().size.x - 196.0)
		_drag_goal.global_position = Vector2(left, pos.y - 80.0 if pos.y >= 80.0 else pos.y + 48.0)


func _drag_release(pos: Vector2) -> void:
	var uid := _drag_uid
	var moved := _drag_moved
	_drag_uid = ""
	_drag_ghost.visible = false
	if _drag_hover_slot != "":
		_on_slot_hover(_drag_hover_slot, false)
		_drag_hover_slot = ""
	if moved < 12.0:
		_select_item(uid)
		return
	var item := Game.item_by_uid(uid)
	if item.is_empty():
		_refresh_all()
		return
	var slot := _slot_at(pos)
	var target := ""
	if _paper_frame != null and _paper_frame.get_global_rect().has_point(pos):
		target = ""
	elif slot != "":
		var item_slot := String(item.get("slot", ""))
		if item_slot == "weapon" and slot in EquipmentData.WEAPON_SLOTS:
			target = slot
		elif item_slot == "ring" and slot in EquipmentData.RING_SLOTS:
			target = slot
		elif item_slot == slot:
			target = slot
		else:
			_show_message("이 슬롯에는 장착할 수 없습니다.", UIKit.CORAL)
			_refresh_all()
			return
	else:
		_show_message("슬롯 위에 놓아주세요.", UIKit.MUTED)
		_refresh_all()
		return
	var result := Game.equip_item(uid, target)
	Audio.play_click()
	_show_message(String(result.get("message", "")), UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_all()


func _on_best_pressed(prefer_goal: bool = false) -> void:
	var power_plan := Game.preview_auto_equip()
	var goal := Game.starting_evolution_goal
	var goal_plan := {}
	if not goal.is_empty():
		var candidate := Game.preview_auto_equip(true)
		var normal := Player.starting_weapon_levels(power_plan.layout)
		var focused := Player.starting_weapon_levels(candidate.layout)
		if Player.evolution_material_count(goal, focused) < Player.evolution_material_count(goal, normal):
			goal_plan = candidate
	if int(power_plan["changes"]) == 0 and goal_plan.is_empty():
		Audio.play_click()
		_show_message("자동 장착으로 바뀌는 장비가 없습니다.", UIKit.MUTED)
		return
	_prefer_goal = prefer_goal and not goal_plan.is_empty()
	var plan := goal_plan if _prefer_goal else power_plan
	var before := Game.equipped.duplicate()
	var after: Dictionary = plan["layout"]
	var commit := _confirm_best.bind(plan, before, Game.selected_character)
	var heading := "자동 장착  ·  진화 우선" if _prefer_goal else "자동 장착  ·  전투력 우선"
	var note := CharacterData.display_name(Game.selected_character) + "  ·  장비별 전투력 기준입니다. 세트와 고유 효과가 달라질 수 있습니다."
	if not goal_plan.is_empty():
		var count := Player.evolution_material_count(goal, Player.starting_weapon_levels(after))
		note = "%s  ·  %s 진화 재료 %d장 필요\n%s" % [CharacterData.display_name(Game.selected_character),
			GameData.EVOLUTIONS[goal]["name"], count, "목표 무기의 시작 레벨을 우선합니다." if _prefer_goal else "장비별 전투력을 우선합니다."]
	_show_equipment_review(_best_btn, heading, note,
		"장착", "auto", before, after, _slot_changes(before, after, "auto"), commit)
	if not goal_plan.is_empty():
		_add_review_switch("전투력 우선 보기" if _prefer_goal else "진화 우선 보기", _on_best_pressed.bind(not _prefer_goal))


func _add_review_switch(caption: String, reopen: Callable) -> void:
	var switch_plan := UIKit.button(caption, Vector2(206, 48))
	switch_plan.name = "SwitchPlan"
	switch_plan.position = Vector2(410, 12)
	switch_plan.add_theme_font_size_override("font_size", 18)
	switch_plan.pressed.connect(func():
		_close_loadout_review()
		reopen.call()
	)
	_loadout_review.add_child(switch_plan)


func _confirm_best(plan: Dictionary, before: Dictionary, character: String) -> void:
	if not is_instance_valid(_loadout_review):
		return
	_close_loadout_review()
	Audio.play_click()
	if before != Game.equipped or character != Game.selected_character:
		_show_message("장비나 친구가 변경되었습니다. 다시 확인하세요.", UIKit.CORAL)
		return
	var result := Game.auto_equip_best(plan)
	_refresh_all()
	_show_message(String(result["message"]), UIKit.MINT if result["ok"] else UIKit.CORAL)


func _open_characters() -> void:
	Audio.play_click()
	Game.go_characters("equipment")


func _go_back() -> void:
	Audio.play_click()
	Game.close_equipment()


func _capture_bulk() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	_open_bulk_modal()
	await get_tree().create_timer(0.5, true, false, true).timeout
	await _save_capture("gear_bulk")


func _capture_loadout() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	_open_loadout_modal()
	await get_tree().create_timer(0.5, true, false, true).timeout
	await _save_capture("gear_loadout")


func _save_capture(shot: String) -> void:
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	if _portrait:
		shot += "_portrait"
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "equipment" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()


func _capture_detail() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	# Prefer an unequipped item so the capture shows the equip comparison.
	var best := {}
	var best_power := -1.0
	for entry in Game.inventory:
		if not (entry is Dictionary):
			continue
		if Game.is_item_equipped(String(entry.get("uid", ""))):
			continue
		var power := EquipmentData.item_power(entry)
		if power > best_power:
			best = entry
			best_power = power
	if best.is_empty():
		best = Game.equipped_item("main")
	if not best.is_empty():
		_select_item(String(best.get("uid", "")))
	await get_tree().create_timer(0.4, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "equipment_detail" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()


func _send_button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


func _send_motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


func _test_scroll() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var errors: Array = []
	var moved := 0
	var old_inv: Array = Game.inventory.duplicate(true)
	for i in range(30):
		Game.add_item(EquipmentData.make_item("helmet", "common", 1), false)
	_refresh_all()
	await get_tree().process_frame
	await get_tree().process_frame
	if not _can_scroll_inventory():
		errors.append("inventory did not overflow")
	else:
		var center := _scroll.get_global_rect().get_center()
		var before := _scroll.scroll_vertical
		_send_touch(center, true)
		_send_button(center, true)
		await get_tree().process_frame
		_send_drag(center + Vector2(0, -50))
		_send_drag(center + Vector2(0, -100))
		_send_drag(center + Vector2(0, -150))
		await get_tree().process_frame
		_send_touch(center + Vector2(0, -150), false)
		_send_button(center + Vector2(0, -150), false)
		await get_tree().process_frame
		moved = _scroll.scroll_vertical - before
		if moved < 40:
			errors.append("swipe scroll moved %d" % moved)
	Game.inventory = old_inv
	_refresh_all()
	if errors.is_empty():
		print("SCROLL TEST PASS moved=%d" % moved)
		get_tree().quit()
	else:
		push_error("SCROLL TEST FAILED: %s" % str(errors))
		get_tree().quit(1)


func _send_touch(pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = pos
	get_viewport().push_input(e, true)


func _send_drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	e.relative = Vector2.ZERO
	get_viewport().push_input(e, true)


func _test_drag() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var helmet := Game.add_item(EquipmentData.make_item("helmet", "legendary", 3), false)
	var uid := String(helmet.get("uid", ""))
	_refresh_all()
	await get_tree().process_frame
	var errors: Array = []
	var from := Vector2.ZERO
	var found := false
	for entry in _inv_cells:
		if String(entry.get("uid", "")) == uid:
			var cell: Control = entry["cell"]
			from = cell.get_global_rect().get_center()
			found = true
			break
	if not found:
		errors.append("helmet cell not found")
	else:
		var slot_card: Control = _slot_cards["helmet"]["root"]
		var to := slot_card.get_global_rect().get_center()
		_send_button(from, true)
		await get_tree().process_frame
		_send_motion((from + to) * 0.5)
		_send_motion(to)
		await get_tree().process_frame
		_send_button(to, false)
		await get_tree().process_frame
		if String(Game.equipped.get("helmet", "")) != uid:
			errors.append("drag equip failed: %s" % String(Game.equipped.get("helmet", "")))
	var power_before := Game.equipment_power()
	var result := Game.auto_equip_best()
	var power_after := Game.equipment_power()
	if power_after < power_before:
		errors.append("best gear lowered power %d -> %d" % [power_before, power_after])
	print("DRAG TEST power %d -> %d changes=%d errors=%s" % [
		power_before, power_after, int(result.get("changes", 0)), errors,
	])
	if errors.is_empty():
		print("DRAG TEST OK")
		get_tree().quit()
	else:
		push_error("DRAG TEST FAILED: %s" % str(errors))
		get_tree().quit(1)


func _test_gear_qol() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var old_inv: Array = Game.inventory.duplicate(true)
	var old_eq: Dictionary = Game.equipped.duplicate(true)
	var old_loadouts: Array = Game.loadouts.duplicate(true)
	var old_shards := Game.shards
	var first := Game.add_item(EquipmentData.make_item("helmet", "common", 1), false)
	var second := Game.add_item(EquipmentData.make_item("helmet", "common", 1), false)
	var third := Game.add_item(EquipmentData.make_item("helmet", "common", 1), false)
	var first_uid := String(first.get("uid", ""))
	Game.toggle_item_lock(first_uid)
	if not Game.item_locked(first_uid):
		errors.append("lock did not stick")
	var blocked := Game.dismantle_item(first_uid)
	if blocked.get("ok", false):
		errors.append("locked item was dismantled")
	var bulk := Game.bulk_dismantle(["common", "rare"])
	if int(bulk.get("count", 0)) < 1:
		errors.append("bulk dismantle removed nothing")
	if not Game.item_locked(first_uid):
		errors.append("bulk dismantle removed a locked item")
	if not Game.item_by_uid(String(second.get("uid", ""))).is_empty():
		errors.append("bulk dismantle kept an unlocked item")
	Game.toggle_item_lock(first_uid)
	var removed := Game.dismantle_item(first_uid)
	if not removed.get("ok", false):
		errors.append("unlocked item could not be dismantled")
	var saved := Game.save_loadout(2)
	if not saved.get("ok", false):
		errors.append("loadout save failed")
	var saved_slots: Dictionary = Game.loadouts[2].get("slots", {})
	Game.equipped = {}
	var applied := Game.apply_loadout(2)
	if not applied.get("ok", false) or int(applied.get("count", 0)) < 1:
		errors.append("loadout apply failed")
	if Game.equipped.size() < saved_slots.size():
		errors.append("loadout slots incomplete")
	Game.inventory = old_inv
	Game.equipped = old_eq
	Game.loadouts = old_loadouts
	Game.shards = old_shards
	Game.save_settings()
	if errors.is_empty():
		print("GEAR QOL TEST PASS bulk=%d loadout=%d" % [
			int(bulk.get("count", 0)), int(applied.get("count", 0)),
		])
		print("TEST PASS")
	else:
		print("GEAR QOL TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	get_tree().quit()


func _test_equipment() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	Game.shards = maxi(Game.shards, 500)
	var errors: Array = []
	if Game.equipped.size() < 11:
		errors.append("starter slots equipped=%d" % Game.equipped.size())
	if Game.inventory.size() < 11:
		errors.append("starter inventory=%d" % Game.inventory.size())
	if Game.shards < 0:
		errors.append("negative shards")

	var item := Game.add_item(EquipmentData.make_item("weapon", "epic", 1, "pulse"), false)
	var equipped := Game.equip_item(String(item.get("uid", "")), "secondary")
	if not bool(equipped.get("ok", false)):
		errors.append("equip failed: %s" % String(equipped.get("message", "")))
	var other_pulse := Game.add_item(EquipmentData.make_item("weapon", "rare", 1, "pulse"), false)
	var duplicate := Game.equip_item(String(other_pulse.get("uid", "")), "main")
	if bool(duplicate.get("ok", false)):
		errors.append("duplicate weapon type was equipped")

	var shards_before := Game.shards
	var enhanced := Game.enhance_item(String(item.get("uid", "")))
	if not bool(enhanced.get("ok", false)):
		errors.append("enhance failed: %s" % String(enhanced.get("message", "")))
	if int(item.get("level", 1)) != 2:
		errors.append("enhance level=%d" % int(item.get("level", 1)))
	if Game.shards >= shards_before:
		errors.append("enhance did not spend shards")

	Game.save_settings()
	Game.load_record()
	var reloaded := Game.item_by_uid(String(item.get("uid", "")))
	if reloaded.is_empty():
		errors.append("item missing after reload")
	elif int(reloaded.get("level", 0)) != 2:
		errors.append("level not saved after reload")
	if String(Game.equipped.get("secondary", "")) != String(item.get("uid", "")):
		errors.append("equipped slot not saved after reload")

	var bonuses := Game.equipment_bonuses()
	if float(bonuses.get("damage_pct", 0.0)) <= 0.0:
		errors.append("gear damage bonus missing")
	var level5 := EquipmentData.make_item("weapon", "epic", 5, "pulse")
	if EquipmentData.starting_weapon_level(level5) != 2:
		errors.append("starting weapon level math wrong")

	var ui_helmet := Game.add_item(EquipmentData.make_item("helmet", "epic", 1), false)
	var ui_uid := String(ui_helmet.get("uid", ""))
	_select_item(ui_uid)
	_on_target_pressed(ui_uid, "helmet", false)
	if String(Game.equipped.get("helmet", "")) != ui_uid:
		errors.append("UI equip did not update helmet slot")
	var shards_before_preview := Game.shards
	_enhance_selected()
	if Game.shards != shards_before_preview:
		errors.append("강화 미리보기 중 달빛 조각이 변경됨")
	if int(Game.item_by_uid(ui_uid).get("level", 1)) != 1:
		errors.append("강화 미리보기 중 장비 레벨이 변경됨")
	_confirm_enhance()
	if int(Game.item_by_uid(ui_uid).get("level", 1)) != 2:
		errors.append("UI enhance did not raise level")
	_on_target_pressed(ui_uid, "helmet", true)
	if String(Game.equipped.get("helmet", "")) == ui_uid:
		errors.append("UI unequip failed")
	_request_dismantle()
	if Game.item_by_uid(ui_uid).is_empty():
		errors.append("분해 확정 전에 장비가 삭제됨")
	_confirm_dismantle()
	if not Game.item_by_uid(ui_uid).is_empty():
		errors.append("UI dismantle did not remove item")

	if errors.is_empty():
		print("EQUIPMENT TEST OK inventory=", Game.inventory.size(),
			" equipped=", Game.equipped.size(), " shards=", Game.shards,
			" bonuses=", bonuses, " starting_lv5=", EquipmentData.starting_weapon_level(level5))
	else:
		for error in errors:
			push_error("EQUIPMENT TEST: " + String(error))
		print("EQUIPMENT TEST FAILED: ", errors)
	get_tree().quit()
