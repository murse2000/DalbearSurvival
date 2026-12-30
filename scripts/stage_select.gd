extends Control

## 챕터와 전선, 난이도를 선택하는 캠페인 화면.
## Landscape: 5 cards per page. Portrait: one large card per page.
## Swipe / drag left-right, mouse wheel, Q/E, edge arrows or the 1-0 keys.

const CARD_W := 230.0
const CARD_H := 366.0
const CARD_GAP := 10.0
const PAGE_W := 1228.0
const PAGE_W_PORTRAIT := 680.0
const PAGE_SIZE := 5
const SWIPE_DIST := 64.0
const SWIPE_SPEED := 520.0
const PORTRAIT_SCALE := 1.55

var _cards := {}
var _preview_stage := ""
var _battle_preview: Control
var _diff_chips := {}
var _carousel: Control
var _strip: Control
var _prev_btn: Button
var _next_btn: Button
var _endless_btn: Button
var _daily_btn: Button
var _start_btn: Button
var _input_hint: Label
var _daily_modal: Control
var _daily_modal_date: Label
var _daily_modal_desc: Label
var _daily_modal_best: Label
var _daily_landscape: TextureRect
var _daily_rule: Label
var _daily_boss: Label
var _daily_rewards: Label
var _daily_confirm: Button
var _daily_cancel: Button
var _daily_timer: Timer
var _daily_date := ""
var _daily_week := ""
var _replace_panel: Control
const CheckpointChoice = preload("res://scripts/ui/checkpoint_choice.gd")
var _choice: CheckpointChoice
var _previous_focus: Control
var _weekly_modal: Control
var _weekly_button: Button
var _weekly_close: Button
var _weekly_reset: Label
var _weekly_reward: Label
var _weekly_rows: Array[Label] = []
var _weekly_timer: Timer
var _shown_week := ""
static var _rotation_weekly := false
static var _rotation_daily := false
static var _rotation_cancel := false
static var _rotation_chapter := ""
static var _rotation_front := -1
var _page_label: Label
var _page := 0
var _page_count := 1
var _page_tween: Tween
var _hover_stage := ""
var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_last := Vector2.ZERO
var _drag_start_ms := 0
var _drag_moved := 0.0
var _diff_desc: Label
var _stage_hint: Label
var _briefing: Control
var _briefing_button: Button
var _briefing_start: Button
var _briefing_rows := {}
var _damage_view := false
var _damage_toggle: Button
var _phase_index := 0
var _phase_times: Array[float] = []
var _phase_tabs: Array[Button] = []
var _phase_advice: Label
var _phase_name: Label
var _phase_icon: TextureRect
var _next_enemy: Button
var _enemy_index := 0
var _briefing_record: Label
var _goal_button: Button
var _briefing_content: VBoxContainer
var _goal_picker: VBoxContainer
var _goal_hint: Label
static var _rotation_briefing := {}
var _stage_modal: Control
var _stage_modal_panel: Panel
var _stage_modal_close: Button
var _stage_modal_chapter := ""
var _stage_modal_title: Label
var _stage_modal_info: Label
var _stage_modal_buttons: Array[Button] = []
var _shards_label: Label
var _character_btn: Button
var _selected_stage := "forest"
var _selected_diff := "normal"
var _args: PackedStringArray
var _starting := false
var _portrait := false
var _stride := PAGE_W
var _carousel_h := 370.0
var _card_scale := 1.0
var _card_left := 19.0
var _card_top := 0.0
var _reloading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Game.running = false
	Engine.time_scale = 1.0
	get_tree().paused = false
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_args = Game.development_args()
	Audio.play_theme(Audio.CAMP)
	Audio.set_music_volume(-18.0, 1.0)
	Audio.set_music_pitch(1.0)
	_portrait = _is_portrait()
	_apply_layout_metrics()
	_selected_stage = Game.selected_stage if GameData.is_valid_stage(Game.selected_stage) else GameData.campaign_stage_id("forest", 1)
	var marketing := "--capture-select" in _args or "--capture-select-late" in _args
	if marketing:
		# Marketing captures show the map unlocked without touching the save.
		for id in GameData.campaign_order():
			for diff in GameData.DIFFICULTY_ORDER:
				Game.stage_records["%s:%s" % [id, diff]] = {
					"clears": 1, "boss": true, "best_kills": 180, "best_level": 18,
					"best_time": 210.0,
				}
	if "--capture-select-late" in _args:
		_selected_stage = "genesis_10"
	elif "--capture-select" in _args:
		_selected_stage = "dunes_01"
	elif "--test-swipe" in _args:
		_selected_stage = "forest_01"
	elif not Game.is_stage_unlocked(_selected_stage):
		_selected_stage = Game.first_unlocked_stage()
	_selected_diff = Game.selected_difficulty if GameData.DIFFICULTIES.has(Game.selected_difficulty) else "normal"
	Game.select_stage(_selected_stage, _selected_diff)
	_page_count = maxi(1, int(ceil(float(GameData.STAGE_ORDER.size()) / float(PAGE_SIZE)))) if not _portrait \
		else GameData.STAGE_ORDER.size()
	_build()
	_ensure_page(_selected_stage, false)
	UIFit.wrap_menu(self, "res://assets/art/ui/menu_backdrop.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN)
	get_viewport().size_changed.connect(_on_viewport_resized)
	if _rotation_weekly:
		_rotation_weekly = false
		_open_weekly(true)
	elif _rotation_daily or Game.open_daily_on_select:
		Game.open_daily_on_select = false
		_start_daily()
		if _rotation_cancel:
			_daily_cancel.grab_focus()
		_rotation_daily = false
		_rotation_cancel = false
	elif not _rotation_chapter.is_empty():
		_open_stage_picker(_rotation_chapter)
		if _rotation_front == -1:
			_stage_modal_close.grab_focus()
		elif not _stage_modal_buttons[_rotation_front].disabled:
			_stage_modal_buttons[_rotation_front].grab_focus()
		_rotation_chapter = ""
		_rotation_front = -1
	elif not _rotation_briefing.is_empty():
		_open_briefing()
		if _rotation_briefing.has("goal_row"):
			_open_goal_picker()
			var row := int(_rotation_briefing["goal_row"])
			if row >= 0:
				var option := _goal_picker.get_child(row) as Button
				option.grab_focus()
		_rotation_briefing = {}
	if "--capture-select-late" in _args:
		_capture("stage_select_late")
	elif "--capture-select" in _args:
		_capture()
	elif "--capture-chapters" in _args:
		_capture_chapters.call_deferred()
	elif "--test-chapters" in _args:
		_test_chapters.call_deferred()
	elif "--test-swipe" in _args:
		_test_swipe.call_deferred()
	elif "--test-platform-input" in _args:
		_test_platform_input.call_deferred()
	elif "--capture-daily-modal" in _args:
		_capture_daily_modal.call_deferred()
	elif "--capture-weekly" in _args:
		_capture_weekly.call_deferred()
	if "--smoke-start" in _args:
		_start.call_deferred()


func _is_portrait() -> bool:
	var size := get_viewport_rect().size
	return size.y > size.x


func _apply_layout_metrics() -> void:
	if _portrait:
		_stride = PAGE_W_PORTRAIT
		_carousel_h = 620.0
		_card_scale = PORTRAIT_SCALE
		_card_left = (PAGE_W_PORTRAIT - CARD_W * _card_scale) * 0.5
		_card_top = 20.0
	else:
		_stride = PAGE_W
		_carousel_h = 370.0
		_card_scale = 1.0
		_card_left = 19.0
		_card_top = 0.0


func _on_viewport_resized() -> void:
	if _reloading or _starting:
		return
	var portrait := _is_portrait()
	if portrait == _portrait:
		return
	_reloading = true
	_rotation_weekly = _weekly_modal.visible
	_rotation_daily = _daily_modal.visible
	# 교체 확인은 회전 후 자동 승인하지 않고 도전 정보 화면으로 돌아간다.
	_rotation_cancel = _rotation_daily and (_daily_cancel.has_focus() or _replace_panel != null)
	if _stage_modal.visible:
		_rotation_chapter = _stage_modal_chapter
		_rotation_front = _stage_modal_buttons.find(get_viewport().gui_get_focus_owner())
	if _briefing != null and _replace_panel == null:
		_rotation_briefing = {"open": true, "phase": _phase_index, "damage": _damage_view, "enemy": _enemy_index}
		if _goal_picker != null:
			var focus := get_viewport().gui_get_focus_owner()
			_rotation_briefing["goal_row"] = focus.get_index() if focus is Button and focus.get_parent() == _goal_picker else -1
	Game.select_stage(_selected_stage, _selected_diff)
	get_tree().reload_current_scene.call_deferred()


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
	shade.color = Color(0.01, 0.02, 0.04, 0.68)
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	if _portrait:
		_build_header_portrait()
		_build_carousel()
		_build_chips_portrait()
		_build_footer_portrait()
	else:
		_build_header_landscape()
		_build_carousel()
		_build_chips_landscape()
		_build_footer_landscape()

	_build_daily_modal()
	_build_weekly_modal()
	_build_stage_modal()
	_briefing_button = UIKit.button("전장 정보 · 진화", Vector2(240, 56) if _portrait else Vector2(184, 58))
	_briefing_button.position = Vector2(240, 1170) if _portrait else Vector2(228, 636)
	_briefing_button.add_theme_font_size_override("font_size", 20)
	_briefing_button.pressed.connect(_open_briefing)
	add_child(_briefing_button)
	_refresh()
	_refresh_input_hint()


func _build_header_landscape() -> void:
	var over := UIKit.label("CAMPAIGN & ENDLESS  ·  DALBEAR.COM", 13, UIKit.MINT)
	over.position = Vector2(56, 30)
	add_child(over)
	var title := UIKit.label("전선 선택", 52, UIKit.GOLD, 7)
	title.position = Vector2(52, 48)
	add_child(title)
	var sub := UIKit.label("스무 개의 챕터, 챕터당 열 개의 전장 · 마지막 전장은 각성 챕터 보스입니다.", 18, UIKit.CREAM)
	sub.position = Vector2(56, 112)
	add_child(sub)
	_page_label = UIKit.label("", 13, UIKit.MUTED)
	_page_label.position = Vector2(966, 116)
	_page_label.size = Vector2(288, 20)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_page_label)
	var back_top := UIKit.button("← 타이틀", Vector2(140, 42))
	back_top.position = Vector2(1084, 34)
	back_top.add_theme_font_size_override("font_size", 18)
	back_top.pressed.connect(_go_title)
	add_child(back_top)
	_shards_label = UIKit.label("", 15, UIKit.GOLD)
	_shards_label.position = Vector2(820, 40)
	_shards_label.size = Vector2(248, 26)
	_shards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_shards_label)
	# One aligned action row: character, achievements, altar and weekly.
	_character_btn = UIKit.button("", Vector2(200, 34))
	_character_btn.position = Vector2(666, 76)
	_character_btn.add_theme_font_size_override("font_size", 13)
	_character_btn.pressed.connect(_open_characters)
	add_child(_character_btn)
	var ach_btn := UIKit.button("업적", Vector2(120, 34))
	ach_btn.position = Vector2(876, 76)
	ach_btn.add_theme_font_size_override("font_size", 13)
	ach_btn.pressed.connect(_open_achievements)
	add_child(ach_btn)
	var altar_btn := UIKit.button("달빛 제단", Vector2(126, 34))
	altar_btn.position = Vector2(1006, 76)
	altar_btn.add_theme_font_size_override("font_size", 13)
	altar_btn.pressed.connect(_open_altar)
	add_child(altar_btn)
	var weekly_btn := UIKit.button("주간 기록", Vector2(120, 34))
	weekly_btn.position = Vector2(1142, 76)
	weekly_btn.add_theme_font_size_override("font_size", 13)
	weekly_btn.pressed.connect(_open_weekly)
	_weekly_button = weekly_btn
	add_child(weekly_btn)


func _build_header_portrait() -> void:
	var over := UIKit.label("CAMPAIGN & ENDLESS  ·  DALBEAR.COM", 11, UIKit.MINT)
	over.position = Vector2(24, 20)
	add_child(over)
	var title := UIKit.label("전선 선택", 42, UIKit.GOLD, 6)
	title.position = Vector2(22, 38)
	add_child(title)
	var sub := UIKit.label("스무 개의 챕터 · 챕터당 열 개의 전장 · 마지막은 챕터 보스.", 12, UIKit.CREAM)
	sub.position = Vector2(24, 98)
	sub.size = Vector2(530, 20)
	add_child(sub)
	_page_label = UIKit.label("", 12, UIKit.MUTED)
	_page_label.position = Vector2(24, 130)
	_page_label.size = Vector2(420, 18)
	add_child(_page_label)
	_shards_label = UIKit.label("", 12, UIKit.GOLD)
	_shards_label.position = Vector2(470, 22)
	_shards_label.size = Vector2(226, 20)
	_shards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_shards_label)
	# Portrait keeps one aligned action row below the page label.
	_character_btn = UIKit.button("", Vector2(160, 34))
	_character_btn.position = Vector2(24, 154)
	_character_btn.add_theme_font_size_override("font_size", 14)
	_character_btn.pressed.connect(_open_characters)
	add_child(_character_btn)
	var ach_btn := UIKit.button("업적", Vector2(110, 34))
	ach_btn.position = Vector2(194, 154)
	ach_btn.add_theme_font_size_override("font_size", 14)
	ach_btn.pressed.connect(_open_achievements)
	add_child(ach_btn)
	var altar_btn := UIKit.button("달빛 제단", Vector2(120, 34))
	altar_btn.position = Vector2(314, 154)
	altar_btn.add_theme_font_size_override("font_size", 14)
	altar_btn.pressed.connect(_open_altar)
	add_child(altar_btn)
	var weekly_btn := UIKit.button("주간 기록", Vector2(110, 34))
	weekly_btn.position = Vector2(444, 154)
	weekly_btn.add_theme_font_size_override("font_size", 14)
	weekly_btn.pressed.connect(_open_weekly)
	_weekly_button = weekly_btn
	add_child(weekly_btn)
	var back_top := UIKit.button("← 타이틀", Vector2(130, 34))
	back_top.position = Vector2(564, 154)
	back_top.add_theme_font_size_override("font_size", 14)
	back_top.pressed.connect(_go_title)
	add_child(back_top)


func _build_chips_landscape() -> void:
	for i in GameData.DIFFICULTY_ORDER.size():
		var id: String = GameData.DIFFICULTY_ORDER[i]
		var chip := _make_diff_chip(id, i)
		add_child(chip["root"])
		_diff_chips[id] = chip
	_diff_desc = UIKit.label("", 15, UIKit.MUTED)
	_diff_desc.position = Vector2(0, 601)
	_diff_desc.size = Vector2(1280, 24)
	_diff_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_diff_desc)


func _build_chips_portrait() -> void:
	for i in GameData.DIFFICULTY_ORDER.size():
		var id: String = GameData.DIFFICULTY_ORDER[i]
		var chip := _make_diff_chip(id, i)
		add_child(chip["root"])
		_diff_chips[id] = chip
	_diff_desc = UIKit.label("", 12, UIKit.MUTED)
	_diff_desc.position = Vector2(0, 1030)
	_diff_desc.size = Vector2(720, 20)
	_diff_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_diff_desc)


func _build_footer_landscape() -> void:
	var start := UIKit.button("출격", Vector2(170, 58))
	UIKit.apply_tab_style(start, true)
	_start_btn = start
	start.position = Vector2(430, 636)
	start.add_theme_font_size_override("font_size", 24)
	start.pressed.connect(_start)
	add_child(start)
	var equipment := UIKit.button("장비", Vector2(130, 58))
	equipment.add_theme_font_size_override("font_size", 18)
	equipment.position = Vector2(615, 636)
	equipment.pressed.connect(_open_equipment)
	add_child(equipment)
	_endless_btn = UIKit.button("무한 모드", Vector2(170, 58))
	_endless_btn.position = Vector2(760, 636)
	_endless_btn.add_theme_font_size_override("font_size", 18)
	_endless_btn.pressed.connect(_start_endless)
	add_child(_endless_btn)
	_daily_btn = UIKit.button("오늘의 도전", Vector2(170, 58))
	_daily_btn.position = Vector2(945, 636)
	_daily_btn.add_theme_font_size_override("font_size", 16)
	_daily_btn.pressed.connect(_start_daily)
	add_child(_daily_btn)
	var back := UIKit.button("타이틀", Vector2(130, 58))
	back.position = Vector2(1130, 636)
	back.add_theme_font_size_override("font_size", 16)
	back.pressed.connect(_go_title)
	add_child(back)
	_stage_hint = UIKit.label("", 13, UIKit.MUTED)
	_stage_hint.visible = false
	_stage_hint.position = Vector2(0, 704)
	_stage_hint.size = Vector2(1280, 20)
	_stage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_stage_hint)
	var domain := UIKit.label("dalbear.com", 13, UIKit.GOLD)
	domain.position = Vector2(56, 690)
	add_child(domain)
	var ver := UIKit.label("ENTER 출격  ·  I 장비  ·  C 친구  ·  Q/E 전선  ·  스와이프", 10, UIKit.MUTED)
	_input_hint = ver
	ver.position = Vector2(600, 698)
	ver.size = Vector2(624, 18)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)


func _build_footer_portrait() -> void:
	var start := UIKit.button("출격", Vector2(130, 62))
	UIKit.apply_tab_style(start, true)
	_start_btn = start
	start.position = Vector2(15, 1060)
	start.add_theme_font_size_override("font_size", 20)
	start.pressed.connect(_start)
	add_child(start)
	var equipment := UIKit.button("장비", Vector2(130, 62))
	equipment.position = Vector2(155, 1060)
	equipment.add_theme_font_size_override("font_size", 16)
	equipment.pressed.connect(_open_equipment)
	add_child(equipment)
	_endless_btn = UIKit.button("무한", Vector2(130, 62))
	_endless_btn.position = Vector2(295, 1060)
	_endless_btn.add_theme_font_size_override("font_size", 16)
	_endless_btn.pressed.connect(_start_endless)
	add_child(_endless_btn)
	_daily_btn = UIKit.button("일일", Vector2(130, 62))
	_daily_btn.position = Vector2(435, 1060)
	_daily_btn.add_theme_font_size_override("font_size", 16)
	_daily_btn.pressed.connect(_start_daily)
	add_child(_daily_btn)
	var back := UIKit.button("타이틀", Vector2(130, 62))
	back.position = Vector2(575, 1060)
	back.add_theme_font_size_override("font_size", 16)
	back.pressed.connect(_go_title)
	add_child(back)
	_stage_hint = UIKit.label("", 12, UIKit.MUTED)
	_stage_hint.visible = false
	_stage_hint.position = Vector2(0, 1144)
	_stage_hint.size = Vector2(720, 20)
	_stage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_stage_hint)
	var domain := UIKit.label("dalbear.com", 11, UIKit.GOLD)
	domain.position = Vector2(24, 1236)
	add_child(domain)
	var ver := UIKit.label("ENTER 출격  ·  I 장비  ·  Q/E 전선  ·  스와이프", 9, UIKit.MUTED)
	_input_hint = ver
	ver.position = Vector2(180, 1238)
	ver.size = Vector2(516, 16)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)


func _enemy_advice(behavior: String) -> String:
	match behavior:
		"bomber":
			return "폭발 원이 차기 전에 처치하거나 벗어나세요."
		"brute":
			return "돌진 경로가 보이면 옆으로 대시하세요."
		"spitter":
			return "산성탄 조준선 옆이나 엄폐물 뒤로 피하세요."
		"burrower":
			return "땅속에서 올라오기 전에 표시된 원을 벗어나세요."
		"sentinel":
			return "광선은 엄폐물을 관통합니다. 충전 중 조준선 옆으로 피하세요."
		"splitter":
			return "처치하면 작은 적으로 나뉘니 거리를 두세요."
		"phase":
			return "순간이동 도착 지점을 피해 이동하세요."
		_:
			return "추격하는 적을 한쪽으로 유도하고 퇴로를 남기세요."


func _brief_line(parent: Control, text: String, size: int, color: Color) -> Label:
	var line := UIKit.label(text, size, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(line)
	return line


func _open_briefing() -> void:
	if _starting or _briefing != null:
		return
	var stage := GameData.stage(_selected_stage)
	var boss := GameData.enemy_data(String(stage["boss"]))
	var chapter_boss := GameData.chapter_boss_for_stage(_selected_stage)
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	_briefing = UIKit.dimmer(0.86)
	_briefing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing.mouse_filter = Control.MOUSE_FILTER_STOP
	_daily_modal.get_parent().add_child(_briefing)
	var panel := UIKit.panel_container(Color(0.04, 0.07, 0.12, 0.99), UIKit.GOLD, 3, 22)
	var dimensions := Vector2(672, 890) if _portrait else Vector2(938, 664)
	panel.custom_minimum_size = dimensions
	panel.position = (design - dimensions) * 0.5
	_briefing.add_child(panel)
	var content := VBoxContainer.new()
	_briefing_content = content
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14 if _portrait else 6)
	panel.add_child(content)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 20)
	content.add_child(heading)
	var title := _brief_line(heading, "%s  ·  %s    전장 정보" % [stage["stage_label"], stage["short"]], 26, UIKit.GOLD)
	title.custom_minimum_size.x = 354
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_damage_view = bool(_rotation_briefing.get("damage", _damage_view))
	_damage_toggle = UIKit.button("", Vector2(196, 48))
	_damage_toggle.add_theme_font_size_override("font_size", 17)
	_damage_toggle.pressed.connect(_toggle_damage_view)
	heading.add_child(_damage_toggle)
	var threat := HBoxContainer.new()
	threat.add_theme_constant_override("separation", 8)
	content.add_child(threat)
	_phase_icon = _enemy_icon(GameData.chapter_enemy_id(_selected_stage), 76)
	threat.add_child(_phase_icon)
	var intel := VBoxContainer.new()
	intel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	threat.add_child(intel)
	_phase_name = _brief_line(intel, "", 19, UIKit.CREAM)
	_phase_advice = _brief_line(intel, "", 16, UIKit.MINT)
	var previous := UIKit.button("‹ 이전", Vector2(70, 68))
	previous.add_theme_font_size_override("font_size", 16)
	previous.tooltip_text = "이전 적" if DisplayServer.is_touchscreen_available() else "이전 적 [Shift+N]"
	previous.pressed.connect(_cycle_enemy.bind(-1))
	threat.add_child(previous)
	_next_enemy = UIKit.button("", Vector2(84, 68))
	_next_enemy.add_theme_font_size_override("font_size", 16)
	_next_enemy.pressed.connect(_cycle_enemy.bind(1))
	threat.add_child(_next_enemy)
	var times: Array[String] = []
	for entry in stage.get("minibosses", []):
		var mini := GameData.enemy_data(String(entry[1]))
		times.append("%s  %s · 기본 XP %d" % [GameData.format_time(float(entry[0])), mini["name"], GameData.boss_drop_xp(mini)])
	if not times.is_empty():
		_brief_line(content, "중간 보스   " + "   /   ".join(times), 17, UIKit.MUTED)
	var boss_name := String(chapter_boss.get("name", boss["name"]))
	var skill := String(stage.get("chapter_boss_skill", ""))
	_brief_line(content, "보스   %s  %s%s" % [GameData.format_time(float(stage["boss_time"])), boss_name,
		"  ·  " + skill if not skill.is_empty() else ""], 19, UIKit.GOLD_L)
	if not chapter_boss.is_empty():
		_brief_line(content, Game.chapter_reward_hint(stage.chapter), 16, UIKit.MINT)
	var phases := HBoxContainer.new()
	phases.add_theme_constant_override("separation", 8)
	content.add_child(phases)
	var duration := float(stage["duration"])
	var boss_time := float(stage["boss_time"])
	var labels := ["시작"]
	_phase_times = [0.0]
	for entry in stage.get("minibosses", []):
		labels.append("중간 %d" % labels.size())
		_phase_times.append(float(entry[0]))
	labels.append_array(["보스", "종료 직전"])
	_phase_times.append(boss_time)
	_phase_times.append(duration - 1.0)
	for i in labels.size():
		var separator := "\n" if _portrait else " "
		var tab := UIKit.button(labels[i] + separator + GameData.format_time(_phase_times[i]), Vector2(0, 54 if _portrait else 48))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 16 if _portrait else 17)
		tab.pressed.connect(_select_phase.bind(i))
		phases.add_child(tab)
		_phase_tabs.append(tab)
	for id in GameData.DIFFICULTY_ORDER:
		var option := UIKit.button("", Vector2(0, 82 if _portrait else 59))
		option.add_theme_font_size_override("font_size", 18 if _portrait else 17)
		option.pressed.connect(_select_diff.bind(id))
		content.add_child(option)
		_briefing_rows[id] = option
	_phase_index = int(_rotation_briefing.get("phase", 0))
	_enemy_index = int(_rotation_briefing.get("enemy", 0))
	_refresh_phase()
	_briefing_record = _brief_line(content, "", 17, UIKit.MINT)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 18)
	content.add_child(actions)
	var close := UIKit.button("돌아가기", Vector2(154, 56))
	close.pressed.connect(_close_briefing)
	actions.add_child(close)
	_goal_button = UIKit.button(_goal_caption(), Vector2(232, 56))
	_goal_button.add_theme_font_size_override("font_size", 17)
	_goal_button.pressed.connect(_open_goal_picker)
	actions.add_child(_goal_button)
	var start := UIKit.button("출격 " + String(stage["stage_label"]), Vector2(176, 56))
	_briefing_start = start
	UIKit.apply_tab_style(start, true)
	start.disabled = not Game.is_stage_unlocked(_selected_stage)
	start.pressed.connect(_start)
	actions.add_child(start)
	_refresh_briefing()
	if _rotation_briefing.is_empty():
		Audio.play_click()


func _toggle_damage_view() -> void:
	_damage_view = not _damage_view
	_refresh_phase()
	_refresh_briefing()
	Audio.play_click()


func _select_phase(index: int) -> void:
	_phase_index = posmod(index, _phase_tabs.size())
	_enemy_index = 0
	_refresh_phase()
	_phase_tabs[_phase_index].grab_focus()
	Audio.play_click()


func _cycle_enemy(step: int) -> void:
	_enemy_index += step
	_refresh_phase()
	Audio.play_click()


func _hit_summary(maximum: float, damage: float) -> String:
	# 화면용 반올림 값이 아니라 실제 방어 적용 후 피해로 소진 시점을 계산한다.
	var remaining := maximum - damage
	if remaining <= 0.0:
		return "피해 %.1f · 1회에 체력 소진" % damage
	var hp := "<0.1" if remaining < 0.1 else String.num(remaining, 1)
	return "피해 %.1f → 잔여 %s · %d회째 소진" % [damage, hp, ceili(maximum / damage)]


func _refresh_phase() -> void:
	_damage_toggle.text = "보상 비교" if _damage_view else "피격 비교"
	if not DisplayServer.is_touchscreen_available():
		_damage_toggle.text += " [D]" if Input.get_connected_joypads().is_empty() else " [R3]"
	UIKit.apply_tab_style(_damage_toggle, _damage_view)
	for i in _phase_tabs.size():
		UIKit.apply_tab_style(_phase_tabs[i], i == _phase_index)
	var t := _phase_times[_phase_index]
	var stage := GameData.stage_view(_selected_stage)
	var schedule: Array = stage.get("minibosses", [])
	var middle := _phase_index > 0 and _phase_index <= schedule.size()
	var final_boss := _phase_index == schedule.size() + 1
	# 보스는 별도 소환이다. 일반 적의 비중에는 같은 시점의 무작위 소환만 포함한다.
	var weights := GameData.stage_spawn_weights(_selected_stage, t)
	var kinds := weights.keys()
	kinds.sort_custom(func(a, b): return weights[a] > weights[b])
	var variant := GameData.chapter_enemy_id(_selected_stage)
	kinds.erase(variant)
	kinds.push_front(variant)
	var boss_slots := 1 if middle or final_boss else 0
	var total := kinds.size() + boss_slots
	_enemy_index = posmod(_enemy_index, total)
	var shortcut := "" if DisplayServer.is_touchscreen_available() else (" [N]" if Input.get_connected_joypads().is_empty() else " [L3]")
	_next_enemy.text = "다음%s ›\n%d / %d" % [shortcut, _enemy_index + 1, total]
	var viewing_boss := _enemy_index < boss_slots
	var kind: String
	if viewing_boss:
		kind = String(schedule[_phase_index - 1][1]) if middle else String(stage["boss"])
	else:
		kind = String(kinds[_enemy_index - boss_slots])
	var enemy := GameData.enemy_data(kind)
	var special: Dictionary = {}
	if viewing_boss:
		var style := String(enemy.get("mini_style" if middle else "style", ""))
		var title := String(enemy["name"])
		if final_boss and stage["is_chapter_boss"]:
			var chapter := GameData.chapter_boss_for_stage(_selected_stage)
			title = String(chapter["name"])
			special = chapter["skill"]
			style = String(special["type"])
		elif middle and style == "beam":
			style = "sentinel"
		elif middle and style == "genesis":
			style = "slam"
		_phase_name.text = ("중간 보스" if middle else "보스") + "  ·  " + title
		if final_boss:
			_phase_name.text += "  ·  %d%% 미만 폭주" % roundi(GameData.BOSS_ENRAGE_RATIO * 100.0)
		if not special.is_empty():
			_phase_name.text += "  ·  대기 %s초 → %s초" % [
				String.num(GameData.chapter_skill_cooldown(special, false), 2),
				String.num(GameData.chapter_skill_cooldown(special, true), 2)]
		_phase_advice.text = _enemy_advice(style) if style == "sentinel" else GameData.boss_advice(style)
		_phase_advice.add_theme_color_override("font_color", UIKit.GOLD_L)
	else:
		var sum_weights := 0.0
		for weight in weights.values():
			sum_weights += float(weight)
		_phase_name.text = "%s  ·  %s  ·  일반 소환 %.1f%%" % [
			"변이" if kind == variant else "일반", enemy["name"], float(weights[kind]) * 100.0 / sum_weights]
		_phase_advice.text = _enemy_advice(String(enemy.get("behavior", "chase")))
		_phase_advice.add_theme_color_override("font_color", UIKit.MINT)
	_phase_icon.texture = GameData.enemy_texture(kind)
	_phase_icon.texture_filter = GameData.enemy_filter(_phase_icon.texture)
	# 일반 소환의 이론상 평균이다. 동시 출현 제한과 보스의 추가 소환은 제외한다.
	var duration := GameData.stage_duration(_selected_stage)
	var batch := GameData.spawn_batch_average(t, duration)
	var entry_time := GameData.MINI_ENTRY_SECONDS if middle else GameData.BOSS_ENTRY_SECONDS
	var loadout := Player.starting_loadout() if _damage_view else {}
	var hit := GameData.representative_hit(enemy, special)
	for id in GameData.DIFFICULTY_ORDER:
		var diff := GameData.difficulty(id)
		var elite_rate := GameData.elite_chance(t, diff["elite"]) * 100.0
		var health: float
		var damage: float
		if viewing_boss:
			var stats := GameData.boss_stats(enemy, _selected_stage, id)
			health = stats.hp
			damage = stats.damage
		else:
			health = GameData.mob_health(enemy, _selected_stage, t, id)
			damage = GameData.mob_damage(enemy, _selected_stage, t, id)
		if _damage_view:
			var raw := damage * float(hit.scale)
			var taken := Player.damage_after_armor(raw, loadout.armor)
			var summary := _hit_summary(loadout.max_hp, taken)
			var header := "%s · %s 1회 · 출전 체력 %.1f · 방어 %.1f" % [
					diff.name, hit.name, loadout.max_hp, loadout.armor]
			var separator := "\n" if _portrait else "   /   "
			if not viewing_boss and elite_rate > 0.0:
				# 정예 배율은 방어력을 빼기 전에 적용하며, 두 경우 모두 출전 체력에서 시작한다.
				var elite_hit := Player.damage_after_armor(raw * GameData.elite_damage_mult(t), loadout.armor)
				summary = "일반 " + summary + separator + "정예 " + _hit_summary(loadout.max_hp, elite_hit)
			elif hit.has("orb_scale"):
				var orb := Player.damage_after_armor(damage * float(hit.orb_scale), loadout.armor)
				summary += separator + "보조탄 별도 " + _hit_summary(loadout.max_hp, orb)
			else:
				summary = "방어 전 %.1f  →  " % raw + summary
			_briefing_rows[id].text = header + "\n" + summary
			continue
		var profile := Game.reward_profile(_selected_stage, id, true, 0)
		var clear := Game.reward_profile(_selected_stage, id, true, 1)
		var rate := batch / GameData.spawn_interval(_selected_stage, t, id, 0.0 if final_boss else INF, 0.0 if middle else INF)
		var text := ""
		if viewing_boss:
			var later := GameData.spawn_batch_average(t + entry_time, duration) / GameData.spawn_interval(_selected_stage, t + entry_time, id)
			text = "%s  ·  체력 %.1f   피해 %.1f   일반 적 %.1f → %.1f마리/초 (%d초 후)" % [
				diff["name"], health, damage, rate, later, int(entry_time)]
		elif elite_rate > 0.0:
			text = "%s · 체력 %.1f · 피해 %.1f · 정예 %.1f%% (체력 %.1f) · %.1f마리/초" % [
				diff.name, health, damage, elite_rate, GameData.mob_health(enemy, _selected_stage, t, id, true), rate]
		else:
			text = "%s  ·  체력 %.1f   피해 %.1f   정예 %.1f%%   초당 약 %.1f마리" % [
				diff["name"], health, damage, elite_rate, rate]
		text += "\n경험치 ×%.2f · 조각 ×%.2f · 장비 %s" % [
			diff.xp, profile.shard_mult, EquipmentData.drop_level_text(profile.drop_level)]
		text += ("\n" if _portrait else "   ·   ") + "전설 1개 이상  생존 %.2f%% / 보스 격파 %.2f%%" % [
			EquipmentData.legendary_chance(profile), EquipmentData.legendary_chance(clear)]
		_briefing_rows[id].text = text


func _goal_caption() -> String:
	var base := Game.starting_evolution_goal
	var title := "목표 지정" if base.is_empty() else String(GameData.EVOLUTIONS[base]["name"])
	var key := "Y" if not Input.get_connected_joypads().is_empty() else "G"
	return "진화 · %s  (%s)" % [title, key] if not DisplayServer.is_touchscreen_available() else "진화 · " + title


func _open_goal_picker() -> void:
	if _goal_picker != null:
		return
	_briefing_content.hide()
	_goal_picker = VBoxContainer.new()
	_goal_picker.alignment = BoxContainer.ALIGNMENT_CENTER
	_goal_picker.add_theme_constant_override("separation", 10 if _portrait else 5)
	_briefing_content.get_parent().add_child(_goal_picker)
	_brief_line(_goal_picker, "%s · 출전 진화 목표" % CharacterData.display_name(Game.selected_character), 26, UIKit.GOLD)
	_goal_hint = _brief_line(_goal_picker, "짝수 레벨에 목표 카드 보장  ·  재료 수는 무기 획득 포함, 최종 진화 제외", 16, UIKit.MINT)
	var buttons: Array[Button] = []
	var selected := 0
	var levels := Player.starting_weapon_levels()
	var needed := {}
	var routes := GameData.EVOLUTIONS.keys()
	for base in routes:
		needed[base] = Player.evolution_material_count(base, levels)
	routes.sort_custom(func(a, b):
		if needed[a] == needed[b]:
			return String(GameData.EVOLUTIONS[a]["name"]) < String(GameData.EVOLUTIONS[b]["name"])
		return needed[a] < needed[b])
	for base in routes:
		var evo: Dictionary = GameData.EVOLUTIONS[base]
		var weapon: Dictionary = GameData.WEAPONS[base]
		var passive: Dictionary = GameData.PASSIVES[evo["passive"]]
		var active: bool = Game.starting_evolution_goal == base
		var start_level := int(levels.get(base, 0))
		var start_text := "시작 Lv.%d" % start_level if start_level > 0 else "획득 필요"
		var caption := "%s%s   ·   재료 %d장" % ["✓ " if active else "", evo["name"], needed[base]]
		caption += "\n" if _portrait else "      "
		caption += "%s (%s → Lv.%d)  +  %s Lv.%d" % [
			weapon["name"], start_text, weapon["max_level"], passive["name"], evo["passive_level"]]
		var option := UIKit.button(caption, Vector2(0, 66 if _portrait else 46))
		option.add_theme_font_size_override("font_size", 17)
		option.add_theme_constant_override("line_spacing", 0)
		option.icon = load(String(evo["icon"]))
		option.add_theme_constant_override("icon_max_width", 32)
		UIKit.apply_tab_style(option, active)
		option.pressed.connect(_select_starting_goal.bind(base))
		_goal_picker.add_child(option)
		if active:
			selected = buttons.size()
		buttons.append(option)
	var clear := UIKit.button("이 달곰의 목표 해제" if not Game.starting_evolution_goal.is_empty() else "✓ 목표 없음", Vector2(0, 50))
	clear.pressed.connect(_select_starting_goal.bind(""))
	_goal_picker.add_child(clear)
	buttons.append(clear)
	var cancel := UIKit.button("변경 없이 돌아가기", Vector2(0, 50))
	cancel.pressed.connect(_close_goal_picker)
	_goal_picker.add_child(cancel)
	buttons.append(cancel)
	for i in buttons.size():
		var previous := buttons[i].get_path_to(buttons[i - 1])
		var next := buttons[i].get_path_to(buttons[(i + 1) % buttons.size()])
		buttons[i].focus_neighbor_top = previous
		buttons[i].focus_neighbor_bottom = next
		buttons[i].focus_neighbor_left = previous
		buttons[i].focus_neighbor_right = next
		buttons[i].focus_previous = previous
		buttons[i].focus_next = next
	buttons[selected].grab_focus()
	if _rotation_briefing.is_empty():
		Audio.play_click()


func _select_starting_goal(base: String) -> void:
	var previous := Game.starting_evolution_goal
	if previous != base:
		Game.starting_evolution_goal = base
		if not Game.save_settings():
			Game.starting_evolution_goal = previous
			_goal_hint.text = "저장하지 못했습니다. 기존 목표를 유지합니다."
			_goal_hint.add_theme_color_override("font_color", UIKit.CORAL)
			return
	_close_goal_picker()


func _close_goal_picker() -> void:
	_goal_picker.hide()
	_goal_picker.queue_free()
	_goal_picker = null
	_goal_hint = null
	_goal_button.text = _goal_caption()
	_briefing_content.show()
	_goal_button.grab_focus()
	Audio.play_click()


func _refresh_briefing() -> void:
	for id in _briefing_rows:
		UIKit.apply_tab_style(_briefing_rows[id], id == _selected_diff)
	var option: Button = _briefing_rows[_selected_diff]
	option.grab_focus()
	if _damage_view:
		_briefing_record.text = "%s 출전 기준 · 같은 공격 반복 피격 · 회복과 부활 제외" % CharacterData.display_name(Game.selected_character)
		return
	var record := Game.get_stage_record(_selected_stage, _selected_diff)
	var selected := String(GameData.difficulty(_selected_diff)["name"])
	if int(record.get("clears", 0)) > 0:
		_briefing_record.text = "%s  ·  클리어 %d회  ·  최다 처치 %d  ·  최고 Lv.%d" % [
			selected, record["clears"], record.get("best_kills", 0), record.get("best_level", 1)]
		if float(record.get("best_time", 0.0)) > 0.0:
			_briefing_record.text += "  ·  최단 " + GameData.format_time(float(record["best_time"]))
	else:
		_briefing_record.text = "%s  ·  아직 클리어 기록이 없습니다" % selected


func _close_briefing() -> void:
	if _goal_picker != null:
		_close_goal_picker()
		return
	_briefing.queue_free()
	_briefing_content = null
	_goal_button = null
	_briefing = null
	_briefing_record = null
	_briefing_rows.clear()
	_damage_toggle = null
	_phase_tabs.clear()
	_phase_advice = null
	_phase_name = null
	_phase_icon = null
	_next_enemy = null
	_briefing_button.grab_focus()
	Audio.play_click()


func _build_daily_modal() -> void:
	_daily_modal = Control.new()
	_daily_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_daily_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_daily_modal.visible = false
	add_child(_daily_modal)
	var dim := UIKit.dimmer(0.72)
	_daily_modal.add_child(dim)

	var pw := 656.0
	var ph := 608.0
	var panel := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99), UIKit.GOLD, 2)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.size = Vector2(pw, ph)
	panel.position = ((UIFit.PORTRAIT if _portrait else UIFit.DESIGN) - panel.size) * 0.5
	_daily_modal.add_child(panel)

	var title := UIKit.label("오늘의 도전", 30, UIKit.GOLD, 4)
	title.position = Vector2(26, 20)
	panel.add_child(title)
	_daily_modal_date = UIKit.label("", 15, UIKit.MUTED)
	_daily_modal_date.position = Vector2(28, 66)
	panel.add_child(_daily_modal_date)

	_daily_landscape = TextureRect.new()
	_daily_landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_daily_landscape.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	UIKit.place(_daily_landscape, 424, 24, 204, 118)
	panel.add_child(_daily_landscape)
	_daily_modal_desc = UIKit.label("", 20, UIKit.CREAM)
	UIKit.place(_daily_modal_desc, 28, 98, 386, 56)
	_daily_modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_daily_modal_desc)

	_daily_rule = UIKit.label("", 18, UIKit.GOLD_L)
	_daily_boss = UIKit.label("", 17, UIKit.CREAM)
	_daily_rewards = UIKit.label("", 17, UIKit.MINT)
	var rows := [_daily_rule, _daily_boss, _daily_rewards]
	for i in rows.size():
		var row := UIKit.panel(UIKit.INK, UIKit.BORDER, 1)
		UIKit.place(row, 26, 158 + 106 * i, pw - 52, 98)
		panel.add_child(row)
		var detail: Label = rows[i]
		detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UIKit.place(detail, 16, 4, row.size.x - 32, 90)
		row.add_child(detail)
	_daily_modal_best = UIKit.label("", 16, UIKit.MINT)
	UIKit.place(_daily_modal_best, 28, 486, pw - 56, 38)
	panel.add_child(_daily_modal_best)

	var confirm := UIKit.button("도전 시작", Vector2(342, 58))
	confirm.position = Vector2(286, 526)
	UIKit.apply_tab_style(confirm, true)
	confirm.add_theme_font_size_override("font_size", 20)
	confirm.pressed.connect(_confirm_daily)
	panel.add_child(confirm)
	var cancel := UIKit.button("돌아가기", Vector2(240, 58))
	cancel.position = Vector2(28, 526)
	cancel.add_theme_font_size_override("font_size", 18)
	cancel.pressed.connect(_close_daily_modal)
	panel.add_child(cancel)
	_daily_confirm = confirm
	_daily_cancel = cancel
	_daily_timer = Timer.new()
	_daily_timer.wait_time = 1.0
	_daily_timer.ignore_time_scale = true
	_daily_timer.timeout.connect(_update_daily_clock)
	_daily_modal.add_child(_daily_timer)
	for button in [confirm, cancel]:
		var other: NodePath = button.get_path_to(cancel if button == confirm else confirm)
		button.focus_next = other
		button.focus_previous = other
		button.focus_neighbor_left = other
		button.focus_neighbor_right = other
		button.focus_neighbor_top = other
		button.focus_neighbor_bottom = other


func _build_weekly_modal() -> void:
	_weekly_modal = Control.new()
	_weekly_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weekly_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_weekly_modal.visible = false
	add_child(_weekly_modal)
	var dim := UIKit.dimmer(0.72)
	_weekly_modal.add_child(dim)
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	var panel := UIKit.panel(Color("101731"), UIKit.GOLD, 2)
	panel.size = Vector2(660, 540)
	panel.position = (design - panel.size) * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_weekly_modal.add_child(panel)
	var title := UIKit.label("이번 주 기록", 30, UIKit.GOLD, 5)
	UIKit.place(title, 30, 22, 280, 44)
	panel.add_child(title)
	_weekly_reset = UIKit.label("", 17, UIKit.CREAM)
	_weekly_reset.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIKit.place(_weekly_reset, 280, 34, 350, 32)
	panel.add_child(_weekly_reset)
	var reward := UIKit.panel(Color("213149"), UIKit.EDGE, 2)
	UIKit.place(reward, 28, 86, 604, 112)
	panel.add_child(reward)
	var trophy := UIKit.icon("res://assets/art/ui/icon_trophy.png", 60)
	trophy.position = Vector2(18, 25)
	reward.add_child(trophy)
	_weekly_reward = UIKit.label("", 21, UIKit.GOLD_L)
	UIKit.place(_weekly_reward, 96, 16, 495, 34)
	reward.add_child(_weekly_reward)
	var rule := UIKit.label("전선 또는 일일 도전에서 보스를 처치하고 승리하면\n매주 한 번 자동 지급됩니다.", 16, UIKit.CREAM)
	UIKit.place(rule, 96, 53, 495, 54)
	reward.add_child(rule)
	for i in 4:
		var row := UIKit.label("", 17 if i < 3 else 20, UIKit.CREAM if i < 3 else UIKit.MINT)
		UIKit.place(row, 32, 217 + i * 46, 596, 42)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.add_child(row)
		_weekly_rows.append(row)
	var reset_note := UIKit.label("전투 종료 시점 기준  ·  매주 월요일 00:00 UTC 초기화", 15, UIKit.MUTED)
	reset_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(reset_note, 28, 410, 604, 28)
	panel.add_child(reset_note)
	_weekly_close = UIKit.button("닫기", Vector2(208, 54))
	_weekly_close.position = Vector2(226, 460)
	_weekly_close.pressed.connect(_close_weekly)
	panel.add_child(_weekly_close)
	_weekly_close.focus_neighbor_top = NodePath(".")
	_weekly_close.focus_neighbor_bottom = NodePath(".")
	_weekly_close.focus_neighbor_left = NodePath(".")
	_weekly_close.focus_neighbor_right = NodePath(".")
	_weekly_timer = Timer.new()
	_weekly_timer.wait_time = 1.0
	_weekly_timer.ignore_time_scale = true
	_weekly_timer.timeout.connect(_update_weekly_clock)
	_weekly_modal.add_child(_weekly_timer)


func _update_weekly_clock() -> void:
	if _shown_week != Game.current_week_key():
		var lines := Game.weekly_lines()
		_shown_week = Game.weekly_key
		for i in _weekly_rows.size():
			_weekly_rows[i].text = lines[i]
		var claimed := Game.weekly_boss_reward_key == _shown_week
		_weekly_reward.text = "주간 보스  ·  ◆ %d  ·  %s" % [Game.WEEKLY_BOSS_DIAMONDS, "수령 완료" if claimed else "도전 가능"]
		_weekly_reward.add_theme_color_override("font_color", UIKit.MINT if claimed else UIKit.GOLD_L)
	var left := Game.weekly_seconds_left()
	_weekly_reset.text = "초기화까지 %d일 %02d:%02d:%02d" % [left / 86400, left / 3600 % 24, left / 60 % 60, left % 60]


func _open_weekly(restoring: bool = false) -> void:
	_shown_week = ""
	_update_weekly_clock()
	_weekly_modal.show()
	_weekly_timer.start()
	_weekly_close.grab_focus()
	if not restoring:
		Audio.play_click()


func _close_weekly() -> void:
	_weekly_timer.stop()
	_weekly_modal.hide()
	_weekly_button.grab_focus()
	Audio.play_click()


func _build_stage_modal() -> void:
	_stage_modal = Control.new()
	_stage_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_modal.visible = false
	add_child(_stage_modal)
	_stage_modal.add_child(UIKit.dimmer(0.92))
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	var pw := 660.0 if _portrait else 788.0
	var rows := 5 if _portrait else 2
	var grid_bottom := 155.0 + float(rows) * 70.0
	var close_h := 48.0
	var close_gap := 14.0
	var bottom_margin := 24.0
	var ph := grid_bottom + close_gap + close_h + bottom_margin
	_stage_modal_panel = UIKit.panel(Color(0.035, 0.058, 0.09, 0.995), UIKit.GOLD, 3)
	_stage_modal_panel.position = Vector2((design.x - pw) * 0.5, (design.y - ph) * 0.5)
	_stage_modal_panel.size = Vector2(pw, ph)
	_stage_modal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_modal.add_child(_stage_modal_panel)
	var panel := _stage_modal_panel
	var over := UIKit.label("CHAPTER STAGES", 12, UIKit.MINT)
	over.position = Vector2(28, 18)
	panel.add_child(over)
	_stage_modal_title = UIKit.label("", 28, UIKit.GOLD, 5)
	_stage_modal_title.position = Vector2(26, 38)
	_stage_modal_title.size = Vector2(pw - 52, 40)
	panel.add_child(_stage_modal_title)
	_stage_modal_info = UIKit.label("", 12, UIKit.CREAM)
	_stage_modal_info.position = Vector2(28, 88)
	_stage_modal_info.size = Vector2(pw - 56, 38)
	_stage_modal_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_stage_modal_info)
	var choose_hint := UIKit.label("시간 종료까지 생존하거나 보스를 처치하면 전선 클리어", 12, UIKit.MUTED)
	choose_hint.position = Vector2(28, 132)
	panel.add_child(choose_hint)
	for i in GameData.CHAPTER_STAGE_COUNT:
		var button := UIKit.button("", Vector2(140, 58) if not _portrait else Vector2(296, 58))
		if i + 1 == GameData.CHAPTER_STAGE_COUNT:
			button.icon = preload("res://scripts/chapter_emblem.gd").texture("crown")
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 22)
			button.add_theme_color_override("icon_normal_color", UIKit.GOLD_L)
		button.add_theme_font_size_override("font_size", 14 if not _portrait else 16)
		button.position = (Vector2(28 + (i % 5) * 148, 155 + floori(float(i) / 5.0) * 70) if not _portrait
			else Vector2(28 + (i % 2) * 306, 155 + floori(float(i) / 2.0) * 70))
		button.pressed.connect(_choose_stage.bind(i + 1))
		panel.add_child(button)
		_stage_modal_buttons.append(button)
	var close := UIKit.button("닫기", Vector2(180, close_h))
	close.position = Vector2((pw - 180.0) * 0.5, ph - bottom_margin - close_h)
	close.add_theme_font_size_override("font_size", 18)
	close.pressed.connect(_close_stage_picker)
	panel.add_child(close)
	_stage_modal_close = close


func _close_stage_picker() -> void:
	_stage_modal.hide()
	_start_btn.grab_focus()
	Audio.play_click()


func _open_stage_picker(chapter: String) -> void:
	if not Game.is_stage_unlocked(GameData.campaign_stage_id(chapter, 1)):
		if _stage_hint != null:
			_stage_hint.visible = true
			_stage_hint.text = "이전 챕터의 마지막 전선에서 생존하거나 보스를 처치하세요."
		return
	_stage_modal_chapter = chapter
	var info: Dictionary = GameData.STAGES[chapter]
	var boss: Dictionary = GameData.chapter_boss_data(chapter)
	var claimed := Game.chapter_boss_claimed(chapter)
	_stage_modal_title.text = "제%d장 · %s" % [int(info.get("num", 1)), String(info.get("short", ""))]
	_stage_modal_info.text = "챕터 보스  %s  ·  %s\n%s" % [
		String(boss.get("name", "")), String((boss.get("skill", {}) as Dictionary).get("name", "")),
		Game.chapter_reward_hint(chapter),
	]
	var focus: Button = _stage_modal_buttons[0]
	var available: Array[Button] = []
	for i in GameData.CHAPTER_STAGE_COUNT:
		var number := i + 1
		var id := GameData.campaign_stage_id(chapter, number)
		var button: Button = _stage_modal_buttons[i]
		var unlocked := Game.is_stage_unlocked(id)
		var cleared := Game.has_cleared(id)
		button.disabled = not unlocked
		var is_boss := number == GameData.CHAPTER_STAGE_COUNT
		var status := "  ✓" if cleared else ("  보스" if is_boss else "")
		if is_boss and cleared:
			status = "  격파" if claimed else "  생존"
		if not unlocked:
			status = "  잠금"
		else:
			available.append(button)
			if id == _selected_stage or chapter != GameData.chapter_of(_selected_stage):
				focus = button
		button.text = "%d-%d%s" % [int(info.get("num", 1)), number, status]
		var unique_enemy := GameData.chapter_enemy(id)
		button.tooltip_text = _stage_modal_info.text if is_boss else "전장 변이 적 · %s" % String(unique_enemy.get("name", ""))
		button.add_theme_color_override("font_color",
			UIKit.GOLD_L if number == 10 and unlocked else (UIKit.MINT if cleared else UIKit.CREAM))
		button.add_theme_color_override("font_disabled_color", UIKit.MUTED.darkened(0.25))
		if chapter == GameData.chapter_of(_selected_stage) and number == GameData.stage_number(_selected_stage):
			button.add_theme_stylebox_override("normal",
				UIKit.style(Color(0.10, 0.15, 0.21, 0.99), UIKit.GOLD, 2, 0))
		else:
			button.add_theme_stylebox_override("normal",
				UIKit.style(Color(0.055, 0.085, 0.12, 0.98), UIKit.BORDER, 1, 0))
	# 잠긴 전장과 배경 메뉴를 건너뛰고 열린 전장과 닫기 사이에서 이동한다.
	var columns := 2 if _portrait else 5
	available.append(_stage_modal_close)
	for i in available.size():
		var current := available[i]
		current.focus_previous = current.get_path_to(available[i - 1])
		current.focus_next = current.get_path_to(available[(i + 1) % available.size()])
		current.focus_neighbor_left = current.focus_previous
		current.focus_neighbor_right = current.focus_next
		if current == _stage_modal_close:
			current.focus_neighbor_top = current.get_path_to(focus)
			current.focus_neighbor_bottom = current.get_path_to(available[0])
		else:
			current.focus_neighbor_top = current.get_path_to(available[i - columns] if i >= columns else _stage_modal_close)
			current.focus_neighbor_bottom = current.get_path_to(available[mini(i + columns, available.size() - 1)])
	_stage_modal.visible = true
	focus.grab_focus()
	if _rotation_chapter.is_empty():
		Audio.play_click()


func _choose_stage(number: int) -> void:
	if _stage_modal_chapter == "":
		return
	var id := GameData.campaign_stage_id(_stage_modal_chapter, number)
	if not Game.is_stage_unlocked(id):
		return
	_selected_stage = id
	Game.select_stage(id, _selected_diff)
	_stage_modal.visible = false
	_refresh()
	_ensure_page(id)
	_start_btn.grab_focus()
	Audio.play_click()



func _build_carousel() -> void:
	_carousel = Control.new()
	_carousel.name = "FrontCarousel"
	if _portrait:
		UIKit.place(_carousel, 20, 200, _stride, _carousel_h)
	else:
		UIKit.place(_carousel, 26, 154, _stride, _carousel_h)
	_carousel.clip_contents = true
	_carousel.mouse_filter = Control.MOUSE_FILTER_STOP
	_carousel.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_carousel.gui_input.connect(_on_carousel_input)
	_carousel.mouse_exited.connect(_clear_hover)
	add_child(_carousel)

	_strip = Control.new()
	_strip.name = "Pages"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.position = Vector2.ZERO
	_strip.size = Vector2(_stride * float(_page_count), _carousel_h)
	_carousel.add_child(_strip)

	for p in _page_count:
		var page := Control.new()
		page.name = "Page%d" % (p + 1)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.position = Vector2(_stride * float(p), 0)
		page.size = Vector2(_stride, _carousel_h)
		_strip.add_child(page)
		var per_page := 1 if _portrait else PAGE_SIZE
		for i in per_page:
			var idx := p * per_page + i
			if idx >= GameData.STAGE_ORDER.size():
				break
			var id: String = GameData.STAGE_ORDER[idx]
			var card := _make_stage_card(id, idx)
			var card_x := _card_left if _portrait else 19.0 + float(i) * (CARD_W + CARD_GAP)
			UIKit.place(card["root"], card_x, _card_top, CARD_W, CARD_H)
			if _portrait:
				card["root"].scale = Vector2(PORTRAIT_SCALE, PORTRAIT_SCALE)
			page.add_child(card["root"])
			_cards[id] = card

	_prev_btn = _make_page_arrow("<", Vector2(36, 448) if _portrait else Vector2(1, 296))
	_prev_btn.pressed.connect(func() -> void: _go_page(_page - 1, true, true))
	add_child(_prev_btn)
	_next_btn = _make_page_arrow(">", Vector2(604, 448) if _portrait else Vector2(1240, 296))
	_next_btn.pressed.connect(func() -> void: _go_page(_page + 1, true, true))
	add_child(_next_btn)


func _make_page_arrow(glyph: String, pos: Vector2) -> Button:
	var button := Button.new()
	button.text = glyph
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(80 if _portrait else 38, 110)
	button.position = pos
	button.size = button.custom_minimum_size
	button.add_theme_font_size_override("font_size", 38)
	button.add_theme_color_override("font_color", Color(0.9, 0.92, 0.96, 0.72))
	button.add_theme_color_override("font_hover_color", UIKit.GOLD)
	button.add_theme_color_override("font_pressed_color", UIKit.GOLD)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func _enemy_icon(id: String, pixels: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = GameData.enemy_texture(id)
	icon.custom_minimum_size = Vector2(pixels, pixels)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = GameData.enemy_filter(icon.texture)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _landscape_texture(info: Dictionary) -> AtlasTexture:
	var landscape := AtlasTexture.new()
	landscape.atlas = load(String(info["thumb"]))
	landscape.region = info["thumb_region"]
	landscape.filter_clip = true
	return landscape


func _make_stage_card(id: String, _index: int) -> Dictionary:
	var info: Dictionary = GameData.STAGES[id]
	var accent: Color = info["accent"]
	var root := UIKit.panel(Color(0.045, 0.07, 0.105, 0.94), UIKit.BORDER, 2)
	root.custom_minimum_size = Vector2(CARD_W, CARD_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_contents = true

	var stripe := ColorRect.new()
	stripe.color = accent
	stripe.position = Vector2(2, 2)
	stripe.size = Vector2(232, 4)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stripe)

	var img := TextureRect.new()
	img.texture = _landscape_texture(info)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.custom_minimum_size = Vector2.ZERO
	img.position = Vector2(16, 16)
	img.size = Vector2(204, 118)
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(img)

	# 전장 바닥과 같은 픽셀 문양을 챕터 번호 옆에 표시한다.
	var num_bg := UIKit.panel(Color(0.035, 0.055, 0.08, 0.96), accent, 2)
	UIKit.place(num_bg, 22, 22, 66, 30)
	var gem := TextureRect.new()
	gem.texture = preload("res://scripts/chapter_emblem.gd").texture(id)
	gem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gem.modulate = accent.lightened(0.28)
	UIKit.place(gem, 5, 4, 22, 22)
	num_bg.add_child(gem)
	var num := UIKit.label("%02d" % int(info["num"]), 15, UIKit.CREAM, 2)
	num.position = Vector2(29, 3)
	num.size = Vector2(31, 22)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_bg.add_child(num)
	var underline := ColorRect.new()
	underline.color = Color(accent.r, accent.g, accent.b, 0.75)
	underline.position = Vector2(30, 24)
	underline.size = Vector2(28, 2)
	underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num_bg.add_child(underline)
	root.add_child(num_bg)

	var name_label := UIKit.label(String(info["short"]), 18, UIKit.CREAM, 3)
	name_label.position = Vector2(16, 142)
	name_label.size = Vector2(204, 26)
	root.add_child(name_label)

	var desc := UIKit.label(String(info["subtitle"]), 12, Color(0.78, 0.82, 0.86))
	desc.position = Vector2(16, 168)
	desc.size = Vector2(204, 22)
	desc.autowrap_mode = TextServer.AUTOWRAP_OFF
	root.add_child(desc)

	var icon_label := UIKit.label("출현", 11, UIKit.MUTED)
	icon_label.position = Vector2(16, 199)
	root.add_child(icon_label)
	var icons: Array = info["enemy_icons"]
	for i in mini(3, icons.size()):
		var enemy_id: String = icons[i]
		var icon := _enemy_icon(enemy_id, 25)
		icon.position = Vector2(56 + i * 34, 194)
		root.add_child(icon)

	var text_color := accent.lightened(0.42) if accent.get_luminance() < 0.45 else accent
	var boss := UIKit.label("10번째 전장 · 챕터 보스", 11, text_color)
	boss.position = Vector2(16, 230)
	boss.size = Vector2(204, 18)
	root.add_child(boss)
	var chapter_boss: Dictionary = GameData.chapter_boss_data(id)
	var boss_name := UIKit.label(String(chapter_boss.get("name", GameData.ENEMIES[info["boss"]]["name"])), 11, text_color)
	boss_name.position = Vector2(16, 248)
	boss_name.size = Vector2(204, 18)
	root.add_child(boss_name)

	var rec := UIKit.label("", 11, UIKit.MINT)
	rec.position = Vector2(16, 276)
	rec.size = Vector2(204, 18)
	root.add_child(rec)

	var footer := UIKit.panel(UIKit.INK, accent.darkened(0.4), 1)
	UIKit.place(footer, 12, 302, 206, 52)
	root.add_child(footer)
	var action := UIKit.label("", 14, text_color)
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIKit.place(action, 4, 2, 198, 48)
	footer.add_child(action)

	var lock := UIKit.label("미개방", 15, Color(1.0, 0.72, 0.35), 3)
	lock.position = Vector2(16, 54)
	lock.size = Vector2(204, 24)
	lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock.visible = false
	root.add_child(lock)

	_ignore_mouse(root)
	return {"root": root, "stripe": stripe, "record": rec, "accent": accent, "lock": lock,
		"landscape": img, "action": action}


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)


func _make_diff_chip(id: String, index: int) -> Dictionary:
	var info: Dictionary = GameData.DIFFICULTIES[id]
	var root := UIKit.panel(Color(0.06, 0.09, 0.13, 0.95), UIKit.BORDER, 2)
	if _portrait:
		var col := index % 2
		var row := floori(float(index) / 2.0)
		UIKit.place(root, 20 + col * 350, 856 + row * 80, 330, 68)
	else:
		UIKit.place(root, 86 + index * 282, 534, 266, 52)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var name_label := UIKit.label(String(info["name"]), 19 if not _portrait else 18, UIKit.CREAM, 2)
	name_label.position = Vector2(14, 7)
	root.add_child(name_label)
	var tag := UIKit.label("경험치 ×%.2f" % float(info["xp"]), 13, info["color"])
	tag.position = Vector2(92, 12 if _portrait else 13)
	tag.size = Vector2(root.size.x - tag.position.x - 14, 18)
	tag.clip_text = true
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(tag)
	var mod := UIKit.label(_diff_mods(id), 12 if not _portrait else 15, UIKit.MUTED)
	mod.position = Vector2(14, 30) if not _portrait else Vector2(14, 40)
	root.add_child(mod)
	root.gui_input.connect(_on_diff_input.bind(id))
	root.mouse_entered.connect(func():
		if _selected_diff != id:
			root.add_theme_stylebox_override("panel", UIKit.style(Color(0.09, 0.13, 0.18, 0.98), info["color"].darkened(0.35), 2, 0))
	)
	root.mouse_exited.connect(func():
		if _selected_diff != id:
			root.add_theme_stylebox_override("panel", UIKit.style(Color(0.06, 0.09, 0.13, 0.95), UIKit.BORDER, 2, 0))
	)
	return {"root": root, "accent": info["color"]}


func _diff_mods(id: String) -> String:
	var d := GameData.difficulty(id)
	return "체력 %.0f%%  피해 %.0f%%  출현 간격 %.0f%%" % [float(d["hp"]) * 100, float(d["damage"]) * 100, float(d["spawn"]) * 100]


# ------------------------------------------------------------------ carousel
func _on_carousel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_drag(mb.position)
			else:
				_end_drag(mb.position)
			accept_event()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
			_go_page(_page - 1, true, true)
			accept_event()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			_go_page(_page + 1, true, true)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_move_drag(mm.position)
		else:
			_update_hover(mm.position)


func _begin_drag(pos: Vector2) -> void:
	_dragging = true
	_kill_page_tween()
	_drag_start = pos
	_drag_last = pos
	_drag_start_ms = Time.get_ticks_msec()
	_drag_moved = 0.0
	_carousel.mouse_default_cursor_shape = Control.CURSOR_DRAG
	if _hover_stage != "":
		_hover_stage = ""
		_refresh()


func _move_drag(pos: Vector2) -> void:
	var dx := pos.x - _drag_last.x
	_drag_last = pos
	_drag_moved += absf(dx)
	var min_x := -float(_page_count - 1) * _stride
	var raw := _strip.position.x + dx
	if raw > 0.0:
		raw *= 0.35
	elif raw < min_x:
		raw = min_x + (raw - min_x) * 0.35
	_strip.position.x = raw


func _end_drag(pos: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	var dx := pos.x - _drag_start.x
	var elapsed := maxf(0.016, float(Time.get_ticks_msec() - _drag_start_ms) / 1000.0)
	var speed := dx / elapsed
	if _drag_moved < 12.0 and absf(dx) < 12.0:
		var id := _card_at(_drag_start)
		if id != "":
			_open_stage_picker(id)
		_go_page(_page)
	else:
		var target := _page
		if dx <= -SWIPE_DIST or speed <= -SWIPE_SPEED:
			target += 1
		elif dx >= SWIPE_DIST or speed >= SWIPE_SPEED:
			target -= 1
		_go_page(target, true, true)
	_hover_stage = ""
	_refresh()


func _go_page(target: int, animate: bool = true, select_visible: bool = false) -> void:
	_page = clampi(target, 0, _page_count - 1)
	var x := -float(_page) * _stride
	_kill_page_tween()
	if animate and not is_equal_approx(_strip.position.x, x):
		_page_tween = create_tween()
		_page_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_page_tween.tween_property(_strip, "position:x", x, 0.28)
	else:
		_strip.position.x = x
	if select_visible and _portrait:
		var chapter: String = GameData.STAGE_ORDER[_page]
		if Game.is_stage_unlocked(GameData.campaign_stage_id(chapter, 1)):
			if GameData.chapter_of(_selected_stage) != chapter:
				var chosen := GameData.campaign_stage_id(chapter, 1)
				for number in range(1, GameData.CHAPTER_STAGE_COUNT + 1):
					var candidate := GameData.campaign_stage_id(chapter, number)
					if Game.is_stage_unlocked(candidate):
						chosen = candidate
				_selected_stage = chosen
			Game.select_stage(_selected_stage, _selected_diff)
			_refresh()
			Audio.play_click()
	_update_page_ui()


func _kill_page_tween() -> void:
	if _page_tween != null and _page_tween.is_valid():
		_page_tween.kill()


func _ensure_page(id: String, animate: bool = true) -> void:
	var chapter := GameData.chapter_of(id)
	var idx := GameData.STAGE_ORDER.find(chapter)
	if idx < 0:
		return
	var page := idx if _portrait else floori(float(idx) / float(PAGE_SIZE))
	_go_page(page, animate)


func _card_at(pos: Vector2) -> String:
	if pos.y < 0.0 or pos.y > _carousel_h:
		return ""
	var local := pos.x - _strip.position.x
	var page := floori(local / _stride)
	if page < 0 or page >= _page_count:
		return ""
	var px := local - float(page) * _stride
	var idx := 0
	if _portrait:
		var left := _card_left
		if px < left or px > left + CARD_W * _card_scale:
			return ""
		if pos.y < _card_top or pos.y > _card_top + CARD_H * _card_scale:
			return ""
		idx = page
	else:
		var col := floori((px - 19.0) / (CARD_W + CARD_GAP))
		if col < 0 or col >= PAGE_SIZE:
			return ""
		var left := 19.0 + float(col) * (CARD_W + CARD_GAP)
		if px < left or px > left + CARD_W:
			return ""
		if pos.y > CARD_H:
			return ""
		idx = page * PAGE_SIZE + col
	if idx < 0 or idx >= GameData.STAGE_ORDER.size():
		return ""
	return GameData.STAGE_ORDER[idx]


func _update_hover(pos: Vector2) -> void:
	var id := _card_at(pos)
	_carousel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_DRAG
	if id == _hover_stage:
		return
	_hover_stage = id
	_refresh()


func _clear_hover() -> void:
	if _hover_stage == "":
		return
	_hover_stage = ""
	_refresh()


func _update_page_ui() -> void:
	if _page_label != null:
		_page_label.text = "페이지 %d / %d  ·  좌우로 넘기기" % [
			_page + 1, _page_count,
		]
	if _prev_btn != null:
		_prev_btn.disabled = _page <= 0
		_prev_btn.modulate.a = 0.22 if _prev_btn.disabled else 1.0
	if _next_btn != null:
		_next_btn.disabled = _page >= _page_count - 1
		_next_btn.modulate.a = 0.22 if _next_btn.disabled else 1.0


# ------------------------------------------------------------------ selection
func _on_diff_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_diff(id)


func _cycle_stage(direction: int) -> void:
	var order: Array = GameData.STAGE_ORDER
	var idx := order.find(GameData.chapter_of(_selected_stage))
	if idx < 0:
		return
	for step in range(1, order.size()):
		var candidate := String(order[(idx + direction * step + order.size() * 2) % order.size()])
		if Game.is_stage_unlocked(candidate):
			_select_stage(candidate)
			return


func _cycle_difficulty(direction: int) -> void:
	var order: Array = GameData.DIFFICULTY_ORDER
	var idx := order.find(_selected_diff)
	if idx < 0:
		return
	idx = clampi(idx + direction, 0, order.size() - 1)
	_select_diff(String(order[idx]))


func _select_stage(id: String) -> void:
	if not Game.is_stage_unlocked(id):
		if _stage_hint != null:
			_stage_hint.visible = true
			_stage_hint.text = "이전 전선을 클리어해야 다음 전선이 열립니다."
		return
	var chapter := GameData.chapter_of(id)
	var chosen := id
	if GameData.STAGES.has(id):
		chosen = GameData.campaign_stage_id(chapter, 1)
		for number in range(1, GameData.CHAPTER_STAGE_COUNT + 1):
			var candidate := GameData.campaign_stage_id(chapter, number)
			if Game.is_stage_unlocked(candidate):
				chosen = candidate
	_selected_stage = chosen
	Game.select_stage(_selected_stage, _selected_diff)
	_refresh()
	_ensure_page(chosen)
	Audio.play_click()


func _select_diff(id: String) -> void:
	_selected_diff = id
	Game.select_stage(_selected_stage, _selected_diff)
	_refresh()
	if _briefing != null:
		_refresh_briefing()
	Audio.play_click()


func _refresh() -> void:
	for id in _cards:
		var card: Dictionary = _cards[id]
		var accent: Color = card["accent"]
		var unlocked := Game.is_stage_unlocked(GameData.campaign_stage_id(id, 1))
		var selected: bool = id == GameData.chapter_of(_selected_stage)
		if selected and unlocked and _preview_stage != _selected_stage:
			if is_instance_valid(_battle_preview):
				_battle_preview.hide()
				_battle_preview.queue_free()
			_preview_stage = _selected_stage
			var preview := preload("res://scripts/ui/stage_preview.gd").new()
			preview.size = card.landscape.size
			preview.setup(_selected_stage)
			card.landscape.add_child(preview)
			_battle_preview = preview
			card.action.text = preview.caption + "\n전장 변경  ›"
		elif not selected or not unlocked:
			card.action.text = "전장 선택  ›" if unlocked else "이전 챕터 마지막 전장 클리어"
		var hovered: bool = unlocked and id == _hover_stage
		card["root"].modulate = Color(1, 1, 1, 1) if unlocked else Color(0.62, 0.62, 0.68, 1)
		card["lock"].visible = not unlocked
		card["root"].add_theme_stylebox_override("panel", UIKit.style(
			Color(0.075, 0.11, 0.155, 0.98) if (selected or hovered) else Color(0.045, 0.07, 0.105, 0.94),
			accent if (selected or hovered) else UIKit.BORDER,
			3 if selected else (3 if hovered else 2), 0))
		var cleared_count := 0
		for number in range(1, GameData.CHAPTER_STAGE_COUNT + 1):
			if Game.has_cleared(GameData.campaign_stage_id(id, number)):
				cleared_count += 1
		var progress := "%d / %d" % [cleared_count, GameData.CHAPTER_STAGE_COUNT]
		var color := UIKit.MINT
		if not unlocked:
			progress = "챕터 진행  " + progress
			color = UIKit.CORAL
		elif Game.chapter_boss_claimed(id):
			progress += "  ·  영구 보상 획득"
		elif Game.has_cleared(id):
			progress += "  ·  첫 격파 보상 남음"
			color = UIKit.GOLD_L
		else:
			progress = "챕터 진행  " + progress
		card["record"].text = progress
		card["record"].add_theme_color_override("font_color", color)
	for id in _diff_chips:
		var chip: Dictionary = _diff_chips[id]
		var accent: Color = chip["accent"]
		var selected: bool = id == _selected_diff
		chip["root"].add_theme_stylebox_override("panel", UIKit.style(
			Color(0.10, 0.15, 0.20, 0.98) if selected else Color(0.06, 0.09, 0.13, 0.95),
			accent if selected else UIKit.BORDER, 3 if selected else 2, 0))
	var diff := GameData.difficulty(_selected_diff)
	_diff_desc.text = "%s — %s" % [String(diff["name"]), String(diff["desc"])]
	_diff_desc.add_theme_color_override("font_color", diff["color"])
	if _shards_label != null:
		_shards_label.text = "◈ 달빛 조각  %d" % Game.shards
	if _start_btn != null:
		var current_stage := GameData.stage(_selected_stage)
		_start_btn.text = "출격 %s" % String(current_stage.get("stage_label", "1-1"))
	if _stage_hint != null:
		_stage_hint.visible = false
	if _character_btn != null:
		_character_btn.text = "친구 · %s" % CharacterData.display_name(Game.selected_character)
	if _endless_btn != null:
		var unlocked := Game.is_endless_unlocked()
		if _portrait:
			_endless_btn.text = "무한" if unlocked else "무한 잠금"
		else:
			_endless_btn.text = "무한 모드" if unlocked else "무한 잠금"
		_endless_btn.tooltip_text = "끝없이 버티는 모드" if unlocked else Game.endless_unlock_hint()
		if unlocked:
			var er: Dictionary = Game.endless_best(_selected_stage)
			if float(er.get("best_time", 0.0)) > 0.0:
				_endless_btn.tooltip_text = "무한 최고 기록 · %s · %d 킬 · 보스 %d마리" % [
					GameData.format_time(float(er.get("best_time", 0.0))),
					int(er.get("best_kills", 0)),
					int(er.get("best_boss_kills", 0)),
				]
		_endless_btn.modulate = Color(1, 1, 1, 1) if unlocked else Color(0.7, 0.7, 0.75, 1)
	if _daily_btn != null:
		if Game.daily_info.is_empty() or String(Game.daily_info.get("date", "")) != Game.daily_key():
			Game.prepare_daily()
		var mod: Dictionary = Game.daily_info.get("modifier", {})
		var daily_stage := GameData.stage(String(Game.daily_info.get("stage", "forest")))
		_daily_btn.tooltip_text = "오늘의 도전 · %s · %s · %s" % [
			String(daily_stage["short"]),
			String(GameData.difficulty(String(Game.daily_info.get("diff", "normal")))["name"]),
			String(mod.get("name", "")),
		]
	_update_page_ui()


func _start() -> void:
	if _starting:
		return
	if not Game.is_stage_unlocked(_selected_stage):
		if _stage_hint != null:
			_stage_hint.visible = true
			_stage_hint.text = "이전 전선을 클리어해야 다음 전선이 열립니다."
		return
	_request_run("campaign")


func _start_endless() -> void:
	if _starting:
		return
	if not Game.is_endless_unlocked():
		if _stage_hint != null:
			_stage_hint.visible = true
			_stage_hint.text = Game.endless_unlock_hint()
		return
	_request_run("endless")


func _daily_rule_detail(info: Dictionary, loadout: Dictionary) -> String:
	var mod: Dictionary = info.modifier
	var diff := GameData.difficulty(info.diff)
	var enemy := GameData.chapter_enemy(info.stage)
	match mod.id:
		"swarm":
			var interval := GameData.spawn_interval(info.stage, 0.0, info.diff)
			return "시작 시 적 출현 간격  %.2f초 → %.2f초" % [interval, interval * float(mod.spawn)]
		"elite":
			var chance := GameData.elite_chance(100.0, diff.elite)
			var boosted := GameData.elite_chance(100.0, diff.elite, mod.elite)
			return "40초부터 증가 · 100초 이후  %.1f%% → %.1f%%" % [chance * 100.0, boosted * 100.0]
		"magnet":
			return "출전 시 획득 반경  %.1f → %.1f" % [loadout.pickup_radius, float(loadout.pickup_radius) + float(mod.pickup)]
		"frenzy":
			var speed := float(enemy.speed) * float(diff.speed)
			return "%s 기본 이동 속도  %.1f → %.1f" % [enemy.name, speed, speed * float(mod.speed)]
		_:
			var hp := GameData.mob_health(enemy, info.stage, 0.0, info.diff)
			var detail := "시작 시 %s 체력  %.1f → %.1f" % [enemy.name, hp, hp * float(mod.get("hp", 1.0))]
			if mod.id == "glass":
				var damage := GameData.mob_damage(enemy, info.stage, 0.0, info.diff)
				detail += "\n방어 적용 후 접촉 피해  %.1f → %.1f" % [Player.damage_after_armor(damage, loadout.armor),
					Player.damage_after_armor(damage * float(mod.damage), loadout.armor)]
			return detail


func _show_daily_details(info: Dictionary, stage: Dictionary) -> void:
	var mod: Dictionary = info.modifier
	var loadout := Player.starting_loadout()
	_daily_landscape.texture = _landscape_texture(stage)
	for child in _daily_landscape.get_children():
		child.queue_free()
	var preview := preload("res://scripts/ui/stage_preview.gd").new()
	preview.size = _daily_landscape.size
	preview.setup(info.stage)
	_daily_landscape.add_child(preview)
	_daily_rule.text = "%s  ·  %s\n%s" % [mod.name, mod.desc, _daily_rule_detail(info, loadout)]
	var boss := GameData.enemy_data(stage.boss)
	var stats := GameData.boss_stats(boss, info.stage, info.diff)
	var chapter := GameData.chapter_boss_for_stage(info.stage)
	var hit := GameData.representative_hit(boss, chapter.get("skill", {}))
	var power := float(stats.damage) * float(mod.get("damage", 1.0))
	var damage := Player.damage_after_armor(power * float(hit.scale), loadout.armor)
	_daily_boss.text = "%s 등장  ·  %s  ·  체력 %.1f\n%s 체력 %.1f  ·  %s 1회 피해 %.1f\n동일 공격 %d회째 체력 소진 (회복·부활 제외)" % [
		GameData.format_time(stage.boss_time), stage.get("chapter_boss_name", boss.name),
		float(stats.hp) * float(mod.get("hp", 1.0)), CharacterData.display_name(Game.selected_character),
		loadout.max_hp, hit.name, damage, ceili(float(loadout.max_hp) / damage)]
	if hit.has("orb_scale"):
		_daily_boss.text += " · 보조탄 별도 %.1f" % Player.damage_after_armor(power * float(hit.orb_scale), loadout.armor)
	_show_daily_rewards(info)


func _show_daily_rewards(info: Dictionary) -> void:
	_daily_week = Game.current_week_key()
	var rewards := Game.reward_profile(info.stage, info.diff, true, 0)
	var clear := Game.reward_profile(info.stage, info.diff, true, 1)
	var weekly := "주간 보스 격파 승리 ◆ %d" % Game.WEEKLY_BOSS_DIAMONDS
	if Game.weekly_boss_reward_key == _daily_week:
		weekly = "주간 보스 보상 수령 완료"
	_daily_rewards.text = "조각 ×%.2f · 장비 %s · %s\n전설 1개 이상  생존 %d개 중 %.2f%% / 보스 격파 %d개 중 %.2f%%\n일반 전선 진행도와 챕터 첫 격파 보상은 별도입니다." % [
		rewards.shard_mult, EquipmentData.drop_level_text(rewards.drop_level), weekly,
		rewards.drop_count, EquipmentData.legendary_chance(rewards), clear.drop_count, EquipmentData.legendary_chance(clear)]


func _daily_expired() -> bool:
	return _daily_date != Game.daily_key() or Game.daily_info.get("date") != _daily_date


func _update_daily_clock() -> void:
	if _starting or _reloading:
		return
	if _daily_expired():
		_daily_timer.stop()
		if _replace_panel != null:
			_cancel_replacement(false)
		_daily_date = ""
		_daily_confirm.text = "새 도전 확인"
		_daily_modal_date.text = "날짜 변경 · 이전 도전 종료"
		_daily_modal_best.text = "새 조건을 확인해 주세요. 저장된 전투는 유지됩니다."
		_daily_rewards.text = "진행 중인 도전은 시작한 날짜를 기준으로 정산합니다."
	elif _daily_week != Game.current_week_key():
		_show_daily_rewards(Game.daily_info)


func _start_daily() -> void:
	if _starting:
		return
	Game.prepare_daily()
	var info := Game.daily_info
	var stage := GameData.stage(String(info.get("stage", "forest")))
	var diff := GameData.difficulty(String(info.get("diff", "normal")))
	_show_daily_details(info, stage)
	_daily_modal_desc.text = "%s  ·  %s  ·  %s\n%s 생존 또는 보스 격파" % [
		stage.stage_label, stage.short, diff.name, GameData.format_time(stage.duration)]
	var challenge_date := Game.daily_run_key()
	_daily_date = challenge_date
	_daily_confirm.text = "도전 시작"
	_daily_timer.start()
	var bonus := "첫 승리 ◆ %d" % Game.DAILY_FIRST_DIAMONDS if Game.daily_reward_available(challenge_date) else "첫 승리 보상 수령 완료"
	_daily_modal_date.text = "%s  ·  %s  ·  시작일 기준 정산" % [challenge_date, bonus]
	var rec: Dictionary = Game.daily_record(challenge_date)
	if rec.is_empty() or float(rec.get("best_time", 0.0)) <= 0.0:
		_daily_modal_best.text = "오늘 아직 도전 기록이 없습니다"
	elif int(rec.get("clears", 0)) <= 0:
		_daily_modal_best.text = "오늘 최고 %s · %d 킬 · 클리어 전" % [
			GameData.format_time(float(rec.get("best_time", 0.0))),
			int(rec.get("best_kills", 0)),
		]
	else:
		_daily_modal_best.text = "오늘 최고 %s · %d 킬 · 클리어 %d" % [
			GameData.format_time(float(rec.get("best_time", 0.0))),
			int(rec.get("best_kills", 0)), int(rec.get("clears", 0)),
		]
	if not _rotation_daily:
		Audio.play_click()
	_daily_modal.visible = true
	_daily_confirm.grab_focus()


func _confirm_daily() -> void:
	if _starting:
		return
	_request_run("daily")


func _request_run(mode: String) -> void:
	if _replace_panel != null or _reloading:
		return
	if mode == "daily" and _daily_expired():
		_start_daily()
		return
	var checkpoint := Game.checkpoint_for_choice()
	var snapshot: Dictionary = checkpoint.snapshot
	if snapshot.is_empty() and checkpoint.notice.is_empty():
		_launch_run(mode)
		return
	Audio.play_click()
	_previous_focus = get_viewport().gui_get_focus_owner()
	if not is_instance_valid(_previous_focus) or not _previous_focus.is_visible_in_tree():
		match mode:
			"daily":
				_previous_focus = _daily_confirm
			"endless":
				_previous_focus = _endless_btn
			"campaign":
				_previous_focus = _start_btn if _briefing == null else _briefing_start
	_replace_panel = UIKit.dimmer(0.84)
	_replace_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_replace_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_daily_modal.get_parent().add_child(_replace_panel)
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	var box := UIKit.panel_container(Color(0.04, 0.07, 0.12, 0.99), UIKit.GOLD, 3, 26)
	box.custom_minimum_size = CheckpointChoice.PANEL_SIZE
	box.position = (design - box.custom_minimum_size) * 0.5
	_replace_panel.add_child(box)
	_choice = CheckpointChoice.new()
	box.add_child(_choice)
	var stage := String(Game.daily_info["stage"]) if mode == "daily" else _selected_stage
	var diff := String(Game.daily_info["diff"]) if mode == "daily" else _selected_diff
	var modes := {"campaign": "일반 전선", "endless": "무한 모드", "daily": "오늘의 도전"}
	var target := GameData.stage(stage)
	var destination := "%s · %s · %s · %s" % [
		modes[mode], target.stage_label, target.short, GameData.difficulty(diff)["name"]]
	if mode == "daily":
		destination += "\n" + Game.daily_rule_summary(Game.daily_info)
	var heading := "저장된 전투를 교체할까요?"
	if not checkpoint.notice.is_empty():
		heading = "전투 기록을 읽지 못했습니다" if snapshot.is_empty() else "백업 전투를 교체할까요?"
	_choice.setup(checkpoint, heading, destination, "교체 후 시작",
			_cancel_replacement, _launch_run.bind(mode, checkpoint), Game.selected_character, Player.starting_loadout())


func _cancel_replacement(play_sound := true) -> void:
	_replace_panel.hide()
	_replace_panel.queue_free()
	_replace_panel = null
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	if play_sound:
		Audio.play_click()


func _launch_run(mode: String, confirmed: Dictionary = {}) -> void:
	if _starting or _reloading:
		return
	if mode == "daily" and _daily_expired():
		if _replace_panel != null:
			_cancel_replacement()
		_start_daily()
		return
	if not confirmed.is_empty() and confirmed != Game.checkpoint_for_choice():
		_choice.show_record_changed()
		return
	_starting = true
	Audio.play_click()
	if not Game.new_run(_selected_stage, _selected_diff, mode, _daily_date if mode == "daily" else ""):
		_starting = false
		if mode == "daily" and _daily_expired():
			_update_daily_clock()
		elif _replace_panel != null:
			_choice.show_start_failure()
		elif mode == "daily":
			_daily_modal_best.text = "전투를 시작하지 못했습니다. 다시 시도해 주세요."
		elif _stage_hint != null:
			_stage_hint.text = "전투를 시작하지 못했습니다. 다시 시도해 주세요."
			_stage_hint.show()


func _close_daily_modal() -> void:
	_daily_timer.stop()
	_daily_modal.visible = false
	for child in _daily_landscape.get_children():
		child.queue_free()
	_daily_btn.grab_focus()
	Audio.play_click()


func _open_achievements() -> void:
	if _starting:
		return
	Audio.play_click()
	Game.go_achievements("stage_select")


func _open_altar() -> void:
	if _starting:
		return
	Audio.play_click()
	if not Game.go_altar("stage_select") and _stage_hint != null:
		_stage_hint.text = "제단 강화 화면을 열지 못했습니다. 다시 시도하세요."
		_stage_hint.show()


func _open_equipment() -> void:
	if _starting:
		return
	Audio.play_click()
	if not Game.go_equipment("stage_select") and _stage_hint != null:
		_stage_hint.text = "장비 관리 화면을 열지 못했습니다. 다시 시도하세요."
		_stage_hint.show()


func _open_characters() -> void:
	if _starting:
		return
	Audio.play_click()
	Game.go_characters("stage_select")


func _go_title() -> void:
	Audio.play_click()
	Game.go_title()


func _input(event: InputEvent) -> void:
	if _starting or _reloading:
		return
	if _replace_panel != null:
		_choice.handle_input(event)
		return
	if _briefing != null:
		if _goal_picker != null:
			if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
				_close_goal_picker()
				get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_Q:
					_select_phase(_phase_index - 1)
				KEY_E:
					_select_phase(_phase_index + 1)
				KEY_D:
					_toggle_damage_view()
				KEY_N:
					_cycle_enemy(-1 if event.shift_pressed else 1)
				KEY_G:
					_open_goal_picker()
				KEY_ESCAPE, KEY_F:
					_close_briefing()
				KEY_UP, KEY_LEFT:
					_cycle_difficulty(-1)
				KEY_DOWN, KEY_RIGHT:
					_cycle_difficulty(1)
				KEY_ENTER, KEY_KP_ENTER:
					if get_viewport().gui_get_focus_owner() != _briefing_rows[_selected_diff]:
						return
					get_viewport().set_input_as_handled()
					_start()
					return
				_:
					return
			get_viewport().set_input_as_handled()
		elif event is InputEventJoypadButton and event.pressed:
			match event.button_index:
				JOY_BUTTON_LEFT_SHOULDER:
					_select_phase(_phase_index - 1)
				JOY_BUTTON_RIGHT_SHOULDER:
					_select_phase(_phase_index + 1)
				JOY_BUTTON_RIGHT_STICK:
					_toggle_damage_view()
				JOY_BUTTON_LEFT_STICK:
					_cycle_enemy(1)
				JOY_BUTTON_Y:
					_open_goal_picker()
				JOY_BUTTON_B, JOY_BUTTON_X:
					_close_briefing()
				JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT:
					_cycle_difficulty(-1)
				JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT:
					_cycle_difficulty(1)
				JOY_BUTTON_A:
					if get_viewport().gui_get_focus_owner() != _briefing_rows[_selected_diff]:
						return
					get_viewport().set_input_as_handled()
					_start()
					return
				JOY_BUTTON_START:
					get_viewport().set_input_as_handled()
					_start()
					return
				_:
					return
			get_viewport().set_input_as_handled()
		return
	if _stage_modal != null and _stage_modal.visible:
		if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			_close_stage_picker()
			get_viewport().set_input_as_handled()
		return
	if _daily_modal.visible:
		# 이동은 두 버튼의 기본 초점 탐색에 맡기고 확인은 현재 선택에만 적용한다.
		var pad_button: int = event.button_index if event is InputEventJoypadButton and event.pressed else -1
		var keypad_enter: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_KP_ENTER
		if event.is_action_pressed("ui_cancel") or pad_button == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			_close_daily_modal()
		elif event.is_action_pressed("ui_accept") or pad_button == JOY_BUTTON_A or keypad_enter:
			get_viewport().set_input_as_handled()
			if _daily_cancel.has_focus():
				_close_daily_modal()
			elif _daily_confirm.has_focus():
				_confirm_daily()
		return
	if event is InputEventJoypadButton and event.pressed:
		_handle_joy_button(event.button_index)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _weekly_modal != null and _weekly_modal.visible:
			if event.keycode in [KEY_ESCAPE, KEY_W, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				_close_weekly()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_W:
			_open_weekly()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_S:
			_open_stage_picker(GameData.chapter_of(_selected_stage))
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_UP, KEY_DOWN]:
			_start_btn.grab_focus()
			_cycle_stage(1 if event.keycode == KEY_DOWN else -1)
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			_accept_menu_selection()
		elif event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_go_title()
		elif event.keycode == KEY_F:
			_open_briefing()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_I:
			get_viewport().set_input_as_handled()
			_open_equipment()
		elif event.keycode == KEY_C:
			get_viewport().set_input_as_handled()
			_open_characters()
		elif event.keycode == KEY_A:
			get_viewport().set_input_as_handled()
			_open_achievements()
		elif event.keycode == KEY_T:
			get_viewport().set_input_as_handled()
			_open_altar()
		elif event.keycode == KEY_1:
			_select_stage("forest")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_2:
			_select_stage("hive")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_3:
			_select_stage("ship")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_4:
			_select_stage("crater")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_5:
			_select_stage("void")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_6:
			_select_stage("dunes")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_7:
			_select_stage("frost")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_8:
			_select_stage("mire")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_9:
			_select_stage("ruins")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_0:
			_select_stage("citadel")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Q or event.keycode == KEY_PAGEUP:
			_go_page(_page - 1, true, true)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E or event.keycode == KEY_PAGEDOWN:
			_go_page(_page + 1, true, true)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_LEFT:
			_start_btn.grab_focus()
			_cycle_difficulty(-1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
			_start_btn.grab_focus()
			_cycle_difficulty(1)
			get_viewport().set_input_as_handled()


func _accept_menu_selection() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is Button and focus.is_visible_in_tree():
		if not focus.disabled:
			focus.pressed.emit()
	else:
		_start()


func _handle_joy_button(button: int) -> void:
	if _weekly_modal != null and _weekly_modal.visible:
		if button in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y]:
			_close_weekly()
		get_viewport().set_input_as_handled()
		return
	if button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		_start_btn.grab_focus()
	match button:
		JOY_BUTTON_LEFT_SHOULDER:
			var focus := get_viewport().gui_get_focus_owner()
			var option := focus.find_next_valid_focus() if focus != null else _start_btn
			if option != null:
				option.grab_focus()
		JOY_BUTTON_RIGHT_SHOULDER:
			_open_stage_picker(GameData.chapter_of(_selected_stage))
		JOY_BUTTON_Y:
			_open_weekly()
		JOY_BUTTON_X:
			_open_briefing()
		JOY_BUTTON_A:
			get_viewport().set_input_as_handled()
			_accept_menu_selection()
			return
		JOY_BUTTON_START:
			get_viewport().set_input_as_handled()
			_start()
			return
		JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			_go_title()
			return
		JOY_BUTTON_DPAD_LEFT:
			_cycle_stage(-1)
		JOY_BUTTON_DPAD_RIGHT:
			_cycle_stage(1)
		JOY_BUTTON_DPAD_UP:
			_cycle_difficulty(-1)
		JOY_BUTTON_DPAD_DOWN:
			_cycle_difficulty(1)
		_:
			return
	get_viewport().set_input_as_handled()


func _refresh_input_hint() -> void:
	if _input_hint == null:
		return
	if Input.get_connected_joypads().size() > 0:
		_input_hint.text = "LB 메뉴 · RB 전선 · X 정보 · Y 주간 · A 확인 · START 출격"
	elif OS.has_feature("mobile"):
		_input_hint.text = "좌우로 밀어 전선 선택  ·  난이도를 누른 뒤 출격"
	else:
		_input_hint.text = "상하 챕터 · S 전선 · 좌우 난이도 · Tab 메뉴 · Enter 확인"


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_input_hint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _daily_modal != null and _daily_modal.visible and not _daily_date.is_empty():
		_update_daily_clock()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _replace_panel != null:
			_cancel_replacement()
		elif _briefing != null:
			_close_briefing()
		elif _daily_modal != null and _daily_modal.visible:
			_close_daily_modal()
		elif _weekly_modal != null and _weekly_modal.visible:
			_close_weekly()
		elif _stage_modal != null and _stage_modal.visible:
			_close_stage_picker()
		else:
			_go_title()


func _test_platform_input() -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	var errors: Array = []
	var old_stage := _selected_stage
	var old_diff := _selected_diff
	var old_records := Game.stage_records.duplicate(true)
	Game.stage_records = {}
	Game.stage_records["forest_10:normal"] = {"clears": 1}
	_selected_stage = "forest_10"
	_selected_diff = "normal"
	_handle_joy_button(JOY_BUTTON_DPAD_RIGHT)
	if GameData.chapter_of(_selected_stage) != "hive":
		errors.append("D-PAD right did not select the next chapter")
	_cycle_difficulty(1)
	if _selected_diff != "dark":
		errors.append("D-PAD difficulty cycle failed")
	_cycle_difficulty(-1)
	if _selected_diff != "normal":
		errors.append("D-PAD difficulty restore failed")
	_refresh_input_hint()
	if _input_hint == null or _input_hint.text.is_empty():
		errors.append("input hint missing")
	Game.stage_records = old_records
	_selected_stage = old_stage
	_selected_diff = old_diff
	Game.select_stage(_selected_stage, _selected_diff)
	Game.save_settings()
	_ensure_page(_selected_stage, false)
	_refresh()
	if errors.is_empty():
		print("PLATFORM INPUT TEST PASS stage=%s diff=%s" % [_selected_stage, _selected_diff])
		print("TEST PASS")
	else:
		print("PLATFORM INPUT TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	get_tree().quit(0 if errors.is_empty() else 1)


func _test_swipe() -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	var old_records := Game.stage_records.duplicate(true)
	var old_stage := _selected_stage
	var old_diff := _selected_diff
	for id in GameData.campaign_order():
		Game.stage_records["%s:normal" % id] = {
			"clears": 1, "boss": true, "best_kills": 100, "best_level": 10,
			"best_time": 200.0,
		}
	_selected_stage = "hive_01"
	Game.select_stage(_selected_stage, _selected_diff)
	_refresh()
	_ensure_page(_selected_stage, false)
	var start_page := _page
	var page_ok := start_page == (1 if _portrait else 0)
	var from_x := 500.0 if _portrait else 900.0
	var to_x := 120.0 if _portrait else 500.0
	var back_x := 560.0 if _portrait else 900.0
	await _swipe(Vector2(from_x, 300), Vector2(to_x, 300))
	var next_ok := _page == mini(_page_count - 1, start_page + 1)
	await _swipe(Vector2(to_x, 300), Vector2(back_x, 300))
	var back_ok := _page == start_page
	_go_page(0, false)
	await _swipe(Vector2(to_x, 300), Vector2(back_x, 300))
	var clamp_ok := _page == 0
	var tap_pos := Vector2(19 + 115, 180) if not _portrait else Vector2(360, 300)
	await _tap(tap_pos)
	var opened := _stage_modal != null and _stage_modal.visible
	_choose_stage(1)
	var tap_ok := opened and _selected_stage == "forest_01"
	Game.stage_records = old_records
	_selected_stage = old_stage
	_selected_diff = old_diff
	Game.select_stage(_selected_stage, _selected_diff)
	Game.save_settings()
	_refresh()
	print("SWIPE TEST portrait=%s start=%d next=%s back=%s clamp=%s tap=%s selected=%s page=%d" % [
		_portrait, start_page, next_ok, back_ok, clamp_ok, tap_ok, _selected_stage, _page,
	])
	if not page_ok or not next_ok or not back_ok or not clamp_ok or not tap_ok:
		push_error("SWIPE TEST FAILED")
		get_tree().quit(1)
		return
	print("SWIPE TEST OK")
	get_tree().quit()


func _capture_chapters() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	_open_stage_picker("forest")
	await get_tree().create_timer(0.25, true, false, true).timeout
	await _capture("chapters")


func _test_chapters() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	var errors: Array = []
	var old_records := Game.stage_records.duplicate(true)
	var old_stage := _selected_stage
	var old_diff := _selected_diff
	if GameData.campaign_order().size() != 200:
		errors.append("campaign order=%d" % GameData.campaign_order().size())
	if GameData.CHAPTER_BOSSES.size() != 20:
		errors.append("chapter bosses=%d" % GameData.CHAPTER_BOSSES.size())
	if GameData.CHAPTER_ENEMY_CONCEPTS.size() != 20:
		errors.append("chapter concepts=%d" % GameData.CHAPTER_ENEMY_CONCEPTS.size())
	var unique_names := {}
	for stage_key in GameData.campaign_order():
		var unique_id := GameData.chapter_enemy_id(String(stage_key))
		if not GameData.enemy_exists(unique_id):
			errors.append("missing enemy data: %s" % unique_id)
			continue
		var unique_data := GameData.enemy_data(unique_id)
		if not ResourceLoader.exists(String(unique_data.get("texture", ""))):
			errors.append("missing enemy sprite: %s" % unique_id)
		unique_names[String(unique_data.get("name", ""))] = true
		if not GameData.stage_spawn_weights(String(stage_key), 0.0).has(unique_id):
			errors.append("enemy not in spawn weights: %s" % unique_id)
	if unique_names.size() != 200:
		errors.append("unique enemy names=%d" % unique_names.size())
	var boss := GameData.chapter_boss_data("forest")
	if boss.is_empty() or String((boss.get("skill", {}) as Dictionary).get("name", "")) == "":
		errors.append("chapter boss skill missing")
	if GameData.reward_text(boss.get("reward", {})).is_empty():
		errors.append("chapter boss reward missing")
	var old_rewards := Game.chapter_rewards.duplicate(true)
	Game.chapter_rewards["forest"] = true
	if float(Game.chapter_bonuses().get("max_hp", 0.0)) < 15.0:
		errors.append("chapter reward not applied")
	Game.chapter_rewards = old_rewards
	Game.stage_records = {}
	if not Game.is_stage_unlocked("forest_01"):
		errors.append("first stage locked")
	if Game.is_stage_unlocked("forest_02"):
		errors.append("second stage opened too early")
	Game.stage_records["forest_01:normal"] = {"clears": 1}
	if not Game.is_stage_unlocked("forest_02"):
		errors.append("second stage did not unlock")
	Game.stage_records["forest_10:normal"] = {"clears": 1}
	if not Game.is_stage_unlocked("hive_01"):
		errors.append("next chapter did not unlock")
	_open_stage_picker("forest")
	if not _stage_modal.visible or _stage_modal_buttons.size() != 10:
		errors.append("stage picker did not open")
	if _stage_modal_panel == null or _stage_modal_close == null:
		errors.append("stage picker layout refs missing")
	else:
		var design_height := UIFit.PORTRAIT.y if _portrait else UIFit.DESIGN.y
		if _stage_modal_close.position.y + _stage_modal_close.size.y > _stage_modal_panel.size.y - 16.0:
			errors.append("stage picker close button clipped")
		if _stage_modal_panel.position.y < 0.0 \
				or _stage_modal_panel.position.y + _stage_modal_panel.size.y > design_height:
			errors.append("stage picker panel outside design")
	_choose_stage(1)
	if _selected_stage != "forest_01":
		errors.append("stage picker selection=%s" % _selected_stage)
	Game.stage_records = old_records
	_selected_stage = old_stage
	_selected_diff = old_diff
	Game.select_stage(_selected_stage, _selected_diff)
	Game.save_settings()
	_refresh()
	if errors.is_empty():
		print("CHAPTER TEST PASS stages=200 chapters=20")
		print("TEST PASS")
	else:
		print("CHAPTER TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	get_tree().quit(0 if errors.is_empty() else 1)



func _swipe(from: Vector2, to: Vector2) -> void:
	_send_button(from, true)
	await get_tree().process_frame
	_send_motion((from + to) * 0.5)
	_send_motion(to)
	await get_tree().process_frame
	_send_button(to, false)
	await get_tree().create_timer(0.45, true, false, true).timeout


func _tap(pos: Vector2) -> void:
	_send_button(pos, true)
	await get_tree().process_frame
	_send_button(pos, false)
	await get_tree().process_frame


func _send_button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = _carousel.get_global_transform_with_canvas() * pos
	e.global_position = e.position
	get_viewport().push_input(e, true)


func _send_motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _carousel.get_global_transform_with_canvas() * pos
	e.global_position = e.position
	get_viewport().push_input(e, true)


func _capture_daily_modal() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	_start_daily()
	await get_tree().create_timer(0.3, true, false, true).timeout
	await _capture("daily_modal")


func _capture_weekly() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	_open_weekly()
	await get_tree().create_timer(0.3, true, false, true).timeout
	await _capture("weekly")


func _capture(shot: String = "stage_select") -> void:
	await get_tree().create_timer(1.2, true, false, true).timeout
	_ensure_page(_selected_stage, false)
	await get_tree().process_frame
	await get_tree().process_frame
	var view := get_viewport_rect().size
	if view.y > view.x:
		shot += "_portrait"
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/%s.png" % shot)
	print("CAPTURED: ", dir + "/%s.png" % shot)
	Audio.quit_game()
