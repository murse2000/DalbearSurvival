extends Node

# 격리 프로젝트의 체크포인트 생성 검사 직후 실행한다.
var accepted := false
var failures: Array[String] = []


func _ready() -> void:
	if not OS.has_feature("editor") or not OS.get_user_data_dir().get_file().begins_with("DalbearUITest-"):
		get_tree().quit(1)
		return
	Game.running = false
	# 플러그인이 없는 격리 환경에서 같은 계정의 응답을 받는 조건을 구성한다.
	if PlayGames.available:
		get_tree().quit(1)
		return
	PlayGames._cloud_timeout = Timer.new()
	add_child(PlayGames._cloud_timeout)
	PlayGames.signed_in = true
	PlayGames.player_id = "restore-test"
	PlayGames._cloud_request_player = PlayGames.player_id
	PlayGames.cloud_loaded.connect(func(ok: bool, _message: String): accepted = ok)
	var payload := PlayGames._make_cloud_payload()
	var bundle: Dictionary = JSON.parse_string(payload.get_string_from_utf8())
	if not bundle.has("run"):
		push_error("검사용 체크포인트가 필요합니다.")
		get_tree().quit(1)
		return
	var invalid := bundle.duplicate()
	invalid["version"] = 999
	_reject(invalid, "미지원 버전")
	invalid.erase("version")
	_reject(invalid, "버전 누락")
	invalid = bundle.duplicate()
	invalid["run"] = Marshalls.raw_to_base64("[meta]\nversion=1\n".to_utf8_buffer())
	_reject(invalid, "불완전한 체크포인트")
	invalid = bundle.duplicate()
	invalid["save"] = Marshalls.raw_to_base64("[other]\nx=1\n".to_utf8_buffer())
	_reject(invalid, "기록 없는 저장")
	Game.running = true
	_reject(bundle, "전투 중 지연 응답")
	Game.running = false
	var title := load("res://scenes/title.tscn").instantiate() as Node
	add_child(title)
	var without_run := bundle.duplicate()
	without_run.erase("run")
	_restore(JSON.stringify(without_run).to_utf8_buffer(), false)
	if accepted or not Game.has_run_checkpoint():
		failures.append("비교 취소 후 기기 전투 유지")
	_restore(payload)
	if not accepted or Game.running or not Game.has_run_checkpoint() or title._start_btn.text != "이어하기":
		failures.append("복원 후 대기 상태")
	var temp := "user://dalbear_run.tmp"
	if DirAccess.make_dir_absolute(temp) == OK:
		var changed := ConfigFile.new()
		changed.load(PlayGames.LOCAL_SAVE_PATH)
		changed.set_value("record", "best_level", 999)
		invalid = bundle.duplicate()
		invalid["save"] = Marshalls.utf8_to_base64(changed.encode_to_text())
		_reject(invalid, "두 번째 파일 쓰기 실패 시 이전 기록 복구")
		DirAccess.remove_absolute(temp)
	else:
		failures.append("쓰기 실패 조건 생성")
	bundle.erase("run")
	_restore(JSON.stringify(bundle).to_utf8_buffer())
	if not accepted or Game.has_run_checkpoint() or title._start_btn.text != "모험 시작":
		failures.append("이어하기 없는 저장")
	DirAccess.remove_absolute(PlayGames.LOCAL_SAVE_PATH)
	_restore(payload)
	if not accepted or not FileAccess.file_exists(PlayGames.LOCAL_SAVE_PATH) or not Game.has_run_checkpoint():
		failures.append("첫 설치 복원")
	if not failures.is_empty():
		push_error("CLOUD RESTORE TEST FAILED " + str(failures))
		get_tree().quit(1)
		return
	print("CLOUD RESTORE TEST PASS")
	Audio.quit_game()


func _restore(content: PackedByteArray, confirm: bool = true) -> void:
	accepted = false
	PlayGames._local_changed_during_load = false
	PlayGames._restore_preview = func(_record, _local_run, _save, _run):
		if confirm:
			PlayGames.confirm_cloud_restore()
		else:
			PlayGames.cancel_cloud_restore()
	PlayGames._cloud_load_pending = true
	PlayGames._on_cloud_loaded(PlayGamesSnapshot.new({"content": content}))


func _reject(bundle: Dictionary, reason: String) -> void:
	var before := PlayGames._make_cloud_payload()
	_restore(JSON.stringify(bundle).to_utf8_buffer())
	if accepted or before != PlayGames._make_cloud_payload():
		failures.append(reason)
