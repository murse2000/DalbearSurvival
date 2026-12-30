extends Node2D

var overlay := preload("res://scripts/ui/overlay.gd").new()
var player: Player = preload("res://scenes/player.tscn").instantiate()
var errors := PackedStringArray()


func _ready() -> void:
	Game._reset()
	Game.stage_id = "forest_01"
	Game.level = 8
	var manager := preload("res://scripts/enemy_manager.gd").new()
	add_child(manager)
	add_child(player)
	manager.setup(player, self, self, null)
	player.setup(manager)
	player.add_weapon("pulse")
	add_child(overlay)
	overlay.bind(player, null)
	var choices := player.get_upgrade_choices(3, ["weapon:pulse", "passive:magnet", "passive:nano"])
	overlay.show_levelup(choices)
	if "(R)" not in overlay._reroll_button.text or "1~3" not in overlay.levelup_hint.text:
		errors.append("키보드 안내")
	overlay.set_touch_mode()
	player.select_input_device(Player.TOUCH)
	for size in [Vector2i(1080, 2520), Vector2i(973, 1080), Vector2i(1280, 720), Vector2i(720, 1280)]:
		get_window().size = size
		await get_tree().process_frame
		overlay.show_levelup(choices)
		await _check_layout(size, "강화")
		overlay._toggle_metrics()
		await _check_layout(size, "상세")
		overlay._toggle_metrics()
		overlay._set_banish_mode(true)
		if overlay._banish_button.text != "제외 취소" or "터치" not in overlay.levelup_hint.text:
			errors.append("터치 안내")
		overlay._set_banish_mode(false)
		overlay.show_relics(player.relic_choices(3))
		await _check_layout(size, "유물")
	overlay._close_all()
	get_tree().paused = false
	if errors.is_empty():
		print("CHOICE LAYOUT TEST PASS")
	else:
		push_error("CHOICE LAYOUT TEST FAIL " + ", ".join(errors))
	Audio.quit_game(0 if errors.is_empty() else 1)


func _check_layout(size: Vector2i, mode: String) -> void:
	# 입장 애니메이션과 자동 줄바꿈을 마친 뒤 첫 번째 버튼 줄까지 실제 간격을 잰다.
	for frame in 30:
		await get_tree().process_frame
	var relic := mode == "유물"
	var box: BoxContainer = overlay.relic_box if relic else overlay.cards_box
	var footer: Control = overlay._relic_hint if relic else overlay._level_guide_button
	var bounds := get_viewport_rect()
	var ok := box.vertical == (size.y > size.x) and box.get_child_count() == 3
	for card in box.get_children():
		var rect: Rect2 = card.get_global_rect()
		ok = ok and bounds.encloses(rect) and rect.end.y < footer.global_position.y
		ok = ok and card.get_theme_stylebox("panel").content_margin_left >= 16
	if not relic:
		var actions: Array[Rect2] = []
		for button in [overlay._metrics_button, overlay._level_guide_button, overlay._reroll_button, overlay._banish_button]:
			if not button.visible:
				continue
			var area: Rect2 = button.get_global_rect()
			ok = ok and button.size.y >= (76 if box.vertical else 60)
			ok = ok and bounds.encloses(area) and not actions.any(func(other: Rect2): return area.intersects(other))
			ok = ok and area.end.y < overlay.levelup_hint.global_position.y
			actions.append(area)
	for panel in [overlay.pause_root.get_child(0), overlay._end_panel]:
		var rect: Rect2 = panel.get_global_rect()
		ok = ok and bounds.encloses(rect)
		if box.vertical:
			ok = ok and rect.size.x >= bounds.size.x * 0.75
	if not ok:
		errors.append("%s %s 카드 영역 %s, 하단 시작 %s" % [size, mode, box.get_global_rect(), footer.global_position.y])
