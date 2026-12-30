extends Node

## Global run state: chosen stage / difficulty, clock, XP, records.

signal xp_changed(xp: int, need: int, level: int)
signal level_up_requested
signal kills_changed(kills: int)
signal run_ended(victory: bool, boss_killed: bool)
signal settlement_saved
signal warning(text: String, duration: float)
signal equipment_changed
signal character_changed
signal achievement_unlocked(id: String)
signal altar_changed
signal companion_changed(id: String)
signal settings_saved
signal run_checkpoint_saved
signal run_autosave_finished(saved: bool)
signal diamonds_changed(diamonds: int)

const SAVE_PATH := "user://dalbear_save.cfg"
const RUN_SAVE_PATH := "user://dalbear_run.cfg"
const RESTORE_MARKER := "user://dalbear_restore.pending"
const RESTORE_FILES := [SAVE_PATH, RUN_SAVE_PATH, SAVE_PATH + ".bak", RUN_SAVE_PATH + ".bak"]
const RUN_SAVE_VERSION := 1
const PROFILE_VERSION := 1
const Journal := preload("res://scripts/field_journal.gd")
const MAIN_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const STAGE_SELECT_SCENE := "res://scenes/stage_select.tscn"
const EQUIPMENT_SCENE := "res://scenes/equipment.tscn"
const CHARACTER_SCENE := "res://scenes/characters.tscn"
const ACHIEVEMENTS_SCENE := "res://scenes/achievements.tscn"
const GACHA_SCENE := "res://scenes/gacha.tscn"
const GACHA_1_COST := 100
const GACHA_10_COST := 900
const ALTAR_SCENE := "res://scenes/altar.tscn"
const COMPANIONS_SCENE := "res://scenes/companions.tscn"
const REROLL_MAX := 2
const BANISH_MAX := 1
const STARTER_SHARDS := 150

var running := false
var time := 0.0
var level := 1
var xp := 0
var xp_need := 12
var kills := 0
var run_species := {}
var run_weapon_kills := {}
var journal := Journal.new()
var pending_levelups := 0
var levelup_open := false
var rerolls := 2
var banishes := 1
var boss: Node = null
var miniboss: Node = null
var last_boss_killed := false
var mode := "campaign"
var run_hp_mult := 1.0
var run_damage_mult := 1.0
var run_speed_mult := 1.0
var run_spawn_mult := 1.0
var run_pickup_bonus := 0.0
var run_elite_bonus := 0.0
var run_damage_taken := 0.0
var _run_achievement_bonus := 0
var _run_achievement_ids: Array[String] = []
var endless_boss_wave := 0
var endless_boss_kills := 0

var stage_id := "forest_01"
var difficulty_id := "normal"
var selected_stage := "forest_01"
var selected_difficulty := "normal"

var record := {"best_time": 0.0, "best_level": 0, "best_kills": 0, "victory": false}
var stage_records := {}
var endless_records := {}
var daily_records := {}
var daily_info := {}
var open_daily_on_select := false
var _warned := {}
var _next_warning_time := 0.0
var _pending_run_snapshot: Dictionary = {}
var _checkpoint_writer: Thread
var achievement_return := "stage_select"
var achievements := {}
var _achievement_retry_at := 0
var chapter_rewards := {}
var altar_levels := {}
var altar_return := "stage_select"
var weekly_key := ""
var weekly_records := {}
var selected_companion := "star"
var companion_return := "altar"
# 로비·도감·제단 사이에서만 유지하며 저장된 동행 정보와 분리한다.
var title_return := {}
var companion_preview := ""
var altar_preview := {}
const INITIAL_STATS := {
	"total_kills": 0, "boss_kills": 0, "runs": 0, "wins": 0,
	"daily_clears": 0, "max_level": 1, "max_evolutions": 0,
	"max_relics": 0, "max_enhance": 0, "legendary_equipped": false,
	"endless_best": 0.0,
}
var stats := INITIAL_STATS.duplicate()
var profile_notice := ""

# ---------------------------------------------------------------- equipment
var inventory: Array = []
const EQUIPMENT_SAVE_ERROR := "저장 실패로 변경을 취소했습니다. 저장 공간을 확인해 주세요."
var equipped := {}
var loadouts: Array = [{}, {}, {}]
var _friend_gear := {}
var shards := 0
var diamonds := 1000
var gacha_pity := 0
var gacha_count := 0
var gacha_return := "title"
var gacha_history: Array = []
var gacha_free_date := ""
var gacha_login_date := ""
var gacha_login_streak := 0
var daily_clear_reward_date := ""
const WEEKLY_BOSS_DIAMONDS := 100
const DAILY_FIRST_DIAMONDS := 50
const CHAPTER_BOSS_DIAMONDS := 200
const ENDLESS_UNLOCK_CHAPTER := "dawn"
const WEEK_SECONDS := 7 * 86400
var weekly_boss_reward_key := ""
var next_item_uid := 1
var equipment_initialized := false
var last_rewards := {}
var settlement_pending := false
var _settlement_serial := 0
var _settlement_achievements: Array[String] = []
var inventory_return := "title"
var inventory_focus_uid := ""
var selected_character := "dal"
var _starting_goals := {}
var starting_evolution_goal: String:
	get:
		return starting_goal_for(selected_character)
	set(value):
		if value.is_empty():
			_starting_goals.erase(selected_character)
		elif GameData.EVOLUTIONS.has(value):
			_starting_goals[selected_character] = value
var character_return := "title"


func starting_goal_for(character_id: String) -> String:
	return String(_starting_goals.get(character_id, ""))


func development_args() -> PackedStringArray:
	# 출시판에서 캡처·테스트 명령이 진행 기록이나 장비를 변경하지 못하게 한다.
	return OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not recover_cloud_restore():
		return
	load_record()
	ensure_equipment()


func recover_cloud_restore() -> bool:
	if not FileAccess.file_exists(RESTORE_MARKER):
		return true
	if _rollback_cloud_files():
		return true
	OS.alert("기기 기록을 복구할 수 없습니다. 저장 공간과 접근 권한을 확인한 뒤 다시 실행해 주세요.", "달곰 기록 보호")
	get_tree().quit()
	return false


func _rollback_cloud_files() -> bool:
	# 복구 중 재종료해도 같은 백업으로 다시 시작할 수 있도록 마지막에만 표시를 지운다.
	var existed := FileAccess.get_file_as_bytes(RESTORE_MARKER)
	if existed.size() != RESTORE_FILES.size():
		return false
	for i in RESTORE_FILES.size():
		var path: String = RESTORE_FILES[i]
		if existed[i] == 1:
			var backup := path + ".cloud_backup"
			if DirAccess.copy_absolute(backup, path) != OK:
				return false
			if FileAccess.get_file_as_bytes(path) != FileAccess.get_file_as_bytes(backup):
				return false
		elif existed[i] != 0 or (FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK):
			return false
	return DirAccess.remove_absolute(RESTORE_MARKER) == OK


func _process(delta: float) -> void:
	if _checkpoint_writer != null and not _checkpoint_writer.is_alive():
		finish_autosave()
	if not running:
		return
	time += delta
	_check_warnings()
	if not is_endless() and time >= stage_duration():
		end_run(true, false)


func stage_data() -> Dictionary:
	return GameData.stage_view(stage_id)


func difficulty_data() -> Dictionary:
	return GameData.difficulty(difficulty_id)


func stage_duration() -> float:
	if is_endless():
		return 999999.0
	return GameData.stage_duration(stage_id)


func stage_boss_time() -> float:
	return GameData.stage_boss_time(stage_id)


func endless_boss_scale(wave: int) -> Dictionary:
	var steps := maxi(0, wave - 1)
	return {"hp": pow(1.10, steps), "damage": pow(1.05, steps)}


func is_endless() -> bool:
	return mode == "endless"


func is_daily() -> bool:
	return mode == "daily"


func is_endless_unlocked() -> bool:
	return has_cleared(ENDLESS_UNLOCK_CHAPTER) or has_cleared(GameData.STAGE_ORDER.back())


func endless_unlock_hint() -> String:
	return "%d-%d 클리어 시 무한 모드 해금" % [GameData.STAGES[ENDLESS_UNLOCK_CHAPTER].num, GameData.CHAPTER_STAGE_COUNT]


func daily_key() -> String:
	return Time.get_date_string_from_system()


func prepare_daily() -> void:
	var key := daily_key()
	var seed := int(key.replace("-", "").to_int())
	# 월말과 연말에도 하루씩 이어지는 날짜로 챕터를 순환한다.
	# 각 챕터를 다시 방문할 때 전선 번호를 하나씩 옮겨 모든 전선을 거친다.
	var day := floori(Time.get_unix_time_from_datetime_string(key + "T00:00:00") / 86400.0)
	var chapters := GameData.STAGE_ORDER.size()
	var chapter := posmod(day, chapters)
	var round_index := floori(float(day) / chapters)
	var front := 1 + posmod(round_index + chapter * 3, GameData.CHAPTER_STAGE_COUNT)
	var stage := GameData.campaign_stage_id(GameData.STAGE_ORDER[chapter], front)
	var diff := String(GameData.DIFFICULTY_ORDER[int(seed / 7.0) % GameData.DIFFICULTY_ORDER.size()])
	# 업데이트 전에 이미 도전한 날짜는 기존 기록과 같은 조건에서 재도전한다.
	var record_today := daily_record(key)
	var previous_stage := String(record_today.get("stage", ""))
	var previous_diff := String(record_today.get("diff", ""))
	if GameData.is_valid_stage(previous_stage) and GameData.DIFFICULTIES.has(previous_diff):
		stage = previous_stage
		diff = previous_diff
	var mod: Dictionary = GameData.DAILY_MODIFIERS[seed % GameData.DAILY_MODIFIERS.size()]
	daily_info = {"date": key, "seed": seed, "stage": stage, "diff": diff, "modifier": mod}


func daily_rule_summary(info: Variant) -> String:
	# 이전 기록에 빠진 날짜나 규칙은 오늘의 조건으로 대체하지 않는다.
	if not info is Dictionary or not info.get("modifier") is Dictionary:
		return "일일 도전 · 규칙 기록 없음"
	var rule: Dictionary = info["modifier"]
	return "%s · %s" % [info.get("date", "날짜 미상"), rule.get("name", "규칙 미상")]


func daily_run_key() -> String:
	var date = daily_info.get("date", "")
	return date if date is String and not date.is_empty() else daily_key()


func daily_record(key: String = "") -> Dictionary:
	return daily_records.get(daily_key() if key.is_empty() else key, {})


func daily_reward_available(key: String) -> bool:
	return daily_clear_reward_date != key and int(daily_record(key).get("clears", 0)) == 0


func endless_best(stage: String) -> Dictionary:
	return endless_records.get(stage, {})


func _apply_run_mods(mod: Dictionary) -> void:
	run_hp_mult = float(mod.get("hp", 1.0))
	run_damage_mult = float(mod.get("damage", 1.0))
	run_speed_mult = float(mod.get("speed", 1.0))
	run_spawn_mult = float(mod.get("spawn", 1.0))
	run_pickup_bonus = float(mod.get("pickup", 0.0))
	run_elite_bonus = float(mod.get("elite", 0.0))


func _clear_run_mods() -> void:
	run_hp_mult = 1.0
	run_damage_mult = 1.0
	run_speed_mult = 1.0
	run_spawn_mult = 1.0
	run_pickup_bonus = 0.0
	run_elite_bonus = 0.0
	endless_boss_wave = 0
	endless_boss_kills = 0


func start_daily() -> void:
	prepare_daily()
	new_run(String(daily_info["stage"]), String(daily_info["diff"]), "daily")


func time_left() -> float:
	return maxf(0.0, stage_duration() - time)


func _check_warnings() -> void:
	if time < _next_warning_time:
		return
	_next_warning_time = INF
	var beats: Array = stage_data().get("warnings", [])
	for entry in beats:
		var t: float = entry[0]
		if time < t:
			_next_warning_time = minf(_next_warning_time, t)
			continue
		var key := "%s:%.0f" % [stage_id, t]
		if not _warned.has(key):
			_warned[key] = true
			warning.emit(String(entry[1]), 3.2)


func new_run(stage: String = "", diff: String = "", run_mode: String = "campaign", confirmed_date := "") -> bool:
	# 장면을 여는 사이 자정이 지나도 확인한 조건과 정산 날짜가 바뀌지 않게 한다.
	if run_mode == "daily":
		var today := daily_key()
		if not confirmed_date.is_empty() and (confirmed_date != today or daily_info.get("date") != confirmed_date):
			return false
		if daily_info.get("date") != today:
			prepare_daily()
	# 전투 장면을 열 수 없으면 기존 전투와 이어하기 기록을 그대로 둔다.
	if get_tree().change_scene_to_file(MAIN_SCENE) != OK:
		return false
	clear_run_checkpoint()
	mode = run_mode
	_clear_run_mods()
	if mode == "daily":
		stage = String(daily_info.get("stage", "forest"))
		diff = String(daily_info.get("diff", "normal"))
		_apply_run_mods(daily_info.get("modifier", {}))
	if stage != "" and GameData.is_valid_stage(stage):
		stage_id = stage
	if diff != "" and GameData.DIFFICULTIES.has(diff):
		difficulty_id = diff
	# 일일 도전의 지정 전장과 난이도는 일반 전선 선택을 덮어쓰지 않는다.
	if not is_daily():
		selected_stage = stage_id
		selected_difficulty = difficulty_id
	_reset()
	running = true
	save_settings()
	get_tree().paused = false
	return true


func begin_run() -> void:
	if not running:
		_reset()
		running = true


func start_stage(stage: String, diff: String) -> void:
	new_run(stage, diff)


func select_stage(stage: String, diff: String) -> void:
	if GameData.is_valid_stage(stage):
		selected_stage = stage
		stage_id = stage
	if GameData.DIFFICULTIES.has(diff):
		selected_difficulty = diff
		difficulty_id = diff
	save_settings()


func retry_stage() -> void:
	new_run(stage_id, difficulty_id, mode)


func _reset() -> void:
	time = 0.0
	level = 1
	xp = 0
	xp_need = GameData.xp_requirement(1)
	kills = 0
	run_species.clear()
	run_weapon_kills.clear()
	pending_levelups = 0
	levelup_open = false
	rerolls = starting_rerolls()
	banishes = BANISH_MAX
	run_damage_taken = 0.0
	_run_achievement_bonus = 0
	_run_achievement_ids.clear()
	boss = null
	miniboss = null
	last_boss_killed = false
	_warned.clear()
	_next_warning_time = 0.0
	Engine.time_scale = 1.0


# ---------------------------------------------------------------- run checkpoint
func save_run_checkpoint(p, reward_ids: Array = []) -> bool:
	if not running or not is_instance_valid(p) or p.dead:
		return false
	# 먼저 시작된 기록도 보존하되 화면에는 이어서 쓰는 최신 기록의 결과만 전달한다.
	var previous_saved := _checkpoint_writer != null and _commit_autosave()
	var saved := _write_config(_checkpoint_config(p, reward_ids), RUN_SAVE_PATH)
	if saved or previous_saved:
		run_checkpoint_saved.emit()
	return saved


func autosave_run(p, reward_ids: Array) -> void:
	if _checkpoint_writer != null or not running or not is_instance_valid(p) or p.dead:
		return
	# 노드 접근은 현재 프레임에서 끝내고 독립된 데이터만 작업 스레드로 넘긴다.
	var cfg := _checkpoint_config(p, reward_ids)
	_checkpoint_writer = Thread.new()
	if _checkpoint_writer.start(_prepare_config.bind(cfg, RUN_SAVE_PATH)) != OK:
		_checkpoint_writer = null
		_report_autosave(_write_config(cfg, RUN_SAVE_PATH))


func autosave_in_progress() -> bool:
	return _checkpoint_writer != null and _checkpoint_writer.is_alive()


func finish_autosave() -> void:
	if _checkpoint_writer == null:
		return
	_report_autosave(_commit_autosave())


func _commit_autosave() -> bool:
	var previous: ConfigFile = _checkpoint_writer.wait_to_finish()
	_checkpoint_writer = null
	return _publish_config(previous, RUN_SAVE_PATH)


func _report_autosave(saved: bool) -> void:
	if saved:
		run_checkpoint_saved.emit()
	if running:
		run_autosave_finished.emit(saved)


func _exit_tree() -> void:
	finish_autosave()


func _checkpoint_config(p, reward_ids: Array) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", RUN_SAVE_VERSION)
	cfg.set_value("meta", "settlement_serial", _settlement_serial)
	cfg.set_value("meta", "stage", stage_id)
	cfg.set_value("meta", "difficulty", difficulty_id)
	cfg.set_value("meta", "selected_character", selected_character)
	cfg.set_value("meta", "time", time)
	cfg.set_value("meta", "battle_music", Audio.battle_music_state())
	cfg.set_value("meta", "level", level)
	cfg.set_value("meta", "xp", xp)
	cfg.set_value("meta", "xp_need", xp_need)
	cfg.set_value("meta", "kills", kills)
	cfg.set_value("meta", "species", run_species.duplicate())
	cfg.set_value("meta", "mode", mode)
	cfg.set_value("meta", "daily_info", daily_info.duplicate(true))
	cfg.set_value("meta", "run_hp_mult", run_hp_mult)
	cfg.set_value("meta", "run_damage_mult", run_damage_mult)
	cfg.set_value("meta", "run_speed_mult", run_speed_mult)
	cfg.set_value("meta", "run_spawn_mult", run_spawn_mult)
	cfg.set_value("meta", "run_pickup_bonus", run_pickup_bonus)
	cfg.set_value("meta", "run_elite_bonus", run_elite_bonus)
	cfg.set_value("meta", "endless_boss_wave", endless_boss_wave)
	cfg.set_value("meta", "endless_boss_kills", endless_boss_kills)
	if is_instance_valid(p.manager):
		cfg.set_value("meta", "encounters", p.manager.encounter_state())
	if is_instance_valid(p.companion):
		cfg.set_value("meta", "companion", p.companion.run_state())
	cfg.set_value("meta", "pending_levelups", pending_levelups)
	cfg.set_value("meta", "reward_ids", reward_ids.duplicate(true))
	cfg.set_value("meta", "levelup_open", levelup_open)
	cfg.set_value("meta", "rerolls", rerolls)
	cfg.set_value("meta", "banishes", banishes)
	cfg.set_value("meta", "run_damage_taken", run_damage_taken)
	cfg.set_value("meta", "achievement_bonus", _run_achievement_bonus)
	cfg.set_value("meta", "achievement_ids", _run_achievement_ids.duplicate())
	cfg.set_value("meta", "warned", _warned.duplicate(true))
	cfg.set_value("player", "hp", float(p.hp))
	cfg.set_value("player", "max_hp", float(p.max_hp))
	cfg.set_value("player", "position", p.global_position)
	var weapon_levels: Dictionary = p.weapon_levels
	var passive_levels: Dictionary = p.passive_levels
	var evolutions: Dictionary = p.evolutions
	var banned: Dictionary = p.banned
	cfg.set_value("player", "ultimate_charge", float(p.ultimate_charge))
	cfg.set_value("player", "pending_strikes", p.pending_strikes.duplicate(true))
	cfg.set_value("player", "dash_cd", float(p.dash_cd))
	cfg.set_value("player", "movement", p.movement_state())
	cfg.set_value("player", "invuln", float(p.invuln))
	cfg.set_value("player", "weapon_levels", weapon_levels.duplicate(true))
	cfg.set_value("player", "weapon_damage", p.weapon_damage.duplicate())
	cfg.set_value("player", "weapon_kills", p.weapon_kills.duplicate())
	cfg.set_value("player", "target_damage", p.target_damage.duplicate(true))
	cfg.set_value("player", "target_damage_start", p.target_damage_start)
	cfg.set_value("player", "synergy_totals", p.synergy_totals.duplicate(true))
	cfg.set_value("player", "evolution_marks", p.evolution_marks.duplicate(true))
	cfg.set_value("player", "weapon_acquired_at", p.weapon_acquired_at.duplicate())
	cfg.set_value("player", "companion_healing", p.companion_healing)
	cfg.set_value("player", "healing_totals", p.healing_totals.duplicate(true))
	cfg.set_value("player", "healing_start", p.healing_start)
	cfg.set_value("player", "summons_blocked", p.summons_blocked)
	cfg.set_value("player", "recent_hits", p.recent_hits.duplicate(true))
	cfg.set_value("player", "hit_totals", p.hit_totals.duplicate(true))
	cfg.set_value("player", "partial_hit_totals", p.partial_hit_totals)
	cfg.set_value("player", "damage_start", p.damage_start)
	cfg.set_value("player", "skill_damage_start", p.skill_damage_start)
	cfg.set_value("player", "ultimate_stats", p.ultimate_stats.duplicate())
	cfg.set_value("player", "passive_levels", passive_levels.duplicate(true))
	cfg.set_value("player", "evolutions", evolutions.duplicate(true))
	cfg.set_value("player", "banned", banned.duplicate(true))
	cfg.set_value("player", "evolution_goal", p.evolution_goal)
	cfg.set_value("player", "relics", p.relics.duplicate())
	cfg.set_value("player", "gear_revives", p.gear_revives)
	cfg.set_value("player", "run_bonuses", p.run_bonuses.duplicate(true))
	cfg.set_value("player", "revives_used", p.revives_used)
	cfg.set_value("player", "xp_fraction", p.xp_fraction)
	cfg.set_value("player", "regen_fraction", p.regen_fraction)
	for entry in [["boss", boss], ["miniboss", miniboss]]:
		var enemy = entry[1]
		var state := {}
		if is_instance_valid(enemy) and not enemy.dead:
			state = enemy.encounter_snapshot()
		cfg.set_value(entry[0], "data", state)
	return cfg


func _write_config(cfg: ConfigFile, path: String) -> bool:
	return _publish_config(_prepare_config(cfg, path), path)


static func _prepare_config(cfg: ConfigFile, path: String) -> ConfigFile:
	# 직렬화와 파일 읽기·쓰기는 전투 노드나 전역 상태를 참조하지 않는다.
	var temp := path.get_basename() + ".tmp"
	var bytes := cfg.encode_to_text().to_utf8_buffer()
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return null
	file.store_buffer(bytes)
	file.close()
	if FileAccess.get_file_as_bytes(temp) != bytes:
		return null
	var previous := ConfigFile.new()
	if FileAccess.file_exists(path) and previous.load(path) != OK:
		previous.clear()
	return previous


func _publish_config(previous: ConfigFile, path: String) -> bool:
	if previous == null:
		return false
	var temp := path.get_basename() + ".tmp"
	var backup := path + ".bak"
	if _usable_save(previous, path):
		if DirAccess.rename_absolute(path, backup) != OK:
			return false
	elif path == SAVE_PATH and FileAccess.file_exists(path):
		# 읽지 못한 원본은 정상 백업과 별도로 보관한 뒤에만 교체한다.
		var damaged := path + ".damaged." + str(int(Time.get_unix_time_from_system()))
		if FileAccess.file_exists(damaged) or DirAccess.rename_absolute(path, damaged) != OK:
			return false
	if DirAccess.rename_absolute(temp, path) == OK:
		return true
	if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
		DirAccess.rename_absolute(backup, path)
	return false


func _usable_save(cfg: ConfigFile, path: String) -> bool:
	if path == RUN_SAVE_PATH:
		return not decode_checkpoint(cfg).is_empty()
	return usable_profile(cfg)


func usable_profile(cfg: ConfigFile) -> bool:
	var serial = cfg.get_value("record", "settlement_serial", 0)
	if not serial is int or serial < 0 or not cfg.has_section_key("record", "best_time"):
		return false
	# 이전 기록은 없는 항목만 기본값으로 읽는다. 새 형식은 파일 끝의 정산 번호까지 확인한다.
	var current := cfg.has_section_key("record", "profile_version")
	if current:
		var complete = cfg.get_value("complete", "settlement_serial", -1)
		if cfg.get_value("record", "profile_version") != PROFILE_VERSION or not complete is int or complete != serial:
			return false
		if not cfg.has_section_key("record", "settlement_serial"):
			return false
	for key in ["best_time", "best_level", "best_kills"]:
		var value = cfg.get_value("record", key, -1 if current else 0)
		if not (value is int or value is float) or not is_finite(float(value)) or value < 0:
			return false
	for field in [["equipment", "shards"], ["equipment", "next_uid"], ["gacha", "diamonds"], ["gacha", "pity"], ["gacha", "count"]]:
		var value = cfg.get_value(field[0], field[1], -1 if current else 0)
		if not value is int or value < 0:
			return false
	for field in [["records", "stages"], ["progress", "stats"], ["progress", "achievements"], ["equipment", "equipped"], ["altar", "levels"]]:
		if current and not cfg.has_section_key(field[0], field[1]):
			return false
		if not cfg.get_value(field[0], field[1], {}) is Dictionary:
			return false
	if cfg.has_section_key("progress", "journal") and not Journal.valid(cfg.get_value("progress", "journal")):
		return false
	if current and not cfg.has_section_key("equipment", "inventory"):
		return false
	var items = cfg.get_value("equipment", "inventory", [])
	if not items is Array:
		return false
	for item in items:
		if not item is Dictionary or not item.get("slot") is String:
			return false
	return true


func _read_config(cfg: ConfigFile, path: String) -> bool:
	if cfg.load(path) == OK and _usable_save(cfg, path):
		return true
	cfg.clear()
	return cfg.load(path + ".bak") == OK and _usable_save(cfg, path)


func load_run_checkpoint() -> Dictionary:
	return checkpoint_for_choice().snapshot


func checkpoint_for_choice() -> Dictionary:
	if settlement_pending:
		return {"snapshot": {}, "notice": ""}
	finish_autosave()
	return _read_checkpoint_state(ConfigFile.new())


func decode_checkpoint(cfg: ConfigFile) -> Dictionary:
	return decode_checkpoint_for_profile(cfg, _settlement_serial)


func decode_checkpoint_for_profile(cfg: ConfigFile, expected_serial: int) -> Dictionary:
	# 정산 직후 앱이 종료되어 이전 체크포인트가 남아도 다시 보상을 받지 못하게 한다.
	var serial = cfg.get_value("meta", "settlement_serial", 0)
	if typeof(serial) != TYPE_INT or serial < 0 or serial != expected_serial:
		return {}
	if not cfg.has_section_key("player", "hp") or not cfg.has_section_key("player", "weapon_levels"):
		return {}
	var saved_hp = cfg.get_value("player", "hp")
	if not (saved_hp is float or saved_hp is int) or not is_finite(float(saved_hp)) or saved_hp <= 0.0:
		return {}
	if int(cfg.get_value("meta", "version", 0)) != RUN_SAVE_VERSION:
		return {}
	var stage := String(cfg.get_value("meta", "stage", ""))
	var diff := String(cfg.get_value("meta", "difficulty", ""))
	if not GameData.is_valid_stage(stage) or not GameData.DIFFICULTIES.has(diff):
		return {}
	var checkpoint_time := float(cfg.get_value("meta", "time", -1.0))
	if not is_finite(checkpoint_time) or checkpoint_time < 0.0:
		return {}
	var reward_ids = cfg.get_value("meta", "reward_ids", [])
	var encounters = cfg.get_value("meta", "encounters", {})
	var companion_state = cfg.get_value("meta", "companion", {})
	var movement = cfg.get_value("player", "movement", {})
	var weapon_levels = cfg.get_value("player", "weapon_levels", {})
	var passive_levels = cfg.get_value("player", "passive_levels", {})
	var evolutions = cfg.get_value("player", "evolutions", {})
	var banned = cfg.get_value("player", "banned", {})
	if not weapon_levels is Dictionary or not passive_levels is Dictionary \
			or not evolutions is Dictionary or not banned is Dictionary:
		return {}
	var char_id := String(cfg.get_value("meta", "selected_character", selected_character))
	if not CharacterData.CHARACTERS.has(char_id):
		char_id = selected_character
	var boss_data = cfg.get_value("boss", "data", {})
	if not boss_data is Dictionary:
		boss_data = {}
	# 이전 저장에서는 등장한 보스 중 아직 살아 있는 한 마리를 제외한다.
	var waves := maxi(0, int(cfg.get_value("meta", "endless_boss_wave", 0)))
	var completed := maxi(0, waves - (0 if boss_data.is_empty() else 1))
	var mini_data = cfg.get_value("miniboss", "data", {})
	if not mini_data is Dictionary:
		mini_data = {}
	return {
		"meta": {
			"stage": stage,
			"difficulty": diff,
			"selected_character": char_id,
			"time": checkpoint_time,
			"battle_music": cfg.get_value("meta", "battle_music", {}),
			"species": Journal.counters(cfg.get_value("meta", "species", {})),
			"reward_ids": reward_ids if reward_ids is Array else [],
			"run_damage_taken": maxf(0.0, float(cfg.get_value("meta", "run_damage_taken", 0.0))),
			"achievement_bonus": maxi(0, int(cfg.get_value("meta", "achievement_bonus", 0))),
			"achievement_ids": cfg.get_value("meta", "achievement_ids", []),
			"level": maxi(1, int(cfg.get_value("meta", "level", 1))),
			"xp": maxi(0, int(cfg.get_value("meta", "xp", 0))),
			"xp_need": maxi(1, int(cfg.get_value("meta", "xp_need", 12))),
			"kills": maxi(0, int(cfg.get_value("meta", "kills", 0))),
			"pending_levelups": maxi(0, int(cfg.get_value("meta", "pending_levelups", 0))),
			"levelup_open": bool(cfg.get_value("meta", "levelup_open", false)),
			"rerolls": clampi(int(cfg.get_value("meta", "rerolls", REROLL_MAX)), 0, REROLL_MAX + _effect_limit("reroll")),
			"banishes": clampi(int(cfg.get_value("meta", "banishes", BANISH_MAX)), 0, BANISH_MAX),
			"warned": cfg.get_value("meta", "warned", {}),
			"mode": String(cfg.get_value("meta", "mode", "campaign")),
			"daily_info": cfg.get_value("meta", "daily_info", {}),
			"run_hp_mult": float(cfg.get_value("meta", "run_hp_mult", 1.0)),
			"run_damage_mult": float(cfg.get_value("meta", "run_damage_mult", 1.0)),
			"run_speed_mult": float(cfg.get_value("meta", "run_speed_mult", 1.0)),
			"run_spawn_mult": float(cfg.get_value("meta", "run_spawn_mult", 1.0)),
			"run_pickup_bonus": float(cfg.get_value("meta", "run_pickup_bonus", 0.0)),
			"run_elite_bonus": float(cfg.get_value("meta", "run_elite_bonus", 0.0)),
			"endless_boss_wave": waves,
			"endless_boss_kills": clampi(int(cfg.get_value("meta", "endless_boss_kills", completed)), 0, completed),
		},
		"player": {
			"hp": float(saved_hp),
			"max_hp": float(cfg.get_value("player", "max_hp", 0.0)),
			"position": cfg.get_value("player", "position", Vector2.ZERO),
			"ultimate_charge": maxf(0.0, float(cfg.get_value("player", "ultimate_charge", 0.0))),
			"pending_strikes": cfg.get_value("player", "pending_strikes", []),
			"meteors": cfg.get_value("player", "meteors", {}),
			"dash_cd": float(cfg.get_value("player", "dash_cd", 0.0)),
			"movement": movement if movement is Dictionary else {},
			"invuln": float(cfg.get_value("player", "invuln", 0.0)),
			"weapon_levels": weapon_levels,
			"weapon_damage": cfg.get_value("player", "weapon_damage", {}),
			"weapon_kills": Journal.counters(cfg.get_value("player", "weapon_kills", {}), GameData.WEAPONS),
			"target_damage": cfg.get_value("player", "target_damage", {}),
			"target_damage_start": cfg.get_value("player", "target_damage_start", checkpoint_time),
			"synergy_totals": cfg.get_value("player", "synergy_totals", {}),
			"evolution_marks": cfg.get_value("player", "evolution_marks", {}),
			"weapon_acquired_at": cfg.get_value("player", "weapon_acquired_at", {}),
			"companion_healing": cfg.get_value("player", "companion_healing", 0.0),
			"healing_totals": cfg.get_value("player", "healing_totals", {}),
			"healing_start": cfg.get_value("player", "healing_start", checkpoint_time),
			"summons_blocked": cfg.get_value("player", "summons_blocked", 0),
			"recent_hits": cfg.get_value("player", "recent_hits", []),
			"hit_totals": cfg.get_value("player", "hit_totals", {}),
			"partial_hit_totals": cfg.get_value("player", "partial_hit_totals", false),
			"damage_start": cfg.get_value("player", "damage_start", 0.0 if cfg.has_section_key("player", "weapon_damage") else checkpoint_time),
			"skill_damage_start": cfg.get_value("player", "skill_damage_start", checkpoint_time),
			"ultimate_stats": cfg.get_value("player", "ultimate_stats", {}),
			"passive_levels": passive_levels,
			"evolutions": evolutions,
			"banned": banned,
			"evolution_goal": cfg.get_value("player", "evolution_goal", ""),
			"relics": cfg.get_value("player", "relics", []),
			"gear_revives": clampi(int(cfg.get_value("player", "gear_revives", -1)), -1, _effect_limit("revive")),
			"run_bonuses": cfg.get_value("player", "run_bonuses", {}),
			"revives_used": maxi(0, int(cfg.get_value("player", "revives_used", 0))),
			"xp_fraction": float(cfg.get_value("player", "xp_fraction", 0.0)),
			"regen_fraction": float(cfg.get_value("player", "regen_fraction", 0.0)),
		},
		"boss": boss_data,
		"encounters": encounters if encounters is Dictionary else {},
		"companion": companion_state if companion_state is Dictionary else {},
		"miniboss": mini_data,
	}


func has_run_checkpoint() -> bool:
	# 조회 실패만으로 손상된 원본과 복구용 백업을 삭제하지 않는다.
	return not load_run_checkpoint().is_empty()


func read_upload_checkpoint(run: ConfigFile) -> String:
	return _read_checkpoint_state(run).notice


func _read_checkpoint_state(run: ConfigFile) -> Dictionary:
	# 전투가 없는 상태와 손상으로 읽지 못한 상태를 구분한다.
	var damaged := false
	run.clear()
	for path in [RUN_SAVE_PATH, RUN_SAVE_PATH + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		if run.load(path) == OK:
			var serial = run.get_value("meta", "settlement_serial", 0)
			var snapshot := decode_checkpoint_for_profile(run, serial) if serial is int and serial >= 0 else {}
			if not snapshot.is_empty():
				if serial == _settlement_serial:
					var notice := "" if path == RUN_SAVE_PATH else "기기 백업의 이전 전투 기록을 사용합니다."
					return {"snapshot": snapshot, "notice": notice}
				if serial < _settlement_serial:
					# 이미 정산한 전투는 업로드 대상에서 제외한다.
					run.clear()
					continue
		run.clear()
		damaged = true
	return {"snapshot": {}, "notice": "기기의 전투 기록을 읽지 못했습니다." if damaged else ""}


func run_checkpoint_summary() -> String:
	return checkpoint_description(load_run_checkpoint())


func checkpoint_description(snap: Dictionary) -> String:
	if snap.is_empty():
		return ""
	var meta: Dictionary = snap.get("meta", {})
	var stage := GameData.stage(String(meta.get("stage", stage_id)))
	var diff := GameData.difficulty(String(meta.get("difficulty", difficulty_id)))
	var prefix := ""
	match meta.get("mode", "campaign"):
		"daily":
			prefix = "일일 · "
		"endless":
			prefix = "무한 · "
	return "%s%s · %s · %s · Lv.%d" % [
		prefix, String(stage.get("short", "")), String(diff.get("name", "")),
		GameData.format_time(float(meta.get("time", 0.0))), int(meta.get("level", 1)),
	]


func prepare_resume_checkpoint() -> bool:
	var snap := load_run_checkpoint()
	if snap.is_empty():
		return false
	_apply_resume_checkpoint(snap)
	return true


func _apply_resume_checkpoint(snap: Dictionary) -> void:
	_apply_run_meta(snap.get("meta", {}))
	_pending_run_snapshot = snap
	running = true
	get_tree().paused = false
	Engine.time_scale = 1.0


func resume_run_checkpoint(confirmed: Dictionary) -> bool:
	# 원본에서 백업으로 바뀐 경우에도 이전 화면에서 확인한 편성으로 간주하지 않는다.
	var current := checkpoint_for_choice()
	if current.snapshot.is_empty() or current != confirmed:
		return false
	if get_tree().change_scene_to_file(MAIN_SCENE) != OK:
		return false
	_apply_resume_checkpoint(current.snapshot)
	Audio.duck_music(false)
	return true


func consume_run_snapshot() -> Dictionary:
	var snap := _pending_run_snapshot
	_pending_run_snapshot = {}
	return snap


func clear_run_checkpoint() -> void:
	# 삭제 뒤 늦게 끝난 자동 저장이 전투를 되살리지 않도록 먼저 종료한다.
	if _checkpoint_writer != null:
		_checkpoint_writer.wait_to_finish()
		_checkpoint_writer = null
	_pending_run_snapshot.clear()
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	if dir.file_exists("dalbear_run.cfg"):
		dir.remove("dalbear_run.cfg")
	if dir.file_exists("dalbear_run.tmp"):
		dir.remove("dalbear_run.tmp")
	if dir.file_exists("dalbear_run.cfg.bak"):
		dir.remove("dalbear_run.cfg.bak")


func _apply_run_meta(meta: Dictionary) -> void:
	stage_id = String(meta.get("stage", stage_id))
	difficulty_id = String(meta.get("difficulty", difficulty_id))
	if not GameData.is_valid_stage(stage_id):
		stage_id = "forest_01"
	if not GameData.DIFFICULTIES.has(difficulty_id):
		difficulty_id = "normal"
	var char_id := String(meta.get("selected_character", selected_character))
	if CharacterData.CHARACTERS.has(char_id):
		selected_character = char_id
	time = maxf(0.0, float(meta.get("time", 0.0)))
	level = maxi(1, int(meta.get("level", 1)))
	xp = maxi(0, int(meta.get("xp", 0)))
	xp_need = GameData.xp_requirement(level)
	kills = maxi(0, int(meta.get("kills", 0)))
	run_species = meta.get("species", {}).duplicate()
	run_weapon_kills.clear()
	pending_levelups = maxi(0, int(meta.get("pending_levelups", 0)))
	levelup_open = pending_levelups > 0
	# 출전 후 장비를 바꿔도 저장된 잔여 횟수는 유지하며 새 보너스를 추가하지 않는다.
	rerolls = int(meta.get("rerolls", REROLL_MAX))
	banishes = int(meta.get("banishes", BANISH_MAX))
	run_damage_taken = maxf(0.0, float(meta.get("run_damage_taken", 0.0)))
	_run_achievement_bonus = maxi(0, int(meta.get("achievement_bonus", 0)))
	_run_achievement_ids.clear()
	var saved_ids = meta.get("achievement_ids", [])
	if saved_ids is Array:
		for id in saved_ids:
			if id is String and achievements.has(id) and not _run_achievement_ids.has(id):
				_run_achievement_ids.append(id)
	last_boss_killed = false
	boss = null
	miniboss = null
	var warned = meta.get("warned", {})
	_warned = warned if warned is Dictionary else {}
	_next_warning_time = 0.0
	mode = String(meta.get("mode", "campaign"))
	if mode != "endless" and mode != "daily":
		mode = "campaign"
	if not is_daily():
		selected_stage = stage_id
		selected_difficulty = difficulty_id
	var loaded_daily = meta.get("daily_info", {})
	daily_info = loaded_daily if loaded_daily is Dictionary else {}
	run_hp_mult = float(meta.get("run_hp_mult", 1.0))
	run_damage_mult = float(meta.get("run_damage_mult", 1.0))
	run_speed_mult = float(meta.get("run_speed_mult", 1.0))
	run_spawn_mult = float(meta.get("run_spawn_mult", 1.0))
	run_pickup_bonus = float(meta.get("run_pickup_bonus", 0.0))
	run_elite_bonus = float(meta.get("run_elite_bonus", 0.0))
	endless_boss_wave = maxi(0, int(meta.get("endless_boss_wave", 0)))
	endless_boss_kills = clampi(int(meta.get("endless_boss_kills", 0)), 0, endless_boss_wave)


func add_xp(amount: int) -> void:
	if not running:
		return
	xp += amount
	while xp >= xp_need:
		xp -= xp_need
		level += 1
		xp_need = GameData.xp_requirement(level)
		pending_levelups += 1
	xp_changed.emit(xp, xp_need, level)
	if pending_levelups > 0 and not levelup_open:
		levelup_open = true
		level_up_requested.emit()


func upgrade_choice_level() -> int:
	# 여러 레벨을 한 번에 얻었을 때 가장 먼저 쌓인 강화부터 처리한다.
	return maxi(1, level - maxi(0, pending_levelups - 1))


func finish_levelup() -> bool:
	pending_levelups = maxi(0, pending_levelups - 1)
	if pending_levelups <= 0:
		levelup_open = false
		return true
	return false


func use_reroll() -> bool:
	if rerolls <= 0:
		return false
	rerolls -= 1
	return true


func use_banish() -> bool:
	if banishes <= 0:
		return false
	banishes -= 1
	return true


# ------------------------------------------------------------------ equipment
func ensure_equipment() -> void:
	var seen := {}
	var clean_inv: Array = []
	var serial := maxi(1, next_item_uid)
	for raw in inventory:
		if not raw is Dictionary:
			continue
		var item: Dictionary = (raw as Dictionary).duplicate(true)
		var slot := String(item.get("slot", ""))
		if not EquipmentData.ITEM_SLOT_LABELS.has(slot):
			continue
		var rarity_id := String(item.get("rarity", "common"))
		if not EquipmentData.RARITIES.has(rarity_id):
			rarity_id = "common"
		item["rarity"] = rarity_id
		item["level"] = clampi(int(item.get("level", 1)), 1,
			int(EquipmentData.RARITIES[rarity_id]["max_level"]))
		if slot == "weapon":
			var wid := String(item.get("weapon_id", ""))
			if not GameData.WEAPONS.has(wid):
				wid = "moon_shot"
			item["weapon_id"] = wid
		else:
			item["weapon_id"] = ""
		var uid := String(item.get("uid", ""))
		if uid == "" or seen.has(uid):
			while true:
				uid = "eq_%d" % serial
				serial += 1
				if not seen.has(uid):
					break
			item["uid"] = uid
		seen[uid] = true
		clean_inv.append(item)
	inventory = clean_inv
	next_item_uid = maxi(serial, next_item_uid)

	var clean_eq := {}
	var used := {}
	for slot in EquipmentData.SLOT_ORDER:
		var uid := String(equipped.get(slot, ""))
		if uid == "" or used.has(uid):
			continue
		var item: Dictionary = item_by_uid(uid)
		if item.is_empty():
			continue
		if not EquipmentData.slot_accepts(String(item.get("slot", "")), slot):
			continue
		clean_eq[slot] = uid
		used[uid] = true
	equipped = clean_eq

	if not equipment_initialized and inventory.is_empty():
		_grant_starter_equipment()
	else:
		equipment_initialized = true
	_clear_incompatible_character_gear()
	var sig_added := ensure_character_signature(selected_character, false)
	if sig_added:
		_auto_equip_signature_items(_character_signature_items(selected_character))
		_note_legendary_gear()
	save_settings()
	equipment_changed.emit()


func _grant_starter_equipment() -> void:
	equipment_initialized = true
	shards = maxi(shards, STARTER_SHARDS)
	for slot in EquipmentData.ARMOR_ORDER:
		var item := add_item(EquipmentData.make_item(slot, "common", 1), false)
		equipped[slot] = String(item["uid"])
	var main_item := add_item(EquipmentData.make_item("weapon", "common", 1, "moon_shot"), false)
	equipped["main"] = String(main_item["uid"])
	var second_item := add_item(EquipmentData.make_item("weapon", "common", 1, "satellite"), false)
	equipped["secondary"] = String(second_item["uid"])
	for slot in EquipmentData.RING_SLOTS:
		var ring := add_item(EquipmentData.make_item("ring", "common", 1), false)
		equipped[slot] = String(ring["uid"])
	var necklace := add_item(EquipmentData.make_item("necklace", "common", 1), false)
	equipped["necklace"] = String(necklace["uid"])
	equipment_changed.emit()


func _new_uid() -> String:
	next_item_uid = maxi(1, next_item_uid)
	while true:
		var uid := "eq_%d" % next_item_uid
		next_item_uid += 1
		if not _uid_in_use(uid):
			return uid
	return "eq_1"


func _uid_in_use(uid: String) -> bool:
	for item in inventory:
		if item is Dictionary and String(item.get("uid", "")) == uid:
			return true
	for slot in equipped.keys():
		if String(equipped[slot]) == uid:
			return true
	return false


func add_item(item: Dictionary, save_now: bool = false) -> Dictionary:
	var added := _append_item(item)
	equipment_changed.emit()
	if save_now:
		save_settings()
	return added


func _append_item(item: Dictionary) -> Dictionary:
	var copy: Dictionary = item.duplicate(true)
	# 처음부터 높은 레벨로 지급되는 전리품과 조각을 투자한 장비를 구분한다.
	copy["acquired_level"] = int(copy.get("level", 1))
	if String(copy.get("uid", "")) == "":
		copy["uid"] = _new_uid()
	inventory.append(copy)
	equipment_initialized = true
	return copy


func new_random_item(rarity_id: String = "", level: int = 1, slot: String = "") -> Dictionary:
	var item_slot := slot
	if item_slot == "":
		item_slot = EquipmentData.roll_drop_slot()
	if rarity_id == "":
		rarity_id = EquipmentData.roll_rarity(0.0)
	var item := EquipmentData.make_item(item_slot, rarity_id, level)
	return add_item(item, false)


func item_by_uid(uid: String) -> Dictionary:
	for item in inventory:
		if item is Dictionary and String(item.get("uid", "")) == uid:
			return item
	return {}


func equipped_item(slot: String) -> Dictionary:
	var uid := String(equipped.get(slot, ""))
	if uid == "":
		return {}
	return item_by_uid(uid)


func is_item_equipped(uid: String) -> bool:
	for slot in equipped.keys():
		if String(equipped[slot]) == uid:
			return true
	return false


func equipped_slot_of(uid: String) -> String:
	for slot in EquipmentData.SLOT_ORDER:
		if String(equipped.get(slot, "")) == uid:
			return slot
	return ""


func preview_equip(uid: String, slot: String) -> Dictionary:
	# 비교 화면에서는 실제 장착 상태와 저장 데이터를 변경하지 않는다.
	var layout := equipped.duplicate()
	var result := _place_equipment(layout, uid, slot)
	if result["ok"]:
		result["layout"] = layout
		result["power_after"] = loadout_power(layout)
		result["pieces_after"] = signature_count_in(layout, selected_character)
	return result


func equip_item(uid: String, target_slot: String = "") -> Dictionary:
	var layout := equipped.duplicate()
	var result := _place_equipment(layout, uid, target_slot)
	if result["ok"] and not _commit_equipment(layout):
		return {"ok": false, "save_failed": true, "message": EQUIPMENT_SAVE_ERROR}
	return result


func _place_equipment(layout: Dictionary, uid: String, target_slot: String) -> Dictionary:
	var item: Dictionary = item_by_uid(uid)
	if item.is_empty():
		return {"ok": false, "message": "장비를 찾을 수 없습니다."}
	var item_character := EquipmentData.item_character(item)
	if item_character != "" and item_character != selected_character:
		return {"ok": false, "message": "%s 전용 장비입니다." % CharacterData.display_name(item_character)}
	var item_slot := String(item.get("slot", ""))
	var targets := EquipmentData.target_slots(item_slot)
	if targets.is_empty():
		return {"ok": false, "message": "장착할 수 없는 장비입니다."}
	var slot := target_slot
	if slot == "":
		slot = String(targets[0])
		for candidate in targets:
			if String(layout.get(candidate, "")) == "":
				slot = String(candidate)
				break
	if not (slot in targets):
		return {"ok": false, "message": "이 장비를 장착할 수 없는 슬롯입니다."}
	if String(layout.get(slot, "")) == uid:
		return {"ok": false, "message": "이미 장착 중입니다."}
	if item_slot == "weapon":
		for other in EquipmentData.WEAPON_SLOTS:
			if other == slot:
				continue
			var other_item := item_by_uid(String(layout.get(other, "")))
			if not other_item.is_empty() and String(other_item.get("uid", "")) != uid:
				if String(other_item.get("weapon_id", "")) == String(item.get("weapon_id", "")):
					return {"ok": false, "message": "같은 무기는 주/보조에 동시 장착할 수 없습니다."}
	for other in targets:
		if other != slot and String(layout.get(other, "")) == uid:
			layout.erase(other)
	layout[slot] = uid
	return {"ok": true, "slot": slot, "message": "장착했습니다."}


func _commit_equipment(layout: Dictionary) -> bool:
	var previous := equipped
	var initialized := equipment_initialized
	var legendary := bool(stats.get("legendary_equipped", false))
	equipped = layout
	equipment_initialized = true
	_note_legendary_gear()
	if not save_settings():
		equipped = previous
		equipment_initialized = initialized
		stats["legendary_equipped"] = legendary
		return false
	equipment_changed.emit()
	_check_achievements()
	return true


func unequip_slot(slot: String) -> bool:
	if not equipped.has(slot):
		return false
	var layout := equipped.duplicate()
	layout.erase(slot)
	return _commit_equipment(layout)


func enhance_item(uid: String, target: int = -1, expected_cost: int = -1) -> Dictionary:
	var item: Dictionary = item_by_uid(uid)
	if item.is_empty():
		return {"ok": false, "message": "장비를 찾을 수 없습니다."}
	var cap := EquipmentData.max_level(item)
	var lv := int(item.get("level", 1))
	if lv >= cap:
		return {"ok": false, "message": "이미 최대 레벨입니다."}
	if target == -1:
		target = lv + 1
	if target <= lv or target > cap:
		return {"ok": false, "message": "강화할 레벨을 다시 선택하세요."}
	var cost := int(EquipmentData.enhancement_plan(item, target, shards)["cost"])
	if expected_cost >= 0 and expected_cost != cost:
		return {"ok": false, "message": "강화 비용이 바뀌었습니다. 다시 확인하세요."}
	if shards < cost:
		return {"ok": false, "message": "달빛 조각이 부족합니다."}
	var previous_max := int(stats.get("max_enhance", 0))
	var initialized := equipment_initialized
	shards -= cost
	item["level"] = target
	stats["max_enhance"] = maxi(previous_max, target)
	equipment_initialized = true
	if not save_settings():
		shards += cost
		item["level"] = lv
		stats["max_enhance"] = previous_max
		equipment_initialized = initialized
		return {"ok": false, "save_failed": true, "message": EQUIPMENT_SAVE_ERROR}
	equipment_changed.emit()
	_check_achievements()
	return {"ok": true, "message": "강화 완료! Lv.%d → Lv.%d  ·  조각 -%d" % [lv, target, cost], "cost": cost}


func saved_loadout_number(uid: String) -> int:
	for i in loadouts.size():
		var slots = loadouts[i].get("slots", {}) if loadouts[i] is Dictionary else {}
		if slots is Dictionary and uid in slots.values():
			return i + 1
	return 0


func remembered_gear_index() -> Dictionary:
	# 장비 목록을 그릴 때 가방의 모든 아이템마다 친구별 슬롯을 다시 순회하지 않는다.
	var users := {}
	for id in CharacterData.ORDER:
		if not _friend_gear.has(id):
			continue
		for uid in _friend_gear[id].values():
			if not users.has(uid):
				users[uid] = []
			if not users[uid].has(id):
				users[uid].append(id)
	return users


func remembered_gear_users(uid: String) -> Array[String]:
	var names: Array[String] = []
	for id in _friend_gear:
		if uid in _friend_gear[id].values():
			names.append(CharacterData.display_name(id))
	return names


func dismantle_item(uid: String) -> Dictionary:
	if is_item_equipped(uid):
		return {"ok": false, "message": "장착 중인 장비는 분해할 수 없습니다."}
	var found: Dictionary = item_by_uid(uid)
	if found.is_empty():
		return {"ok": false, "message": "장비를 찾을 수 없습니다."}
	if bool(found.get("locked", false)):
		return {"ok": false, "message": "잠근 장비는 분해할 수 없습니다."}
	if EquipmentData.is_signature(found):
		return {"ok": false, "message": "전용 장비는 분해할 수 없습니다."}
	var saved := saved_loadout_number(uid)
	if saved > 0:
		return {"ok": false, "message": "로드아웃 %d에 저장된 장비입니다." % saved}
	for i in inventory.size():
		var item: Dictionary = inventory[i]
		if String(item.get("uid", "")) != uid:
			continue
		var value := EquipmentData.dismantle_value(item)
		var name := EquipmentData.item_name(item)
		inventory.remove_at(i)
		shards += value
		if not save_settings():
			shards -= value
			inventory.insert(i, item)
			return {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
		equipment_changed.emit()
		return {"ok": true, "message": "%s 분해 · 달빛 조각 +%d" % [name, value], "value": value}
	return {"ok": false, "message": "장비를 찾을 수 없습니다."}


func item_locked(uid: String) -> bool:
	var item := item_by_uid(uid)
	return bool(item.get("locked", false)) if not item.is_empty() else false


func toggle_item_lock(uid: String) -> Dictionary:
	var item := item_by_uid(uid)
	if item.is_empty():
		return {"ok": false, "message": "장비를 찾을 수 없습니다."}
	var locked := not bool(item.get("locked", false))
	var had_lock := item.has("locked")
	item["locked"] = locked
	if not save_settings():
		if had_lock:
			item["locked"] = not locked
		else:
			item.erase("locked")
		return {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
	equipment_changed.emit()
	return {
		"ok": true, "locked": locked,
		"message": "잠금 설정" if locked else "잠금 해제",
	}


func bulk_level_protected(item: Dictionary) -> bool:
	var level := int(item.get("level", 1))
	# 획득 레벨이 없는 이전 저장은 강화 여부를 확정할 수 없어 개별 분해만 허용한다.
	return level > 1 and item.get("acquired_level") != level


func can_bulk_dismantle(item: Dictionary, rarities: Array) -> bool:
	var uid := String(item.get("uid", ""))
	return uid != "" and String(item.get("rarity", "common")) in rarities \
		and not bulk_level_protected(item) \
		and not bool(item.get("new_acquired", false)) and not bool(item.get("locked", false)) \
		and not EquipmentData.is_signature(item) and not is_item_equipped(uid) \
		and saved_loadout_number(uid) == 0 and remembered_gear_users(uid).is_empty()


func bulk_dismantle_preview(rarities: Array) -> Dictionary:
	var targets := {}
	for item in inventory:
		if can_bulk_dismantle(item, rarities):
			targets[String(item["uid"])] = EquipmentData.dismantle_value(item)
	return targets


func bulk_dismantle(rarities: Array = ["common", "rare"], selected: Variant = null) -> Dictionary:
	# 빈 선택과 기존 전체 분해 호출을 구분하고, 한 건이라도 달라지면 소모 전에 중단한다.
	if selected != null:
		if not selected is Dictionary or selected.is_empty():
			return {"ok": false, "message": "분해할 장비를 선택하세요."}
		var available := bulk_dismantle_preview(rarities)
		for uid in selected:
			if not available.has(uid) or available[uid] != selected[uid]:
				return {"ok": false, "message": "장비가 변경되었습니다. 다시 선택하세요."}
	var count := 0
	var value_total := 0
	# 장비 자체를 수정하지 않으므로 원래 순서와 참조만 보존한다.
	var original_order := inventory.duplicate()
	for i in range(inventory.size() - 1, -1, -1):
		var item: Dictionary = inventory[i]
		if selected != null and not selected.has(String(item.get("uid", ""))):
			continue
		if not can_bulk_dismantle(item, rarities):
			continue
		value_total += EquipmentData.dismantle_value(item)
		inventory.remove_at(i)
		count += 1
	if count > 0:
		shards += value_total
		if not save_settings():
			shards -= value_total
			inventory.assign(original_order)
			return {"ok": false, "count": 0, "value": 0, "message": EQUIPMENT_SAVE_ERROR}
		equipment_changed.emit()
	return {
		"ok": count > 0, "count": count, "value": value_total,
		"message": ("%d개 분해 · 달빛 조각 +%d" % [count, value_total]) if count > 0 else "분해할 일반·희귀 장비가 없습니다.",
	}


func save_loadout(index: int) -> Dictionary:
	if index < 0 or index >= loadouts.size():
		return {"ok": false, "message": "로드아웃 번호가 잘못되었습니다."}
	var slots := {}
	for slot in EquipmentData.SLOT_ORDER:
		var item := equipped_item(slot)
		if not item.is_empty():
			slots[slot] = String(item.get("uid", ""))
	if slots.is_empty():
		return {"ok": false, "message": "장착한 장비가 없습니다."}
	var previous: Dictionary = loadouts[index]
	loadouts[index] = {"character": selected_character, "slots": slots, "goal": starting_evolution_goal}
	if not save_settings():
		loadouts[index] = previous
		return {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
	return {"ok": true, "message": "로드아웃 %d 저장" % (index + 1), "count": slots.size()}


func apply_loadout(index: int, include_goal: bool = false) -> Dictionary:
	var preview := preview_loadout(index)
	if not preview["ok"]:
		return preview
	var layout: Dictionary = preview["layout"]
	var previous_goal := starting_evolution_goal
	if include_goal:
		starting_evolution_goal = preview["goal"]
	if not _commit_equipment(layout):
		starting_evolution_goal = previous_goal
		return {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
	var message := "로드아웃 %d 적용 · 장비 %d개" % [index + 1, layout.size()]
	if previous_goal != starting_evolution_goal:
		message += " · 목표 " + loadout_goal_name(starting_evolution_goal)
	return {"ok": true, "count": layout.size(), "message": message}


func preview_loadout(index: int) -> Dictionary:
	if index < 0 or index >= loadouts.size():
		return {"ok": false, "message": "로드아웃 번호가 잘못되었습니다."}
	var data: Dictionary = loadouts[index]
	if data.is_empty():
		return {"ok": false, "message": "빈 로드아웃입니다."}
	if String(data.get("character", "")) != selected_character:
		return {"ok": false, "message": "다른 친구의 로드아웃입니다."}
	var slots = data.get("slots", {})
	if not slots is Dictionary or slots.is_empty():
		return {"ok": false, "message": "적용할 장비가 없습니다."}
	# 모든 슬롯을 채울 수 있을 때만 기존 장비를 교체한다.
	var layout := {}
	for slot in slots:
		var uid := String(slots[slot])
		if slot not in EquipmentData.SLOT_ORDER or uid in layout.values():
			return {"ok": false, "message": "잘못된 로드아웃입니다. 현재 장비를 유지합니다."}
		var result := _place_equipment(layout, uid, String(slot))
		if not result["ok"]:
			return {"ok": false, "message": String(result["message"]) + " 현재 장비를 유지합니다."}
	# 목표 항목이 없는 이전 저장은 현재 목표를 유지하고, 빈 문자열은 명시적 해제다.
	var goal = data.get("goal", starting_evolution_goal)
	if not goal is String or (not goal.is_empty() and not GameData.EVOLUTIONS.has(goal)):
		goal = starting_evolution_goal
	return {"ok": true, "layout": layout, "goal": goal}


func loadout_goal_name(goal: String) -> String:
	if goal.is_empty():
		return "없음"
	return String(GameData.EVOLUTIONS.get(goal, {}).get("name", "미저장"))


func clear_loadout(index: int) -> Dictionary:
	if index < 0 or index >= loadouts.size():
		return {"ok": false, "message": "로드아웃 번호가 잘못되었습니다."}
	var previous: Dictionary = loadouts[index]
	loadouts[index] = {}
	if not save_settings():
		loadouts[index] = previous
		return {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
	return {"ok": true, "message": "로드아웃 %d 삭제" % (index + 1)}


func loadout_summary(index: int) -> String:
	if index < 0 or index >= loadouts.size():
		return "비어 있음"
	var data: Dictionary = loadouts[index]
	if data.is_empty():
		return "비어 있음"
	var slots: Dictionary = data.get("slots", {})
	var goal = data.get("goal")
	var name := loadout_goal_name(goal) if goal is String else "미저장"
	return "%d개 · %s\n목표 · %s" % [slots.size(), CharacterData.display_name(String(data.get("character", "dal"))), name]


func _note_legendary_gear() -> void:
	for slot in EquipmentData.SLOT_ORDER:
		var item := equipped_item(slot)
		if not item.is_empty() and EquipmentData.is_legendary(item):
			stats["legendary_equipped"] = true
			return


func equipment_bonuses(layout: Dictionary = equipped, upgraded: Dictionary = {}) -> Dictionary:
	var out := {}
	for key in EquipmentData.STAT_ORDER:
		out[key] = 0.0
	for slot in EquipmentData.SLOT_ORDER:
		var uid := String(layout.get(slot, ""))
		if uid.is_empty():
			continue
		var item := upgraded if upgraded.get("uid") == uid else item_by_uid(uid)
		if item.is_empty():
			continue
		var stats := EquipmentData.stats_for(item)
		for key in stats.keys():
			out[key] = float(out.get(key, 0.0)) + float(stats[key])
	return out


func equipped_weapons(layout: Dictionary = equipped) -> Array:
	var out: Array = []
	var seen := {}
	for slot in EquipmentData.WEAPON_SLOTS:
		var uid := String(layout.get(slot, ""))
		if uid.is_empty():
			continue
		var item := item_by_uid(uid)
		if item.is_empty():
			continue
		var wid := String(item.get("weapon_id", ""))
		if not GameData.WEAPONS.has(wid) or seen.has(wid):
			continue
		seen[wid] = true
		out.append({"slot": slot, "item": item})
	return out


func _effect_limit(effect: String) -> int:
	var slots := {}
	for template in EquipmentData.GACHA_LEGENDARIES:
		if template.get("effect", "") == effect:
			for slot in EquipmentData.target_slots(template.slot):
				slots[slot] = true
	return slots.size()


func starting_rerolls(layout: Dictionary = equipped) -> int:
	return REROLL_MAX + gacha_effect_count("reroll", layout)


func starting_ultimate_ratio(layout: Dictionary = equipped) -> float:
	return 0.5 if gacha_effect_count("ultimate", layout) > 0 else 0.0


func gacha_effect_count(effect: String, layout: Dictionary = equipped) -> int:
	var total := 0
	for slot in EquipmentData.SLOT_ORDER:
		var uid := String(layout.get(slot, ""))
		if uid.is_empty():
			continue
		var item := item_by_uid(uid)
		if not item.is_empty() and String(item.get("effect", "")) == effect:
			total += 1
	return total


func equipment_power() -> int:
	return loadout_power(equipped)


func loadout_power(layout: Dictionary) -> int:
	var total := 0.0
	for slot in EquipmentData.SLOT_ORDER:
		var uid := String(layout.get(slot, ""))
		if uid.is_empty():
			continue
		var item := item_by_uid(uid)
		if not item.is_empty():
			total += EquipmentData.item_power(item)
	return int(round(total))


func equipment_summary() -> String:
	return "전투력 %d · 달빛 조각 %d" % [equipment_power(), shards]


func reward_profile(stage: String, diff: String, victory := false, defeated := 0) -> Dictionary:
	var diff_idx := maxi(0, GameData.DIFFICULTY_ORDER.find(diff))
	var stage_idx := maxi(0, GameData.campaign_index(stage))
	var diff_mult := float([0.8, 1.0, 1.25, 1.6][mini(diff_idx, 3)])
	var stage_mult := 1.0 + float(stage_idx) * 0.02
	var luck := float(diff_idx) * 1.1 + float(stage_idx) * 0.8
	if victory:
		luck += 1.6
	if defeated > 0:
		luck += 2.0
	return {
		"shard_mult": diff_mult * stage_mult,
		"luck": luck,
		"drop_count": 1 + int(victory) + int(defeated > 0),
		"drop_level": 1 + (1 if diff_idx >= 2 else 0) + floori(float(stage_idx) / 20.0),
	}


func run_shards(multiplier: float, victory: bool, defeated: int) -> int:
	var gain := 40.0 + float(kills) * 0.16 + time * 0.09
	if victory:
		gain += 55.0
	return maxi(5, roundi((gain + 45.0 * defeated) * multiplier))


func run_reward_preview(victory: bool, defeated: int) -> Dictionary:
	return _reward_breakdown(victory, defeated, weekly_records if weekly_key == current_week_key() else {})


func _reward_breakdown(victory: bool, defeated: int, week: Dictionary) -> Dictionary:
	var profile := reward_profile(stage_id, difficulty_id, victory, defeated)
	var multiplier := float(profile["shard_mult"])
	# 이미 반올림한 합계의 차이로 각 보너스를 구해 표시 합계와 지급액을 맞춘다.
	var participation := run_shards(multiplier, false, 0)
	var base_shards := run_shards(multiplier, victory, 0)
	var total_shards := run_shards(multiplier, victory, defeated)
	var weekly_goal := not bool(week.get("journal_claimed", false)) and int(week.get("kills", 0)) + kills >= Journal.WEEKLY_KILLS
	var journal_shards := Journal.WEEKLY_SHARDS if weekly_goal else 0
	if victory and is_daily() and daily_reward_available(daily_run_key()):
		journal_shards += Journal.DAILY_SHARDS
	return {
		"luck": profile["luck"],
		"drop_level": int(profile["drop_level"]),
		"drop_count": profile["drop_count"],
		"shards": total_shards + journal_shards,
		"journal_shards": journal_shards,
		"weekly_goal": weekly_goal,
		"victory_shards": base_shards - participation,
		"boss_shards": total_shards - base_shards,
		"boss_count": defeated,
		"victory": victory,
		"boss": defeated > 0,
	}


func _prepare_run_rewards(victory: bool, boss_killed: bool) -> void:
	var defeated := endless_boss_kills if is_endless() else int(boss_killed)
	var rewards := _reward_breakdown(victory, defeated, weekly_records)
	if rewards.weekly_goal:
		weekly_records["journal_claimed"] = true
	var drops: Array = []
	for i in int(rewards["drop_count"]):
		var rarity_id := EquipmentData.roll_rarity(rewards["luck"])
		var item := EquipmentData.random_item(rarity_id, rewards["drop_level"])
		item["new_acquired"] = true
		drops.append(_append_item(item))
	shards += int(rewards["shards"])
	rewards["items"] = drops.duplicate(true)
	last_rewards = rewards
	equipment_initialized = true


func last_rewards_text() -> String:
	if last_rewards.is_empty():
		return ""
	var parts: Array = ["달빛 조각 +%d" % int(last_rewards.get("shards", 0))]
	var items: Array = last_rewards.get("items", [])
	for item in items:
		if item is Dictionary:
			parts.append("%s(%s)" % [
				EquipmentData.item_name(item),
				EquipmentData.rarity_name(String(item.get("rarity", "common"))),
			])
	return " · ".join(parts)


func go_equipment(return_to: String = "stage_select", focus_uid: String = "") -> bool:
	if get_tree().change_scene_to_file(EQUIPMENT_SCENE) != OK:
		return false
	inventory_return = return_to
	inventory_focus_uid = focus_uid
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	return true


func close_equipment() -> void:
	if inventory_return == "gacha":
		go_gacha(gacha_return)
	elif inventory_return == "stage_select":
		go_stage_select()
	else:
		go_title()


# ------------------------------------------------------------------ characters
func character_data() -> Dictionary:
	return CharacterData.get_character(selected_character)


func item_by_sig_id(sig_id: String) -> Dictionary:
	for item in inventory:
		if item is Dictionary and String(item.get("sig_id", "")) == sig_id:
			return item
	return {}


func _character_signature_items(character_id: String) -> Array:
	var out: Array = []
	for template in EquipmentData.signature_set(character_id):
		var item := item_by_sig_id(String(template.get("sig_id", "")))
		if not item.is_empty():
			out.append(item)
	return out


func ensure_character_signature(character_id: String, auto_equip: bool = false) -> bool:
	var added := false
	var items: Array = []
	for template in EquipmentData.signature_set(character_id):
		var sig_id := String(template.get("sig_id", ""))
		if sig_id == "":
			continue
		var item := item_by_sig_id(sig_id)
		if item.is_empty():
			item = _append_item(EquipmentData.make_signature_item(character_id, template, 1))
			added = true
		items.append(item)
	if auto_equip:
		_auto_equip_signature_items(items)
	return added


func _clear_incompatible_character_gear() -> void:
	for slot in equipped.keys():
		var uid := String(equipped[slot])
		var item := item_by_uid(uid)
		if item.is_empty():
			continue
		var owner := EquipmentData.item_character(item)
		if owner != "" and owner != selected_character:
			equipped.erase(slot)


func _item_usable(item: Dictionary) -> bool:
	var owner := EquipmentData.item_character(item)
	return owner == "" or owner == selected_character


func _sort_items_by_power(a: Dictionary, b: Dictionary) -> bool:
	var pa := EquipmentData.item_power(a)
	var pb := EquipmentData.item_power(b)
	if not is_equal_approx(pa, pb):
		return pa > pb
	return String(a.get("uid", "")) < String(b.get("uid", ""))


## 기본은 장비별 전투력 순이며 진화 우선일 때만 목표 무기의 시작 레벨을 먼저 비교한다.
func preview_auto_equip(prefer_goal: bool = false) -> Dictionary:
	var layout := equipped.duplicate()
	var weapons: Array = []
	for item in inventory:
		if item is Dictionary and String(item.get("slot", "")) == "weapon" and _item_usable(item):
			weapons.append(item)
	weapons.sort_custom(_sort_items_by_power)
	var goal := starting_evolution_goal if prefer_goal else ""
	if not goal.is_empty():
		var best_level := 0
		var goal_index := -1
		for i in weapons.size():
			if weapons[i].get("weapon_id") != goal:
				continue
			var level_at_start := EquipmentData.starting_weapon_level(weapons[i])
			if level_at_start > best_level:
				best_level = level_at_start
				goal_index = i
		if goal_index > 0:
			var preferred: Dictionary = weapons.pop_at(goal_index)
			weapons.push_front(preferred)
	var picked_weapons: Array = []
	var used_types := {}
	for w in weapons:
		var wid := String(w.get("weapon_id", ""))
		if used_types.has(wid):
			continue
		used_types[wid] = true
		picked_weapons.append(w)
		if picked_weapons.size() >= EquipmentData.WEAPON_SLOTS.size():
			break
	if not picked_weapons.is_empty():
		for slot in EquipmentData.WEAPON_SLOTS:
			layout.erase(slot)
		for i in picked_weapons.size():
			layout[String(EquipmentData.WEAPON_SLOTS[i])] = String(picked_weapons[i].get("uid", ""))

	var rings: Array = []
	for item in inventory:
		if item is Dictionary and String(item.get("slot", "")) == "ring" and _item_usable(item):
			rings.append(item)
	rings.sort_custom(_sort_items_by_power)
	if not rings.is_empty():
		var top_rings: Array = rings.slice(0, mini(rings.size(), EquipmentData.RING_SLOTS.size()))
		for slot in EquipmentData.RING_SLOTS:
			layout.erase(slot)
		for i in top_rings.size():
			layout[EquipmentData.RING_SLOTS[i]] = String(top_rings[i].get("uid", ""))

	for slot in EquipmentData.SLOT_ORDER:
		if slot in EquipmentData.WEAPON_SLOTS or slot in EquipmentData.RING_SLOTS:
			continue
		var best: Dictionary = {}
		var best_power := -1.0
		for item in inventory:
			if not item is Dictionary or String(item.get("slot", "")) != slot:
				continue
			if not _item_usable(item):
				continue
			var power := EquipmentData.item_power(item)
			if power > best_power:
				best = item
				best_power = power
		if best.is_empty():
			continue
		var uid := String(best.get("uid", ""))
		if String(layout.get(slot, "")) == uid:
			continue
		if best_power > _slot_power(slot):
			layout[slot] = uid

	var changes := 0
	for slot in EquipmentData.SLOT_ORDER:
		if layout.get(slot, "") != equipped.get(slot, ""):
			changes += 1
	return {"layout": layout, "changes": changes, "power": loadout_power(layout), "goal": goal}


func auto_equip_best(expected: Dictionary = {}) -> Dictionary:
	var plan := preview_auto_equip(not String(expected.get("goal", "")).is_empty())
	if not expected.is_empty() and expected != plan:
		return {"ok": false, "changes": 0, "message": "추천 장비가 변경되었습니다. 다시 확인하세요."}
	var changes := int(plan["changes"])
	if changes == 0:
		return {"ok": false, "changes": 0, "message": "자동 장착으로 바뀌는 장비가 없습니다."}
	if not _commit_equipment(plan["layout"]):
		return {"ok": false, "changes": 0, "message": EQUIPMENT_SAVE_ERROR}
	return {"ok": true, "changes": changes, "message": "자동 장착으로 %d칸을 변경했습니다." % changes}


func _slot_power(slot: String) -> float:
	var item := equipped_item(slot)
	if item.is_empty():
		return 0.0
	return EquipmentData.item_power(item)


func _weapon_type_conflict(item: Dictionary, target: String) -> bool:
	var wid := String(item.get("weapon_id", ""))
	for other in EquipmentData.WEAPON_SLOTS:
		if other == target:
			continue
		var other_item := equipped_item(other)
		if other_item.is_empty():
			continue
		if String(other_item.get("uid", "")) == String(item.get("uid", "")):
			continue
		if String(other_item.get("weapon_id", "")) == wid:
			return true
	return false


func _best_weapon_target(item: Dictionary) -> String:
	var candidates: Array = EquipmentData.WEAPON_SLOTS.duplicate()
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return _slot_power(a) < _slot_power(b)
	)
	var power := EquipmentData.item_power(item)
	for target in candidates:
		if _slot_power(String(target)) >= power:
			continue
		if _weapon_type_conflict(item, String(target)):
			continue
		return String(target)
	return ""


func _best_ring_target(item: Dictionary) -> String:
	var candidates: Array = EquipmentData.RING_SLOTS.duplicate()
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return _slot_power(a) < _slot_power(b)
	)
	var power := EquipmentData.item_power(item)
	for target in candidates:
		if _slot_power(String(target)) < power:
			return String(target)
	return ""


func _auto_equip_signature_items(items: Array) -> void:
	for item in items:
		if not item is Dictionary:
			continue
		var uid := String(item.get("uid", ""))
		if uid == "" or is_item_equipped(uid):
			continue
		var item_slot := String(item.get("slot", ""))
		var target := ""
		if item_slot == "weapon":
			target = _best_weapon_target(item)
		elif item_slot == "ring":
			target = _best_ring_target(item)
		elif item_slot in ["helmet", "gloves", "chest", "pants", "boots", "cape", "necklace"]:
			if _slot_power(item_slot) < EquipmentData.item_power(item):
				target = item_slot
		if target != "":
			_place_equipment(equipped, uid, target)


func _fill_empty_slots_after_character_swap(slots: Array) -> void:
	for slot in slots:
		if String(equipped.get(slot, "")) != "":
			continue
		var item_slot: String = "weapon" if slot in EquipmentData.WEAPON_SLOTS else (
			"ring" if slot in EquipmentData.RING_SLOTS else String(slot))
		var best: Dictionary = {}
		var best_power := -1.0
		for item in inventory:
			if not item is Dictionary:
				continue
			var uid := String(item.get("uid", ""))
			if uid == "" or is_item_equipped(uid):
				continue
			if String(item.get("slot", "")) != item_slot:
				continue
			var owner := EquipmentData.item_character(item)
			if owner != "" and owner != selected_character:
				continue
			if item_slot == "weapon" and _weapon_type_conflict(item, String(slot)):
				continue
			var power := EquipmentData.item_power(item)
			if power > best_power:
				best = item
				best_power = power
		if not best.is_empty():
			_place_equipment(equipped, String(best.get("uid", "")), String(slot))


func select_character(character_id: String, preview_only: bool = false, confirmed_run: Dictionary = {}) -> Dictionary:
	if not CharacterData.CHARACTERS.has(character_id):
		return {"ok": false, "message": "알 수 없는 친구입니다."}
	if character_id == selected_character:
		return {"ok": true, "changed": false, "message": "이미 선택된 친구입니다."}
	if running or settlement_pending:
		return {"ok": false, "message": "전투를 마치고 결과를 저장한 뒤 변경해 주세요."}
	# 편성 변경 전에 확인한 전투만 포기한다. 미리보기는 저장 파일을 읽지 않는다.
	if not preview_only:
		var current := checkpoint_for_choice()
		var changed: bool = not current.snapshot.is_empty() if confirmed_run.is_empty() else current != confirmed_run
		if changed:
			return {"ok": false, "message": "저장된 전투가 바뀌었습니다. 다시 확인해 주세요."}
	# 장비 원본은 건드리지 않고 새 전용 장비와 슬롯 배치만 복사본에 반영한다.
	var previous_character := selected_character
	var previous_inventory := inventory
	var previous_equipped := equipped
	var previous_uid := next_item_uid
	var previous_initialized := equipment_initialized
	inventory = inventory.duplicate()
	equipped = equipped.duplicate()
	selected_character = character_id
	var remembered := _friend_gear.has(character_id)
	var missing := []
	if remembered:
		equipped.clear()
		ensure_character_signature(character_id, false)
		var layout: Dictionary = _friend_gear[character_id]
		for slot in EquipmentData.SLOT_ORDER:
			var uid := String(layout.get(slot, ""))
			if uid.is_empty():
				continue
			if uid in equipped.values() or not _place_equipment(equipped, uid, slot)["ok"]:
				missing.append(slot)
		# 의도적으로 비운 슬롯은 유지하고 사라진 장비만 교체한다.
		_fill_empty_slots_after_character_swap(missing)
	else:
		_clear_incompatible_character_gear()
		ensure_character_signature(character_id, true)
		_fill_empty_slots_after_character_swap(EquipmentData.SLOT_ORDER)
	var result := {"ok": true, "power": equipment_power(), "changes": 0, "slots": [],
		"remembered": remembered, "missing": missing.size()}
	if preview_only:
		# 임시 슬롯을 원상복구하기 전에 실제 출전 계산으로 미리보기를 만든다.
		result["loadout"] = Player.starting_loadout()
	for slot in EquipmentData.SLOT_ORDER:
		var before := String(previous_equipped.get(slot, ""))
		if before != String(equipped.get(slot, "")):
			result["changes"] += 1
			if preview_only:
				# 새 전용 장비는 원래 가방을 복구한 뒤에는 고유 번호로 조회할 수 없다.
				result["slots"].append({"slot": slot, "before": item_by_uid(before), "after": equipped_item(slot)})
	if not preview_only:
		var previous_friend_gear := _friend_gear
		_friend_gear = _friend_gear.duplicate()
		_friend_gear.erase(character_id)
		_friend_gear[previous_character] = previous_equipped.duplicate()
		var replacing := not confirmed_run.is_empty()
		var previous_legendary = stats.get("legendary_equipped")
		_note_legendary_gear()
		if replacing:
			_settlement_serial += 1
		if save_settings():
			if replacing:
				clear_run_checkpoint()
			character_changed.emit()
			equipment_changed.emit()
			_check_achievements()
			var message := "%s가 전선에 합류했습니다." % CharacterData.display_name(character_id)
			if remembered:
				message += "  ·  마지막 장비 복원" if missing.is_empty() else "  ·  복원 불가 %d칸은 자동 배치 대상" % missing.size()
			return {"ok": true, "changed": true, "message": message}
		_friend_gear = previous_friend_gear
		if replacing:
			_settlement_serial -= 1
		if previous_legendary == null:
			stats.erase("legendary_equipped")
		else:
			stats["legendary_equipped"] = previous_legendary
		result = {"ok": false, "message": EQUIPMENT_SAVE_ERROR}
	selected_character = previous_character
	inventory = previous_inventory
	equipped = previous_equipped
	next_item_uid = previous_uid
	equipment_initialized = previous_initialized
	return result


func go_characters(return_to: String = "stage_select") -> void:
	character_return = return_to
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	get_tree().change_scene_to_file(CHARACTER_SCENE)


func go_achievements(return_to: String = "stage_select") -> void:
	achievement_return = return_to
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	get_tree().change_scene_to_file(ACHIEVEMENTS_SCENE)


func close_achievements() -> void:
	if achievement_return == "title":
		go_title()
	else:
		go_stage_select()


func go_gacha(return_to: String = "title") -> void:
	gacha_return = return_to
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	get_tree().change_scene_to_file(GACHA_SCENE)


func close_gacha() -> void:
	if gacha_return == "equipment":
		go_equipment("title")
	else:
		go_title()


func add_diamonds(amount: int, save_now: bool = false) -> void:
	diamonds = maxi(0, diamonds + amount)
	diamonds_changed.emit(diamonds)
	if save_now:
		save_settings()


func daily_free_gacha_available() -> bool:
	return gacha_free_date != daily_key()


func gacha_pull(count: int, free: bool = false) -> Dictionary:
	if count != 1 and count != 10:
		return {"ok": false, "message": "1회 또는 10회만 소환할 수 있습니다."}
	var today := daily_key()
	if free and (count != 1 or gacha_free_date == today):
		return {"ok": false, "message": "오늘의 무료 소환을 이미 사용했습니다."}
	var cost := 0 if free else (GACHA_1_COST if count == 1 else GACHA_10_COST)
	if not free and diamonds < cost:
		return {"ok": false, "message": "다이아가 부족합니다."}
	# 연속 소환은 한 번에 저장하고, 저장 전에는 획득 알림을 보내지 않는다.
	var old_free_date := gacha_free_date
	var old_pity := gacha_pity
	var old_shards := shards
	var old_uid := next_item_uid
	var old_size := inventory.size()
	var old_initialized := equipment_initialized
	var old_history := gacha_history
	gacha_history = old_history.duplicate()
	if free:
		gacha_free_date = today
	else:
		diamonds -= cost
	var results: Array = []
	var high_rank := false
	for i in count:
		gacha_pity += 1
		var rarity := "common"
		var guarantee := ""
		if gacha_pity >= EquipmentData.GACHA_PITY_LIMIT:
			rarity = "legendary"
			guarantee = "pity"
		else:
			var roll := randf()
			if roll < EquipmentData.GACHA_LEGENDARY_RATE:
				rarity = "legendary"
			elif roll < EquipmentData.GACHA_EPIC_OR_HIGHER:
				rarity = "epic"
			elif roll < EquipmentData.GACHA_RARE_OR_HIGHER:
				rarity = "rare"
		if count == 10 and i == 9 and not high_rank and rarity in ["common", "rare"]:
			rarity = "epic"
			guarantee = "ten"
		if rarity == "legendary" or rarity == "epic":
			high_rank = true
		if rarity == "legendary":
			gacha_pity = 0
		var item := EquipmentData.make_gacha_item(rarity)
		var key := EquipmentData.gacha_dup_key(item)
		var duplicate := _has_gacha_key(key)
		if duplicate:
			var shard_gain := EquipmentData.gacha_duplicate_shards(item)
			shards += shard_gain
			item["duplicate"] = true
			item["shard_gain"] = shard_gain
		else:
			item["gacha_key"] = key
			item["new_acquired"] = true
			item = _append_item(item)
		results.append(item)
		gacha_history.append({
			"uid": "" if duplicate else String(item["uid"]),
			"name": EquipmentData.item_name(item),
			"rarity": rarity,
			"duplicate": duplicate,
			"shard_gain": int(item.get("shard_gain", 0)),
			"pull_size": count,
			"pull_index": i + 1,
			"guarantee": guarantee,
			# 최신순으로 볼 때 묶음의 첫 줄에만 전체 비용을 표시한다.
			"total_cost": cost if i == count - 1 else null,
			"date": today,
		})
	if gacha_history.size() > 30:
		gacha_history = gacha_history.slice(gacha_history.size() - 30)
	gacha_count += count
	if not save_settings():
		inventory.resize(old_size)
		equipment_initialized = old_initialized
		next_item_uid = old_uid
		gacha_history = old_history
		gacha_count -= count
		gacha_pity = old_pity
		gacha_free_date = old_free_date
		diamonds += cost
		shards = old_shards
		return {"ok": false, "save_failed": true, "message": "소환 저장 실패 · 재화와 소환 기회를 유지했습니다."}
	if inventory.size() > old_size:
		equipment_changed.emit()
	diamonds_changed.emit(diamonds)
	return {
		"ok": true,
		"items": results,
		"diamonds": diamonds,
		"pity": gacha_pity,
		"count": gacha_count,
		"cost": cost,
		"free": free,
	}


func _has_gacha_key(key: String) -> bool:
	for item in inventory:
		if item is Dictionary and EquipmentData.gacha_dup_key(item) == key:
			return true
	for slot in equipped.keys():
		var item := equipped_item(String(slot))
		if not item.is_empty() and EquipmentData.gacha_dup_key(item) == key:
			return true
	return false


func mark_item_seen(uid: String) -> void:
	for item in inventory:
		if item is Dictionary and String(item.get("uid", "")) == uid and bool(item.get("new_acquired", false)):
			item["new_acquired"] = false
			equipment_changed.emit()
			save_settings()
			return


func login_reward_day(today: String) -> int:
	if gacha_login_date == today:
		return 0
	# 출석일과 전날 모두 기기의 현지 날짜를 기준으로 계산한다.
	var yesterday := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(today + "T00:00:00") - 86400)
	return clampi(gacha_login_streak + 1 if gacha_login_date == yesterday else 1, 1, 7)


func login_reward_amount(day: int) -> int:
	return 50 * day


func claim_login_reward() -> int:
	var today := daily_key()
	var day := login_reward_day(today)
	if day == 0:
		return 0
	var previous_day := gacha_login_streak
	var previous_date := gacha_login_date
	gacha_login_streak = day
	gacha_login_date = today
	var amount := login_reward_amount(day)
	diamonds += amount
	if not save_settings():
		diamonds -= amount
		gacha_login_streak = previous_day
		gacha_login_date = previous_date
		return -1
	diamonds_changed.emit(diamonds)
	return amount


func altar_level(id: String) -> int:
	return maxi(0, int(altar_levels.get(id, 0)))


func altar_cost(id: String) -> int:
	return AltarData.cost(id, altar_level(id))


func altar_bonuses() -> Dictionary:
	var out := {
		"max_hp": 0.0, "damage_pct": 0.0, "speed_pct": 0.0,
		"pickup": 0.0, "xp_pct": 0.0, "crit": 0.0, "companion": 0,
	}
	for upgrade in AltarData.all():
		var id := String(upgrade["id"])
		var lv := altar_level(id)
		if lv <= 0:
			continue
		var stat := String(upgrade["stat"])
		if stat == "companion":
			out["companion"] = lv
		else:
			out[stat] = float(out.get(stat, 0.0)) + float(upgrade["per"]) * float(lv)
	return out


func buy_altar_upgrade(id: String, target: int = -1, expected_cost: int = -1) -> Dictionary:
	var upgrade := AltarData.get_upgrade(id)
	if upgrade.is_empty():
		return {"ok": false, "message": "알 수 없는 제단 강화입니다."}
	var lv := altar_level(id)
	var cap := int(upgrade["max"])
	if lv >= cap:
		return {"ok": false, "message": "이미 최대 레벨입니다."}
	if target == -1:
		target = lv + 1
	if target <= lv or target > cap:
		return {"ok": false, "message": "강화할 레벨을 다시 선택해 주세요."}
	var cost := AltarData.cost_to_level(id, lv, target)
	if expected_cost != -1 and cost != expected_cost:
		return {"ok": false, "message": "강화 비용이 변경되었습니다. 항목을 다시 선택하세요."}
	if shards < cost:
		return {"ok": false, "message": "달빛 조각이 부족합니다."}
	var had_level := altar_levels.has(id)
	shards -= cost
	altar_levels[id] = target
	if not save_settings():
		shards += cost
		if had_level:
			altar_levels[id] = lv
		else:
			altar_levels.erase(id)
		return {"ok": false, "message": "강화 저장 실패 · 조각을 사용하지 않았습니다."}
	altar_changed.emit()
	return {
		"ok": true, "level": target, "cost": cost,
		"message": "%s Lv.%d" % [String(upgrade["name"]), target],
	}


func go_altar(return_to: String = "stage_select", unlock_id: String = "") -> bool:
	if get_tree().change_scene_to_file(ALTAR_SCENE) != OK:
		return false
	altar_return = return_to
	altar_preview.clear()
	companion_preview = unlock_id
	if unlock_id in CompanionData.ids() and not companion_unlocked(unlock_id):
		altar_preview = {"id": "companion", "target": CompanionData.get_companion(unlock_id)["unlock"], "from_codex": true}
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	return true


func close_altar() -> void:
	if altar_return == "title":
		go_title()
	else:
		go_stage_select()


func run_companion(snapshot: Dictionary) -> Dictionary:
	var saved: Dictionary = snapshot.get("companion", {})
	var id := String(saved.get("id", ""))
	var level := int(saved.get("level", 0))
	if id in CompanionData.ids() and level >= int(CompanionData.get_companion(id)["unlock"]) and level <= int(AltarData.get_upgrade("companion")["max"]):
		return {"id": id, "level": level}
	# 출전 뒤 제단에서 동료를 처음 해금해도 진행 중인 전투에는 합류하지 않는다.
	var bonuses = snapshot.get("player", {}).get("run_bonuses", {})
	if bonuses is Dictionary and bonuses.get("altar") is Dictionary and bonuses["altar"].get("companion") == 0:
		return {}
	# 새 전투와 동료 기록이 없는 구버전 저장은 현재 편성을 사용한다.
	level = altar_level("companion")
	return {"id": selected_companion, "level": level} if level > 0 else {}


func companion_unlocked(id: String) -> bool:
	var companion := CompanionData.get_companion(id)
	return altar_level("companion") >= int(companion.get("unlock", 99))


func companion_data() -> Dictionary:
	return CompanionData.get_companion(selected_companion)


func select_companion(id: String) -> Dictionary:
	if not id in CompanionData.ids():
		return {"ok": false, "message": "알 수 없는 동료입니다."}
	if not companion_unlocked(id):
		var need := int(CompanionData.get_companion(id).get("unlock", 5))
		return {"ok": false, "message": "제단 동료 Lv.%d가 필요합니다." % need}
	if selected_companion == id:
		return {"ok": false, "message": "이미 함께하고 있습니다."}
	var previous := selected_companion
	selected_companion = id
	if not save_settings():
		selected_companion = previous
		return {"ok": false, "message": "저장 실패 · 기존 동료를 유지했습니다. 저장 공간을 확인해 주세요."}
	companion_changed.emit(id)
	return {"ok": true, "message": "새 전투 동료로 %s 선택  ·  다음 출전부터 적용됩니다." % String(CompanionData.get_companion(id)["name"])}


func go_companions(return_to: String = "altar", preview_id: String = "") -> void:
	companion_return = return_to
	companion_preview = preview_id if preview_id in CompanionData.ids() else selected_companion
	save_settings()
	get_tree().paused = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	get_tree().change_scene_to_file(COMPANIONS_SCENE)


func close_companions() -> void:
	if companion_return == "title":
		go_title()
	elif companion_return == "stage_select":
		go_stage_select()
	else:
		go_altar(altar_return)


func signature_set_count(character_id: String) -> int:
	return signature_count_in(equipped, character_id)


func signature_count_in(layout: Dictionary, character_id: String) -> int:
	var count := 0
	for slot in EquipmentData.SLOT_ORDER:
		var uid := String(layout.get(slot, ""))
		if uid.is_empty():
			continue
		var item := item_by_uid(uid)
		if not item.is_empty() and EquipmentData.is_signature(item) \
				and EquipmentData.item_character(item) == character_id:
			count += 1
	return count


func set_bonuses(layout: Dictionary = equipped) -> Dictionary:
	var out := {}
	for character_id in CharacterData.ORDER:
		var pieces := signature_count_in(layout, character_id)
		if pieces < 2:
			continue
		var bonus := EquipmentData.set_bonus_for(character_id, pieces)
		for key in bonus:
			out[key] = float(out.get(key, 0.0)) + float(bonus[key])
	return out


func _check_achievements(announce: bool = true, finishing_run: bool = false) -> int:
	if running and not finishing_run and Time.get_ticks_msec() < _achievement_retry_at:
		return 0
	var unlocked: Array[String] = []
	for a in AchievementData.all():
		var id := String(a["id"])
		if not achievements.has(id) and AchievementData.is_complete(a):
			unlocked.append(id)
	if unlocked.is_empty():
		return 0
	var earned := unlocked.size() * AchievementData.DIAMONDS
	for id in unlocked:
		achievements[id] = true
	diamonds += earned
	if finishing_run:
		# 정산 보상은 전적과 함께 저장하고 정산 재시도에서도 한 번만 지급한다.
		_run_achievement_ids.append_array(unlocked)
		_settlement_achievements.append_array(unlocked)
		return earned
	if not save_settings():
		diamonds -= earned
		for id in unlocked:
			achievements.erase(id)
		if announce and _achievement_retry_at == 0:
			warning.emit("업적 보상 저장 실패 · 업적 화면에서 다시 시도할 수 있습니다.", 3.4)
		_achievement_retry_at = Time.get_ticks_msec() + 5000
		return 0
	_achievement_retry_at = 0
	if running:
		_run_achievement_ids.append_array(unlocked)
		_run_achievement_bonus += earned
	if announce:
		diamonds_changed.emit(diamonds)
		_announce_achievements(unlocked)
	return earned


func _announce_achievements(ids: Array[String]) -> void:
	if ids.is_empty():
		return
	var title := String(AchievementData.get_achievement(ids[0])["name"])
	if ids.size() > 1:
		title += " 외 %d개" % (ids.size() - 1)
	warning.emit("업적 달성 · %s  ·  ◆ %d" % [title, ids.size() * AchievementData.DIAMONDS], 3.4)
	for id in ids:
		achievement_unlocked.emit(id)


func close_characters() -> void:
	match character_return:
		"stage_select":
			go_stage_select()
		"equipment":
			get_tree().paused = false
			Engine.time_scale = 1.0
			Audio.duck_music(false)
			get_tree().change_scene_to_file(EQUIPMENT_SCENE)
		_:
			go_title()



func bond_level(id: String) -> int:
	return Journal.rank_for(journal.bonds.get(id, 0), Journal.BOND)


func mastery_level(id: String) -> int:
	return Journal.rank_for(journal.weapons.get(id, 0), Journal.MASTERY)


func journal_count() -> int:
	return journal.species.size()


func add_kill(kind: String = "") -> void:
	if not running:
		return
	kills += 1
	if not kind.is_empty():
		run_species[kind] = int(run_species.get(kind, 0)) + 1
	stats["total_kills"] = int(stats.get("total_kills", 0)) + 1
	kills_changed.emit(kills)
	_check_achievements()


func note_evolution(count: int) -> void:
	stats["max_evolutions"] = maxi(int(stats.get("max_evolutions", 0)), count)
	_check_achievements()


func note_relics(count: int) -> void:
	stats["max_relics"] = maxi(int(stats.get("max_relics", 0)), count)
	_check_achievements()


func note_boss_kill() -> void:
	if is_endless():
		endless_boss_kills += 1
	stats["boss_kills"] = int(stats.get("boss_kills", 0)) + 1
	_check_achievements()


func note_damage_taken(amount: float) -> void:
	if running and amount > 0.0:
		run_damage_taken += amount


func stage_clear(boss_killed: bool = false) -> void:
	end_run(true, boss_killed)


func trigger_victory() -> void:
	stage_clear(true)


func end_run(victory: bool, boss_killed: bool = false) -> void:
	if not running or settlement_pending:
		return
	running = false
	finish_autosave()
	last_boss_killed = boss_killed
	var boss_remaining := 0
	if not boss_killed and is_instance_valid(boss) and not boss.dead and boss.max_hp > 0.0:
		boss_remaining = ceili(clampf(boss.hp / boss.max_hp, 0.0, 1.0) * 100.0)
	boss = null
	miniboss = null
	var survived := time
	var new_endless_best := is_endless() and survived > float(endless_best(stage_id).get("best_time", 0.0))
	var first_daily_clear := false
	var endless_was_locked := victory and is_chapter_boss_stage() and not is_endless_unlocked()
	ensure_week()
	# 정산 도중 주가 바뀌어도 지급 기록과 처치 수는 같은 주에 남긴다.
	var result_week := weekly_key
	_prepare_run_rewards(victory and not is_endless(), boss_killed)
	if mode == "endless":
		record_endless_result(survived, level, kills)
		record_weekly_endless(stage_id, survived, level, kills, result_week)
	elif mode == "daily":
		first_daily_clear = record_daily_result(survived, level, kills, victory)
		record_weekly_daily(survived, kills, victory, result_week)
		record["best_time"] = maxf(float(record["best_time"]), survived)
		record["best_level"] = maxi(int(record["best_level"]), level)
		record["best_kills"] = maxi(int(record["best_kills"]), kills)
	else:
		record_stage_result(stage_id, difficulty_id, victory, boss_killed, survived, level, kills)
		record_weekly_campaign(stage_id, difficulty_id, survived, level, kills, victory, result_week)
		if victory:
			record["victory"] = true
		record["best_time"] = maxf(float(record["best_time"]), survived)
		record["best_level"] = maxi(int(record["best_level"]), level)
		record["best_kills"] = maxi(int(record["best_kills"]), kills)
	stats["runs"] = int(stats.get("runs", 0)) + 1
	if victory:
		stats["wins"] = int(stats.get("wins", 0)) + 1
		if difficulty_id == "dark":
			stats["hard_wins"] = int(stats.get("hard_wins", 0)) + 1
		elif difficulty_id == "abyss":
			stats["nightmare_wins"] = int(stats.get("nightmare_wins", 0)) + 1
		if not is_endless() and run_damage_taken <= 0.0:
			stats["flawless_wins"] = int(stats.get("flawless_wins", 0)) + 1
	stats["max_level"] = maxi(int(stats.get("max_level", 1)), level)
	var bonuses := {}
	if first_daily_clear:
		bonuses["일일 도전 첫 승리"] = DAILY_FIRST_DIAMONDS
	if victory and boss_killed and weekly_boss_reward_key != weekly_key:
		weekly_boss_reward_key = weekly_key
		bonuses["주간 보스"] = WEEKLY_BOSS_DIAMONDS
	var chapter_reward_line := ""
	if victory and boss_killed and is_chapter_boss_stage():
		var chapter := GameData.chapter_of(stage_id)
		if not chapter_boss_claimed(chapter):
			chapter_rewards[chapter] = true
			var reward: Dictionary = GameData.chapter_boss_data(chapter).get("reward", {})
			chapter_reward_line = GameData.reward_text(reward)
			bonuses["챕터 첫 격파"] = CHAPTER_BOSS_DIAMONDS
	var journal_bonus := journal.settle(victory, daily_run_key() if is_daily() else daily_key())
	if journal_bonus > 0:
		bonuses["탐사 수첩"] = journal_bonus
	var bonus_total := 0
	for amount in bonuses.values():
		bonus_total += int(amount)
	diamonds += bonus_total
	if boss_remaining > 0:
		last_rewards["boss_remaining"] = boss_remaining
	if new_endless_best:
		last_rewards["endless_best"] = true
	if endless_was_locked and is_endless_unlocked():
		last_rewards["endless_unlocked"] = true
	if chapter_reward_line != "":
		last_rewards["chapter_reward"] = chapter_reward_line
	var achievement_bonus := _run_achievement_bonus + _check_achievements(true, true)
	if achievement_bonus > 0:
		bonuses["업적"] = achievement_bonus
		last_rewards["achievement_ids"] = _run_achievement_ids.duplicate()
	last_rewards["diamond_sources"] = bonuses
	last_rewards["diamonds"] = bonus_total + achievement_bonus
	_settlement_serial += 1
	settlement_pending = true
	save_run_result()
	run_ended.emit(victory, boss_killed)


func save_run_result() -> bool:
	# 재시도에서는 이미 결정된 보상과 전적만 기록한다.
	if not settlement_pending:
		return true
	if not save_settings():
		return false
	settlement_pending = false
	clear_run_checkpoint()
	equipment_changed.emit()
	diamonds_changed.emit(diamonds)
	if last_rewards.has("chapter_reward"):
		warning.emit("챕터 보스 격파 · 영구 보상  %s" % last_rewards["chapter_reward"], 5.0)
	_announce_achievements(_settlement_achievements)
	_settlement_achievements.clear()
	settlement_saved.emit()
	return true


func record_endless_result(survived: float, lv: int, kill_count: int) -> void:
	var rec: Dictionary = endless_records.get(stage_id, {
		"best_time": 0.0, "best_kills": 0, "best_level": 0, "runs": 0,
	})
	rec["runs"] = int(rec.get("runs", 0)) + 1
	rec["best_time"] = maxf(float(rec.get("best_time", 0.0)), survived)
	rec["best_kills"] = maxi(int(rec.get("best_kills", 0)), kill_count)
	rec["best_level"] = maxi(int(rec.get("best_level", 0)), lv)
	rec["best_boss_kills"] = maxi(int(rec.get("best_boss_kills", 0)), endless_boss_kills)
	endless_records[stage_id] = rec
	stats["endless_best"] = maxf(float(stats.get("endless_best", 0.0)), survived)


func record_daily_result(survived: float, lv: int, kill_count: int, victory: bool) -> bool:
	# 자정을 넘긴 전투와 이어하기는 시작한 날짜의 기록으로 정산한다.
	var key := daily_run_key()
	var rec: Dictionary = daily_records.get(key, {
		"best_time": 0.0, "best_kills": 0, "best_level": 0, "clears": 0,
		"stage": stage_id, "diff": difficulty_id,
	})
	rec["best_time"] = maxf(float(rec.get("best_time", 0.0)), survived)
	rec["best_kills"] = maxi(int(rec.get("best_kills", 0)), kill_count)
	rec["best_level"] = maxi(int(rec.get("best_level", 0)), lv)
	var clears := int(rec.get("clears", 0))
	var first_clear := victory and daily_reward_available(key)
	if first_clear and key > daily_clear_reward_date:
		daily_clear_reward_date = key
	if victory:
		rec["clears"] = clears + 1
		stats["daily_clears"] = int(stats.get("daily_clears", 0)) + 1
	rec["stage"] = stage_id
	rec["diff"] = difficulty_id
	daily_records[key] = rec
	return first_clear


func _weekly_clock() -> int:
	# 유닉스 기준일은 목요일이다. 기존 저장 키와 같은 월요일 00:00 UTC 경계를 사용한다.
	return floori(Time.get_unix_time_from_system()) + 3 * 86400


func current_week_key() -> String:
	return "W%05d" % floori(float(_weekly_clock()) / WEEK_SECONDS)


func weekly_seconds_left() -> int:
	return WEEK_SECONDS - posmod(_weekly_clock(), WEEK_SECONDS)


func ensure_week(key: String = "") -> void:
	if key.is_empty():
		key = current_week_key()
	if weekly_key == key and not weekly_records.is_empty():
		return
	weekly_key = key
	weekly_records = {
		"campaign": {
			"best_time": 0.0, "best_kills": 0, "best_level": 0,
			"stage": "", "diff": "", "victories": 0,
		},
		"endless": {"best_time": 0.0, "best_kills": 0, "best_level": 0, "stage": ""},
		"daily": {"best_time": 0.0, "best_kills": 0, "clears": 0},
		"runs": 0, "kills": 0,
	}


func record_weekly_campaign(stage: String, diff: String, survived: float,
		lv: int, kill_count: int, victory: bool, result_week: String = "") -> void:
	ensure_week(result_week)
	var rec: Dictionary = weekly_records["campaign"]
	if survived > float(rec.get("best_time", 0.0)) \
			or (is_equal_approx(survived, float(rec.get("best_time", 0.0))) \
			and kill_count > int(rec.get("best_kills", 0))):
		rec["best_time"] = survived
		rec["best_kills"] = kill_count
		rec["best_level"] = lv
		rec["stage"] = stage
		rec["diff"] = diff
	if victory:
		rec["victories"] = int(rec.get("victories", 0)) + 1
	weekly_records["campaign"] = rec
	weekly_records["runs"] = int(weekly_records.get("runs", 0)) + 1
	weekly_records["kills"] = int(weekly_records.get("kills", 0)) + kill_count


func record_weekly_endless(stage: String, survived: float, lv: int, kill_count: int, result_week: String = "") -> void:
	ensure_week(result_week)
	var rec: Dictionary = weekly_records["endless"]
	if survived > float(rec.get("best_time", 0.0)) \
			or (is_equal_approx(survived, float(rec.get("best_time", 0.0))) \
			and kill_count > int(rec.get("best_kills", 0))):
		rec["best_time"] = survived
		rec["best_kills"] = kill_count
		rec["best_level"] = lv
		rec["stage"] = stage
	weekly_records["endless"] = rec
	weekly_records["runs"] = int(weekly_records.get("runs", 0)) + 1
	weekly_records["kills"] = int(weekly_records.get("kills", 0)) + kill_count


func record_weekly_daily(survived: float, kill_count: int, victory: bool, result_week: String = "") -> void:
	ensure_week(result_week)
	var rec: Dictionary = weekly_records["daily"]
	rec["best_time"] = maxf(float(rec.get("best_time", 0.0)), survived)
	rec["best_kills"] = maxi(int(rec.get("best_kills", 0)), kill_count)
	if victory:
		rec["clears"] = int(rec.get("clears", 0)) + 1
	weekly_records["daily"] = rec
	weekly_records["runs"] = int(weekly_records.get("runs", 0)) + 1
	weekly_records["kills"] = int(weekly_records.get("kills", 0)) + kill_count


func weekly_lines() -> Array:
	ensure_week()
	var lines: Array = []
	var campaign: Dictionary = weekly_records.get("campaign", {})
	if float(campaign.get("best_time", 0.0)) > 0.0:
		var stage := GameData.stage(String(campaign.get("stage", "forest")))
		var diff := GameData.difficulty(String(campaign.get("diff", "normal")))
		lines.append("전선 %s  %s · %s · %s · Lv.%d · %d킬 · %d승" % [
			stage["stage_label"], stage["short"], diff["name"],
			GameData.format_time(float(campaign["best_time"])),
			int(campaign.get("best_level", 0)),
			int(campaign.get("best_kills", 0)), int(campaign.get("victories", 0)),
		])
	else:
		lines.append("전선  ·  이번 주 첫 도전을 기다리고 있어요.")
	var endless: Dictionary = weekly_records.get("endless", {})
	if float(endless.get("best_time", 0.0)) > 0.0:
		var arena := GameData.stage(String(endless.get("stage", "forest")))
		lines.append("무한  %s · %s · Lv.%d · %d킬" % [
			arena["short"],
			GameData.format_time(float(endless["best_time"])),
			int(endless.get("best_level", 0)),
			int(endless.get("best_kills", 0)),
		])
	else:
		lines.append("무한  ·  아직 생존 기록이 없습니다.")
	var daily: Dictionary = weekly_records.get("daily", {})
	if int(daily.get("clears", 0)) > 0 or float(daily.get("best_time", 0.0)) > 0.0:
		lines.append("일일  %d회 클리어 · 최장 %s · 최다 %d킬" % [
			int(daily.get("clears", 0)),
			GameData.format_time(float(daily.get("best_time", 0.0))),
			int(daily.get("best_kills", 0)),
		])
	else:
		lines.append("일일  ·  아직 도전 기록이 없습니다.")
	lines.append("주간  %d회 도전 · %d킬" % [
		int(weekly_records.get("runs", 0)), int(weekly_records.get("kills", 0)),
	])
	return lines


func record_stage_result(stage: String, diff: String, victory: bool,
		boss_killed: bool, survived: float, lv: int, kill_count: int) -> void:
	var key := "%s:%s" % [stage, diff]
	var rec: Dictionary = stage_records.get(key, {
		"clears": 0, "boss": false, "best_kills": 0, "best_level": 0, "best_time": 0.0,
	})
	if victory:
		rec["clears"] = int(rec["clears"]) + 1
		rec["best_kills"] = maxi(int(rec["best_kills"]), kill_count)
		rec["best_level"] = maxi(int(rec["best_level"]), lv)
		if boss_killed:
			rec["boss"] = true
		var best := float(rec.get("best_time", 0.0))
		if best <= 0.0 or survived < best:
			rec["best_time"] = survived
	stage_records[key] = rec


func get_stage_record(stage: String, diff: String) -> Dictionary:
	return stage_records.get("%s:%s" % [stage, diff], {})


func stage_record_text(stage: String, diff: String) -> String:
	var rec := get_stage_record(stage, diff)
	if rec.is_empty() or int(rec.get("clears", 0)) <= 0:
		return "미클리어"
	var parts := ["클리어 ×%d" % int(rec["clears"])]
	if bool(rec.get("boss", false)):
		parts.append("보스")
	parts.append("Lv.%d" % int(rec.get("best_level", 0)))
	return " · ".join(parts)


func has_cleared(stage: String) -> bool:
	if GameData.STAGES.has(stage):
		# A chapter is considered cleared when its tenth / chapter-boss stage is
		# cleared, while old saves stored the chapter id directly.
		for diff in GameData.DIFFICULTY_ORDER:
			var legacy := get_stage_record(stage, diff)
			if int(legacy.get("clears", 0)) > 0:
				return true
		return has_cleared(GameData.campaign_stage_id(stage, GameData.CHAPTER_STAGE_COUNT))
	if GameData.stage_number(stage) == GameData.CHAPTER_STAGE_COUNT:
		var chapter := GameData.chapter_of(stage)
		for diff in GameData.DIFFICULTY_ORDER:
			var legacy := get_stage_record(chapter, diff)
			if int(legacy.get("clears", 0)) > 0:
				return true
	for diff in GameData.DIFFICULTY_ORDER:
		var rec := get_stage_record(stage, diff)
		if int(rec.get("clears", 0)) > 0:
			return true
	return false


func is_stage_unlocked(stage: String) -> bool:
	if GameData.STAGES.has(stage):
		return is_stage_unlocked(GameData.campaign_stage_id(stage, 1))
	var order := GameData.campaign_order()
	var idx := order.find(stage)
	if idx < 0:
		return false
	if idx == 0:
		return true
	return has_cleared(String(order[idx - 1]))


func first_unlocked_stage() -> String:
	var order := GameData.campaign_order()
	for id in order:
		if not is_stage_unlocked(String(id)):
			var idx := maxi(0, order.find(id) - 1)
			return String(order[idx])
	return String(order[order.size() - 1])


func chapter_boss_claimed(chapter: String) -> bool:
	return bool(chapter_rewards.get(chapter, false))


func chapter_reward_hint(chapter: String) -> String:
	var reward := GameData.reward_text(GameData.chapter_boss_data(chapter).get("reward", {}))
	if chapter_boss_claimed(chapter):
		return "첫 격파 보상 획득 완료  ·  " + reward
	return "첫 격파  ·  영구 %s  ·  다이아 +%d" % [reward, CHAPTER_BOSS_DIAMONDS]


func chapter_bonuses() -> Dictionary:
	var out := {}
	for chapter in chapter_rewards:
		if not bool(chapter_rewards[chapter]):
			continue
		var reward: Dictionary = (GameData.chapter_boss_data(String(chapter)).get("reward", {}) as Dictionary)
		for key in reward:
			out[key] = float(out.get(key, 0.0)) + float(reward[key])
	return out


func current_chapter() -> String:
	return GameData.chapter_of(stage_id)


func is_chapter_boss_stage() -> bool:
	return mode == "campaign" and GameData.stage_number(stage_id) == GameData.CHAPTER_STAGE_COUNT


func go_title() -> bool:
	return _leave_run_for(TITLE_SCENE)


func go_stage_select() -> bool:
	return _leave_run_for(STAGE_SELECT_SCENE)


func _leave_run_for(scene: String) -> bool:
	# 장면 교체가 승인된 뒤에만 포기한 전투의 이어하기 기록을 삭제한다.
	if get_tree().change_scene_to_file(scene) != OK:
		return false
	if running:
		clear_run_checkpoint()
	running = false
	get_tree().paused = false
	return true


func restart() -> void:
	retry_stage()


func record_text() -> String:
	if float(record["best_time"]) <= 0.0:
		return "아직 기록이 없습니다 · 첫 전선을 지켜내세요"
	var line := "최고 생존 %s · Lv.%d · %d 킬" % [
		GameData.format_time(float(record["best_time"])),
		int(record["best_level"]),
		int(record["best_kills"]),
	]
	if bool(record["victory"]):
		line = "전선 방어 성공 · " + line
	return line


func save_settings() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("record", "profile_version", PROFILE_VERSION)
	if not profile_notice.is_empty():
		cfg.set_value("record", "recovery_pending", true)
	cfg.set_value("record", "settlement_serial", _settlement_serial)
	cfg.set_value("record", "best_time", record["best_time"])
	cfg.set_value("record", "best_level", record["best_level"])
	cfg.set_value("record", "best_kills", record["best_kills"])
	cfg.set_value("record", "victory", record["victory"])
	cfg.set_value("settings", "selected_stage", selected_stage)
	cfg.set_value("settings", "selected_difficulty", selected_difficulty)
	cfg.set_value("records", "stages", stage_records)
	cfg.set_value("records", "endless", endless_records)
	cfg.set_value("records", "daily", daily_records)
	cfg.set_value("progress", "stats", stats)
	cfg.set_value("progress", "journal", journal.snapshot())
	cfg.set_value("progress", "achievements", achievements)
	cfg.set_value("progress", "chapter_rewards", chapter_rewards)
	cfg.set_value("altar", "levels", altar_levels)
	cfg.set_value("weekly", "key", weekly_key)
	cfg.set_value("weekly", "records", weekly_records)
	cfg.set_value("companion", "selected", selected_companion)
	cfg.set_value("equipment", "inventory", inventory)
	cfg.set_value("equipment", "equipped", equipped)
	cfg.set_value("equipment", "loadouts", loadouts)
	cfg.set_value("equipment", "friend_gear", _friend_gear)
	cfg.set_value("equipment", "shards", shards)
	cfg.set_value("gacha", "diamonds", diamonds)
	cfg.set_value("gacha", "pity", gacha_pity)
	cfg.set_value("gacha", "count", gacha_count)
	cfg.set_value("gacha", "history", gacha_history)
	cfg.set_value("gacha", "free_date", gacha_free_date)
	cfg.set_value("gacha", "login_date", gacha_login_date)
	cfg.set_value("gacha", "login_streak", gacha_login_streak)
	cfg.set_value("gacha", "daily_clear_date", daily_clear_reward_date)
	cfg.set_value("gacha", "weekly_boss_key", weekly_boss_reward_key)
	cfg.set_value("equipment", "next_uid", next_item_uid)
	cfg.set_value("equipment", "initialized", equipment_initialized)
	cfg.set_value("equipment", "last_rewards", last_rewards)
	cfg.set_value("character", "selected", selected_character)
	cfg.set_value("character", "starting_evolution_goal", starting_evolution_goal)
	cfg.set_value("character", "starting_goals", _starting_goals)
	cfg.set_value("complete", "settlement_serial", _settlement_serial)
	if not _write_config(cfg, SAVE_PATH):
		return false
	settings_saved.emit()
	return true


func finish_profile_recovery() -> bool:
	# 클라우드 응답을 기다리는 사이 전투가 시작돼도 미정산 상태를 저장하지 않는다.
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK or not usable_profile(cfg):
		return false
	if cfg.has_section_key("record", "recovery_pending"):
		cfg.erase_section_key("record", "recovery_pending")
		if not _write_config(cfg, SAVE_PATH):
			return false
	profile_notice = ""
	return true


func save_record() -> void:
	save_settings()


func load_record() -> void:
	var cfg := ConfigFile.new()
	profile_notice = ""
	if cfg.load(SAVE_PATH) != OK or not usable_profile(cfg):
		cfg.clear()
		if cfg.load(SAVE_PATH + ".bak") != OK or not usable_profile(cfg):
			if FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_PATH + ".bak"):
				profile_notice = "기기 기록 읽기 실패 · 설정의 계정 기록을 확인하세요"
			return
		profile_notice = "기기 백업을 불러왔습니다 · 최근 진행 일부가 다를 수 있습니다"
	elif cfg.get_value("record", "recovery_pending", false) == true:
		profile_notice = "기록 복구 후 자동 업로드 보류 · 설정의 계정 기록을 확인하세요"
	_settlement_serial = maxi(0, int(cfg.get_value("record", "settlement_serial", 0)))
	record["best_time"] = float(cfg.get_value("record", "best_time", 0.0))
	record["best_level"] = int(cfg.get_value("record", "best_level", 0))
	record["best_kills"] = int(cfg.get_value("record", "best_kills", 0))
	record["victory"] = bool(cfg.get_value("record", "victory", false))
	selected_stage = String(cfg.get_value("settings", "selected_stage", "forest_01"))
	selected_difficulty = String(cfg.get_value("settings", "selected_difficulty", "normal"))
	if not GameData.is_valid_stage(selected_stage):
		selected_stage = "forest_01"
	if not GameData.DIFFICULTIES.has(selected_difficulty):
		selected_difficulty = "normal"
	stage_id = selected_stage
	difficulty_id = selected_difficulty
	var rec = cfg.get_value("records", "stages", {})
	if rec is Dictionary:
		stage_records = rec
	# Old saves stored one record per front. Expand a cleared front into its
	# ten chapter stages so the new chapter progress remains complete.
	for chapter in GameData.STAGE_ORDER:
		for diff in GameData.DIFFICULTY_ORDER:
			var legacy = stage_records.get("%s:%s" % [chapter, diff], {})
			if not (legacy is Dictionary) or int(legacy.get("clears", 0)) <= 0:
				continue
			for number in range(1, GameData.CHAPTER_STAGE_COUNT + 1):
				var key := "%s:%s" % [GameData.campaign_stage_id(String(chapter), number), diff]
				if not stage_records.has(key):
					stage_records[key] = (legacy as Dictionary).duplicate(true)
	if GameData.STAGES.has(selected_stage):
		var chapter := selected_stage
		var legacy_clear := false
		for diff in GameData.DIFFICULTY_ORDER:
			var entry = stage_records.get("%s:%s" % [chapter, diff], {})
			if entry is Dictionary and int(entry.get("clears", 0)) > 0:
				legacy_clear = true
				break
		selected_stage = GameData.campaign_stage_id(chapter, GameData.CHAPTER_STAGE_COUNT if legacy_clear else 1)
		stage_id = selected_stage
	var endless = cfg.get_value("records", "endless", {})
	if endless is Dictionary:
		endless_records = endless
	var daily = cfg.get_value("records", "daily", {})
	if daily is Dictionary:
		daily_records = daily
	# 예전 계정에 없는 통계는 현재 기기의 업적 조건으로 이어받지 않는다.
	stats = INITIAL_STATS.duplicate()
	journal.restore(cfg.get_value("progress", "journal", {}))
	var loaded_stats = cfg.get_value("progress", "stats", {})
	if loaded_stats is Dictionary:
		for key in loaded_stats:
			stats[key] = loaded_stats[key]
	var loaded_ach = cfg.get_value("progress", "achievements", {})
	if loaded_ach is Dictionary:
		achievements = loaded_ach
	var loaded_chapter_rewards = cfg.get_value("progress", "chapter_rewards", {})
	if loaded_chapter_rewards is Dictionary:
		chapter_rewards = loaded_chapter_rewards
	var loaded_altar = cfg.get_value("altar", "levels", {})
	if loaded_altar is Dictionary:
		altar_levels = loaded_altar
	var loaded_weekly_key := String(cfg.get_value("weekly", "key", ""))
	var loaded_weekly = cfg.get_value("weekly", "records", {})
	if loaded_weekly is Dictionary:
		weekly_key = loaded_weekly_key
		weekly_records = loaded_weekly
	ensure_week()
	var loaded_companion := String(cfg.get_value("companion", "selected", "star"))
	if loaded_companion in CompanionData.ids() and companion_unlocked(loaded_companion):
		selected_companion = loaded_companion
	else:
		selected_companion = "star"
	var inv = cfg.get_value("equipment", "inventory", [])
	if inv is Array:
		inventory = inv
	var eq = cfg.get_value("equipment", "equipped", {})
	if eq is Dictionary:
		equipped = eq
	var loaded_loadouts = cfg.get_value("equipment", "loadouts", [])
	var remembered = cfg.get_value("equipment", "friend_gear", {})
	_friend_gear = {}
	if remembered is Dictionary:
		for id in CharacterData.ORDER:
			if not remembered.get(id) is Dictionary:
				continue
			var slots := {}
			for slot in EquipmentData.SLOT_ORDER:
				var uid = remembered[id].get(slot)
				if uid is String and not uid.is_empty():
					slots[slot] = uid
			if not slots.is_empty() or remembered[id].is_empty():
				_friend_gear[id] = slots
	if loaded_loadouts is Array:
		loadouts = loaded_loadouts
	while loadouts.size() < 3:
		loadouts.append({})
	shards = int(cfg.get_value("equipment", "shards", 0))
	diamonds = maxi(0, int(cfg.get_value("gacha", "diamonds", 1000)))
	gacha_pity = maxi(0, int(cfg.get_value("gacha", "pity", 0)))
	gacha_count = maxi(0, int(cfg.get_value("gacha", "count", 0)))
	var loaded_history = cfg.get_value("gacha", "history", [])
	if loaded_history is Array:
		gacha_history = loaded_history
	gacha_free_date = String(cfg.get_value("gacha", "free_date", ""))
	gacha_login_date = String(cfg.get_value("gacha", "login_date", ""))
	gacha_login_streak = maxi(0, int(cfg.get_value("gacha", "login_streak", 0)))
	daily_clear_reward_date = String(cfg.get_value("gacha", "daily_clear_date", ""))
	weekly_boss_reward_key = String(cfg.get_value("gacha", "weekly_boss_key", ""))
	next_item_uid = int(cfg.get_value("equipment", "next_uid", 1))
	equipment_initialized = bool(cfg.get_value("equipment", "initialized", false))
	var rewards = cfg.get_value("equipment", "last_rewards", {})
	if rewards is Dictionary:
		last_rewards = rewards
	var cid := String(cfg.get_value("character", "selected", "dal"))
	if CharacterData.CHARACTERS.has(cid):
		selected_character = cid
	else:
		selected_character = "dal"
	_starting_goals.clear()
	if cfg.has_section_key("character", "starting_goals"):
		var saved_goals = cfg.get_value("character", "starting_goals")
		if saved_goals is Dictionary:
			for friend_id in CharacterData.ORDER:
				var saved_goal = saved_goals.get(friend_id, "")
				if saved_goal is String and GameData.EVOLUTIONS.has(saved_goal):
					_starting_goals[friend_id] = saved_goal
	else:
		# 이전 공통 목표는 마지막으로 출전 설정한 달곰에게만 이어 준다.
		starting_evolution_goal = String(cfg.get_value("character", "starting_evolution_goal", ""))
	_friend_gear.erase(selected_character)
	for item in inventory:
		stats["max_enhance"] = maxi(int(stats.get("max_enhance", 0)), int(item.get("level", 1)))
	stats["max_level"] = maxi(int(stats.get("max_level", 1)), int(record["best_level"]))
	_note_legendary_gear()
	_check_achievements(false)
