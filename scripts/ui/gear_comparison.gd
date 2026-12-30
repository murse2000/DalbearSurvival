extends RefCounted

## 전투 보상과 소환 결과에서 같은 장착 조건과 효과 변화를 보여 준다.


static func goal_change(before: Dictionary, after: Dictionary) -> Dictionary:
	var goal := Game.starting_evolution_goal
	if goal.is_empty():
		return {}
	var levels := Player.starting_weapon_levels(after)
	var previous := Player.evolution_material_count(goal, Player.starting_weapon_levels(before))
	var needed := Player.evolution_material_count(goal, levels)
	if previous == needed:
		return {}
	var start := "시작 Lv.%d" % levels[goal] if levels.has(goal) else "전투 중 획득 필요"
	var text := "목표 %s  ·  진화 재료 %d장 → %d장\n%s  ·  %s" % [
		GameData.EVOLUTIONS[goal]["name"], previous, needed, GameData.WEAPONS[goal]["name"], start]
	return {"text": text, "color": UIKit.CORAL if needed > previous else UIKit.MINT}


static func starting_weapons(layout: Dictionary) -> String:
	var levels := Player.starting_weapon_levels(layout)
	var names := PackedStringArray()
	for id in levels:
		names.append("%s Lv.%d" % [GameData.WEAPONS[id]["name"], levels[id]])
	return " · ".join(names)


static func item_badge(uid: String) -> String:
	if Game.is_item_equipped(uid):
		return "장착·잠금" if Game.item_locked(uid) else "장착 중"
	return "잠금 중" if Game.item_locked(uid) else "비교"


static func _show_protection(uid: String, button: Button, status: Label) -> void:
	var locked := Game.item_locked(uid)
	button.text = "잠금 해제" if locked else "분해 잠금"
	UIKit.apply_tab_style(button, locked)
	status.text = "잠금 중 · 장비를 해제해도 분해되지 않습니다." if locked else "잠그면 개별·일괄 분해에서 보호됩니다."
	status.add_theme_color_override("font_color", UIKit.GOLD_L if locked else UIKit.CREAM)


static func _toggle_protection(uid: String, button: Button, status: Label, scroll: ScrollContainer) -> void:
	var result := Game.toggle_item_lock(uid)
	if result["ok"]:
		Audio.play_click()
		_show_protection(uid, button, status)
	else:
		status.text = String(result["message"])
		status.add_theme_color_override("font_color", UIKit.CORAL)
	scroll.ensure_control_visible.call_deferred(status)


static func build(panel: VBoxContainer, scroll: ScrollContainer, item: Dictionary, equipped: Callable) -> void:
	var uid := String(item["uid"])
	var power := EquipmentData.item_power(item)
	var summary := UIKit.label("획득 장비  ·  전투력 %d  ·  %s" % [
		roundi(power), " · ".join(EquipmentData.stat_lines(item))], 16, UIKit.MINT)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(summary)
	var protection := HBoxContainer.new()
	protection.add_theme_constant_override("separation", 10)
	panel.add_child(protection)
	var status := UIKit.label("", 16)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	protection.add_child(status)
	var lock_button := UIKit.button("", Vector2(120, 52))
	lock_button.add_theme_font_size_override("font_size", 18)
	protection.add_child(lock_button)
	_show_protection(uid, lock_button, status)
	lock_button.pressed.connect(_toggle_protection.bind(uid, lock_button, status, scroll))
	var occupied := Game.equipped_slot_of(uid)
	var power_before := Game.equipment_power()
	var starting := Player.starting_loadout()
	var pieces_before := Game.signature_set_count(Game.selected_character)
	for slot in EquipmentData.target_slots(String(item["slot"])):
		if not occupied.is_empty() and occupied != slot:
			continue
		var current := Game.equipped_item(slot)
		var preview := Game.preview_equip(uid, slot)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		panel.add_child(line)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(info)
		var slot_name := String(EquipmentData.SLOT_LABELS.get(slot, slot))
		var title := slot_name + "  ·  빈 슬롯"
		if not current.is_empty():
			title = "%s  ·  %s Lv.%d" % [slot_name, EquipmentData.item_name(current), current.get("level", 1)]
		var label := UIKit.label(title, 17, UIKit.CREAM)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(label)
		if not current.is_empty() and occupied.is_empty():
			var saved := Game.saved_loadout_number(String(current["uid"]))
			if saved > 0:
				info.add_child(UIKit.label("교체 후에도 로드아웃 %d에 유지" % saved, 15, UIKit.GOLD_L))
			var old_stats := UIKit.label(" · ".join(EquipmentData.stat_lines(current)), 16, UIKit.MUTED)
			old_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(old_stats)
		if preview["ok"]:
			var power_after := int(preview.power_after)
			var change := power_after - power_before
			var power_label := UIKit.label("전체 장비 전투력 %d → %d  (%+d)" % [power_before, power_after, change],
				16, UIKit.CORAL if change < 0 else (UIKit.MINT if change > 0 else UIKit.MUTED))
			power_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(power_label)
			for detail in starting_changes(starting, Player.starting_loadout(preview.layout)):
				var stat_line := UIKit.label(detail.text, 16, detail.color)
				stat_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				info.add_child(stat_line)
			_reward_set_changes(info, pieces_before, int(preview.pieces_after))
			if item.get("slot") == "weapon":
				var old_weapons := starting_weapons(Game.equipped)
				var new_weapons := starting_weapons(preview.layout)
				var start := "출전  " + new_weapons
				if old_weapons != new_weapons:
					start = "현재  " + old_weapons + "\n교체 후  " + new_weapons
				var loadout := UIKit.label(start, 16, UIKit.GOLD_L)
				loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				info.add_child(loadout)
				var goal := goal_change(Game.equipped, preview.layout)
				if not goal.is_empty():
					var route := UIKit.label(goal.text, 16, goal.color)
					route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					info.add_child(route)
			var equip := UIKit.button("장착" if current.is_empty() else "교체", Vector2(120, 52))
			equip.add_theme_font_size_override("font_size", 18)
			equip.pressed.connect(_equip_reward.bind(uid, slot, equip, panel, scroll, equipped))
			line.add_child(equip)
		else:
			var reason := UIKit.label(String(preview["message"]), 16, UIKit.GOLD_L)
			reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(reason)


const START_STATS := {
	"max_hp": ["체력", "%.1f"], "armor": ["방어력", "%.1f"],
	"damage_mult": ["피해", "×%.2f"], "cooldown_mult": ["공격 대기", "%.1f%%"],
	"speed": ["이동 속도", "%.1f"], "crit": ["치명타", "%.1f%%"],
	"pickup_radius": ["흡인 반경", "%.1f"], "regen": ["초당 회복", "%.2f"],
	"rerolls": ["다시 뽑기", "%d회"], "revive_charges": ["부활", "%d회"],
	"ultimate_ratio": ["궁극기 시작 충전", "%.0f%%"],
}


static func starting_changes(before: Dictionary, after: Dictionary) -> Array[Dictionary]:
	var notes: Array[Dictionary] = []
	var gains := PackedStringArray()
	var losses := PackedStringArray()
	for key in START_STATS:
		var stat: Array = START_STATS[key]
		var factor := 100.0 if key in ["crit", "cooldown_mult", "ultimate_ratio"] else 1.0
		var old_value: String = stat[1] % (float(before[key]) * factor)
		var new_value: String = stat[1] % (float(after[key]) * factor)
		if old_value == new_value:
			continue
		var change := "%s %s → %s" % [stat[0], old_value, new_value]
		var improved: bool = after[key] < before[key] if key == "cooldown_mult" else after[key] > before[key]
		if improved:
			gains.append(change)
		else:
			losses.append(change)
	for group in [[gains, "출전 향상", UIKit.MINT], [losses, "출전 약화", UIKit.CORAL]]:
		if group[0].is_empty():
			continue
		notes.append({"text": "%s  ·  %s" % [group[1], "  ·  ".join(group[0])], "color": group[2]})
	return notes


static func _reward_set_changes(info: VBoxContainer, before: int, after: int) -> void:
	if before != after:
		var id := Game.selected_character
		var gaining := after > before
		var low := EquipmentData.set_bonus_for(id, mini(before, after))
		var high := EquipmentData.set_bonus_for(id, maxi(before, after))
		var changed := {}
		for key in high:
			var delta := float(high[key]) - float(low.get(key, 0.0))
			if not is_zero_approx(delta):
				changed[key] = delta
		var text := "%s  %d/3 → %d/3" % [EquipmentData.set_name(id), before, after]
		if not changed.is_empty():
			text += "\n%s · %s" % ["발동" if gaining else "해제", EquipmentData.stat_summary_from(changed)]
		var label := UIKit.label(text, 16, UIKit.MINT if gaining else UIKit.CORAL)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(label)


static func _equip_reward(uid: String, slot: String, button: Button, panel: VBoxContainer,
		scroll: ScrollContainer, equipped: Callable) -> void:
	var result := Game.equip_item(uid, slot)
	if not result["ok"]:
		var retry := bool(result.get("save_failed", false))
		button.disabled = not retry
		if retry:
			button.text = "다시 시도"
		var notice := panel.get_node_or_null("EquipError") as Label
		if notice == null:
			notice = UIKit.label("", 16, UIKit.CORAL)
			notice.name = "EquipError"
			notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			panel.add_child(notice)
		notice.text = String(result["message"])
		scroll.ensure_control_visible.call_deferred(notice)
		return
	Audio.play_click()
	equipped.call(uid)
