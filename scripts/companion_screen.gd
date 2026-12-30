extends Control

## 제단 레벨에 따른 동료의 능력과 시작 무기 연계를 비교한다.

static var _rotation_turn := Vector2i.ZERO
var _args: PackedStringArray
var _portrait := false
var _reloading := false
var _cards := {}
var _message: Label
var _level_label: Label
var _back: Button
var _preview: String
var _confirm: Button
var _detail_title: Label
var _description: Label
var _synergy: Label
var _comparison: Label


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
	_preview = Game.companion_preview if Game.companion_preview in CompanionData.ids() else Game.selected_companion
	_build()
	UIFit.wrap_menu(self, "res://assets/art/ui/menu_backdrop.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_refresh()
	_cards[_preview].sprite.restore_turn(_rotation_turn)
	_rotation_turn = Vector2i.ZERO
	_cards[_preview].button.grab_focus()
	if "--capture-companions" in _args:
		_capture()
	if "--test-companions-ui" in _args:
		_test_ui.call_deferred()


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	Game.companion_preview = _preview
	_rotation_turn = _cards[_preview].sprite.turn_state()
	get_tree().reload_current_scene.call_deferred()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	var bg := UIKit.icon("res://assets/art/ui/camp.png", 0)
	bg.size = design
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)
	add_child(UIKit.dimmer(0.36))
	var title := UIKit.label("달빛 동료", 46, UIKit.GOLD_L, 5)
	title.position = Vector2(32, 22)
	add_child(title)
	_level_label = UIKit.label("", 17, UIKit.CREAM, 3)
	_level_label.position = Vector2(32, 85) if _portrait else Vector2(322, 46)
	add_child(_level_label)
	var destination := "로비" if Game.companion_return == "title" else ("제단" if Game.companion_return == "altar" else "전선 선택")
	_back = UIKit.button("← " + destination, Vector2(164, 48))
	_back.position = Vector2(design.x - 190, 30)
	_back.add_theme_font_size_override("font_size", 18)
	_back.pressed.connect(_go_back)
	add_child(_back)

	var list := CompanionData.all()
	for i in list.size():
		var pos := Vector2(52 + i * 240, 118)
		if _portrait:
			pos = Vector2(16 + i * 232, 128) if i < 3 else Vector2(132 + (i - 3) * 232, 444)
		_make_card(list[i], pos)
	var details := UIKit.panel(UIKit.BG, UIKit.EDGE, 2)
	UIKit.place(details, 30 if _portrait else 52, 766 if _portrait else 440, 660 if _portrait else 1184, 390 if _portrait else 204)
	add_child(details)
	_detail_title = UIKit.label("", 24, UIKit.GOLD_L)
	_description = UIKit.label("", 18, UIKit.CREAM)
	_synergy = UIKit.label("", 17, UIKit.MINT)
	_comparison = UIKit.label("", 17, UIKit.GOLD_L)
	var labels := [_detail_title, _description, _synergy, _comparison]
	for index in labels.size():
		var line: Label = labels[index]
		UIKit.place(line, 24, 18 + index * (60 if _portrait else 44), 612 if _portrait else 850, 54 if _portrait else 42)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(line)
	_confirm = UIKit.button("", Vector2(284 if _portrait else 220, 66))
	_confirm.position = Vector2(188, 290) if _portrait else Vector2(928, 69)
	_confirm.add_theme_font_size_override("font_size", 21)
	UIKit.apply_tab_style(_confirm, true)
	_confirm.pressed.connect(_confirm_preview)
	details.add_child(_confirm)
	_message = UIKit.label("", 16, UIKit.CREAM, 3)
	UIKit.place(_message, 20, 1180 if _portrait else 662, design.x - 40, 56)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)


func _make_card(data: Dictionary, pos: Vector2) -> void:
	var id := String(data["id"])
	var accent: Color = data["color"]
	var card := UIKit.button("", Vector2(224, 300))
	card.position = pos
	card.pressed.connect(_preview_companion.bind(id))
	card.add_theme_stylebox_override("hover", UIKit.style(UIKit.SURFACE.lerp(accent, 0.2), accent, 3, 0, 10))
	card.add_theme_stylebox_override("pressed", UIKit.style(UIKit.INK, UIKit.GOLD_L, 3, 0, 10))
	add_child(card)
	var status := UIKit.label("", 16, UIKit.MINT, 2)
	var name_label := UIKit.label(data["name"] + " · " + _element_name(data["element"]), 21, accent.lightened(0.24))
	var stats := UIKit.label("", 16, UIKit.CREAM)
	for line in [status, name_label, stats]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.add_child(line)
	UIKit.place(status, 4, 10, 216, 24)
	UIKit.place(name_label, 4, 197, 216, 30)
	UIKit.place(stats, 4, 233, 216, 58)
	var art := TextureRect.new()
	art.texture = CharacterData.portrait(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.place(art, 32, 34, 160, 160)
	card.add_child(art)
	if data["kind"] == "heal":
		var moon := UIKit.icon(data["icon"], 32)
		moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(moon, 130, 4, 30, 30)
		art.add_child(moon)
	var sprite := preload("res://scripts/ui/bear_preview.gd").new()
	sprite.setup_companion(data, Vector2(112, 117), 4.0)
	card.add_child(sprite)
	_cards[id] = {"button": card, "icon": art, "sprite": sprite, "status": status, "stats": stats, "data": data}


func _element_name(element: String) -> String:
	match element:
		"fire":
			return "불"
		"frost":
			return "서리"
		"shock":
			return "감전"
		"void":
			return "공허"
	return "달빛"


func _preview_companion(id: String) -> void:
	Audio.play_click()
	if _preview == id:
		_cards[id].sprite.turn_once()
		return
	_preview = id
	_refresh()


func _confirm_preview() -> void:
	if _reloading or _confirm.disabled:
		return
	if Game.companion_unlocked(_preview) and _preview != Game.selected_companion:
		_select(_preview)
		return
	Audio.play_click()
	var origin := Game.altar_return if Game.companion_return == "altar" else Game.companion_return
	var goal := _preview
	if Game.companion_unlocked(_preview):
		goal = String(AltarData.companion_at(Game.altar_level("companion") + 1)["id"])
	Game.go_altar(origin, goal)


func _select(id: String) -> void:
	var result := Game.select_companion(id)
	_refresh()
	_message.text = result["message"]
	_message.add_theme_color_override("font_color", UIKit.MINT if result["ok"] else UIKit.CORAL)
	Audio.play("levelup" if result["ok"] else "click", 1.1, -8.0)
	_cards[id].button.grab_focus()


func _starting_synergy(element: String) -> String:
	var weapons := PackedStringArray()
	for entry in Game.equipped_weapons():
		weapons.append(entry["item"]["weapon_id"])
	if weapons.is_empty():
		weapons.append(CharacterData.get_character(Game.selected_character)["fallback_weapon"])
	var pairs := PackedStringArray()
	for id in weapons:
		var combo := GameData.status_synergy(element, GameData.weapon_element(id))
		if not combo.is_empty():
			pairs.append("%s → %s" % [GameData.WEAPONS[id]["name"], combo["name"]])
	return "시작 무기와 속성 연계 없음" if pairs.is_empty() else "시작 무기 연계   " + "   ·   ".join(pairs)


func _refresh() -> void:
	var level := Game.altar_level("companion")
	var current := Game.companion_data()
	var active := Game.companion_unlocked(Game.selected_companion)
	_level_label.text = "동료 제단 Lv.%d / 5   ·   새 전투 동료 %s   ·   달빛 조각 %d" % [
		level, current["name"] if active else "없음", Game.shards]
	for id in _cards:
		var entry: Dictionary = _cards[id]
		var data: Dictionary = entry.data
		var unlocked := Game.companion_unlocked(id)
		var selected: bool = id == Game.selected_companion and unlocked
		var preview: bool = id == _preview
		var accent: Color = data["color"]
		var edge := UIKit.GOLD if preview else (UIKit.MINT if selected else UIKit.EDGE)
		entry.button.add_theme_stylebox_override("normal", UIKit.style(
			UIKit.SURFACE.lerp(accent, 0.18 if preview else 0.04), edge, 4 if preview else 2, 0, 10))
		entry.icon.modulate = Color.WHITE if unlocked else Color(0.68, 0.71, 0.80)
		entry.icon.visible = not preview
		entry.sprite.visible = preview
		entry.sprite.modulate = entry.icon.modulate
		entry.sprite.animate(preview, true)
		if preview:
			entry.sprite.greet()
		entry.status.text = "출전 예정" if selected else ("미리보기" if preview else "동행 가능")
		if not unlocked:
			entry.status.text = "제단 Lv.%d 해금" % data["unlock"]
		if preview:
			entry.status.text += " · 회전"
		entry.status.add_theme_color_override("font_color", UIKit.MINT if selected else UIKit.GOLD_L)
		var at := maxi(level, int(data["unlock"]))
		entry.stats.text = "%s%s\n피해 %.1f  ·  %.2f초" % [
			"" if unlocked else "해금 시 · ", CompanionData.ROLES[data["kind"]],
			CompanionData.base_damage(data, at), CompanionData.attack_interval(data, at)]
	var target := CompanionData.get_companion(_preview)
	var available := Game.companion_unlocked(_preview)
	var need := int(target["unlock"])
	_detail_title.text = "%s   ·   %s" % [target["name"], CompanionData.ROLES[target["kind"]]]
	if target["kind"] == "heal":
		var at := maxi(level, need)
		_detail_title.text += " +%d  ·  %.2f초마다" % [int(CompanionData.healing(at)), CompanionData.attack_interval(target, at)]
	_description.text = target["desc"]
	_synergy.text = _starting_synergy(target["element"])
	_confirm.disabled = available and _preview == Game.selected_companion
	_confirm.text = "동행 중" if _confirm.disabled else "동행 변경"
	_confirm.focus_neighbor_top = _confirm.get_path_to(_cards[_preview].button)
	_message.text = "피해는 달곰의 공격력 보너스 적용 전, 적 한 명에게 주는 기본 피해입니다."
	_message.add_theme_color_override("font_color", UIKit.CREAM)
	if not available:
		var cost := AltarData.cost_to_level("companion", level, need)
		_confirm.text = "제단 Lv.%d 보기" % need
		_comparison.text = "해금까지 조각 %d개   ·   %s" % [
			cost, "강화 가능" if Game.shards >= cost else "%d개 부족" % (cost - Game.shards)]
		_message.text = "제단에서 %d단계 강화하면 해금됩니다. 조각은 강화 확정 시 사용합니다." % (need - level)
	elif _preview == Game.selected_companion:
		if level < int(AltarData.get_upgrade("companion")["max"]):
			var next := level + 1
			_confirm.disabled = false
			_confirm.text = "제단 Lv.%d 보기" % next
			_comparison.text = "Lv.%d → %d  ·  기본 피해 %.1f → %.1f  ·  간격 %.2f초 → %.2f초" % [
				level, next, CompanionData.base_damage(target, level), CompanionData.base_damage(target, next),
				CompanionData.attack_interval(target, level), CompanionData.attack_interval(target, next)]
			_message.text = "조각 %d개로 전체 동료 강화  ·  %s 해금  ·  제단에서 확정하세요." % [
				AltarData.cost("companion", level), AltarData.companion_at(next)["name"]]
		else:
			_comparison.text = "제단 최고 단계  ·  현재 동행 중입니다."
	else:
		_comparison.text = "기본 피해 %.1f → %.1f   ·   공격 간격 %.2f초 → %.2f초" % [
			CompanionData.base_damage(current, level), CompanionData.base_damage(target, level),
			CompanionData.attack_interval(current, level), CompanionData.attack_interval(target, level)]


func _go_back() -> void:
	Audio.play_click()
	Game.close_companions()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_go_back()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.pressed:
		return
	var ids := CompanionData.ids()
	var index := -1
	if event is InputEventKey and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		index = event.keycode - KEY_1
	elif event is InputEventJoypadButton:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var direction := 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
			index = posmod(ids.find(_preview) + direction, ids.size())
		elif event.button_index == JOY_BUTTON_Y and not _confirm.disabled:
			_confirm.grab_focus()
			get_viewport().set_input_as_handled()
	if index >= 0 and index < ids.size():
		_preview_companion(ids[index])
		if event is InputEventKey and not _confirm.disabled:
			_confirm.grab_focus()
		else:
			_cards[_preview].button.grab_focus()
		get_viewport().set_input_as_handled()


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "companions" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()


func _test_ui() -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	var errors: Array = []
	if CompanionData.all().size() != 5:
		errors.append("companion roster size")
	if _cards.size() != 5:
		errors.append("codex cards missing")
	if Game.companion_unlocked("star") != (Game.altar_level("companion") >= 1):
		errors.append("star unlock state mismatch")
	if errors.is_empty():
		print("COMPANION UI TEST PASS cards=%d" % _cards.size())
		print("TEST PASS")
	else:
		print("COMPANION UI TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	get_tree().quit()
