extends CanvasLayer

## In-game HUD: XP, timer, kills, HP, skills, passives, boss bar, warnings.

const HEART_DROP := preload("res://scripts/pickup.gd")
const PROJECTILE := preload("res://scripts/projectile.gd")
const WEAPON_ORDER := [
	"moon_shot", "satellite", "pulse", "laser",
	"meteor", "chain", "singularity", "blades",
]
const PASSIVE_ORDER := ["boots", "core", "coolant", "heart", "magnet", "star", "armor", "nano"]

var player
var manager
var world

var root: Control
var xp_bar: PixelBar
var level_label: Label
var _xp_remaining: Label
var stage_label: Label
var timer_label: Label
var timer_sub: Label
var kills_label: Label
var hp_bar: PixelBar
var hp_label: Label
var _revive_label: Label
var _heart_hint: Label
var _heart_marker: Control
var _heart_target: HEART_DROP
var _heart_direction := Vector2.ZERO
var _heart_scan := 0.0
var _guard_label: Label
var _guard_tenths := 0
var boss_panel: Panel
var boss_bar: PixelBar
var _enrage_mark: Control
var _boss_id := 0
var _boss_direction := Vector2.ZERO
var _mini_direction := Vector2.ZERO
var boss_name: Label
var boss_hp_text: Label
var boss_attack: Label
var _mini_alert: Panel
var _mini_attack: Label
var _mini_bar: PixelBar
var _mini_id := 0
var warning_panel: Panel
var warning_label: Label
var hp_panel: Panel
var _weapon_slots: Array = []
var _passive_slots: Array = []
var _dash_overlay: ColorRect
var _ult_overlay: ColorRect
var _dash_key: Label
var _dash_status: Label
var _ult_status: Label
var _ult_slot: Panel
var _ult_icon: TextureRect
var _ult_key: Label
var _hint: Label
var _touch_enabled := false
var _guide_enabled := false
var _guide_action := 0
var _guide_age := 0.0
var _guide_shown := 0
var _guide_prompt: Label
var _goal_panel: Panel
var _goal_icon: TextureRect
var _goal_text: Label
var _encounter_refresh_at := 0.0
var _encounter_text := ""
var _encounter_color := UIKit.GOLD_L
var _xp_bg: ColorRect
var _timer_panel: Panel
var _stage_chip: Panel
var _kills_panel: Panel
var _weapon_panel: Panel
var _passive_panel: Panel
var _dash_root: Panel
var _ult_root: Panel
var _ult_ready := false
var _ult_scan := 0.0
var _ult_targets := 0
var _last_level := 0
var _combo := 0
var _combo_timer := 0.0
var _combo_last_kills := 0
var _combo_ready := false
var _combo_label: Label
var _combo_tw: Tween
var _warning_id := 0
var _warning_tw: Tween
var _windup_labels: Array[Label] = []
var _warning_labels: Array[Label] = []
var _area_alert: Label
var _evade_hint: Label
const WINDUP_SCAN_INTERVAL := 0.05
const IMPACT_CUE_WINDOW := 0.5
var _windup_scan := 0.0
var pause_impact_time := INF
enum ImpactSide { NONE = 0, LEFT = 1, RIGHT = 2, CENTER = 4 }
var _impact_sides: int = ImpactSide.NONE
var _impact_times := PackedFloat64Array([INF, INF, INF, INF, INF, INF, INF, INF])
var _time := 0.0
var _hud_scale := 1.0


func _hud_scale_for(vp: Vector2, portrait: bool) -> float:
	var user_scale := Settings.hud_scale_value()
	if not portrait:
		return minf(user_scale, vp.x / 940.0)
	# Taller screens get a bigger HUD, capped so near-square folds stay sane.
	var base := 1.08 + (vp.y / maxf(1.0, vp.x) - 1.0) * 0.84
	var scaled := clampf(base * user_scale, 1.0, 2.1)
	# 상단의 레벨, 시간, 처치 수가 한 줄에 들어가는 폭을 남긴다.
	return minf(scaled, vp.x / 600.0)


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "HUDRoot"
	root.size = Vector2(1280, 720)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build()
	_fit_ui()
	Settings.display_bounds_changed.connect(_fit_ui)
	Settings.changed.connect(_fit_ui)


func _build() -> void:
	# 위험 예고와 조작 버튼은 회복 표식보다 앞에 둔다.
	_heart_marker = Control.new()
	_heart_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_marker.draw.connect(_draw_heart_marker)
	_heart_marker.hide()
	root.add_child(_heart_marker)
	for i in 8:
		var alert := UIKit.label("", 15, UIKit.GOLD_L, 3)
		alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		alert.size = Vector2(96, 28)
		alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
		alert.add_theme_stylebox_override("normal", UIKit.style(Color(0.07, 0.025, 0.06, 0.92), UIKit.CORAL, 1, 0))
		alert.draw.connect(_draw_windup_arrow.bind(alert, Vector2.from_angle(i * PI / 4.0)))
		alert.hide()
		root.add_child(alert)
		_windup_labels.append(alert)
	_area_alert = UIKit.label("", 16, UIKit.GOLD_L, 2)
	_area_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_area_alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_area_alert.size = Vector2(144, 28)
	_area_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area_alert.add_theme_stylebox_override("normal", UIKit.style(Color(0.07, 0.025, 0.06, 0.96), UIKit.CORAL, 2, 0))
	_area_alert.hide()
	root.add_child(_area_alert)
	_evade_hint = UIKit.label("", 16, UIKit.MINT, 2)
	_evade_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_evade_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_evade_hint.size = Vector2(144, 26)
	_evade_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_evade_hint.add_theme_stylebox_override("normal", UIKit.style(Color("21162ef2"), UIKit.BORDER, 1, 0))
	_evade_hint.hide()
	root.add_child(_evade_hint)
	_warning_labels.assign(_windup_labels)
	_warning_labels.append(_area_alert)
	_warning_labels.append(_evade_hint)
	# top XP strip
	var xp_bg := ColorRect.new()
	xp_bg.color = Color(0.02, 0.035, 0.055, 0.9)
	xp_bg.position = Vector2(0, 0)
	xp_bg.size = Vector2(1280, 18)
	xp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(xp_bg)
	_xp_bg = xp_bg
	xp_bar = PixelBar.new()
	xp_bar.position = Vector2(0, 0)
	xp_bar.size = Vector2(1280, 14)
	xp_bar.fill_color = Color("32e6fa")
	xp_bar.border_color = UIKit.GOLD_L
	root.add_child(xp_bar)

	var badge := UIKit.panel(Color(0.055, 0.082, 0.12, 0.98), UIKit.GOLD, 2)
	UIKit.place(badge, 18, 22, 104, 40)
	root.add_child(badge)
	level_label = UIKit.label("LV.1", 17, UIKit.GOLD)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.size = Vector2(104, 22)
	badge.add_child(level_label)
	_xp_remaining = UIKit.label("", 12, xp_bar.fill_color)
	_xp_remaining.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_remaining.position = Vector2(0, 21)
	_xp_remaining.size = Vector2(104, 16)
	badge.add_child(_xp_remaining)

	var stage_chip := UIKit.panel(Color(0.045, 0.07, 0.105, 0.9), UIKit.BORDER, 2)
	UIKit.place(stage_chip, 132, 24, 188, 36)
	root.add_child(stage_chip)
	_stage_chip = stage_chip
	stage_label = UIKit.label("", 14, UIKit.CREAM)
	stage_label.position = Vector2(10, 8)
	stage_label.size = Vector2(168, 22)
	stage_chip.add_child(stage_label)

	_hint = UIKit.label("WASD 이동 · Space 대시 · Q 궁극기 · 공격 자동", 13, UIKit.MUTED)
	root.add_child(_hint)
	_guide_prompt = UIKit.label("", 16, UIKit.GOLD_L, 2)
	_guide_prompt.size = Vector2(348, 48)
	_guide_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_guide_prompt.add_theme_stylebox_override("normal", UIKit.style(Color(0.05, 0.08, 0.16, 0.95), UIKit.GOLD, 2, 2, 6))
	_guide_prompt.hide()
	root.add_child(_guide_prompt)

	_goal_panel = UIKit.panel(Color(0.045, 0.07, 0.105, 0.94), UIKit.GOLD, 2)
	_goal_panel.size = Vector2(348, 44)
	_goal_panel.visible = false
	root.add_child(_goal_panel)
	_goal_icon = UIKit.icon("res://assets/art/ui/icon_moon.png", 32)
	_goal_icon.position = Vector2(7, 6)
	_goal_panel.add_child(_goal_icon)
	_goal_text = UIKit.label("", 15, UIKit.CREAM)
	_goal_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_goal_text.position = Vector2(46, 0)
	_goal_text.size = Vector2(296, 44)
	_goal_panel.add_child(_goal_text)

	# timer
	var timer_panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.94), Color(0.58, 0.47, 0.27, 0.9), 2)
	UIKit.place(timer_panel, 520, 20, 240, 78)
	root.add_child(timer_panel)
	_timer_panel = timer_panel
	var moon_icon := UIKit.icon("res://assets/art/ui/icon_moon.png", 28)
	moon_icon.position = Vector2(16, 20)
	timer_panel.add_child(moon_icon)
	timer_label = UIKit.label("10:00", 40, UIKit.CREAM, 4)
	timer_label.position = Vector2(52, 6)
	timer_label.size = Vector2(176, 48)
	timer_panel.add_child(timer_label)
	timer_sub = UIKit.label("새벽까지", 15, UIKit.MUTED)
	timer_sub.position = Vector2(54, 50)
	timer_sub.size = Vector2(180, 22)
	timer_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	timer_panel.add_child(timer_sub)

	# kills
	var kills_panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.9), UIKit.BORDER, 2)
	UIKit.place(kills_panel, 1116, 24, 146, 40)
	root.add_child(kills_panel)
	_kills_panel = kills_panel
	var alien_icon := UIKit.icon("res://assets/art/ui/icon_alien.png", 26)
	alien_icon.position = Vector2(10, 7)
	kills_panel.add_child(alien_icon)
	kills_label = UIKit.label("0", 22, UIKit.CREAM)
	kills_label.position = Vector2(44, 7)
	kills_label.size = Vector2(92, 26)
	kills_panel.add_child(kills_label)

	# 연속 처치 표시는 상단에 고정하고 기록 갱신 중에만 강조한다.
	_combo_label = UIKit.label("", 18, UIKit.GOLD, 3)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_combo_label.size = Vector2(148, 34)
	_combo_label.pivot_offset = _combo_label.size * 0.5
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_label.add_theme_stylebox_override("normal", UIKit.style(Color("101731e6"), UIKit.GOLD, 1, 6))
	_combo_label.hide()
	root.add_child(_combo_label)

	# boss bar
	boss_panel = UIKit.panel(Color(0.06, 0.045, 0.10, 0.94), Color(0.55, 0.32, 0.8, 0.95), 2)
	UIKit.place(boss_panel, 390, 568, 500, 58)
	boss_panel.visible = false
	boss_panel.draw.connect(func(): _draw_direction(boss_panel, Vector2(-16, 29), _boss_direction))
	root.add_child(boss_panel)
	boss_name = UIKit.label("외계 모선", 22, Color(0.9, 0.75, 1.0), 3)
	boss_name.position = Vector2(14, 4)
	boss_name.size.x = 400.0
	boss_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	boss_panel.add_child(boss_name)
	boss_attack = UIKit.label("", 18, UIKit.GOLD, 2)
	boss_attack.position = Vector2(164, 5)
	boss_attack.size = Vector2(250, 25)
	boss_attack.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	boss_panel.add_child(boss_attack)
	boss_hp_text = UIKit.label("100%", 15, UIKit.MUTED)
	boss_hp_text.position = Vector2(424, 6)
	boss_hp_text.size = Vector2(56, 20)
	boss_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	boss_panel.add_child(boss_hp_text)
	boss_bar = PixelBar.new()
	boss_bar.position = Vector2(14, 34)
	boss_bar.size = Vector2(472, 16)
	boss_bar.fill_color = Color(0.78, 0.35, 0.9)
	boss_bar.border_color = Color(0.25, 0.12, 0.3)
	boss_panel.add_child(boss_bar)
	_enrage_mark = Control.new()
	_enrage_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enrage_mark.position.x = roundf(boss_bar.size.x * GameData.BOSS_ENRAGE_RATIO - 2.0)
	_enrage_mark.draw.connect(_draw_enrage_mark)
	Settings.changed.connect(_enrage_mark.queue_redraw)
	boss_bar.add_child(_enrage_mark)
	_mini_alert = UIKit.panel(Color(0.06, 0.045, 0.10, 0.96), UIKit.GOLD, 2)
	UIKit.place(_mini_alert, 0, -46, 500, 42)
	_mini_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_alert.hide()
	_mini_alert.draw.connect(func(): _draw_direction(_mini_alert, Vector2(-16, 21), _mini_direction))
	boss_panel.add_child(_mini_alert)
	_mini_attack = UIKit.label("", 18, UIKit.GOLD_L, 2)
	_mini_attack.position = Vector2(8, 1)
	_mini_attack.size = Vector2(484, 26)
	_mini_attack.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_attack.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mini_attack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_alert.add_child(_mini_attack)
	_mini_bar = PixelBar.new()
	_mini_bar.position = Vector2(14, 27)
	_mini_bar.size = Vector2(472, 10)
	_mini_bar.fill_color = UIKit.GOLD
	_mini_alert.add_child(_mini_bar)

	# warning banner
	warning_panel = UIKit.panel(Color(0.10, 0.045, 0.055, 0.96), Color(0.95, 0.45, 0.4, 0.95), 2)
	UIKit.place(warning_panel, 280, 196, 720, 58)
	var warning_accent := ColorRect.new()
	warning_accent.name = "Accent"
	warning_accent.color = UIKit.CORAL
	warning_accent.position = Vector2(0, 0)
	warning_accent.size = Vector2(5, 58)
	warning_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning_panel.add_child(warning_accent)
	warning_panel.visible = false
	root.add_child(warning_panel)
	warning_label = UIKit.label("외계 함대 접근", 26, Color(1.0, 0.82, 0.7), 4)
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning_label.size = Vector2(716, 54)
	warning_panel.add_child(warning_label)

	# HP
	hp_panel = UIKit.panel(Color(0.045, 0.07, 0.105, 0.94), Color(0.42, 0.18, 0.18), 2)
	UIKit.place(hp_panel, 24, 646, 348, 52)
	root.add_child(hp_panel)
	var heart := TextureRect.new()
	heart.texture = CharacterData.portrait(Game.selected_character)
	heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.place(heart, 2, 4, 42, 42)
	hp_panel.add_child(heart)
	hp_bar = PixelBar.new()
	hp_bar.position = Vector2(44, 13)
	hp_bar.size = Vector2(292, 26)
	hp_bar.fill_color = Color(0.86, 0.31, 0.31)
	hp_bar.border_color = Color(0.28, 0.12, 0.14)
	hp_panel.add_child(hp_bar)
	hp_label = UIKit.label("100 / 100", 16, UIKit.CREAM, 3)
	hp_label.position = Vector2(52, 17)
	hp_label.size = Vector2(276, 22)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_panel.add_child(hp_label)
	_revive_label = UIKit.label("", 15, UIKit.GOLD_L, 3)
	_revive_label.position = Vector2(53, 14)
	_revive_label.size = Vector2(72, 24)
	_revive_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_panel.add_child(_revive_label)
	_guard_label = UIKit.label("", 15, UIKit.MINT, 3)
	_guard_label.position = Vector2(126, 14)
	_guard_label.size = Vector2(94, 24)
	_guard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guard_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_guard_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guard_label.hide()
	hp_panel.add_child(_guard_label)
	_heart_hint = UIKit.label("", 15, UIKit.MINT, 3)
	_heart_hint.position = _guard_label.position
	_heart_hint.size = _guard_label.size
	_heart_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_heart_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_heart_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_hint.draw.connect(_draw_heart_direction)
	_heart_hint.hide()
	hp_panel.add_child(_heart_hint)
	var recovery := UIKit.icon("res://assets/art/fx/heart.png", 20)
	recovery.position = Vector2(0, 2)
	recovery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_hint.add_child(recovery)

	# weapon slots
	var weapon_panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.92), UIKit.BORDER, 2)
	UIKit.place(weapon_panel, 382, 646, 423, 52)
	root.add_child(weapon_panel)
	_weapon_panel = weapon_panel
	for i in WEAPON_ORDER.size():
		var info: Dictionary = GameData.WEAPONS[WEAPON_ORDER[i]]
		var slot := _make_weapon_slot(info)
		slot["root"].position = Vector2(9 + i * 51, 3)
		weapon_panel.add_child(slot["root"])
		_weapon_slots.append(slot)

	# passive slots
	var passive_panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.88), UIKit.BORDER, 2)
	UIKit.place(passive_panel, 916, 646, 340, 52)
	root.add_child(passive_panel)
	_passive_panel = passive_panel
	for i in PASSIVE_ORDER.size():
		var info: Dictionary = GameData.PASSIVES[PASSIVE_ORDER[i]]
		var slot := _make_passive_slot(info)
		slot["root"].position = Vector2(14 + i * 39, 9)
		passive_panel.add_child(slot["root"])
		_passive_slots.append(slot)

	# ability slots: dash and ultimate
	var dash_slot := _make_ability_slot(
		"res://assets/art/ui/icon_dash.png", "SPACE", 808, Color(0.55, 1.0, 0.92))
	_dash_key = dash_slot["key"]
	_dash_status = dash_slot["status"]
	_dash_overlay = dash_slot["overlay"]
	_dash_root = dash_slot["root"]
	var ult_slot_data := _make_ability_slot(
		"res://assets/art/ui/icon_ultimate.png", "Q", 860, UIKit.GOLD)
	_ult_overlay = ult_slot_data["overlay"]
	_ult_slot = ult_slot_data["root"]
	_ult_root = ult_slot_data["root"]
	_ult_icon = ult_slot_data["icon"]
	_ult_key = ult_slot_data["key"]
	_ult_status = ult_slot_data["status"]
	_ult_key.add_theme_color_override("font_color", UIKit.MUTED)
	_ult_icon.modulate = Color(1.0, 1.0, 1.0, 0.8)


func _make_ability_slot(icon_path: String, key_text: String, x: float, accent: Color) -> Dictionary:
	var p := UIKit.panel(Color(0.045, 0.07, 0.105, 0.95), UIKit.BORDER, 2)
	UIKit.place(p, x, 650, 48, 46)
	root.add_child(p)
	var icon := UIKit.icon(icon_path, 28)
	icon.position = Vector2(10, 3)
	icon.modulate.a = 0.9
	p.add_child(icon)
	var key := UIKit.label(key_text, 8, accent)
	key.position = Vector2(0, 31)
	key.size = Vector2(48, 12)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(key)
	var overlay := ColorRect.new()
	overlay.color = Color(0.01, 0.015, 0.025, 0.72)
	overlay.position = Vector2(2, 2)
	overlay.size = Vector2(44, 28)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(overlay)
	var status := UIKit.label("", 10, Color.WHITE, 2)
	status.position = Vector2(0, 6)
	status.size = Vector2(48, 20)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(status)
	return {"root": p, "icon": icon, "key": key, "overlay": overlay, "status": status}


func _make_weapon_slot(info: Dictionary) -> Dictionary:
	var p := UIKit.panel(Color("101731"), UIKit.GOLD, 2)
	p.size = Vector2(48, 46)
	var icon := UIKit.icon(info["icon"], 30)
	icon.position = Vector2(9, 4)
	icon.modulate.a = 0.13
	p.add_child(icon)
	var lv := UIKit.label("", 17, UIKit.GOLD_L, 4)
	lv.position = Vector2(18, 21)
	lv.size = Vector2(26, 22)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.add_child(lv)
	var accent := ColorRect.new()
	accent.color = Color(info["color"].r, info["color"].g, info["color"].b, 0.0)
	accent.position = Vector2(2, 42)
	accent.size = Vector2(44, 2)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(accent)
	return {"root": p, "icon": icon, "level": lv, "accent": accent, "id": info}


func _make_passive_slot(info: Dictionary) -> Dictionary:
	var p := UIKit.panel(Color(0.065, 0.10, 0.145, 0.85), UIKit.BORDER, 1)
	p.size = Vector2(31, 31)
	var icon := UIKit.icon(info["icon"], 25)
	icon.position = Vector2(3, 3)
	icon.modulate.a = 0.14
	p.add_child(icon)
	var lv := UIKit.label("", 11, UIKit.CREAM, 2)
	lv.position = Vector2(17, 16)
	lv.size = Vector2(12, 12)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.add_child(lv)
	return {"root": p, "icon": icon, "level": lv}


func bind(p, m, w) -> void:
	player = p
	manager = m
	world = w
	player.input_device_changed.connect(_on_input_device_changed)
	_refresh_input_hint()
	player.hp_changed.connect(_on_hp)
	player.revived.connect(_refresh_revives)
	player.stats_changed.connect(_refresh_skills)
	Game.xp_changed.connect(_on_xp)
	Game.kills_changed.connect(_on_kills)
	_on_hp(player.hp, player.max_hp)
	_on_xp(Game.xp, Game.xp_need, Game.level)
	_on_kills(Game.kills)
	_refresh_stage()
	_refresh_skills()


func touch_slot_height() -> float:
	return 76.0 if root.size.x >= 820.0 else 124.0


func _fit_ui() -> void:
	var phys := Settings.display_bounds.size
	var viewport := get_viewport().get_visible_rect().size
	var portrait := viewport.y > viewport.x
	# Portrait phones are much taller than the 1280x720 HUD design, so scale
	# the whole HUD up instead of leaving tiny text on a tall screen.
	_hud_scale = _hud_scale_for(phys, portrait)
	var vp: Vector2 = phys / _hud_scale
	root.position = Settings.display_bounds.position
	root.scale = Vector2(_hud_scale, _hud_scale)
	root.size = vp
	if _stage_chip != null:
		_stage_chip.visible = not portrait and vp.x >= 900.0
	if _xp_bg != null:
		_xp_bg.position = Vector2.ZERO
		_xp_bg.size = Vector2(vp.x, 18)
	if xp_bar != null:
		xp_bar.position = Vector2.ZERO
		xp_bar.size = Vector2(vp.x, 14)
	if _timer_panel != null:
		_timer_panel.position = Vector2(vp.x * 0.5 - 120.0, 20)
	if _kills_panel != null:
		_kills_panel.position = Vector2(vp.x - 164.0, 24)
	var hp_y := 106.0 if portrait or vp.x < 990.0 else 66.0
	if warning_panel != null:
		var width := minf(720.0, vp.x - 36.0)
		if _touch_enabled and Settings.one_handed and not portrait:
			# 한손 모드에서 위로 올라온 궁극기가 가려지지 않도록 양옆을 비운다.
			width = minf(width, vp.x * 0.52)
		warning_panel.size.x = width
		warning_panel.position = Vector2((vp.x - width) * 0.5, maxf(180.0, hp_y + 110.0))
		warning_panel.pivot_offset = warning_panel.size * 0.5
		warning_label.position.x = 10.0
		warning_label.size.x = width - 20.0
		warning_label.add_theme_font_size_override("font_size", 19 if width < 700.0 else 22)
		warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if boss_panel != null:
		var boss_y := (vp.y - 460.0) if portrait else (vp.y - 152.0)
		var boss_x := (vp.x - boss_panel.size.x) * 0.5
		boss_panel.scale = Vector2.ONE
		_mini_alert.position.y = -46.0
		if _touch_enabled:
			# 넓은 화면은 체력 안내와 일시정지 사이에, 좁은 화면은 안내 아래에 둔다.
			boss_y = hp_y + 114.0
			if vp.x >= 940.0:
				boss_y = _timer_panel.get_rect().end.y + 8.0
				boss_x = maxf(400.0, boss_x)
				var right := vp.x * (0.85 if portrait else 0.9)
				boss_panel.scale = Vector2.ONE * minf(1.0, (right - boss_x) / boss_panel.size.x)
			# 중간 보스와 보스가 함께 나와도 경고 문구가 두 체력 바를 가리지 않는다.
			_mini_alert.position.y = boss_panel.size.y + 4.0
			var boss_bottom := boss_y + _mini_alert.get_rect().end.y * boss_panel.scale.y
			warning_panel.position.y = maxf(warning_panel.position.y, boss_bottom + 8.0)
		boss_panel.position = Vector2(boss_x, boss_y)
	var bottom_y := (vp.y - 96.0) if portrait else (vp.y - 74.0)
	if hp_panel != null:
		hp_panel.position = Vector2(18, hp_y)
		_goal_panel.position = Vector2(18, hp_y + 58)
		_guide_prompt.position = _goal_panel.position
		_hint.position = Vector2(22, hp_y + 58)
	var slots_x := 16.0 if portrait else minf(vp.x * 0.5 - 258.0, vp.x - 904.0)
	if _weapon_panel != null:
		_weapon_panel.position = Vector2(24.0, vp.y - 390.0) if portrait \
			else Vector2(slots_x, bottom_y)
	if _passive_panel != null:
		_passive_panel.position = Vector2(24.0, vp.y - 330.0) if portrait \
			else Vector2(vp.x - 364.0, bottom_y)
	# 터치 버튼과 별도로 화면 하단을 장비 칸에만 할당한다.
	if _touch_enabled:
		var stacked := vp.x < 820.0
		var left := (vp.x - 775.0) * 0.5
		_weapon_panel.position = Vector2((vp.x - 423.0) * 0.5 if stacked else left, vp.y - touch_slot_height() + 4)
		_passive_panel.position = Vector2((vp.x - 340.0) * 0.5 if stacked else left + 435, vp.y - (64 if stacked else 72))
	if _dash_root != null:
		_dash_root.position = Vector2(slots_x + 427.0, (vp.y - 330.0) if portrait else bottom_y + 4.0)
	if _ult_root != null:
		_ult_root.position = Vector2(slots_x + 479.0, (vp.y - 330.0) if portrait else bottom_y + 4.0)
	# 좁은 화면에서는 체력바 옆으로 내려 타이머와 일시정지 버튼을 피한다.
	_combo_label.position = Vector2(vp.x - 322.0, 25) if vp.x >= 920.0 else Vector2(374, hp_y + 8.0)


func _on_input_device_changed() -> void:
	_refresh_input_hint()
	set_touch_mode(is_instance_valid(player.touch_controls) and player.input_device == Player.TOUCH)


func _refresh_input_hint() -> void:
	if _hint == null:
		return
	var pad: bool = player.input_device >= 0
	_hint.text = "스틱·방향 패드 이동 · B 대시 · Y 궁극기 · START 정지" if pad else (
		"WASD 이동 · Space 대시 · Q 궁극기 · ESC 일시정지")
	if _dash_key != null:
		_dash_key.text = "B" if pad else "SPACE"
	if _ult_key != null:
		_ult_key.text = "Y" if pad else "Q"


func set_touch_mode(enabled: bool) -> void:
	_touch_enabled = enabled
	_fit_ui()
	_update_guide_text()
	if _hint != null:
		_hint.visible = not enabled and not _goal_panel.visible and _guide_action == 0
	if _dash_key != null:
		_dash_key.visible = not enabled
	if _ult_key != null:
		_ult_key.visible = not enabled
	# Touch has its own dash/ultimate rings; hide the keyboard-only HUD slots
	# so they cannot overlap the bottom panel.
	if _dash_root != null:
		_dash_root.visible = not enabled
	if _ult_root != null:
		_ult_root.visible = not enabled


func _on_hp(current: float, maximum: float) -> void:
	if current >= maximum * 0.3:
		hp_bar.fill_color = Color(0.86, 0.31, 0.31)
	hp_bar.set_health(current, maximum)
	var shown := maxi(1, roundi(current)) if current > 0.0 else 0
	hp_label.text = "%d / %d" % [shown, roundi(maximum)]
	hp_label.add_theme_color_override("font_color", UIKit.GOLD_L if current < maximum * 0.3 else UIKit.CREAM)


func _on_xp(_xp: int, _need: int, level: int) -> void:
	# 레벨이 오르면 이전 레벨의 채움 비율에서 거꾸로 줄어들지 않도록 한다.
	xp_bar.set_values(float(_xp), float(_need), level != _last_level)
	_xp_remaining.text = "%d XP 남음" % maxi(0, _need - _xp)
	level_label.text = "LV.%d" % level
	if level > _last_level and _last_level > 0:
		level_label.pivot_offset = Vector2(52, 11)
		level_label.scale = Vector2.ONE * (1.0 + 0.15 * Settings.animation_scale_value())
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(level_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_last_level = level


func _on_kills(kills: int) -> void:
	kills_label.text = str(kills)
	if not _combo_ready:
		_combo_ready = true
		_combo_last_kills = kills
		return
	var gained := kills - _combo_last_kills
	_combo_last_kills = kills
	if gained <= 0:
		return
	_combo += gained
	_combo_timer = 2.4
	_update_combo_label()
	if player != null and is_instance_valid(player):
		FX.combo_tick(player.global_position, _combo, _combo_color())
	var milestones := [10, 25, 50, 100, 150, 200, 300, 400]
	var crossed := 0
	for m in milestones:
		if _combo >= int(m) and _combo - gained < int(m):
			crossed = int(m)
	if crossed > 0:
		_show_combo_banner(crossed)


func _combo_color() -> Color:
	if _combo >= 200:
		return Color(1.0, 0.45, 0.9)
	if _combo >= 100:
		return Color(1.0, 0.36, 0.42)
	if _combo >= 50:
		return Color(1.0, 0.55, 0.28)
	if _combo >= 25:
		return Color(1.0, 0.74, 0.34)
	return UIKit.GOLD


func _update_combo_label() -> void:
	if _combo_label == null:
		return
	if _combo < 3:
		_combo_label.visible = false
		return
	_combo_label.visible = true
	_combo_label.text = "%d COMBO" % _combo
	_combo_label.add_theme_color_override("font_color", _combo_color())


func _show_combo_banner(milestone: int) -> void:
	var motion := Settings.motion_scale_value()
	if _combo_tw != null and _combo_tw.is_valid():
		_combo_tw.kill()
	_combo_label.scale = Vector2.ONE * (1.0 + 0.08 * motion)
	_combo_tw = create_tween()
	_combo_tw.tween_property(_combo_label, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if player != null and is_instance_valid(player):
		FX.combo_burst(player.global_position + Vector2(0, -8), milestone)


func _refresh_stage() -> void:
	var st := Game.stage_data()
	var diff := Game.difficulty_data()
	stage_label.text = "%s %s · %s" % [String(st["short"]), String(st.get("stage_label", "")), String(diff["name"])]
	stage_label.add_theme_color_override("font_color", diff["color"])
	timer_sub.text = String(st.get("goal", "새벽까지"))
	timer_sub.add_theme_color_override("font_color", UIKit.MUTED)


func enable_control_guide() -> void:
	_guide_enabled = true
	Settings.changed.connect(_on_guide_settings_changed)


func _on_guide_settings_changed() -> void:
	if Settings.learned_controls == 0:
		_guide_shown = 0
	_update_guide_text()


func _update_guide_text() -> void:
	if not is_instance_valid(player):
		return
	var pad: bool = player.input_device >= 0
	var touch: bool = _touch_enabled and player.input_device == Player.TOUCH
	match _guide_action:
		Settings.LEARN_MOVE:
			var move := "왼쪽 스틱이나 방향 패드로" if pad else "WASD 또는 방향키로"
			if touch:
				move = "오른쪽 조이스틱으로" if Settings.joystick_right() else "왼쪽 조이스틱으로"
			_guide_prompt.text = "%s 이동하세요\n달곰이 자동으로 공격해요" % move
		Settings.LEARN_DASH:
			if touch and Settings.one_handed:
				_guide_prompt.text = "대시 버튼을 짧게 끌어 보세요\n탭하면 바라보는 쪽으로 돌진해요"
				return
			var dash := "대시 버튼을" if touch else ("B 버튼을" if pad else "스페이스바를")
			_guide_prompt.text = "%s 눌러 돌진하세요\n잠깐 무적이 되어 공격을 피해요" % dash
		Settings.LEARN_ULT:
			var ult := "궁극기 버튼을" if touch else ("Y 버튼을" if pad else "Q 키를")
			_guide_prompt.text = "궁극기 준비 · 별 위치에 후속타 %d회\n%s 눌러 적 탄환을 지우세요" % [Player.ULTIMATE_STRIKES, ult]


func _tick_control_guide(delta: float) -> void:
	if not _guide_enabled or get_tree().paused or not is_instance_valid(player):
		return
	_guide_age += delta
	var learned := Settings.learned_controls
	if _guide_action != 0:
		if (learned & _guide_action) == 0 and _guide_age < 7.0:
			return
		_guide_action = 0
		_guide_age = 0.0
		_guide_prompt.hide()
		if is_instance_valid(player.touch_controls):
			player.touch_controls.guide_action = 0
		refresh_goal()
		return
	if learned == Settings.ALL_CONTROLS or _guide_age < 1.0:
		return
	var pending := Settings.ALL_CONTROLS ^ (learned | _guide_shown)
	if pending & Settings.LEARN_MOVE:
		_guide_action = Settings.LEARN_MOVE
	elif (pending & Settings.LEARN_ULT) and player.ultimate_charge >= player.ultimate_max:
		_guide_action = Settings.LEARN_ULT
	elif (pending & Settings.LEARN_DASH) and Game.time >= 5.0 and player.dash_cd <= 0.0:
		_guide_action = Settings.LEARN_DASH
	if _guide_action == 0:
		return
	_guide_shown |= _guide_action
	_guide_age = 0.0
	_update_guide_text()
	_hint.hide()
	_goal_panel.hide()
	_guide_prompt.show()
	if is_instance_valid(player.touch_controls):
		player.touch_controls.guide_action = _guide_action


func refresh_goal() -> void:
	var base := String(player.evolution_goal)
	_goal_panel.visible = not base.is_empty() and _guide_action == 0
	_hint.visible = not _touch_enabled and base.is_empty() and _guide_action == 0
	if base.is_empty():
		return
	var evo: Dictionary = GameData.EVOLUTIONS[base]
	var weapon: Dictionary = GameData.WEAPONS[base]
	var passive := String(evo["passive"])
	var wl := int(player.weapon_levels.get(base, 0))
	var pl := int(player.passive_levels.get(passive, 0))
	var ready := wl >= int(weapon["max_level"]) and pl >= int(evo["passive_level"])
	_goal_icon.texture = load(String(evo["icon"]))
	_goal_text.text = "%s %d/%d  +  %s %d/%d" % [
		weapon["name"], wl, weapon["max_level"], GameData.PASSIVES[passive]["name"], pl, evo["passive_level"]]
	if ready:
		_goal_text.text = "%s  ·  다음 강화에서 진화 가능" % evo["name"]
	_goal_text.add_theme_color_override("font_color", UIKit.MINT if ready else UIKit.CREAM)


func _refresh_revives() -> void:
	_revive_label.visible = player.revive_charges > 0
	_revive_label.text = "부활 ×%d" % player.revive_charges


func _refresh_skills() -> void:
	refresh_goal()
	_refresh_revives()
	for i in _weapon_slots.size():
		var slot: Dictionary = _weapon_slots[i]
		var id: String = WEAPON_ORDER[i]
		var lv := int(player.weapon_levels.get(id, 0))
		var evo_id := String(player.evolutions.get(id, ""))
		slot["root"].modulate.a = 1.0 if lv > 0 or evo_id != "" else 0.26
		var info: Dictionary = GameData.WEAPONS[id]
		if evo_id != "":
			var evo: Dictionary = GameData.EVOLUTIONS[id]
			slot["icon"].texture = load(String(evo["icon"]))
			slot["icon"].modulate.a = 1.0
			slot["level"].text = "★"
			slot["level"].modulate = Color.WHITE
			slot["accent"].color = evo["color"]
			slot["accent"].color.a = 0.9
		else:
			slot["icon"].texture = load(String(info["icon"]))
			slot["icon"].modulate.a = 1.0 if lv > 0 else 0.13
			var ready: bool = lv > 0 and player.remaining_evolution_materials(id) == 0
			slot["level"].text = "↑" if ready else (str(lv) if lv > 0 else "")
			slot["level"].modulate = UIKit.MINT if ready else Color.WHITE
			slot["accent"].color = info["color"]
			slot["accent"].color.a = 0.9 if lv > 0 else 0.0
	for i in _passive_slots.size():
		var slot: Dictionary = _passive_slots[i]
		var id: String = PASSIVE_ORDER[i]
		var lv := int(player.passive_levels.get(id, 0))
		slot["icon"].modulate.a = 1.0 if lv > 0 else 0.14
		slot["level"].text = str(lv) if lv > 0 else ""


func _update_encounter() -> void:
	if Game.time >= _encounter_refresh_at:
		_encounter_refresh_at = Game.time + 1.0
		_encounter_text = ""
		var event: Dictionary = manager.next_encounter()
		if not event.is_empty():
			# 격파 시각에서 시작한 휴식도 실제 등장 시각을 기준으로 초를 센다.
			var at := float(event["at"])
			var remaining := ceili(at - Game.time)
			if remaining > 0:
				_encounter_refresh_at = at - (remaining - 1)
			if remaining > 0 and remaining <= 20:
				_encounter_text = "%s 등장 %d초 전" % ["중간 보스" if event["mini"] else "보스", remaining]
				_encounter_color = UIKit.CORAL if remaining <= 5 else UIKit.GOLD_L
	if not _encounter_text.is_empty():
		timer_sub.text = _encounter_text
		timer_sub.add_theme_color_override("font_color", _encounter_color)


func _draw_enrage_mark() -> void:
	# 위아래의 홈으로 일반 체력 눈금과 폭주 경계를 구분한다.
	var tint := Color.WHITE if Settings.high_contrast_enabled() else UIKit.GOLD_L
	var height := boss_bar.size.y
	_enrage_mark.draw_rect(Rect2(-2, 0, 5, height), UIKit.INK)
	_enrage_mark.draw_rect(Rect2(0, 0, 1, height), tint)
	for y in [0, height - 4]:
		_enrage_mark.draw_rect(Rect2(-5, y, 11, 4), UIKit.INK)
		_enrage_mark.draw_rect(Rect2(-3, y + 1, 7, 2), tint)


func _offscreen_direction(enemy) -> Vector2:
	if not enemy.targetable or not is_instance_valid(player):
		return Vector2.ZERO
	var camera: Transform2D = player.get_canvas_transform()
	var point: Vector2 = camera * enemy.global_position
	if get_viewport().get_visible_rect().has_point(point):
		return Vector2.ZERO
	return (camera * player.global_position).direction_to(point)


func _update_boss_attacks(primary, is_miniboss: bool) -> void:
	var direction := _offscreen_direction(primary)
	if direction != _boss_direction:
		_boss_direction = direction
		boss_panel.queue_redraw()
	var main: Dictionary = primary.attack_warning()
	var secondary: Dictionary = {}
	var mini = Game.miniboss
	_mini_alert.visible = not is_miniboss and is_instance_valid(mini) and not mini.dead
	var mini_hint := ""
	if _mini_alert.visible:
		var mini_direction := _offscreen_direction(mini)
		if mini_direction != _mini_direction:
			_mini_direction = mini_direction
			_mini_alert.queue_redraw()
		secondary = mini.attack_warning()
		mini_hint = mini.summon_hint()
		_mini_bar.set_health(mini.hp, mini.max_hp, _mini_id != mini.get_instance_id())
		_mini_id = mini.get_instance_id()
		if secondary.is_empty():
			var status := mini_hint if not mini_hint.is_empty() else String(mini.display_name)
			_mini_attack.text = "중간 보스  ·  %s  ·  %d%%" % [status, ceili(mini.hp / mini.max_hp * 100.0)]
	var main_text := String(main.get("text", ""))
	if not secondary.is_empty():
		var mini_text := String(secondary["text"])
		if not main.is_empty():
			# 표시 시간이 같더라도 실제 발동 시각이 다르면 순서를 구분한다.
			var first := float(main["seconds"])
			var second := float(secondary["seconds"])
			if is_equal_approx(first, second):
				main_text = "동시  " + main_text
				mini_text = "동시  " + mini_text
			else:
				main_text = ("1  " if first < second else "2  ") + main_text
				mini_text = ("2  " if first < second else "1  ") + mini_text
		_mini_attack.text = "중간 보스   ·   " + mini_text
	# 공격 예고가 없는 동안만 소환 차단 방법을 안내한다.
	if main.is_empty() and secondary.is_empty():
		main_text = primary.summon_hint()
		if main_text.is_empty() and mini_hint.is_empty() and not is_miniboss:
			main_text = primary.chapter_skill_hint()
			if main_text.is_empty() and not primary.enraged:
				main_text = "체력 %d%% 미만 폭주" % roundi(GameData.BOSS_ENRAGE_RATIO * 100.0)
	if boss_attack.text != main_text:
		boss_attack.text = main_text
		# 긴 기술명과 동시 공격 순서가 붙어도 오른쪽 체력 수치와 초읽기를 겹치지 않는다.
		var width := maxf(250.0, ceilf(boss_attack.get_combined_minimum_size().x))
		boss_attack.position.x = 414.0 - width
		boss_attack.size.x = width
		boss_name.size.x = 400.0 if main_text.is_empty() else maxf(0.0, boss_attack.position.x - 20.0)


func _draw_heart_marker() -> void:
	var ink := UIKit.INK
	var tint := Color.WHITE if Settings.high_contrast_enabled() else UIKit.MINT
	_heart_marker.draw_rect(Rect2(-9, -22, 18, 16), ink)
	_heart_marker.draw_rect(Rect2(-2, -20, 4, 12), tint)
	_heart_marker.draw_rect(Rect2(-6, -16, 12, 4), tint)
	for i in 3:
		var half := 6 - 2 * i
		_heart_marker.draw_rect(Rect2(-half, -6 + i * 2, half * 2, 2), ink)
		_heart_marker.draw_rect(Rect2(1 - half, -6 + i * 2, half * 2 - 2, 1), tint)


func _draw_heart_direction() -> void:
	_draw_direction(_heart_hint, Vector2(34, 12), _heart_direction)


func _draw_direction(canvas: Control, center: Vector2, direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		return
	var tip := center + direction * 9.0
	var tail := center - direction * 8.0
	var base := center + direction * 2.0
	var side := direction.orthogonal() * 7.0
	var head := PackedVector2Array([base + side, tip, base - side])
	for width in [6.0, 3.0]:
		var tint := Color("25162c") if width > 3.0 else Color.WHITE
		canvas.draw_line(tail, tip, tint, width)
		canvas.draw_polyline(head, tint, width)


func _nearest_heart(target: Vector2) -> HEART_DROP:
	var best := INF
	var nearest: HEART_DROP
	for drop: HEART_DROP in get_tree().get_nodes_in_group("healing_drops"):
		if drop.dead or drop.player != player:
			continue
		if drop.attracted:
			return drop
		var remaining := HEART_DROP.LIFETIME - drop.age
		var distance := target.distance_to(drop.global_position)
		# 직선으로 걸어도 흡인 범위에 닿기 전에 사라지는 하트는 안내하지 않는다.
		if remaining <= 0.0 or distance > player.speed * remaining + player.pickup_radius:
			continue
		if distance < best:
			best = distance
			nearest = drop
	return nearest


func _update_heart_hint(delta: float) -> void:
	if not Game.running or not is_instance_valid(player) or player.dead \
			or (player.hp >= player.max_hp * 0.3 and player.hp < player.max_hp):
		_heart_hint.hide()
		_heart_marker.hide()
		_heart_target = null
		_heart_scan = 0.0
		return
	var target: Vector2 = player.global_position + HEART_DROP.TARGET_OFFSET
	_heart_scan -= delta
	if _heart_scan <= 0.0 or (is_instance_valid(_heart_target) and _heart_target.dead):
		_heart_target = _nearest_heart(target)
		_heart_scan = 0.15
	if not is_instance_valid(_heart_target) or _heart_target.dead:
		_heart_hint.hide()
		_heart_marker.hide()
		return
	# 무적 시간과 같은 칸을 쓰지만 전장의 하트 표식은 계속 유지한다.
	var full: bool = player.hp >= player.max_hp
	_heart_hint.visible = not _guard_label.visible \
			and (not full or target.distance_to(_heart_target.global_position) <= player.pickup_radius)
	var tint := UIKit.MINT
	if full or _heart_target.attracted:
		_heart_marker.hide()
		_heart_direction = Vector2.ZERO
		_heart_hint.text = "체력 가득" if full else "흡인 +%d" % roundi(minf(Player.HEART_HEAL, player.max_hp - player.hp))
	else:
		var camera: Transform2D = player.get_canvas_transform()
		var point := camera * _heart_target.global_position
		_heart_marker.position = ((point - root.position) / _hud_scale).round() - Vector2(0, 24)
		_heart_marker.visible = Rect2(Vector2.ZERO, root.size).has_point(_heart_marker.position)
		_heart_direction = (camera * target).direction_to(point)
		var lifetime := HEART_DROP.LIFETIME - _heart_target.age
		_heart_hint.text = "%d초" % ceili(lifetime)
		if lifetime <= HEART_DROP.EXPIRY_WARNING:
			tint = UIKit.GOLD_L
	_heart_hint.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else tint)
	_heart_hint.queue_redraw()


func warning_distance(screen_point: Vector2) -> float:
	# 경고의 위치와 크기를 스틱과 같은 뷰포트 좌표로 비교한다.
	var point := (screen_point - root.position) / _hud_scale
	var nearest := INF
	for label in _warning_labels:
		if not label.visible:
			continue
		var rect := label.get_rect()
		if label != _area_alert and label != _evade_hint:
			rect = rect.grow(18.0)
		nearest = minf(nearest, point.distance_squared_to(point.clamp(rect.position, rect.end)))
	return sqrt(nearest) * _hud_scale


func _draw_windup_arrow(label: Label, direction: Vector2) -> void:
	var side := direction.orthogonal() * 6.0
	var edge := label.size * 0.5 + direction * (51.0 if absf(direction.y) < 0.1 else 24.0)
	var tint := label.get_theme_color("font_color")
	# 먼저 닿는 방향은 밑줄로 강조해 고대비 모드에서도 순서를 알 수 있게 한다.
	if label.get_meta("leading", false):
		label.draw_rect(Rect2(6, label.size.y - 4, label.size.x - 12, 3), tint)
	# 색상 구분이 어려운 환경에서도 이중 화살표로 피격 임박을 알린다.
	if label.get_meta("urgent", false):
		var back := edge - direction * 4.0
		label.draw_polyline(PackedVector2Array([back + side, back + direction * 5.0, back - side]), tint, 2.0)
		edge += direction * 6.0
	label.draw_colored_polygon(PackedVector2Array([edge + side, edge + direction * 10.0, edge - side]), tint)


func pause_danger() -> String:
	pause_impact_time = INF
	# 정지 직전의 판정으로 안내하고, 재개 첫 화면에서 방향 경고를 다시 계산한다.
	_windup_scan = 0.0
	_impact_sides = ImpactSide.NONE
	return _update_windups(0.0, true)


func _recommend_ultimate(seconds: float) -> bool:
	return player.dash_cd > 0.0 and player.dash_cd >= seconds and player.ultimate_covers_impact(seconds)


func _dash_hint(seconds: float) -> String:
	if _recommend_ultimate(seconds):
		return "궁극기 무적 가능"
	# 재사용이 끝나더라도 지금 발동한 무적이 공격 전에 풀리면 회피를 재촉하지 않는다.
	if _touch_enabled and is_instance_valid(player.touch_controls) and player.touch_controls.is_aiming_dash():
		return "대시 조준 중"
	if player.dash_cd >= seconds and player.dash_cd > 0.0:
		return "대시 대기 %.1f초" % (ceilf(player.dash_cd * 10.0) / 10.0)
	if player.has_queued_dash():
		return "대시 예약됨"
	if player.dash_cd > 0.0:
		if player.dash_covers_impact(seconds):
			return "대시 예약 가능"
		return "대시 %.1f초 후" % (ceilf(player.dash_cd * 10.0) / 10.0)
	return "대시 타이밍" if player.dash_covers_impact(seconds) else "대시 준비 완료"


func _update_windups(delta: float, preview: bool = false) -> String:
	if not Game.running or not is_instance_valid(player) or not is_instance_valid(manager):
		if is_instance_valid(player):
			player.set_hit_warning(0, false, false)
			if is_instance_valid(player.touch_controls):
				player.touch_controls.dash_window = false
				player.touch_controls.ultimate_window = false
		_area_alert.hide()
		_evade_hint.hide()
		for label in _windup_labels:
			label.hide()
		_windup_scan = 0.0
		_impact_sides = ImpactSide.NONE
		return ""
	if not preview:
		if get_tree().paused:
			return ""
		_windup_scan -= delta
		if _windup_scan > 0.0:
			return ""
		_windup_scan = WINDUP_SCAN_INTERVAL
	var screen := Settings.display_bounds
	var camera: Transform2D = player.get_canvas_transform()
	var feet: Vector2 = camera * player.global_position
	var center: Vector2 = camera * (player.global_position + GameData.PLAYER_PROJECTILE_TARGET)
	var hud_center := (center - root.position) / _hud_scale
	var nearest := {}
	var cues: Array[Dictionary] = []
	var area_time := INF
	var area_source = null
	for enemy in manager.enemies:
		if not is_instance_valid(enemy) or enemy.dead:
			continue
		# 일반 접촉은 정지 화면에서만 확인하고, 출현 예고는 전투 중에도 알린다.
		if enemy.burrowed or (preview and enemy.charge_state != 2):
			var contact_time: float = enemy.contact_threat_time()
			if is_finite(contact_time):
				cues.append({"point": camera * enemy.global_position, "seconds": contact_time,
					"attack": "지중 출현" if enemy.burrowed else "접촉", "contact": true, "on_screen": true})
		if enemy.fuse >= 0.0 or enemy.slam_charge >= 0.0:
			var hit_time: float = enemy.area_threat_time()
			if hit_time < area_time or (area_source != null and hit_time == area_time and enemy.get_instance_id() < area_source.get_instance_id()):
				area_time = hit_time
				area_source = enemy
		if enemy.boss or enemy.miniboss:
			enemy.collect_boss_windups(screen, camera, cues, IMPACT_CUE_WINDOW)
			continue
		var cue: Dictionary = enemy.path_windup(screen, camera, IMPACT_CUE_WINDOW)
		if not cue.is_empty():
			cues.append(cue)
	var first_impact := INF
	_impact_times.fill(INF)
	if player.invuln < PROJECTILE.INCOMING_WINDOW and is_instance_valid(manager.projectiles):
		for shot in manager.projectiles.get_children():
			if shot is PROJECTILE:
				var impact: float = shot.collect_incoming(screen, camera, cues, IMPACT_CUE_WINDOW, preview)
				if not preview and impact <= IMPACT_CUE_WINDOW:
					first_impact = minf(first_impact, impact)
					var offset: Vector2 = shot.global_position - player.global_position - GameData.PLAYER_PROJECTILE_TARGET
					if offset.is_zero_approx():
						offset = -shot.velocity
					var sector := posmod(roundi(offset.angle() / (PI * 0.25)), 8)
					_impact_times[sector] = minf(_impact_times[sector], impact)
	if preview:
		var seconds := area_time
		var attack := ""
		if area_source != null:
			attack = "발밑 " + area_source.area_threat_name()
		for cue in cues:
			if cue.is_empty() or float(cue["seconds"]) >= seconds:
				continue
			seconds = float(cue["seconds"])
			var origin := feet if cue.get("contact", false) else center
			var sector := posmod(roundi(origin.angle_to_point(cue["point"]) / (PI / 4.0)), 8)
			var directions := ["오른쪽", "오른쪽 아래", "아래", "왼쪽 아래", "왼쪽", "왼쪽 위", "위", "오른쪽 위"]
			var direction: String = "발밑" if origin.is_equal_approx(cue["point"]) else directions[sector]
			attack = "%s %s" % [direction, cue["attack"]]
		if attack.is_empty():
			return ""
		pause_impact_time = seconds
		if seconds <= 0.0:
			return "%s 즉시 위험 · %s" % [attack, _dash_hint(seconds)]
		return "%s %.1f초 · %s" % [attack, ceilf(seconds * 10.0) / 10.0, _dash_hint(seconds)]
	_area_alert.visible = area_source != null
	if area_source != null:
		var urgent := area_time <= 0.25
		var tint := UIKit.CORAL if urgent else UIKit.GOLD_L
		_area_alert.text = "%s%s %.1f초" % ["! " if urgent else "", area_source.area_threat_name(), ceilf(area_time * 10.0) / 10.0]
		_area_alert.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else tint)
	var earliest := minf(area_time, first_impact)
	var body_warning := earliest <= IMPACT_CUE_WINDOW
	var contact_warning := false
	var left_time := INF
	var right_time := INF
	var center_time := area_time
	for cue in cues:
		if cue.is_empty():
			continue
		var arrival := float(cue["seconds"])
		if arrival <= IMPACT_CUE_WINDOW:
			if cue.get("contact", false):
				contact_warning = true
			else:
				body_warning = true
		earliest = minf(earliest, arrival)
		var origin := feet if cue.get("contact", false) else center
		if origin.is_equal_approx(cue["point"]):
			center_time = minf(center_time, arrival)
			continue
		var angle := origin.angle_to_point(cue["point"])
		var sector := posmod(roundi(angle / (PI / 4.0)), 8)
		if sector >= 3 and sector <= 5:
			left_time = minf(left_time, arrival)
		elif sector == 7 or sector <= 1:
			right_time = minf(right_time, arrival)
		else:
			center_time = minf(center_time, arrival)
		if cue.get("on_screen", false):
			continue
		if not nearest.has(sector) or cue["seconds"] < nearest[sector]["seconds"]:
			nearest[sector] = cue
	# 화면 안 탄환도 경고음에 반영하되 문자 안내는 화면 밖 공격에만 쓴다.
	var sectors := 0
	if is_finite(first_impact):
		for i in _impact_times.size():
			if _impact_times[i] <= first_impact + WINDUP_SCAN_INTERVAL:
				sectors |= 1 << i
			if i >= 3 and i <= 5:
				left_time = minf(left_time, _impact_times[i])
			elif i == 7 or i <= 1:
				right_time = minf(right_time, _impact_times[i])
			else:
				center_time = minf(center_time, _impact_times[i])
	player.set_hit_warning(sectors, body_warning, contact_warning)
	for i in _windup_labels.size():
		var label := _windup_labels[i]
		label.visible = nearest.has(i)
		if not label.visible:
			continue
		var cue: Dictionary = nearest[i]
		var seconds := float(cue["seconds"])
		var direction := Vector2.from_angle(i * PI / 4.0)
		var pos := hud_center + direction * 132.0 - label.size * 0.5
		label.position = pos.clamp(Vector2(18, 18), root.size - label.size - Vector2(18, 18)).round()
		label.text = "%s %.1f초" % [cue["attack"], ceilf(seconds * 10.0) / 10.0]
		var urgent := seconds <= 0.25
		var leading := seconds <= earliest + WINDUP_SCAN_INTERVAL
		if urgent != label.get_meta("urgent", false) or leading != label.get_meta("leading", false):
			label.set_meta("urgent", urgent)
			label.set_meta("leading", leading)
			label.queue_redraw()
		var tint := UIKit.CORAL if urgent else UIKit.GOLD_L
		label.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else tint)
	_evade_hint.visible = earliest <= IMPACT_CUE_WINDOW
	if is_instance_valid(player.touch_controls):
		player.touch_controls.dash_window = _evade_hint.visible and player.dash_covers_impact(earliest)
		player.touch_controls.ultimate_window = _evade_hint.visible and _recommend_ultimate(earliest)
	if _area_alert.visible or _evade_hint.visible:
		var gap := _area_alert.size.y + 2.0 if _area_alert.visible else 0.0
		var height := gap + (_evade_hint.size.y if _evade_hint.visible else 0.0)
		var top := hud_center + Vector2(-_area_alert.size.x * 0.5, 48.0)
		_area_alert.position = top.clamp(Vector2(8, 8), root.size - Vector2(_area_alert.size.x + 8, height + 8)).round()
		_evade_hint.position = _area_alert.position + Vector2(0, gap)
	if _evade_hint.visible:
		_evade_hint.text = _dash_hint(earliest)
		var tint := UIKit.GOLD_L
		if _recommend_ultimate(earliest):
			tint = UIKit.GOLD_L
		elif player.dash_cd > 0.0 and player.dash_cd >= earliest:
			tint = UIKit.CORAL
		elif player.dash_cd <= 0.0 and player.dash_covers_impact(earliest):
			tint = UIKit.MINT
		_evade_hint.add_theme_color_override("font_color", Color.WHITE if Settings.high_contrast_enabled() else tint)
	_play_impact_warning(left_time, center_time, right_time, screen.size.x)
	return ""


func _play_impact_warning(left_time: float, center_time: float, right_time: float, width: float) -> void:
	if Settings.volumes["warning"] == 0:
		_impact_sides = ImpactSide.NONE
		return
	if not Settings.directional_audio:
		center_time = minf(center_time, minf(left_time, right_time))
		left_time = INF
		right_time = INF
	# 이미 알린 탄막이 반대편에서 새로 시작한 공격의 경고를 막지 않게 한다.
	var release := IMPACT_CUE_WINDOW + WINDUP_SCAN_INTERVAL
	if left_time > release:
		_impact_sides &= ~ImpactSide.LEFT
	elif _impact_sides & ImpactSide.LEFT:
		left_time = INF
	if right_time > release:
		_impact_sides &= ~ImpactSide.RIGHT
	elif _impact_sides & ImpactSide.RIGHT:
		right_time = INF
	if center_time > release:
		_impact_sides &= ~ImpactSide.CENTER
	elif _impact_sides & ImpactSide.CENTER:
		center_time = INF
	var next_hit := minf(center_time, minf(left_time, right_time))
	if next_hit > IMPACT_CUE_WINDOW:
		return
	# 한 번의 탐색 간격 안에 겹치는 공격은 중앙에서 한 번만 재생한다.
	var cutoff := minf(IMPACT_CUE_WINDOW, next_hit + WINDUP_SCAN_INTERVAL)
	var pending: int = ImpactSide.NONE
	if left_time <= cutoff:
		pending |= ImpactSide.LEFT
	if right_time <= cutoff:
		pending |= ImpactSide.RIGHT
	if center_time <= cutoff:
		pending |= ImpactSide.CENTER
	var offset := 0.0
	if pending == ImpactSide.LEFT or pending == ImpactSide.RIGHT:
		offset = -width if pending == ImpactSide.LEFT else width
	if Audio.play_cue("피격 임박", offset, true):
		_impact_sides |= pending


func tick(delta: float) -> void:
	_time += delta
	_update_windups(delta)
	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - delta)
		if _combo_timer <= 0.0:
			_combo = 0
			if _combo_label != null:
				_combo_label.visible = false
	if Game.running:
		var st := Game.stage_data()
		if Game.is_endless():
			timer_label.text = GameData.format_time(Game.time)
			timer_label.add_theme_color_override("font_color", UIKit.GOLD_L)
			var boss_at: float = manager.next_boss_time()
			if is_finite(boss_at):
				var left := ceilf(maxf(0.0, boss_at - Game.time))
				timer_sub.text = "%d차 보스까지 %s" % [Game.endless_boss_wave + 1, GameData.format_time(left)]
			else:
				timer_sub.text = "무한 · %d차 보스전" % Game.endless_boss_wave
			timer_sub.add_theme_color_override("font_color", UIKit.MUTED)
		elif Game.is_daily():
			timer_label.text = GameData.format_time(ceilf(Game.time_left()))
			timer_label.add_theme_color_override("font_color", UIKit.GOLD_L)
			var daily_mod: Dictionary = Game.daily_info.get("modifier", {})
			timer_sub.text = "오늘의 도전 · %s" % String(daily_mod.get("name", ""))
			timer_sub.add_theme_color_override("font_color", UIKit.MUTED)
		else:
			var t := Game.time_left()
			timer_label.text = GameData.format_time(ceilf(t))
			if t <= 35.0:
				var pulse := 0.65 + 0.35 * absf(sin(_time * 6.0))
				timer_label.add_theme_color_override("font_color", UIKit.CORAL.lerp(UIKit.GOLD_L, pulse))
				timer_sub.text = String(st.get("goal", "새벽까지"))
				timer_sub.add_theme_color_override("font_color", UIKit.CORAL)
			else:
				timer_label.add_theme_color_override("font_color", UIKit.CREAM)
				timer_sub.text = String(st.get("goal", "새벽까지")) if _stage_chip.visible else stage_label.text
				timer_sub.add_theme_color_override("font_color", UIKit.MUTED)
			if st.is_chapter_boss and is_instance_valid(Game.boss) and not Game.chapter_boss_claimed(st.chapter):
				timer_sub.text = "첫 격파 시 영구 보상"
				timer_sub.add_theme_color_override("font_color", UIKit.GOLD_L)
		_update_encounter()
		_tick_control_guide(delta)
	var b = Game.boss
	var is_miniboss := false
	if b == null or not is_instance_valid(b) or b.dead:
		b = Game.miniboss
		is_miniboss = b != null
	if b != null and is_instance_valid(b) and not b.dead:
		boss_panel.visible = true
		boss_bar.set_health(b.hp, b.max_hp, _boss_id != b.get_instance_id())
		_boss_id = b.get_instance_id()
		_enrage_mark.visible = not is_miniboss and not b.enraged
		_update_boss_attacks(b, is_miniboss)
		var prefix := "중간 보스 · " if is_miniboss and boss_attack.text.is_empty() else ""
		if b.enraged:
			prefix = "폭주 · "
		boss_name.text = prefix + String(b.display_name)
		var percent := ceili(clampf(b.hp / b.max_hp, 0.0, 1.0) * 100.0)
		var below: bool = b.enraged and percent == roundi(GameData.BOSS_ENRAGE_RATIO * 100.0)
		boss_hp_text.text = ("<" if below else "") + "%d%%" % percent
		boss_bar.fill_color = b.color if is_miniboss else (
			Color(1.0, 0.28, 0.3) if b.enraged else Color(0.78, 0.35, 0.9))
	else:
		boss_panel.visible = false
	var guard_tenths := 0
	if is_instance_valid(player) and not player.dead:
		guard_tenths = ceili(player.invuln * 10.0)
	if guard_tenths != _guard_tenths:
		_guard_tenths = guard_tenths
		_guard_label.visible = guard_tenths > 0
		_guard_label.text = "무적 %.1f초" % (guard_tenths / 10.0) if guard_tenths > 0 else ""
	_update_heart_hint(delta)
	# 저체력 표시도 섬광 감소 설정에 맞춘다.
	if player != null and is_instance_valid(player) and player.hp < player.max_hp * 0.3:
		var pulse := 0.5 + 0.5 * sin(_time * 7.0) * Settings.flash_scale_value()
		hp_bar.fill_color = Color(0.95, 0.25, 0.24).lerp(Color(1.0, 0.55, 0.3), pulse)
	# 대시 재사용 시간과 궁극기 충전량
	if player != null and is_instance_valid(player):
		var dash_frac := clampf(player.dash_cd / maxf(0.001, player.dash_cd_max), 0.0, 1.0)
		var dh := 28.0 * dash_frac
		_dash_overlay.visible = dash_frac > 0.001
		_dash_overlay.position.y = 2.0 + (28.0 - dh)
		_dash_overlay.size.y = dh
		if not _touch_enabled:
			var queued: bool = player.has_queued_dash()
			var reservable: bool = player.dash_cd > 0.0 and player.dash_cd <= Player.DASH_BUFFER
			_dash_status.visible = player.dash_cd > 0.0
			if queued or reservable:
				_dash_status.text = "예약됨" if queued else "예약가능"
				_dash_status.modulate = UIKit.GOLD_L
			elif _dash_status.visible:
				_dash_status.text = "%.1f초" % (ceilf(player.dash_cd * 10.0) / 10.0)
				_dash_status.modulate = UIKit.CREAM
		var ult_frac := clampf(1.0 - player.ultimate_charge / maxf(0.001, player.ultimate_max), 0.0, 1.0)
		var uh := 28.0 * ult_frac
		_ult_overlay.visible = ult_frac > 0.001
		_ult_overlay.position.y = 2.0 + (28.0 - uh)
		_ult_overlay.size.y = uh
		var ready: bool = player.ultimate_charge >= player.ultimate_max
		# 대상 수는 충전 완료 중에만 갱신하고, 두 조작 방식이 같은 집계값을 사용한다.
		var note := ""
		if ready and is_instance_valid(manager):
			_ult_scan -= delta
			if not _ult_ready or _ult_scan <= 0.0:
				_ult_targets = manager.ultimate_target_count()
				_ult_scan = 0.15
			note = "적 %d" % _ult_targets
		elif not player.pending_strikes.is_empty():
			note = "후속 %d" % player.pending_strikes.size()
		if _touch_enabled and is_instance_valid(player.touch_controls):
			player.touch_controls.ultimate_note = note
		else:
			var remaining: int = player.ultimate_kills_left()
			_ult_status.visible = remaining > 0 or not note.is_empty()
			if not note.is_empty():
				_ult_status.text = note
			elif remaining > 0:
				_ult_status.text = "%d킬 남음" % remaining if remaining <= 5 else "%d%%" % floori(player.ultimate_charge * 100.0 / player.ultimate_max)
		if ready != _ult_ready:
			_ult_ready = ready
			_ult_slot.add_theme_stylebox_override("panel", UIKit.style(
				Color(0.13, 0.11, 0.07, 0.98) if ready else Color(0.045, 0.07, 0.105, 0.95),
				UIKit.GOLD if ready else UIKit.BORDER, 2))
			_ult_icon.modulate = Color(1.0, 1.0, 1.0, 1.0) if ready else Color(1.0, 1.0, 1.0, 0.8)
			_ult_key.add_theme_color_override("font_color", UIKit.GOLD if ready else UIKit.MUTED)


func show_warning(text: String, duration: float = 3.0) -> void:
	_warning_id += 1
	warning_label.text = text
	var achievement := text.begins_with("업적 달성")
	warning_panel.add_theme_stylebox_override("panel", UIKit.style(
		Color(0.09, 0.08, 0.045, 0.96) if achievement else Color(0.10, 0.045, 0.055, 0.96),
		UIKit.GOLD if achievement else Color(0.95, 0.45, 0.4, 0.95), 2))
	var warning_accent := warning_panel.get_node_or_null("Accent") as ColorRect
	if warning_accent != null:
		warning_accent.color = UIKit.GOLD if achievement else UIKit.CORAL
	UIKit.set_panel_alert(warning_panel, not achievement)
	warning_label.add_theme_color_override("font_color", UIKit.GOLD_L if achievement else Color(1.0, 0.82, 0.7))
	warning_panel.visible = true
	warning_panel.modulate.a = 0.0
	warning_panel.scale = Vector2(0.92, 0.92)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(warning_panel, "modulate:a", 1.0, 0.18)
	tw.tween_property(warning_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _warning_tw != null and _warning_tw.is_valid():
		_warning_tw.kill()
	_warning_tw = create_tween()
	_warning_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_warning_tw.tween_interval(duration)
	_warning_tw.tween_property(warning_panel, "modulate:a", 0.0, 0.3)
	_warning_tw.tween_callback(func(): warning_panel.visible = false)
