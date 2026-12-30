extends Node


func _ready() -> void:
	# 전투에서 직접 열리지 않는 메뉴도 스크립트 컴파일 실패를 검사한다.
	var count := 0
	for file in DirAccess.get_files_at("res://scenes"):
		if not file.ends_with(".tscn"):
			continue
		var scene := load("res://scenes/" + file) as PackedScene
		if scene == null or not scene.can_instantiate():
			push_error("장면 로드 실패 " + file)
			get_tree().quit(1)
			return
		var root := scene.instantiate()
		var script := root.get_script() as Script
		root.free()
		if script == null or not script.can_instantiate():
			push_error("장면 스크립트 오류 " + file)
			get_tree().quit(1)
			return
		count += 1
	if count == 0:
		get_tree().quit(1)
		return
	print("SCENE LOAD TEST PASS ", count)
	Audio.quit_game()
