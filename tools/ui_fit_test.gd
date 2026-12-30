extends SceneTree


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var fit := preload("res://scripts/ui/ui_fit.gd")
	var before := root.size_changed.get_connections().size()
	for i in 3:
		var menu := Control.new()
		root.add_child(menu)
		fit.wrap_menu(menu)
		var overlay := Control.new()
		root.add_child(overlay)
		fit.fit_canvas_control(overlay)
		menu.queue_free()
		overlay.queue_free()
		await process_frame
		root.size_changed.emit()
	var retained := root.size_changed.get_connections().size() - before
	print("UI FIT TEST retained=", retained)
	quit(0 if retained == 0 else 1)
