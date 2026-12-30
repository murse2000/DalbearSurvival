extends SceneTree

# 원본 프로젝트 밖에서 실행해 누락된 배포 파일이 로컬 파일로 대체되지 않도록 한다.
const NOTICES := [
	"CREDITS.md", "THIRD_PARTY_NOTICES.md", "assets/fonts/OFL.md", "addons/lit/LICENSE",
	"addons/GodotPlayGameServices/LICENSE", "assets/particles/LICENSE_kenney.txt",
	"assets/ui/pixel_adventure/LICENSE.txt"
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("프로젝트 절대 경로와 검사할 EXE, APK 또는 AAB 절대 경로가 필요합니다.")
		quit(1)
		return
	var package := args[1]
	var windows := package.get_extension() == "exe"
	var archive := ZIPReader.new()
	if windows:
		for path in NOTICES:
			if FileAccess.file_exists("res://" + path):
				push_error("프로젝트 밖의 빈 폴더에서 실행하세요.")
				quit(1)
				return
		if not ProjectSettings.load_resource_pack(package):
			push_error("내장 게임 데이터 읽기 실패")
			quit(1)
			return
	elif archive.open(package) != OK:
		push_error("Android 패키지 읽기 실패")
		quit(1)
		return
	var prefix := "assetPackInstallTime/assets/" if package.ends_with(".aab") else "assets/"
	var failed := false
	for path in NOTICES:
		var source := FileAccess.get_file_as_bytes(args[0].path_join(path))
		var data := FileAccess.get_file_as_bytes("res://" + path) if windows else archive.read_file(prefix + path)
		if source.is_empty() or data != source:
			push_error("고지 파일 누락 또는 원문 불일치 " + path)
			failed = true
	if not windows:
		archive.close()
	if not failed:
		print(package.get_file(), " 고지 원문 일치 ", NOTICES.size())
	quit(1 if failed else 0)
