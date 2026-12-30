extends Sprite2D

var _turn := false
var _id := ""
var _elapsed := 0.0
var _greeting := 0.0
var _turn_steps := 0
var _camp_slot := 0
const GREETING_TIME := 0.56


func setup(id: String, center: Vector2, zoom: float, sheet: String = "") -> void:
	_id = id
	texture = load(CharacterData.sheet(id) if sheet.is_empty() else sheet)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = 4
	vframes = 5
	position = center
	scale = Vector2.ONE * zoom
	set_process(false)


func setup_companion(data: Dictionary, center: Vector2, zoom: float) -> void:
	setup(data["id"], center, zoom, data["sheet"])
	if data["kind"] == "heal":
		var moon := Sprite2D.new()
		moon.texture = load(data["icon"])
		moon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		moon.scale = Vector2.ONE * 0.4
		moon.position = Vector2(14, -12)
		add_child(moon)


func animate(active: bool, turn: bool) -> void:
	_turn = turn
	_turn_steps = 0
	material = null
	_elapsed = 0.0
	_greeting = 0.0
	offset = Vector2.ZERO
	frame = 0
	flip_h = false
	set_process(active)


func greet() -> void:
	if Settings.animation_scale_value() > 0.0:
		if _camp_slot != 0:
			_elapsed = 0.0
			rotation = 0.0
		material = null
		_greeting = GREETING_TIME


func rest_at_camp(slot: int) -> void:
	_camp_slot = slot
	_elapsed = slot * 2.3
	set_process(true)


func _rest_pose(motion: float) -> void:
	# 짧게 산책한 뒤 원래 자리에서 하품하고 기지개를 켠다.
	var t := fmod(_elapsed, 13.0)
	var side := 1 if _camp_slot % 2 == 0 else -1
	var walk := t > 3.0 and t < 5.0
	var stretch := sin(PI * (t - 8.0) / 1.4) if t > 8.0 and t < 9.4 else 0.0
	if walk:
		var direction := side if t < 4.0 else -side
		_face(1 if direction > 0 else 7, int(t * 6.0) % 4)
		offset = Vector2(roundf(side * 5.0 * motion * sin(PI * (t - 3.0) * 0.5)), 0.0)
	else:
		_face(0, 1 if stretch > 0.4 else 0)
		offset = Vector2(0, -roundf(stretch * 1.5 * motion))
	rotation = side * stretch * motion * 0.10
	if stretch > 0.2:
		material = CharacterData.face_material(CharacterData.Face.YAWN)
	elif fmod(t, 4.0) < 0.12 * motion:
		material = CharacterData.face_material(CharacterData.Face.BLINK)
	else:
		material = null


func _process(delta: float) -> void:
	var motion := Settings.animation_scale_value()
	if motion <= 0.0:
		if _elapsed > 0.0 or _greeting > 0.0:
			material = null
			_greeting = 0.0
			offset = Vector2.ZERO
			rotation = 0.0
			_elapsed = 0.0
			if _turn_steps == 0:
				_face(0, 0)
		return
	if _greeting > 0.0:
		# 준비 동작 뒤 각 친구의 특성에 맞춰 인사하고 정면으로 돌아온다.
		_greeting = maxf(0.0, _greeting - delta)
		var phase := 1.0 - _greeting / GREETING_TIME
		var hop := clampf((phase - 0.18) / 0.7, 0.0, 1.0)
		var active := hop > 0.0 and hop < 1.0
		var expression := CharacterData.Face.SMILE
		var arc := sin(PI * hop)
		var lift := 3.0 * arc
		var shift := 0.0
		var direction := 0
		match _id:
			"star":
				expression = CharacterData.Face.SPARK
				lift = 3.0 * absf(sin(TAU * hop))
			"frost":
				lift = -2.0 * arc
			"ember":
				expression = CharacterData.Face.SPARK
				direction = 1 if active else 0
				shift = 2.0 * arc
			"shade":
				expression = CharacterData.Face.FOCUS
				direction = (7 if hop < 0.5 else 1) if active else 0
				shift = -2.0 * sin(TAU * hop)
		if active != (material != null):
			material = CharacterData.face_material(expression) if active else null
		if phase < 0.18:
			lift = -sin(PI * phase / 0.18)
		offset = (Vector2(shift, -lift) * motion).round()
		_face(direction, (1 if hop < 0.5 else 3) if active else 0)
		return
	_elapsed += delta * motion
	if _camp_slot != 0:
		_rest_pose(motion)
		return
	var phase_time := fmod(_elapsed, 4.0)
	if _turn_steps == 0 and _turn:
		# 두 걸음씩 걷고 다음 방향으로 돌아선다.
		var step := int(_elapsed * 8.0) % 64
		var direction := step >> 3
		_face(direction, step % 4)
	elif _turn_steps == 0:
		# 로비에서는 정면으로 쉬다가 가끔 두 발을 번갈아 든다.
		frame = mini(4, int(phase_time * 6.0)) % 4
	# 수동 회전 중에도 얼굴이 보이는 방향에서만 눈을 깜박인다.
	# 저감 모드에서 보행이 느려져도 눈을 감는 시간은 0.12초로 유지한다.
	var blinking := frame < 12 and phase_time >= 1.68 and phase_time < 1.68 + 0.12 * motion
	if blinking != (material != null):
		material = CharacterData.face_material(CharacterData.Face.BLINK) if blinking else null


func turn_once() -> void:
	var state := turn_state()
	_set_turn((state.x + 1) % 8, (state.y + 1) % 8)


func turn_state() -> Vector2i:
	var row := frame >> 2
	return Vector2i(8 - row if flip_h else row, _turn_steps)


func restore_turn(state: Vector2i) -> void:
	if state.y > 0:
		_set_turn(state.x, state.y)


func _set_turn(direction: int, steps: int) -> void:
	_greeting = 0.0
	offset = Vector2.ZERO
	material = null
	_turn_steps = steps
	# 한 바퀴 뒤에는 마지막 방향에서 자동 보행을 이어간다.
	_elapsed = float(direction) if steps == 0 and Settings.animation_scale_value() > 0.0 else 0.0
	_face(direction, 0)


func _face(direction: int, step: int) -> void:
	flip_h = direction > 4
	frame = mini(direction, 8 - direction) * 4 + step
