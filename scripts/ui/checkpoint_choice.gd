extends VBoxContainer

const PANEL_SIZE := Vector2(636, 620)

var _notice: Label
var _buttons: Array[Button] = []


func _party_card(id: String, caption: String, partner: Dictionary, accent: Color) -> VBoxContainer:
	var card := UIKit.panel_container(UIKit.SURFACE, accent, 2, 12)
	add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var portrait := TextureRect.new()
	portrait.texture = CharacterData.portrait(id)
	portrait.custom_minimum_size = Vector2(80, 80)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var companion := "동료 없음"
	if not partner.is_empty():
		companion = "동료 %s Lv.%d" % [CompanionData.get_companion(partner.id).name, partner.level]
	info.add_child(UIKit.label("%s · %s  /  %s" % [caption, CharacterData.display_name(id), companion], 18, accent))
	return info


static func saved_candidate(key: String, saved: Dictionary) -> Dictionary:
	var fields := key.split(":", true, 1)
	if fields.size() == 1:
		return RelicData.get_relic(key)
	match fields[0]:
		"weapon": return GameData.WEAPONS.get(fields[1], {})
		"passive": return GameData.PASSIVES.get(fields[1], {})
		"evolution": return GameData.EVOLUTIONS.get(fields[1], {})
	match key:
		"heal:heal":
			var maximum := float(saved.get("max_hp", 0.0))
			var full := maximum > 0.0 and float(saved.hp) >= maximum
			return {"name": "달빛 보호" if full else "달빛 회복", "icon": "res://assets/art/ui/icon_heart.png"}
		"xp:xp": return {"name": "응축된 달빛", "icon": "res://assets/art/ui/icon_moon.png"}
		"nova:nova": return {"name": "달빛 폭발", "icon": "res://assets/art/ui/icon_pulse.png"}
	return {}


func _add_saved_party(snapshot: Dictionary) -> void:
	var meta: Dictionary = snapshot.meta
	var info := _party_card(meta.selected_character, "저장된 전투", Game.run_companion(snapshot), UIKit.MINT)
	var stage := GameData.stage(meta.stage)
	info.add_child(UIKit.label("%s · %s" % [stage.stage_label, Game.checkpoint_description(snapshot)], 16))
	if meta.mode == "daily":
		info.add_child(UIKit.label(Game.daily_rule_summary(meta.get("daily_info")), 16, UIKit.MINT))
	var hp := float(snapshot.player.hp)
	var health := "<0.1" if hp < 0.1 else String.num(hp, 1)
	var maximum := float(snapshot.player.get("max_hp", 0.0))
	if maximum > 0.0:
		health += " / " + String.num(maximum, 1)
	var stats := "체력 %s · %d 처치" % [health, meta.kills]
	if meta.mode == "endless":
		stats += " · 보스 %d마리 격파" % meta.endless_boss_kills
	info.add_child(UIKit.label(stats, 17, UIKit.GOLD_L))
	var levels: Dictionary = snapshot.player.get("weapon_levels", {})
	var evolutions: Dictionary = snapshot.player.get("evolutions", {})
	var weapons := PackedStringArray()
	for base in levels:
		if evolutions.has(base) and GameData.EVOLUTIONS.has(base):
			weapons.append("%s (진화)" % GameData.EVOLUTIONS[base].name)
		elif GameData.WEAPONS.has(base):
			weapons.append("%s Lv.%d" % [GameData.WEAPONS[base].name, levels[base]])
	if not weapons.is_empty():
		var line := UIKit.label("보유 무기  ·  " + " / ".join(weapons), 16)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(line)
	info.add_child(UIKit.label("남은 부활 %d회 · 다시 뽑기 %d회" % [
		Player.checkpoint_revives(snapshot.player), meta.rerolls], 16))
	var pending := PackedStringArray()
	if meta.pending_levelups > 0:
		pending.append("강화 %d회" % meta.pending_levelups)
	var relics = snapshot.player.get("relics", [])
	if relics is Array and RelicData.offer_due(relics.size(), meta.time):
		pending.append("유물 선택")
	if not pending.is_empty():
		info.add_child(UIKit.label("이어하기에서 선택 가능  ·  " + " / ".join(pending), 16, UIKit.MINT))
		# 전환 연출 도중에는 아직 후보가 없으므로 저장된 카드만 순서대로 안내한다.
		var ids: Array = meta.get("reward_ids", [])
		if ids.is_empty() or ids.size() > 3:
			return
		var names := PackedStringArray()
		for key in ids:
			var candidate := saved_candidate(str(key), snapshot.player)
			if candidate.is_empty():
				return
			names.append(candidate.name)
		var choices := UIKit.label("저장된 후보  ·  " + " / ".join(names), 16, UIKit.GOLD_L)
		choices.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(choices)


func setup(checkpoint: Dictionary, heading: String, destination: String, confirm: String,
		cancel: Callable, replace: Callable, next_id: String, loadout: Dictionary) -> void:
	var snapshot: Dictionary = checkpoint.snapshot
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	add_child(UIKit.label(heading, 26, UIKit.GOLD, 4))
	if snapshot.is_empty():
		add_child(UIKit.label("기기 원본과 백업에서 이어갈 전투를 찾지 못했습니다.\n취소하면 파일을 그대로 둡니다.", 17, UIKit.CREAM))
	else:
		_add_saved_party(snapshot)
	var next := _party_card(next_id, "새 편성", Game.run_companion({}), UIKit.GOLD_L)
	next.add_child(UIKit.label(destination, 16))
	var weapons := PackedStringArray()
	for id in loadout.weapons:
		weapons.append("%s Lv.%d" % [GameData.WEAPONS[id].name, loadout.weapons[id]])
	var line := UIKit.label("시작 무기  ·  " + " / ".join(weapons), 16)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.add_child(line)
	next.add_child(UIKit.label("체력 %.1f · 부활 %d회 · 다시 뽑기 %d회" % [
		loadout.max_hp, loadout.revive_charges, loadout.rerolls], 16, UIKit.GOLD_L))
	var warning := "‘%s’ 선택 시 저장된 전투가 사라집니다." % confirm
	if snapshot.is_empty():
		warning = "‘%s’ 선택 시 읽지 못한 전투 파일이 삭제됩니다." % confirm
	add_child(UIKit.label(warning, 17, UIKit.CORAL))
	_notice = UIKit.label("", 17, UIKit.MINT)
	_notice.hide()
	add_child(_notice)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	add_child(actions)
	var captions := ["취소", confirm] if snapshot.is_empty() else ["취소", "이어하기", confirm]
	for caption in captions:
		var button := UIKit.button(caption, Vector2(176, 64))
		button.add_theme_font_size_override("font_size", 21)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
		_buttons.append(button)
	_buttons[0].pressed.connect(cancel)
	if not snapshot.is_empty():
		_buttons[1].pressed.connect(_resume.bind(checkpoint))
		UIKit.apply_tab_style(_buttons[1], true)
	_buttons[-1].pressed.connect(replace)
	_buttons[0].grab_focus()


func _resume(checkpoint: Dictionary) -> void:
	Audio.play_click()
	if not Game.resume_run_checkpoint(checkpoint):
		if checkpoint != Game.checkpoint_for_choice():
			show_record_changed()
			return
		_notice.text = "전투를 불러오지 못했습니다. 이어하기를 다시 눌러 주세요."
		_notice.show()
		_buttons[1].grab_focus()


func show_record_changed() -> void:
	_notice.text = "전투 기록이 바뀌었습니다. 취소한 뒤 다시 확인해 주세요."
	_notice.show()
	for i in range(1, _buttons.size()):
		_buttons[i].disabled = true
	_buttons[0].grab_focus()


func show_start_failure() -> void:
	_notice.text = "시작 실패 · 저장된 전투는 유지됩니다. 다시 시도해 주세요."
	_notice.show()
	_buttons[0].grab_focus()


func handle_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	get_viewport().set_input_as_handled()
	var index := maxi(0, _buttons.find(get_viewport().gui_get_focus_owner()))
	if _buttons[-1].disabled:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			_buttons[0].pressed.emit()
		return
	if event.is_action_pressed("ui_cancel"):
		_buttons[0].pressed.emit()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_focus_prev"):
		_buttons[maxi(0, index - 1)].grab_focus()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_focus_next"):
		_buttons[mini(_buttons.size() - 1, index + 1)].grab_focus()
	elif event.is_action_pressed("ui_accept"):
		_buttons[index].pressed.emit()
