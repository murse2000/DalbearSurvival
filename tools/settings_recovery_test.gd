extends Node

const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")
const FILES := [SETTINGS_SCRIPT.PATH, SETTINGS_SCRIPT.BACKUP, SETTINGS_SCRIPT.TEMP]
var failures := PackedStringArray()


func _ready() -> void:
	# 임시 프로젝트 이름, 실제 저장 폴더와 실행 인수가 모두 일치하는 빈 환경만 사용한다.
	var args := OS.get_cmdline_user_args()
	var folder := OS.get_user_data_dir().get_file()
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless" \
			or not folder.begins_with("DalbearUITest-") or args.size() != 1 or args[0] != folder \
			or ProjectSettings.get_setting("application/config/name") != folder:
		push_error("회귀 실행기의 격리된 프로젝트에서만 실행하세요.")
		get_tree().quit(1)
		return
	for path in FILES:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			push_error("설정 파일이 이미 있는 경로입니다.")
			get_tree().quit(1)
			return
	_exercise_recovery()
	for path in FILES:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			failures.append("임시 설정 정리 실패 " + path)
	if failures.is_empty():
		print("SETTINGS RECOVERY TEST PASS")
	else:
		push_error("SETTINGS RECOVERY TEST FAIL " + ", ".join(failures))
	Audio.quit_game(0 if failures.is_empty() else 1)


func _expect_load(volume: int, recovered: bool, scenario: String) -> void:
	# 매번 새 인스턴스로 읽어 직전 메모리 값이 복구 결과를 대신하지 않도록 한다.
	var reader := SETTINGS_SCRIPT.new()
	reader.load_settings()
	if reader.volumes.music != volume or reader.restored_backup != recovered \
			or reader.using_defaults or reader.save_failed:
		failures.append(scenario)
	reader.free()


func _exercise_recovery() -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("audio", "music", 31)
	if legacy.save(Settings.PATH) != OK:
		failures.append("이전 형식 생성 실패")
		return
	_expect_load(31, false, "이전 설정 읽기")
	var writer := SETTINGS_SCRIPT.new()
	writer.volumes.music = 52
	writer.save_settings()
	_expect_load(52, false, "정상 저장")
	var backup := FileAccess.get_file_as_bytes(Settings.BACKUP)
	if backup.is_empty() or writer.save_failed:
		failures.append("이전 형식 백업")
	# 문법은 맞지만 마지막 완료 표시가 없는 원본과 허용 범위를 벗어난 임시 파일이다.
	var partial := writer._settings_config()
	partial.erase_section("complete")
	var invalid := writer._settings_config()
	invalid.set_value("audio", "music", 101)
	if partial.save(Settings.PATH) != OK or invalid.save(Settings.TEMP) != OK:
		failures.append("손상 사례 생성 실패")
	_expect_load(31, true, "손상된 두 파일에서 정상 백업 선택")
	writer.volumes.music = 73
	if writer._settings_config().save(Settings.TEMP) != OK:
		failures.append("완성된 임시 파일 생성 실패")
	_expect_load(73, true, "교체 중단 후 최신 임시 파일 복구")
	_expect_load(73, false, "복구한 원본 다시 읽기")
	if FileAccess.file_exists(Settings.TEMP) or FileAccess.get_file_as_bytes(Settings.BACKUP) != backup:
		failures.append("임시 파일 승격 시 백업 보존")
	writer.volumes.music = 120
	writer.save_settings()
	if not writer.save_failed or FileAccess.get_file_as_bytes(Settings.BACKUP) != backup:
		failures.append("잘못된 저장 차단 및 백업 보존")
	_expect_load(73, false, "저장 실패 후 원본 보존")
	writer.volumes.music = 86
	writer.flush_audio_settings()
	if writer.save_failed:
		failures.append("저장 재시도 상태 해제")
	_expect_load(86, false, "저장 재시도 반영")
	# 원본과 임시 파일이 동시에 없으면 재시도 직전의 정상본으로 돌아간다.
	if DirAccess.remove_absolute(Settings.PATH) != OK:
		failures.append("교체 중단 사례 생성 실패")
	_expect_load(73, true, "원본이 없는 경우 직전 백업 복구")
	if partial.save(Settings.BACKUP) != OK:
		failures.append("손상된 백업 생성 실패")
	var fallback := SETTINGS_SCRIPT.new()
	fallback.load_settings()
	if not fallback.using_defaults or fallback.restored_backup or fallback.volumes.music != 100:
		failures.append("정상본이 없을 때 기본값과 복구 실패 구분")
	fallback.free()
	writer.free()
