extends Control

## On-screen joystick, dash / ultimate buttons and pause for touch devices.

var _joy_c := Vector2(150, 548)
var _joy_r := 78.0
var _joy_k := 32.0
var _dash_c := Vector2(1138, 520)
var _dash_r := 52.0
var _ult_c := Vector2(1000, 594)
var _ult_r := 46.0
var _pause_c := Vector2(1218, 146)
var _pause_r := 40.0
var _stick_bottom := 0.0
var _design := Vector2(1280, 720)
var _layout_ready := false
var _layout_size := Vector2.ZERO
var _safe_bounds := Rect2()
var _action_origin := Vector2.ZERO
var _held_actions := {}

var player
var overlay
var _hud
var active := false
var move_vector := Vector2.ZERO
var guide_action := 0
var dash_window := false
var ultimate_window := false
var ultimate_note := ""

var _font: Font
var _move_index := -1
var _dash_glow := 0.0
var _ult_glow := 0.0
var _dash_was_ready := true
var _ult_was_ready := true
var _next_move_index := -1
var _next_origin := Vector2.ZERO
var _next_position := Vector2.ZERO
var _dash_index := -1
var _ult_index := -1
var _mouse_move := false
var _mouse_dash := false
var _mouse_ult := false
var _dash_requested := false
const DASH_AIM_MS := 90
var _dash_aim_until := 0
var _dash_direction := Vector2.ZERO
var _ult_requested := false
var _dash_down := false
var _ult_down := false
var _knob_pos := _joy_c
var _joy_origin := _joy_c
var _use_touch_events := false
var _ui_scale := 1.0
var _ui_offset := Vector2.ZERO
var _touch_scale := 1.0
var _text_scale := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load("res://assets/fonts/Galmuri11.ttf")
	if _font == null:
		_font = ThemeDB.fallback_font
	_use_touch_events = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	visible = false
	Settings.changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(_on_settings_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_layout_ready = false


func _on_settings_changed() -> void:
	_layout_ready = false
	if is_instance_valid(player) and player.input_device == Player.TOUCH:
		player.cancel_queued_dash()
	_reset()
	_apply_layout(get_viewport_rect().size)
	queue_redraw()


func bind(player_ref: Node, overlay_ref: Node, hud_ref: Node = null) -> void:
	player = player_ref
	overlay = overlay_ref
	_hud = hud_ref


func set_active(value: bool) -> void:
	active = value
	visible = false
	if not active:
		_reset()


func _request_dash(pos: Vector2, free_stick: bool) -> void:
	# 다음 프레임의 재사용 대기시간 감소와 무관하게 누른 시점에 예약 여부를 결정한다.
	_dash_requested = player.dash_cd <= Player.DASH_BUFFER
	_dash_direction = move_vector
	_dash_aim_until = 0
	if _dash_requested and Settings.one_handed and free_stick:
		_action_origin = pos
		_dash_direction = player.look_dir
		_dash_aim_until = Time.get_ticks_msec() + DASH_AIM_MS


func _aim_dash(offset: Vector2, released: bool = false) -> void:
	if Time.get_ticks_msec() >= _dash_aim_until:
		return
	if offset.length() >= _joy_r * 0.23:
		_dash_direction = offset.normalized()
		_dash_aim_until = 0
	elif released:
		_dash_aim_until = 0


func is_aiming_dash() -> bool:
	return _dash_requested and Time.get_ticks_msec() < _dash_aim_until


func consume_dash(fallback: Vector2) -> Vector2:
	if not _dash_requested or Time.get_ticks_msec() < _dash_aim_until:
		return Vector2.ZERO
	_dash_requested = false
	_dash_aim_until = 0
	return _dash_direction if not _dash_direction.is_zero_approx() else fallback


func consume_ultimate() -> bool:
	var value := _ult_requested
	_ult_requested = false
	return value


func _process(delta: float) -> void:
	if not active:
		visible = false
		return
	var vp := get_viewport_rect().size
	_apply_layout(vp)
	var blocking: bool = overlay != null and overlay.has_method("is_blocking") and overlay.is_blocking()
	var should_show: bool = Game.running and not get_tree().paused and not blocking
	if should_show != visible:
		visible = should_show
		if not should_show:
			_reset()
	if visible:
		if is_instance_valid(player):
			var dash_ready: bool = player.dash_cd <= 0.0
			var ult_ready: bool = player.ultimate_charge >= player.ultimate_max
			_dash_glow = 0.36 if dash_ready and not _dash_was_ready else maxf(0, _dash_glow - delta)
			_ult_glow = 0.36 if ult_ready and not _ult_was_ready else maxf(0, _ult_glow - delta)
			_dash_was_ready = dash_ready
			_ult_was_ready = ult_ready
		queue_redraw()


func _apply_layout(vp: Vector2) -> void:
	if vp.x <= 0.0 or vp.y <= 0.0:
		_layout_ready = false
		return
	var bounds := Settings.display_bounds if OS.has_feature("mobile") else Rect2(Vector2.ZERO, vp)
	# 조작 중에 시스템 바만 바뀌면 손을 뗄 때까지 버튼과 터치 기준점을 함께 유지한다.
	if _layout_ready and vp == _layout_size and (bounds == _safe_bounds or has_active_touch()):
		return
	# 같은 화면에서 안전 영역만 바뀌면 이미 확정된 대시 방향은 유지한다.
	if _layout_ready and vp != _layout_size and is_instance_valid(player) and player.input_device == Player.TOUCH:
		player.cancel_queued_dash()
	_layout_size = vp
	_safe_bounds = bounds
	var portrait := vp.y > vp.x
	# 16:9 바깥의 여백까지 활용하고 그리기와 입력에 같은 안전 영역을 쓴다.
	var reference := Vector2(720, 720) if portrait else Vector2(1280, 720)
	_ui_scale = minf(bounds.size.x / reference.x, bounds.size.y / reference.y)
	_ui_offset = bounds.position
	_design = bounds.size / _ui_scale
	if portrait:
		_joy_c = Vector2(112, _design.y - 160)
		_joy_r = 104.0
		_joy_k = 43.0
		_dash_c = Vector2(_design.x - 136, _design.y - 212)
		_dash_r = 70.0
		_ult_c = Vector2(_design.x - 292, _design.y - 230)
		_ult_r = 64.0
		_pause_c = Vector2(_design.x - 50, 120)
		_pause_r = 34.0
	else:
		_joy_c = Vector2(150, _design.y - 200)
		_joy_r = 78.0
		_joy_k = 32.0
		_dash_c = _design - Vector2(160, 228)
		_dash_r = 58.0
		_ult_c = _design - Vector2(298, 200)
		_ult_r = 54.0
		_pause_c = Vector2(_design.x - 62, 146)
		_pause_r = 40.0
	_touch_scale = Settings.joystick_scale_value()
	_text_scale = _touch_scale * Settings.hud_scale_value() * (1.12 if portrait else 1.0)
	_joy_r *= _touch_scale
	_joy_k *= _touch_scale
	_dash_r *= _touch_scale
	_ult_r *= _touch_scale
	# 하단 장비 칸을 조작 좌표로 변환해 버튼과 이동 중인 스틱이 덮지 않도록 한다.
	var slots: float = _hud.touch_slot_height() * _hud.root.scale.x / _ui_scale if is_instance_valid(_hud) else 0.0
	_stick_bottom = _design.y - slots - 16.0
	_joy_c.x = maxf(_joy_c.x, _joy_r + 12.0)
	_joy_c.y = minf(_joy_c.y, _stick_bottom - _joy_r)
	_dash_c.y = minf(_dash_c.y, _stick_bottom - _dash_r - 12.0)
	_ult_c.y = minf(_ult_c.y, _stick_bottom - _ult_r - 12.0)
	# 두 버튼의 추가 터치 반경까지 포함해 경계를 분리한다.
	_ult_c.x = minf(_ult_c.x, _dash_c.x - _dash_r - _ult_r - 40.0 * _touch_scale)
	if Settings.one_handed:
		# 대시는 엄지 안쪽에, 궁극기는 위쪽에 두고 크기 설정에 맞춰 간격을 유지한다.
		_dash_c = _joy_c + Vector2.RIGHT * (_joy_r + _dash_r + 24.0)
		_ult_c = _joy_c + Vector2(0.36, -0.94) * (_joy_r + _ult_r + 24.0)
	if Settings.joystick_right():
		_joy_c.x = _design.x - _joy_c.x
		_dash_c.x = _design.x - _dash_c.x
		_ult_c.x = _design.x - _ult_c.x
	_layout_ready = true
	_reset()


func _reset() -> void:
	dash_window = false
	ultimate_window = false
	ultimate_note = ""
	_held_actions.clear()
	_action_origin = Vector2.ZERO
	_move_index = -1
	_next_move_index = -1
	_dash_index = -1
	_ult_index = -1
	_mouse_move = false
	_mouse_dash = false
	_mouse_ult = false
	_dash_down = false
	_ult_down = false
	move_vector = Vector2.ZERO
	_knob_pos = _joy_c
	_joy_origin = _joy_c
	_dash_requested = false
	_dash_aim_until = 0
	_dash_direction = Vector2.ZERO
	_ult_requested = false


func has_active_touch() -> bool:
	# 짧은 탭도 플레이어가 소비하기 전까지는 패드의 미세한 움직임으로 취소하지 않는다.
	return _move_index >= 0 or _dash_down or _ult_down or _mouse_move or _dash_requested or _ult_requested


func cancel_input() -> void:
	_reset()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not active or not visible or not _layout_ready or get_tree().paused or not Game.running:
		return
	if is_instance_valid(overlay) and overlay.is_blocking():
		return
	if _use_touch_events:
		if event is InputEventScreenTouch:
			_handle_screen_touch(event)
		elif event is InputEventScreenDrag:
			var pos := _to_design(event.position)
			if event.index == _next_move_index:
				_next_position = pos
				_next_origin = pos - (pos - _next_origin).limit_length(_joy_r)
				# 기술 버튼을 끌어 이동 중일 때는 두 번째 손가락의 작은 흔들림을 무시한다.
				if _held_actions.has(_move_index) and pos.distance_to(_next_origin) >= _move_deadzone():
					_take_next_move()
					queue_redraw()
				get_viewport().set_input_as_handled()
				return
			if _held_actions.has(event.index):
				_held_actions[event.index] = pos
				get_viewport().set_input_as_handled()
			if event.index == _move_index:
				if _held_actions.has(event.index):
					pos = _joy_c + pos - _action_origin
				_aim_dash(pos - _joy_origin)
				_update_move(pos)
				queue_redraw()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and _mouse_move:
		var pos := _to_design(event.position)
		if _mouse_dash:
			_aim_dash(pos - _action_origin)
		_update_move(_joy_c + pos - _action_origin if _mouse_dash or _mouse_ult else pos)
		queue_redraw()


func _to_design(pos: Vector2) -> Vector2:
	if _ui_scale <= 0.0001:
		return pos
	return (pos - _ui_offset) / _ui_scale


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	var pos := _to_design(event.position)
	if event.pressed and not event.canceled:
		# 가상 버튼이 숨겨져 있을 때 첫 터치는 이동이나 일시정지만 허용한다.
		var actions_visible: bool = player.input_device == Player.TOUCH
		player.select_input_device(Player.TOUCH)
		if actions_visible and _hits_dash(pos):
			if _dash_index >= 0:
				get_viewport().set_input_as_handled()
				return
			_dash_index = event.index
			_request_dash(pos, _move_index == -1)
			_dash_down = true
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif actions_visible and _hit(pos, _ult_c, _ult_r + 18.0 * _touch_scale):
			if _ult_index >= 0:
				get_viewport().set_input_as_handled()
				return
			_ult_index = event.index
			_ult_requested = player.ultimate_charge >= player.ultimate_max
			_ult_down = true
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif _hit(pos, _pause_c, _pause_r + 14.0):
			_toggle_pause()
			get_viewport().set_input_as_handled()
		elif _move_index == -1:
			_move_index = event.index
			_joy_origin = pos
			_update_move(pos)
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif _next_move_index == -1:
			# 두 손가락이 겹치는 동안은 먼저 누른 쪽이 계속 이동을 담당한다.
			_next_move_index = event.index
			_next_origin = pos
			_next_position = pos
			get_viewport().set_input_as_handled()
		if Settings.one_handed and event.index in [_dash_index, _ult_index]:
			_held_actions[event.index] = pos
			if _move_index == -1:
				_resume_action_stick()
	else:
		if event.index == _next_move_index:
			# 드래그 이벤트 없이 끝난 짧은 스와이프도 대시 조준 시간 안이면 방향을 반영한다.
			if not event.canceled and _move_index == _dash_index:
				_aim_dash(pos - _next_origin)
			_next_move_index = -1
			get_viewport().set_input_as_handled()
			return
		if event.index not in [_move_index, _dash_index, _ult_index]:
			return
		get_viewport().set_input_as_handled()
		var stick_offset := pos - (_action_origin if _held_actions.has(event.index) else _joy_origin)
		_held_actions.erase(event.index)
		var owned_stick := event.index == _move_index
		if owned_stick:
			if not event.canceled:
				_aim_dash(stick_offset, event.index == _dash_index)
			_move_index = -1
			move_vector = Vector2.ZERO
			_knob_pos = _joy_c
			_joy_origin = _joy_c
		if event.index == _dash_index:
			if event.canceled:
				_dash_requested = false
				_dash_aim_until = 0
				if is_instance_valid(player):
					player.cancel_queued_dash()
			elif not owned_stick:
				# 새 이동 손가락이 아직 방향을 정하지 않았다면 탭 당시의 방향으로 확정한다.
				_dash_aim_until = 0
			_dash_index = -1
			_dash_down = false
		if event.index == _ult_index:
			if event.canceled:
				_ult_requested = false
			_ult_index = -1
			_ult_down = false
		if _move_index == -1 and _next_move_index >= 0:
			_take_next_move()
		elif _move_index == -1 and not _held_actions.is_empty():
			_resume_action_stick()
		queue_redraw()


func _take_next_move() -> void:
	_move_index = _next_move_index
	_next_move_index = -1
	_joy_origin = _next_origin
	_aim_dash(_next_position - _next_origin)
	_update_move(_next_position)


func _resume_action_stick() -> void:
	# 손을 바꿀 때는 남은 손가락의 현재 위치부터 이동만 다시 시작한다.
	_move_index = _dash_index if _held_actions.has(_dash_index) else _ult_index
	_action_origin = _held_actions[_move_index]
	_joy_origin = _joy_c
	_knob_pos = _joy_c
	move_vector = Vector2.ZERO


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.canceled:
		if _mouse_dash:
			player.cancel_queued_dash()
		if _mouse_move or _mouse_dash or _mouse_ult:
			cancel_input()
			get_viewport().set_input_as_handled()
		return
	var pos := _to_design(event.position)
	if event.pressed:
		var actions_visible: bool = player.input_device == Player.TOUCH
		player.select_input_device(Player.TOUCH)
		if actions_visible and _hits_dash(pos):
			_mouse_dash = true
			_request_dash(pos, not _mouse_move)
			_dash_down = true
			get_viewport().set_input_as_handled()
		elif actions_visible and _hit(pos, _ult_c, _ult_r + 18.0 * _touch_scale):
			_mouse_ult = true
			_ult_requested = player.ultimate_charge >= player.ultimate_max
			_ult_down = true
			get_viewport().set_input_as_handled()
		elif _hit(pos, _pause_c, _pause_r + 14.0):
			_toggle_pause()
			get_viewport().set_input_as_handled()
		elif _mouse_move == false:
			_mouse_move = true
			_joy_origin = pos
			_update_move(pos)
			get_viewport().set_input_as_handled()
		if Settings.one_handed and (_mouse_dash or _mouse_ult):
			_mouse_move = true
			_action_origin = pos
			_joy_origin = _joy_c
	else:
		if _mouse_move:
			_mouse_move = false
			move_vector = Vector2.ZERO
			_knob_pos = _joy_c
			_joy_origin = _joy_c
		if _mouse_dash:
			_aim_dash(pos - _action_origin, true)
			_mouse_dash = false
			_dash_down = false
		if _mouse_ult:
			_mouse_ult = false
			_ult_down = false
	queue_redraw()


func _hits_dash(pos: Vector2) -> bool:
	var dash_edge := pos.distance_to(_dash_c) - _dash_r
	var ult_edge := pos.distance_to(_ult_c) - _ult_r
	return dash_edge <= 18.0 * _touch_scale and dash_edge <= ult_edge


func _hit(pos: Vector2, center: Vector2, radius: float) -> bool:
	return pos.distance_to(center) <= radius


func _move_deadzone() -> float:
	return maxf(10.0, _joy_r * 0.12)


func _update_move(pos: Vector2) -> void:
	var delta := pos - _joy_origin
	var dist := delta.length()
	if dist < _move_deadzone():
		move_vector = Vector2.ZERO
		_knob_pos = _joy_origin
		return
	var dir := delta / dist
	var clamped := minf(dist, _joy_r)
	# 반경을 넘겨 끌면 기준점도 따라가므로 멀리 끌어도 같은 거리로 방향을 바꿀 수 있다.
	if dist > _joy_r:
		var shift := dir * (dist - _joy_r)
		if _held_actions.has(_move_index) or _mouse_dash or _mouse_ult:
			_action_origin += shift
		else:
			_joy_origin += shift
	_knob_pos = _joy_origin + dir * clamped
	move_vector = dir * (clamped / _joy_r)


func _toggle_pause() -> void:
	if overlay != null and overlay.has_method("toggle_pause"):
		_reset()
		Audio.play_click()
		overlay.toggle_pause()


func _stick_opacity(base: Vector2) -> float:
	if not is_instance_valid(player) or _ui_scale <= 0.0:
		return 1.0
	# 입력 원점과 무관하게 화면 안쪽으로 보정된 스틱 그림만 흐리게 한다.
	var point := _ui_offset + base * _ui_scale
	var body: Rect2 = player.sprite_screen_rect()
	var gap := point.distance_to(point.clamp(body.position, body.end))
	var reach := _joy_r * _ui_scale
	if gap <= reach * 0.8:
		return 0.0
	if is_instance_valid(_hud):
		gap = minf(gap, _hud.warning_distance(point))
	return smoothstep(reach * 0.8, reach * 1.25, gap)


func _draw() -> void:
	if not active:
		return
	draw_set_transform(_ui_offset, 0.0, Vector2(_ui_scale, _ui_scale))
	if is_instance_valid(player) and player.input_device != Player.TOUCH:
		_draw_pause()
		return
	var character_color := CharacterData.color(Game.selected_character)
	var contrast := Settings.high_contrast_enabled()
	var ready_dash := true
	var can_queue := false
	var queued_dash := false
	var dash_ratio := 1.0
	var ult_ratio := 0.0
	if player != null and is_instance_valid(player):
		ready_dash = player.dash_cd <= 0.0
		queued_dash = player.has_queued_dash()
		can_queue = not ready_dash and player.dash_cd <= Player.DASH_BUFFER
		dash_ratio = 1.0 - clampf(player.dash_cd / maxf(0.01, player.dash_cd_max), 0.0, 1.0)
		ult_ratio = clampf(player.ultimate_charge / maxf(0.01, player.ultimate_max), 0.0, 1.0)

	# 터치 기준은 그대로 두고 화면 가장자리에서 그림만 안쪽으로 옮긴다.
	var inset := Vector2.ONE * (_joy_r + 12.0)
	var base := _joy_origin.clamp(inset, Vector2(_design.x - inset.x, _stick_bottom - _joy_r))
	var knob := base + (_knob_pos - _joy_origin) * ((_joy_r - _joy_k) / _joy_r)
	var steering := not move_vector.is_zero_approx()
	var opacity := _stick_opacity(base) * (1.0 if steering or contrast else 0.54)
	draw_circle(base, _joy_r, Color(0.012, 0.025, 0.045, 0.58 * opacity))
	draw_arc(base, _joy_r, 0.0, TAU, 64, Color(1, 1, 1, opacity) if contrast else Color(0.82, 0.9, 1.0, 0.52 * opacity), 2.0, true)
	draw_arc(base, _joy_r - 10.0, 0.0, TAU, 64, Color(0.82, 0.9, 1.0, 0.14 * opacity), 1.0, true)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var p1 := base + Vector2.from_angle(a) * (_joy_r - 14.0)
		var p2 := base + Vector2.from_angle(a) * (_joy_r - 4.0)
		draw_line(p1, p2, Color(0.82, 0.9, 1.0, 0.22 * opacity), 1.0, true)
	draw_circle(knob, _joy_k, Color(0.82, 0.94, 1.0, 0.18 * opacity))
	draw_circle(knob, _joy_k - 4.0, Color(0.82, 0.94, 1.0, 0.42 * opacity))
	draw_arc(knob, _joy_k - 4.0, 0.0, TAU, 32, Color(1, 1, 1, opacity if contrast else 0.58 * opacity), 2.0, true)
	if steering:
		var direction := move_vector.angle()
		draw_arc(base, _joy_r - 3.0, direction - 0.48, direction + 0.48, 20,
			Color(Color.WHITE if contrast else UIKit.MINT, opacity), 5.0, true)
	if queued_dash or _dash_requested:
		var aim: Vector2 = player.queued_dash_direction(move_vector) if queued_dash else _dash_direction
		if aim.is_zero_approx():
			aim = move_vector if move_vector.length() > 0.1 else player.look_dir
		_draw_dash_arrow(base, aim.normalized(), Color.WHITE if contrast else UIKit.GOLD_L)

	# 조준 중에는 방향 확정을 기다리고, 예약 후에는 실제 발동 방향을 표시한다.
	var aiming := is_aiming_dash()
	var timing := dash_window and (ready_dash or can_queue) and not queued_dash and not aiming
	var dash_color := Color(0.48, 0.94, 0.86) if ready_dash else Color(0.35, 0.48, 0.56)
	if can_queue or queued_dash:
		dash_color = Color(1.0, 0.85, 0.42)
	if contrast and (ready_dash or can_queue):
		dash_color = Color.WHITE
	var dash_fill := Color(0.03, 0.11, 0.12, 0.72) if not _dash_down else Color(0.10, 0.30, 0.28, 0.82)
	draw_circle(_dash_c, _dash_r, dash_fill)
	draw_arc(_dash_c, _dash_r, 0.0, TAU, 48,
		Color(dash_color.r, dash_color.g, dash_color.b, 0.55 if ready_dash else 0.28), 3.0, true)
	draw_arc(_dash_c, _dash_r + 6.0, -PI * 0.5, -PI * 0.5 + TAU * dash_ratio, 40,
		Color(dash_color.r, dash_color.g, dash_color.b, 0.85), 3.0, true)
	if timing:
		_draw_evade_window(_dash_c, _dash_r, dash_color)
	var caption := ""
	if aiming:
		caption = "조준 중"
	elif queued_dash:
		caption = "예약됨"
	elif can_queue:
		caption = "예약 가능"
	elif timing:
		caption = "회피"
	elif not ready_dash:
		caption = "%.1f" % (ceilf(player.dash_cd * 10.0) / 10.0)
	var dash_size := Vector2.ONE * _dash_r * (1.0 if caption.is_empty() else 0.82)
	var dash_center := _dash_c if caption.is_empty() else _dash_c - Vector2(0, _dash_r * 0.2)
	draw_texture_rect(preload("res://assets/art/ui/icon_dash.png"),
		Rect2(dash_center - dash_size * 0.5, dash_size), false, Color.WHITE if ready_dash or can_queue else Color.GRAY)
	if not caption.is_empty():
		_draw_center_text(caption, _dash_c + Vector2(0, _dash_r * 0.46),
			maxi(12, roundi((19.0 if caption.length() <= 3 else 14.0) * _text_scale)), dash_color if can_queue or timing else Color.WHITE)

	# Ultimate
	var ult_ready := ult_ratio >= 1.0
	var ult_color := Color.WHITE if contrast else character_color.lerp(Color.WHITE, 0.2)
	var ult_fill := Color(0.08, 0.07, 0.02, 0.75) if not ult_ready else Color(0.23, 0.18, 0.05, 0.88)
	if _ult_down:
		ult_fill = Color(0.36, 0.28, 0.08, 0.9)
	draw_circle(_ult_c, _ult_r, ult_fill)
	draw_arc(_ult_c, _ult_r, 0.0, TAU, 48,
		Color(ult_color.r, ult_color.g, ult_color.b, 0.5 if ult_ready else 0.25), 3.0, true)
	draw_arc(_ult_c, _ult_r + 6.0, -PI * 0.5, -PI * 0.5 + TAU * ult_ratio, 40,
		Color(ult_color.r, ult_color.g, ult_color.b, 0.9), 3.0, true)
	var ult_size := Vector2.ONE * _ult_r * 0.88
	draw_texture_rect(preload("res://assets/art/ui/icon_ultimate.png"),
		Rect2(_ult_c - ult_size * Vector2(0.5, 0.72), ult_size), false, Color.WHITE if ult_ready else Color.GRAY)
	var charge := ultimate_note
	if ultimate_window and ult_ready:
		_draw_evade_window(_ult_c, _ult_r, Color.WHITE if contrast else UIKit.GOLD_L)
		charge = "무적"
	elif charge.is_empty():
		charge = "준비" if ult_ready else "%d%%" % floori(ult_ratio * 100.0)
	if not ult_ready and is_instance_valid(player) and ultimate_note.is_empty():
		var remaining: int = player.ultimate_kills_left()
		if _ult_down or remaining <= 5:
			charge = "%d킬 남음" % remaining
	_draw_center_text(charge, _ult_c + Vector2(0, 20 * _text_scale),
		maxi(12, roundi((16.0 if charge.length() <= 4 else 13.0) * _text_scale)), UIKit.GOLD_L if ult_ready and not contrast else Color.WHITE)

	if ready_dash and _dash_glow > 0.0:
		_draw_ready_ring(_dash_c, _dash_r, dash_color, _dash_glow)
	if ult_ready and _ult_glow > 0.0:
		_draw_ready_ring(_ult_c, _ult_r, ult_color, _ult_glow)
	match guide_action:
		Settings.LEARN_MOVE:
			_highlight_control(base, _joy_r, "이동")
		Settings.LEARN_DASH:
			_highlight_control(_dash_c, _dash_r, "대시")
		Settings.LEARN_ULT:
			_highlight_control(_ult_c, _ult_r, "궁극기")

	_draw_pause()


func _draw_ready_ring(center: Vector2, radius: float, tint: Color, remaining: float) -> void:
	var strength := remaining / 0.36
	var spread := 8.0 * (1.0 - strength) * Settings.motion_scale_value()
	draw_arc(center, radius + 8.0 + spread, 0.0, TAU, 48, Color(tint, strength * Settings.flash_scale_value()), 4.0, true)


func _draw_evade_window(center: Vector2, radius: float, tint: Color) -> void:
	# 색이나 점멸 없이도 회피 가능한 기술을 구분하도록 네 방향에 짧은 호를 더한다.
	for i in 4:
		var angle := (i + 0.5) * PI * 0.5
		draw_arc(center, radius + 12.0, angle - 0.33, angle + 0.33, 10, UIKit.INK, 8.0, true)
		draw_arc(center, radius + 12.0, angle - 0.33, angle + 0.33, 10, tint, 4.0, true)


func _draw_pause() -> void:
	draw_circle(_pause_c, _pause_r, Color(0.02, 0.03, 0.05, 0.58))
	draw_arc(_pause_c, _pause_r, 0.0, TAU, 32, Color(0.82, 0.9, 1.0, 0.35), 2.0, true)
	draw_rect(Rect2(_pause_c + Vector2(-12, -14), Vector2(8, 28)), Color(0.9, 0.94, 1.0, 0.95))
	draw_rect(Rect2(_pause_c + Vector2(4, -14), Vector2(8, 28)), Color(0.9, 0.94, 1.0, 0.95))


func _draw_dash_arrow(center: Vector2, direction: Vector2, tint: Color) -> void:
	var tip := center + direction * (_joy_r - 4.0)
	var back := tip - direction * (16.0 * _touch_scale)
	var wing := direction.orthogonal() * (10.0 * _touch_scale)
	var points := PackedVector2Array([back + wing, tip, back - wing])
	draw_polyline(points, UIKit.INK, 8.0 * _touch_scale, true)
	draw_polyline(points, tint, 4.0 * _touch_scale, true)


func _highlight_control(center: Vector2, radius: float, text: String) -> void:
	draw_arc(center, radius + 8.0, 0.0, TAU, 64, UIKit.GOLD_L, 3.0, true)
	var caption := Vector2(center.x, maxf(16.0, center.y - radius - 27.0))
	draw_rect(Rect2(caption - Vector2(42, 14), Vector2(84, 28)), Color(0.04, 0.06, 0.13, 0.94))
	_draw_center_text(text, caption, 17, UIKit.GOLD_L)


func _draw_center_text(text: String, center: Vector2, size: int, color: Color) -> void:
	var width := 140.0
	var pos := Vector2(center.x - width * 0.5, center.y + size * 0.35)
	draw_string(_font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_CENTER, width, size,
		Color(0, 0, 0, 0.6))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)
