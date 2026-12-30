extends SceneTree


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var overlay = load("res://scripts/ui/overlay.gd").new()
	root.add_child(overlay)
	var choice := {"name": "달빛 렌즈", "desc": "경험치 +20% · 자력 범위 -20", "icon": "res://assets/art/ui/icon_moon.png"}
	var choices := [choice, choice, choice]
	await overlay.show_levelup(choices)
	var ok: bool = "(R)" in overlay._reroll_button.text and "1~3" in overlay.levelup_hint.text
	overlay.set_touch_mode()
	await overlay.show_levelup(choices)
	overlay._set_banish_mode(true)
	ok = ok and overlay._banish_button.text == "제외 취소" and "터치" in overlay.levelup_hint.text
	ok = ok and overlay.cards_box.get_child(0).get_theme_stylebox("panel").content_margin_left >= 16
	overlay._set_banish_mode(false)
	ok = ok and "(R)" not in overlay._reroll_button.text and "(B)" not in overlay._banish_button.text
	for relic in [false, true]:
		if relic:
			overlay.show_relics(choices)
		var box: BoxContainer = overlay.relic_box if relic else overlay.cards_box
		var footer: Control = overlay._relic_hint if relic else overlay._reroll_button
		for size in [Vector2i(630, 1400), Vector2i(1280, 720), Vector2i(720, 960)]:
			root.size = size
			for frame in 5:
				await process_frame
			var portrait: bool = size.y > size.x
			var fits: bool = root.size == size and box.vertical == portrait and box.get_child_count() == 3
			for card in box.get_children():
				var rect: Rect2 = card.get_global_rect()
				fits = fits and root.get_visible_rect().encloses(rect) and rect.end.y <= footer.global_position.y
				fits = fits and card.get_theme_stylebox("panel").content_margin_left >= 16
			for panel in [overlay.pause_root.get_child(0), overlay._end_panel]:
				var bounds: Rect2 = panel.get_global_rect()
				fits = fits and root.get_visible_rect().encloses(bounds)
				if portrait:
					fits = fits and bounds.size.x >= size.x * 0.75
			print("유물=", relic, " 화면=", size, " 배치=", fits)
			ok = ok and fits
	overlay._close_all()
	paused = false
	overlay.queue_free()
	await process_frame
	await root.get_node("Audio").quit_game()
	if not ok:
		quit(1)
