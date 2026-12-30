extends Control

## Moon altar: permanent upgrades bought with shards.

var _args: PackedStringArray
var _portrait := false
var _reloading := false
var _cards := {}
var _shards_label: Label
var _message: Label
var _selection: Label
var _balance: Label
var _confirm: Button
var _back: Button
var _codex: Button
var _from_codex := false
var _selected := ""
var _quoted_cost := 0
var _target := 0
var _less: Button
var _more: Button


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
	_build()
	UIFit.wrap_menu(self, "res://assets/art/ui/menu_backdrop.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN)
	get_viewport().size_changed.connect(_on_viewport_resized)
	var id := String(Game.altar_preview.get("id", ""))
	_from_codex = bool(Game.altar_preview.get("from_codex", false))
	if _from_codex:
		_back.text = "← 동료 도감"
	if _cards.has(id):
		var target := int(Game.altar_preview.get("target", 0))
		if target > Game.altar_level(id) and target <= int(_cards[id].upgrade["max"]):
			_selected = id
			_target = target
	Game.altar_preview.clear()
	_refresh()
	if _selected.is_empty():
		_back.grab_focus()
	else:
		_cards[_selected].buy.grab_focus()
	if "--capture-altar" in _args:
		_capture()
	if "--test-altar" in _args:
		_test_altar.call_deferred()


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	Game.altar_preview = {"id": _selected, "target": _target, "from_codex": _from_codex}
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
	shade.color = Color(0.01, 0.02, 0.04, 0.8)
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var over := UIKit.label("영구 성장", 15, UIKit.MINT)
	over.position = Vector2(26, 20) if _portrait else Vector2(56, 26)
	add_child(over)
	var title := UIKit.label("달빛 제단", 40 if _portrait else 44, UIKit.GOLD, 7)
	title.position = Vector2(24, 38) if _portrait else Vector2(52, 42)
	add_child(title)
	var sub := UIKit.label("모든 달곰에게 적용됩니다. 강화할 항목을 먼저 고르세요.",
		16, UIKit.CREAM)
	sub.position = Vector2(26, 94) if _portrait else Vector2(56, 96)
	add_child(sub)

	_shards_label = UIKit.label("", 14, UIKit.GOLD)
	_shards_label.position = Vector2(26, 122) if _portrait else Vector2(56, 122)
	add_child(_shards_label)

	var back := UIKit.button("← 돌아가기", Vector2(164, 42))
	_back = back
	back.position = Vector2(540, 22) if _portrait else Vector2(1074, 30)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_go_back)
	add_child(back)
	_codex = UIKit.button("동료 도감", Vector2(164, 46))
	_codex.position = Vector2(540, 84) if _portrait else Vector2(1074, 84)
	_codex.add_theme_font_size_override("font_size", 17)
	_codex.pressed.connect(_open_codex)
	add_child(_codex)

	var line := ColorRect.new()
	line.color = Color(0.85, 0.68, 0.35, 0.28)
	line.position = Vector2(26, 148) if _portrait else Vector2(36, 146)
	line.size = Vector2(668, 1) if _portrait else Vector2(1208, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

	var list := AltarData.all()
	for i in list.size():
		if _portrait:
			_make_card(list[i], Vector2(24, 164 + i * 132), 672.0, 122.0)
		else:
			var column := i % 2
			var row := i / 2
			_make_card(list[i], Vector2(56 + column * 592, 156 + row * 126), 576.0, 116.0)

	var preview := UIKit.panel(Color("132937"), UIKit.MINT, 2)
	if _portrait:
		UIKit.place(preview, 24, 1088, 672, 124)
	else:
		UIKit.place(preview, 648, 534, 576, 116)
	add_child(preview)
	_selection = UIKit.label("", 20, UIKit.GOLD_L)
	UIKit.place(_selection, 16, 12, preview.size.x - 308, 28)
	preview.add_child(_selection)
	_balance = UIKit.label("", 16, UIKit.CREAM)
	UIKit.place(_balance, 16, 48, preview.size.x - 308, 25)
	preview.add_child(_balance)
	_message = UIKit.label("", 14, UIKit.MINT)
	UIKit.place(_message, 18, 81, preview.size.x - 36, 26)
	preview.add_child(_message)
	_less = UIKit.button("−", Vector2(56, 56))
	_more = UIKit.button("+", Vector2(56, 56))
	_less.position = Vector2(preview.size.x - 286, 15)
	_more.position = Vector2(preview.size.x - 222, 15)
	_less.pressed.connect(_adjust_target.bind(-1))
	_more.pressed.connect(_adjust_target.bind(1))
	preview.add_child(_less)
	preview.add_child(_more)
	_confirm = UIKit.button("강화 확정", Vector2(142, 56))
	_confirm.position = Vector2(preview.size.x - 156, 15)
	UIKit.apply_tab_style(_confirm, true)
	_confirm.add_theme_font_size_override("font_size", 19)
	_confirm.pressed.connect(_buy)
	preview.add_child(_confirm)
	var hint := UIKit.label("목표 레벨 조절   − / +   ·   게임패드 LB / RB   ·   강화 확정 시 조각 사용", 15, UIKit.MUTED)
	hint.position = Vector2(0, 1228) if _portrait else Vector2(0, 676)
	hint.size = Vector2(720, 36) if _portrait else Vector2(1280, 36)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)


func _make_card(upgrade: Dictionary, pos: Vector2, w: float, h: float) -> void:
	var card := UIKit.panel()
	card.position = pos
	card.size = Vector2(w, h)
	add_child(card)
	var icon := UIKit.icon(String(upgrade["icon"]), 52)
	UIKit.place(icon, 14, (h - 52) * 0.5, 52, 52)
	card.add_child(icon)
	var name_label := UIKit.label(String(upgrade["name"]), 21, UIKit.CREAM)
	name_label.position = Vector2(78, 10)
	card.add_child(name_label)
	var level_label := UIKit.label("", 16, UIKit.GOLD)
	level_label.position = Vector2(222, 14)
	card.add_child(level_label)
	var desc := UIKit.label(String(upgrade["desc"]), 14, UIKit.MUTED)
	desc.position = Vector2(78, 42)
	card.add_child(desc)
	var effect := UIKit.label("", 17 if _portrait else 16, UIKit.MINT)
	effect.position = Vector2(78, 69)
	card.add_child(effect)
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	UIKit.place(bars, 78, h - 17, w - 256, 6)
	card.add_child(bars)
	for i in int(upgrade["max"]):
		var segment := ColorRect.new()
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bars.add_child(segment)
	var buy := UIKit.button("", Vector2(150, 56))
	buy.position = Vector2(w - 164, (h - 56) * 0.5)
	buy.add_theme_font_size_override("font_size", 17)
	buy.pressed.connect(_select.bind(String(upgrade["id"])))
	card.add_child(buy)
	_cards[String(upgrade["id"])] = {
		"level": level_label, "effect": effect, "buy": buy, "upgrade": upgrade,
		"card": card, "bars": bars, "icon": icon,
	}


func _open_codex() -> void:
	if _reloading:
		return
	Audio.play_click()
	var id := Game.companion_preview
	if _selected == "companion":
		id = String(AltarData.companion_at(_target)["id"])
	Game.go_companions("altar", id)


func _select(id: String) -> void:
	if _selected == id:
		if not _confirm.disabled:
			_confirm.grab_focus()
		elif not _less.disabled:
			_less.grab_focus()
		return
	_selected = id
	_target = Game.altar_level(id) + 1
	_message.text = ""
	Audio.play_click()
	_refresh()
	if not _confirm.disabled:
		_confirm.grab_focus()


func _adjust_target(step: int) -> void:
	if _selected.is_empty():
		return
	var cap := int(_cards[_selected].upgrade["max"])
	var target := clampi(_target + step, Game.altar_level(_selected) + 1, cap)
	if target == _target:
		return
	_target = target
	Audio.play_click()
	_refresh()
	if _confirm.disabled and not _less.disabled:
		_less.grab_focus()
	elif not _confirm.disabled:
		_confirm.grab_focus()


func _unlocked_names(first: int, last: int) -> String:
	var names := PackedStringArray()
	for level in range(first, last + 1):
		names.append(AltarData.companion_at(level)["name"])
	return " · ".join(names)


func _companion_preview_text(level: int, target: int) -> String:
	var result := "해금 예정  " + _unlocked_names(level + 1, target)
	if level > 0:
		var current := Game.companion_data()
		result += "  /  %s 피해 %.1f→%.1f · %.2f→%.2f초" % [
			current["name"], CompanionData.base_damage(current, level), CompanionData.base_damage(current, target),
			CompanionData.attack_interval(current, level), CompanionData.attack_interval(current, target)]
	var unlocked := AltarData.companion_at(target)
	if unlocked["kind"] == "heal":
		result += "  /  달 회복 +%d" % int(CompanionData.healing(target))
	return result


func _buy() -> void:
	if _reloading or _selected.is_empty() or _confirm.disabled:
		return
	var id := _selected
	_selected = ""
	_confirm.disabled = true
	var before := Game.altar_level(id)
	var result := Game.buy_altar_upgrade(id, _target, _quoted_cost)
	var ok := bool(result.get("ok", false))
	if not ok and before < _target and _target <= int(_cards[id].upgrade["max"]):
		_selected = id
	_refresh()
	_message.text = String(result.get("message", ""))
	if ok:
		_message.text += " 강화 완료  ·  조각 −%d" % int(result["cost"])
		if id == "companion":
			var last := int(result["level"])
			var goal := Game.companion_preview
			var goal_level := int(CompanionData.get_companion(goal)["unlock"]) if not goal.is_empty() else 0
			if goal_level <= before or goal_level > last:
				Game.companion_preview = String(AltarData.companion_at(last)["id"])
			_message.text = "해금 완료   " + _unlocked_names(before + 1, last)
			_selection.text = "동료 제단 Lv.%d" % last
			_balance.text = "조각 %d 사용  ·  잔여 %d" % [result["cost"], Game.shards]
			_codex.text = "%s 보기" % CompanionData.get_companion(Game.companion_preview)["name"]
			UIKit.apply_tab_style(_codex, true)
	_message.add_theme_color_override("font_color", UIKit.MINT if ok else UIKit.CORAL)
	Audio.play("levelup" if ok else "click", 1.1, -8.0)
	var previous: Button = _cards[id]["buy"]
	if ok and id == "companion":
		_codex.grab_focus()
	elif previous.disabled:
		_back.grab_focus()
	else:
		previous.grab_focus()


func _refresh() -> void:
	var affordable := 0
	_codex.text = "동료 도감"
	UIKit.apply_tab_style(_codex, false)
	var remaining := 0
	_confirm.disabled = true
	_less.disabled = true
	_more.disabled = true
	_message.text = ""
	_message.add_theme_color_override("font_color", UIKit.MINT)
	_selection.text = "강화 미리보기"
	_balance.text = "조각 비용을 눌러 선택하세요."
	_balance.add_theme_color_override("font_color", UIKit.CREAM)
	for id in _cards:
		var entry: Dictionary = _cards[id]
		var upgrade: Dictionary = entry["upgrade"]
		var level := Game.altar_level(id)
		var cap := int(upgrade["max"])
		var cost := Game.altar_cost(id)
		var selected: bool = _selected == id
		var target := _target if selected else mini(level + 1, cap)
		var complete := level >= cap
		var can_buy := not complete and Game.shards >= cost
		if not complete:
			remaining += 1
		if can_buy:
			affordable += 1
		entry.level.text = "Lv.%d / %d" % [level, cap]
		entry.effect.text = AltarData.effect_text(upgrade, level)
		if not complete:
			entry.effect.text += "  →  " + AltarData.effect_text(upgrade, target)
		if id == "companion":
			entry.icon.texture = CharacterData.portrait(AltarData.companion_at(target)["id"])
		entry.card.add_theme_stylebox_override("panel", UIKit.style(
			Color("163044") if selected else Color("101a29"),
			UIKit.MINT if selected else UIKit.BORDER, 2, 0, 10))
		for i in cap:
			var bar: ColorRect = entry.bars.get_child(i)
			bar.color = UIKit.GOLD if i < level else (UIKit.MINT if selected and i < target else UIKit.BORDER)
		var buy: Button = entry.buy
		buy.disabled = complete
		buy.text = "강화 완료" if complete else "◈ %d" % cost
		buy.add_theme_color_override("font_color", UIKit.GOLD_L if can_buy else UIKit.MUTED)
		if selected:
			_quoted_cost = AltarData.cost_to_level(id, level, target)
			var balance := Game.shards - _quoted_cost
			_selection.text = "%s  Lv.%d → %d" % [upgrade["name"], level, target]
			_balance.text = "총 %d개  ·  %s %d개" % [_quoted_cost, "잔여" if balance >= 0 else "부족", absi(balance)]
			_balance.add_theme_color_override("font_color", UIKit.CREAM if balance >= 0 else UIKit.CORAL)
			_less.disabled = target <= level + 1
			_more.disabled = target >= cap
			_confirm.disabled = balance < 0
			buy.text = "선택 중"
			buy.add_theme_color_override("font_color", UIKit.MINT)
			if id == "companion":
				_codex.text = "%s 보기" % AltarData.companion_at(target)["name"]
			_message.text = _companion_preview_text(level, target) if id == "companion" else entry.effect.text
	_shards_label.text = "◈ 달빛 조각 %d  ·  강화 가능 %d개" % [Game.shards, affordable]
	if remaining == 0:
		_selection.text = "모든 제단 강화 완료"
		_balance.text = "동료 도감에서 동료를 선택하세요."


func _go_back() -> void:
	Audio.play_click()
	if _from_codex:
		Game.go_companions("altar", Game.companion_preview)
		return
	Game.close_altar()


func _cancel_or_leave() -> void:
	if _selected.is_empty():
		_go_back()
		return
	var previous: Button = _cards[_selected]["buy"]
	_selected = ""
	_refresh()
	previous.grab_focus()
	Audio.play_click()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_cancel_or_leave()


func _input(event: InputEvent) -> void:
	if not _selected.is_empty():
		var step := 0
		if event is InputEventJoypadButton and event.pressed:
			if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
				step = 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
				step = -1
			elif event.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
				step = 1
		if step != 0:
			get_viewport().set_input_as_handled()
			_adjust_target(step)
			return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_cancel_or_leave()


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "altar" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()


func _test_altar() -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	var errors: Array = []
	var old_altar: Dictionary = Game.altar_levels.duplicate(true)
	var old_shards := Game.shards
	Game.altar_levels.clear()
	Game.shards = 2000
	var before := Game.altar_bonuses()
	var result := Game.buy_altar_upgrade("vitality")
	if not result.get("ok", false) or Game.altar_level("vitality") != 1:
		errors.append("vitality purchase failed")
	if Game.altar_bonuses().get("max_hp", 0.0) <= before.get("max_hp", 0.0):
		errors.append("vitality bonus missing")
	result = Game.buy_altar_upgrade("companion")
	if not result.get("ok", false) or int(Game.altar_bonuses().get("companion", 0)) < 1:
		errors.append("companion unlock failed")
	var cost_before := Game.altar_cost("power")
	result = Game.buy_altar_upgrade("power")
	if not result.get("ok", false) or Game.altar_cost("power") <= cost_before:
		errors.append("altar cost did not scale")
	Game.altar_levels = old_altar
	Game.shards = old_shards
	Game.save_settings()
	if errors.is_empty():
		print("ALTAR TEST PASS vitality=%s companion=%s" % [
			AltarData.effect_text(AltarData.get_upgrade("vitality"), 1),
			AltarData.effect_text(AltarData.get_upgrade("companion"), 1),
		])
		print("TEST PASS")
	else:
		print("ALTAR TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	get_tree().quit()
