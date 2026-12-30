extends Control

## 기존 업적과 전투 정산으로 채워지는 탐사 수첩을 같은 카드로 전시한다.

const Journal := preload("res://scripts/field_journal.gd")
const TABS := ["업적", "첫 7일", "달곰", "숙련", "몬스터", "비밀"]
var _tab := 0
var _tabs: Array[Button] = []
var _sub: Label

var _args: PackedStringArray
var _portrait := false
var _reloading := false
var _page := 0
var _goals_only := false
var _filter_button: Button
var _retry_button: Button
var _summary: Label
static var _rotation_view := {}
var _entries: Array = []
var _per_page := 8
var _page_label: Label
var _prev_btn: Button
var _next_btn: Button
var _card_nodes: Array[Node] = []
var _card_parent: Node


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
	UIFit.wrap_menu(self, "res://assets/art/ui/camp.png",
		UIFit.PORTRAIT if _portrait else UIFit.DESIGN, 0.8)
	get_viewport().size_changed.connect(_on_viewport_resized)
	if "--capture-achievements" in _args:
		_capture()
	if "--test-achievements" in _args:
		_test_achievements.call_deferred()


func _on_viewport_resized() -> void:
	if _reloading:
		return
	if _is_portrait() == _portrait:
		return
	_reloading = true
	_rotation_view = {"page": _page, "goals": _goals_only, "tab": _tab}
	get_tree().reload_current_scene.call_deferred()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var over := UIKit.label("DALBEAR   /   FIELD NOTES", 13, UIKit.MINT)
	over.position = Vector2(26, 20) if _portrait else Vector2(56, 26)
	add_child(over)
	var title := UIKit.label("업적 · 탐사 수첩", 36 if _portrait else 40, UIKit.GOLD, 7)
	title.position = Vector2(24, 38) if _portrait else Vector2(52, 42)
	add_child(title)
	_sub = UIKit.label("", 15, UIKit.CREAM)
	_sub.position = Vector2(26, 94) if _portrait else Vector2(56, 96)
	add_child(_sub)

	_summary = UIKit.label("", 14, UIKit.GOLD)
	_summary.position = Vector2(26, 120) if _portrait else Vector2(56, 120)
	add_child(_summary)
	_retry_button = UIKit.button("보상 다시 받기", Vector2(172, 72))
	_retry_button.position = Vector2(330, 92) if _portrait else Vector2(682, 20)
	_retry_button.add_theme_font_size_override("font_size", 20)
	_retry_button.pressed.connect(_retry_rewards)
	add_child(_retry_button)
	_filter_button = UIKit.button("다음 목표", Vector2(180, 72))
	_filter_button.position = Vector2(514, 92) if _portrait else Vector2(866, 20)
	_filter_button.add_theme_font_size_override("font_size", 22)
	_filter_button.pressed.connect(_toggle_goals)
	add_child(_filter_button)
	_tab = int(_rotation_view.get("tab", 0))
	_page = int(_rotation_view.get("page", 0))
	_goals_only = bool(_rotation_view.get("goals", false))
	_rotation_view.clear()
	var tab_width := 112 if _portrait else 195
	for i in TABS.size():
		var tab := UIKit.button(TABS[i], Vector2(tab_width - 5, 72))
		tab.position = Vector2((26 if _portrait else 56) + i * tab_width, 182 if _portrait else 156)
		tab.add_theme_font_size_override("font_size", 21)
		tab.pressed.connect(_select_tab.bind(i))
		add_child(tab)
		_tabs.append(tab)
	_filter_entries()

	var back := UIKit.button("← 돌아가기", Vector2(180, 72))
	back.position = Vector2(514, 12) if _portrait else Vector2(1058, 20)
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(_go_back)
	add_child(back)

	var line := ColorRect.new()
	line.color = Color(0.85, 0.68, 0.35, 0.28)
	line.position = Vector2(26, 172) if _portrait else Vector2(36, 146)
	line.size = Vector2(668, 1) if _portrait else Vector2(1208, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

	_page_label = UIKit.label("", 20, UIKit.GOLD)
	_page_label.position = Vector2(260, 1074) if _portrait else Vector2(540, 626)
	_page_label.size = Vector2(200, 28)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_page_label)
	_prev_btn = UIKit.button("←", Vector2(136, 72))
	_prev_btn.position = Vector2(112, 1052) if _portrait else Vector2(392, 604)
	_prev_btn.add_theme_font_size_override("font_size", 30)
	_prev_btn.pressed.connect(func() -> void: _go_page(-1))
	add_child(_prev_btn)
	_next_btn = UIKit.button("→", Vector2(136, 72))
	_next_btn.position = Vector2(472, 1052) if _portrait else Vector2(752, 604)
	_next_btn.add_theme_font_size_override("font_size", 30)
	_next_btn.pressed.connect(func() -> void: _go_page(1))
	add_child(_next_btn)
	_build_page()

	var hint := UIKit.label("탭  [R / Y]    ·    다음 목표  [F / X]    ·    페이지  [← → / LB RB]    ·    돌아가기  [Esc / B]", 13, UIKit.MUTED)
	if OS.has_feature("mobile") or "--touch" in _args:
		hint.text = "탭을 눌러 기록을 보고, 아래 화살표로 페이지를 넘기세요."
	hint.position = Vector2(0, 1190) if _portrait else Vector2(0, 698)
	hint.size = Vector2(720, 18) if _portrait else Vector2(1280, 18)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)


func _refresh_rewards() -> void:
	_sub.text = "달성 시 다이아 %d개 자동 지급" % AchievementData.DIAMONDS
	var done := 0
	var pending := 0
	for a in AchievementData.all():
		if Game.achievements.has(a["id"]):
			done += 1
		elif AchievementData.is_complete(a):
			pending += 1
	_summary.text = "달성 %d / %d" % [done + pending, AchievementData.all().size()]
	_filter_button.disabled = done + pending == AchievementData.all().size()
	_retry_button.visible = pending > 0
	if pending > 0:
		_summary.text += "  ·  지급 대기 ◆ %d" % (pending * AchievementData.DIAMONDS)
		_retry_button.grab_focus()
	else:
		_summary.text += "  ·  남은 보상 ◆ %d" % ((AchievementData.all().size() - done) * AchievementData.DIAMONDS)


func _retry_rewards() -> void:
	var earned := Game._check_achievements()
	_refresh_rewards()
	_build_page()
	if earned > 0:
		_summary.text = "업적 보상 ◆ %d 지급 완료  ·  보유 ◆ %d" % [earned, Game.diamonds]
		Audio.play("levelup", 1.1, -6.0)
	elif _retry_button.visible:
		_summary.text = "저장 실패  ·  저장 공간을 확인하세요."
		Audio.play_click()


func _toggle_goals() -> void:
	if _tab != 0 or _filter_button.disabled:
		return
	Audio.play_click()
	_goals_only = not _goals_only
	_page = 0
	_filter_entries()
	_build_page()


func _achievement_entries() -> void:
	_refresh_rewards()
	_goals_only = _goals_only and not _filter_button.disabled
	_entries = AchievementData.all().duplicate()
	if _goals_only:
		_entries = _entries.filter(func(a): return not Game.achievements.has(a["id"]) and not AchievementData.is_complete(a))
		_entries.sort_custom(func(a, b):
			return AchievementData.value(a) / float(a["target"]) > AchievementData.value(b) / float(b["target"]))
	_filter_button.text = "전체 업적" if _goals_only else "다음 목표"


func _select_tab(index: int) -> void:
	if _tab == index:
		return
	Audio.play_click()
	_tab = index
	_page = 0
	_filter_entries()
	_build_page()


func _filter_entries() -> void:
	for i in _tabs.size():
		UIKit.apply_tab_style(_tabs[i], i == _tab)
	_filter_button.visible = _tab == 0
	_retry_button.visible = false
	_entries.clear()
	match _tab:
		0: _achievement_entries()
		1: _trail_entries()
		2: _bond_entries()
		3: _mastery_entries()
		4: _monster_entries()
		5: _secret_entries()
	_page = mini(_page, maxi(0, ceili(float(_entries.size()) / _per_page) - 1))


func _entry(title: String, detail: String, image: String, progress: String,
		done: bool, ratio: float, reward := 0) -> Dictionary:
	var card := {"name": title, "desc": detail, "icon": image, "progress": progress,
		"done": done, "ratio": ratio, "reward": reward}
	_entries.append(card)
	return card


func _trail_entries() -> void:
	var book := Game.journal
	_sub.text = "60초 생존하거나 승리하면 하루씩 열려요. 놓친 목표는 나중에도 달성할 수 있어요."
	_summary.text = "함께한 날  %d / 7  ·  목표마다 ◆ %d  ·  정산 시 자동 지급" % [book.days, Journal.TRAIL_REWARD]
	var values := book.trail_values()
	for i in Journal.TRAIL.size():
		var goal: Array = Journal.TRAIL[i]
		var done := (book.claimed & (1 << i)) != 0
		var progress := "%d / %d" % [mini(values[i], goal[2]), goal[2]] if i < book.days else "%d일차 개방" % (i + 1)
		_entry("%d일차  ·  %s" % [i + 1, goal[0]], goal[1], "res://assets/art/ui/icon_star.png",
			"지급 완료" if done else progress, done, float(values[i]) / goal[2] if i < book.days else 0.0, Journal.TRAIL_REWARD)
	Game.ensure_week()
	var daily := not Game.daily_reward_available(Game.daily_key())
	var weekly := bool(Game.weekly_records.get("journal_claimed", false))
	_entry("반복 보급  ·  달빛 조각", "일일 첫 승 +%d  ·  주간 %d처치 +%d" % [Journal.DAILY_SHARDS,
		Journal.WEEKLY_KILLS, Journal.WEEKLY_SHARDS], "res://assets/art/ui/icon_moon.png",
		"일일 %s  ·  주간 %s" % ["완료" if daily else "대기", "완료" if weekly else "%d킬" % Game.weekly_records.get("kills", 0)],
		daily and weekly, float(int(daily) + int(weekly)) / 2.0)


func _bond_entries() -> void:
	_sub.text = "달곰과 함께 60초 생존하거나 승리할 때마다 이야기 한 걸음이 쌓여요."
	_summary.text = "달곰별 동행 1회 · 4회 · 10회에 다음 이야기가 열립니다."
	var heroes := CharacterData.ORDER.duplicate()
	heroes.erase(Game.selected_character)
	heroes.push_front(Game.selected_character)
	for id in heroes:
		var count := int(Game.journal.bonds.get(id, 0))
		for i in Journal.BOND.size():
			var target: int = Journal.BOND[i]
			var done := count >= target
			var card := _entry("%s  ·  %d화" % [CharacterData.display_name(id), i + 1],
				Journal.STORIES[id][i] if done else "함께 %d회 모험하면 열려요." % target, "",
				"친밀도 %d" % (i + 1) if done else "동행 %d / %d" % [count, target], done, float(count) / target)
			card.hero = id


func _mastery_entries() -> void:
	_sub.text = "마지막 일격을 가한 무기의 숙련도가 올라요. 새 효과는 다음 전투부터 적용돼요."
	_summary.text = "누적 50 · 250 · 1,000회 처치  /  별빛 파편 → 쌍별 궤적 → 금빛 성흔"
	for id in GameData.WEAPONS:
		var weapon: Dictionary = GameData.WEAPONS[id]
		var count := int(Game.journal.weapons.get(id, 0))
		var rank := Game.mastery_level(id)
		var done := rank == Journal.MASTERY.size()
		var target: int = Journal.MASTERY[mini(rank, Journal.MASTERY.size() - 1)]
		var detail := "현재 효과  ·  %s" % Journal.STYLES[rank]
		if not done:
			detail += "   →   %s" % Journal.STYLES[rank + 1]
		_entry("%s  ·  숙련 %d" % [weapon.name, rank], detail, weapon.icon,
			"%d회 처치" % count if done else "%d / %d회" % [count, target], done, float(count) / target)


func _monster_entries() -> void:
	_sub.text = "처음 쓰러뜨린 적은 전투 정산 때 기록돼요. 수치는 전선과 난이도 보정 전 기준이에요."
	_summary.text = "발견  %d / %d종  ·  첫 발견마다 ◆ %d" % [Game.journal_count(),
		GameData.ENEMIES.size() + GameData.campaign_order().size(), Journal.DISCOVERY_REWARD]
	var newest := Game.journal.species.keys()
	newest.reverse()
	for id in newest:
		var data := GameData.enemy_data(id)
		var kind := "비행" if data.flying else "지상"
		if data.get("boss", false) or data.get("mini_boss", false):
			kind = "보스" if data.get("boss", false) else "중간 보스"
		if data.has("chapter"):
			kind = "%d-%d 변종" % [GameData.STAGES[data.chapter].num, data.chapter_stage]
		var card := _entry(data.name, "%s  ·  체력 %d  ·  공격 %d  ·  속도 %d" % [
			kind, roundi(data.hp), roundi(data.damage), roundi(data.speed)], "",
			"%d회 처치" % Game.journal.species[id], true, 1.0)
		card.monster = id
	# 발견한 적부터 전시하고, 다음 미발견 변종은 찾으러 갈 전선을 안내한다.
	for stage in GameData.campaign_order():
		var id := GameData.chapter_enemy_id(stage)
		if not Game.journal.species.has(id):
			var info := GameData.stage(stage)
			_entry("다음 발자국", "%s  ·  %s에서 변종 찾기" % [info.short, info.stage_label],
				"res://assets/art/ui/icon_alien.png", "미발견", false, 0.0, Journal.DISCOVERY_REWARD)
			break


func _secret_entries() -> void:
	_sub.text = "챕터를 열면 숨겨진 목표가 나타나요. 해당 챕터의 일반 전선 한 판에서 도전하세요."
	_summary.text = "챕터 기념패  %d / %d  ·  첫 달성마다 ◆ %d" % [Game.journal.secrets.size(),
		GameData.STAGE_ORDER.size(), Journal.SECRET_REWARD]
	for chapter in GameData.STAGE_ORDER:
		var stage: Dictionary = GameData.STAGES[chapter]
		var number := int(Game.journal.secrets.get(chapter, 0))
		var found := number > 0
		var unlocked := found or Game.is_stage_unlocked(chapter)
		_entry("%02d  ·  %s" % [stage.num, stage.short], Game.journal.chapter_goal(chapter).text if unlocked else "챕터 개방 시 공개",
			"res://assets/art/ui/stage_%s.png" % chapter,
			"%d-%d 달성" % [stage.num, number] if found else ("도전 가능" if unlocked else "잠김"), found, 0.0, Journal.SECRET_REWARD)


func _build_page() -> void:
	for node in _card_nodes:
		node.queue_free()
	_card_nodes.clear()
	# UIFit moves the initial UI into ResponsiveContent. Cards created after a
	# page change must join that same container or they render outside the
	# scaled menu area.
	_card_parent = get_node_or_null("ResponsiveContent")
	if _card_parent == null:
		_card_parent = self
	var list := _entries
	var start := _page * _per_page
	var stop := mini(list.size(), start + _per_page)
	for local_i in range(start, stop):
		var column := 0 if _portrait else (local_i - start) % 2
		var row := (local_i - start) if _portrait else (local_i - start) / 2
		var x := 24.0 if _portrait else 56.0 + float(column) * 584.0
		var y := (266.0 if _portrait else 240.0) + float(row) * (96.0 if _portrait else 88.0)
		var card := _make_card(list[local_i], Vector2(x, y),
			672.0 if _portrait else 580.0, 90.0 if _portrait else 82.0)
		_card_nodes.append(card)
	var pages := maxi(1, int(ceil(float(list.size()) / float(_per_page))))
	_page_label.text = "페이지  %d / %d" % [_page + 1, pages]
	_prev_btn.disabled = _page <= 0
	_next_btn.disabled = _page >= pages - 1


func _go_page(delta: int) -> void:
	var pages := maxi(1, int(ceil(float(_entries.size()) / float(_per_page))))
	var next := clampi(_page + delta, 0, pages - 1)
	if next == _page:
		return
	_page = next
	Audio.play_click()
	_build_page()


func _make_card(a: Dictionary, pos: Vector2, w: float, h: float) -> Panel:
	var done := Game.achievements.has(a["id"]) if _tab == 0 else bool(a.done)
	var pending := _tab == 0 and not done and AchievementData.is_complete(a)
	var accent := UIKit.GOLD if done else UIKit.BORDER
	var card := Panel.new()
	card.position = pos
	card.size = Vector2(w, h)
	card.add_theme_stylebox_override("panel", UIKit.style(
		Color(0.075, 0.11, 0.155, 0.96) if done else Color(0.045, 0.07, 0.105, 0.94),
		accent, 2 if done else 1, 10))
	_card_parent.add_child(card)

	var icon := TextureRect.new()
	if a.has("monster"):
		icon.texture = GameData.enemy_texture(a.monster)
	elif a.has("hero"):
		icon.texture = CharacterData.portrait(a.hero)
	else:
		icon.texture = load(String(a["icon"]))
	icon.position = Vector2(14, (h - 44.0) * 0.5)
	icon.size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = GameData.enemy_filter(icon.texture) if a.has("monster") else CanvasItem.TEXTURE_FILTER_NEAREST
	icon.modulate = Color(1, 1, 1, 1) if done else Color(0.55, 0.55, 0.62, 0.9)
	card.add_child(icon)

	var name_label := UIKit.label(String(a["name"]), 18, UIKit.GOLD if done else UIKit.CREAM)
	name_label.position = Vector2(70, 9)
	card.add_child(name_label)
	var desc := UIKit.label(String(a["desc"]), 14 if _portrait else 13, UIKit.MUTED)
	desc.position = Vector2(70, 34)
	desc.size = Vector2(w - 246.0, 24)
	desc.clip_text = true
	card.add_child(desc)

	var progress: String = ("달성" if done else AchievementData.progress_text(a)) if _tab == 0 else a.progress
	if pending:
		progress = "지급 대기 ◆ %d" % AchievementData.DIAMONDS
	var prog := UIKit.label(progress, 14, UIKit.CORAL if pending else (UIKit.GOLD if done else UIKit.CREAM))
	prog.position = Vector2(w - 178.0, 28)
	prog.size = Vector2(158, 20)
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.add_child(prog)

	var track := ColorRect.new()
	track.position = Vector2(70, h - 16)
	track.size = Vector2(w - 90, 6)
	track.color = UIKit.BORDER
	card.add_child(track)
	var fill := ColorRect.new()
	fill.color = UIKit.GOLD if done else UIKit.MINT
	var ratio := 1.0 if done else (AchievementData.value(a) / float(a["target"]) if _tab == 0 else float(a.ratio))
	ratio = clampf(ratio, 0.0, 1.0)
	fill.size = Vector2(track.size.x * ratio, 6)
	track.add_child(fill)

	if done:
		var check := UIKit.label("✓", 18, UIKit.MINT)
		check.position = Vector2(w - 32.0, 7)
		card.add_child(check)
	elif not pending and (_tab == 0 or a.reward > 0):
		var reward := UIKit.label("◆ %d" % (AchievementData.DIAMONDS if _tab == 0 else a.reward), 13, UIKit.GOLD_L)
		reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UIKit.place(reward, w - 110, 7, 90, 20)
		card.add_child(reward)
	return card


func _go_back() -> void:
	Audio.play_click()
	Game.close_achievements()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_Y: _select_tab((_tab + 1) % TABS.size())
			JOY_BUTTON_X: _toggle_goals()
			JOY_BUTTON_LEFT_SHOULDER: _go_page(-1)
			JOY_BUTTON_RIGHT_SHOULDER: _go_page(1)
			JOY_BUTTON_B: _go_back()
			_: return
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_SPACE] and get_viewport().gui_get_focus_owner() is Button:
			return
		if event.keycode == KEY_R:
			_select_tab((_tab + 1) % TABS.size())
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			_toggle_goals()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_LEFT or event.keycode == KEY_PAGEUP or event.keycode == KEY_Q:
			_go_page(-1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_PAGEDOWN or event.keycode == KEY_E:
			_go_page(1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
			_go_back()
			get_viewport().set_input_as_handled()


func _capture() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var shot := "achievements" + ("_portrait" if _portrait else "")
	img.save_png(dir + "/" + shot + ".png")
	print("CAPTURED: ", dir + "/" + shot + ".png")
	Audio.quit_game()


func _test_achievements() -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	var errors: Array = []
	var old_stats: Dictionary = Game.stats.duplicate(true)
	var old_ach: Dictionary = Game.achievements.duplicate(true)
	var old_diamonds := Game.diamonds
	var old_stages: Dictionary = Game.stage_records.duplicate(true)
	Game.stats["total_kills"] = 100000
	Game.stats["boss_kills"] = 500
	Game.stats["max_level"] = 80
	Game.stats["max_evolutions"] = 8
	Game.stats["max_relics"] = 10
	Game.stats["max_enhance"] = 15
	Game.stats["legendary_equipped"] = true
	Game.stats["endless_best"] = 3600.0
	Game.stats["daily_clears"] = 30
	Game.stats["runs"] = 200
	Game.stats["wins"] = 100
	Game.stats["hard_wins"] = 50
	Game.stats["nightmare_wins"] = 10
	Game.stats["flawless_wins"] = 10
	Game.stage_records["forest:normal"] = {"clears": 1}
	Game.stage_records["genesis:normal"] = {"clears": 1}
	Game.achievements.clear()
	Game._check_achievements(false)
	for a in AchievementData.all():
		if not AchievementData.is_complete(a):
			errors.append("not complete: %s (%s)" % [a["id"], AchievementData.progress_text(a)])
		if not Game.achievements.has(String(a["id"])):
			errors.append("not unlocked: %s" % a["id"])
	if AchievementData.progress_text(AchievementData.get_achievement("kills_1000")) != "달성":
		errors.append("progress text wrong")
	_go_page(1)
	await get_tree().process_frame
	var content := get_node_or_null("ResponsiveContent")
	if content == null:
		errors.append("responsive content missing")
	else:
		for node in _card_nodes:
			if node.get_parent() != content:
				errors.append("page card escaped responsive content")
				break
	Game.stats = old_stats
	Game.achievements = old_ach
	Game.diamonds = old_diamonds
	Game.stage_records = old_stages
	Game.save_settings()
	if errors.is_empty():
		print("ACHIEVEMENTS TEST PASS: %d/%d" % [AchievementData.all().size(), AchievementData.all().size()])
		print("TEST PASS")
	else:
		print("ACHIEVEMENTS TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)
