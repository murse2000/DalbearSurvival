extends Control

## 달빛 숲 로비와 이어하기 메뉴

const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const CheckpointChoice := preload("res://scripts/ui/checkpoint_choice.gd")
const Camp := preload("res://scripts/ui/camp.gd")

var _args: PackedStringArray
var _bg: TextureRect
var _camp: Camp
var _footer: TextureRect
var _sky_fade: TextureRect
var _fireflies: CPUParticles2D
var _content: Control
var _party: Panel
var _ticker: Panel
var _balances: Label
var _attendance: Button
var _cloud_choice: Button
var _reward_date := ""
var _summon: Button
var _party_page := "무기"
var _party_tabs: Array[Button] = []
var _preview_new := false
var _saved_party: Dictionary = {}
var _shown_checkpoint: Dictionary = {}
var _domain: Label
var _credits: Label
var _version: Label
var _start_btn: Button
var _resume_art: TextureRect
var _resume_emblem: TextureRect
var _resume_stage: Label
var _resume_clock: Label
var _new_run_btn: Button
var _continue_info: Label
var _continue_status: Label
var _record_label: Label
var _hint_label: Label
var _button_row: HBoxContainer
var _starting := false
var _has_saved_run := false
var _settings_panel: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Game.running = false
	Engine.time_scale = 1.0
	get_tree().paused = false
	_args = Game.development_args()
	Audio.play_theme(Audio.CAMP)
	Audio.set_music_pitch(1.0)
	Audio.set_music_volume(-18.0, 0.65)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_build()
	_refresh_input_hint()
	Settings.display_bounds_changed.connect(_fit_title)
	if "--capture-title" in _args:
		_capture()
	if "--capture-settings" in _args:
		_capture_settings()
	if "--test-settings" in _args:
		_test_settings()
	if "--test-title-continue" in _args:
		_test_title_continue()
	if "--test-title-resume" in _args:
		_test_title_resume()
	if "--test-title-layout" in _args:
		_test_title_layout.call_deferred()
	if "--smoke-start" in _args:
		Game.clear_run_checkpoint()
		_refresh_continue()
		_start.call_deferred()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var sky := ColorRect.new()
	sky.color = UIKit.INK
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_bg)
	_sky_fade = _edge_shade(true)
	_bg.add_child(_sky_fade)
	_camp = Camp.new()
	_bg.add_child(_camp)
	_build_fireflies()
	# 풀과 바위의 윤곽이 기록·키 안내 글자에 비치지 않도록 아래쪽만 어둡게 한다.
	_footer = _edge_shade(false)
	add_child(_footer)
	Settings.changed.connect(_apply_lobby_motion)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)

	_party = UIKit.panel(Color("101731"), UIKit.GOLD, 2)
	UIKit.place(_party, 0, -86, 460, 74)
	_content.add_child(_party)
	for caption in ["이어하기 편성", "새 전투 편성"]:
		var tab := UIKit.button(caption, Vector2(226, 46))
		tab.position = Vector2(234 * _party_tabs.size(), -140)
		tab.add_theme_font_size_override("font_size", 20)
		tab.pressed.connect(_switch_party.bind(_party_tabs.size() == 1))
		_party_tabs.append(tab)
		_content.add_child(tab)

	_start_btn = UIKit.button("모험 시작", Vector2(460, 88))
	UIKit.apply_tab_style(_start_btn, true)
	_start_btn.add_theme_font_size_override("font_size", 36)
	_start_btn.pressed.connect(_start)
	_content.add_child(_start_btn)
	_resume_art = TextureRect.new()
	_resume_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_resume_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_resume_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_resume_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.place(_resume_art, 14, 13, 116, 62)
	_start_btn.add_child(_resume_art)
	_resume_emblem = TextureRect.new()
	_resume_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resume_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	UIKit.place(_resume_emblem, 6, 5, 22, 22)
	_resume_art.add_child(_resume_emblem)
	_resume_stage = UIKit.label("", 16, UIKit.CREAM, 4)
	UIKit.place(_resume_stage, 6, 34, 104, 24)
	_resume_art.add_child(_resume_stage)
	_resume_clock = UIKit.label("", 18, UIKit.CREAM)
	_resume_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resume_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_resume_clock.add_theme_stylebox_override("normal", UIKit.style(UIKit.INK, UIKit.GOLD_L, 2, 0, 9))
	UIKit.place(_resume_clock, 330, 13, 116, 62)
	_start_btn.add_child(_resume_clock)
	_start_btn.grab_focus()
	_button_row = HBoxContainer.new()
	_button_row.position.y = 100
	_button_row.add_theme_constant_override("separation", 8)
	_content.add_child(_button_row)
	for item in [["달곰", "heart", _open_characters], ["동료", "star", _open_companions],
			["장비", "armor", _open_equipment], ["소환", "moon", _open_gacha],
			["업적·수첩", "trophy", _open_journal]]:
		# 편성 카드와 같은 폭 안에서 글자가 긴 두 버튼에 여백을 더 둔다.
		var width := 94 if item[1] in ["moon", "trophy"] else 80
		var button := UIKit.button(item[0], Vector2(width, 72))
		button.name = item[0]
		button.icon = load("res://assets/art/ui/icon_%s.png" % item[1])
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("icon_max_width", 28)
		button.add_theme_constant_override("h_separation", 1)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(item[2])
		if item[1] == "moon":
			_summon = button
		elif item[1] == "star":
			button.tooltip_text = "새 전투 동료 편성 [F] · 이어하기 편성은 유지됩니다"
		elif item[1] == "trophy":
			button.tooltip_text = "업적 · 탐사 수첩 · 달곰 이야기"
		_button_row.add_child(button)

	_ticker = UIKit.panel(UIKit.BG, UIKit.GOLD, 2)
	_ticker.size = Vector2(336, 48)
	add_child(_ticker)
	_balances = UIKit.label("", 15, UIKit.GOLD_L)
	UIKit.place(_balances, 12, 2, 138, 44)
	_ticker.add_child(_balances)
	_attendance = UIKit.button("출석 보상 받기", Vector2(204, 44))
	UIKit.apply_tab_style(_attendance, true)
	_attendance.position = Vector2(132, 56)
	_attendance.add_theme_font_size_override("font_size", 17)
	_attendance.pressed.connect(_claim_attendance)
	_ticker.add_child(_attendance)
	_cloud_choice = UIKit.button("기록 선택", Vector2(124, 44))
	_cloud_choice.position = Vector2(0, 56)
	_cloud_choice.add_theme_font_size_override("font_size", 16)
	_cloud_choice.tooltip_text = "자동 업로드 보류 중 · 기기와 클라우드 기록 비교"
	_cloud_choice.pressed.connect(_open_cloud_choice)
	_ticker.add_child(_cloud_choice)
	var settings := UIKit.button("설정", Vector2(84, 44))
	settings.position = Vector2(158, 2)
	settings.add_theme_font_size_override("font_size", 18)
	settings.pressed.connect(_open_settings)
	_ticker.add_child(settings)
	var quit := UIKit.button("종료", Vector2(84, 44))
	quit.position = Vector2(250, 2)
	quit.add_theme_font_size_override("font_size", 18)
	quit.pressed.connect(_quit)
	_ticker.add_child(quit)

	_new_run_btn = UIKit.button("전선 선택", Vector2(128, 42))
	_new_run_btn.position.y = 184
	_new_run_btn.add_theme_font_size_override("font_size", 18)
	_new_run_btn.pressed.connect(func():
		if _preview_new:
			_continue_run()
		else:
			_new_adventure()
	)
	_content.add_child(_new_run_btn)
	_continue_info = UIKit.label("", 14, UIKit.CREAM, 3)
	UIKit.place(_continue_info, 140, 183, 320, 21)
	_continue_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_content.add_child(_continue_info)
	_continue_status = UIKit.label("", 14, UIKit.MINT, 3)
	UIKit.place(_continue_status, 140, 205, 320, 21)
	_continue_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_content.add_child(_continue_status)
	_record_label = UIKit.label(Game.record_text(), 15, UIKit.MINT, 3)
	_content.add_child(_record_label)
	_hint_label = UIKit.label("", 13, UIKit.CREAM, 3)
	_content.add_child(_hint_label)
	var domain := UIKit.label("dalbear.com", 17, UIKit.GOLD, 3)
	domain.position = Vector2(96, 664)
	add_child(domain)
	_domain = domain
	var credits := UIKit.label("무료 에셋 Kenney (CC0) · Galmuri 폰트 (OFL) · Godot 4.7", 12, UIKit.MUTED, 3)
	credits.position = Vector2(96, 690)
	add_child(credits)
	_credits = credits
	var version_text := String(ProjectSettings.get_setting("application/config/version", "1.0"))
	var version := UIKit.label("v%s  ·  MOONLIT EARTH" % version_text, 12, UIKit.MUTED, 3)
	version.position = Vector2(1030, 690)
	version.size = Vector2(220, 20)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version)
	_version = version

	_settings_panel = SettingsPanel.new()
	add_child(_settings_panel)
	PlayGames.cloud_loaded.connect(_on_cloud_loaded)
	PlayGames.status_changed.connect(_refresh_cloud_choice)
	_refresh_cloud_choice()
	if not Game.profile_notice.is_empty():
		PlayGames.cloud_saved.connect(_on_recovery_saved)
	_refresh_continue()
	var day_timer := Timer.new()
	day_timer.wait_time = 15.0
	day_timer.timeout.connect(func() -> void:
		if _reward_date != Game.daily_key():
			_refresh_rewards()
	)
	add_child(day_timer)
	day_timer.start()

	if Settings.animation_scale_value() > 0.0:
		_content.modulate.a = 0.8
		var tw := create_tween()
		tw.tween_property(_content, "modulate:a", 1.0, 0.3)


func _edge_shade(upper: bool) -> TextureRect:
	var shade := GradientTexture2D.new()
	shade.fill_to = Vector2.DOWN
	shade.gradient = Gradient.new()
	var clear := Color(UIKit.INK, 0.0)
	if upper:
		shade.gradient.colors = PackedColorArray([UIKit.INK, clear])
	else:
		shade.gradient.offsets = PackedFloat32Array([0.0, 0.26, 1.0])
		shade.gradient.colors = PackedColorArray([clear, Color(UIKit.INK, 0.86), UIKit.INK])
	var edge := TextureRect.new()
	edge.texture = shade
	edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return edge


func _fit_title() -> void:
	var viewport := get_viewport_rect().size
	var bounds := Settings.display_bounds
	var vp := bounds.size
	var portrait := vp.y > vp.x * 1.18
	var folded := not portrait and vp.y >= vp.x * 0.8
	var design := Vector2(720, 1280) if portrait else Vector2(1280, 720)
	_bg.texture = load("res://assets/art/ui/lobby_vertical.png" if portrait else "res://assets/art/ui/lobby.png")
	var art_scale := minf(vp.x / design.x, vp.y / design.y)
	_bg.size = design * art_scale
	_bg.position = bounds.position + (vp - _bg.size) * 0.5
	# 폴더블 내부 화면에서는 캠프 아래 두 열의 메뉴를 위한 공간을 확보한다.
	if folded:
		_bg.position.y = bounds.position.y + (vp.y - 960 * art_scale) * 0.48
	_sky_fade.size = Vector2(_bg.size.x, 75 * art_scale)
	_sky_fade.visible = _bg.position.y > 1.0
	_fireflies.position = viewport * 0.5
	_camp.size = design
	_camp.scale = Vector2.ONE * art_scale
	_camp.arrange(portrait, folded)
	_fit_ticker()
	var footer_top := 1074.0 if portrait else (654.0 if folded else 635.0)
	_footer.position = Vector2(0, _bg.position.y + footer_top * art_scale)
	_footer.size = Vector2(viewport.x, (design.y - footer_top) * art_scale)
	var below_art := bounds.end.y - _bg.get_rect().end.y
	if folded:
		_content.scale = Vector2.ONE * art_scale * 1.27
		_content.position = _bg.position + Vector2(40, 670) * art_scale
	elif portrait:
		# 긴 커버 화면의 아래 여백을 편성 탭부터 기록까지의 영역에 배분한다.
		var zoom := minf(1.35, 1.10 + below_art / (430.0 * art_scale)) if _has_saved_run else 1.35
		_content.scale = Vector2.ONE * art_scale * zoom
		var origin := 732 + 160 * zoom if _has_saved_run else 752 + 86 * zoom
		_content.position = _bg.position + Vector2(360 - 230 * zoom, origin) * art_scale
	else:
		_content.scale = Vector2.ONE * art_scale
		_content.position = _bg.position + Vector2(92, 472) * art_scale
	_party.position.y = 7 if folded else -86
	_start_btn.position.x = 484 if folded else 0
	var action_height := 66 if portrait else 56
	_new_run_btn.size.y = action_height
	_new_run_btn.position = Vector2(484, 116) if folded else Vector2(0, 180)
	_continue_info.position = _new_run_btn.position + Vector2(140, action_height * 0.5 - 22)
	_continue_status.position = _continue_info.position + Vector2(0, 22)
	# 이어하기 탭은 가로 로고 위에, 세로와 폴더블에서는 편성 카드 위에 붙인다.
	for tab in _party_tabs:
		tab.size.y = action_height
		tab.position.y = -58 if folded else (-160 if portrait else -460)
	if folded:
		_record_label.position = Vector2(0, -84) if _has_saved_run else Vector2(484, 111)
		_hint_label.position = Vector2(484, 142)
	else:
		_record_label.position = Vector2(0, (250 if portrait else -398) if _has_saved_run else 187)
		_hint_label.position = Vector2(0, 216)
	_hint_label.visible = not _has_saved_run
	var footer_scale := art_scale * 1.35 if portrait else minf(1.0, art_scale)
	_credits.add_theme_font_size_override("font_size", 14 if portrait else 12)
	_credits.reset_size()
	_version.add_theme_font_size_override("font_size", 14 if portrait else 12)
	_version.size = Vector2(220 if portrait else 190, 20)
	for label in [_domain, _credits, _version]:
		label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		label.scale = Vector2.ONE * footer_scale
	var left := 20.0 if portrait else 566.0
	_domain.position = _bg.position + Vector2(left, design.y - (66 if portrait else 31)) * art_scale
	if portrait:
		_domain.position.y += below_art
	_credits.position = _domain.position + (Vector2(0, 32) if portrait else Vector2(123, 3)) * art_scale
	_version.position = Vector2(_bg.get_rect().end.x - (_version.size.x + 20) * footer_scale, _domain.position.y)
	if folded:
		var baseline := bounds.end.y - 42 * art_scale
		_domain.position = Vector2(bounds.position.x + 40 * art_scale, baseline)
		_credits.position = Vector2(bounds.get_center().x - _credits.size.x * footer_scale * 0.5, baseline)
		_version.position.y = baseline


func _fit_ticker() -> void:
	var bounds := Settings.display_bounds
	var stacked := bounds.size.y < bounds.size.x * 0.8
	# 2단으로 쌓으면 세로 화면의 로고를 덮으므로 보이는 버튼만 한 줄로 정렬한다.
	var width := 336.0
	for button in [_attendance, _cloud_choice]:
		if not stacked and button.visible:
			button.position = Vector2(width + 6, 2)
			width += button.custom_minimum_size.x + 8
		else:
			button.position = Vector2(132 if button == _attendance else 0, 66)
	var zoom := minf((1.0 if stacked else 1.45) * _camp.scale.x, (bounds.size.x - 36.0) / width)
	var portrait := bounds.size.y > bounds.size.x * 1.18
	var height := ceili(72.0 * _camp.scale.x / zoom) if portrait and zoom > 0.0 else 54
	_ticker.size = Vector2(width, height + 4)
	_balances.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for child in _ticker.get_children():
		child.size.y = height
	_ticker.scale = Vector2.ONE * zoom
	_ticker.position = bounds.position + Vector2(bounds.size.x - width * zoom - 18, 14)


func _build_fireflies() -> void:
	var p := CPUParticles2D.new()
	_fireflies = p
	p.texture = load("res://assets/art/fx/firefly.png")
	p.position = Vector2(640, 380)
	p.amount = roundi(55.0 * Settings.particle_scale())
	p.lifetime = 7.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 420.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector2(0, -1.5)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.color = Color(1, 0.85, 0.5, 0.7)
	p.local_coords = false
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	add_child(p)
	_apply_lobby_motion()


func _apply_lobby_motion() -> void:
	var motion := Settings.animation_scale_value()
	_fireflies.visible = motion > 0.0
	_fireflies.emitting = motion > 0.0
	_fireflies.speed_scale = motion
	var count := roundi(55.0 * Settings.particle_scale())
	if _fireflies.amount != count:
		_fireflies.amount = count


func _start() -> void:
	if _starting:
		return
	# 이어하기를 누른 뒤 기록을 읽지 못해도 새 전투로 넘어가지 않는다.
	if _has_saved_run and not _preview_new:
		_continue_run()
	else:
		_new_adventure()


func _continue_run() -> void:
	if _starting:
		return
	_starting = true
	Audio.play_click()
	if not Game.resume_run_checkpoint(_shown_checkpoint):
		_starting = false
		var previous := _shown_checkpoint
		_refresh_continue()
		if previous != _shown_checkpoint:
			_record_label.text = "전투 기록 변경 · 편성을 다시 확인하세요" if _has_saved_run else "이어갈 전투가 없습니다. 기록을 확인하세요."
			if not _shown_checkpoint.notice.is_empty():
				_record_label.text = "백업 전투로 변경 · 편성을 다시 확인하세요" if _has_saved_run else "전투 기록 읽기 실패 · 원본과 백업을 유지했습니다"
			_record_label.add_theme_color_override("font_color", UIKit.GOLD_L)
			_start_btn.grab_focus()
			return
		_continue_info.text = "이어하기 실패 · 다시 시도해 주세요"
		_continue_info.add_theme_color_override("font_color", UIKit.CORAL)
		var retry := _new_run_btn if _preview_new else _start_btn
		retry.grab_focus()


func _new_adventure() -> void:
	if _starting:
		return
	_starting = true
	Audio.play_click()
	if not Game.go_stage_select():
		_starting = false
		_record_label.text = "전선 선택 화면을 열지 못했습니다. 다시 시도하세요."
		_record_label.add_theme_color_override("font_color", UIKit.CORAL)
		var button := _new_run_btn if _new_run_btn.visible and not _preview_new else _start_btn
		button.grab_focus()


func _on_recovery_saved(ok: bool, _message: String) -> void:
	if ok and Game.profile_notice.is_empty():
		_refresh_continue()
		PlayGames.cloud_saved.disconnect(_on_recovery_saved)


func _on_cloud_loaded(ok: bool, _message: String) -> void:
	if ok:
		_refresh_continue()


func _refresh_rewards() -> void:
	_balances.text = "조각  %d\n다이아  %d" % [Game.shards, Game.diamonds]
	var free := Game.daily_free_gacha_available()
	_summon.text = "무료 소환" if free else "소환"
	_summon.add_theme_color_override("font_color", UIKit.MINT if free else UIKit.CREAM)
	_reward_date = Game.daily_key()
	var day := Game.login_reward_day(_reward_date)
	_attendance.visible = day > 0
	_attendance.disabled = false
	_attendance.text = "%d일차  ·  ◆ %d 받기" % [day, Game.login_reward_amount(day)]
	_fit_ticker()


func _claim_attendance() -> void:
	var amount := Game.claim_login_reward()
	_refresh_rewards()
	if amount < 0:
		_attendance.text = "저장 실패 · 다시 받기"
		return
	if amount == 0:
		return
	_attendance.visible = true
	_attendance.disabled = true
	_attendance.text = "%d일차  ·  다이아 +%d" % [Game.gacha_login_streak, amount]
	_fit_ticker()
	Audio.play("pickup", 1.15, -3.0)


func _party_slot(row: HBoxContainer, data: Dictionary, caption: String, width: float, size_px: int, tint: Color) -> void:
	var slot := VBoxContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_theme_constant_override("separation", 2)
	slot.custom_minimum_size.x = width
	row.add_child(slot)
	slot.add_child(UIKit.icon(String(data["icon"]), minf(34.0, width)))
	var label := UIKit.label(caption, size_px, tint)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	slot.add_child(label)


func _refresh_party(snapshot: Dictionary) -> void:
	for child in _party.get_children():
		_party.remove_child(child)
		child.queue_free()
	var meta: Dictionary = snapshot.get("meta", {})
	var saved: Dictionary = snapshot.get("player", {})
	var id := String(meta.get("selected_character", Game.selected_character))
	if not CharacterData.CHARACTERS.has(id):
		id = Game.selected_character
	var info := CharacterData.get_character(id)
	var accent := CharacterData.color(id).lightened(0.3)
	_party.add_theme_stylebox_override("panel", UIKit.style(Color("101731"), accent, 2, 0, 10))
	var face := preload("res://scripts/ui/bear_preview.gd").new()
	face.setup(id, Vector2(47, 37), 1.65)
	_party.add_child(face)
	face.animate(true, false)
	if snapshot.is_empty():
		face.greet()
	var portrait := TextureRect.new()
	portrait.texture = CharacterData.portrait(id)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	UIKit.place(portrait, 22, 11, 52, 52)
	portrait.hide()
	_party.add_child(portrait)
	var emblem := preload("res://scripts/ui/bear_emblem.gd").new()
	emblem.setup(id, Vector2(6, 10), 1.0)
	portrait.add_child(emblem)
	var title := UIKit.label(CharacterData.display_name(id), 21, accent)
	UIKit.place(title, 78, 9, 80, 28)
	_party.add_child(title)
	var status := "전투력 %d" % Game.equipment_power()
	var levels: Dictionary = saved.get("weapon_levels", {})
	var evolutions: Dictionary = saved.get("evolutions", {})
	var stats := Player.starting_loadout() if snapshot.is_empty() else Player.checkpoint_starting_stats(id, saved.get("run_bonuses"))
	if snapshot.is_empty():
		levels = stats.weapons
	else:
		status = "남은 체력 <1" if saved.hp < 1.0 else "남은 체력 %d" % roundi(saved.hp)
	var detail := UIKit.label(status, 15, UIKit.CREAM)
	UIKit.place(detail, 78, 39, 132, 23)
	_party.add_child(detail)
	var health_bar: ColorRect
	var maximum := float(saved.get("max_hp", 0.0))
	if maximum > 0.0 and is_finite(maximum):
		var ratio := clampf(float(saved.hp) / maximum, 0.0, 1.0)
		status = "체력 %s / %d" % ["<1" if saved.hp < 1.0 else str(roundi(saved.hp)), roundi(maximum)]
		detail.text = status
		health_bar = ColorRect.new()
		health_bar.color = UIKit.INK
		health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(health_bar, 78, 62, 120, 5)
		_party.add_child(health_bar)
		var fill := ColorRect.new()
		fill.color = UIKit.CORAL if ratio < 0.3 else UIKit.MINT
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(fill, 0, 0, maxf(1.0, roundf(120.0 * ratio)), 5)
		health_bar.add_child(fill)

	var weapons := HBoxContainer.new()
	weapons.alignment = BoxContainer.ALIGNMENT_END
	weapons.add_theme_constant_override("separation", 6)
	weapons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.place(weapons, 212, 8, 236, 58)
	_party.add_child(weapons)
	var compact := levels.size() > 2
	var slot_width := floorf(242.0 / maxi(2, levels.size())) - 6.0
	for base in levels:
		if not GameData.WEAPONS.has(base):
			continue
		var evolved := evolutions.has(base) and GameData.EVOLUTIONS.has(base)
		var data: Dictionary = GameData.EVOLUTIONS[base] if evolved else GameData.WEAPONS[base]
		var badge := "진화" if evolved else "Lv.%d" % int(levels[base])
		var caption := badge if compact else "%s %s" % [data["name"], badge]
		_party_slot(weapons, data, caption, slot_width, 12 if compact else 13, UIKit.GOLD if evolved else UIKit.CREAM)

	var pages: Array[Control] = [weapons]
	var names := ["무기", "특성"]
	var details := [status, String(info["trait_name"])]
	var trait_text := UIKit.label(String(info["trait_desc"]), 14, UIKit.CREAM)
	UIKit.place(trait_text, 213, 5, 237, 64)
	trait_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trait_text.hide()
	_party.add_child(trait_text)
	pages.append(trait_text)
	# 전투 도중 얻은 패시브와 유물은 양쪽 모두 제외해 같은 출전 시점으로 비교한다.
	var stats_page := GridContainer.new()
	stats_page.columns = 2
	stats_page.add_theme_constant_override("h_separation", 6)
	stats_page.add_theme_constant_override("v_separation", 2)
	UIKit.place(stats_page, 212, 12, 236, 50)
	if stats.is_empty():
		stats_page.add_child(UIKit.label("이전 기록 · 출전 수치 없음", 15, UIKit.MUTED))
	else:
		for text in ["체력 %.1f" % stats.max_hp, "방어 %.1f" % stats.armor,
				"피해 ×%.2f" % stats.damage_mult, "대기 ×%.2f" % stats.cooldown_mult]:
			var stat := UIKit.label(text, 15, UIKit.CREAM)
			stat.custom_minimum_size = Vector2(114, 23)
			stats_page.add_child(stat)
	stats_page.hide()
	_party.add_child(stats_page)
	pages.append(stats_page)
	names.append("능력")
	details.append("새 출전 기본값" if snapshot.is_empty() else "출전 당시 기본값")
	if meta.get("mode") == "daily":
		var daily = meta.get("daily_info")
		var summary := Game.daily_rule_summary(daily)
		if daily is Dictionary and daily.get("modifier") is Dictionary:
			summary += "\n" + String(daily.modifier.get("desc", ""))
		var rule := UIKit.label(summary, 14, UIKit.GOLD_L)
		UIKit.place(rule, 212, 5, 236, 64)
		rule.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rule.hide()
		_party.add_child(rule)
		pages.insert(1, rule)
		names.insert(1, "일일")
		details.insert(1, "도전 시작일 기준")
	var partner := Game.run_companion(snapshot)
	var friend_face
	if not partner.is_empty():
		var friend_data := CompanionData.get_companion(partner["id"])
		var friend_row := Control.new()
		friend_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(friend_row, 212, 8, 236, 58)
		friend_face = preload("res://scripts/ui/bear_preview.gd").new()
		friend_face.setup_companion(friend_data, Vector2(29, 30), 1.5)
		friend_row.add_child(friend_face)
		var element := String(GameData.ELEMENT_NAMES[friend_data["element"]])
		var heading := UIKit.label("%s Lv.%d  ·  %s" % [friend_data["name"], partner["level"], element], 16, UIKit.GOLD_L)
		UIKit.place(heading, 64, 0, 172, 20)
		friend_row.add_child(heading)
		var interval := CompanionData.attack_interval(friend_data, partner["level"])
		var role := String(CompanionData.ROLES[friend_data["kind"]])
		if friend_data["kind"] == "heal":
			role += " +%d" % int(CompanionData.healing(partner["level"]))
		var summary := UIKit.label("%s\n공격 간격 %.2f초" % [role, interval], 14, UIKit.CREAM)
		UIKit.place(summary, 64, 20, 172, 38)
		friend_row.add_child(summary)
		friend_row.hide()
		_party.add_child(friend_row)
		pages.append(friend_row)
		names.append("동료")
		details.append("출전 예정 동료" if snapshot.is_empty() else "함께 출전한 동료")
	elif _has_saved_run:
		var empty := UIKit.label("동료 없이 출전" if snapshot.is_empty() else "동료 없이 시작한 전투", 16, UIKit.CREAM)
		UIKit.place(empty, 212, 8, 236, 58)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.hide()
		_party.add_child(empty)
		pages.append(empty)
		names.append("동료")
		details.append("동료 제단에서 해금" if snapshot.is_empty() else "이어하기 편성 유지")
	# 이어하기는 출전 기본값 대신 전투 중 바꾼 목표와 보유 재료를 보여 준다.
	var goal := Game.starting_goal_for(id) if snapshot.is_empty() else String(saved.get("evolution_goal", ""))
	if GameData.EVOLUTIONS.has(goal) and not evolutions.has(goal):
		var evo: Dictionary = GameData.EVOLUTIONS[goal]
		var passive := String(evo["passive"])
		var passives: Dictionary = saved.get("passive_levels", {})
		var progress := "%s  %d/%d\n%s  %d/%d" % [
			GameData.WEAPONS[goal]["name"], levels.get(goal, 0), GameData.WEAPONS[goal]["max_level"],
			GameData.PASSIVES[passive]["name"], passives.get(passive, 0), evo["passive_level"]]
		var route := Control.new()
		UIKit.place(route, 210, 8, 240, 58)
		var icon := UIKit.icon(String(evo["icon"]), 42)
		icon.position = Vector2(4, 8)
		route.add_child(icon)
		var materials := UIKit.label(progress, 15, UIKit.MINT)
		UIKit.place(materials, 56, 0, 182, 58)
		materials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		route.add_child(materials)
		route.hide()
		_party.add_child(route)
		pages.append(route)
		names.append("진화")
		details.append(String(evo["name"]))

	# 저장된 선택지 순서를 유지하고 로비에서는 추첨을 실행하지 않는다.
	var ids: Array = meta.get("reward_ids", [])
	if not ids.is_empty() and ids.size() <= 3:
		var rewards := HBoxContainer.new()
		rewards.alignment = BoxContainer.ALIGNMENT_CENTER
		rewards.add_theme_constant_override("separation", 4)
		rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(rewards, 212, 8, 236, 58)
		for key in ids:
			var candidate := CheckpointChoice.saved_candidate(str(key), saved)
			if not candidate.is_empty():
				_party_slot(rewards, candidate, candidate["name"], 76.0, 12, UIKit.GOLD)
		if rewards.get_child_count() == ids.size():
			rewards.hide()
			_party.add_child(rewards)
			pages.insert(1, rewards)
			names.insert(1, "후보")
			details.insert(1, "강화 선택 후보" if int(meta.get("pending_levelups", 0)) > 0 else "유물 선택 후보")
		else:
			rewards.free()

	var revives := Player.checkpoint_revives(saved)
	var rolls := Game.starting_rerolls() if snapshot.is_empty() else int(meta["rerolls"])
	var limits := HBoxContainer.new()
	limits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	limits.add_theme_constant_override("separation", 6)
	UIKit.place(limits, 210, 10, 240, 54)
	for entry in [["부활", revives], ["다시 뽑기", rolls], ["후보 제외", int(meta.get("banishes", Game.BANISH_MAX))]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		limits.add_child(column)
		var caption := UIKit.label(entry[0], 14, UIKit.CREAM)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		var count := UIKit.label("%d회" % entry[1], 20, UIKit.MINT if entry[1] > 0 else UIKit.MUTED)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(count)
	limits.hide()
	_party.add_child(limits)
	pages.append(limits)
	names.append("횟수")
	details.append("출전 시 보유" if snapshot.is_empty() else "남은 횟수")

	var next := UIKit.label("", 14, accent)
	UIKit.place(next, 155, 10, 54, 26)
	next.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_party.add_child(next)
	# 현재 페이지는 색상과 높이로 함께 구분한다.
	var steps: Array[ColorRect] = []
	var step_width := floorf(122.0 / pages.size()) - 2.0
	for i in pages.size():
		var step := ColorRect.new()
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(step, 78 + i * (step_width + 2), 36, step_width, 2)
		_party.add_child(step)
		steps.append(step)
	var flip := Button.new()
	flip.flat = true
	flip.focus_mode = Control.FOCUS_ALL
	flip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	flip.add_theme_stylebox_override("focus", UIKit.style(Color.TRANSPARENT, UIKit.CREAM, 3, 0, 10))
	for state in ["hover", "pressed", "hover_pressed"]:
		flip.add_theme_stylebox_override(state, UIKit.style(Color(accent, 0.09), accent, 2, 0, 10))
	_party.add_child(flip)
	flip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flip.focus_neighbor_bottom = flip.get_path_to(_start_btn)
	if _has_saved_run:
		for tab in _party_tabs:
			tab.focus_neighbor_bottom = tab.get_path_to(flip)
		flip.focus_neighbor_top = flip.get_path_to(_party_tabs[int(_preview_new)])
	_start_btn.focus_neighbor_top = _start_btn.get_path_to(flip)
	# 터치는 초상화와 정보 영역을 나누고 키보드·패드의 포커스는 카드 하나로 유지한다.
	var previous := Button.new()
	previous.flat = true
	previous.focus_mode = Control.FOCUS_NONE
	previous.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UIKit.place(previous, 0, 0, 74, 74)
	for state in ["hover", "pressed", "hover_pressed"]:
		previous.add_theme_stylebox_override(state, flip.get_theme_stylebox(state))
	_party.add_child(previous)
	var arrow := UIKit.label("‹", 30, UIKit.CREAM, 2)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.add_theme_stylebox_override("normal", UIKit.style(UIKit.INK, accent, 1, 0, 6))
	UIKit.place(arrow, 2, 15, 20, 44)
	previous.add_child(arrow)
	var update_nav := func(index: int):
		next.text = String(names[index]) + " ›"
		previous.tooltip_text = "이전 · " + String(names[posmod(index - 1, names.size())])
		flip.tooltip_text = "다음 · " + String(names[(index + 1) % names.size()])
		for i in steps.size():
			steps[i].color = UIKit.CREAM if i == index else accent.darkened(0.58)
			steps[i].position.y = 35 if i == index else 36
			steps[i].size.y = 4 if i == index else 2
	var show_page := func(index: int):
		_party_page = names[index]
		for i in pages.size():
			pages[i].visible = i == index
		portrait.visible = pages[index] == trait_text
		face.visible = not portrait.visible
		face.animate(face.visible, names[index] == "진화")
		if is_instance_valid(friend_face):
			var showing_friend : bool = names[index] == "동료"
			friend_face.animate(showing_friend, false)
			if showing_friend:
				friend_face.greet()
		if face.visible:
			face.greet()
		else:
			emblem.greet()
		detail.text = details[index]
		if is_instance_valid(health_bar):
			health_bar.visible = index == 0
		update_nav.call(index)
	var turn := func(direction: int):
		show_page.call(posmod(names.find(_party_page) + direction, pages.size()))
		Audio.play_click()
	previous.pressed.connect(turn.bind(-1))
	flip.pressed.connect(turn.bind(1))
	flip.gui_input.connect(func(event: InputEvent):
		# 스틱의 연속 축 변화는 페이지를 여러 장 넘기지 않도록 기본 포커스 이동에 맡긴다.
		if not (event is InputEventKey or event is InputEventJoypadButton):
			return
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			flip.accept_event()
			turn.call(-1 if event.is_action_pressed("ui_left") else 1)
	)
	# 동료 해금이나 저장 갱신으로 탭 순서가 바뀔 수 있어 페이지 이름으로 복귀한다.
	if not names.has(_party_page):
		_party_page = names[0]
	if _party_page != names[0]:
		show_page.call(names.find(_party_page))
	else:
		update_nav.call(0)


func _resume_status(snapshot: Dictionary) -> void:
	var meta: Dictionary = snapshot.meta
	var stage := GameData.stage(meta.stage)
	var landscape := AtlasTexture.new()
	landscape.atlas = load(String(stage.thumb))
	landscape.region = stage.thumb_region
	landscape.filter_clip = true
	_resume_art.texture = landscape
	var boss_front: bool = stage.is_chapter_boss and meta.mode != "endless"
	_resume_emblem.texture = preload("res://scripts/chapter_emblem.gd").texture("crown" if boss_front else stage.chapter)
	_resume_emblem.modulate = UIKit.GOLD_L if boss_front else UIKit.CREAM
	_resume_stage.text = "전선 %s" % stage.stage_label
	if meta.mode == "endless":
		_resume_clock.text = "무한 생존\n보스 %d킬" % meta.endless_boss_kills
	else:
		var remaining := maxf(0.0, float(stage.duration) - float(meta.time))
		_resume_clock.text = "남은 시간\n" + GameData.format_time(ceilf(remaining))
	_start_btn.tooltip_text = "%s · %s\n%s" % [CharacterData.display_name(meta.selected_character), stage.name, Game.checkpoint_description(snapshot)]
	var guard := Player.resume_guard_time(snapshot.player)
	var protection := "무적 %.1f초" % (ceilf(guard * 10.0) / 10.0) if guard > 0.0 else "무적 없음"
	_start_btn.tooltip_text += "\n복귀 시 " + protection
	var wait_left := Player.resume_guard_wait(snapshot.player)
	if wait_left > 0.0:
		_start_btn.tooltip_text += "\n전투 %d초 후 복귀 보호 재사용 가능" % ceili(wait_left)
	var parts := PackedStringArray()
	var pending := int(meta.pending_levelups)
	if pending > 0:
		parts.append("강화 선택 %d회" % pending)
	var relics = snapshot.player.relics
	if relics is Array and relics.size() < RelicData.OFFER_TIMES.size() and meta.time >= RelicData.OFFER_TIMES[relics.size()]:
		parts.append("유물 선택")
	var reward_due := not parts.is_empty()
	if not snapshot.boss.is_empty() or not snapshot.miniboss.is_empty():
		var major: bool = not snapshot.boss.is_empty()
		var enemy: Dictionary = snapshot.boss if major else snapshot.miniboss
		var ratio := clampf(float(enemy.get("hp_ratio", 1.0)), 0.0, 1.0)
		parts.append("%s 체력 %d%%" % ["보스" if major else "중간 보스", ceili(ratio * 100.0)])
	if parts.size() < 2 and (wait_left > 0.0 or guard > Player.RESUME_GUARD):
		parts.append(protection)
	if parts.size() < 2:
		parts.append("처치 %d" % int(meta.kills))
	if parts.size() < 2:
		parts.append("경험치 %d/%d" % [meta.xp, meta.xp_need])
	_start_btn.tooltip_text += "\n경험치 %d/%d" % [meta.xp, meta.xp_need]
	_continue_status.text = " · ".join(parts)
	_continue_status.add_theme_color_override("font_color", UIKit.GOLD if reward_due else UIKit.MINT)


func _switch_party(preview_new: bool) -> void:
	if _starting or not _has_saved_run or _preview_new == preview_new:
		return
	_preview_new = preview_new
	_show_party()
	Audio.play_click()


func _show_party() -> void:
	for i in _party_tabs.size():
		_party_tabs[i].visible = _has_saved_run
		UIKit.apply_tab_style(_party_tabs[i], i == int(_preview_new))
	_refresh_party({} if _preview_new else _saved_party)
	var continuing := _has_saved_run and not _preview_new
	_resume_art.visible = continuing
	_resume_clock.visible = continuing
	_start_btn.tooltip_text = ""
	_start_btn.text = "이어하기" if continuing else ("전선 선택" if _preview_new else "모험 시작")
	_new_run_btn.text = "이어하기" if _preview_new else "전선 선택"
	_new_run_btn.tooltip_text = ""
	if _has_saved_run:
		_continue_info.text = Game.checkpoint_description(_saved_party)
		_continue_info.add_theme_color_override("font_color", UIKit.CREAM)
		_resume_status(_saved_party)
		if _preview_new:
			var meta: Dictionary = _saved_party.meta
			_continue_info.text = "%s · 전선 %s · %s · Lv.%d" % [
				CharacterData.display_name(meta.selected_character), GameData.stage(meta.stage).stage_label,
				GameData.format_time(meta.time), meta.level]
			_new_run_btn.tooltip_text = _start_btn.tooltip_text
			_start_btn.tooltip_text = "새 편성으로 전선을 선택합니다. 저장된 전투는 유지됩니다."


func _refresh_continue() -> void:
	_refresh_rewards()
	var checkpoint := Game.checkpoint_for_choice()
	_shown_checkpoint = checkpoint
	_saved_party = checkpoint.snapshot
	_has_saved_run = not _saved_party.is_empty()
	if not Game.title_return.is_empty():
		var previous := Game.title_return
		_preview_new = previous["preview_new"]
		_party_page = previous["page"]
		# 구경만 하고 돌아오면 원래 탭을 유지하고 실제 변경이 있을 때만 새 편성을 연다.
		if previous.character != Game.selected_character:
			_party_page = "특성"
			_preview_new = true
		elif previous.partner != Game.run_companion({}):
			_party_page = "동료"
			_preview_new = true
		elif previous.goal != Game.starting_evolution_goal and not Game.starting_evolution_goal.is_empty():
			_party_page = "진화"
			_preview_new = true
		elif previous.slots != Game.equipped or previous.stats != Player.starting_loadout() or previous.goal != Game.starting_evolution_goal:
			_party_page = "능력"
			_preview_new = true
		_button_row.get_node(previous["button"]).grab_focus()
		Game.title_return.clear()
	_preview_new = _has_saved_run and _preview_new
	_new_run_btn.visible = _has_saved_run
	_continue_info.visible = _has_saved_run
	_continue_status.visible = _has_saved_run
	_show_party()
	_camp.refresh()
	_record_label.text = Game.record_text()
	_record_label.add_theme_color_override("font_color", UIKit.MINT)
	if not Game.profile_notice.is_empty():
		_record_label.text = Game.profile_notice
		_record_label.add_theme_color_override("font_color", UIKit.GOLD_L)
	elif not checkpoint.notice.is_empty():
		_record_label.text = "백업으로 이어하기 · 최근 진행과 다를 수 있어요" if _has_saved_run else "전투 기록 읽기 실패 · 새 전투 시작 전 기록을 확인하세요"
		_record_label.add_theme_color_override("font_color", UIKit.GOLD_L)
	_fit_title()


func _quit() -> void:
	Audio.play_click()
	Audio.quit_game()


func _refresh_input_hint() -> void:
	if _hint_label == null:
		return
	if Input.get_connected_joypads().size() > 0:
		_hint_label.text = "스틱 선택  ·  A 확인  ·  편성 카드에서 방향 패드 좌우로 넘기기"
	elif OS.has_feature("mobile") or "--touch" in _args:
		_hint_label.text = "달곰을 눌러 인사하기  ·  편성 카드의 화살표로 정보 넘기기"
	else:
		_hint_label.text = "편성 카드에서 ← → 넘기기   달곰 C   동료 F   장비 I"


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_input_hint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_attendance):
		_refresh_rewards()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _settings_panel != null and _settings_panel.visible:
			_settings_panel.go_back()
		else:
			_quit()


func _refresh_cloud_choice() -> void:
	_cloud_choice.visible = PlayGames.is_signed_in() and PlayGames.automatic_upload_held()
	_fit_ticker()


func _open_cloud_choice() -> void:
	_open_settings()
	_settings_panel.open_account()
	_settings_panel.closed.connect(_return_from_cloud_choice, CONNECT_ONE_SHOT)


func _return_from_cloud_choice() -> void:
	if not _cloud_choice.visible:
		_start_btn.grab_focus()


func _open_settings() -> void:
	if _settings_panel != null:
		_settings_panel.open()


func _remember_party(button: String) -> void:
	Game.title_return = {
		"button": button, "page": _party_page, "preview_new": _preview_new,
		"character": Game.selected_character, "partner": Game.run_companion({}),
		"goal": Game.starting_evolution_goal, "slots": Game.equipped.duplicate(),
		"stats": Player.starting_loadout(),
	}


func _open_companions() -> void:
	if _starting:
		return
	Audio.play_click()
	_remember_party("동료")
	Game.go_companions("title")


func _open_equipment() -> void:
	if _starting:
		return
	Audio.play_click()
	_remember_party("장비")
	Game.go_equipment("title")


func _open_gacha() -> void:
	if _starting:
		return
	Audio.play_click()
	_remember_party("소환")
	Game.go_gacha("title")


func _open_characters() -> void:
	if _starting:
		return
	Audio.play_click()
	_remember_party("달곰")
	Game.go_characters("title")


func _open_journal() -> void:
	if _starting:
		return
	Audio.play_click()
	_remember_party("업적·수첩")
	Game.go_achievements("title")


func _unhandled_input(event: InputEvent) -> void:
	if _settings_panel != null and _settings_panel.visible:
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			get_viewport().set_input_as_handled()
			_start()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_I:
			_open_equipment()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			_open_companions()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C:
			_open_characters()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_start()


func _capture_settings() -> void:
	await get_tree().create_timer(1.0, true, false, true).timeout
	if _settings_panel != null:
		_settings_panel.open()
	await get_tree().create_timer(0.4, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "settings" + ("_portrait" if get_viewport_rect().size.y > get_viewport_rect().size.x else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	Audio.quit_game()


func _test_settings() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var original := Settings.bloom
	var original_numbers := Settings.damage_numbers
	_settings_panel.open()
	_settings_panel._switch_tab("licenses")
	var notices := _settings_panel._page_root.get_child(0) as RichTextLabel
	if notices == null or not notices.text.contains("SIL OPEN FONT LICENSE") or not notices.text.contains("Godot Engine contributors"):
		push_error("설정 검사 실패 · 폰트 또는 엔진 라이선스 누락")
		get_tree().quit(1)
		return
	_settings_panel._switch_tab("display")
	_settings_panel._on_toggle(not original, "bloom")
	var target := not original
	if Settings.bloom != target:
		push_error("SETTINGS TEST: toggle did not update value")
		get_tree().quit()
		return
	if String(_settings_panel._buttons["bloom"].text) != ("켜짐" if target else "꺼짐"):
		push_error("SETTINGS TEST: toggle label not updated")
		get_tree().quit()
		return
	Settings.load_settings()
	if Settings.bloom != target:
		push_error("SETTINGS TEST: value did not persist")
		get_tree().quit()
		return
	Settings.set_option("bloom", original)
	var old_quality := Settings.get_choice("quality")
	_settings_panel._on_choice("quality", "low")
	if Settings.get_choice("quality") != "low":
		push_error("SETTINGS TEST: quality choice did not update")
		get_tree().quit()
		return
	Settings.load_settings()
	if Settings.get_choice("quality") != "low":
		push_error("SETTINGS TEST: quality choice did not persist")
		Settings.set_choice("quality", old_quality)
		get_tree().quit()
		return
	_settings_panel._switch_tab("controls")
	if _settings_panel._tab != "controls" or not _settings_panel._buttons.has("haptics") \
			or not _settings_panel._choice_buttons.has("haptic_strength"):
		push_error("SETTINGS TEST: controls tab did not build")
		get_tree().quit()
		return
	_settings_panel._switch_tab("access")
	if _settings_panel._tab != "access" or not _settings_panel._buttons.has("high_contrast") \
			or not _settings_panel._choice_buttons.has("colorblind"):
		push_error("SETTINGS TEST: accessibility tab did not build")
		get_tree().quit()
		return
	_settings_panel._switch_tab("account")
	if _settings_panel._tab != "account" or _settings_panel._account_status == null \
			or not _settings_panel._account_buttons.has("sign_in"):
		push_error("SETTINGS TEST: account tab did not build")
		get_tree().quit()
		return
	_settings_panel._switch_tab("display")
	if _settings_panel._tab != "display" or not _settings_panel._buttons.has("bloom"):
		push_error("SETTINGS TEST: display tab did not restore")
		get_tree().quit()
		return
	_settings_panel._on_choice("quality", old_quality)
	Settings.set_option("bloom", original)
	Settings.set_option("damage_numbers", original_numbers)
	print("SETTINGS TEST OK bloom=", target, " persisted and restored=", original,
		" quality_restored=", Settings.get_choice("quality"))
	get_tree().quit()


func _test_title_layout() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var vp := get_viewport_rect().size
	# 가로 로고 하단과 세로 모닥불을 모두 보호한다. 이어하기 탭도 편성 영역에 포함한다.
	var portrait := Settings.display_bounds.size.y > Settings.display_bounds.size.x * 1.18
	var first := _party_tabs[0].get_global_rect() if portrait and _has_saved_run else _party.get_global_rect()
	if first.position.y < _bg.position.y + _bg.size.y * (0.57 if portrait else 0.52):
		errors.append("편성 UI가 로비 그림을 가립니다")
	for control in [_ticker, _attendance, _cloud_choice, _start_btn, _party, _record_label, _credits, _version]:
		if control.visible and not Settings.display_bounds.grow(2).encloses(control.get_global_rect()):
			errors.append("안전 영역을 벗어난 항목 %s" % control.name)
	if _credits.get_global_rect().intersects(_version.get_global_rect()):
		errors.append("출처와 버전이 겹칩니다")
	if _button_row == null:
		errors.append("button row missing")
	else:
		var row := _button_row.get_global_rect()
		if row.position.x < -2.0 or row.end.x > vp.x + 2.0:
			errors.append("row x %.1f..%.1f vp %.1f" % [row.position.x, row.end.x, vp.x])
		if row.position.y < -2.0 or row.end.y > vp.y + 2.0:
			errors.append("row y %.1f..%.1f vp %.1f" % [row.position.y, row.end.y, vp.y])
		for child in _button_row.get_children():
			var button := child as Control
			if button == null:
				continue
			var rect := button.get_global_rect()
			if rect.position.x < -2.0 or rect.end.x > vp.x + 2.0:
				errors.append("button %s x %.1f..%.1f" % [button.name, rect.position.x, rect.end.x])
	if errors.is_empty():
		print("TITLE LAYOUT PASS vp=%s scale=%.3f" % [str(vp), _content.scale.x])
		_quit()
		return
	push_error("TITLE LAYOUT FAIL vp=%s %s" % [str(vp), str(errors)])
	get_tree().quit(1)


func _test_title_continue() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var has_checkpoint := Game.has_run_checkpoint()
	var continue_text := _start_btn.text if _start_btn != null else ""
	var new_run_visible := _new_run_btn != null and _new_run_btn.visible
	print("TITLE CONTINUE TEST checkpoint=%s text=%s new_run=%s summary=%s" % [
		has_checkpoint, continue_text, new_run_visible, Game.run_checkpoint_summary(),
	])
	Game.clear_run_checkpoint()
	if not has_checkpoint or continue_text != "이어하기" or not new_run_visible:
		push_error("TITLE CONTINUE TEST FAILED")
		get_tree().quit(1)
		return
	print("TITLE CONTINUE TEST OK")
	get_tree().quit()


func _test_title_resume() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	if not Game.has_run_checkpoint():
		push_error("TITLE RESUME TEST: no checkpoint")
		get_tree().quit(1)
		return
	print("TITLE RESUME TEST continue ", Game.run_checkpoint_summary())
	Audio.play_click()
	Game.resume_run_checkpoint(_shown_checkpoint)


func _capture() -> void:
	await get_tree().create_timer(1.2, true, false, true).timeout
	await get_tree().process_frame
	var shot := "title"
	var view := get_viewport_rect().size
	if view.y > view.x:
		shot += "_portrait"
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	Audio.quit_game()
