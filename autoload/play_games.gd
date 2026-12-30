extends Node

## Android-only Google Play Games Services bridge.
##
## The native plugin is optional: on desktop, in the editor, or when Google
## Play Games is unavailable the game stays in guest mode and every call is a
## safe no-op. Local achievements and leaderboard scores are queued until a
## player signs in.

signal status_changed
signal sign_in_changed(signed_in: bool, player_name: String)
signal cloud_saved(ok: bool, message: String)
signal cloud_loaded(ok: bool, message: String)
signal achievements_synced(count: int)
signal leaderboard_submitted(key: String, ok: bool)

const PENDING_PATH := "user://dalbear_play_games_pending.cfg"
const UPLOAD_HOLD := "user://dalbear_cloud_upload.hold"
const LOCAL_SAVE_PATH := "user://dalbear_save.cfg"
const RUN_SAVE_PATH := "user://dalbear_run.cfg"
const CLOUD_BUNDLE_VERSION := 1
const CLOUD_AUTOSAVE_DELAY := 30.0
const CLOUD_AUTOSAVE_MIN_INTERVAL := 180.0

var available := false
var signed_in := false
var player_name := ""
var player_id := ""
var _checking_player := false
var _account_timeout: Timer
var _last_profile_key := ""
var _upload_profile_key := ""
var _cloud_request_player := ""
var last_error := ""
var _pending_profiles := {}
var _in_flight := {}
var _sign_in: PlayGamesSignInClient
var _players: PlayGamesPlayersClient
var _achievements: PlayGamesAchievementsClient
var _leaderboards: PlayGamesLeaderboardsClient
var _snapshots: PlayGamesSnapshotsClient
var _cloud_save_pending := false
var _cloud_load_pending := false
var _cloud_timeout: Timer
var _restore_preview := Callable()
var _restore_data := {}
var _local_changed_during_load := false
var _cloud_dirty := false
var _upload_held := false
var _cloud_save_automatic := false
var _last_cloud_save_msec := 0
var _cloud_autosave_timer: Timer
var _returned_from_play_games := false
var _startup_auth_check := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_pending()
	_upload_held = FileAccess.file_exists(UPLOAD_HOLD)
	if not Engine.has_singleton("GodotPlayGameServices"):
		available = false
		status_changed.emit()
		return
	if GodotPlayGameServices.initialize() != GodotPlayGameServices.PlayGamesPluginError.OK:
		available = false
		last_error = "Google Play Games 플러그인을 초기화하지 못했습니다."
		status_changed.emit()
		return
	available = true
	_create_clients()
	# 로비에서 새 전투가 시작되기 전에 백업 복원이나 손상으로 인한 덮어쓰기를 막는다.
	if not _upload_held and not Game.read_upload_checkpoint(ConfigFile.new()).is_empty():
		_hold_uploads()
	Game.achievement_unlocked.connect(_on_local_achievement)
	Game.settlement_saved.connect(_on_settlement_saved)
	Game.settings_saved.connect(_on_local_save)
	Game.run_checkpoint_saved.connect(_on_local_save)
	status_changed.emit()


func _create_clients() -> void:
	_sign_in = PlayGamesSignInClient.new()
	add_child(_sign_in)
	_sign_in.user_authenticated.connect(_on_authenticated)

	_players = PlayGamesPlayersClient.new()
	add_child(_players)
	_players.current_player_loaded.connect(_on_current_player_loaded)

	_achievements = PlayGamesAchievementsClient.new()
	add_child(_achievements)
	_achievements.achievement_unlocked.connect(_on_achievement_unlocked)

	_leaderboards = PlayGamesLeaderboardsClient.new()
	add_child(_leaderboards)
	_leaderboards.score_submitted.connect(_on_score_submitted)

	_snapshots = PlayGamesSnapshotsClient.new()
	add_child(_snapshots)
	_snapshots.game_saved.connect(_on_cloud_saved)
	_snapshots.game_loaded.connect(_on_cloud_loaded)
	_snapshots.conflict_emitted.connect(_on_cloud_conflict)

	_cloud_autosave_timer = Timer.new()
	_cloud_autosave_timer.one_shot = true
	_cloud_autosave_timer.wait_time = CLOUD_AUTOSAVE_DELAY
	_cloud_autosave_timer.timeout.connect(_on_cloud_autosave_timeout)
	add_child(_cloud_autosave_timer)
	_cloud_timeout = Timer.new()
	_cloud_timeout.one_shot = true
	_cloud_timeout.ignore_time_scale = true
	_cloud_timeout.timeout.connect(_on_cloud_timeout)
	add_child(_cloud_timeout)
	_account_timeout = Timer.new()
	_account_timeout.one_shot = true
	_account_timeout.ignore_time_scale = true
	_account_timeout.timeout.connect(_account_check_failed)
	add_child(_account_timeout)
	call_deferred("_check_startup_auth")


func _check_startup_auth() -> void:
	refresh_account()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_returned_from_play_games = false
		refresh_account()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		# 전투 중에는 마지막 로컬 저장이 끝난 뒤 전투 화면에서 요청한다.
		if not Game.running:
			flush_cloud_if_dirty()


func flush_cloud_if_dirty() -> void:
	if signed_in and _cloud_dirty:
		save_cloud(true)


func refresh_account() -> void:
	if available and _sign_in != null and not _checking_player:
		_checking_player = true
		_account_timeout.start(20.0)
		status_changed.emit()
		_sign_in.is_authenticated()


func is_available() -> bool:
	return available


func is_signed_in() -> bool:
	return signed_in and not _checking_player and not player_id.is_empty()


func status_text() -> String:
	if not available:
		return "Google Play Games · Android에서만 사용 가능"
	if _checking_player:
		return "Google Play Games · 계정 확인 중"
	if not signed_in:
		return "Google Play Games · 로그인 실패" if not last_error.is_empty() else "Google Play Games · 로그인 필요"
	if player_name.is_empty():
		return "Google Play Games · 로그인됨"
	return "Google Play Games · %s" % player_name


func sign_in() -> void:
	if not available or _sign_in == null:
		last_error = "Google Play Games를 사용할 수 없는 환경입니다."
		status_changed.emit()
		return
	last_error = ""
	if not _checking_player:
		_checking_player = true
		_account_timeout.start(20.0)
		status_changed.emit()
		_sign_in.sign_in()


## Play Games Services v2 always uses the profile selected in the Play Games
## app. The SDK deliberately has no account-picker API. Open the Play Games app
## so the player can switch the profile, then relaunch DALBEAR.
func open_play_games_app() -> bool:
	if OS.get_name() != "Android":
		return false
	_returned_from_play_games = true
	var runtime = Engine.get_singleton("AndroidRuntime")
	if runtime == null:
		OS.shell_open("https://play.google.com/games")
		return true
	var activity = runtime.getActivity()
	if activity == null:
		OS.shell_open("https://play.google.com/games")
		return true
	var package_manager = activity.getPackageManager()
	if package_manager == null:
		OS.shell_open("https://play.google.com/games")
		return true
	var launch = package_manager.getLaunchIntentForPackage("com.google.android.play.games")
	if launch == null:
		OS.shell_open("https://play.google.com/store/apps/details?id=com.google.android.play.games")
		return true
	activity.startActivity(launch)
	var exception = JavaClassWrapper.get_exception()
	if exception != null:
		push_warning("Could not open Play Games app: %s" % exception)
		OS.shell_open("https://play.google.com/games")
	return true


func _score_period(key: String) -> String:
	match key:
		"daily_time": return Game.daily_key()
		"weekly_time": return Game.current_week_key()
	return ""


func _queue_record(key: String, value: int, period := "") -> void:
	var records: Dictionary = _pending_profiles.get(_last_profile_key, {})
	var previous: Dictionary = records.get(key, {})
	if previous.get("period") == period and int(previous.get("value", -1)) >= value:
		return
	records[key] = {"value": value, "period": period}
	_pending_profiles[_last_profile_key] = records


func sync_pending() -> String:
	if not is_signed_in():
		_save_pending()
		return "로그인 후 전송할 수 있습니다."
	var records: Dictionary = _pending_profiles.get(_last_profile_key, {})
	for key in records.keys():
		var entry: Dictionary = records[key]
		# 지난 일일·주간 점수를 새 기간의 순위에 올리지 않는다.
		if entry.get("period") != _score_period(key):
			records.erase(key)
	# 전송 직후 앱이 종료돼도 성공 확인 전까지 기록을 보존한다.
	if not _save_pending():
		return "기기에 대기 기록을 저장하지 못했습니다. 저장 공간을 확인해 주세요."
	if records.is_empty():
		return "전송할 업적이나 순위 기록이 없습니다."
	var waiting := 0
	for key in records.keys():
		var entry: Dictionary = records[key]
		var achievement := PlayGamesConfig.ACHIEVEMENT_IDS.has(key)
		var ids := PlayGamesConfig.ACHIEVEMENT_IDS if achievement else PlayGamesConfig.LEADERBOARD_IDS
		var play_id := String(ids.get(key, ""))
		if play_id.is_empty():
			waiting += 1
			continue
		if _in_flight.has(play_id):
			continue
		# 플러그인 응답에는 계정과 점수가 없으므로 같은 ID 요청을 겹치지 않는다.
		_in_flight[play_id] = {"owner": _last_profile_key, "key": key, "entry": entry}
		if achievement:
			_achievements.unlock_achievement(play_id)
		else:
			_leaderboards.submit_score(play_id, int(entry.value))
	if waiting > 0:
		return "아직 연결되지 않은 업적·순위 %d건은 기기에 보관합니다." % waiting
	return "업적과 순위 전송을 요청했습니다. 실패한 기록은 다음 로그인 때 재시도합니다."


func automatic_upload_held() -> bool:
	# 새 기기에서 출석이나 첫 전투만으로 기존 계정 기록이 교체되지 않게 한다.
	return _upload_held or not Game.profile_notice.is_empty() or _upload_profile_key.is_empty() or _upload_profile_key != _last_profile_key


func _hold_uploads() -> bool:
	# 비교 중 종료해도 다음 실행의 자동 저장이 확인하지 않은 계정 기록을 덮지 않게 한다.
	_upload_held = true
	if _cloud_autosave_timer != null:
		_cloud_autosave_timer.stop()
	status_changed.emit()
	return FileAccess.file_exists(UPLOAD_HOLD) or _write_file_bytes(UPLOAD_HOLD, PackedByteArray([1]))


func _release_uploads() -> bool:
	if not is_signed_in() or _cloud_request_player != player_id:
		return false
	if _upload_profile_key != _last_profile_key:
		var previous := _upload_profile_key
		_upload_profile_key = _last_profile_key
		if not _save_pending():
			_upload_profile_key = previous
			return false
	if FileAccess.file_exists(UPLOAD_HOLD) and DirAccess.remove_absolute(UPLOAD_HOLD) != OK:
		return false
	_upload_held = false
	status_changed.emit()
	return true


func cloud_request_status() -> String:
	if not _cloud_save_pending and not _cloud_load_pending:
		return ""
	if _cloud_timeout.is_stopped():
		return "응답 지연 · 계속되면 게임을 다시 열고 계정 기록을 비교하세요."
	return "클라우드 저장 중…" if _cloud_save_pending else "클라우드 기록을 가져오는 중…"


func _on_cloud_timeout() -> void:
	# 플러그인 응답에 요청 번호가 없어 이전 응답이 도착할 때까지 중복 요청을 막는다.
	if _cloud_load_pending:
		cancel_cloud_restore()
		cloud_loaded.emit(false, "비교를 중단했습니다. 기기 기록은 그대로 유지됩니다.")
	elif _cloud_save_pending:
		if _cloud_request_player.is_empty():
			status_changed.emit()
			return
		_cloud_request_player = ""
		var held := _hold_uploads()
		cloud_saved.emit(false, "저장 결과를 확인하지 못해 자동 업로드를 보류했습니다." if held else
			"저장 결과를 확인하지 못했습니다. 이번 실행에서만 자동 업로드를 보류합니다.")
	status_changed.emit()


func prepare_manual_upload() -> Dictionary:
	if not is_signed_in() or Game.settlement_pending:
		return {}
	Game.finish_autosave()
	var run := ConfigFile.new()
	var notice := Game.read_upload_checkpoint(run)
	var data := _make_cloud_payload(run)
	if data.is_empty():
		return {}
	# 실제 복원할 수 있는 묶음의 내용만 확인창에 보여 준다.
	var preview := _decode_cloud(data)
	if preview.is_empty():
		return {}
	preview["player_id"] = player_id
	preview["run_notice"] = notice
	preview["payload"] = data
	return preview


func save_cloud(automatic: bool = false, preview: Dictionary = {}) -> void:
	if not is_signed_in():
		if not automatic:
			cloud_saved.emit(false, "로그인 계정 확인 후 다시 저장해 주세요.")
		return
	if automatic and automatic_upload_held():
		return
	if not automatic and preview.get("player_id", "") != player_id:
		cloud_saved.emit(false, "저장할 계정을 다시 확인해 주세요. 클라우드에 전송하지 않았습니다.")
		return
	if Game.settlement_pending:
		if not automatic:
			cloud_saved.emit(false, "전투 결과를 먼저 기기에 저장해 주세요.")
		return
	if _cloud_load_pending or _cloud_save_pending or not _restore_data.is_empty():
		if not automatic:
			cloud_saved.emit(false, "클라우드 작업이 진행 중입니다.")
		return
	_cloud_save_automatic = automatic
	if not signed_in or _snapshots == null:
		_cloud_save_automatic = false
		cloud_saved.emit(false, "Google Play Games 로그인이 필요합니다.")
		return
	Game.finish_autosave()
	var run := ConfigFile.new()
	var notice := Game.read_upload_checkpoint(run)
	if automatic and not notice.is_empty():
		_cloud_save_automatic = false
		var held := _hold_uploads()
		cloud_saved.emit(false, notice + (" 자동 업로드를 보류했습니다." if held else " 이번 실행에서 자동 업로드를 보류합니다."))
		return
	var data := _make_cloud_payload(run)
	if data.is_empty():
		_cloud_save_automatic = false
		cloud_saved.emit(false, "로컬 세이브 파일을 읽지 못했습니다.")
		return
	if not automatic and (data != preview.get("payload") or notice != preview.get("run_notice")):
		cloud_saved.emit(false, "확인 중 기기 기록이 바뀌어 전송하지 않았습니다. 저장 내용을 다시 확인해 주세요.")
		return
	_cloud_dirty = false
	_cloud_request_player = player_id
	_cloud_save_pending = true
	_cloud_timeout.start(30.0)
	status_changed.emit()
	_snapshots.save_game(
		PlayGamesConfig.CLOUD_SAVE_NAME,
		"DALBEAR: Earth Defense save",
		data,
		int(Game.time * 1000.0),
		int(Game.level),
	)


func _make_cloud_payload(run: ConfigFile = null) -> PackedByteArray:
	var save := ConfigFile.new()
	# 업로드 시점에 원본이 손상되면 예전 백업으로 계정 기록을 덮지 않는다.
	if save.load(LOCAL_SAVE_PATH) != OK or not Game.usable_profile(save):
		return PackedByteArray()
	# 복구 대기는 이 기기에서만 유지하고 계정 기록에는 넣지 않는다.
	if save.has_section_key("record", "recovery_pending"):
		save.erase_section_key("record", "recovery_pending")
	var serial = save.get_value("record", "settlement_serial", 0)
	if typeof(serial) != TYPE_INT or serial < 0:
		return PackedByteArray()
	var payload := {
		"format": "dalbear-cloud",
		"version": CLOUD_BUNDLE_VERSION,
		"save": Marshalls.utf8_to_base64(save.encode_to_text()),
	}
	if run == null:
		run = ConfigFile.new()
		if not Game.read_upload_checkpoint(run).is_empty():
			return PackedByteArray()
	if run.has_section("meta"):
		if run.get_value("meta", "settlement_serial", 0) != serial:
			return PackedByteArray()
		payload["run"] = Marshalls.utf8_to_base64(run.encode_to_text())
	return JSON.stringify(payload).to_utf8_buffer()


func _write_file_bytes(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(data)
	file.close()
	var saved := FileAccess.open(path, FileAccess.READ)
	return saved != null and saved.get_length() == data.size() and saved.get_buffer(data.size()) == data


func _backup_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var size := file.get_length()
	var data := file.get_buffer(size)
	return data.size() == size and _write_file_bytes(path + ".cloud_backup", data)


func _on_local_save() -> void:
	if not signed_in:
		return
	if _cloud_load_pending or not _restore_data.is_empty():
		_local_changed_during_load = true
	_cloud_dirty = true
	_schedule_cloud_autosave()


func _schedule_cloud_autosave() -> void:
	if automatic_upload_held() or _checking_player:
		return
	if not signed_in or not _cloud_dirty or _cloud_save_pending or _cloud_autosave_timer == null:
		return
	if not _cloud_autosave_timer.is_stopped():
		return
	var delay := CLOUD_AUTOSAVE_DELAY
	var elapsed := Time.get_ticks_msec() - _last_cloud_save_msec
	if _last_cloud_save_msec > 0 and elapsed < int(CLOUD_AUTOSAVE_MIN_INTERVAL * 1000.0):
		delay = maxf(CLOUD_AUTOSAVE_DELAY,
			(CLOUD_AUTOSAVE_MIN_INTERVAL * 1000.0 - float(elapsed)) / 1000.0)
	_cloud_autosave_timer.start(delay)


func _on_cloud_autosave_timeout() -> void:
	if Game.autosave_in_progress():
		_schedule_cloud_autosave()
		return
	flush_cloud_if_dirty()


func load_cloud(preview: Callable) -> void:
	if Game.settlement_pending:
		cloud_loaded.emit(false, "저장하지 못한 전투 결과가 있습니다. 먼저 다시 저장해 주세요.")
		return
	if not is_signed_in() or _snapshots == null:
		cloud_loaded.emit(false, "Google Play Games 로그인이 필요합니다.")
		return
	if Game.running:
		cloud_loaded.emit(false, "실행 중에는 클라우드 세이브를 불러올 수 없습니다.")
		return
	if _cloud_load_pending or _cloud_save_pending or not _restore_data.is_empty():
		cloud_loaded.emit(false, "클라우드 작업이 진행 중입니다.")
		return
	Game.finish_autosave()
	if not _hold_uploads():
		cloud_loaded.emit(false, "자동 업로드 보류 상태를 저장할 수 없어 비교를 중단했습니다. 기기 저장 공간을 확인해 주세요.")
		return
	_restore_preview = preview
	_cloud_request_player = player_id
	_local_changed_during_load = false
	_cloud_load_pending = true
	_cloud_timeout.start(30.0)
	status_changed.emit()
	_snapshots.load_game(PlayGamesConfig.CLOUD_SAVE_NAME)


func _on_authenticated(is_authenticated: bool) -> void:
	if is_authenticated:
		_checking_player = true
		_account_timeout.start(20.0)
		last_error = ""
		_players.load_current_player(true)
	else:
		_account_timeout.stop()
		_checking_player = false
		signed_in = false
		player_id = ""
		player_name = ""
		cancel_cloud_restore()
		if _startup_auth_check:
			last_error = ""
		else:
			last_error = "로그인에 실패했습니다. Play Console의 OAuth 자격 증명·앱 서명 SHA-1·테스터 등록을 확인하세요."
		_startup_auth_check = false
		if _cloud_autosave_timer != null:
			_cloud_autosave_timer.stop()
		sign_in_changed.emit(false, "")
		status_changed.emit()
	_startup_auth_check = false


func _account_check_failed() -> void:
	_checking_player = false
	signed_in = false
	player_id = ""
	player_name = ""
	cancel_cloud_restore()
	last_error = "계정을 확인하지 못했습니다. 로그인 상태를 다시 확인해 주세요."
	sign_in_changed.emit(false, "")
	status_changed.emit()


func _on_current_player_loaded(current: PlayGamesPlayer) -> void:
	if not _checking_player:
		return
	_account_timeout.stop()
	_checking_player = false
	if current == null or current.player_id.is_empty():
		_account_check_failed()
		return
	# 같은 계정의 앱 복귀는 아직 업로드하지 못한 기기 변경을 유지한다.
	var profile_key := current.player_id.sha256_text()
	var changed := not _last_profile_key.is_empty() and _last_profile_key != profile_key
	if changed:
		_cloud_request_player = ""
		_hold_uploads()
		_last_cloud_save_msec = 0
		cancel_cloud_restore()
	# 첫 로그인 전 획득한 기록만 최초 계정에 연결한다.
	if _last_profile_key.is_empty() and _pending_profiles.has(""):
		_pending_profiles[profile_key] = _pending_profiles[""]
		_pending_profiles.erase("")
	_last_profile_key = profile_key
	signed_in = true
	player_name = current.display_name
	player_id = current.player_id
	last_error = ""
	sync_pending()
	_schedule_cloud_autosave()
	status_changed.emit()
	sign_in_changed.emit(true, player_name)
	if changed:
		cloud_loaded.emit(false, "계정이 변경되었습니다. 자동 업로드를 보류했으니 새 계정의 기록을 비교해 주세요.")


func _on_local_achievement(id: String) -> void:
	_queue_record(id, 1)
	sync_pending()


func _on_achievement_unlocked(ok: bool, achievement_id: String) -> void:
	_finish_submission(ok, achievement_id, true)


func _on_score_submitted(ok: bool, leaderboard_id: String) -> void:
	_finish_submission(ok, leaderboard_id, false)


func _finish_submission(ok: bool, play_id: String, achievement: bool) -> void:
	if not _in_flight.has(play_id):
		return
	var request: Dictionary = _in_flight[play_id]
	_in_flight.erase(play_id)
	var records: Dictionary = _pending_profiles[request.owner]
	var unchanged: bool = records.get(request.key) == request.entry
	if ok and unchanged:
		records.erase(request.key)
		_save_pending()
	if request.owner == _last_profile_key:
		if achievement:
			achievements_synced.emit(1 if ok else 0)
		else:
			leaderboard_submitted.emit(request.key, ok)
	# 전송 중 더 좋은 기록이 생겼거나 계정이 바뀐 경우에만 후속 요청을 보낸다.
	if not unchanged or request.owner != _last_profile_key:
		sync_pending()


func _on_settlement_saved() -> void:
	if Game.mode == "endless":
		_queue_record("endless_time", int(Game.time * 1000.0))
		_queue_record("endless_kills", Game.kills)
	elif Game.mode == "daily":
		if Game.daily_run_key() == Game.daily_key():
			_queue_record("daily_time", int(Game.time * 1000.0), Game.daily_run_key())
	else:
		_queue_record("weekly_time", int(Game.time * 1000.0), Game.current_week_key())
	sync_pending()
	save_cloud(true)


func _on_cloud_saved(ok: bool, _name: String, _description: String) -> void:
	if not _cloud_save_pending:
		return
	_cloud_save_pending = false
	_cloud_timeout.stop()
	status_changed.emit()
	if not is_signed_in() or _cloud_request_player != player_id:
		_cloud_save_automatic = false
		_cloud_dirty = true
		_schedule_cloud_autosave()
		return
	_last_cloud_save_msec = Time.get_ticks_msec()
	if not ok:
		_cloud_dirty = true
	var automatic := _cloud_save_automatic
	_cloud_save_automatic = false
	if ok and not automatic and not Game.profile_notice.is_empty():
		if not Game.finish_profile_recovery():
			cloud_saved.emit(true, "계정 저장 완료 · 기기 저장 실패로 자동 업로드는 계속 보류합니다.")
			return
	if ok and not automatic and not _release_uploads():
		cloud_saved.emit(true, "계정 저장 완료 · 기기에서 자동 업로드 보류를 해제하지 못했습니다.")
		return
	cloud_saved.emit(ok, "자동으로 클라우드에 저장했습니다." if automatic and ok else
		("클라우드에 저장했습니다." if ok else "클라우드 저장에 실패했습니다."))
	if _cloud_dirty:
		_schedule_cloud_autosave()


func _on_cloud_conflict(conflict: PlayGamesSnapshotConflict) -> void:
	if not _cloud_load_pending and not _cloud_save_pending:
		return
	_cloud_save_pending = false
	_cloud_save_automatic = false
	if not _cloud_load_pending:
		_cloud_timeout.stop()
		if _cloud_request_player.is_empty():
			status_changed.emit()
			return
		# 저장 충돌을 불러오기 요청으로 바꾸면 기기의 새 진행이 사라진다.
		var held := _hold_uploads()
		cloud_saved.emit(false, "저장 충돌로 자동 업로드를 보류했습니다. 계정 탭에서 기록을 비교해 주세요." if held else
			"저장 충돌로 이번 실행에서만 업로드를 보류했습니다. 기기 저장 공간을 확인해 주세요.")
		return
	var snapshot := conflict.server_snapshot
	if snapshot == null:
		snapshot = conflict.conflicting_snapshot
	_on_cloud_loaded(snapshot)


func _decode_cloud(content: PackedByteArray) -> Dictionary:
	var text := content.get_string_from_utf8()
	var save := ConfigFile.new()
	if text.strip_edges().begins_with("[record]"):
		if save.parse(text) == OK and Game.usable_profile(save):
			return {"save": save}
		return {}
	var bundle = JSON.parse_string(text)
	if not bundle is Dictionary or bundle.get("format") != "dalbear-cloud":
		return {}
	if not typeof(bundle.get("version")) in [TYPE_INT, TYPE_FLOAT] or bundle.version != CLOUD_BUNDLE_VERSION:
		return {}
	if not bundle.get("save") is String or save.parse(Marshalls.base64_to_utf8(bundle.save)) != OK:
		return {}
	if not Game.usable_profile(save) or not save.has_section_key("record", "best_level") or not save.has_section_key("record", "best_kills"):
		return {}
	var serial = save.get_value("record", "settlement_serial", 0)
	var run := ConfigFile.new()
	if bundle.has("run"):
		if not bundle.run is String or run.parse(Marshalls.base64_to_utf8(bundle.run)) != OK:
			return {}
		if Game.decode_checkpoint_for_profile(run, serial).is_empty():
			return {}
	return {"save": save, "run": run}


func _restore_allowed() -> bool:
	if not is_signed_in() or _cloud_request_player != player_id:
		cloud_loaded.emit(false, "계정 확인이 필요합니다. 로그인 후 다시 비교해 주세요.")
		return false
	if Game.settlement_pending:
		cloud_loaded.emit(false, "저장하지 못한 전투 결과가 있어 기기 기록을 유지했습니다.")
		return false
	if Game.running:
		cloud_loaded.emit(false, "전투가 시작되어 기기 기록을 유지했습니다.")
		return false
	if _local_changed_during_load or Game.autosave_in_progress():
		cloud_loaded.emit(false, "불러오는 동안 기기 기록이 변경되어 복원을 중단했습니다.")
		return false
	return true


func cancel_cloud_restore() -> void:
	_restore_preview = Callable()
	_restore_data = {}


func _on_cloud_loaded(snapshot: PlayGamesSnapshot) -> void:
	if not _cloud_load_pending:
		return
	_cloud_load_pending = false
	_cloud_timeout.stop()
	status_changed.emit()
	var preview := _restore_preview
	_restore_preview = Callable()
	if not preview.is_valid() or not _restore_allowed():
		return
	if snapshot == null or snapshot.content.is_empty():
		cloud_loaded.emit(false, "클라우드 세이브를 찾지 못했습니다.")
		return
	var decoded := _decode_cloud(snapshot.content)
	if decoded.is_empty():
		cloud_loaded.emit(false, "세이브 형식이나 버전을 확인할 수 없어 기기 기록을 유지했습니다.")
		return
	_restore_data = decoded
	var local_run := ConfigFile.new()
	if not Game._read_config(local_run, RUN_SAVE_PATH):
		local_run.clear()
	preview.call(Game.record, local_run, decoded.save, decoded.get("run"))


func _begin_cloud_restore() -> bool:
	if FileAccess.file_exists(Game.RESTORE_MARKER):
		return false
	var existed := PackedByteArray()
	for path in Game.RESTORE_FILES:
		existed.append(1 if FileAccess.file_exists(path) else 0)
		if not _backup_file(path):
			return false
	var temp := Game.RESTORE_MARKER + ".tmp"
	return _write_file_bytes(temp, existed) and DirAccess.rename_absolute(temp, Game.RESTORE_MARKER) == OK


func _publish_cloud_restore(has_run: bool) -> bool:
	# 다른 계정의 이전 백업이 같은 정산 번호로 다시 선택되지 않게 한다.
	for path in Game.RESTORE_FILES:
		if path == LOCAL_SAVE_PATH or (path == RUN_SAVE_PATH and has_run):
			if DirAccess.rename_absolute(path.get_basename() + ".tmp", path) != OK:
				return false
		elif FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			return false
	return DirAccess.remove_absolute(Game.RESTORE_MARKER) == OK


func confirm_cloud_restore() -> void:
	if _restore_data.is_empty():
		return
	var decoded := _restore_data
	cancel_cloud_restore()
	if not _restore_allowed():
		return
	var run: ConfigFile = decoded.get("run")
	var has_run := run != null and run.has_section("meta")
	if Game._prepare_config(decoded.save, LOCAL_SAVE_PATH) == null:
		cloud_loaded.emit(false, "기기 기록을 저장하지 못했습니다.")
		return
	if has_run and Game._prepare_config(run, RUN_SAVE_PATH) == null:
		cloud_loaded.emit(false, "전투 기록을 저장할 수 없어 기존 기록을 유지했습니다.")
		return
	if not _begin_cloud_restore():
		cloud_loaded.emit(false, "기기 기록을 백업하지 못했습니다.")
		return
	if not _publish_cloud_restore(has_run):
		if Game.recover_cloud_restore():
			cloud_loaded.emit(false, "클라우드 복원이 중단되어 이전 기기 기록을 복구했습니다.")
		return
	if not has_run:
		Game.clear_run_checkpoint()
	Game.load_record()
	_cloud_dirty = false
	_last_cloud_save_msec = 0
	if _cloud_autosave_timer != null:
		_cloud_autosave_timer.stop()
	var message := "클라우드 세이브를 불러왔습니다."
	if has_run:
		message = "클라우드 세이브와 진행 중인 런을 불러왔습니다. 타이틀에서 이어할 수 있습니다."
	if not _release_uploads():
		message += " 자동 업로드 보류를 해제하지 못했습니다."
	cloud_loaded.emit(true, message)


func _save_pending() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("pending", "profile_key", _last_profile_key)
	cfg.set_value("pending", "upload_profile_key", _upload_profile_key)
	cfg.set_value("pending", "profiles", _pending_profiles)
	var temp := PENDING_PATH + ".tmp"
	return cfg.save(temp) == OK and DirAccess.rename_absolute(temp, PENDING_PATH) == OK


func _load_pending() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PENDING_PATH) != OK:
		return
	_last_profile_key = String(cfg.get_value("pending", "profile_key", ""))
	_upload_profile_key = String(cfg.get_value("pending", "upload_profile_key", ""))
	var profiles = cfg.get_value("pending", "profiles", {})
	if profiles is Dictionary:
		_pending_profiles = profiles
	if cfg.has_section_key("pending", "profiles"):
		return
	var records := {}
	var achievements = cfg.get_value("pending", "achievements", [])
	if achievements is Array:
		for id in achievements:
			records[String(id)] = {"value": 1, "period": ""}
	var scores = cfg.get_value("pending", "scores", {})
	if scores is Dictionary:
		for key in scores:
			# 이전 형식에는 날짜가 없으므로 기간 제한이 없는 점수만 이관한다.
			if key in ["endless_time", "endless_kills"]:
				records[key] = {"value": int(scores[key]), "period": ""}
	_pending_profiles[_last_profile_key] = records
