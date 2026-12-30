extends CanvasLayer

const HEART_DROP := preload("res://scripts/pickup.gd")
const COVER := preload("res://scripts/destructible.gd")
const DIRECTIONS := ["오른쪽", "오른쪽 아래", "아래", "왼쪽 아래", "왼쪽", "왼쪽 위", "위", "오른쪽 위"]

signal reward_changed
signal reward_applied
signal checkpoint_requested
signal save_and_leave_requested
signal daily_review_requested

## Level-up cards, pause menu, defeat / dawn screens.

const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const GearComparison := preload("res://scripts/ui/gear_comparison.gd")

var player
var hud

var root: Control
var dim: ColorRect
var levelup_root: Control
var relic_root: Control
var relic_box: BoxContainer
var _relic_hint: Label
var _checkpoint_notices: Array[Label] = []
var _touch_mode := false
var pause_root: Control
var end_root: Control
var levelup_hint: Label
var levelup_sub: Label
var cards_box: BoxContainer
var _reroll_button: Button
var _metrics_button: Button
var _level_guide_button: Button
var _guide_back: Button
var _show_metrics := false
var _banish_button: Button
var _settings_panel: Control
var pause_stats: Label
var _pause_title: Label
var _resume_button: Button
var _resume_dash: Button
var _resume_ultimate: Button
var pause_after_restore := false
var _reward_pause_reason := ""
var _guide_button: Button
var _survival_button: Button
var _survival: PanelContainer
var _survival_stats: GridContainer
var _survival_scroll: ScrollContainer
var _survival_back: Button
var _discard_cancel: Button
var save_and_leave: Button
var _retry_save: Button
var _pause_notice: Label
var _pause_menu: PanelContainer
var _pause_actions: VBoxContainer
var _exit_prompt: VBoxContainer
var _discard_button: Button
var _restart_requested := false
var _guide: PanelContainer
var _guide_rows: VBoxContainer
var _guide_scroll: ScrollContainer
var _guide_has_targets := false
var _guide_title: Label
var _guide_hint: Label
var _guide_switch: Button
var end_title: Label
var end_sub: Label
var _fatal_panel: Panel
var _fatal_summary: Label
var _fatal_skills: Label
var _fatal_tip: Label
var end_icon: TextureRect
var end_stats: Label
var end_record: Label
var end_reward: Label
var _choices: Array = []
var _tip_choice := ""
var _cards: Array = []
var _pause_visible := false
var _end_visible := false
var _levelup_visible := false
var _relic_visible := false
var _relic_choices: Array = []
var _relic_cards: Array = []
var _pressed_card: Control
var _reward_ready_at := 0
var _banish_mode := false
var _confirm_goal_banish := -1
var _pad_choice := 0
var _relic_pad_choice := 0
var _end_panel: PanelContainer
var _end_summary: VBoxContainer
var _damage_report: VBoxContainer
const ANALYSIS_TITLES := ["무기 분석", "진화 비교", "피격 기록", "피해 원인", "속성 연계", "전투 기여도", "회복 분석", "대상별 피해"]
var _analysis_page := 0
var _analysis_index_open := false
var _hit_focus := 0
var _rank_by_rate := false
var _show_hit_defense := false
var _reward_report: VBoxContainer
var _reward_scroll: ScrollContainer
var _settlement_exit_requested := false
var _settlement_leave: Button
var _reward_compare_buttons := {}
var _open_comparison: VBoxContainer
var _reward_button: Button
var _reward_back: Button
var _reward_gear: Button
var _reward_focus_uid := ""
var _next_button: Button
var _retry_button: Button
var _report_button: Button
var _easier_diff := ""
var _end_key_hint: Label
var _end_has_next := false
var _backdrop: ColorRect


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.006, 0.012, 0.022, 0.58)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)
	root = Control.new()
	root.size = Vector2(1280, 720)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	_build()
	for box in [cards_box, relic_box]:
		box.minimum_size_changed.connect(_fit_card_box.bind(box))
	for page in [levelup_root, relic_root, pause_root]:
		var notice := UIKit.label("", 20, UIKit.CORAL, 3)
		notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		notice.position = Vector2(0, 32)
		notice.size = Vector2(1280, 32)
		notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notice.hide()
		page.add_child(notice)
		if page == pause_root:
			_pause_notice = notice
		_checkpoint_notices.append(notice)
	dim.color = Color(0.006, 0.012, 0.022, 0.0)
	UIFit.fit_canvas_control(root)
	Settings.display_bounds_changed.connect(_layout_levelup)
	_layout_levelup()


# 줄바꿈 폭이 정해지면서 일시적으로 늘어난 카드 목록을 원래 영역에 맞춘다.
func _fit_card_box(box: BoxContainer) -> void:
	box.size = Vector2(640, 1194) if box.vertical else Vector2(940, 396)


func _layout_levelup() -> void:
	var vp := Settings.display_bounds.size
	var viewport := get_viewport().get_visible_rect().size
	var portrait := viewport.y > viewport.x
	# 세로 화면에서는 전투 메뉴의 중심을 유지하며 터치 영역을 넓힌다.
	pause_root.pivot_offset = pause_root.size * 0.5
	var pause_scale := minf(2.4, vp.y / root.scale.y / 680.0) if portrait else 1.0
	pause_root.scale = Vector2.ONE * pause_scale
	var available_height := vp.y / root.scale.y / pause_scale
	var panel_height := minf(760.0, available_height - 112.0) if portrait else 560.0
	_survival_stats.columns = 1 if portrait else 2
	_survival.size = Vector2(496 if portrait else 944, panel_height)
	_guide.size = Vector2(496 if portrait else 620, panel_height)
	for panel in [_survival, _guide]:
		panel.position = (pause_root.size - panel.size) * 0.5
	_pause_notice.position = Vector2(390, 360 - panel_height * 0.5 - 52)
	_pause_notice.size = Vector2(500, 50)
	_pause_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pause_notice.add_theme_font_size_override("font_size", 17)
	_end_panel.pivot_offset = Vector2(370, 280)
	_end_panel.scale = Vector2.ONE * (1.5 if portrait else 1.0)
	for button in _next_button.get_parent().get_children():
		button.custom_minimum_size.y = 96 if portrait else 58
		button.add_theme_font_size_override("font_size", 24 if portrait else 22)
	end_record.add_theme_font_size_override("font_size", 22 if portrait else 16)
	end_reward.add_theme_font_size_override("font_size", 22 if portrait else 14)
	var factor := minf(1.8, vp.y / root.scale.y / 1620.0) if portrait else 1.0
	for page in [levelup_root, relic_root]:
		page.scale = Vector2.ONE * factor
		page.position = Vector2(640, 360) - Vector2(640, 810 if portrait else 360) * factor
	for box in [cards_box, relic_box]:
		box.vertical = portrait
		box.position = Vector2(320, 198) if portrait else Vector2(170, 216)
		# 세로 모드에서는 세 장과 두 줄의 동작 버튼 사이에 터치 여백을 남긴다.
		box.add_theme_constant_override("separation", 12 if portrait else 30)
		_fit_card_box(box)
		for card in box.get_children():
			_size_card_text(card)
	_relic_hint.position.y = 1480 if portrait else 674
	var buttons := [_level_guide_button, _reroll_button, _banish_button]
	if _metrics_button.visible:
		buttons.push_front(_metrics_button)
	var two_rows := portrait and buttons.size() == 4
	var columns := 2 if two_rows else buttons.size()
	var width := 310 if two_rows else (202 if portrait else 210)
	var spacing := 14 if portrait else 16
	var x := 640 - (columns * (width + spacing) - spacing) * 0.5
	for i in buttons.size():
		var button: Button = buttons[i]
		var y := (1408 if i < columns else 1494) if two_rows else (1450 if portrait else 624)
		button.position = Vector2(x + (i % columns) * (width + spacing), y)
		button.add_theme_font_size_override("font_size", 22 if portrait else 19)
		button.custom_minimum_size = Vector2(width, 76 if portrait else 60)
		button.size = button.custom_minimum_size
	levelup_hint.position.y = 1578 if two_rows else (1540 if portrait else 688)


func set_touch_mode() -> void:
	_touch_mode = true
	_relic_hint.text = "원하는 유물 카드를 터치하세요"
	_end_key_hint.visible = false


func bind(p, h) -> void:
	player = p
	hud = h
	player.input_device_changed.connect(_refresh_control_hints)
	Audio.interruption_changed.connect(_on_reward_interruption)


func _on_reward_interruption(active: bool) -> void:
	_pressed_card = null
	if not active and (_levelup_visible or _relic_visible):
		_reward_ready_at = Time.get_ticks_msec() + 250
		_refresh_reward_notice()


func pause_after_rewards(reason: String) -> void:
	_pressed_card = null
	_reward_ready_at = Time.get_ticks_msec() + 250
	_reward_pause_reason = reason
	_refresh_reward_notice()


func _refresh_end_hints() -> void:
	var touch: bool = player.input_device == Player.TOUCH
	_end_key_hint.visible = not touch
	_report_button.text = "전투 분석" if touch else "전투 분석  [R / Y]"
	_reward_button.text = "보상 상세" if touch else "보상 상세  [T / X]"


func _refresh_control_hints() -> void:
	if _levelup_visible:
		_update_levelup_buttons()
	elif _relic_visible:
		_refresh_relic_hint()
	elif _end_visible:
		_refresh_end_hints()
	elif _pause_visible:
		_refresh_pause_input()
		if _settings_panel != null and _settings_panel.visible:
			return
		if player.input_device != Player.TOUCH and _pause_menu.visible:
			if _exit_prompt.visible:
				_discard_cancel.grab_focus()
			else:
				_resume_button.grab_focus()


func _build() -> void:
	dim = UIKit.dimmer(0.72)
	root.add_child(dim)

	# ---------------------------------------------------------- level up
	levelup_root = Control.new()
	levelup_root.size = Vector2(1280, 720)
	levelup_root.visible = false
	levelup_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(levelup_root)

	var glow := TextureRect.new()
	glow.texture = load("res://assets/art/fx/glow_gold.png")
	glow.position = Vector2(340, -30)
	glow.size = Vector2(600, 300)
	glow.modulate = Color(1, 0.85, 0.45, 0.18)
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	levelup_root.add_child(glow)

	var header := UIKit.label("레벨 업!", 56, UIKit.GOLD, 8)
	header.position = Vector2(0, 70)
	header.size = Vector2(1280, 70)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	levelup_root.add_child(header)
	levelup_sub = UIKit.label("달빛 강화를 선택하세요", 22, UIKit.MUTED)
	levelup_sub.position = Vector2(0, 148)
	levelup_sub.size = Vector2(1280, 30)
	levelup_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	levelup_root.add_child(levelup_sub)

	cards_box = BoxContainer.new()
	cards_box.position = Vector2(170, 216)
	cards_box.size = Vector2(940, 396)
	cards_box.add_theme_constant_override("separation", 30)
	cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	levelup_root.add_child(cards_box)

	levelup_hint = UIKit.label("1 / 2 / 3 선택 · R 리롤 · B 밴", 17, UIKit.MUTED)
	levelup_hint.position = Vector2(0, 674)
	levelup_hint.size = Vector2(1280, 26)
	levelup_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	levelup_root.add_child(levelup_hint)

	_metrics_button = UIKit.button("무기 상세", Vector2(170, 40))
	_metrics_button.pressed.connect(_toggle_metrics)
	levelup_root.add_child(_metrics_button)
	_level_guide_button = UIKit.button("무기 진화", Vector2(170, 40))
	_level_guide_button.pressed.connect(_open_evolution_guide)
	levelup_root.add_child(_level_guide_button)
	_reroll_button = UIKit.button("리롤 (R) ×2", Vector2(170, 40))
	_reroll_button.position = Vector2(462, 622)
	_reroll_button.add_theme_font_size_override("font_size", 16)
	_reroll_button.pressed.connect(_reroll)
	levelup_root.add_child(_reroll_button)

	_banish_button = UIKit.button("밴 (B) ×1", Vector2(170, 40))
	_banish_button.position = Vector2(648, 622)
	_banish_button.add_theme_font_size_override("font_size", 16)
	_banish_button.pressed.connect(_toggle_banish)
	levelup_root.add_child(_banish_button)

	# ---------------------------------------------------------- relics
	relic_root = Control.new()
	relic_root.size = Vector2(1280, 720)
	relic_root.visible = false
	relic_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(relic_root)

	var relic_glow := TextureRect.new()
	relic_glow.texture = load("res://assets/art/fx/glow_green.png")
	relic_glow.position = Vector2(390, -30)
	relic_glow.size = Vector2(500, 300)
	relic_glow.modulate = Color(0.72, 0.65, 1.0, 0.2)
	relic_glow.stretch_mode = TextureRect.STRETCH_SCALE
	relic_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	relic_root.add_child(relic_glow)

	var relic_header := UIKit.label("유물 발견!", 56, UIKit.GOLD, 8)
	relic_header.position = Vector2(0, 70)
	relic_header.size = Vector2(1280, 70)
	relic_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	relic_root.add_child(relic_header)

	var relic_sub := UIKit.label("이번 전투에 사용할 유물을 골라 주세요", 22, UIKit.MUTED)
	relic_sub.position = Vector2(0, 148)
	relic_sub.size = Vector2(1280, 30)
	relic_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	relic_root.add_child(relic_sub)

	relic_box = BoxContainer.new()
	relic_box.position = Vector2(170, 216)
	relic_box.size = Vector2(940, 396)
	relic_box.add_theme_constant_override("separation", 30)
	relic_box.alignment = BoxContainer.ALIGNMENT_CENTER
	relic_root.add_child(relic_box)

	_relic_hint = UIKit.label("1 / 2 / 3 선택", 17, UIKit.MUTED)
	_relic_hint.position = Vector2(0, 674)
	_relic_hint.size = Vector2(1280, 26)
	_relic_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	relic_root.add_child(_relic_hint)

	# ---------------------------------------------------------- pause
	pause_root = Control.new()
	pause_root.size = Vector2(1280, 720)
	pause_root.visible = false
	pause_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pause_root)
	var pause_panel := UIKit.panel_container(Color(0.047, 0.075, 0.114, 0.98), UIKit.BORDER, 2, 26)
	pause_panel.custom_minimum_size = Vector2(480, 524)
	pause_panel.size = pause_panel.custom_minimum_size
	pause_panel.position = (pause_root.size - pause_panel.size) * 0.5
	pause_panel.resized.connect(func(): pause_panel.position = (pause_root.size - pause_panel.size) * 0.5)
	pause_root.add_child(pause_panel)
	_pause_menu = pause_panel
	_build_evolution_guide()
	_build_survival_panel()
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 8)
	pause_panel.add_child(pv)
	_pause_actions = pv
	_exit_prompt = VBoxContainer.new()
	_exit_prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	_exit_prompt.add_theme_constant_override("separation", 18)
	_exit_prompt.hide()
	pause_panel.add_child(_exit_prompt)
	var warning := UIKit.label("현재 전투를 포기할까요?", 26, UIKit.GOLD)
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_prompt.add_child(warning)
	var notice := UIKit.label("이번 전투의 저장 기록이 삭제되며\n이어서 플레이할 수 없습니다.", 18, UIKit.CREAM)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_prompt.add_child(notice)
	_discard_cancel = UIKit.button("취소", Vector2(360, 56))
	_discard_cancel.pressed.connect(_resume)
	_exit_prompt.add_child(_discard_cancel)
	_discard_button = UIKit.button("", Vector2(360, 56))
	_discard_button.pressed.connect(_confirm_discard)
	_exit_prompt.add_child(_discard_button)
	_pause_title = UIKit.label("일시정지", 46, UIKit.GOLD, 5)
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_pause_title)
	var guides := HBoxContainer.new()
	guides.add_theme_constant_override("separation", 10)
	pv.add_child(guides)
	_guide_button = UIKit.button("무기 진화", Vector2(180, 56))
	_guide_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_button.add_theme_font_size_override("font_size", 20)
	_guide_button.pressed.connect(_open_evolution_guide)
	guides.add_child(_guide_button)
	_survival_button = UIKit.button("생존 정보", Vector2(180, 56))
	_survival_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_survival_button.add_theme_font_size_override("font_size", 20)
	_survival_button.pressed.connect(_open_survival)
	guides.add_child(_survival_button)
	pause_stats = UIKit.label("", 16, UIKit.MINT)
	pause_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pause_stats.custom_minimum_size = Vector2(380, 0)
	pv.add_child(pause_stats)
	var resume_row := HBoxContainer.new()
	resume_row.add_theme_constant_override("separation", 10)
	pv.add_child(resume_row)
	_resume_button = UIKit.button("계속하기", Vector2(124, 56))
	_resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resume_button.pressed.connect(_resume)
	resume_row.add_child(_resume_button)
	_resume_dash = UIKit.button("", Vector2(124, 56))
	_resume_ultimate = UIKit.button("궁극기로 재개\n무적 %.1f초" % Player.ULTIMATE_GUARD, Vector2(124, 56))
	for skill: Button in [_resume_dash, _resume_ultimate]:
		skill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skill.add_theme_font_size_override("font_size", 16)
		skill.pressed.connect(_resume_with_skill.bind(skill))
		skill.hide()
		resume_row.add_child(skill)
	var saves := HBoxContainer.new()
	saves.add_theme_constant_override("separation", 10)
	pv.add_child(saves)
	_retry_save = UIKit.button("다시 저장", Vector2(160, 56))
	_retry_save.pressed.connect(func(): checkpoint_requested.emit())
	_retry_save.hide()
	saves.add_child(_retry_save)
	save_and_leave = UIKit.button("저장 후 로비로", Vector2(200, 56))
	save_and_leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_and_leave.pressed.connect(func(): save_and_leave_requested.emit())
	saves.add_child(save_and_leave)
	var exits := HBoxContainer.new()
	exits.add_theme_constant_override("separation", 10)
	pv.add_child(exits)
	var b2 := UIKit.button("오늘의 도전" if Game.is_daily() else "다시 시작", Vector2(180, 56))
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.pressed.connect(_ask_discard.bind(true))
	exits.add_child(b2)
	var b3 := UIKit.button("전선 선택", Vector2(180, 56))
	b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b3.pressed.connect(_ask_discard.bind(false))
	exits.add_child(b3)
	var b4 := UIKit.button("설정", Vector2(360, 56))
	b4.pressed.connect(_open_settings)
	pv.add_child(b4)

	# ---------------------------------------------------------- end
	end_root = Control.new()
	end_root.size = Vector2(1280, 720)
	end_root.visible = false
	end_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_root)
	var end_panel := UIKit.panel_container(Color(0.047, 0.075, 0.114, 0.98), UIKit.GOLD, 2, 30)
	_end_panel = end_panel
	end_panel.position = Vector2(270, 80)
	end_panel.custom_minimum_size = Vector2(740, 560)
	end_panel.size = Vector2(740, 560)
	end_root.add_child(end_panel)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_summary = ev
	_damage_report = VBoxContainer.new()
	_damage_report.add_theme_constant_override("separation", 7)
	_damage_report.hide()
	end_panel.add_child(_damage_report)
	_reward_report = VBoxContainer.new()
	_reward_report.add_theme_constant_override("separation", 9)
	_reward_report.hide()
	end_panel.add_child(_reward_report)
	ev.add_theme_constant_override("separation", 10)
	end_panel.add_child(ev)
	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0, 74)
	ev.add_child(icon_center)
	end_icon = UIKit.icon("res://assets/art/ui/icon_trophy.png", 64)
	icon_center.add_child(end_icon)
	end_title = UIKit.label("새벽이 밝았다!", 54, UIKit.GOLD, 7)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_sub = UIKit.label("", 19, UIKit.MUTED)
	end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(end_sub)
	_fatal_panel = UIKit.panel(Color("271d33"), UIKit.CORAL.darkened(0.35), 2)
	_fatal_panel.custom_minimum_size.y = 74
	_fatal_panel.hide()
	ev.add_child(_fatal_panel)
	_fatal_summary = UIKit.label("", 18, UIKit.CORAL)
	_fatal_skills = UIKit.label("", 15, UIKit.GOLD_L)
	_fatal_tip = UIKit.label("", 16, UIKit.CREAM)
	for line_label in [_fatal_summary, _fatal_skills, _fatal_tip]:
		line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line_label.anchor_right = 1.0
		line_label.offset_left = 8
		line_label.offset_right = -8
		_fatal_panel.add_child(line_label)
	_fatal_summary.position.y = 4
	_fatal_skills.position.y = 28
	_fatal_tip.position.y = 49
	var line := ColorRect.new()
	line.color = Color(0.85, 0.68, 0.35, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	ev.add_child(line)
	var stat_center := CenterContainer.new()
	stat_center.custom_minimum_size = Vector2(0, 74)
	ev.add_child(stat_center)
	end_stats = UIKit.label("", 24, UIKit.CREAM)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 20)
	stat_center.add_child(stats_row)
	stats_row.add_child(end_stats)
	var report := UIKit.button("전투 분석", Vector2(170, 60))
	_report_button = report
	report.add_theme_font_size_override("font_size", 19)
	report.pressed.connect(_toggle_damage_report)
	stats_row.add_child(report)
	end_record = UIKit.label("", 16, UIKit.MINT)
	end_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_record)
	end_reward = UIKit.label("", 14, UIKit.GOLD)
	end_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_reward.custom_minimum_size = Vector2(0, 22)
	var reward_row := HBoxContainer.new()
	reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
	reward_row.add_theme_constant_override("separation", 16)
	ev.add_child(reward_row)
	reward_row.add_child(end_reward)
	_reward_button = UIKit.button("보상 상세", Vector2(170, 48))
	_reward_button.add_theme_font_size_override("font_size", 18)
	_reward_button.pressed.connect(_toggle_rewards)
	reward_row.add_child(_reward_button)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	ev.add_child(buttons)
	_next_button = UIKit.button("다음 전선", Vector2(190, 58))
	_next_button.pressed.connect(_alternate_stage)
	buttons.add_child(_next_button)
	var retry := UIKit.button("오늘의 도전" if Game.is_daily() else "다시 도전", Vector2(190, 58))
	_retry_button = retry
	retry.pressed.connect(_restart)
	buttons.add_child(retry)
	var select_btn := UIKit.button("전선 선택", Vector2(190, 58))
	select_btn.pressed.connect(_go_stage_select)
	buttons.add_child(select_btn)
	_end_key_hint = UIKit.label("ENTER 다시 도전   ·   ESC 전선 선택", 13, UIKit.MUTED)
	_end_key_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_end_key_hint)

	_settings_panel = SettingsPanel.new()
	add_child(_settings_panel)


func is_blocking() -> bool:
	return _levelup_visible or _pause_visible or _end_visible or _relic_visible


func _set_hud_visible(v: bool) -> void:
	if hud != null and is_instance_valid(hud):
		hud.visible = v


# ------------------------------------------------------------------ level up
func pending_reward_ids() -> Array:
	var ids := []
	if _levelup_visible:
		for choice in _choices:
			ids.append("%s:%s" % [choice["kind"], choice["id"]])
	elif _relic_visible:
		for relic in _relic_choices:
			ids.append(relic["id"])
	return ids


func _show_upgrade_context() -> void:
	var context := "달빛 강화" if player.evolution_goal.is_empty() else "목표 " + String(GameData.EVOLUTIONS[player.evolution_goal]["name"])
	if not player.evolution_goal.is_empty():
		var base := String(player.evolution_goal)
		var needed: int = player.remaining_evolution_materials(base)
		context += " · 강화 %d회 남음" % needed if needed > 0 else " · 진화 가능"
	if is_instance_valid(Game.boss):
		context += "  ·  보스 전투 중"
	elif is_instance_valid(Game.miniboss):
		context += "  ·  중간 보스 전투 중"
	elif is_instance_valid(player.manager):
		var event: Dictionary = player.manager.next_encounter()
		if not event.is_empty():
			var remaining := ceili(float(event["at"]) - Game.time)
			if remaining > 0 and remaining <= 20:
				context += "  ·  %s 등장 %d초 전" % ["중간 보스" if event["mini"] else "보스", remaining]
	levelup_sub.text = "Lv.%d  ·  %s" % [Game.upgrade_choice_level(), context]
	levelup_sub.add_theme_color_override("font_color", UIKit.MUTED)


func show_levelup(choices: Array, previous_ids: Array = []) -> void:
	_pressed_card = null
	_confirm_goal_banish = -1
	_choices = choices
	_tip_choice = _opening_tip(choices)
	_metrics_button.visible = choices.any(func(choice): return choice.kind in ["weapon", "evolution"])
	_show_metrics = not previous_ids.is_empty() and _show_metrics and _metrics_button.visible
	_pause_visible = false
	_end_visible = false
	_relic_visible = false
	_banish_mode = false
	if previous_ids.is_empty():
		_pad_choice = 0
	pause_root.visible = false
	end_root.visible = false
	relic_root.visible = false
	_levelup_visible = true
	reward_changed.emit()
	root.visible = true
	dim.visible = true
	_backdrop.visible = true
	levelup_root.visible = true
	_set_hud_visible(false)
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	levelup_hint.visible = true
	_refresh_reward_notice()
	_show_upgrade_context()
	_update_levelup_buttons()
	for c in _cards:
		if is_instance_valid(c):
			cards_box.remove_child(c)
			c.queue_free()
	_cards.clear()
	for i in choices.size():
		var changed : bool = not previous_ids.is_empty() and previous_ids[i] != "%s:%s" % [choices[i].kind, choices[i].id]
		var card := _make_card(choices[i], i, changed)
		card.modulate.a = 0.0
		cards_box.add_child(card)
		_cards.append(card)
	_layout_levelup()
	_refresh_card_styles()
	# 마지막 카드까지 글자가 드러나기 전에는 다음 선택을 받지 않는다.
	_reward_ready_at = Time.get_ticks_msec() + 310
	for i in _cards.size():
		var card: Control = _cards[i]
		var tw := card.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(i * 0.045)
		tw.tween_callback(func():
			card.pivot_offset = card.size * 0.5
			card.scale = Vector2(0.92, 0.92)
		)
		tw.tween_property(card, "modulate:a", 1.0, 0.2)
		tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _toggle_metrics() -> void:
	if not _levelup_visible or not _metrics_button.visible or _banish_mode:
		return
	_show_metrics = not _show_metrics
	for card in _cards:
		if card.has_meta("metrics"):
			var desc: Label = card.get_meta("description")
			desc.text = card.get_meta("metrics" if _show_metrics else "summary")
	_update_levelup_buttons()
	Audio.play_click()


func _weapon_metrics(choice: Dictionary) -> String:
	var before := {}
	if choice.old_level > 0:
		before = GameData.weapon_card_metrics(choice.id, choice.old_level, player.damage_mult, player.cooldown_mult, player.crit_mult)
	var next_id := String(choice.get("evo_id", choice.id))
	var after := GameData.weapon_card_metrics(next_id, choice.level, player.damage_mult, player.cooldown_mult, player.crit_mult)
	var lines := PackedStringArray()
	for key in after:
		var value := String.num(after[key], 2)
		if before.has(key) and before[key] != after[key]:
			value = String.num(before[key], 2) + " → " + value
		lines.append("%s  %s" % [key, value])
	return "\n".join(lines)


func _size_card_text(card: Control) -> void:
	var desc: Label = card.get_meta("description")
	desc.add_theme_font_size_override("font_size", 23 if cards_box.vertical else 16)


const WEAPON_ROLES := {
	"moon_shot": "노출된 적 우선", "satellite": "근접 방어",
	"pulse": "포위 탈출", "laser": "직선 관통",
	"meteor": "밀집 폭격", "chain": "연쇄 공격",
	"singularity": "적 끌어당김", "blades": "회전 참격",
}


func _element_sources(exclude_base: String = "") -> Dictionary:
	var sources := {}
	for base in player.weapon_levels:
		if base == exclude_base or int(player.weapon_levels[base]) <= 0:
			continue
		var equipped := String(player.evolutions.get(base, base))
		var data: Dictionary = GameData.EVOLUTIONS[base] if player.evolutions.has(base) else GameData.WEAPONS[base]
		sources[GameData.weapon_element(equipped)] = data["name"]
	if is_instance_valid(player.companion):
		var companion: Dictionary = player.companion.data
		if not sources.has(companion["element"]):
			sources[companion["element"]] = "동료 " + String(companion["name"])
	return sources


func _evolution_synergies(base: String, evolved: String) -> String:
	var before := GameData.weapon_element(base)
	var after := GameData.weapon_element(evolved)
	if before == after:
		return ""
	# 같은 속성의 다른 무기나 동료가 있으면 기존 연계가 유지된다.
	var others := _element_sources(base)
	var changes := PackedStringArray()
	for pair in GameData.STATUS_SYNERGIES:
		var a := String(pair.a)
		var b := String(pair.b)
		var had := (others.has(a) or before == a) and (others.has(b) or before == b)
		var has_now := (others.has(a) or after == a) and (others.has(b) or after == b)
		if had != has_now:
			changes.append(("+" if has_now else "−") + String(pair.name))
	return "  ".join(changes)


func _synergy_preview(id: String) -> String:
	var element := GameData.weapon_element(id)
	var sources := _element_sources()
	var names := PackedStringArray()
	var multiplier := 0.0
	for other in sources:
		var combo := GameData.status_synergy(element, other)
		if not combo.is_empty():
			names.append(combo["name"])
			multiplier = maxf(multiplier, float(combo["mult"]))
	if names.size() == 1:
		return "연계  %s ×%s" % [names[0], String.num(multiplier, 2)]
	return "" if names.is_empty() else "연계  " + " · ".join(names)


const PASSIVE_STATS := {
	"boots": "speed_pct", "core": "damage_pct", "coolant": "cooldown_pct", "heart": "max_hp",
	"magnet": "pickup", "star": "crit", "armor": "armor", "nano": "regen",
}


func _passive_impact(id: String, after: Dictionary) -> String:
	match id:
		"armor":
			# 과거 기록의 방어력이 다를 수 있어 원래 공격량에 두 방어력을 각각 적용한다.
			if not player.recent_hits.is_empty():
				var amount = player.recent_hits.back().get("incoming")
				if (amount is float or amount is int) and is_finite(amount) and amount > 0:
					return "직전 공격 피해  %.1f → %.1f" % [
						Player.damage_after_armor(amount, player.armor), Player.damage_after_armor(amount, after.armor)]
			return "최소 피격 피해 1"
		"star":
			var bonus := float(player.crit_mult) - 1.0
			var gain := (float(after.crit) - float(player.crit)) * bonus / (1.0 + float(player.crit) * bonus)
			return "평균 타격 피해 +%.1f%%" % (gain * 100.0)
		"core":
			return "현재 대비 피해 +%.1f%%" % ((after.damage_mult / player.damage_mult - 1.0) * 100.0)
		"coolant":
			return "대기시간 %.1f%% 단축" % ((1.0 - after.cooldown_mult / player.cooldown_mult) * 100.0)
		"magnet":
			return "자력 면적 +%.1f%%" % ((pow(after.pickup_radius / player.pickup_radius, 2.0) - 1.0) * 100.0)
		"boots":
			return "현재 대비 속도 +%.1f%%" % ((after.speed / player.speed - 1.0) * 100.0)
		"nano":
			return "10초당 회복량  %.1f → %.1f" % [player.regen * 10.0, after.regen * 10.0]
	return ""


func _weapon_role(id: String, level: int) -> String:
	if not is_instance_valid(player.manager):
		return WEAPON_ROLES[id]
	var stats := GameData.weapon_stats(id, level)
	if id == "moon_shot":
		var muzzle_origin := WeaponBase.attack_origin(player.global_position)
		var role: String = Player.WEAPON_SCRIPTS[id].preview_role(player.manager, muzzle_origin, stats, player.weapons.get(id))
		if not role.is_empty():
			return role
		return "보조탄 분산" if stats.count > 1 else WEAPON_ROLES[id]
	if id == "satellite":
		var targets: int = Player.WEAPON_SCRIPTS[id].orbit_target_count(player.manager, player.global_position, stats.radius)
		return "궤도 접촉 %d" % targets if targets > 0 else WEAPON_ROLES[id]
	if id == "blades":
		var blades = Player.WEAPON_SCRIPTS[id]
		var pivot: Vector2 = blades.orbit_center(player.global_position)
		var targets: int = player.manager.query_circle(pivot, stats.radius + blades.WAVE_EXTENSION).size()
		return "참격 범위 %d" % targets if targets > 0 else WEAPON_ROLES[id]
	if id == "pulse":
		var center: Vector2 = Player.WEAPON_SCRIPTS["pulse"].pulse_center(player.global_position)
		var count: int = player.manager.query_circle(center, stats.radius).size()
		return "범위 내 %d" % count if count > 0 else WEAPON_ROLES[id]
	var start := WeaponBase.attack_origin(player.global_position)
	if id == "meteor":
		# 낙하 전 이동과 추가 폭발은 제외하고 현재 범위에 든 적만 한 번씩 센다.
		var covered := {}
		for point in player.manager.meteor_targets(start, stats, false):
			for enemy in player.manager.query_circle(point, stats.radius):
				covered[enemy] = true
		return "폭발 범위 %d" % covered.size() if not covered.is_empty() else WEAPON_ROLES[id]
	if id == "singularity":
		var target = player.manager.nearest(start, Player.WEAPON_SCRIPTS[id].TARGET_RANGE)
		if target == null:
			return WEAPON_ROLES[id]
		var nearby: int = player.manager.query_circle(target.global_position, stats.pull_radius).size()
		return "흡인 범위 %d" % nearby
	if id == "chain":
		var chain = Player.WEAPON_SCRIPTS["chain"]
		var total: int = chain.target_count(player.manager, start, stats, chain.CHAIN_REACH)
		return "연쇄 대상 %d" % total if total > 0 else WEAPON_ROLES[id]
	var end: Vector2 = Player.WEAPON_SCRIPTS["laser"].beam_end(player.manager, start, stats.length)
	if end == start:
		return WEAPON_ROLES[id]
	var hits: int = player.manager.query_segment(start, end, stats.width * 0.5).size()
	return "관통 경로 %d" % hits


func _make_card(choice: Dictionary, index: int, changed: bool) -> PanelContainer:
	var accent: Color = choice.get("color", UIKit.GOLD)
	var card := UIKit.panel_container(Color(0.06, 0.095, 0.14, 0.98), accent.darkened(0.25), 3, 16)
	card.custom_minimum_size = Vector2(290, 386)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	var stripe := ColorRect.new()
	stripe.color = accent
	stripe.custom_minimum_size = Vector2(0, 4)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(stripe)
	if _touch_mode:
		v.add_spacer(false)

	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0, 96)
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(icon_center)
	var glow := TextureRect.new()
	glow.texture = load("res://assets/art/fx/glow_gold.png")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.custom_minimum_size = Vector2(100, 100)
	glow.modulate = Color(accent.r, accent.g, accent.b, 0.2)
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.add_child(glow)
	var icon := UIKit.icon(String(choice.get("icon", "")), 76)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.add_child(icon)
	if changed:
		var badge := UIKit.panel_container(Color("123039"), UIKit.MINT, 1, 4)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(badge)
		badge.position = Vector2(-80, -6)
		var caption := UIKit.label("교체", 17, UIKit.MINT)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(caption)

	var kind := String(choice.get("kind", ""))
	var type_text := "무기 강화"
	if kind == "weapon" and bool(choice.get("is_new", false)):
		type_text = "새 무기"
	elif kind == "passive":
		type_text = "패시브"
	elif kind == "heal":
		type_text = "보호" if choice.get("guard", false) else "회복"
	elif kind == "xp":
		type_text = "달빛"
	elif kind == "nova":
		type_text = "즉시 공격"
	elif kind == "evolution":
		var before := GameData.weapon_element(choice.id)
		var after := GameData.weapon_element(choice.evo_id)
		type_text = "%s 진화 · %s" % [GameData.WEAPONS[choice.id]["name"], GameData.ELEMENT_NAMES[before]]
		if before != after:
			type_text += " → " + String(GameData.ELEMENT_NAMES[after])
		if choice.evo_id == "life_circuit" and is_instance_valid(player.manager):
			var chain = Player.WEAPON_SCRIPTS["chain"]
			var stats := GameData.weapon_stats(choice.evo_id, 1)
			var start := WeaponBase.attack_origin(player.global_position)
			var hits: int = chain.target_count(player.manager, start, stats, chain.CIRCUIT_REACH)
			var heal := minf(player.max_hp - player.hp, chain.circuit_heal(stats, hits))
			type_text = "%s 진화 · %d명 예상 · 회복 +%s" % [GameData.ELEMENT_NAMES[after], hits, String.num(heal, 1)]
	if kind == "weapon" and WEAPON_ROLES.has(choice.id):
		var element_name := String(GameData.ELEMENT_NAMES[GameData.weapon_element(choice.id)])
		type_text = "%s · %s · %s" % ["신규" if choice.get("is_new", false) else "강화", element_name, _weapon_role(choice.id, choice.level)]
	var type_label := UIKit.label(_goal_label(choice, type_text), 18 if _touch_mode else 14, accent.lightened(0.3))
	card.set_meta("type_label", type_label)
	card.set_meta("type_text", type_text)
	card.set_meta("blocked_base", _blocked_by_banish(choice))
	type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(type_label)

	var name_label := UIKit.label(String(choice.get("name", "")), 25, UIKit.CREAM, 3)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_label)

	var lv := int(choice.get("level", 0))
	var old_lv := int(choice.get("old_level", 0))
	var level_text := ""
	if kind == "evolution":
		level_text = _evolution_synergies(choice.id, choice.evo_id)
		if level_text.is_empty():
			level_text = String(choice.recipe)
		else:
			level_text = "연계  " + level_text
	elif old_lv > 0 and lv > old_lv:
		level_text = "Lv.%d → Lv.%d" % [old_lv, lv]
	elif lv > 0:
		level_text = "Lv.%d" % lv
	var pairing := _evolution_hint(kind, String(choice.get("id", "")), lv)
	if not pairing.is_empty():
		level_text += " · " + pairing
	var level_color := UIKit.MUTED
	if not pairing.is_empty():
		level_color = UIKit.CORAL if pairing == "조합 제외됨" else UIKit.MINT
	var level_label := UIKit.label(level_text, 15, level_color)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(level_label)

	var detail := String(choice.get("desc", ""))
	if kind == "passive":
		var id := String(choice.id)
		var after: Dictionary = player.preview_passive(id, lv)
		var comparison := _stat_comparison([PASSIVE_STATS[id]], after)
		var at_limit: bool = player.passive_at_limit(id)
		if at_limit:
			detail = "진화 재료 · 능력치 변화 없음\n" + comparison
		elif (id == "star" and after.crit >= Player.MAX_CRIT) or (id == "coolant" and after.cooldown_mult <= Player.MIN_COOLDOWN_MULT):
			detail = comparison
		else:
			detail += "\n" + comparison
		if not at_limit:
			var impact := _passive_impact(id, after)
			if not impact.is_empty():
				detail += "\n" + impact
	elif kind == "weapon" and old_lv == 0:
		var preview := _synergy_preview(String(choice.id))
		if not preview.is_empty():
			# 화면을 회전해도 연계와 핵심 수치가 네 줄에 들어가도록 한다.
			var stats := GameData.weapon_detail(String(choice.id), 1, player.damage_mult, player.cooldown_mult)
			detail = stats.replace(" · ", "\n") + "\n" + preview
	if kind in ["weapon", "evolution"]:
		card.set_meta("summary", detail)
		card.set_meta("metrics", _weapon_metrics(choice))
		if _show_metrics:
			detail = card.get_meta("metrics")
	var desc := UIKit.label(detail, 16, Color(0.82, 0.85, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(244, 0 if _touch_mode else 96)
	card.set_meta("description", desc)
	_size_card_text(card)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(desc)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)

	var key_panel := CenterContainer.new()
	key_panel.visible = not _touch_mode
	key_panel.custom_minimum_size = Vector2(0, 34)
	key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(key_panel)
	var key_label := UIKit.label("[ %d ]" % (index + 1), 17, accent, 2)
	key_panel.add_child(key_label)

	card.gui_input.connect(_on_card_input.bind(card, index))
	card.mouse_entered.connect(_on_card_hover.bind(card, accent, true))
	card.mouse_exited.connect(_on_card_hover.bind(card, accent, false))
	card.set_meta("accent", accent)
	return card


func _on_card_hover(card: PanelContainer, accent: Color, hovered: bool) -> void:
	if not is_instance_valid(card):
		return
	if _banish_mode:
		card.add_theme_stylebox_override("panel", UIKit.style(
			Color(0.15, 0.065, 0.075, 0.99) if hovered else Color(0.095, 0.06, 0.075, 0.99),
			UIKit.CORAL if hovered else UIKit.CORAL.darkened(0.2), 3, 16))
		return
	card.add_theme_stylebox_override("panel", UIKit.style(
		Color(0.085, 0.13, 0.19, 0.99) if hovered else Color(0.06, 0.095, 0.14, 0.98),
		accent if hovered else accent.darkened(0.25), 3, 16))


func _refresh_card_styles() -> void:
	for i in _cards.size():
		var card: Control = _cards[i]
		if not is_instance_valid(card):
			continue
		var accent: Color = card.get_meta("accent", UIKit.GOLD)
		var selected := i == _pad_choice
		var bg := Color(0.095, 0.06, 0.075, 0.99) if _banish_mode else (
			Color(0.11, 0.16, 0.22, 0.99) if selected else Color(0.06, 0.095, 0.14, 0.98))
		var border := (UIKit.CORAL if selected else UIKit.CORAL.darkened(0.55)) if _banish_mode else (
			UIKit.GOLD if selected else accent.darkened(0.25))
		card.add_theme_stylebox_override("panel", UIKit.style(bg, border, 4 if selected else 3, 16))


func _refresh_relic_styles() -> void:
	for i in _relic_cards.size():
		var card: Control = _relic_cards[i]
		if not is_instance_valid(card):
			continue
		var selected := i == _relic_pad_choice
		var accent: Color = _relic_choices[i]["color"]
		var bg := Color(0.11, 0.16, 0.22, 0.99) if selected else Color(0.06, 0.095, 0.14, 0.98)
		var border := UIKit.GOLD if selected else accent.darkened(0.25)
		card.add_theme_stylebox_override("panel", UIKit.style(bg, border, 4 if selected else 3, 16))


func _on_card_input(event: InputEvent, card: Control, index: int) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressed_card = card
		return
	var same_card := _pressed_card == card
	_pressed_card = null
	if not same_card or event.canceled or not Rect2(Vector2.ZERO, card.size).has_point(event.position):
		return
	if _relic_visible:
		_choose_relic(index)
	elif _banish_mode:
		_banish(index)
	else:
		_choose(index)


func _choose(index: int) -> void:
	if Audio.interrupted or not _levelup_visible or index < 0 or index >= _choices.size():
		return
	_levelup_visible = false
	levelup_root.visible = false
	var choice: Dictionary = _choices[index]
	player.apply_upgrade(choice)
	# 달빛 폭발로 보스를 쓰러뜨렸다면 남은 선택창 대신 승리 연출을 보여 준다.
	if not Game.running:
		_close_all()
		get_tree().paused = false
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
		return
	Audio.play("click", 1.15, -2.0)
	Audio.play("pickup", 1.25, -5.0)
	Haptics.play("tick")
	FX.flash(Color(1, 0.9, 0.7), 0.12, 0.3)
	if Game.finish_levelup():
		_finish_reward_selection()
	else:
		show_levelup(player.get_upgrade_choices(3))


func show_relics(choices: Array) -> void:
	if choices.is_empty():
		return
	_relic_choices = choices
	_pressed_card = null
	_reward_ready_at = Time.get_ticks_msec() + 250
	_levelup_visible = false
	_pause_visible = false
	_end_visible = false
	_banish_mode = false
	_relic_visible = true
	reward_changed.emit()
	_relic_pad_choice = 0
	_refresh_relic_hint()
	levelup_root.visible = false
	pause_root.visible = false
	end_root.visible = false
	root.visible = true
	dim.visible = true
	_backdrop.visible = true
	relic_root.visible = true
	_set_hud_visible(false)
	get_tree().paused = true
	_refresh_reward_notice()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Audio.duck_music(true)
	Audio.play("levelup", 1.1, -3.0)
	for c in _relic_cards:
		if is_instance_valid(c):
			relic_box.remove_child(c)
			c.queue_free()
	_relic_cards.clear()
	for i in choices.size():
		var card := _make_relic_card(choices[i], i)
		relic_box.add_child(card)
		_relic_cards.append(card)
	_refresh_relic_styles()


func _stat_comparison(keys: Array, after: Dictionary) -> String:
	var lines := PackedStringArray()
	for key in keys:
		match key:
			"damage_pct":
				lines.append("피해 배율  ×%.2f → ×%.2f" % [player.damage_mult, after.damage_mult])
			"speed_pct":
				lines.append("이동 속도  %.1f → %.1f" % [player.speed, after.speed])
			"cooldown_pct":
				lines.append("공격 대기  %.1f%% → %.1f%%" % [player.cooldown_mult * 100.0, after.cooldown_mult * 100.0])
			"armor":
				lines.append("방어력  %.1f → %.1f" % [player.armor, after.armor])
			"pickup":
				lines.append("자력 범위  %.1f → %.1f" % [player.pickup_radius, after.pickup_radius])
			"regen":
				lines.append("초당 회복  %.2f → %.2f" % [player.regen, after.regen])
			"xp_mult":
				lines.append("경험치 배율  ×%.2f → ×%.2f" % [player.xp_mult, after.xp_mult])
			"crit":
				var cap := " (상한)" if after.crit >= Player.MAX_CRIT else ""
				lines.append("치명타  %.1f%% → %.1f%%%s" % [player.crit * 100.0, after.crit * 100.0, cap])
			"revive":
				lines.append("남은 부활  %d회 → %d회" % [player.revive_charges, after.revive_charges])
			"max_hp":
				lines.append("최대 체력  %.1f → %.1f" % [player.max_hp, after.max_hp])
	if keys.has("max_hp"):
		lines.append("현재 체력  %.1f → %.1f" % [player.hp, after.hp])
	elif keys.has("cooldown_pct") and after.cooldown_mult <= Player.MIN_COOLDOWN_MULT:
		lines.append("공격 대기 하한 도달")
	return "\n".join(lines)


func _relic_summary(mods: Dictionary, after: Dictionary) -> String:
	# 유물 보너스끼리는 합산되므로 현재 장비와 유물을 반영한 실제 변화율을 표시한다.
	var parts := PackedStringArray()
	for key in mods:
		match key:
			"damage_pct":
				parts.append("피해 %+.1f%%" % ((after.damage_mult / player.damage_mult - 1.0) * 100.0))
			"speed_pct":
				parts.append("이속 %+.1f%%" % ((after.speed / player.speed - 1.0) * 100.0))
			"cooldown_pct":
				parts.append("대기 %+.1f%%" % ((after.cooldown_mult / player.cooldown_mult - 1.0) * 100.0))
			"xp_mult":
				parts.append("경험치 %+.1f%%" % ((after.xp_mult / player.xp_mult - 1.0) * 100.0))
			"crit":
				parts.append("치명타 %+.1f%%p" % ((after.crit - player.crit) * 100.0))
			"max_hp":
				parts.append("최대 체력 %+d" % mods[key])
			"armor":
				parts.append("방어 %+.1f" % mods[key])
			"pickup":
				parts.append("자력 %+d" % mods[key])
			"regen":
				parts.append("초당 회복 %+.1f" % mods[key])
			"revive":
				parts.append("부활 %+d회" % mods[key])
	return " · ".join(parts)


func _make_relic_card(choice: Dictionary, index: int) -> PanelContainer:
	var accent: Color = choice.get("color", UIKit.GOLD)
	var card := UIKit.panel_container(Color(0.06, 0.095, 0.14, 0.98), accent.darkened(0.25), 3, 16)
	card.custom_minimum_size = Vector2(290, 386)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	var stripe := ColorRect.new()
	stripe.color = accent
	stripe.custom_minimum_size = Vector2(0, 4)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(stripe)
	if _touch_mode:
		v.add_spacer(false)

	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0, 120)
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(icon_center)
	var glow := TextureRect.new()
	glow.texture = load("res://assets/art/fx/glow_gold.png")
	glow.custom_minimum_size = Vector2(120, 120)
	glow.modulate = Color(accent.r, accent.g, accent.b, 0.24)
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.add_child(glow)
	var icon := UIKit.icon(String(choice.get("icon", "")), 88)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.add_child(icon)

	var mods: Dictionary = choice["mods"]
	var type_label := UIKit.label("유물  ·  선택 전 → 선택 후", 18 if _touch_mode else 14, accent.lightened(0.3))
	type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(type_label)

	var name_label := UIKit.label(String(choice.get("name", "")), 25, UIKit.CREAM, 3)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_label)

	var after: Dictionary = player.preview_relic(mods)
	var summary := _relic_summary(mods, after)
	var tag_label := UIKit.label(summary, 14, UIKit.MUTED)
	tag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tag_label)

	var desc := UIKit.label(_stat_comparison(mods.keys(), after), 16, UIKit.CREAM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(244, 0 if _touch_mode else 80)
	card.set_meta("description", desc)
	_size_card_text(card)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(desc)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)

	var pick := UIKit.label("[%d]" % (index + 1), 16, accent)
	pick.visible = not _touch_mode
	pick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pick)

	card.gui_input.connect(_on_card_input.bind(card, index))
	card.mouse_entered.connect(func():
		_relic_pad_choice = index
		_refresh_relic_styles()
	)
	return card


func _choose_relic(index: int) -> void:
	if Audio.interrupted or not _relic_visible or index < 0 or index >= _relic_choices.size():
		return
	_relic_visible = false
	relic_root.visible = false
	var relic: Dictionary = _relic_choices[index]
	if player != null and is_instance_valid(player):
		player.add_relic(String(relic.get("id", "")))
		Game.warning.emit("유물 · %s" % String(relic.get("name", "")), 2.6)
	Audio.play("click", 1.15, -2.0)
	Audio.play("pickup", 1.25, -5.0)
	Haptics.play("relic")
	FX.flash(Color(0.7, 0.9, 1.0), 0.14, 0.3)
	FX.ring(player.global_position if player != null and is_instance_valid(player) else Vector2.ZERO,
		Color(0.75, 0.9, 1.0), 70.0, 0.5, "halo")
	_finish_reward_selection()


func _finish_reward_selection() -> void:
	# 다음 유물 창이 열리면 그 창에서 방금 적용한 보상과 새 후보를 함께 저장한다.
	if Game.running:
		reward_applied.emit()
		if _relic_visible:
			return
		reward_changed.emit()
	_close_all()
	if Game.running and pause_after_restore:
		show_restore_pause()
		return
	if Game.running and not _reward_pause_reason.is_empty():
		# 마지막 보상 적용 신호에서 이미 저장했으므로 중복 저장하지 않는다.
		_show_pause(_reward_pause_reason, false)
		return
	if Game.running:
		get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	Audio.duck_music(false)


func _close_all() -> void:
	_levelup_visible = false
	_pause_visible = false
	_end_visible = false
	_relic_visible = false
	_banish_mode = false
	levelup_root.visible = false
	relic_root.visible = false
	pause_root.visible = false
	end_root.visible = false
	root.visible = false
	_backdrop.visible = false
	_set_hud_visible(true)


# ------------------------------------------------------------------ reroll / banish
func _refresh_relic_hint() -> void:
	if player.input_device >= 0:
		_relic_hint.text = "방향 패드로 이동 · A 선택"
	elif _touch_mode and player.input_device == Player.TOUCH:
		_relic_hint.text = "원하는 유물 카드를 터치하세요"
	else:
		_relic_hint.text = "방향키 이동 · Enter 선택 · 숫자 1~3 바로 선택"


func _update_levelup_buttons() -> void:
	if _reroll_button == null or _banish_button == null:
		return
	var pad: bool = player.input_device >= 0
	var touch: bool = _touch_mode and player.input_device == Player.TOUCH
	var reroll_key := "" if touch else (" (Y)" if pad else " (R)")
	_metrics_button.text = ("기본 설명" if _show_metrics else "무기 상세") + ("" if touch else (" (LB)" if pad else " (I)"))
	_metrics_button.disabled = _banish_mode
	_level_guide_button.text = "무기 진화" + ("" if touch else (" (RB)" if pad else " (G)"))
	_level_guide_button.disabled = _banish_mode
	var banish_key := "" if touch else (" (X)" if pad else " (B)")
	_reroll_button.text = "다시 뽑기%s ×%d" % [reroll_key, Game.rerolls]
	_reroll_button.disabled = Game.rerolls <= 0 or _banish_mode
	_reroll_button.modulate.a = 0.45 if _reroll_button.disabled else 1.0
	if _banish_mode:
		levelup_hint.text = "제외할 카드를 터치하세요" if touch else "제외할 카드를 클릭하거나 1 / 2 / 3 · ESC 취소"
		if pad:
			levelup_hint.text = "방향 패드로 이동 · A 후보 제외 · B 취소"
		_banish_button.text = "제외 취소" if touch else "취소 (B)"
		_banish_button.disabled = false
	else:
		levelup_hint.text = "강화할 카드를 터치하세요" if touch else "방향키 이동 · Enter 강화 · 숫자 1~3 바로 선택"
		if pad:
			levelup_hint.text = "방향 패드로 이동 · A 강화 · Y 다시 뽑기 · X 후보 제외"
		_banish_button.text = "후보 제외%s ×%d" % [banish_key, Game.banishes]
		_banish_button.disabled = Game.banishes <= 0
	_banish_button.modulate.a = 0.45 if _banish_button.disabled else 1.0


func _reroll() -> void:
	if Audio.interrupted or not _levelup_visible or _banish_mode or Game.rerolls <= 0:
		return
	var options: Array = player.get_upgrade_choices(3, [], _choices)
	var old_ids := pending_reward_ids()
	# 남은 카드는 이전 번호에 고정하고 새 카드만 빈자리에 배치한다.
	var ordered := []
	ordered.resize(old_ids.size())
	var fresh := []
	var goal_note := ""
	for card in options:
		var slot := old_ids.find("%s:%s" % [card["kind"], card["id"]])
		if slot < 0:
			fresh.append(card)
		else:
			ordered[slot] = card
		if player.advances_goal(card) and (slot < 0 or goal_note.is_empty()):
			goal_note = "목표 카드 등장  ·  " if slot < 0 else "목표 카드 유지  ·  "
	var changed := fresh.size()
	if changed == 0:
		levelup_sub.text = "새 후보가 없어 다시 뽑기 횟수를 유지합니다"
		levelup_sub.add_theme_color_override("font_color", UIKit.GOLD)
		return
	for i in ordered.size():
		if ordered[i] == null:
			ordered[i] = fresh.pop_front()
	if not Game.use_reroll():
		return
	Audio.play("click", 1.2, -4.0)
	Audio.play("levelup", 1.35, -14.0)
	show_levelup(ordered, old_ids)
	levelup_sub.text = goal_note + "새 후보 %d장  ·  남은 다시 뽑기 %d회" % [changed, Game.rerolls]
	levelup_sub.add_theme_color_override("font_color", UIKit.MINT)


func _blocked_by_banish(choice: Dictionary) -> String:
	var id := String(choice["id"])
	if choice["kind"] in ["weapon", "evolution"]:
		return id if player.can_target_evolution(id) else ""
	if choice["kind"] == "passive":
		for base in GameData.EVOLUTIONS:
			var evo: Dictionary = GameData.EVOLUTIONS[base]
			if evo["passive"] == id and int(choice["old_level"]) < int(evo["passive_level"]) and player.can_target_evolution(base):
				return String(base)
	return ""


func _opening_tip(choices: Array) -> String:
	# 첫 세 번의 선택에서만 한 장에 이유를 덧붙인다. 진화와 사용자가 정한 목표가 우선이다.
	if not is_instance_valid(player) or Game.upgrade_choice_level() > 4 or not player.evolution_goal.is_empty():
		return ""
	if choices.any(func(c): return c.kind == "evolution"):
		return ""
	var candidates := []
	if player.hp < player.max_hp * 0.5:
		candidates.append_array(["heart", "nano", "armor"])
	if is_instance_valid(player.manager) and player.manager.query_circle(player.global_position, 105.0).size() >= 4:
		candidates.append_array(["pulse", "blades", "satellite"])
	for id in candidates:
		for choice in choices:
			if choice.get("id") == id:
				return id
	return ""


func _goal_label(choice: Dictionary, caption: String) -> String:
	if is_instance_valid(player) and player.advances_goal(choice):
		return "목표  ·  " + caption
	if not _banish_mode and not _tip_choice.is_empty() and choice.get("id") == _tip_choice:
		return "체력 부족  ·  " + caption if choice.kind == "passive" else "포위 대응  ·  " + _weapon_role(_tip_choice, choice.level)
	return caption


func _set_banish_mode(on: bool) -> void:
	_pressed_card = null
	_confirm_goal_banish = -1
	_banish_mode = on
	for i in _cards.size():
		var card: Control = _cards[i]
		var label: Label = card.get_meta("type_label")
		var base: String = card.get_meta("blocked_base")
		var accent: Color = card.get_meta("accent")
		label.text = _goal_label(_choices[i], card.get_meta("type_text"))
		label.add_theme_color_override("font_color", accent.lightened(0.3))
		if not on:
			continue
		if not base.is_empty():
			label.text = "%s 진화 차단" % GameData.EVOLUTIONS[base]["name"]
			label.add_theme_color_override("font_color", UIKit.CORAL)
		elif _choices[i]["kind"] in ["weapon", "passive", "evolution"]:
			label.text = "추가 강화 제외"
		else:
			label.text = "제외 불가"
			label.add_theme_color_override("font_color", UIKit.MUTED)
	if on:
		levelup_sub.text = "이번 전투에서 제외할 카드 한 장을 선택하세요"
		levelup_sub.add_theme_color_override("font_color", UIKit.CORAL)
		Audio.play("click", 0.9, -5.0)
	else:
		_show_upgrade_context()
	_refresh_card_styles()
	_update_levelup_buttons()


func _toggle_banish() -> void:
	if not _levelup_visible:
		return
	if _banish_mode:
		_set_banish_mode(false)
		return
	if Game.banishes <= 0:
		return
	_set_banish_mode(true)


func _banish(index: int) -> void:
	if Audio.interrupted or not _levelup_visible or not _banish_mode:
		return
	if index < 0 or index >= _choices.size():
		return
	var choice: Dictionary = _choices[index]
	var kind := String(choice.get("kind", ""))
	var base: String = _cards[index].get_meta("blocked_base")
	var invested : bool = not base.is_empty() and (base == player.evolution_goal or player.weapon_levels.has(base))
	if invested and _confirm_goal_banish != index:
		_reward_ready_at = Time.get_ticks_msec() + 310
		_confirm_goal_banish = index
		_pad_choice = index
		_refresh_card_styles()
		levelup_sub.text = "%s 진화 차단 · 같은 카드를 다시 선택하면 제외" % GameData.EVOLUTIONS[base]["name"]
		Audio.play("click", 0.75, -8.0)
		return
	_confirm_goal_banish = -1
	if kind not in ["weapon", "passive", "evolution"]:
		levelup_sub.text = "이 카드는 제외할 수 없습니다"
		levelup_sub.add_theme_color_override("font_color", UIKit.CORAL)
		Audio.play("click", 0.75, -8.0)
		return
	var id := String(choice.get("id", ""))
	player.banned[id] = true
	var options: Array = player.get_upgrade_choices(3, [], _choices, index)
	if options.is_empty() or not Game.use_banish():
		player.banned.erase(id)
		levelup_sub.text = "교체할 후보가 없어 횟수를 유지합니다"
		return
	if not player.evolution_goal.is_empty() and not player.can_target_evolution(player.evolution_goal):
		player.evolution_goal = ""
		hud.refresh_goal()
	_banish_mode = false
	Audio.play("click", 0.8, -2.0)
	_pad_choice = index
	show_levelup(options, pending_reward_ids())
	levelup_sub.text = "%s 제외됨 · 강화를 선택하세요" % String(choice.get("name", ""))
	levelup_sub.add_theme_color_override("font_color", UIKit.CORAL)


func _open_settings() -> void:
	if _settings_panel != null:
		_settings_panel.open()


# ------------------------------------------------------------------ pause
func toggle_pause() -> void:
	if _levelup_visible or _end_visible or _relic_visible:
		return
	if _pause_visible:
		_resume()
	else:
		_show_pause()


func _evolution_hint(kind: String, id: String, next_level: int) -> String:
	if kind not in ["weapon", "passive"] or not is_instance_valid(player):
		return ""
	var is_weapon := kind == "weapon"
	for base in GameData.EVOLUTIONS:
		var evo: Dictionary = GameData.EVOLUTIONS[base]
		var passive: String = evo["passive"]
		if id != (base if is_weapon else passive):
			continue
		if player.evolutions.has(base) or player.banned.has(base):
			continue
		var weapon: Dictionary = GameData.WEAPONS[base]
		var partner: Dictionary = GameData.PASSIVES[passive] if is_weapon else weapon
		var current := int(player.passive_levels.get(passive, 0)) if is_weapon else int(player.weapon_levels.get(base, 0))
		var target := int(evo["passive_level"]) if is_weapon else int(weapon["max_level"])
		var own_target := int(weapon["max_level"]) if is_weapon else int(evo["passive_level"])
		if is_weapon and player.banned.has(passive) and current < target:
			return "조합 제외됨"
		if not is_weapon and next_level > own_target:
			return ""
		if next_level >= own_target and current >= target:
			return "진화 조건 충족"
		return "%s %d/%d" % [partner["name"], current, target]
	return ""


func _pause_scroll(box: VBoxContainer) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	box.add_child(scroll)
	return scroll


func _build_evolution_guide() -> void:
	_guide = UIKit.panel_container(Color(0.047, 0.075, 0.114, 0.98), UIKit.BORDER, 2, 16)
	_guide.hide()
	pause_root.add_child(_guide)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_guide.add_child(box)
	_guide_title = UIKit.label("무기 진화 가이드", 23, UIKit.GOLD)
	_guide_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_guide_title)
	_guide_hint = UIKit.label("", 15, UIKit.MUTED)
	_guide_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_guide_hint)
	_guide_scroll = _pause_scroll(box)
	_guide_rows = VBoxContainer.new()
	_guide_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_guide_rows.add_theme_constant_override("separation", 3)
	_guide_scroll.add_child(_guide_rows)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	_guide_switch = UIKit.button("속성 연계", Vector2(188, 56))
	_guide_switch.toggle_mode = true
	_guide_switch.pressed.connect(_toggle_guide_page)
	actions.add_child(_guide_switch)
	_guide_back = UIKit.button("일시정지로 돌아가기", Vector2(240, 56))
	_guide_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_back.pressed.connect(_resume)
	actions.add_child(_guide_back)


func _open_evolution_guide() -> void:
	if not is_instance_valid(player) or Audio.interrupted:
		return
	if _levelup_visible:
		if _banish_mode or Time.get_ticks_msec() < _reward_ready_at:
			return
		# 보상 상태를 유지해야 가이드 안에서 저장해도 같은 카드로 이어진다.
		_pressed_card = null
		levelup_root.hide()
		pause_root.show()
		_survival.hide()
		_pause_notice.visible = _retry_save.visible
	elif not _pause_menu.visible or _exit_prompt.visible:
		return
	_guide_back.text = "강화 선택으로 돌아가기" if _levelup_visible else "일시정지로 돌아가기"
	_pause_menu.hide()
	_guide.show()
	_guide_switch.set_pressed_no_signal(false)
	_fill_guide(player.evolution_goal)
	Audio.play_click()


func _toggle_goal(base: String) -> void:
	player.evolution_goal = "" if player.evolution_goal == base else base
	hud.refresh_goal()
	if _levelup_visible:
		_set_banish_mode(false)
	_fill_guide(base)
	reward_changed.emit()
	Audio.play_click()


func _toggle_guide_page() -> void:
	Audio.play_click()
	_fill_guide(player.evolution_goal)


func _fill_synergies() -> void:
	var sources := _element_sources()
	_guide_title.text = "속성 연계 · 같은 적에게 두 속성 적중"
	_guide_hint.text = "적마다 %s초 대기 · 가능한 연계 중 최고 배율 하나만 발동" % String.num(GameData.SYNERGY_COOLDOWN, 1)
	for combo in GameData.STATUS_SYNERGIES:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_guide_rows.add_child(row)
		var ready := sources.has(combo["a"]) and sources.has(combo["b"])
		for element in [combo["a"], combo["b"]]:
			var tint := GameData.status_color(element).lightened(0.3) if sources.has(element) else UIKit.MUTED
			_guide_cell(row, GameData.ELEMENT_NAMES[element], sources.get(element, "미보유"), tint)
		var effect := "%s ×%s" % [combo["name"], String.num(combo["mult"], 2)]
		var status := "보유" if ready else "미완성"
		var record: Dictionary = player.synergy_totals.get(GameData.synergy_key(combo), {})
		if not record.is_empty():
			status = "%d회" % record["count"]
		_guide_cell(row, effect, "%s · 반경 %d" % [status, combo["radius"]], UIKit.MINT if ready else UIKit.MUTED)


func _guide_material(row: HBoxContainer, data: Dictionary, id: String, current: int, required: int, offered: Dictionary) -> void:
	row.add_child(UIKit.icon(String(data["icon"]), 32))
	var detail := "%d/%d" % [current, required]
	var tint := UIKit.MINT if current >= required else UIKit.MUTED
	if current < required:
		if player.banned.has(id):
			detail += " · 제외"
			tint = UIKit.CORAL
		elif offered.has(id):
			detail += " · %d번" % offered[id]
			tint = UIKit.GOLD
	_guide_cell(row, String(data["name"]), detail, tint)


func _fill_guide(focus_id: String) -> void:
	_guide_scroll.scroll_vertical = 0
	for row in _guide_rows.get_children():
		_guide_rows.remove_child(row)
		row.queue_free()
	_guide_switch.text = "무기 진화" if _guide_switch.button_pressed else "속성 연계"
	_guide_has_targets = false
	UIKit.apply_tab_style(_guide_switch, _guide_switch.button_pressed)
	if _guide_switch.button_pressed:
		_fill_synergies()
		_guide_switch.grab_focus()
		return
	_guide_hint.text = "짝수 레벨에 목표 카드 보장 · 다시 뽑기는 새 목표 재료 우선"
	var offered := {}
	if _levelup_visible:
		_guide_hint.text = "번호는 현재 강화 카드 순서 · 목표 변경 시 카드 유지\n다시 뽑기 시 진화 최대 2장 · 목표 진화 우선"
		for i in _choices.size():
			offered[_choices[i]["id"]] = i + 1
	_guide_title.text = "무기 진화 가이드"
	var goal := String(player.evolution_goal)
	if not goal.is_empty():
		var materials: int = player.remaining_evolution_materials(goal)
		# 재료를 매번 선택하더라도 최종 진화 카드 한 장이 더 필요하다.
		var earliest := Game.level - Game.pending_levelups + materials + 1
		_guide_title.text = "%s · 최단 Lv.%d 진화" % [GameData.EVOLUTIONS[goal]["name"], earliest]
	var first: Button
	for owned in [true, false]:
		for base in GameData.EVOLUTIONS:
			var weapon_lv := int(player.weapon_levels.get(base, 0))
			if (weapon_lv > 0) != owned:
				continue
			var weapon: Dictionary = GameData.WEAPONS[base]
			var evo: Dictionary = GameData.EVOLUTIONS[base]
			var passive: String = evo["passive"]
			var passive_lv := int(player.passive_levels.get(passive, 0))
			var need := int(evo["passive_level"])
			var max_lv := int(weapon["max_level"])
			var line := HBoxContainer.new()
			line.custom_minimum_size.y = 48
			line.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_guide_rows.add_child(line)
			_guide_material(line, weapon, base, weapon_lv, max_lv, offered)
			_guide_material(line, GameData.PASSIVES[passive], passive, passive_lv, need, offered)
			var active: bool = player.evolution_goal == base
			line.add_child(UIKit.icon(String(evo["icon"]), 30))
			var cost: int = player.remaining_evolution_materials(base)
			var action := "해제" if active else "지정"
			var caption := "재료 %d장 · %s" % [cost, action] if cost > 0 else "진화 가능 · " + action
			if cost == 0 and offered.has(base):
				caption = "%d번 진화 · %s" % [offered[base], action]
			var target := UIKit.button(String(evo["name"]) + "\n" + caption, Vector2(116, 38))
			target.add_theme_font_size_override("font_size", 14)
			target.add_theme_constant_override("line_spacing", 0)
			target.disabled = not player.can_target_evolution(base)
			UIKit.apply_tab_style(target, active)
			if target.disabled:
				var evolved: bool = player.evolutions.has(base)
				target.text = String(evo["name"]) + "\n" + ("진화 완료" if evolved else "제외됨")
				target.add_theme_color_override("font_disabled_color", UIKit.GOLD if evolved else UIKit.CORAL)
			target.pressed.connect(_toggle_goal.bind(base))
			line.add_child(target)
			if not target.disabled and (first == null or base == focus_id):
				first = target
	if first != null:
		_guide_has_targets = true
		first.grab_focus()
		_guide_scroll.ensure_control_visible.call_deferred(first)
	else:
		_guide_switch.grab_focus()


func _guide_cell(line: HBoxContainer, title: String, detail: String, tint: Color) -> void:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_theme_constant_override("separation", 0)
	line.add_child(cell)
	for label in [UIKit.label(title, 15, UIKit.CREAM), UIKit.label(detail, 14, tint)]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(label)


func _build_survival_panel() -> void:
	_survival = UIKit.panel_container(Color(0.047, 0.075, 0.114, 0.98), UIKit.MINT, 2, 22)
	_survival.hide()
	pause_root.add_child(_survival)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_survival.add_child(box)
	var title := UIKit.label("생존 정보", 28, UIKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_survival_scroll = _pause_scroll(box)
	_survival_stats = GridContainer.new()
	_survival_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_survival_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_survival_stats.add_theme_constant_override("h_separation", 10)
	_survival_stats.add_theme_constant_override("v_separation", 8)
	_survival_scroll.add_child(_survival_stats)
	_survival_back = UIKit.button("일시정지로 돌아가기", Vector2(360, 56))
	_survival_back.pressed.connect(_resume)
	box.add_child(_survival_back)


func _survival_row(icon: String, title: String, detail: String, tint: Color = UIKit.MINT) -> void:
	var card := UIKit.panel_container(UIKit.SURFACE, UIKit.EDGE, 1, 10)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_survival_stats.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var path := icon if icon.begins_with("res://") else "res://assets/art/ui/icon_%s.png" % icon
	row.add_child(UIKit.icon(path, 36))
	_guide_cell(row, title, detail, tint)


func _drop_rates(luck: float) -> String:
	var chances := EquipmentData.drop_rates(luck)
	var rates := PackedStringArray()
	for id in EquipmentData.RARITY_ORDER:
		rates.append("%s %.2f%%" % [EquipmentData.RARITIES[id]["name"], chances[id]])
	return "  ·  ".join(rates)


func _show_reward_preview() -> void:
	var defeated := Game.endless_boss_kills if Game.is_endless() else 0
	var current := Game.run_reward_preview(false, defeated)
	var title := "현재 쓰러지면  ·  조각 +%d  ·  장비 %d개  ·  전설 1개 이상 %.2f%%" % [
		current.shards, current.drop_count, EquipmentData.legendary_chance(current)]
	var lines := PackedStringArray()
	if Game.is_endless():
		var next_boss := Game.run_reward_preview(false, defeated + 1)
		lines.append("보스 %d마리 격파 보너스 +%d 포함  ·  다음 격파 시 조각 +%d 추가" % [
			defeated, current.boss_shards, next_boss.shards - current.shards])
		if defeated == 0:
			lines.append("첫 격파 시 장비 %d개 · 전설 1개 이상 %.2f%%" % [
				next_boss.drop_count, EquipmentData.legendary_chance(next_boss)])
	else:
		var win := Game.run_reward_preview(true, 0)
		var clear := Game.run_reward_preview(true, 1)
		lines.append("시간 생존 시  +%d · 장비 %d개   /   보스 격파 시  +%d · 장비 %d개" % [
			win.shards, win.drop_count, clear.shards, clear.drop_count])
	lines.append("현재 시간·처치 수 기준  ·  전투 포기 시 미지급")
	_survival_row("star", title, "\n".join(lines), UIKit.GOLD_L)


func _ultimate_summary() -> String:
	var stats: Dictionary = player.ultimate_stats
	var prefix := "%s부터 · " % GameData.format_time(stats.since) if stats.since > 0.0 else ""
	return prefix + "궁극기 %d회 · 폭발 적중 %d회 · 후속타 적중 %d회 · 탄환 %d개 제거" % [
		stats.casts, stats.burst_hits, stats.strike_hits, stats.cleared]


func _show_nearby_cover() -> void:
	var nearest: COVER
	var gap := COVER.MARKER_RANGE
	for wall in player.manager.obstacle_list:
		if not is_instance_valid(wall) or wall.dead:
			continue
		var distance: float = player.global_position.distance_to(wall.global_position) - wall.radius
		if distance <= gap:
			gap = distance
			nearest = wall
	if nearest == null:
		return
	var sector := posmod(roundi(player.global_position.angle_to_point(nearest.global_position) / (PI * 0.25)), 8)
	var ratio := nearest.hp / nearest.max_hp
	var title := "%s 엄폐물 · 내구도 %d%%" % [DIRECTIONS[sector], ceili(100.0 * ratio)]
	var detail := "적 탄환과 돌진 차단 · 광선은 관통"
	if ratio <= COVER.FRAGILE_RATIO:
		detail = "파괴 임박 · 다음 공격에 대비하세요"
		if COVER.BURST_RADIUS.has(nearest.burst):
			detail += "\n파괴 시 점선 안의 적에게 피해"
	_survival_row("armor", title, detail, UIKit.CORAL if ratio <= COVER.FRAGILE_RATIO else UIKit.MINT)


func _open_survival() -> void:
	if not is_instance_valid(player) or not _pause_menu.visible or _exit_prompt.visible:
		return
	for child in _survival_stats.get_children():
		_survival_stats.remove_child(child)
		child.queue_free()
	var missing := maxf(0.0, player.max_hp - player.hp)
	var guard := "무적 %.1f초 남음" % player.invuln if player.invuln > 0.0 else "무적 효과 없음"
	_survival_row("heart", "체력 %.1f / %.1f" % [player.hp, player.max_hp], "부족한 체력 %.1f  ·  %s" % [missing, guard])
	_survival_row("armor", "방어력 %.1f" % player.armor, "피격마다 피해에서 차감  ·  최소 피해 1")
	var regen := "자동 회복 없음"
	if player.regen > 0.0:
		regen = "체력이 가득 찼습니다" if missing <= 0.0 else "다음 회복까지 %.1f초" % ((1.0 - player.regen_fraction) / player.regen)
	_survival_row("nano", "자동 회복  ·  초당 %.2f" % player.regen, regen)
	var hearts := 0
	var incoming := 0
	var expires := INF
	for drop: HEART_DROP in get_tree().get_nodes_in_group("healing_drops"):
		if drop.player != player or drop.dead:
			continue
		hearts += 1
		if drop.attracted:
			incoming += 1
		else:
			expires = minf(expires, HEART_DROP.LIFETIME - drop.age)
	var heart_note := "최대 체력에서는 하트를 남겨 둡니다"
	if incoming > 0 and missing > 0.0:
		heart_note = "%d개 흡인 중  ·  최대 회복 +%.1f" % [incoming, minf(missing, incoming * Player.HEART_HEAL)]
	elif missing > 0.0:
		heart_note = "범위 안에서 자동 흡인  ·  체력 +%.1f" % minf(missing, Player.HEART_HEAL)
	var heart_title := "전장 하트 %d개  ·  개당 +%.0f" % [hearts, Player.HEART_HEAL]
	if is_finite(expires):
		heart_title += "  ·  첫 소멸 %d초 후" % ceili(expires)
	_survival_row("heart", heart_title, heart_note)
	var ult_title := "궁극기까지 %d처치" % player.ultimate_kills_left()
	if player.ultimate_charge >= player.ultimate_max:
		ult_title = "궁극기 준비 · 첫 폭발 범위에 적 %d마리" % player.manager.ultimate_target_count()
	var ult_detail := "적 탄환 제거 · 무적 %.1f초 · 후속타 %d회" % [Player.ULTIMATE_GUARD, Player.ULTIMATE_STRIKES]
	if not player.pending_strikes.is_empty():
		ult_detail = "후속타 %d회 남음 · 별이 표시된 위치에 적중" % player.pending_strikes.size()
	if player.ultimate_stats.casts > 0 or player.ultimate_stats.strike_hits > 0:
		ult_detail += "\n" + _ultimate_summary()
	_survival_row("ultimate", ult_title, ult_detail, UIKit.GOLD_L if player.ultimate_charge >= player.ultimate_max else UIKit.MUTED)
	var revive := "이번 전투에서 %d회 사용  ·  남은 부활 없음" % player.revives_used
	if player.revive_charges > 0:
		revive = "부활 시 체력 %.1f  ·  무적 %.1f초" % [player.revival_health(), Player.REVIVE_GUARD]
	_survival_row("ultimate", "부활 %d회 남음" % player.revive_charges, revive, UIKit.GOLD_L if player.revive_charges > 0 else UIKit.MUTED)
	_survival_row("star", "소환 차단 %d회" % player.summons_blocked, "+ 소환진 안에서 × 표시를 끝까지 유지하세요")
	if is_instance_valid(player.manager):
		_show_nearby_cover()
		var batch := GameData.spawn_batch_average(Game.time, float(Game.stage_data()["duration"]))
		var rate: float = batch / player.manager.reinforcement_interval()
		var dual : bool = is_instance_valid(Game.boss) and not Game.boss.dead and is_instance_valid(Game.miniboss) and not Game.miniboss.dead
		var pressure := "보스 동시 교전 · 증원 완화 중" if dual else "일반 증원 · 정예는 무리당 최대 1마리"
		_survival_row("star", pressure, "초당 약 %.1f마리 · 보스 소환 및 출현 상한 제외" % rate, UIKit.GOLD_L if dual else UIKit.MINT)
	for foe in [Game.miniboss, Game.boss]:
		if not is_instance_valid(foe) or foe.dead or (foe.boss and not Game.is_endless()):
			continue
		var gain := floori(player.pickup_experience(foe.xp_value) + 0.000001)
		var projected := Game.level
		var accumulated := Game.xp + gain
		var required := Game.xp_need
		while accumulated >= required:
			accumulated -= required
			projected += 1
			required = GameData.xp_requirement(projected)
		_survival_row("star", "%s · 격파 보상" % foe.display_name,
			"전부 획득 시 +%d XP → Lv.%d · 다음 레벨까지 %d XP" % [gain, projected, required - accumulated], UIKit.GOLD_L)
	if is_instance_valid(player.companion):
		var partner = player.companion
		var element := String(GameData.ELEMENT_NAMES[partner.data["element"]])
		var interval := CompanionData.attack_interval(partner.data, partner.level)
		_survival_row("star", "동료 %s Lv.%d  ·  %s  ·  %.2f초마다 공격" % [partner.data["name"], partner.level, element, interval], partner.data["desc"])
	for source in ["gear", "set_bonus"]:
		var bonus: Dictionary = player.run_bonuses[source]
		var effects := PackedStringArray()
		for key in EquipmentData.STAT_ORDER:
			var value := float(bonus.get(key, 0.0))
			if not is_zero_approx(value):
				effects.append(EquipmentData.stat_line(key, value))
		if not effects.is_empty():
			var title := "출전 장비 효과" if source == "gear" else "출전 세트 효과"
			_survival_row("star", title, " · ".join(effects), UIKit.GOLD_L)
	if Game.is_endless():
		var fighting : bool = is_instance_valid(Game.boss) and not Game.boss.dead
		var wave := Game.endless_boss_wave + int(not fighting)
		var factors := Game.endless_boss_scale(wave)
		_survival_row("ultimate", "%s · %d차 보스" % ["교전 중" if fighting else "다음 상대", wave],
			"첫 회차 대비 체력 ×%.2f · 공격력 ×%.2f" % [factors["hp"], factors["damage"]], UIKit.GOLD_L)
	_show_reward_preview()
	for id in player.relics:
		var relic := RelicData.get_relic(id)
		if not relic.is_empty():
			_survival_row(relic.icon, "유물 · " + String(relic.name), relic.desc, relic.color.lightened(0.3))
	_pause_menu.hide()
	_survival.show()
	_survival_scroll.scroll_vertical = 0
	_survival_back.grab_focus()
	Audio.play_click()


func _refresh_pause_input() -> void:
	var pad: bool = player.input_device >= 0
	var touch: bool = player.input_device == Player.TOUCH
	_resume_button.text = "계속하기" if touch or _resume_dash.visible or _resume_ultimate.visible else ("계속하기  [START]" if pad else "계속하기  [ESC]")
	_guide_button.text = "무기 진화" if touch else ("무기 진화  [Y]" if pad else "무기 진화  [G]")
	_survival_button.text = "생존 정보" if touch else ("생존 정보  [X]" if pad else "생존 정보  [H]")


func show_restore_pause() -> void:
	pause_after_restore = false
	# 저장을 읽은 직후 같은 기록으로 덮어쓰지 않는다.
	_show_pause("전선 복귀", false)
	if not _retry_save.visible and player.invuln <= 0.0:
		_pause_notice.text = "복귀 무적 없음  ·  준비되면 전투를 재개하세요"
		_pause_notice.add_theme_color_override("font_color", UIKit.GOLD_L)
		_pause_notice.show()


func _show_pause(reason: String = "", save_checkpoint := true) -> void:
	_reward_pause_reason = ""
	_pause_title.text = "일시정지" if reason.is_empty() else "%s · 일시정지" % reason
	_pause_title.add_theme_font_size_override("font_size", 46 if reason.is_empty() else 30)
	_exit_prompt.hide()
	_pause_actions.show()
	pause_stats.add_theme_color_override("font_color", UIKit.MINT)
	_guide.hide()
	_survival.hide()
	_pause_menu.show()
	_pause_visible = true
	root.visible = true
	dim.visible = true
	_backdrop.visible = true
	pause_root.visible = true
	var danger: String = hud.pause_danger() if is_instance_valid(hud) else ""
	_resume_ultimate.visible = not danger.is_empty() and player.ultimate_covers_impact(hud.pause_impact_time)
	_resume_dash.visible = not danger.is_empty() and player.dash_cd <= 0.0 and player.dash_covers_impact(hud.pause_impact_time)
	if _resume_dash.visible:
		var direction: Vector2 = player.look_dir
		if direction.length() < 0.1:
			direction = Vector2.DOWN
		var sector := posmod(roundi(direction.angle() / (PI / 4.0)), 8)
		_resume_dash.text = "대시로 재개\n%s 방향" % DIRECTIONS[sector]
	_refresh_pause_input()
	if player.input_device != Player.TOUCH:
		_resume_button.grab_focus()
	_set_hud_visible(false)
	var st := Game.stage_data()
	var diff := Game.difficulty_data()
	if Game.is_endless():
		pause_stats.text = "무한 · %s · 보스 %d마리 격파\n생존 %s · Lv.%d · %d 킬" % [
			String(st["short"]), Game.endless_boss_kills, GameData.format_time(Game.time), Game.level, Game.kills,
		]
	elif Game.is_daily():
		var mod: Dictionary = Game.daily_info.get("modifier", {})
		pause_stats.text = "%s 도전 · %s · %s\n%s · Lv.%d · %d 킬" % [
			Game.daily_run_key(),
			String(st["short"]), String(mod.get("name", "")),
			GameData.format_time(Game.time), Game.level, Game.kills,
		]
		if Game.daily_run_key() != Game.daily_key():
			pause_stats.text += "\n이전 도전 진행 중 · 보상은 시작일 기준"
	else:
		pause_stats.text = "%s · %s\n%s · Lv.%d · %d 킬" % [
			String(st["short"]), String(diff["name"]),
			GameData.format_time(Game.time), Game.level, Game.kills,
		]
	if not danger.is_empty():
		pause_stats.text += "\n! " + danger
		pause_stats.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else UIKit.GOLD_L)
	elif player != null and is_instance_valid(player) and not player.relics.is_empty():
		pause_stats.text += "\n유물 %d개 · 생존 정보에서 효과 확인" % player.relics.size()
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Audio.duck_music(true)
	if reason.is_empty():
		Audio.play_click()
	if save_checkpoint:
		checkpoint_requested.emit()


func _refresh_reward_notice() -> void:
	if not _levelup_visible and not _relic_visible:
		return
	# 저장 실패 안내가 닫힌 뒤에만 같은 자리에 전투 복귀 정보를 표시한다.
	var danger: String = hud.pause_danger() if is_instance_valid(hud) else ""
	if _retry_save.visible:
		return
	var page := levelup_root if _levelup_visible else relic_root
	for notice in _checkpoint_notices:
		if notice.get_parent() != page:
			continue
		var tint := UIKit.MINT
		if _levelup_visible and Game.pending_levelups > 1:
			notice.text = "이번 선택 후 강화 %d회 더" % (Game.pending_levelups - 1)
		elif RelicData.offer_due(player.relics.size() + int(_relic_visible), Game.time):
			notice.text = "이번 선택 후 유물 선택  ·  전투 정지 유지"
		elif pause_after_restore or not _reward_pause_reason.is_empty():
			notice.text = "선택 후 일시정지  ·  준비되면 직접 재개하세요"
		elif not danger.is_empty():
			notice.text = "선택 즉시 재개  ·  " + danger
			tint = UIKit.GOLD_L
		elif player.invuln >= 0.1:
			notice.text = "선택 즉시 재개  ·  무적 %.1f초 남음" % (floorf(player.invuln * 10.0) / 10.0)
		else:
			notice.text = "선택하면 바로 전투가 재개됩니다"
		notice.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else tint)
		notice.show()


func set_checkpoint_notice(message: String) -> void:
	if message.is_empty() and _retry_save.has_focus():
		_resume_button.grab_focus()
	_retry_save.visible = not message.is_empty()
	for notice in _checkpoint_notices:
		notice.add_theme_color_override("font_color", UIKit.CORAL)
		notice.text = message
		notice.visible = not message.is_empty()
	if message.is_empty():
		_refresh_reward_notice()


func show_checkpoint_saved() -> void:
	_pause_notice.text = "%s  ·  이어하기 저장 완료" % GameData.format_time(Game.time)
	_pause_notice.add_theme_color_override("font_color", UIKit.MINT)
	_pause_notice.show()


func show_save_error(message: String) -> void:
	_pause_notice.text = message
	_pause_notice.add_theme_color_override("font_color", UIKit.CORAL)
	_pause_notice.show()


func _ask_discard(restart: bool) -> void:
	if restart and Game.is_daily() and Game.daily_run_key() != Game.daily_key():
		daily_review_requested.emit()
		return
	_restart_requested = restart
	_discard_button.text = "포기하고 다시 시작" if restart else "포기하고 전선 선택"
	_pause_actions.hide()
	_exit_prompt.show()
	if player.input_device != Player.TOUCH:
		_discard_cancel.grab_focus()
	Audio.play_click()


func _confirm_discard() -> void:
	if _restart_requested:
		_restart()
	else:
		_go_stage_select()


func _resume_with_skill(skill: Button) -> void:
	if not _pause_visible or Audio.interrupted or not skill.is_visible_in_tree():
		return
	if player.dead or not Game.running:
		return
	if skill == _resume_ultimate:
		if not player.ultimate_covers_impact(hud.pause_impact_time):
			return
	elif player.dash_cd > 0.0 or not player.dash_covers_impact(hud.pause_impact_time):
		return
	# 계속하기로 복귀하면 충전한 기술을 소비하지 않는다.
	_resume()
	if not get_tree().paused:
		if skill == _resume_ultimate:
			player._try_ultimate()
		else:
			player._try_dash(player.look_dir)


func _resume() -> void:
	if _levelup_visible and _guide.visible and not Audio.interrupted:
		_guide.hide()
		pause_root.hide()
		levelup_root.show()
		_refresh_card_styles()
		Audio.play_click()
		return
	if Audio.interrupted or not _pause_visible:
		return
	if _exit_prompt.visible:
		_exit_prompt.hide()
		_pause_actions.show()
		if player.input_device != Player.TOUCH:
			_resume_button.grab_focus()
		Audio.play_click()
		return
	if _guide.visible or _survival.visible:
		var previous := _survival_button if _survival.visible else _guide_button
		_survival.hide()
		_guide.hide()
		_pause_menu.show()
		if player.input_device != Player.TOUCH:
			previous.grab_focus()
		Audio.play_click()
		return
	_pause_visible = false
	pause_root.visible = false
	_close_all()
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	Audio.duck_music(Game.levelup_open)
	Audio.play_click()


func _restart() -> void:
	# 확인창을 열어 둔 사이 자정을 넘겼을 때도 다른 조건으로 바로 출전하지 않는다.
	if Game.is_daily() and Game.daily_run_key() != Game.daily_key():
		if _pause_visible and _exit_prompt.visible:
			_exit_prompt.hide()
			_pause_actions.show()
			_resume_button.grab_focus()
		daily_review_requested.emit()
		return
	_launch_stage(Game.stage_id, Game.difficulty_id, Game.mode)


func _alternate_stage() -> void:
	if _end_has_next:
		_launch_stage(GameData.next_stage_id(Game.stage_id), Game.difficulty_id, "campaign")
	elif not _easier_diff.is_empty():
		_launch_stage(Game.stage_id, _easier_diff, "campaign")


func _launch_stage(stage: String, difficulty: String, mode: String) -> void:
	if Game.settlement_pending:
		return
	if not Game.new_run(stage, difficulty, mode):
		_show_transition_error("전투를 열지 못했습니다. 다시 시도하세요.")
		return
	Engine.time_scale = 1.0
	Audio.duck_music(false)


func _show_transition_error(message: String) -> void:
	if _end_visible:
		end_sub.text = message
		return
	_exit_prompt.hide()
	_pause_actions.show()
	show_save_error(message)
	if player.input_device != Player.TOUCH:
		_resume_button.grab_focus()


func _accept_end_action() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is Button and _end_summary.is_ancestor_of(focus) and focus.is_visible_in_tree():
		if not focus.disabled:
			focus.pressed.emit()
	elif _end_has_next:
		_alternate_stage()
	else:
		_restart()


func _go_stage_select() -> void:
	if _end_visible and _analysis_index_open:
		_select_analysis(_analysis_page)
		return
	if _end_visible and _reward_report.visible:
		_back_from_rewards()
		return
	if _end_visible and _damage_report.visible:
		_toggle_damage_report()
		return
	if not Game.go_stage_select():
		_show_transition_error("전선 선택 화면을 열지 못했습니다. 다시 시도하세요.")
		return
	Engine.time_scale = 1.0
	Audio.duck_music(false)


func _go_title() -> void:
	if not Game.go_title():
		_show_transition_error("로비를 열지 못했습니다. 다시 시도하세요.")
		return
	Engine.time_scale = 1.0
	Audio.duck_music(false)


# ------------------------------------------------------------------ end
func _back_from_rewards() -> void:
	if not is_instance_valid(_open_comparison):
		_toggle_rewards()
		return
	var button: Button = _reward_compare_buttons[_open_comparison.get_meta("uid")]
	_close_reward_comparison()
	button.grab_focus()
	_reward_scroll.ensure_control_visible.call_deferred(button)
	Audio.play_click()


func _toggle_rewards() -> void:
	if Game.settlement_pending or Game.last_rewards.is_empty() or _damage_report.visible:
		return
	Audio.play_click()
	if _reward_report.visible:
		_close_reward_comparison()
		_reward_report.hide()
		_end_summary.show()
		_reward_button.grab_focus()
		return
	if _reward_report.get_child_count() == 0:
		_build_rewards()
	_end_summary.hide()
	_reward_report.show()
	_reward_back.grab_focus()


func _move_reward_focus(direction: int) -> void:
	# 화면 밖의 장비도 목록 순서대로 선택하고 해당 행까지 스크롤한다.
	var controls: Array[Button] = []
	for uid in _reward_compare_buttons:
		controls.append(_reward_compare_buttons[uid])
		if is_instance_valid(_open_comparison) and _open_comparison.get_meta("uid") == uid:
			for row in _open_comparison.get_children():
				for child in row.get_children():
					if child is Button and not child.disabled:
						controls.append(child)
	if controls.is_empty():
		_reward_scroll.scroll_vertical += direction * 64
		return
	var focused := get_viewport().gui_get_focus_owner()
	var index := controls.find(focused)
	if index < 0:
		index = controls.size() if direction < 0 else -1
	index += direction
	if index < 0:
		_reward_scroll.scroll_vertical = 0
	elif index >= controls.size():
		_reward_back.grab_focus()
	else:
		controls[index].grab_focus()


func _reward_line(text: String, size: int, color: Color) -> Label:
	var label := UIKit.label(text, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward_report.add_child(label)
	return label


func _build_rewards() -> void:
	var rewards := Game.last_rewards
	_reward_compare_buttons.clear()
	_reward_focus_uid = ""
	_open_comparison = null
	_reward_line("전투 보상  ·  지급 완료", 28, UIKit.GOLD)
	_reward_line("달빛 조각 +%d     다이아 +%d" % [rewards.get("shards", 0), rewards.get("diamonds", 0)], 22, UIKit.CREAM)
	var victory_bonus := int(rewards.get("victory_shards", 0))
	var boss_bonus := int(rewards.get("boss_shards", 0))
	var defeated := int(rewards.get("boss_count", 0))
	var journal_bonus := int(rewards.get("journal_shards", 0))
	var base := int(rewards.get("shards", 0)) - victory_bonus - boss_bonus - journal_bonus
	var parts := PackedStringArray(["기본 +%d" % base])
	var gear := PackedStringArray(["기본 1개"])
	if rewards.get("victory", false):
		parts.append("승리 +%d" % victory_bonus)
		gear.append("승리 1개")
	if defeated > 0:
		parts.append("보스 %d마리 +%d" % [defeated, boss_bonus])
		gear.append("보스 격파 1개")
	if journal_bonus > 0:
		parts.append("수첩 +%d" % journal_bonus)
	_reward_line("조각  ·  " + "   /   ".join(parts), 16, UIKit.GOLD_L)
	_reward_line("장비  ·  " + "  +  ".join(gear), 16, UIKit.CREAM)
	if rewards.has("luck"):
		_reward_line("장비 1개당  ·  " + _drop_rates(rewards["luck"]), 14, UIKit.MINT)
	if rewards.has("boss_remaining"):
		_reward_line("전투 종료 시 보스 체력 %d%% 남음" % rewards.boss_remaining, 16, UIKit.MUTED)
	var sources: Dictionary = rewards.get("diamond_sources", {})
	var details: Array[String] = []
	for source in sources:
		details.append("%s +%d" % [source, sources[source]])
	if not details.is_empty():
		_reward_line("  ·  ".join(details), 16, UIKit.MINT)
	if rewards.has("chapter_reward"):
		_reward_line("영구 보상  ·  " + String(rewards["chapter_reward"]), 17, UIKit.GOLD)
	elif Game.is_chapter_boss_stage() and not Game.chapter_boss_claimed(Game.current_chapter()):
		_reward_line("재도전 목표  ·  " + Game.chapter_reward_hint(Game.current_chapter()), 16, UIKit.GOLD_L)
	if rewards.get("endless_unlocked", false):
		_reward_line("무한 모드 해금  ·  전선 선택 화면에서 입장", 17, UIKit.MINT)
	var scroll := ScrollContainer.new()
	_reward_scroll = scroll
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reward_report.add_child(scroll)
	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items.alignment = BoxContainer.ALIGNMENT_CENTER
	items.add_theme_constant_override("separation", 10)
	scroll.add_child(items)
	for id in rewards.get("achievement_ids", []):
		var achievement := AchievementData.get_achievement(id)
		if achievement.is_empty():
			continue
		var entry := HBoxContainer.new()
		entry.add_theme_constant_override("separation", 16)
		items.add_child(entry)
		entry.add_child(UIKit.icon(String(achievement["icon"]), 40))
		var title := UIKit.label("업적 달성  ·  " + String(achievement["name"]), 18, UIKit.GOLD)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(title)
		entry.add_child(UIKit.label("다이아 +%d" % AchievementData.DIAMONDS, 17, UIKit.MINT))
	for item in rewards.get("items", []):
		var uid := String(item.get("uid", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		items.add_child(row)
		row.add_child(UIKit.icon(EquipmentData.item_icon(item), 48))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var rarity := String(item.get("rarity", "common"))
		var title := "%s  ·  %s  Lv.%d" % [EquipmentData.rarity_name(rarity), EquipmentData.item_name(item), item.get("level", 1)]
		var name_label := UIKit.label(title, 19, EquipmentData.rarity_color(rarity))
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(name_label)
		var stats := UIKit.label(EquipmentData.stat_summary(item), 16, UIKit.CREAM)
		stats.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(stats)
		var compare := UIKit.button("비교", Vector2(120, 52))
		compare.add_theme_font_size_override("font_size", 18)
		row.add_child(compare)
		_reward_compare_buttons[uid] = compare
		var panel := VBoxContainer.new()
		panel.set_meta("uid", uid)
		panel.add_theme_constant_override("separation", 8)
		panel.hide()
		items.add_child(panel)
		compare.pressed.connect(_toggle_reward_comparison.bind(uid, panel))
	_refresh_reward_buttons()
	var available := 0
	var cheapest := -1
	for upgrade in AltarData.all():
		var id := String(upgrade["id"])
		if Game.altar_level(id) >= int(upgrade["max"]):
			continue
		var cost := Game.altar_cost(id)
		if cheapest < 0 or cost < cheapest:
			cheapest = cost
		if cost <= Game.shards:
			available += 1
	var growth := "제단 강화 완료"
	if available > 0:
		growth = "제단에서 강화 가능한 항목 %d개" % available
	elif cheapest >= 0:
		growth = "다음 제단 강화까지 조각 %d개" % (cheapest - Game.shards)
	var notice := _reward_line("보유 조각 %d  ·  %s" % [Game.shards, growth], 17, UIKit.MINT)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	_reward_report.add_child(actions)
	_reward_back = UIKit.button("결과로", Vector2(200, 56))
	_reward_back.pressed.connect(_toggle_rewards)
	actions.add_child(_reward_back)
	_reward_gear = UIKit.button("장비 관리", Vector2(200, 56))
	_reward_gear.pressed.connect(_open_reward_menu.bind(true, notice))
	actions.add_child(_reward_gear)
	var altar := UIKit.button("제단 강화", Vector2(200, 56))
	altar.pressed.connect(_open_reward_menu.bind(false, notice))
	actions.add_child(altar)


func _open_reward_menu(equipment: bool, notice: Label) -> void:
	Audio.play_click()
	var opened := Game.go_equipment("stage_select", _reward_focus_uid) if equipment else Game.go_altar()
	if not opened:
		notice.text = "%s 화면을 열지 못했습니다. 다시 시도하세요." % ("장비 관리" if equipment else "제단 강화")
		notice.add_theme_color_override("font_color", UIKit.CORAL)


func _refresh_reward_buttons() -> void:
	for uid in _reward_compare_buttons:
		var button: Button = _reward_compare_buttons[uid]
		button.text = GearComparison.item_badge(uid)
		if uid == _reward_focus_uid and not _reward_focus_uid.is_empty():
			button.text = "› " + button.text
		UIKit.apply_tab_style(button, Game.is_item_equipped(uid))


func _close_reward_comparison() -> void:
	if not is_instance_valid(_open_comparison):
		return
	_open_comparison.hide()
	for child in _open_comparison.get_children():
		_open_comparison.remove_child(child)
		child.queue_free()
	_open_comparison = null
	_refresh_reward_buttons()


func _toggle_reward_comparison(uid: String, panel: VBoxContainer) -> void:
	Audio.play_click()
	var closing := panel == _open_comparison
	_close_reward_comparison()
	if closing:
		return
	var item := Game.item_by_uid(uid)
	if item.is_empty():
		return
	_open_comparison = panel
	# 비교를 접거나 장착한 후에도 마지막으로 살펴본 보상을 바로 연다.
	_reward_focus_uid = uid
	_reward_gear.text = "선택 장비 관리"
	_reward_gear.tooltip_text = EquipmentData.item_name(item)
	_refresh_reward_buttons()
	var compare: Button = _reward_compare_buttons[uid]
	compare.text = "접기"
	panel.show()
	GearComparison.build(panel, _reward_scroll, item, _on_reward_equipped)
	_reward_scroll.ensure_control_visible.call_deferred(panel)


func _on_reward_equipped(uid: String) -> void:
	_close_reward_comparison()
	var compare: Button = _reward_compare_buttons[uid]
	compare.grab_focus()


func _toggle_damage_report() -> void:
	if not is_instance_valid(player) or _reward_report.visible:
		return
	Audio.play_click()
	if _damage_report.visible:
		_damage_report.hide()
		_end_summary.show()
		_report_button.grab_focus()
		return
	if _damage_report.get_child_count() == 0:
		_build_analysis_page(3 if not player.fatal_hit.is_empty() and not player.hit_totals.is_empty() else 0)
	_end_summary.hide()
	_damage_report.show()


func _analysis_available(page: int) -> bool:
	match page:
		1: return not player.evolution_marks.is_empty()
		2: return not player.recent_hits.is_empty()
		3: return not player.hit_totals.is_empty()
		4: return not player.synergy_totals.is_empty()
		6: return not player.healing_totals.is_empty()
		7: return not player.target_damage.is_empty()
	return true


func _next_analysis_page(direction: int = 1) -> int:
	var page := posmod(_analysis_page + direction, ANALYSIS_TITLES.size())
	while not _analysis_available(page):
		page = posmod(page + direction, ANALYSIS_TITLES.size())
	return page


func _switch_analysis_page(direction: int = 1) -> void:
	var page := _next_analysis_page(direction)
	if page == _analysis_page:
		return
	Audio.play_click()
	_build_analysis_page(page)


func _clear_analysis() -> void:
	for child in _damage_report.get_children():
		_damage_report.remove_child(child)
		child.queue_free()


func _open_analysis_index() -> void:
	Audio.play_click()
	_clear_analysis()
	_analysis_index_open = true
	var heading := UIKit.label("전투 분석", 30, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var note := UIKit.label("이번 전투에서 기록된 항목을 선택하세요", 17, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_damage_report.add_child(center)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	center.add_child(grid)
	for page in ANALYSIS_TITLES.size():
		if not _analysis_available(page):
			continue
		var caption := String(ANALYSIS_TITLES[page])
		if not _touch_mode:
			caption = "%d  ·  %s" % [page + 1, caption]
		var item := UIKit.button(caption, Vector2(308, 68))
		item.focus_mode = Control.FOCUS_ALL
		UIKit.apply_tab_style(item, page == _analysis_page)
		item.pressed.connect(_select_analysis.bind(page))
		grid.add_child(item)
		if page == _analysis_page:
			item.grab_focus()
	var back := UIKit.button("보고 있던 분석으로", Vector2(300, 56))
	back.pressed.connect(_select_analysis.bind(_analysis_page))
	_damage_report.add_child(back)


func _select_analysis(page: int) -> void:
	if not _analysis_available(page):
		return
	Audio.play_click()
	_build_analysis_page(page)


func _build_analysis_page(page: int) -> void:
	_analysis_index_open = false
	_clear_analysis()
	_analysis_page = page
	if page == 1:
		_build_evolution_report()
	elif page == 2:
		_build_hit_history()
	elif page == 3:
		_build_hit_totals()
	elif page == 4:
		_build_synergy_report()
	elif page == 5:
		_build_contribution_report()
	elif page == 6:
		_build_healing_report()
	elif page == 7:
		_build_target_report()
	else:
		_build_damage_report()
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	_damage_report.add_child(actions)
	var next_page := _next_analysis_page()
	var sortable : bool = page == 0 and player.weapon_levels.size() > 1
	var index_button := UIKit.button("목차" if _touch_mode else "목차 [↑]", Vector2(126, 60))
	index_button.add_theme_font_size_override("font_size", 17)
	index_button.pressed.connect(_open_analysis_index)
	actions.add_child(index_button)
	if sortable:
		var sort_button := UIKit.button("초당 피해순" if _rank_by_rate else "누적 피해순", Vector2(142, 60))
		sort_button.add_theme_font_size_override("font_size", 18)
		sort_button.tooltip_text = "정렬 전환 · 좌우 방향키 / 방향 패드"
		sort_button.pressed.connect(_toggle_weapon_order)
		actions.add_child(sort_button)
	if next_page != page:
		var caption := String(ANALYSIS_TITLES[next_page])
		if not _touch_mode and not sortable:
			caption += "  [Tab / RB]"
		var switch_page := UIKit.button(caption + " ›", Vector2(156 if sortable else 252, 60))
		switch_page.add_theme_font_size_override("font_size", 17)
		switch_page.pressed.connect(_switch_analysis_page)
		actions.add_child(switch_page)
	var back := UIKit.button("결과로 돌아가기", Vector2(194 if sortable else 230, 60))
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_toggle_damage_report)
	actions.add_child(back)


func _evolution_rate(amount: float, duration: float) -> String:
	if duration < 1.0:
		return "1초 미만 / —"
	return "%s / %.1f" % [GameData.format_time(duration), amount / duration]


func _build_evolution_report() -> void:
	var heading := UIKit.label("진화 전후 초당 피해", 30, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var note := UIKit.label("획득부터 진화까지  →  진화부터 전투 종료까지", 17, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 6)
	_damage_report.add_child(rows)
	for id in player.evolution_marks:
		var mark: Dictionary = player.evolution_marks[id]
		var at := float(mark["time"])
		var dealt := float(mark["damage"])
		var before := "기록 없음"
		var before_time := 0.0
		if player.weapon_acquired_at.has(id):
			before_time = at - maxf(player.damage_start, float(player.weapon_acquired_at[id]))
			before = _evolution_rate(dealt, before_time)
		var after_time := Game.time - at
		var after_damage := float(player.weapon_damage.get(id, 0.0)) - dealt
		var after := _evolution_rate(after_damage, after_time)
		var info: Dictionary = GameData.EVOLUTIONS[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		rows.add_child(row)
		row.add_child(UIKit.icon(String(info["icon"]), 32))
		var title := UIKit.label(String(info["name"]), 18, UIKit.CREAM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(title)
		row.add_child(UIKit.label(before, 17, UIKit.MUTED))
		row.add_child(UIKit.label("→", 17, UIKit.GOLD))
		var result := UIKit.label(after, 17, UIKit.MINT)
		result.custom_minimum_size.x = 146
		result.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(result)
		var change := UIKit.label("—", 16, UIKit.MUTED)
		change.custom_minimum_size.x = 86
		change.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if before_time >= 1.0 and after_time >= 1.0 and dealt > 0.0:
			var percent := roundf((after_damage / after_time / (dealt / before_time) - 1.0) * 1000.0) / 10.0
			change.text = ("+" if percent > 0.0 else "") + String.num(percent, 1) + "%"
			if percent != 0.0:
				change.add_theme_color_override("font_color", UIKit.MINT if percent > 0.0 else UIKit.CORAL)
		row.add_child(change)
	var tip := UIKit.label("구간 시간 / 초당 피해  ·  증감률에는 적 수와 다른 강화 효과도 반영됩니다", 16, UIKit.MUTED)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(tip)


func _build_synergy_report() -> void:
	var totals: Dictionary = player.synergy_totals
	var combos := []
	var tracked := 0.0
	for combo in GameData.STATUS_SYNERGIES:
		var key := GameData.synergy_key(combo)
		if totals.has(key):
			var entry: Dictionary = totals[key]
			tracked += float(entry["damage"])
			combos.append({"info": combo, "count": entry["count"], "damage": entry["damage"]})
	combos.sort_custom(func(a, b): return a["damage"] > b["damage"])
	var heading := UIKit.label("속성 연계 피해  %.1f" % tracked, 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var note := UIKit.label("조합별 발동 횟수  /  실제 피해  /  기록된 연계 피해 중 비중", 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 10)
	_damage_report.add_child(rows)
	for entry in combos:
		var combo: Dictionary = entry["info"]
		_add_hit_total_row(rows, combo["name"], entry["count"], entry["damage"], tracked, combo["color"])
	var previous := float(player.weapon_damage.get("synergy", 0.0)) - tracked
	var footer := "한 번에 여러 적을 맞혀도 발동 횟수는 한 번으로 계산합니다."
	if previous > 0.05:
		footer = "조합 기록이 없는 이전 피해 %.1f는 이 화면의 합계에서 제외했습니다." % previous
	var tip := UIKit.label(footer, 16, UIKit.MUTED)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(tip)


func _move_hit_focus(direction: int) -> void:
	if player.hit_totals.size() < 2:
		return
	_hit_focus = posmod(_hit_focus + direction, player.hit_totals.size())
	Audio.play_click()
	_build_analysis_page(3)


func _build_hit_totals() -> void:
	var totals: Dictionary = player.hit_totals
	var attacks := totals.keys()
	attacks.sort_custom(func(a, b):
		if totals[a]["loss"] == totals[b]["loss"]:
			return a < b
		return totals[a]["loss"] > totals[b]["loss"])
	var fatal: Dictionary = player.fatal_hit
	var fatal_index := attacks.find(fatal.get("attack")) if not fatal.is_empty() else -1
	# 첫 진입 때만 패배한 공격을 선택하고 이후에는 사용자가 넘긴 위치를 유지한다.
	if _hit_focus < 0:
		_hit_focus = maxi(0, fatal_index)
	var total := 0.0
	var count := 0
	for attack in attacks:
		total += float(totals[attack]["loss"])
		count += int(totals[attack]["count"])
	var heading := UIKit.label("피격 %d회  ·  체력 손실 %.1f" % [count, total], 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var scope := "일부 기록만 집계" if player.partial_hit_totals else "전투 전체"
	var note := UIKit.label(scope + "  ·  공격별 피격 횟수 / 잃은 체력 / 비중", 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 9)
	_damage_report.add_child(rows)
	# 한 화면에 다섯 줄을 유지하되 비중은 전체 체력 손실을 기준으로 계산한다.
	var start := clampi(_hit_focus - 2, 0, maxi(0, attacks.size() - 5))
	for i in range(start, mini(start + 5, attacks.size())):
		var attack := String(attacks[i])
		var hits := int(totals[attack]["count"])
		var loss := float(totals[attack]["loss"])
		var name_text := attack if not attack.is_empty() else "미분류"
		var prefix := "› " if i == _hit_focus else ""
		if i == fatal_index:
			prefix += "패배 · "
		_add_hit_total_row(rows, prefix + name_text, hits, loss, total, UIKit.MINT if i == _hit_focus else UIKit.GOLD)
	var selected := String(attacks[_hit_focus])
	var guide := HBoxContainer.new()
	guide.add_theme_constant_override("separation", 10)
	_damage_report.add_child(guide)
	for direction in [-1, 1]:
		var arrow := UIKit.button("‹" if direction < 0 else "›", Vector2(64, 64))
		arrow.visible = attacks.size() > 1
		arrow.pressed.connect(_move_hit_focus.bind(direction))
		guide.add_child(arrow)
	var advice := _avoidance_tip(selected) if not selected.is_empty() else "공격 정보가 남아 있지 않습니다."
	if _hit_focus == fatal_index:
		advice = _hit_advice(fatal, not _hit_skills(fatal).is_empty())
	var tip := UIKit.label("%d/%d  %s  ·  %s" % [_hit_focus + 1, attacks.size(), selected if not selected.is_empty() else "미분류", advice], 17, UIKit.MINT)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_child(tip)
	guide.move_child(tip, 1)


func _add_hit_total_row(rows: VBoxContainer, attack: String, hits: int, loss: float, total: float, tint: Color) -> void:
	var share := loss * 100.0 / total if total > 0.0 else 0.0
	var count_text := "%d회   /   " % hits if hits > 0 else ""
	_add_analysis_bar(rows, attack, share, count_text + "%.1f   /   %.1f%%" % [loss, share], tint)


func _add_analysis_bar(rows: VBoxContainer, caption: String, share: float, summary: String, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	rows.add_child(row)
	var title := UIKit.label(caption, 18, tint)
	title.custom_minimum_size.x = 140
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 14
	bar.add_theme_stylebox_override("background", UIKit.style(UIKit.BORDER, UIKit.BORDER, 0, 0))
	bar.add_theme_stylebox_override("fill", UIKit.style(tint, tint, 0, 0))
	bar.step = 0.0
	bar.value = share
	row.add_child(bar)
	var value := UIKit.label(summary, 17, UIKit.CREAM)
	value.custom_minimum_size.x = 244
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)


func _toggle_hit_defense() -> void:
	_show_hit_defense = not _show_hit_defense
	Audio.play_click()
	_build_analysis_page(2)


func _hit_defense_detail(hit: Dictionary) -> String:
	var incoming = hit.get("incoming")
	var defense = hit.get("armor")
	var damage := float(hit.damage)
	var hp := float(hit.hp)
	var parts := PackedStringArray()
	# 당시 방어력이 없는 구버전 기록은 현재 장비 수치로 대체하지 않는다.
	if (defense is float or defense is int) and is_finite(defense):
		parts.append("방어 %.1f" % defense)
	var known: bool = (incoming is float or incoming is int) and is_finite(incoming) and incoming > 0.0
	if known:
		parts.append("방어 전 %.1f · 경감 %.1f" % [incoming, maxf(0.0, incoming - damage)])
	else:
		parts.append("방어 전 피해 기록 없음")
	if damage >= hp:
		# 체력이 피해와 같아도 소진되므로 정수 단위로 한 단계 더 필요하다.
		var extra := floori(damage - hp) + 1
		parts.append("생존에 체력 +%d" % extra)
		if hp <= 1.0:
			parts.append("최소 피해 1")
		elif known and incoming >= damage:
			parts.append("또는 방어 +%d" % extra)
	else:
		parts.append("피격 후 체력 " + ("<0.1" if hp - damage < 0.1 else String.num(hp - damage, 1)))
	return "  ·  ".join(parts)


func _build_hit_history() -> void:
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 22)
	_damage_report.add_child(header)
	var heading := UIKit.label("피격별 방어 효과" if _show_hit_defense else "최근 피격 기록", 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(heading)
	var caption := "회피 조언" if _show_hit_defense else "방어 효과"
	var toggle := UIKit.button(caption if _touch_mode else caption + "  [← →]", Vector2(180, 48))
	toggle.add_theme_font_size_override("font_size", 17)
	toggle.pressed.connect(_toggle_hit_defense)
	header.add_child(toggle)
	var description := "최근 순  ·  시간  /  공격 방향  /  피격 전 체력  /  방어 적용 후 피해"
	if _show_hit_defense:
		description = "해당 공격 한 번을 버티는 데 필요한 추가 수치 · 정수 단위 · 부활 제외"
	var note := UIKit.label(description, 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 10)
	_damage_report.add_child(rows)
	for i in range(player.recent_hits.size() - 1, -1, -1):
		var hit: Dictionary = player.recent_hits[i]
		var attack := String(hit["attack"])
		var source := String(hit["attacker"])
		if not attack.is_empty():
			source = attack if source.is_empty() else source + " · " + attack
		var outcome := ""
		if hit["revived"]:
			outcome = "  ·  부활"
		elif hit["damage"] >= hit["hp"]:
			outcome = "  ·  패배"
		var line := HBoxContainer.new()
		rows.add_child(line)
		var summary := _hit_direction_prefix(hit) + (source if not source.is_empty() else "피격")
		var title := UIKit.label("%s   %s" % [GameData.format_time(hit["time"]), summary], 18, UIKit.CREAM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(title)
		var value := UIKit.label("체력 %.1f   /   피해 %.1f%s" % [hit["hp"], hit["damage"], outcome], 17, UIKit.MINT if hit["revived"] else UIKit.CORAL)
		line.add_child(value)
		var context := HBoxContainer.new()
		context.add_theme_constant_override("separation", 12)
		rows.add_child(context)
		if _show_hit_defense:
			context.add_child(UIKit.label(_hit_defense_detail(hit), 15, UIKit.GOLD_L))
			continue
		var skills := _hit_skills(hit)
		if not skills.is_empty():
			context.add_child(UIKit.label(skills, 15, UIKit.GOLD_L))
		var tip := UIKit.label(_hit_advice(hit, not skills.is_empty()), 15, UIKit.MUTED)
		tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		context.add_child(tip)


func _toggle_weapon_order() -> void:
	if player.weapon_levels.size() < 2:
		return
	_rank_by_rate = not _rank_by_rate
	Audio.play_click()
	_build_analysis_page(0)


func _build_healing_report() -> void:
	var labels := {
		"life_circuit": GameData.EVOLUTIONS["chain"]["name"],
		"moonlight_tempest": GameData.EVOLUTIONS["blades"]["name"],
		"companion": "동료", "regen": "자동 회복", "heart": "하트", "card": "달빛 회복",
	}
	var totals: Dictionary = player.healing_totals
	var applied := 0.0
	var excess := 0.0
	for entry in totals.values():
		applied += float(entry.applied)
		excess += float(entry.excess)
	var heading := UIKit.label("실제 회복 %.1f  ·  초과 %.1f" % [applied, excess], 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var scope := "전투 전체" if player.healing_start <= 0.0 else "%s부터 집계" % GameData.format_time(player.healing_start)
	var note := UIKit.label(scope + "  ·  발동 횟수 / 실제 회복 / 최대 체력 초과분 / 적용률", 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 14)
	_damage_report.add_child(rows)
	for source in Player.HEAL_SOURCES:
		if not totals.has(source):
			continue
		var entry: Dictionary = totals[source]
		var amount := float(entry.applied)
		var lost := float(entry.excess)
		var ratio := 100.0 * amount / (amount + lost) if amount + lost > 0.0 else 0.0
		var count := "%d회" % entry.triggers if entry.has("triggers") else "—"
		_add_analysis_bar(rows, labels[source], ratio, "%s  /  %.1f  /  %.1f  /  %.1f%%" % [count, amount, lost, ratio], UIKit.MINT)
	var note_fx := UIKit.label("발동한 회복 효과만 집계합니다. 부활과 최대 체력 증가는 제외됩니다.", 16, UIKit.MUTED)
	note_fx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note_fx)


func _build_contribution_report() -> void:
	var damage: Dictionary = player.weapon_damage
	var amounts := {"무기 합계": 0.0}
	for id in GameData.WEAPONS:
		amounts["무기 합계"] += float(damage.get(id, 0.0))
	var labels := {
		"ultimate": "궁극기 폭발", "ultimate_strike": "궁극기 후속타", "nova": "달빛 폭발",
		"companion": "동료", "synergy": "속성 연계", "cover_burst": "엄폐물 폭발",
	}
	for id in labels:
		amounts[labels[id]] = float(damage.get(id, 0.0))
	var total := 0.0
	for amount in amounts.values():
		total += float(amount)
	var heading := UIKit.label("전투 기여도  ·  기록된 피해 %d" % roundi(total), 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var scope := "적의 실제 체력 손실  /  기록된 피해 중 비중"
	if player.skill_damage_start > 0.0:
		scope = "이전 저장 기록  ·  궁극기와 달빛 폭발은 %s부터 집계" % GameData.format_time(player.skill_damage_start)
	var note := UIKit.label(scope, 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 10)
	_damage_report.add_child(rows)
	var sources := amounts.keys()
	sources.sort_custom(func(a, b): return amounts[a] > amounts[b] if amounts[a] != amounts[b] else a < b)
	for source in sources:
		var amount := float(amounts[source])
		var tint := UIKit.MUTED if amount == 0.0 else (UIKit.GOLD if source == sources[0] else UIKit.MINT)
		_add_hit_total_row(rows, source, 0, amount, total, tint)
	var support_text := "동료 회복 %.1f  ·  소환 차단 %d회" % [player.companion_healing, player.summons_blocked]
	var support := UIKit.label(_ultimate_summary() + "\n" + support_text, 17, UIKit.GOLD_L)
	support.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(support)


func _build_target_report() -> void:
	var damage: Dictionary = player.target_damage
	var bosses := 0.0
	var normal := 0.0
	for entry in damage.values():
		bosses += float(entry.boss)
		normal += float(entry.normal)
	var heading := UIKit.label("보스 %d  ·  일반 적 %d" % [roundi(bosses), roundi(normal)], 28, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var scope := "전투 전체" if player.target_damage_start <= 0.0 else "%s부터 집계" % GameData.format_time(player.target_damage_start)
	var note := UIKit.label(scope + "  ·  중간 보스 포함  ·  진화 전후 무기 피해 합산", 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 10)
	_damage_report.add_child(rows)
	var ids := damage.keys()
	ids.sort_custom(func(a, b):
		if damage[a].boss != damage[b].boss:
			return damage[a].boss > damage[b].boss
		return damage[a].normal > damage[b].normal if damage[a].normal != damage[b].normal else a < b)
	for id in ids:
		var info: Dictionary = GameData.EVOLUTIONS[id] if player.evolutions.has(id) else GameData.WEAPONS[id]
		var boss_loss := float(damage[id].boss)
		var normal_loss := float(damage[id].normal)
		var boss_share := 100.0 * boss_loss / bosses if bosses > 0.0 else 0.0
		var normal_share := 100.0 * normal_loss / normal if normal > 0.0 else 0.0
		var left := "%d (%.1f%%)" % [roundi(boss_loss), boss_share] if bosses > 0.0 else "—"
		var right := "%d (%.1f%%)" % [roundi(normal_loss), normal_share] if normal > 0.0 else "—"
		_add_analysis_bar(rows, info.name, boss_share if bosses > 0.0 else normal_share, left + "  /  " + right, info.color)
	var focus := "보스" if bosses > 0.0 else "일반 적"
	var legend := UIKit.label("보스 피해(비중)  /  일반 적 피해(비중)  ·  막대는 %s 피해 비중" % focus, 16, UIKit.MUTED)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(legend)


func _build_damage_report() -> void:
	var damage: Dictionary = player.weapon_damage
	var ids: Array = player.weapon_levels.keys()
	var durations := {}
	var rates := {}
	var peak := 0.0
	var total := 0.0
	for id in ids:
		var amount := float(damage.get(id, 0))
		total += amount
		if player.weapon_acquired_at.has(id):
			var span := maxf(0.0, Game.time - maxf(player.damage_start, float(player.weapon_acquired_at[id])))
			durations[id] = span
			if span >= 1.0:
				rates[id] = amount / span
				peak = maxf(peak, rates[id])
	ids.sort_custom(func(a, b):
		if _rank_by_rate and rates.get(a, -1.0) != rates.get(b, -1.0):
			return rates.get(a, -1.0) > rates.get(b, -1.0)
		if damage.get(a, 0) == damage.get(b, 0):
			return a < b
		return damage.get(a, 0) > damage.get(b, 0))
	var heading := UIKit.label("무기 피해량   %d" % roundi(total), 30, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(heading)
	var note := UIKit.label("진화 전후 합산  ·  무기 공격으로 감소한 적 체력 기준", 17, UIKit.MUTED)
	if player.damage_start > 0.0:
		note.text = "%s 이어하기 이후의 무기 피해만 집계  ·  진화 전후 합산" % GameData.format_time(player.damage_start)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(note)
	var skill_damage := float(damage.get("ultimate", 0.0)) + float(damage.get("ultimate_strike", 0.0))
	if skill_damage > 0.0 or float(damage.get("nova", 0.0)) > 0.0:
		var summary := UIKit.label("궁극기 %.1f  ·  달빛 폭발 %.1f  ·  무기 합계에서 제외" % [skill_damage, damage.get("nova", 0.0)], 16, UIKit.GOLD_L)
		summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_damage_report.add_child(summary)
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 5)
	_damage_report.add_child(rows)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	rows.add_child(columns)
	var weapon_header := UIKit.label("무기  ·  막대는 최고 초당 피해 대비" if _rank_by_rate else "무기  ·  막대는 누적 피해 비중", 15, UIKit.MUTED)
	weapon_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(weapon_header)
	var rate_header := UIKit.label("집계 시간 / 초당 피해", 16, UIKit.GOLD if _rank_by_rate else UIKit.MUTED)
	rate_header.custom_minimum_size.x = 146
	rate_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	columns.add_child(rate_header)
	var total_header := UIKit.label("누적 피해 / 비중", 16, UIKit.MUTED if _rank_by_rate else UIKit.GOLD)
	total_header.custom_minimum_size.x = 172
	total_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	columns.add_child(total_header)
	for id in ids:
		var evolved: bool = player.evolutions.has(id)
		var info: Dictionary = GameData.EVOLUTIONS[id] if evolved else GameData.WEAPONS[id]
		var amount := float(damage.get(id, 0))
		var share := amount / total if total > 0 else 0.0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		rows.add_child(row)
		row.add_child(UIKit.icon(String(info["icon"]), 32))
		var rank := "진화" if evolved else "Lv.%d" % int(player.weapon_levels[id])
		var kills := int(player.weapon_kills.get(id, 0))
		var title := UIKit.label("%s  %s  ·  %d킬" % [info["name"], rank, kills], 16, UIKit.GOLD if evolved else UIKit.CREAM)
		title.custom_minimum_size.x = 216
		row.add_child(title)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 14
		bar.add_theme_stylebox_override("background", UIKit.style(UIKit.BORDER, UIKit.BORDER, 0, 0))
		bar.add_theme_stylebox_override("fill", UIKit.style(info["color"], info["color"], 0, 0))
		bar.step = 0.0
		bar.value = share * 100.0
		if _rank_by_rate:
			bar.value = float(rates.get(id, 0.0)) * 100.0 / peak if peak > 0.0 else 0.0
		row.add_child(bar)
		var rate := UIKit.label("기록 없음", 17, UIKit.MUTED)
		rate.custom_minimum_size.x = 146
		rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if durations.has(id):
			rate.text = "%s / %s" % [GameData.format_time(durations[id]), "%.1f" % rates[id] if rates.has(id) else "—"]
			rate.add_theme_color_override("font_color", UIKit.MINT)
		row.add_child(rate)
		var value := UIKit.label("%d   %.1f%%" % [roundi(amount), share * 100.0], 18, UIKit.CREAM)
		value.custom_minimum_size.x = 172
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
	var tip := UIKit.label(_next_evolution_tip(), 19, UIKit.MINT)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_report.add_child(tip)


func _next_evolution_tip() -> String:
	var best := 2147483647
	var tip := "보유 무기 진화 완료" if not player.weapon_levels.is_empty() else "이번 전투에는 장착한 무기가 없습니다"
	for id in player.weapon_levels:
		if player.evolutions.has(id) or not GameData.EVOLUTIONS.has(id):
			continue
		var evo: Dictionary = GameData.EVOLUTIONS[id]
		var weapon: Dictionary = GameData.WEAPONS[id]
		var passive: String = evo["passive"]
		var w := maxi(0, int(weapon["max_level"]) - int(player.weapon_levels[id]))
		var p := maxi(0, int(evo["passive_level"]) - int(player.passive_levels.get(passive, 0)))
		if w + p >= best:
			continue
		best = w + p
		var needs: Array[String] = []
		if w > 0:
			needs.append("%s +%d" % [weapon["name"], w])
		if p > 0:
			needs.append("%s +%d" % [GameData.PASSIVES[passive]["name"], p])
		tip = "%s 진화 조건 충족" % evo["name"] if needs.is_empty() else "진화까지 남은 강화  ·  %s → %s" % ["  /  ".join(needs), evo["name"]]
		if player.banned.has(id) or (p > 0 and player.banned.has(passive)):
			tip = "다음 도전에서는 %s와 %s 유지 → %s" % [weapon["name"], GameData.PASSIVES[passive]["name"], evo["name"]]
	return tip


func _hit_direction_prefix(hit: Dictionary) -> String:
	var sector = hit.get("direction")
	if not sector is int or sector < 0 or sector >= 8:
		return ""
	return "%s · " % DIRECTIONS[sector]


func _celebrate() -> void:
	var id := String(Game.selected_character)
	var bear := Sprite2D.new()
	bear.texture = load(CharacterData.sheet(id))
	bear.hframes = 4
	bear.vframes = 5
	bear.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bear.material = CharacterData.face_material(CharacterData.Face.SMILE)
	bear.scale = Vector2.ONE * (68.0 / bear.get_rect().size.y)
	bear.position = Vector2(-52, 32)
	end_icon.add_child(bear)
	var motion := Settings.animation_scale_value()
	if motion <= 0.0:
		return
	# 각 달곰은 다른 박자와 높이로 트로피 옆에서 춤춘다.
	var style := CharacterData.ORDER.find(id)
	var dance := bear.create_tween().set_loops(3).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	dance.set_speed_scale([1.0, 1.3, 0.82, 1.18, 0.93][style])
	var turn := float([0.14, 0.28, 0.06, 0.19, 0.32][style]) * motion
	var jump := float([12, 9, 6, 16, 4][style]) * motion
	for side in [-1.0, 1.0]:
		dance.tween_property(bear, "position:y", 32.0 - jump, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		dance.parallel().tween_property(bear, "rotation", turn * side, 0.18)
		dance.tween_property(bear, "position:y", 32.0, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		dance.parallel().tween_property(bear, "rotation", 0.0, 0.19)


func _show_fatal_hit(victory: bool) -> void:
	var hit: Dictionary = player.fatal_hit if not victory and is_instance_valid(player) else {}
	var attack := String(hit.get("attack", ""))
	_fatal_panel.visible = not attack.is_empty()
	end_icon.get_parent().visible = attack.is_empty()
	if attack.is_empty():
		return
	var attacker := String(hit.get("attacker", ""))
	var source := attack if attacker.is_empty() else "%s · %s" % [attacker, attack]
	_fatal_summary.text = "%s%s   |   체력 %.1f   ·   피해 %.1f" % [_hit_direction_prefix(hit), source, hit["hp"], hit["damage"]]
	_fatal_skills.text = _hit_skills(hit)
	_fatal_tip.text = _hit_advice(hit, not _fatal_skills.text.is_empty())


func _hit_skills(hit: Dictionary) -> String:
	# 구버전 기록은 현재 기술 상태로 채우지 않는다.
	var left = hit.get("ultimate_left")
	var wait = hit.get("dash_cd")
	if not left is int or left < 0 or not wait is float or not is_finite(wait) or wait < 0.0:
		return ""
	var dash := "대시 준비"
	if wait > 0.0:
		var label := "대시 예약" if hit.get("dash_queued", false) else "대시 대기"
		dash = "%s %.2f초" % [label, ceilf(wait * 100.0) / 100.0]
	var ultimate := "궁극기 준비" if left == 0 else "궁극기까지 %d처치" % left
	return "%s · %s" % [dash, ultimate]


func _hit_advice(hit: Dictionary, skills_known: bool) -> String:
	var attack := String(hit.get("attack", ""))
	if attack.is_empty():
		return "공격 정보 없음"
	if not skills_known or hit.dash_cd <= 0.0:
		return _avoidance_tip(attack)
	if hit.ultimate_left == 0:
		return "대시 대기 중에는 궁극기로 %.1f초간 무적이 돼요." % Player.ULTIMATE_GUARD
	if hit.get("dash_queued", false):
		return "예약한 대시가 발동하기 전까지는 계속 이동하세요."
	match attack:
		"심장 파동", "내려찍기", "자폭":
			return "경고 원 밖으로 이동하세요. 화살표가 보이면 따라가세요."
		"접촉":
			return "포위되기 전에 적이 적은 쪽으로 거리를 벌리세요."
		_:
			return _avoidance_tip(attack, false)


func _avoidance_tip(attack: String, dash_ready := true) -> String:
	var chapter := GameData.chapter_boss_for_stage(Game.stage_id)
	if not chapter.is_empty():
		var skill: Dictionary = chapter["skill"]
		var skill_name := String(skill["name"])
		if attack == skill_name:
			if skill["type"] == "fan" and not dash_ready:
				return "조준이 끝나면 옆으로 이동해 부채꼴 밖으로 벗어나세요."
			return GameData.boss_advice(String(skill["type"]))
		if skill["type"] == "beam":
			if attack == skill_name + " 광선":
				return "탄막을 피할 때 광선 예고선을 따라가지 말고 직각으로 빠져나가세요."
			if attack == skill_name + " 탄막":
				return "조준선을 벗어난 뒤에도 원형 탄막이 지나갈 때까지 빈틈을 유지하세요."
	match attack:
		"돌진":
			return "화살표가 나타나면 돌진 경로 옆으로 빠져나가세요."
		"지중 출현":
			return "땅에서 적이 나오기 전에 발이 경고 원 밖으로 나가도록 이동하세요."
		"광선":
			return "광선은 엄폐물을 관통해요. 조준선과 직각으로 이동하세요."
		"심장 파동", "내려찍기":
			return "경고 원이 차기 전에 다른 공격과 겹치지 않는 쪽으로 대시하세요."
		"자폭":
			return "폭발 직전에는 적이 멈춰요. 경고 원 밖으로 벗어나세요."
		"접촉":
			return "적이 둘러싸기 전에 빈 공간을 향해 움직이고, 갇히면 대시로 빠져나가세요."
		"낙하탄":
			return "위에서 떨어지는 탄환 사이의 빈 곳으로 좌우로 이동하세요."
		"나선 탄막":
			return "보스와 거리를 벌린 뒤 탄환 사이의 빈 곳을 따라 돌아가세요."
		"산성탄":
			return "조준선 옆으로 피하세요. 선 끝의 가로 표시는 엄폐물에 막히는 지점이에요."
		"원형 탄막":
			return "발사원에서 멀어질수록 탄 사이가 벌어져요. 빈틈으로 이동하세요."
		"부채꼴 탄막":
			return "발사 순간 옆으로 이동하세요. 거리가 멀수록 탄환 사이가 넓어져요."
		_:
			return "탄환 사이의 틈으로 이동하고, 길이 막힐 때 대시하세요." if dash_ready else "탄환 사이의 넓은 틈으로 미리 이동하세요."


func request_settlement_exit() -> void:
	# 결과 연출이 끝나기 전에 창을 닫아도 종료 확인을 건너뛰지 않는다.
	_settlement_exit_requested = true
	if is_instance_valid(_settlement_leave):
		_settlement_leave.button_pressed = true


func cancel_settlement_exit() -> bool:
	if not _settlement_exit_requested:
		return false
	_settlement_exit_requested = false
	if is_instance_valid(_settlement_leave):
		_settlement_leave.button_pressed = false
	return true


func _finish_save_retry(panel: VBoxContainer) -> void:
	_settlement_exit_requested = false
	_settlement_leave = null
	panel.hide()
	panel.queue_free()
	_end_summary.show()
	_reward_button.grab_focus()


func _show_save_retry() -> void:
	_end_summary.hide()
	var panel := VBoxContainer.new()
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_theme_constant_override("separation", 20)
	_end_panel.add_child(panel)
	var heading := UIKit.label("전투 결과를 저장하지 못했습니다", 26, UIKit.GOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(heading)
	var summary := UIKit.label(end_reward.text, 19, UIKit.MINT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(summary)
	var guidance := "저장 공간을 확보한 뒤 다시 시도하세요.\n재시도해도 보상은 바뀌지 않습니다."
	var notice := UIKit.label(guidance, 18, UIKit.CREAM)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(notice)
	var retry := UIKit.button("다시 저장", Vector2(360, 62))
	retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(retry)
	var leave := UIKit.button("저장하지 않고 종료", Vector2(360, 56))
	_settlement_leave = leave
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leave.add_theme_font_size_override("font_size", 17)
	panel.add_child(leave)
	# 종료 요청과 최종 포기를 분리해 같은 위치를 연속으로 눌러도 보상을 잃지 않게 한다.
	var confirm := UIKit.button("이번 결과와 보상을 포기하고 종료", Vector2(360, 56))
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	confirm.add_theme_font_size_override("font_size", 17)
	confirm.add_theme_color_override("font_color", UIKit.CORAL)
	confirm.hide()
	var confirm_slot := Control.new()
	confirm_slot.custom_minimum_size = Vector2(360, 56)
	confirm_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(confirm_slot)
	confirm_slot.add_child(confirm)
	confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	leave.toggle_mode = true
	leave.toggled.connect(func(armed: bool):
		_settlement_exit_requested = armed
		confirm.visible = armed
		leave.text = "종료 취소" if armed else "저장하지 않고 종료"
		notice.text = "종료하면 이번 결과와 보상이 사라집니다.\n이전 저장 기록이 있을 때만 이어할 수 있습니다." if armed else guidance
		notice.add_theme_color_override("font_color", UIKit.CORAL if armed else UIKit.CREAM)
		if not retry.disabled:
			retry.grab_focus()
	)
	confirm.pressed.connect(func():
		if not Game.settlement_pending or not _settlement_exit_requested or Audio.interrupted:
			return
		confirm.disabled = true
		leave.disabled = true
		retry.disabled = true
		Audio.quit_game()
	)
	Game.settlement_saved.connect(_finish_save_retry.bind(panel), CONNECT_ONE_SHOT)
	retry.pressed.connect(func():
		retry.disabled = true
		if not Game.save_run_result():
			cancel_settlement_exit()
			notice.text = "저장에 다시 실패했습니다.\n저장 공간과 쓰기 권한을 확인하세요."
			notice.add_theme_color_override("font_color", UIKit.CORAL)
			retry.disabled = false
			retry.grab_focus()
			return
		Audio.play_click()
	)
	retry.grab_focus()
	if _settlement_exit_requested:
		request_settlement_exit()


func show_end(victory: bool, boss_killed: bool = false) -> void:
	_hit_focus = -1
	_analysis_index_open = false
	_rank_by_rate = false
	_show_hit_defense = false
	_reward_report.hide()
	for child in _reward_report.get_children():
		_reward_report.remove_child(child)
		child.queue_free()
	_damage_report.hide()
	_end_summary.show()
	_clear_analysis()
	_end_visible = true
	_levelup_visible = false
	_pause_visible = false
	_relic_visible = false
	levelup_root.visible = false
	relic_root.visible = false
	pause_root.visible = false
	root.visible = true
	dim.visible = true
	_backdrop.visible = true
	end_root.visible = true
	levelup_hint.visible = false
	_set_hud_visible(false)
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Audio.duck_music(true)
	var stage := Game.stage_data()
	var diff := Game.difficulty_data()
	var next := GameData.next_stage_id(Game.stage_id)
	var endless := Game.is_endless()
	var daily := Game.is_daily()
	_end_has_next = victory and not endless and not daily and next != "" and Game.is_stage_unlocked(next)
	_easier_diff = ""
	var rank := GameData.DIFFICULTY_ORDER.find(Game.difficulty_id)
	if not victory and not endless and not daily and rank > 0:
		_easier_diff = GameData.DIFFICULTY_ORDER[rank - 1]
	_next_button.visible = _end_has_next or not _easier_diff.is_empty()
	if _end_has_next:
		_next_button.text = "다음 %s" % GameData.stage(next)["stage_label"]
	elif not _easier_diff.is_empty():
		_next_button.text = "%s 재도전" % GameData.difficulty(_easier_diff)["name"]
	if not daily and not endless:
		_retry_button.text = "%s 재도전" % diff["name"]
	UIKit.apply_tab_style(_next_button, _end_has_next)
	UIKit.apply_tab_style(_retry_button, not _end_has_next)
	if endless:
		end_title.text = "생존 신기록!" if Game.last_rewards.get("endless_best", false) else "무한 모드 종료"
		end_title.add_theme_color_override("font_color", UIKit.GOLD)
		end_sub.text = "%s · 보스 %d마리 격파" % [String(stage["short"]), Game.endless_boss_kills]
		end_icon.texture = load("res://assets/art/ui/icon_trophy.png")
		_end_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.047, 0.075, 0.114, 0.98), UIKit.GOLD, 2, 30))
	elif daily:
		end_title.text = "일일 도전 종료"
		if victory:
			end_title.text = "보스 격파!" if boss_killed else "생존 승리!"
		end_title.add_theme_color_override("font_color", UIKit.GOLD if victory else UIKit.CORAL)
		var mod: Dictionary = Game.daily_info.get("modifier", {})
		end_sub.text = "일일 도전 · %s · %s · %s" % [String(stage["short"]), String(diff["name"]), String(mod.get("name", ""))]
		end_icon.texture = load("res://assets/art/ui/icon_trophy.png" if victory else "res://assets/art/ui/icon_alien.png")
		_end_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.047, 0.075, 0.114, 0.98), UIKit.GOLD if victory else UIKit.CORAL.darkened(0.25), 2, 30))
	elif victory:
		if next == "":
			end_title.text = "지구를 지켜냈다!"
			end_title.add_theme_color_override("font_color", UIKit.GOLD)
			end_sub.text = "새벽이 밝았다 · 지구는 살아남았다"
		else:
			end_title.text = "전선 확보!"
			end_title.add_theme_color_override("font_color", UIKit.GOLD)
			end_sub.text = "%s · 생존 승리" % String(stage["short"])
		if boss_killed:
			var boss_name := GameData.chapter_boss_name(Game.stage_id)
			if boss_name.is_empty():
				boss_name = String(GameData.ENEMIES[stage["boss"]]["name"])
			end_sub.text = "%s  ·  %s 격파" % [stage["stage_label"], boss_name]
		elif Game.is_chapter_boss_stage() and not Game.chapter_boss_claimed(stage.chapter):
			end_sub.text = "%s 생존 클리어  ·  보스를 격파하면 영구 보상 획득" % stage.stage_label
			_retry_button.tooltip_text = "전선 처음부터 재도전\n" + Game.chapter_reward_hint(stage.chapter)
		end_icon.texture = load("res://assets/art/ui/icon_trophy.png")
		_end_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.047, 0.075, 0.114, 0.98), UIKit.GOLD, 2, 30))
	else:
		end_title.text = "전선 붕괴..."
		end_title.add_theme_color_override("font_color", UIKit.CORAL)
		end_sub.text = "%s %s · %s" % [stage["stage_label"], stage["short"], diff["name"]]
		if not _easier_diff.is_empty():
			end_sub.text += "  ·  왼쪽 버튼으로 난이도 한 단계 낮추기"
		end_icon.texture = load("res://assets/art/ui/icon_alien.png")
		_end_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.047, 0.075, 0.114, 0.98), UIKit.CORAL.darkened(0.25), 2, 30))
	_show_fatal_hit(victory)
	if victory:
		_celebrate()
	if victory and not boss_killed and not endless and Game.last_rewards.has("boss_remaining"):
		end_sub.text += "  ·  보스 체력 %d%% 남음" % Game.last_rewards.boss_remaining
	end_stats.text = "생존 %s      Lv.%d      %d 킬" % [GameData.format_time(Game.time), Game.level, Game.kills]
	if endless:
		var er: Dictionary = Game.endless_best(Game.stage_id)
		end_record.text = "최고 %s · %d 킬 · 보스 %d마리" % [
			GameData.format_time(float(er.get("best_time", 0.0))),
			int(er.get("best_kills", 0)),
			int(er.get("best_boss_kills", 0)),
		]
	elif daily:
		var date := Game.daily_run_key()
		var dr: Dictionary = Game.daily_record(date)
		end_record.text = "%s · 최고 %s · %d 킬 · 클리어 %d" % [
			date,
			GameData.format_time(float(dr.get("best_time", 0.0))),
			int(dr.get("best_kills", 0)), int(dr.get("clears", 0)),
		]
	else:
		end_record.text = "%s · %s" % [String(diff["name"]), Game.stage_record_text(Game.stage_id, Game.difficulty_id)]
		if Game.last_rewards.get("endless_unlocked", false):
			end_record.text += "  ·  무한 모드 해금"
		if Game.last_rewards.has("chapter_reward"):
			end_sub.text += "  ·  영구 " + String(Game.last_rewards.chapter_reward)
	_reward_button.visible = not Game.last_rewards.is_empty()
	end_reward.visible = _reward_button.visible
	end_reward.text = "조각 +%d  ·  다이아 +%d  ·  장비 %d개" % [
		Game.last_rewards.get("shards", 0), Game.last_rewards.get("diamonds", 0),
		Game.last_rewards.get("items", []).size()]
	if daily and Game.last_rewards.get("diamond_sources", {}).has("일일 도전 첫 승리"):
		end_reward.text += "  ·  첫 승리 ◆ %d 포함" % Game.DAILY_FIRST_DIAMONDS
	_end_key_hint.text = "방향키 선택  ·  ENTER / A 확인  ·  ESC / B 전선 선택"
	_refresh_end_hints()
	if Game.settlement_pending:
		_show_save_retry()
	elif _end_key_hint.visible:
		var primary := _next_button if _end_has_next else _retry_button
		primary.grab_focus()
	end_root.modulate.a = 0.0
	end_root.scale = Vector2(0.96, 0.96)
	end_root.pivot_offset = Vector2(640, 360)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(end_root, "modulate:a", 1.0, 0.35)
	tw.tween_property(end_root, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _scroll_pause_info(event: InputEvent) -> bool:
	if not _survival.visible and not _guide.visible:
		return false
	var scroll := _survival_scroll if _survival.visible else _guide_scroll
	var distance := 0
	if event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		distance = maxi(1, int(scroll.size.y) - 56) * (1 if event.keycode == KEY_PAGEDOWN else -1)
	elif _survival.visible or not _guide_has_targets:
		# 진화 목록의 위아래 입력은 목표 지정 버튼의 포커스 이동에 사용한다.
		if event.is_action_pressed("ui_up", true):
			distance = -72
		elif event.is_action_pressed("ui_down", true):
			distance = 72
	if distance == 0:
		return false
	scroll.scroll_vertical += distance
	return true


func _input(event: InputEvent) -> void:
	if Game.settlement_pending:
		if event.is_action_pressed("ui_cancel") and cancel_settlement_exit():
			get_viewport().set_input_as_handled()
		return
	if _settings_panel != null and _settings_panel.visible:
		return
	if (_levelup_visible or _relic_visible) and (Audio.interrupted or Time.get_ticks_msec() < _reward_ready_at):
		if event.is_pressed():
			get_viewport().set_input_as_handled()
			return
	if _levelup_visible or _relic_visible or _pause_visible or _end_visible:
		if event is InputEventJoypadButton and event.pressed:
			player.select_input_device(event.device)
		elif event is InputEventKey and event.pressed:
			player.select_input_device(Player.KEYBOARD)
		elif event is InputEventScreenTouch and event.pressed:
			player.select_input_device(Player.TOUCH)
	if _levelup_visible and _guide.visible:
		var close_key : bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_G]
		var close_pad : bool = event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_RIGHT_SHOULDER]
		if close_key or close_pad:
			_resume()
			get_viewport().set_input_as_handled()
		elif _scroll_pause_info(event):
			get_viewport().set_input_as_handled()
		return
	if _pause_visible and _scroll_pause_info(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed:
		_handle_joy_button(event.button_index)
		return
	if (_levelup_visible or _relic_visible) and event is InputEventKey and event.pressed and not event.echo:
		var focus := get_viewport().gui_get_focus_owner()
		if focus == null or not focus.is_visible_in_tree():
			match event.keycode:
				KEY_LEFT, KEY_UP:
					_handle_joy_button(JOY_BUTTON_DPAD_LEFT)
					return
				KEY_RIGHT, KEY_DOWN:
					_handle_joy_button(JOY_BUTTON_DPAD_RIGHT)
					return
				KEY_ENTER, KEY_KP_ENTER:
					_handle_joy_button(JOY_BUTTON_A)
					return
	if _relic_visible and event is InputEventKey and event.pressed and not event.echo:
		var ridx := -1
		match event.keycode:
			KEY_1, KEY_KP_1:
				ridx = 0
			KEY_2, KEY_KP_2:
				ridx = 1
			KEY_3, KEY_KP_3:
				ridx = 2
		if ridx >= 0:
			_choose_relic(ridx)
			get_viewport().set_input_as_handled()
		return
	if _levelup_visible and event is InputEventKey and event.pressed and not event.echo:
		var idx := -1
		match event.keycode:
			KEY_1, KEY_KP_1:
				idx = 0
			KEY_2, KEY_KP_2:
				idx = 1
			KEY_3, KEY_KP_3:
				idx = 2
		if _banish_mode:
			if event.keycode == KEY_ESCAPE or event.keycode == KEY_B:
				_set_banish_mode(false)
				get_viewport().set_input_as_handled()
			elif idx >= 0:
				_banish(idx)
				get_viewport().set_input_as_handled()
			return
		if idx >= 0:
			_choose(idx)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_G:
			_open_evolution_guide()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_I:
			_toggle_metrics()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R:
			_reroll()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_B:
			_toggle_banish()
			get_viewport().set_input_as_handled()
	elif _pause_visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_open_survival()
		get_viewport().set_input_as_handled()
	elif _pause_visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		_open_evolution_guide()
		get_viewport().set_input_as_handled()
	elif _pause_visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_resume()
		get_viewport().set_input_as_handled()
	elif _end_visible and event is InputEventKey and event.pressed and not event.echo:
		if _damage_report.visible and event.keycode >= KEY_1 and event.keycode < KEY_1 + ANALYSIS_TITLES.size():
			_select_analysis(event.keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
		if _analysis_index_open:
			# 목차의 방향 이동과 확인은 실제로 포커스를 가진 버튼이 처리한다.
			if event.keycode in [KEY_ESCAPE, KEY_R]:
				_select_analysis(_analysis_page)
				get_viewport().set_input_as_handled()
			return
		if _damage_report.visible and event.keycode == KEY_UP:
			_open_analysis_index()
			get_viewport().set_input_as_handled()
		elif _reward_report.visible and event.keycode == KEY_ESCAPE:
			_back_from_rewards()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_T:
			_toggle_rewards()
			get_viewport().set_input_as_handled()
		elif _reward_report.visible:
			if event.keycode in [KEY_UP, KEY_DOWN]:
				_move_reward_focus(1 if event.keycode == KEY_DOWN else -1)
				get_viewport().set_input_as_handled()
			elif event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
				_reward_scroll.scroll_vertical += 120 if event.keycode == KEY_PAGEDOWN else -120
				get_viewport().set_input_as_handled()
			return
		elif _damage_report.visible and _analysis_page == 0 and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_toggle_weapon_order()
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and _analysis_page == 2 and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_toggle_hit_defense()
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and _analysis_page == 3 and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_move_hit_focus(-1 if event.keycode == KEY_LEFT else 1)
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and event.keycode == KEY_TAB:
			_switch_analysis_page(-1 if event.shift_pressed else 1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R or (_damage_report.visible and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]):
			_toggle_damage_report()
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			_accept_end_action()
		elif event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_go_stage_select()


func _handle_joy_button(button: int) -> void:
	if _levelup_visible:
		if _confirm_goal_banish >= 0 and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
			_confirm_goal_banish = -1
			levelup_sub.text = "이번 전투에서 제외할 카드 한 장을 선택하세요"
		if button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]:
			_pad_choice = maxi(0, _pad_choice - 1)
			_refresh_card_styles()
			get_viewport().set_input_as_handled()
		elif button in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
			_pad_choice = mini(_choices.size() - 1, _pad_choice + 1)
			_refresh_card_styles()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_A:
			if _banish_mode:
				_banish(_pad_choice)
			else:
				_choose(_pad_choice)
			get_viewport().set_input_as_handled()
		elif button in [JOY_BUTTON_B, JOY_BUTTON_X]:
			if _banish_mode:
				_set_banish_mode(false)
			else:
				_toggle_banish()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_RIGHT_SHOULDER:
			_open_evolution_guide()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_LEFT_SHOULDER:
			_toggle_metrics()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_Y:
			_reroll()
			get_viewport().set_input_as_handled()
		return
	if _relic_visible:
		if button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]:
			_relic_pad_choice = maxi(0, _relic_pad_choice - 1)
			_refresh_relic_styles()
			get_viewport().set_input_as_handled()
		elif button in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
			_relic_pad_choice = mini(_relic_choices.size() - 1, _relic_pad_choice + 1)
			_refresh_relic_styles()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_A:
			_choose_relic(_relic_pad_choice)
			get_viewport().set_input_as_handled()
		return
	if _pause_visible and button == JOY_BUTTON_X:
		_open_survival()
		get_viewport().set_input_as_handled()
	elif _pause_visible and button == JOY_BUTTON_Y:
		_open_evolution_guide()
		get_viewport().set_input_as_handled()
	elif _pause_visible and button in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_B]:
		_resume()
		get_viewport().set_input_as_handled()
	elif _end_visible:
		if _analysis_index_open:
			if button in [JOY_BUTTON_B, JOY_BUTTON_BACK, JOY_BUTTON_Y]:
				_select_analysis(_analysis_page)
				get_viewport().set_input_as_handled()
			return
		if _damage_report.visible and button == JOY_BUTTON_DPAD_UP:
			_open_analysis_index()
			get_viewport().set_input_as_handled()
		elif _reward_report.visible and button == JOY_BUTTON_B:
			_back_from_rewards()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_X:
			_toggle_rewards()
			get_viewport().set_input_as_handled()
		elif _reward_report.visible:
			if button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
				_move_reward_focus(1 if button == JOY_BUTTON_DPAD_DOWN else -1)
				get_viewport().set_input_as_handled()
			elif button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
				_reward_scroll.scroll_vertical += 120 if button == JOY_BUTTON_RIGHT_SHOULDER else -120
				get_viewport().set_input_as_handled()
			return
		elif _damage_report.visible and _analysis_page == 0 and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			_toggle_weapon_order()
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and _analysis_page == 2 and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			_toggle_hit_defense()
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and _analysis_page == 3 and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			_move_hit_focus(-1 if button == JOY_BUTTON_DPAD_LEFT else 1)
			get_viewport().set_input_as_handled()
		elif _damage_report.visible and button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			_switch_analysis_page(-1 if button == JOY_BUTTON_LEFT_SHOULDER else 1)
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_Y or (_damage_report.visible and button in [JOY_BUTTON_A, JOY_BUTTON_B]):
			_toggle_damage_report()
			get_viewport().set_input_as_handled()
		elif button == JOY_BUTTON_A:
			get_viewport().set_input_as_handled()
			_accept_end_action()
		elif button == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			_go_stage_select()
