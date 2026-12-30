extends Node

var failures := PackedStringArray()


func _ready() -> void:
	# 실제 저장 실패와 재시도를 검사하므로 격리한 회귀 테스트 프로젝트에서만 실행한다.
	if not OS.has_feature("editor") or not OS.get_user_data_dir().get_file().begins_with("DalbearUITest-"):
		get_tree().quit(1)
		return
	Game.journal.restore({})
	Game.selected_character = "dal"
	Game.stage_id = "forest_01"
	Game.mode = "campaign"
	Game.weekly_records.clear()
	Game.ensure_week()
	Game.weekly_records.kills = 400
	Game.begin_run()
	Game.time = 65.0
	Game.kills = 98
	Game.add_kill("blob")
	Game.add_kill("ch01_01")
	var player = preload("res://scenes/player.tscn").instantiate()
	add_child(player)
	player.weapon_kills["moon_shot"] = 50
	var checkpoint := Game._checkpoint_config(player, [])
	var snap := Game.decode_checkpoint(checkpoint)
	Game._reset()
	Game._apply_run_meta(snap.meta)
	player.restore_run_state(snap.player)
	player.queue_free()
	if Game.run_species.size() != 2 or Game.run_weapon_kills.get("moon_shot") != 50 or Game.journal_count() != 0:
		failures.append("이어하기 전투 기록과 정산 전 수첩 분리")
	var preview := Game.run_reward_preview(true, 0)
	var temp := "user://dalbear_save.tmp"
	if DirAccess.make_dir_absolute(temp) == OK:
		Game.end_run(true)
		if not Game.settlement_pending:
			failures.append("저장 실패 정산 보류")
		DirAccess.remove_absolute(temp)
	else:
		failures.append("저장 실패 조건 생성")
		Game.end_run(true)
	var diamonds := Game.diamonds
	var shards := Game.shards
	if not Game.save_run_result() or not Game.save_run_result() or not Game.decode_checkpoint(checkpoint).is_empty():
		failures.append("정산 재시도 또는 이전 체크포인트 차단")
	Game.journal.restore({})
	Game.load_record()
	if Game.journal_count() != 2 or Game.mastery_level("moon_shot") != 1 or Game.bond_level("dal") != 1:
		failures.append("발견·무기 숙련·친밀도 복구")
	if Game.journal.secrets.get("forest") != 1 or Game.last_rewards.diamond_sources.get("탐사 수첩") != 34:
		failures.append("신규 발견 2종과 첫날·챕터 보상")
	if diamonds != Game.diamonds or shards != Game.shards or preview.shards != Game.last_rewards.shards \
			or Game.last_rewards.journal_shards != Game.Journal.WEEKLY_SHARDS:
		failures.append("보상 중복 또는 주간 보급 미리보기 불일치")
	var profile := ConfigFile.new()
	if profile.load(Game.SAVE_PATH) != OK:
		failures.append("정산 프로필 읽기")
	# 다른 항목이 모두 정상이어도 이미 지급한 항목 하나가 손상되면 백업으로 복구해야 한다.
	var original: Dictionary = profile.get_value("progress", "journal", {})
	for invalid in [["species", "blob", "1"], ["species", "ch1_01", 1], ["secrets", "forest", 0],
			["secrets", "forest", GameData.CHAPTER_STAGE_COUNT + 1], ["bonds", "dal", -1],
			["weapons", "moon_shot", 1.5], ["weapons", "unknown", 1], ["bonds", 1, 1]]:
		var changed := original.duplicate(true)
		changed[invalid[0]][invalid[1]] = invalid[2]
		profile.set_value("progress", "journal", changed)
		if Game.usable_profile(profile):
			failures.append("수첩 내부 손상 수락 " + str(invalid))
	profile.set_value("progress", "journal", {"days": 1})
	if Game.usable_profile(profile):
		failures.append("손상된 지급 기록 수락")
	profile.erase_section_key("progress", "journal")
	if not Game.usable_profile(profile):
		failures.append("구버전 프로필 거부")
	Game.mode = "daily"
	Game.daily_records.clear()
	Game.daily_clear_reward_date = ""
	Game.prepare_daily()
	for attempt in 2:
		Game.begin_run()
		Game.add_kill("blob")
		Game.end_run(true)
		var extra := Game.Journal.DAILY_SHARDS if attempt == 0 else 0
		if Game.last_rewards.journal_shards != extra or Game.journal.days != 1 or Game.last_rewards.diamond_sources.has("탐사 수첩"):
			failures.append("일일 첫 승리·발견·성장 보상 중복")
	var board = preload("res://scenes/achievements.tscn").instantiate()
	add_child(board)
	for tab in board.TABS.size():
		board._select_tab(tab)
		if board._card_nodes.is_empty() or board._card_nodes[0].get_parent() != board.get_node("ResponsiveContent"):
			failures.append("수첩 탭 표시 실패 %d" % tab)
	_check_first_week()
	if failures.is_empty():
		print("JOURNAL TEST PASS")
	else:
		push_error("JOURNAL TEST FAIL " + ", ".join(failures))
	Audio.quit_game(0 if failures.is_empty() else 1)


func _check_first_week() -> void:
	var book := Game.Journal.new()
	Game.mode = "daily"
	Game.stats["wins"] = 3
	Game.stats["daily_clears"] = 1
	Game.run_species = {"blob": 10, "grey": 15, "drone": 20, "moth": 20, "jelly": 35}
	Game.run_weapon_kills.merge({"moon_shot": 50, "laser": 50})
	for day in 7:
		Game.selected_character = "star" if day == 0 else "dal"
		var date := "2030-01-%02d" % (1 + day * 2)
		var expected := Game.Journal.TRAIL_REWARD + (5 * Game.Journal.DISCOVERY_REWARD if day == 0 else 0)
		if book.settle(true, date) != expected or book.settle(true, date) != 0:
			failures.append("비연속 출전 %d일차 보상" % (day + 1))
	book.restore({})
	if book.days != 0 or book.claimed != 0 or not book.species.is_empty() or not book.bonds.is_empty() or not book.weapons.is_empty():
		failures.append("수첩이 없는 구버전 계정 복구")
