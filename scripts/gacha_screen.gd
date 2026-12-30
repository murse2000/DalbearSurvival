extends Control

## Moonlit equipment summon screen. Test-currency build: real Play Billing will
## be connected after the store product IDs are ready.

const GachaFxScript := preload("res://scripts/ui/gacha_fx.gd")
const GearComparison := preload("res://scripts/ui/gear_comparison.gd")

var _portrait := false
var _reloading := false
var _busy := false
var _diamonds_label: Label
var _pity_label: Label
var _history_label: Label
var _history_btn: Button
var _newer: Button
var _older: Button
var _history_offset := -1
var _history_rows: Array[Button] = []
static var _history_review_uid := ""
static var _history_focus_uid := ""
const HISTORY_PAGE_SIZE := 3
var _message: Label
var _results: GridContainer
var _one_btn: Button
var _ten_btn: Button
var _dialog_title: Label
var _dialog_body: Label
var _comparison_scroll: ScrollContainer
var _comparison: VBoxContainer
var _manage: Button
var _review_uid := ""
var _cancel: Button
var _confirm: Button
var _pending_count := 0
var _quoted_balance := 0
var _quoted_pity := 0
var _shown_free := false
var _last_cost := 0
static var _saved_result := {}
var _review_buttons: Array[Button] = []
static var _rotation_history_offset := -1
var _skip_btn: Button
var _back_btn: Button
var _rates_btn: Button
var _rates_modal: Control
var _result_nodes: Array[Node] = []
var _reveal_token := 0
var _last_items: Array = []
var _last_free := false
var _fx


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.play_theme(Audio.CAMP)
	Audio.set_music_volume(-18.0, 1.0)
	Audio.set_music_pitch(1.0)
	_portrait = _is_portrait()
	_build()
	UIFit.wrap_menu(self, "res://assets/art/ui/menu_backdrop.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN)
	get_viewport().size_changed.connect(_on_viewport_resized)
	var login_bonus := Game.claim_login_reward()
	if login_bonus < 0 and _message != null:
		_message.text = "출석 저장 실패 · 로비에서 다시 받아 주세요."
		_message.add_theme_color_override("font_color", UIKit.CORAL)
	elif login_bonus > 0 and _message != null:
		_message.text = "출석 보상  ◆ %d  ·  %d일차" % [login_bonus, Game.gacha_login_streak]
		_message.add_theme_color_override("font_color", UIKit.GOLD_L)
	_refresh()
	if not _saved_result.is_empty():
		_last_items = _saved_result["items"]
		_last_cost = _saved_result["cost"]
		_last_free = _saved_result["free"]
		var reviewed_uid := String(_saved_result.get("uid", ""))
		var reopen := bool(_saved_result.get("comparing", false))
		_saved_result = {}
		for item in _last_items:
			var card := _make_result_card(item)
			_results.add_child(card)
			_result_nodes.append(card)
		_show_all_cards()
		_finish_message(_last_free)
		for button in _review_buttons:
			if button.get_meta("uid") == reviewed_uid:
				button.grab_focus()
				if reopen:
					_review_item(reviewed_uid)
				break
	elif _one_btn.disabled:
		_rates_btn.grab_focus()
	if _rotation_history_offset >= 0:
		_show_history(_rotation_history_offset, _history_focus_uid)
		_history_focus_uid = ""
		_rotation_history_offset = -1
		if not _history_review_uid.is_empty():
			_review_item(_history_review_uid)
			_history_review_uid = ""
	var day_timer := Timer.new()
	day_timer.wait_time = 15.0
	day_timer.timeout.connect(func() -> void:
		if not _busy and not _rates_modal.visible and _shown_free != Game.daily_free_gacha_available():
			_refresh()
	)
	add_child(day_timer)
	day_timer.start()
	var args := Game.development_args()
	if "--capture-gacha" in args:
		_capture()
	elif "--capture-gacha-fx" in args:
		_capture_fx()
	elif "--test-gacha-fx" in args:
		_test_gacha_fx()


func _is_portrait() -> bool:
	var size := get_viewport_rect().size
	return size.y > size.x


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	_rotation_history_offset = _history_offset
	if _history_offset >= 0:
		_history_review_uid = _review_uid
		var focused := get_viewport().gui_get_focus_owner()
		if focused in _history_rows:
			_history_focus_uid = String(focused.get_meta("uid"))
	if not _last_items.is_empty():
		_remember_result(_review_uid)
		_saved_result["comparing"] = _history_offset < 0 and not _review_uid.is_empty()
	get_tree().reload_current_scene.call_deferred()


func _remember_result(uid: String = "") -> void:
	# 회전과 장비 관리 복귀 시 최초 지급 결과만 복원한다.
	_saved_result = {"items": _last_items.duplicate(true), "cost": _last_cost, "free": _last_free, "uid": uid}


func _review_item(uid: String) -> void:
	if _busy or _reloading or (_rates_modal.visible and _history_offset < 0):
		return
	var item := Game.item_by_uid(uid)
	if item.is_empty():
		return
	for row in _history_rows:
		row.hide()
	_review_uid = uid
	_dialog_title.text = "%s  Lv.%d" % [EquipmentData.item_name(item), item.get("level", 1)]
	_dialog_body.hide()
	_comparison_scroll.show()
	_manage.show()
	GearComparison.build(_comparison, _comparison_scroll, item, _on_item_equipped)
	_comparison_scroll.scroll_vertical = 0
	_show_dialog(0)
	_cancel.position.x = 30


func _on_item_equipped(uid: String) -> void:
	_close_dialog()
	_message.text = EquipmentData.item_name(Game.item_by_uid(uid)) + " 장착 완료  ·  전투력 %d" % Game.equipment_power()
	_message.add_theme_color_override("font_color", UIKit.MINT)


func _manage_item() -> void:
	if _review_uid.is_empty() or _reloading:
		return
	_reloading = true
	_rotation_history_offset = _history_offset
	if _history_offset >= 0:
		_history_focus_uid = _review_uid
	if not _last_items.is_empty():
		_remember_result(_review_uid)
	Audio.play_click()
	Game.go_equipment("gacha", _review_uid)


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
	shade.color = Color(0.01, 0.02, 0.04, 0.78)
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var over := UIKit.label("MOONLIT SUMMON  ·  DALBEAR.COM", 13, UIKit.MINT)
	over.position = Vector2(26, 20) if _portrait else Vector2(56, 26)
	add_child(over)
	var title := UIKit.label("달빛 소환", 42 if _portrait else 46, UIKit.GOLD, 7)
	title.position = Vector2(24, 38) if _portrait else Vector2(52, 42)
	add_child(title)
	var sub := UIKit.label("달빛 장비를 소환합니다. 전설 장비는 이곳에서만 얻을 수 있습니다.", 13 if _portrait else 15, UIKit.CREAM)
	sub.position = Vector2(26, 94) if _portrait else Vector2(56, 98)
	sub.size = Vector2(660, 24) if _portrait else Vector2(850, 24)
	add_child(sub)

	var back := UIKit.button("← 돌아가기", Vector2(164, 42))
	back.position = Vector2(540, 22) if _portrait else Vector2(1074, 30)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_go_back)
	add_child(back)
	_back_btn = back

	var wallet := UIKit.panel(Color(0.05, 0.08, 0.12, 0.96), UIKit.GOLD.darkened(0.35), 2)
	if _portrait:
		UIKit.place(wallet, 24, 126, 300, 38)
	else:
		UIKit.place(wallet, 834, 36, 220, 42)
	add_child(wallet)
	var gem := UIKit.label("◆", 19, UIKit.GOLD)
	gem.position = Vector2(12, 5 if _portrait else 6)
	gem.size = Vector2(24, 26)
	wallet.add_child(gem)
	_diamonds_label = UIKit.label("", 16, UIKit.GOLD)
	_diamonds_label.position = Vector2(38, 5 if _portrait else 7)
	_diamonds_label.size = Vector2(170, 26)
	_diamonds_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.add_child(_diamonds_label)

	var main_panel := UIKit.panel(Color(0.045, 0.07, 0.105, 0.95), UIKit.BORDER, 2)
	if _portrait:
		UIKit.place(main_panel, 24, 178, 672, 800)
	else:
		UIKit.place(main_panel, 190, 142, 900, 466)
	add_child(main_panel)

	var rate_hint := UIKit.label("전설 %.2f%%  ·  최대 %d회 내 전설 확정  ·  10회 소환 시 에픽 이상 보장" % [
		EquipmentData.GACHA_LEGENDARY_RATE * 100.0, EquipmentData.GACHA_PITY_LIMIT], 14, UIKit.CREAM)
	rate_hint.position = Vector2(24, 14)
	main_panel.add_child(rate_hint)
	var line := ColorRect.new()
	line.color = Color(0.85, 0.68, 0.35, 0.25)
	line.position = Vector2(24, 40)
	line.size = Vector2(852 if not _portrait else 624, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_panel.add_child(line)

	_pity_label = UIKit.label("", 13, UIKit.GOLD)
	_pity_label.position = Vector2(24, 50)
	_pity_label.size = Vector2(500, 22)
	main_panel.add_child(_pity_label)

	_results = GridContainer.new()
	_results.columns = 2 if _portrait else 5
	_results.add_theme_constant_override("h_separation", 12)
	_results.add_theme_constant_override("v_separation", 12)
	if _portrait:
		_results.position = Vector2(24, 88)
		_results.size = Vector2(624, 600)
	else:
		_results.position = Vector2(24, 86)
		_results.size = Vector2(852, 280)
	main_panel.add_child(_results)

	_history_label = UIKit.label("", 14, UIKit.MUTED)
	_history_label.position = Vector2(24, 374 if not _portrait else 698)
	_history_label.size = Vector2(852 if not _portrait else 624, 22)
	_history_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_history_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	main_panel.add_child(_history_label)

	_message = UIKit.label("소환 버튼을 눌러 장비를 획득하세요.", 13, UIKit.MUTED)
	_message.position = Vector2(24, 408 if not _portrait else 730)
	_message.size = Vector2(852 if not _portrait else 624, 28)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_panel.add_child(_message)

	var one_cost := "◆ %d" % Game.GACHA_1_COST
	var ten_cost := "◆ %d" % Game.GACHA_10_COST
	_one_btn = UIKit.button("1회 소환  " + one_cost, Vector2(250, 52))
	_one_btn.position = Vector2(250, 630) if not _portrait else Vector2(44, 1000)
	_one_btn.add_theme_font_size_override("font_size", 17)
	_one_btn.pressed.connect(_request_pull.bind(1))
	add_child(_one_btn)
	_ten_btn = UIKit.button("10회 소환  " + ten_cost, Vector2(270, 52))
	_ten_btn.position = Vector2(520, 630) if not _portrait else Vector2(332, 1000)
	_ten_btn.add_theme_font_size_override("font_size", 17)
	_ten_btn.pressed.connect(_request_pull.bind(10))
	add_child(_ten_btn)

	var rates := UIKit.button("확률 보기", Vector2(150, 42))
	rates.position = Vector2(812, 630) if not _portrait else Vector2(44, 1064)
	rates.add_theme_font_size_override("font_size", 15)
	rates.pressed.connect(_open_rates)
	add_child(rates)
	_rates_btn = rates

	_history_btn = UIKit.button("소환 내역", Vector2(150, 42))
	_history_btn.position = Vector2(978, 630) if not _portrait else Vector2(210, 1064)
	_history_btn.add_theme_font_size_override("font_size", 15)
	_history_btn.pressed.connect(_show_history.bind(0))
	add_child(_history_btn)

	_fx = GachaFxScript.new()
	add_child(_fx)

	_skip_btn = UIKit.button("연출 스킵", Vector2(220, 34))
	_skip_btn.position = Vector2(530, 680) if not _portrait else Vector2(240, 1120)
	_skip_btn.add_theme_font_size_override("font_size", 14)
	_skip_btn.visible = false
	_skip_btn.pressed.connect(_skip_reveal)
	add_child(_skip_btn)

	_build_dialog()
	_one_btn.grab_focus()


func _build_dialog() -> void:
	_rates_modal = Control.new()
	_rates_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rates_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_rates_modal.visible = false
	add_child(_rates_modal)
	var dim := ColorRect.new()
	dim.color = Color(0.005, 0.01, 0.02, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rates_modal.add_child(dim)
	var panel := UIKit.panel(Color(0.05, 0.08, 0.12, 0.99), UIKit.GOLD, 3)
	if _portrait:
		UIKit.place(panel, 34, 330, 652, 520)
	else:
		UIKit.place(panel, 340, 150, 600, 420)
	_rates_modal.add_child(panel)
	_dialog_title = UIKit.label("", 28, UIKit.GOLD, 4)
	_dialog_title.position = Vector2(28, 24)
	_dialog_title.size = Vector2(panel.size.x - 56, 44)
	_dialog_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(_dialog_title)
	_dialog_body = UIKit.label("", 19 if _portrait else 17, UIKit.CREAM)
	_dialog_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIKit.place(_dialog_body, 30, 86, panel.size.x - 60, panel.size.y - 190)
	panel.add_child(_dialog_body)
	var row_height := _dialog_body.size.y / HISTORY_PAGE_SIZE
	for i in HISTORY_PAGE_SIZE:
		var row := UIKit.button("", Vector2(_dialog_body.size.x, row_height - 6))
		row.position = _dialog_body.position + Vector2(0, i * row_height)
		row.clip_text = true
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_theme_font_size_override("font_size", 17 if _portrait else 15)
		row.pressed.connect(func() -> void: _review_item(String(row.get_meta("uid"))))
		row.hide()
		panel.add_child(row)
		_history_rows.append(row)
	_comparison_scroll = ScrollContainer.new()
	_comparison_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_comparison_scroll.follow_focus = true
	_comparison_scroll.focus_mode = Control.FOCUS_ALL
	UIKit.place(_comparison_scroll, 30, 74, panel.size.x - 60, panel.size.y - 176)
	_comparison_scroll.hide()
	panel.add_child(_comparison_scroll)
	_comparison = VBoxContainer.new()
	_comparison.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comparison.add_theme_constant_override("separation", 14)
	_comparison_scroll.add_child(_comparison)
	_cancel = UIKit.button("취소", Vector2(196, 56))
	_cancel.pressed.connect(_close_dialog)
	panel.add_child(_cancel)
	_confirm = UIKit.button("소환", Vector2(270, 56))
	_confirm.position = Vector2(panel.size.x - 300, panel.size.y - 86)
	_confirm.add_theme_font_size_override("font_size", 20)
	_confirm.pressed.connect(_confirm_pull)
	panel.add_child(_confirm)
	_manage = UIKit.button("강화 · 장비 관리", Vector2(270, 56))
	_manage.position = _confirm.position
	_manage.pressed.connect(_manage_item)
	_manage.hide()
	panel.add_child(_manage)
	_newer = UIKit.button("← 최신", Vector2(150, 56))
	_older = UIKit.button("이전 →", Vector2(150, 56))
	_newer.position = Vector2(30, _confirm.position.y)
	_older.position = Vector2(panel.size.x - 180, _confirm.position.y)
	_newer.pressed.connect(func() -> void: _show_history(_history_offset - HISTORY_PAGE_SIZE))
	_older.pressed.connect(func() -> void: _show_history(_history_offset + HISTORY_PAGE_SIZE))
	panel.add_child(_newer)
	panel.add_child(_older)


func _refresh() -> void:
	if _diamonds_label != null:
		_diamonds_label.text = "%d" % Game.diamonds
	if _pity_label != null:
		_pity_label.text = "전설 확정까지 최대 %d회  ·  누적 소환 %d회" % [
			maxi(0, EquipmentData.GACHA_PITY_LIMIT - Game.gacha_pity), Game.gacha_count,
		]
	var blocked := _busy or _rates_modal.visible
	_back_btn.disabled = blocked
	_rates_btn.disabled = blocked
	_history_btn.disabled = blocked or Game.gacha_history.is_empty()
	for button in _review_buttons:
		button.disabled = blocked
	if _one_btn != null:
		if blocked:
			_one_btn.disabled = true
		elif Game.daily_free_gacha_available():
			_shown_free = true
			_one_btn.text = "오늘의 무료 소환"
			_one_btn.disabled = false
		else:
			_shown_free = false
			_one_btn.text = "1회 소환  ◆ %d" % Game.GACHA_1_COST
			_one_btn.disabled = Game.diamonds < Game.GACHA_1_COST
	if _ten_btn != null:
		_ten_btn.disabled = blocked or Game.diamonds < Game.GACHA_10_COST
	if _history_label != null:
		var recent: Array = []
		for i in range(Game.gacha_history.size() - 1, maxi(-1, Game.gacha_history.size() - 3), -1):
			var entry: Dictionary = Game.gacha_history[i]
			recent.append("%s · %s" % [
				EquipmentData.rarity_name(String(entry.get("rarity", "common"))),
				String(entry.get("name", "")),
			])
		_history_label.text = "최근 소환  ·  " + ("  /  ".join(recent) if not recent.is_empty() else "기록 없음")


func _pull(count: int, free: bool) -> void:
	if _busy:
		return
	# 무료 요청은 사용 가능 상태가 바뀌어도 다이아 소환으로 전환하지 않는다.
	var result := Game.gacha_pull(count, free)
	if not result.get("ok", false):
		_refresh()
		_message.text = String(result.get("message", "소환할 수 없습니다."))
		_message.add_theme_color_override("font_color", UIKit.CORAL)
		Audio.play_click()
		return
	Audio.play_click()
	var items: Array = result.get("items", [])
	_last_free = free
	_last_cost = int(result["cost"])
	_clear_results()
	_reveal_token += 1
	_set_busy(true)
	var ordered := items.duplicate()
	if ordered.size() > 1:
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _rarity_level(String(a.get("rarity", "common"))) < _rarity_level(String(b.get("rarity", "common")))
		)
	_last_items = ordered
	for item in ordered:
		var card := _make_result_card(item)
		_results.add_child(card)
		_result_nodes.append(card)
		card.visible = true
		card.modulate.a = 0.0
		card.scale = Vector2(0.62, 0.62)
		card.pivot_offset = card.size * 0.5
	_message.text = "달빛이 모여듭니다..."
	_message.add_theme_color_override("font_color", UIKit.GOLD_L)
	var highest := _highest_rarity(ordered)
	var level := _rarity_level(highest)
	_skip_btn.text = "연출 스킵"
	_skip_btn.visible = true
	_skip_btn.grab_focus()
	_fx.open(EquipmentData.rarity_color(highest), level)
	_summon_sequence(_reveal_token, ordered, highest, free)


func _summon_sequence(token: int, items: Array, highest: String, free: bool) -> void:
	var level := _rarity_level(highest)
	var steps := 2 + level
	var delays := [0.34, 0.44, 0.52, 0.60]
	var labels := [
		"달빛이 모여듭니다",
		"별의 파편이 반응합니다",
		"강한 기운이 감돕니다",
		"전설의 기운이 감돕니다",
	]
	Audio.play("gacha_charge", 0.82 + level * 0.1, -4.0)
	for i in steps:
		await get_tree().create_timer(float(delays[level]), true, false, false).timeout
		if token != _reveal_token:
			return
		var text := String(labels[mini(i, level)])
		if i == steps - 1:
			text = "장비의 형체가 드러납니다"
		_fx.phase(text, level, 1.0 + level * 0.35)
		if i == 1:
			Audio.play("pulse", 0.9, -5.0)
		if level >= 2 and i == steps - 2:
			Audio.play("boss", 0.68, -4.0)
			Haptics.play("miniboss", 0.55)
	if level >= 3:
		await get_tree().create_timer(0.34, true, false, false).timeout
		if token != _reveal_token:
			return
		_fx.phase("전설의 기운이 감돕니다", 3, 2.2)
		Audio.play("boss", 0.6, -1.0)
		Haptics.play("boss", 0.6)
		await get_tree().create_timer(0.5, true, false, false).timeout
		if token != _reveal_token:
			return
	_fx.burst(level)
	Audio.play("gacha_impact", 1.0 if level < 3 else 0.9, -2.0)
	if level >= 3:
		Audio.play("gacha_legendary", 1.0, -1.0)
		Haptics.play("ultimate", 0.82)
	elif level >= 2:
		Audio.play("levelup", 0.9, -3.0)
		Haptics.play("levelup", 0.8)
	await get_tree().create_timer(0.55, true, false, false).timeout
	if token != _reveal_token:
		return
	_fx.close()
	await get_tree().create_timer(0.3, true, false, false).timeout
	if token != _reveal_token:
		return
	_reveal_sequence(token, items, free)


func _reveal_sequence(token: int, items: Array, free: bool) -> void:
	_skip_btn.text = "결과 전체 공개"
	_skip_btn.visible = true
	var waits := [0.09, 0.14, 0.25, 0.44]
	for i in _result_nodes.size():
		if token != _reveal_token:
			return
		var card: Panel = _result_nodes[i]
		var item: Dictionary = items[i] if i < items.size() else {}
		var rarity := String(item.get("rarity", "common"))
		var level := _rarity_level(rarity)
		var color := EquipmentData.rarity_color(rarity)
		card.visible = true
		card.modulate.a = 0.0
		card.scale = Vector2(0.58, 0.58)
		card.rotation = -0.045 if i % 2 == 0 else 0.045
		_fx.card_burst(level, color, card.get_global_rect().get_center())
		match level:
			3:
				Audio.play("gacha_legendary", 1.08, -6.0)
				Haptics.play("levelup", 0.95)
			2:
				Audio.play("levelup", 1.16, -5.0)
				Haptics.play("levelup", 0.65)
			1:
				Audio.play("pickup", 0.92, -4.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(card, "modulate:a", 1.0, 0.22)
		tw.tween_property(card, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(card, "rotation", 0.0, 0.32).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(float(waits[level]), true, false, false).timeout
	if token != _reveal_token:
		return
	_skip_btn.visible = false
	if _rarity_level(_highest_rarity(items)) >= 3:
		await get_tree().create_timer(0.45, true, false, false).timeout
		if token != _reveal_token:
			return
	_fx.finish()
	_set_busy(false)
	_finish_message(free)


func _skip_reveal() -> void:
	if not _busy and not _skip_btn.visible:
		return
	_reveal_token += 1
	_fx.cancel()
	_show_all_cards()
	_skip_btn.visible = false
	_set_busy(false)
	_finish_message(_last_free)
	Audio.play_click()


func _show_all_cards() -> void:
	for card in _result_nodes:
		card.visible = true
		card.modulate.a = 1.0
		card.scale = Vector2.ONE
		card.rotation = 0.0


func _set_busy(value: bool) -> void:
	_busy = value
	_refresh()


func _finish_message(free: bool) -> void:
	var highest := _highest_rarity(_last_items)
	var duplicates := 0
	var shards := 0
	for item in _last_items:
		if item.get("duplicate", false):
			duplicates += 1
			shards += int(item.get("shard_gain", 0))
	var cost := "무료 소환" if free else "%d회 소환  ◆ −%d" % [_last_items.size(), _last_cost]
	_message.text = "%s  ·  새 장비 %d개" % [cost, _last_items.size() - duplicates]
	if duplicates > 0:
		_message.text += "  ·  중복 %d개 → 달빛 조각 +%d" % [duplicates, shards]
	_message.add_theme_color_override("font_color", UIKit.GOLD_L if highest == "legendary" else UIKit.MINT)
	_refresh()
	_rates_btn.grab_focus()


func _highest_rarity(items: Array) -> String:
	var highest := "common"
	for item in items:
		if item is Dictionary and _rarity_level(String(item.get("rarity", "common"))) > _rarity_level(highest):
			highest = String(item.get("rarity", "common"))
	return highest


func _rarity_level(rarity: String) -> int:
	match rarity:
		"legendary":
			return 3
		"epic":
			return 2
		"rare":
			return 1
	return 0


func _make_result_card(item: Dictionary) -> Panel:
	var rarity := String(item.get("rarity", "common"))
	var accent := EquipmentData.rarity_color(rarity)
	var card := UIKit.panel(
		Color(0.07, 0.105, 0.15, 0.98) if rarity != "legendary" else Color(0.14, 0.10, 0.035, 0.99),
		accent, 2)
	card.custom_minimum_size = Vector2(260, 88) if _portrait else Vector2(158, 122)
	card.size = card.custom_minimum_size
	card.clip_contents = true
	_add_card_aura(card, rarity)
	var icon := UIKit.icon(EquipmentData.item_icon(item), 42 if not _portrait else 48)
	icon.position = Vector2(12, 12) if not _portrait else Vector2(14, 14)
	card.add_child(icon)
	var display_name := EquipmentData.item_name(item)
	var max_chars := 7 if not _portrait else 14
	if display_name.length() > max_chars:
		display_name = display_name.left(max_chars - 1) + "…"
	var name_label := UIKit.label(display_name, 13 if not _portrait else 16, accent, 2)
	name_label.position = Vector2(60, 12) if not _portrait else Vector2(72, 15)
	name_label.size = Vector2(94, 38) if not _portrait else Vector2(180, 34)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(name_label)
	var rarity_label := UIKit.label(EquipmentData.rarity_name(rarity).to_upper(), 10 if not _portrait else 11, accent)
	rarity_label.position = Vector2(60, 58) if not _portrait else Vector2(72, 50)
	card.add_child(rarity_label)
	var type_label := UIKit.label(EquipmentData.item_short(item), 11, UIKit.MUTED)
	type_label.position = Vector2(60, 76) if not _portrait else Vector2(72, 66)
	type_label.size = Vector2(94, 18) if not _portrait else Vector2(180, 18)
	if bool(item.get("duplicate", false)):
		type_label.text = "중복 · 조각 +%d" % int(item.get("shard_gain", 0))
		type_label.add_theme_color_override("font_color", UIKit.CORAL)
	card.add_child(type_label)
	var uid := String(item.get("uid", ""))
	if not uid.is_empty() and not item.get("duplicate", false):
		var owned := not Game.item_by_uid(uid).is_empty()
		var hint := GearComparison.item_badge(uid)
		var badge := UIKit.label(hint if owned else "분해됨", 12, UIKit.MINT if owned else UIKit.MUTED)
		badge.position = Vector2(14, 65 if _portrait else 98)
		card.add_child(badge)
		if owned:
			var review := Button.new()
			review.flat = true
			review.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			review.tooltip_text = EquipmentData.item_name(item) + " · 비교 및 장착"
			review.set_meta("uid", uid)
			review.set_meta("badge", badge)
			review.disabled = _busy
			review.pressed.connect(_review_item.bind(uid))
			card.add_child(review)
			_review_buttons.append(review)
	if rarity == "legendary":
		var glow := UIKit.label("★", 14, UIKit.GOLD)
		glow.position = Vector2(136, 101) if not _portrait else Vector2(238, 64)
		glow.size = Vector2(18, 18)
		glow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		card.add_child(glow)
		var tw := glow.create_tween()
		tw.set_loops()
		tw.tween_property(glow, "modulate:a", 0.42, 0.55)
		tw.tween_property(glow, "modulate:a", 1.0, 0.55)
	return card


func _add_card_aura(card: Panel, rarity: String) -> void:
	var level := _rarity_level(rarity)
	if level <= 0:
		return
	var color := EquipmentData.rarity_color(rarity)
	var side: float = [0.0, 142.0, 168.0, 235.0][level]
	var base_alpha: float = [0.0, 0.13, 0.15, 0.20][level]
	var path := "res://assets/art/fx/glow.png" if level < 3 else "res://assets/art/fx/gacha_rays.png"
	var aura := TextureRect.new()
	aura.texture = load(path)
	aura.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	aura.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	aura.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	aura.size = Vector2(side, side)
	aura.position = (card.size - aura.size) * 0.5
	aura.pivot_offset = aura.size * 0.5
	aura.modulate = Color(color.r, color.g, color.b, base_alpha)
	aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	aura.material = mat
	card.add_child(aura)
	var tw := aura.create_tween()
	tw.set_loops()
	if level >= 3:
		tw.tween_property(aura, "rotation", TAU, 5.5)
		var pulse := aura.create_tween()
		pulse.set_loops()
		pulse.tween_property(aura, "scale", Vector2.ONE * 1.12, 1.2)
		pulse.tween_property(aura, "scale", Vector2.ONE, 1.2)
	else:
		tw.tween_property(aura, "modulate:a", base_alpha * 1.8, 0.8)
		tw.tween_property(aura, "modulate:a", base_alpha, 0.8)


func _clear_results() -> void:
	_review_buttons.clear()
	for node in _result_nodes:
		node.queue_free()
	_result_nodes.clear()


func _show_history(offset: int, focus_uid: String = "") -> void:
	var total := Game.gacha_history.size()
	if _busy or offset < 0 or offset >= total or (_rates_modal.visible and _history_offset < 0):
		return
	_history_offset = offset
	var end_index := mini(total, offset + HISTORY_PAGE_SIZE)
	_dialog_title.text = "최근 소환 내역   %d–%d / %d" % [offset + 1, end_index, total]
	_dialog_body.hide()
	for row in _history_rows:
		row.hide()
	for i in range(offset, end_index):
		var entry: Dictionary = Game.gacha_history[total - 1 - i]
		var detail := String(entry.get("date", ""))
		if entry.has("pull_size"):
			detail += "   ·   %d회 소환" % int(entry["pull_size"])
			if int(entry["pull_size"]) > 1:
				detail += " (%d/%d)" % [int(entry["pull_index"]), int(entry["pull_size"])]
			if entry.get("total_cost") != null:
				var cost := int(entry["total_cost"])
				detail += "   ·   무료" if cost == 0 else "   ·   총 ◆ −%d" % cost
		match entry.get("guarantee", ""):
			"pity": detail += "  ·  전설 보장"
			"ten": detail += "  ·  에픽 보장"
		var reward := "새 장비"
		if entry.get("duplicate", false):
			reward = "중복"
			if entry.has("shard_gain"):
				reward += " → 달빛 조각 +%d" % int(entry["shard_gain"])
		var rarity := EquipmentData.rarity_name(String(entry.get("rarity", "common")))
		var uid := String(entry.get("uid", ""))
		var button := _history_rows[i - offset]
		button.set_meta("uid", uid)
		var item := Game.item_by_uid(uid) if not uid.is_empty() else {}
		button.disabled = item.is_empty()
		if not item.is_empty():
			reward = "Lv.%d · %s ›" % [int(item.get("level", 1)), GearComparison.item_badge(uid)]
		elif not uid.is_empty():
			reward = "현재 미보유"
		UIKit.apply_tab_style(button, not button.disabled and Game.is_item_equipped(uid))
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
		button.text = "%s\n%s · %s   /   %s" % [detail, rarity, entry.get("name", ""), reward]
		button.show()
	_newer.disabled = offset == 0
	_older.disabled = end_index == total
	if not _rates_modal.visible:
		_show_dialog(0)
	else:
		Audio.play_click()
		if _newer.disabled or _older.disabled:
			_cancel.grab_focus()
	if not focus_uid.is_empty():
		for row in _history_rows:
			if row.visible and not row.disabled and row.get_meta("uid") == focus_uid:
				row.grab_focus()
				break


func _legendary_odds(count: int) -> String:
	# 10회 에픽 보장은 전설이 나오지 않은 경우에만 적용된다.
	var left := maxi(1, EquipmentData.GACHA_PITY_LIMIT - Game.gacha_pity)
	if left <= count:
		return "이번 소환에서 전설 1개 이상 확정 · 최대 %d회 이내" % left
	var chance := 1.0 - pow(1.0 - EquipmentData.GACHA_LEGENDARY_RATE, count)
	return "이번 소환에서 전설 1개 이상 나올 확률 %.2f%%" % (chance * 100.0)


func _open_rates() -> void:
	if _busy or _rates_modal.visible:
		return
	var legendary := EquipmentData.GACHA_LEGENDARY_RATE
	var epic := EquipmentData.GACHA_EPIC_OR_HIGHER
	var rare := EquipmentData.GACHA_RARE_OR_HIGHER
	_dialog_title.text = "소환 확률과 보장 규칙"
	_dialog_body.text = "1회 기본 확률\n전설 %.2f%%   ·   에픽 %.2f%%   ·   희귀 %.2f%%   ·   일반 %.2f%%" % [
		100.0 * legendary, 100.0 * (epic - legendary), 100.0 * (rare - epic), 100.0 * (1.0 - rare)]
	_dialog_body.text += "\n\n무료 포함 최대 %d회에 전설 보장 · 전설 획득 시 초기화" % EquipmentData.GACHA_PITY_LIMIT
	_dialog_body.text += "\n10회 소환 중 첫 9회에 에픽 이상이 없으면 마지막은 에픽 이상"
	_dialog_body.text += "\n\n중복 기준 · 전설은 같은 이름, 그 외는 같은 부위와 등급"
	var gains := PackedStringArray()
	for rarity in ["legendary", "epic", "rare", "common"]:
		gains.append("%s %d" % [EquipmentData.rarity_name(rarity), EquipmentData.gacha_duplicate_shards({"rarity": rarity})])
	_dialog_body.text += "\n달빛 조각 지급 · " + " / ".join(gains)
	_show_dialog(0)


func _request_pull(count: int) -> void:
	if _busy or _rates_modal.visible:
		return
	if count == 1 and Game.daily_free_gacha_available():
		_pull(1, true)
		return
	if count == 1 and _shown_free:
		_refresh()
		_message.text = "무료 소환을 이미 사용했습니다. 다이아는 사용하지 않았습니다."
		return
	var cost := Game.GACHA_1_COST if count == 1 else Game.GACHA_10_COST
	_quoted_balance = Game.diamonds
	_quoted_pity = Game.gacha_pity
	if _quoted_balance < cost:
		_refresh()
		_message.text = "다이아가 %d개 부족합니다." % (cost - _quoted_balance)
		return
	_dialog_title.text = "달빛 장비 %d회 소환" % count
	_dialog_body.text = "다이아 %d개 사용 · 보유 %d개 → 소환 후 %d개" % [cost, _quoted_balance, _quoted_balance - cost]
	_dialog_body.text += "\n\n" + _legendary_odds(count)
	if count == 10:
		_dialog_body.text += "\n10회 중 에픽 이상 장비 1개 이상 보장"
		if Game.daily_free_gacha_available():
			_dialog_body.text += "\n오늘의 무료 1회는 그대로 남습니다."
	_dialog_body.text += "\n\n중복 장비는 달빛 조각으로 바뀝니다."
	_confirm.text = "◆ %d 사용해 소환" % cost
	_show_dialog(count)


func _show_dialog(count: int) -> void:
	_pending_count = count
	_rates_modal.show()
	_confirm.visible = count > 0
	_newer.visible = _history_offset >= 0 and _review_uid.is_empty()
	_older.visible = _newer.visible
	_cancel.text = "취소" if count > 0 else "닫기"
	_cancel.position = Vector2(30 if count > 0 else (228 if _portrait else 202), _confirm.position.y)
	_refresh()
	_cancel.grab_focus()
	Audio.play_click()


func _close_dialog() -> void:
	var count := _pending_count
	_pending_count = 0
	_rates_modal.hide()
	_refresh()
	var previous := _rates_btn if count == 0 else (_one_btn if count == 1 else _ten_btn)
	if not _review_uid.is_empty():
		_manage.hide()
		_comparison_scroll.hide()
		_dialog_body.show()
		for child in _comparison.get_children():
			_comparison.remove_child(child)
			child.queue_free()
		for button in _review_buttons:
			var uid: String = button.get_meta("uid")
			var badge: Label = button.get_meta("badge")
			badge.text = GearComparison.item_badge(uid)
			if uid == _review_uid:
				previous = button
		var reviewed := _review_uid
		_review_uid = ""
		if _history_offset >= 0:
			_show_history(_history_offset, reviewed)
			return
	if _history_offset >= 0:
		for row in _history_rows:
			row.hide()
		_dialog_body.show()
		previous = _history_btn
		_history_offset = -1
	if not previous.disabled:
		previous.grab_focus()
	else:
		_back_btn.grab_focus()


func _confirm_pull() -> void:
	if _busy or not _rates_modal.visible or _pending_count == 0:
		return
	var count := _pending_count
	_close_dialog()
	if _quoted_balance != Game.diamonds or _quoted_pity != Game.gacha_pity or (count == 1 and Game.daily_free_gacha_available()):
		_message.text = "소환 조건이 변경되었습니다. 다시 선택해 주세요."
		return
	_pull(count, false)


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	_save_capture("gacha_portrait.png" if _portrait else "gacha.png")
	get_tree().quit()


func _capture_fx() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	Game.add_diamonds(5000, true)
	Game.gacha_pity = EquipmentData.GACHA_PITY_LIMIT - 1
	_pull(10, false)
	await get_tree().create_timer(1.15, true, false, true).timeout
	await get_tree().process_frame
	_save_capture("gacha_charge_portrait.png" if _portrait else "gacha_charge.png")
	await get_tree().create_timer(2.8, true, false, true).timeout
	await get_tree().process_frame
	_save_capture("gacha_burst_portrait.png" if _portrait else "gacha_burst.png")
	await get_tree().create_timer(3.4, true, false, true).timeout
	await get_tree().process_frame
	_save_capture("gacha_result_portrait.png" if _portrait else "gacha_result.png")
	get_tree().quit()


func _test_gacha_fx() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	Game.add_diamonds(5000, true)
	Game.gacha_pity = EquipmentData.GACHA_PITY_LIMIT - 1
	_pull(1, Game.daily_free_gacha_available())
	await get_tree().create_timer(0.5, true, false, true).timeout
	_skip_reveal()
	await get_tree().create_timer(0.35, true, false, true).timeout
	var card_visible: bool = _result_nodes.size() == 1 and _result_nodes[0].visible
	var ok: bool = not _busy and card_visible and not _skip_btn.visible and not _fx.visible
	print("GACHA FX TEST %s cards=%d busy=%s fx=%s" % [
		"OK" if ok else "FAIL", _result_nodes.size(), str(_busy), str(_fx.visible),
	])
	get_tree().quit(0 if ok else 1)


func _save_capture(file_name: String) -> void:
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/" + file_name)
	print("CAPTURED: ", dir + "/" + file_name)


func _go_back() -> void:
	if _busy:
		return
	Audio.play_click()
	Game.close_gacha()


func _input(event: InputEvent) -> void:
	if not _review_uid.is_empty() and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			var step := maxi(1, int(_comparison_scroll.size.y) - 32)
			_comparison_scroll.scroll_vertical += step if event.keycode == KEY_PAGEDOWN else -step
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if _busy:
			_skip_reveal()
		elif _rates_modal.visible:
			_close_dialog()
		else:
			_go_back()
