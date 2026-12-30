extends Control

## Friend roster: pick one of five Dalbear friends and preview their trait/signature gear.

var _preview: String
var _battle_view := false
var _view_button: Button
static var _rotation_preview := {}
var _trait_name: Label
var _trait: Label
var _goal_label: Label
var _stat_labels: Array[Label] = []
var _stat_captions: Array[Label] = []
var _gear_title: Label
var _preview_loadout := {}
var _gear: Label
var _confirm: Button
var _compare: Button
var _comparison: Control
var _gear_page := false
var _page_button: Button
var _close_button: Button
var _slot_changes: Array = []
var _replacement: Control
const CheckpointChoice = preload("res://scripts/ui/checkpoint_choice.gd")
var _choice: CheckpointChoice

var _args: PackedStringArray
var _cards := {}
var _message: Label
var _portrait := false
var _reloading := false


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
	_refresh_cards()
	if not _rotation_preview.is_empty():
		var restored_id := String(_rotation_preview["id"])
		_battle_view = _rotation_preview["battle"]
		var reopen := bool(_rotation_preview["comparison"])
		_gear_page = _rotation_preview["gear_page"]
		var turn: Vector2i = _rotation_preview["turn"]
		_rotation_preview = {}
		_preview_character(restored_id, false)
		_cards[restored_id].battle.restore_turn(turn)
		if reopen:
			_open_comparison(false)
	if _comparison == null and not Input.get_connected_joypads().is_empty():
		_cards[_preview].button.grab_focus()
	if "--capture-characters" in _args:
		_capture()
	if "--test-characters" in _args:
		_test_characters.call_deferred()


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	_rotation_preview = {"id": _preview, "battle": _battle_view, "comparison": _comparison != null, "gear_page": _gear_page}
	_rotation_preview["turn"] = _cards[_preview].battle.turn_state()
	get_tree().reload_current_scene.call_deferred()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview = Game.selected_character
	var bg := UIKit.icon("res://assets/art/ui/camp.png", 0)
	bg.size = UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if _portrait else TextureRect.STRETCH_SCALE
	add_child(bg)
	var heading := UIKit.label("달빛 수호대", 48, UIKit.GOLD_L, 6)
	heading.position = Vector2(36, 26)
	add_child(heading)
	if not _portrait:
		var hint := UIKit.label("전투 모습에서 장비를 반영한 능력치를 비교하세요", 18, UIKit.CREAM, 3)
		hint.position = Vector2(366, 48)
		add_child(hint)
	_view_button = UIKit.button("전투 모습", Vector2(176, 48))
	_view_button.position = Vector2(bg.size.x - 382, 30)
	_view_button.add_theme_font_size_override("font_size", 18)
	_view_button.pressed.connect(_toggle_battle_view)
	add_child(_view_button)
	var back := UIKit.button("← 돌아가기", Vector2(164, 48))
	back.position = Vector2(bg.size.x - 190, 30)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_go_back)
	add_child(back)

	for i in CharacterData.ORDER.size():
		var id: String = CharacterData.ORDER[i]
		var x := 164.0 + i * 240.0
		var y := 118.0
		if _portrait:
			x = 128 + (i % 3) * 232 if i < 3 else 244 + (i - 3) * 232
			y = 118 if i < 3 else 430
		var button := UIKit.button("", Vector2(224, 296))
		button.position = Vector2(x - 112, y)
		var accent := CharacterData.color(id)
		button.add_theme_stylebox_override("hover", UIKit.style(UIKit.SURFACE.lerp(accent, 0.2), accent, 3, 0, 10))
		button.add_theme_stylebox_override("pressed", UIKit.style(UIKit.INK, UIKit.GOLD_L, 4, 0, 10))
		button.add_theme_stylebox_override("focus", UIKit.style(Color.TRANSPARENT, Color.WHITE, 2, 0, 10))
		button.pressed.connect(_preview_character.bind(id))
		button.tooltip_text = "%s · %s" % [CharacterData.display_name(id), CharacterData.get_character(id)["trait_name"]]
		add_child(button)
		var art := TextureRect.new()
		art.texture = CharacterData.portrait(id)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(art, 16, 33, 192, 192)
		button.add_child(art)
		var emblem := preload("res://scripts/ui/bear_emblem.gd").new()
		emblem.setup(id, Vector2(22, 26), 3.0)
		art.add_child(emblem)
		var battle := preload("res://scripts/ui/bear_preview.gd").new()
		battle.setup(id, Vector2(112, 126), 5.0)
		button.add_child(battle)
		var heart := UIKit.icon("res://assets/art/fx/heart.png", 24)
		heart.position = Vector2(184, 12)
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(heart)
		var status := UIKit.label("", 16, UIKit.MINT, 2)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIKit.place(status, 4, 9, 216, 24)
		button.add_child(status)
		var plaque := UIKit.panel()
		UIKit.place(plaque, 16, 222, 192, 38)
		button.add_child(plaque)
		var label := UIKit.label(CharacterData.display_name(id), 22)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = plaque.size
		plaque.add_child(label)
		var role := UIKit.label(CharacterData.get_character(id)["title"], 16, accent.lightened(0.32))
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIKit.place(role, 4, 264, 216, 26)
		button.add_child(role)
		_cards[id] = {"button": button, "status": status, "plaque": plaque, "label": label, "art": art, "battle": battle, "heart": heart, "emblem": emblem}

	var details := UIKit.panel(UIKit.BG, UIKit.BORDER, 1)
	UIKit.place(details, 30 if _portrait else 52, 748 if _portrait else 438, 660 if _portrait else 1184, 330 if _portrait else 202)
	add_child(details)
	_trait_name = UIKit.label("", 22, UIKit.GOLD_L)
	_trait_name.position = Vector2(22, 24)
	details.add_child(_trait_name)
	_trait = UIKit.label("", 16, UIKit.CREAM)
	_trait.position = Vector2(22, 64)
	details.add_child(_trait)
	_goal_label = UIKit.label("", 16, UIKit.MINT)
	UIKit.place(_goal_label, 22, 128, 242, 48)
	_goal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	details.add_child(_goal_label)
	_gear_title = UIKit.label("전용 장비", 19, UIKit.GOLD_L)
	_gear_title.position = Vector2(370 if _portrait else 790, 26)
	details.add_child(_gear_title)
	_gear = UIKit.label("", 16, UIKit.CREAM)
	_gear.position = _gear_title.position + Vector2(0, 38)
	details.add_child(_gear)
	var width := 196 if _portrait else 154
	for i in 3:
		var cell := UIKit.panel(UIKit.SURFACE, UIKit.EDGE, 1)
		UIKit.place(cell, (24 if _portrait else 276) + i * (width + 12), 178 if _portrait else 36, width, 126)
		details.add_child(cell)
		var caption := UIKit.label("", 16, UIKit.MUTED)
		_stat_captions.append(caption)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIKit.place(caption, 0, 14, width, 24)
		cell.add_child(caption)
		var stat := UIKit.label("", 21, UIKit.CREAM)
		stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIKit.place(stat, 0, 48, width, 68)
		cell.add_child(stat)
		_stat_labels.append(stat)
	_compare = UIKit.button("장비 비교", Vector2(292, 68) if _portrait else Vector2(186, 52))
	_compare.position = Vector2(54, 1100) if _portrait else Vector2(1030, 470)
	_compare.add_theme_font_size_override("font_size", 18)
	_compare.pressed.connect(_open_comparison)
	add_child(_compare)
	_confirm = UIKit.button("선택하기", Vector2(292 if _portrait else 186, 68))
	_confirm.position = Vector2(374, 1100) if _portrait else Vector2(1030, 536)
	UIKit.apply_tab_style(_confirm, true)
	_confirm.pressed.connect(func(): _select_character(_preview))
	add_child(_confirm)
	_message = UIKit.label("", 15, UIKit.MINT, 3)
	UIKit.place(_message, 10, 1190 if _portrait else 660, bg.size.x - 20, 46)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)


func _toggle_battle_view() -> void:
	_battle_view = not _battle_view
	_refresh_cards()
	if _battle_view:
		_cards[_preview].battle.greet()
	else:
		_cards[_preview].emblem.greet()
	Audio.play_click()


func _preview_character(id: String, play_sound: bool = true) -> void:
	if play_sound and _battle_view and _preview == id:
		_cards[id].battle.turn_once()
		Audio.play_click()
		return
	_preview = id
	_message.text = ""
	_slot_changes = []
	_preview_loadout = {}
	if id != Game.selected_character:
		var preview := Game.select_character(id, true)
		if preview["ok"]:
			_preview_loadout = preview["loadout"]
			_slot_changes = preview["slots"]
			var source := "마지막 장비 복원" if preview["remembered"] else "장비 자동 배치"
			if preview["missing"] > 0:
				source = "복원 불가 %d칸만 자동 배치" % preview["missing"]
			_message.text = "장비 전투력 %d → %d   ·   %d칸 변경   ·   %s" % [
				Game.equipment_power(), preview["power"], preview["changes"], source]
			_message.add_theme_color_override("font_color", UIKit.MINT)
		else:
			_message.text = preview["message"]
			_message.add_theme_color_override("font_color", UIKit.CORAL)
	_refresh_cards()
	if play_sound:
		if _battle_view:
			_cards[id].battle.greet()
		else:
			_cards[id].emblem.greet()
		Audio.play_click()


func _refresh_cards() -> void:
	_view_button.text = "초상화 보기" if _battle_view else "전투 모습"
	if not DisplayServer.is_touchscreen_available():
		_view_button.text += " [V]" if Input.get_connected_joypads().is_empty() else " [X]"
	for id in _cards:
		var selected: bool = id == _preview
		var refs: Dictionary = _cards[id]
		refs.art.visible = not _battle_view
		refs.emblem.visible = selected
		refs.battle.visible = _battle_view
		refs.battle.animate(_battle_view and selected, true)
		refs.heart.visible = selected and not _battle_view
		var active: bool = id == Game.selected_character
		var accent := CharacterData.color(id)
		var face := UIKit.SURFACE.lerp(accent, 0.18 if selected else 0.05)
		var edge := UIKit.GOLD if selected else (UIKit.MINT if active else UIKit.EDGE)
		refs.button.add_theme_stylebox_override("normal", UIKit.style(face, edge, 4 if selected else 2, 0, 10))
		refs.status.text = "출전 중" if active else ("미리보기" if selected else "")
		if _battle_view and selected:
			refs.status.text += " · 눌러서 회전"
		refs.status.add_theme_color_override("font_color", UIKit.MINT if active else UIKit.GOLD_L)
		refs.plaque.add_theme_stylebox_override("panel", UIKit.style(UIKit.GOLD if selected else UIKit.BG, UIKit.GOLD_L if selected else UIKit.EDGE, 2, 0, 8))
		refs.label.add_theme_color_override("font_color", UIKit.INK if selected else UIKit.CREAM)
	var info := CharacterData.get_character(_preview)
	_trait_name.text = "%s · %s" % [info.name, info.trait_name]
	_trait_name.add_theme_color_override("font_color", CharacterData.color(_preview).lightened(0.32))
	_trait.text = info.trait_desc
	var goal := Game.starting_goal_for(_preview)
	_goal_label.text = "진화 목표 없음" if goal.is_empty() else "진화 목표 · %s" % GameData.EVOLUTIONS[goal]["name"]
	_goal_label.add_theme_color_override("font_color", UIKit.MINT)
	var current := CharacterData.get_character(Game.selected_character)
	var names := PackedStringArray()
	var equipped := _battle_view and (_preview == Game.selected_character or not _preview_loadout.is_empty())
	var captions := ["출전 체력", "출전 피해", "공격 대기"] if equipped else ["기본 체력", "기본 피해", "대시 대기"]
	for i in captions.size():
		_stat_captions[i].text = captions[i]
	if equipped:
		var before := Player.starting_loadout()
		var after := before if _preview == Game.selected_character else _preview_loadout
		if not goal.is_empty():
			var needed := Player.evolution_material_count(goal, after.weapons)
			var start := "시작 Lv.%d" % after.weapons[goal] if after.weapons.has(goal) else "무기 획득 필요"
			_goal_label.text += "\n%s · 재료 %d장" % [start, needed]
			if not after.weapons.has(goal):
				_goal_label.add_theme_color_override("font_color", UIKit.GOLD_L)
		_set_stat(0, after.max_hp, before.max_hp, "%.1f")
		_set_stat(1, after.damage_mult, before.damage_mult, "×%.2f")
		_set_stat(2, after.cooldown_mult * 100.0, before.cooldown_mult * 100.0, "%.1f%%")
		_gear_title.text = "시작 무기"
		for weapon in after.weapons:
			names.append("%s Lv.%d" % [GameData.WEAPONS[weapon].name, after.weapons[weapon]])
		names.append("대시 대기 %.1f초" % info.dash_cd)
	else:
		_set_stat(0, info.max_hp, current.max_hp, "%.0f")
		_set_stat(1, info.damage, current.damage, "×%.2f")
		_set_stat(2, info.dash_cd, current.dash_cd, "%.1f초")
		_gear_title.text = "전용 장비"
		for item in EquipmentData.signature_set(_preview):
			names.append(String(item.name))
	_gear.text = "\n".join(names)
	_confirm.disabled = _preview == Game.selected_character
	_compare.disabled = not _confirm.disabled and _preview_loadout.is_empty()
	_compare.text = "출전 상세" if _confirm.disabled else "출전 비교"
	_compare.focus_neighbor_top = _compare.get_path_to(_cards[_preview].button)
	_confirm.text = "출전 중" if _confirm.disabled else "출전 변경"
	_confirm.focus_neighbor_top = _confirm.get_path_to(_cards[_preview].button if _portrait or _compare.disabled else _compare)
	if _confirm.disabled and _confirm.has_focus():
		_cards[_preview].button.grab_focus()


func _set_stat(index: int, value: float, current: float, pattern: String) -> void:
	var label := _stat_labels[index]
	label.text = pattern % value
	label.add_theme_color_override("font_color", UIKit.CREAM)
	if _preview == Game.selected_character:
		return
	if label.text == (pattern % current):
		label.text += "\n동일"
		return
	var improved := value < current if index == 2 else value > current
	label.text = (pattern % current) + "\n→ " + (pattern % value)
	label.add_theme_color_override("font_color", UIKit.MINT if improved else UIKit.GOLD_L)


func _comparison_item(parent: Control, item: Dictionary, x: int, y: int) -> void:
	var caption := "빈 슬롯"
	var tint := UIKit.MUTED
	if not item.is_empty():
		var icon := UIKit.icon(EquipmentData.item_icon(item), 30)
		icon.position = Vector2(x, y + 4)
		parent.add_child(icon)
		caption = "%s Lv.%d" % [EquipmentData.item_name(item), int(item.get("level", 1))]
		tint = EquipmentData.rarity_color(String(item.get("rarity", "common"))).lightened(0.25)
	var label := UIKit.label(caption, 15, tint)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIKit.place(label, x + 36, y, 208, 40)
	parent.add_child(label)


func _combat_comparison(panel: Control) -> void:
	var same := _preview == Game.selected_character
	var before := Player.starting_loadout()
	var after := before if same else _preview_loadout
	var base := CharacterData.get_character(Game.selected_character)
	var candidate := CharacterData.get_character(_preview)
	var rows := [
		["최대 체력", base.max_hp if same else before.max_hp, after.max_hp, "%.1f"],
		["방어력", base.armor if same else before.armor, after.armor, "%.1f"],
		["초당 회복", base.regen if same else before.regen, after.regen, "%.2f"],
		["피해 배율", base.damage if same else before.damage_mult, after.damage_mult, "×%.2f"],
		["치명타 확률", 100.0 * (base.crit if same else before.crit), 100.0 * after.crit, "%.1f%%"],
		["공격 대기 비율", 100.0 * (base.cooldown if same else before.cooldown_mult), 100.0 * after.cooldown_mult, "%.1f%%", true],
		["이동 속도", base.speed if same else before.speed, after.speed, "%.1f"],
		["흡인 반경", base.pickup if same else before.pickup_radius, after.pickup_radius, "%.1f"],
		["대시 대기", base.dash_cd, candidate.dash_cd, "%.1f초", true],
	]
	# 어느 한쪽이라도 특수 장비 효과를 받으면 교체로 잃는 효과까지 함께 표시한다.
	var revives: int = 0 if same else before.revive_charges
	var charge: float = 0.0 if same else before.ultimate_ratio
	var rerolls: int = Game.REROLL_MAX if same else before.rerolls
	if revives > 0 or after.revive_charges > 0:
		rows.append(["부활", revives, after.revive_charges, "%d회"])
	if charge > 0.0 or after.ultimate_ratio > 0.0:
		rows.append(["시작 궁극기 충전", charge * 100.0, after.ultimate_ratio * 100.0, "%.0f%%"])
	if rerolls > Game.REROLL_MAX or after.rerolls > Game.REROLL_MAX:
		rows.append(["리롤", rerolls, after.rerolls, "%d회"])
	var spacing := floori(360.0 / rows.size())
	for i in rows.size():
		var stat: Array = rows[i]
		var row := UIKit.panel(UIKit.SURFACE if i % 2 == 0 else UIKit.BG_SOFT, UIKit.EDGE, 1)
		UIKit.place(row, 16, 90 + i * spacing, 628, spacing - 2)
		panel.add_child(row)
		var original: String = stat[3] % stat[1]
		var result: String = stat[3] % stat[2]
		var improved: bool = stat[2] < stat[1] if stat.size() > 4 else stat[2] > stat[1]
		var tint := UIKit.CREAM if original == result else (UIKit.MINT if improved else UIKit.GOLD_L)
		var change := "동일" if original == result else ("유리" if improved else "불리")
		for cell in [[stat[0], 14, UIKit.CREAM], [original, 184, UIKit.MUTED], [result, 374, tint], [change, 548, tint]]:
			var label := UIKit.label(cell[0], 17, cell[2])
			label.position.x = cell[1]
			label.size.y = spacing - 2
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(label)
	if not same:
		_starting_weapons(panel, "현재 무기", before.weapons, 458, UIKit.CREAM)
	_starting_weapons(panel, "시작 무기" if same else "변경 후", after.weapons, 470 if same else 486, UIKit.MINT)


func _starting_weapons(panel: Control, title: String, levels: Dictionary, y: int, tint: Color) -> void:
	var names := PackedStringArray()
	for id in levels:
		names.append("%s Lv.%d" % [GameData.WEAPONS[id].name, levels[id]])
	var line := UIKit.label(title + "   " + "  ·  ".join(names), 17, tint)
	line.position = Vector2(30, y)
	panel.add_child(line)


func _open_comparison(play_sound: bool = true) -> void:
	if _compare.disabled or _comparison != null or _replacement != null or _reloading:
		return
	_comparison = UIKit.dimmer(0.85)
	_comparison.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_comparison.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.get_parent().add_child(_comparison)
	var panel := UIKit.panel(UIKit.BG, UIKit.GOLD, 3)
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	var height := 214 + _slot_changes.size() * 42 if _gear_page else 640
	UIKit.place(panel, (design.x - 660) * 0.5, (design.y - height) * 0.5, 660, height)
	_comparison.add_child(panel)
	var same := _preview == Game.selected_character
	var title := "출전 상세" if same else "출전 능력치 비교"
	if _gear_page:
		title = "출전 장비 변경 예정  ·  %d칸" % _slot_changes.size()
	var heading := UIKit.label(title, 24, UIKit.GOLD_L)
	heading.position = Vector2(24, 16)
	panel.add_child(heading)
	var current := UIKit.label(("기본 · " if same else "현재 · ") + CharacterData.display_name(Game.selected_character), 17, UIKit.CREAM)
	current.position = Vector2(106 if _gear_page else 200, 58)
	panel.add_child(current)
	var next := UIKit.label(("출전 · " if same else "변경 후 · ") + CharacterData.display_name(_preview), 17, UIKit.MINT)
	next.position = Vector2(390, 58)
	panel.add_child(next)
	var y := 90 if _gear_page else 518
	if _gear_page:
		_equipment_comparison(panel)
		y += 42 * _slot_changes.size()
	else:
		_combat_comparison(panel)
	var detail := "장비·제단·챕터 보너스 반영  ·  일일 도전 및 전투 중 강화 제외"
	if _gear_page:
		detail = "해제되는 장비는 가방에 보관됩니다."
	var note := UIKit.label(detail, 16, UIKit.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(note, 20, y + 8, 620, 26)
	panel.add_child(note)
	_page_button = null
	if not _slot_changes.is_empty():
		var caption := "능력치 보기" if _gear_page else "장비 변경 · %d칸" % _slot_changes.size()
		_page_button = UIKit.button(caption, Vector2(280, 56))
		_page_button.position = Vector2(40, y + 46)
		_page_button.pressed.connect(_switch_comparison)
		panel.add_child(_page_button)
	_close_button = UIKit.button("닫기", Vector2(280, 56))
	_close_button.position = Vector2(190 if _page_button == null else 340, y + 46)
	_close_button.pressed.connect(_close_comparison)
	panel.add_child(_close_button)
	_close_button.grab_focus()
	if play_sound:
		Audio.play_click()


func _equipment_comparison(panel: Control) -> void:
	var y := 90
	for entry in _slot_changes:
		var row := UIKit.panel(UIKit.SURFACE, UIKit.EDGE, 1)
		UIKit.place(row, 16, y, 628, 40)
		panel.add_child(row)
		var slot := UIKit.label(EquipmentData.SLOT_LABELS[entry.slot], 15, UIKit.GOLD_L)
		slot.position = Vector2(10, 9)
		row.add_child(slot)
		_comparison_item(row, entry.before, 84, 0)
		var arrow := UIKit.label("→", 18, UIKit.MINT)
		arrow.position = Vector2(335, 7)
		row.add_child(arrow)
		_comparison_item(row, entry.after, 368, 0)
		y += 42


func _switch_comparison() -> void:
	_gear_page = not _gear_page
	_comparison.hide()
	_comparison.queue_free()
	_comparison = null
	_open_comparison()
	_page_button.grab_focus()


func _close_comparison() -> void:
	_gear_page = false
	_comparison.hide()
	_comparison.queue_free()
	_comparison = null
	_compare.grab_focus()
	Audio.play_click()


func _select_character(id: String) -> void:
	if id == Game.selected_character or _replacement != null or _reloading:
		return
	if id != _preview or _preview_loadout.is_empty():
		_preview_character(id, false)
		if _preview_loadout.is_empty():
			return
	var checkpoint := Game.checkpoint_for_choice()
	var snapshot: Dictionary = checkpoint.snapshot
	if snapshot.is_empty():
		_apply_character(id)
		return
	Audio.play_click()
	_replacement = UIKit.dimmer(0.84)
	_replacement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_replacement.mouse_filter = Control.MOUSE_FILTER_STOP
	# 화면 비율에 맞춰 배율이 적용된 카드와 같은 좌표계를 사용한다.
	_confirm.get_parent().add_child(_replacement)
	var box := UIKit.panel_container(UIKit.BG, UIKit.GOLD, 3, 24)
	box.custom_minimum_size = CheckpointChoice.PANEL_SIZE
	var design := UIFit.PORTRAIT if _portrait else UIFit.DESIGN
	box.position = (design - box.custom_minimum_size) * 0.5
	_replacement.add_child(box)
	_choice = CheckpointChoice.new()
	box.add_child(_choice)
	var destination := "달곰과 장비만 변경하고 전투는 시작하지 않습니다."
	var heading := "전투를 포기하고 달곰을 바꿀까요?" if checkpoint.notice.is_empty() else "백업 전투를 포기하고 달곰을 바꿀까요?"
	_choice.setup(checkpoint, heading, destination, "포기하고 변경",
		_close_replacement, _apply_character.bind(id, checkpoint), id, _preview_loadout)


func _close_replacement() -> void:
	_replacement.hide()
	_replacement.queue_free()
	_replacement = null
	_confirm.grab_focus()


func _apply_character(id: String, confirmed_run: Dictionary = {}) -> void:
	if _reloading:
		return
	if _replacement != null:
		_close_replacement()
	var result := Game.select_character(id, false, confirmed_run)
	if result.get("ok", false):
		_slot_changes.clear()
		_preview_loadout = {}
	Audio.play_click()
	if _message != null:
		_message.text = String(result.get("message", ""))
		_message.add_theme_color_override("font_color", UIKit.MINT if bool(result.get("ok", false)) else UIKit.CORAL)
	_refresh_cards()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _comparison != null:
			_close_comparison()
		elif _replacement != null:
			_close_replacement()
		else:
			_go_back()


func _input(event: InputEvent) -> void:
	if _comparison != null:
		if event.is_action_pressed("ui_cancel"):
			_close_comparison()
		elif event.is_action_pressed("ui_accept"):
			if _page_button != null and _page_button.has_focus():
				_switch_comparison()
			else:
				_close_comparison()
		elif _page_button != null and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_focus_prev")):
			_page_button.grab_focus()
		elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_focus_next"):
			_close_button.grab_focus()
		elif not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
			return
		get_viewport().set_input_as_handled()
		return
	if _replacement != null:
		_choice.handle_input(event)
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B:
				get_viewport().set_input_as_handled()
				_go_back()
				return
			JOY_BUTTON_X:
				_toggle_battle_view()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				var direction := 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
				var index := posmod(CharacterData.ORDER.find(_preview) + direction, CharacterData.ORDER.size())
				_preview_character(CharacterData.ORDER[index])
				_cards[_preview].button.grab_focus()
			JOY_BUTTON_Y:
				if not _confirm.disabled:
					_confirm.grab_focus()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_go_back()
		else:
			var idx := -1
			match event.keycode:
				KEY_V:
					_toggle_battle_view()
					get_viewport().set_input_as_handled()
					return
				KEY_1:
					idx = 0
				KEY_2:
					idx = 1
				KEY_3:
					idx = 2
				KEY_4:
					idx = 3
				KEY_5:
					idx = 4
			if idx >= 0 and idx < CharacterData.ORDER.size():
				_preview_character(CharacterData.ORDER[idx])
				if not _confirm.disabled:
					_confirm.grab_focus()
				get_viewport().set_input_as_handled()


func _go_back() -> void:
	Audio.play_click()
	Game.close_characters()




func _test_characters() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	for id in CharacterData.ORDER:
		var previous := Game.selected_character
		_cards[id].button.pressed.emit()
		if _preview != id or Game.selected_character != previous:
			errors.append("미리보기 오류: " + id)
		if not _confirm.disabled:
			_confirm.pressed.emit()
		Game.ensure_character_signature(id, true)
		if id != Game.selected_character:
			errors.append("선택 실패: " + id)
			continue
		for template in EquipmentData.signature_set(id):
			var item := Game.item_by_sig_id(String(template.get("sig_id", "")))
			if item.is_empty():
				errors.append("missing signature %s" % template.get("sig_id", ""))
			elif EquipmentData.item_character(item) != id:
				errors.append("wrong affinity %s" % template.get("sig_id", ""))
		var equipped_signatures := 0
		for slot in EquipmentData.SLOT_ORDER:
			var item := Game.equipped_item(slot)
			if item.is_empty():
				continue
			var owner := EquipmentData.item_character(item)
			if owner != "" and owner != id:
				errors.append("%s has foreign signature in %s" % [id, slot])
			if owner == id:
				equipped_signatures += 1
		if equipped_signatures <= 0:
			errors.append("%s has no signature equipped" % id)
		if Game.equipped.size() < 11:
			errors.append("%s left empty slots: %d" % [id, Game.equipped.size()])
		var bonuses := Game.equipment_bonuses()
		if float(bonuses.get("damage_pct", 0.0)) <= 0.0:
			errors.append("%s gear bonuses missing" % id)
	Game.save_settings()
	Game.load_record()
	if Game.selected_character != "shade":
		errors.append("selected character did not persist: %s" % Game.selected_character)
	var dal_sig := Game.item_by_sig_id("dal_blade")
	if not dal_sig.is_empty():
		var blocked := Game.equip_item(String(dal_sig.get("uid", "")), "main")
		if bool(blocked.get("ok", false)):
			errors.append("foreign signature was equippable")
		var broken := Game.dismantle_item(String(dal_sig.get("uid", "")))
		if bool(broken.get("ok", false)):
			errors.append("signature gear was dismantlable")
	if errors.is_empty():
		print("CHARACTER TEST OK selected=", Game.selected_character,
			" inventory=", Game.inventory.size(), " equipped=", Game.equipped.size())
	else:
		for error in errors:
			push_error("CHARACTER TEST: " + String(error))
		print("CHARACTER TEST FAILED: ", errors)
	get_tree().quit()


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "characters" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	get_tree().quit()
