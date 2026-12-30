extends Node2D

## 경험치와 하트의 이동, 획득 판정 및 소멸 예고를 처리한다.

const LIFETIME := 90.0
const EXPIRY_WARNING := 10.0
const FULL_SPEED_AGE := 2.0
const COLLECT_RADIUS := 16.0
const TARGET_OFFSET := Vector2(0, -10)
# 아이템은 발보다 위에 있는 획득 기준점이 실제로 닿을 수 있는 범위 안에 둔다.
const DROP_MIN := TARGET_OFFSET - Vector2.ONE * GameData.PLAYER_LIMIT
const DROP_MAX := TARGET_OFFSET + Vector2.ONE * GameData.PLAYER_LIMIT
const DROP_RADIUS := 8.0

var kind := "xp"
var value := 1
var player
var velocity := Vector2.ZERO
var age := 0.0
var settle := 0.0
var attracted := false
var dead := false
var _sprite: Sprite2D
var _glow: Sprite2D
var _seed := 0.0
var _trail_timer := 0.0
var _previous_target := Vector2.ZERO
var _spawn_frame := 0
var _needs_landing := true
var _expiry_seconds := 0
var _partial_expiry := false
var _manual_heart := false
var _motion_time := 0.0
static var _add_mat: CanvasItemMaterial
var _earlier_gems: Array = []


func _ready() -> void:
	z_as_relative = true
	_seed = randf() * 10.0
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow = Sprite2D.new()
	_glow.z_index = -2
	_glow.material = _add_mat
	_glow.scale = Vector2.ONE * 0.5
	add_child(_glow)
	_sprite = Sprite2D.new()
	add_child(_sprite)


func setup(p, pos: Vector2, k: String, v: int, toss: Vector2) -> void:
	player = p
	_spawn_frame = Engine.get_process_frames()
	if is_instance_valid(player):
		_previous_target = player.global_position + TARGET_OFFSET
	kind = k
	value = v
	global_position = pos.clamp(DROP_MIN, DROP_MAX)
	velocity = toss
	settle = 0.28
	if kind == "heart":
		add_to_group("healing_drops")
		_sprite.texture = load("res://assets/art/fx/heart.png")
		Settings.changed.connect(queue_redraw)
		queue_redraw()
		_glow.texture = load("res://assets/art/fx/glow_gold.png")
		_glow.modulate = Color(1.0, 0.4, 0.4, 0.45)
	else:
		_glow.texture = load("res://assets/art/fx/glow_green.png")
		_refresh_gem()
	_glow.scale = Vector2.ONE * (0.55 if kind == "heart" else 0.5)
	LightRig.make_receiver(_sprite, 0.65)


func _refresh_gem() -> void:
	var variant := 2 if value >= 8 else (1 if value >= 3 else 0)
	_sprite.texture = load("res://assets/art/fx/gem_%d.png" % variant)
	_sprite.scale = Vector2.ONE * (1.15 if variant == 2 else 1.0)
	_glow.modulate = [
		Color(0.5, 0.8, 1.0, 0.4),
		Color(0.5, 1.0, 0.7, 0.4),
		Color(0.8, 0.55, 1.0, 0.55),
	][variant]


func can_group_xp() -> bool:
	return (kind == "xp" and not dead and not attracted and age >= FULL_SPEED_AGE
			and settle <= 0.0 and not _needs_landing and not is_queued_for_deletion())


func group_xp(gems: Array) -> void:
	# 가장 최근 보석의 시계로 옮겨도 각 조각의 남은 수명은 바뀌지 않는다.
	for i in range(1, gems.size()):
		var other = gems[i]
		var offset := float(other.age) - age
		var latest_value := int(other.value)
		for part in other._earlier_gems:
			_earlier_gems.append([float(part[0]) - offset, part[1]])
			latest_value -= int(part[1])
		_earlier_gems.append([LIFETIME - offset, latest_value])
		value += other.value
		other.dead = true
		other.queue_free()
	_earlier_gems.sort_custom(func(a, b): return a[0] > b[0])
	_refresh_gem()
	_update_expiry_warning()


func save_drop_state() -> Dictionary:
	var state := {
		"kind": kind, "value": value, "position": global_position,
		"velocity": velocity, "age": age, "settle": settle, "attracted": attracted,
	}
	if not _needs_landing:
		state["landed"] = true
	if not _earlier_gems.is_empty():
		state["earlier_gems"] = _earlier_gems.duplicate(true)
	return state


func restore_drop_state(state: Dictionary) -> void:
	age = clampf(float(state.get("age", 0.0)), 0.0, LIFETIME)
	settle = clampf(float(state.get("settle", 0.0)), 0.0, 0.28)
	attracted = bool(state.get("attracted", false))
	_needs_landing = not state.get("landed", false)
	if state.has("earlier_gems"):
		_restore_group(state["earlier_gems"])
	# 복귀 메뉴에서 전투가 멈춰 있어도 획득 범위와 소멸 시계를 먼저 표시한다.
	if kind == "heart":
		_update_heart_attraction(player.global_position + TARGET_OFFSET)
	_update_expiry_warning()


func _restore_group(entries: Variant) -> void:
	if kind != "xp" or not entries is Array:
		return
	var remaining := value
	var latest := LIFETIME
	for entry in entries:
		if not entry is Array or entry.size() != 2 or not entry[0] is float or not entry[1] is int:
			return
		if not is_finite(entry[0]) or entry[0] < 0.0 or entry[0] > latest or entry[1] <= 0 or entry[1] >= remaining:
			return
		remaining -= entry[1]
		latest = entry[0]
	_earlier_gems = entries.duplicate(true)
	# 만료된 조각 때문에 묶음 전체의 소멸 시계가 초기화되지 않도록 한다.
	if not attracted:
		while not _earlier_gems.is_empty() and _earlier_gems.back()[0] <= age:
			value -= int(_earlier_gems.pop_back()[1])
		_refresh_gem()


func _land() -> void:
	# 이어하기에서는 장애물 복원이 끝난 첫 전투 프레임에 착지 위치를 정한다.
	if is_instance_valid(player.manager):
		var clear: Vector2 = player.manager.resolve_obstacles(global_position, DROP_RADIUS)
		global_position = clear.clamp(DROP_MIN, DROP_MAX)
	velocity = Vector2.ZERO
	_needs_landing = false


func _update_heart_attraction(target: Vector2) -> bool:
	# 조금만 다쳤을 때는 직접 밟아 사용하고, 위급하거나 소멸 직전이면 자동으로 끌어온다.
	var manual: bool = LIFETIME - age > EXPIRY_WARNING and player.prefers_manual_heart()
	var magnet: bool = player.hp < player.max_hp and not manual
	var show_range: bool = manual and global_position.distance_squared_to(target) <= player.pickup_radius * player.pickup_radius
	if show_range != _manual_heart:
		_manual_heart = show_range
		queue_redraw()
	# 다른 하트나 기술로 먼저 회복했다면 이동 중인 여분의 하트도 바닥에 남긴다.
	if not magnet and attracted:
		attracted = false
		velocity = Vector2.ZERO
		_needs_landing = true
	return magnet


func _process(delta: float) -> void:
	if dead or not is_instance_valid(player) or player.dead or not Game.running:
		return
	var target: Vector2 = player.global_position + TARGET_OFFSET
	var can_collect: bool = kind != "heart" or player.hp < player.max_hp
	var magnet := kind != "heart" or _update_heart_attraction(target)
	if _needs_landing and settle <= 0.0 and not attracted:
		_land()
	var drop_start := global_position
	var start := drop_start - _previous_target
	_previous_target = target
	# 한 프레임에 여러 조각이 만료돼도 흡인 범위에 먼저 닿은 조각은 남긴다.
	var old_value := value
	if not attracted:
		while true:
			var deadline := LIFETIME if _earlier_gems.is_empty() else float(_earlier_gems.back()[0])
			if age + delta < deadline:
				break
			if magnet and settle <= 0.0 and age < deadline and delta > 0.0:
				var cutoff := minf(1.0, (deadline - age) / delta)
				if _crossed_pickup_range(start, drop_start, player.pickup_radius, cutoff):
					attracted = true
					break
			if _earlier_gems.is_empty():
				dead = true
				queue_free()
				return
			value -= int(_earlier_gems.pop_back()[1])
	if value != old_value:
		_refresh_gem()
	# 초기 가속 이후에는 이동 중인 보상과 묶음 내부의 소멸 시계를 함께 멈춘다.
	if not attracted:
		age += delta
	elif age < FULL_SPEED_AGE:
		age = minf(FULL_SPEED_AGE, age + delta)
	if settle > 0.0:
		var flight := minf(settle, delta)
		settle -= flight
		var decay := exp(-flight * 9.0)
		global_position = (global_position + velocity * ((1.0 - decay) / 9.0)).clamp(DROP_MIN, DROP_MAX)
		velocity *= decay
		# 낙하 중 대시로 스친 보상도 착지 시간이 끝나면 따라오게 한다.
		if magnet and not attracted:
			attracted = _crossed_pickup_range(start, drop_start, player.pickup_radius)
	elif magnet and (attracted or _crossed_pickup_range(start, drop_start, player.pickup_radius)):
		attracted = true
		var dir := (target - global_position).normalized()
		var speed_now: float = minf(1050.0, 260.0 + age * 420.0)
		velocity = velocity.lerp(dir * speed_now, 1.0 - exp(-delta * 11.0))
		global_position = (global_position + velocity * delta).clamp(DROP_MIN, DROP_MAX)
	elif magnet and player.pickup_radius >= COLLECT_RADIUS:
		# 흡인 범위에도 닿지 않은 보석은 더 작은 획득 범위를 다시 검사하지 않는다.
		can_collect = false

	if can_collect:
		# 대시나 빠른 흡인으로 한 프레임 안에 획득 범위를 통과하는 경우도 포함한다.
		if _crossed_pickup_range(start, drop_start):
			_collect()
			return

	if kind == "heart" or value >= 8 or _expiry_seconds > 0:
		_update_expiry_warning()
	# 흡인 중 수명 시계가 멈춰도 떠오르는 연출은 이어진다.
	_motion_time += delta
	if is_instance_valid(player.manager) and not player.manager.field_effects_visible(global_position):
		return
	var motion := Settings.animation_scale_value()
	_sprite.position.y = sin(_motion_time * 4.2 + _seed) * 2.2 * motion - 2.0
	_sprite.rotation = sin(_motion_time * 2.6 + _seed) * 0.22 * motion
	_glow.position.y = _sprite.position.y
	_glow.scale = Vector2.ONE * (0.5 + sin(_motion_time * 3.4 + _seed) * 0.06 * motion)
	_glow.modulate.a = 0.42 + sin(_motion_time * 3.0 + _seed) * 0.12 * motion

	if kind != "heart" and value >= 8 and attracted:
		_trail_timer -= delta
		if _trail_timer <= 0.0:
			_trail_timer = 0.12
			FX.particles(global_position + Vector2(0, -4), "star",
				Color(0.75, 0.6, 1.0), 1, 0.28, 10, 40, 0.2, 180, Vector2.ZERO, true, 120)


func _update_expiry_warning() -> void:
	var seconds := 0
	var partial := false
	if not attracted and (kind == "heart" or value >= 8):
		var deadline := LIFETIME
		if not _earlier_gems.is_empty():
			deadline = float(_earlier_gems.back()[0])
			partial = deadline < LIFETIME
		if deadline - age <= EXPIRY_WARNING:
			seconds = ceili(deadline - age)
	if seconds != _expiry_seconds or partial != _partial_expiry:
		_expiry_seconds = seconds
		_partial_expiry = partial
		queue_redraw()


func _crossed_pickup_range(start: Vector2, drop_start: Vector2, reach: float = COLLECT_RADIUS, cutoff := 1.0) -> bool:
	var finish := global_position - _previous_target
	# 생성되기 전 지나온 경로는 새로 떨어진 보상에 적용하지 않는다.
	if player.dash_path.is_empty() or _spawn_frame == Engine.get_process_frames():
		return _segment_in_range(start, finish if cutoff == 1.0 else start.lerp(finish, cutoff), reach)
	var previous := 0.0
	for point: Vector3 in player.dash_path:
		if point.z <= previous:
			continue
		var relative := drop_start.lerp(global_position, point.z) - Vector2(point.x, point.y) - TARGET_OFFSET
		if cutoff <= point.z:
			return _segment_in_range(start, start.lerp(relative, (cutoff - previous) / (point.z - previous)), reach)
		if _segment_in_range(start, relative, reach):
			return true
		start = relative
		previous = point.z
	# 대시가 끝난 후 남은 시간에는 걷기 경로를 따라간다.
	return _segment_in_range(start, start.lerp(finish, (cutoff - previous) / (1.0 - previous)), reach)


func _segment_in_range(start: Vector2, finish: Vector2, reach: float) -> bool:
	# 먼 보석은 경로의 경계 상자만으로 제외한다.
	if minf(start.x, finish.x) > reach or maxf(start.x, finish.x) < -reach:
		return false
	if minf(start.y, finish.y) > reach or maxf(start.y, finish.y) < -reach:
		return false
	var nearest := finish
	if not start.is_equal_approx(finish):
		nearest = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, finish)
	return nearest.length_squared() <= reach * reach


func _draw() -> void:
	if _manual_heart:
		var edge := Color.WHITE if Settings.high_contrast_enabled() else Color("ffadb4")
		for i in 4:
			var angle := PI * 0.5 * i
			draw_arc(Vector2.ZERO, COLLECT_RADIUS, angle - 0.38, angle + 0.38, 6, Color("301b35"), 4.0)
			draw_arc(Vector2.ZERO, COLLECT_RADIUS, angle - 0.38, angle + 0.38, 6, edge, 2.0)
	if kind == "heart" and Settings.high_contrast_enabled():
		# 중심의 하트와 소멸 시계 바깥에 회복 표식을 붙인다.
		draw_rect(Rect2(7, -26, 15, 15), Color("301b35"))
		draw_rect(Rect2(13, -24, 3, 11), Color.WHITE)
		draw_rect(Rect2(9, -20, 11, 3), Color.WHITE)
	if _expiry_seconds <= 0:
		return
	# 일부만 사라지는 묶음은 반원, 전체가 사라지는 보상은 원으로 표시한다.
	var tint := Color.WHITE if Settings.high_contrast_enabled() else Color("ffdd82")
	var center := Vector2(0, -2)
	var step := (PI if _partial_expiry else TAU) / EXPIRY_WARNING
	var start := -PI if _partial_expiry else -PI * 0.5
	for i in int(EXPIRY_WARNING):
		var angle := start + step * i
		var end := angle + step * 0.78
		draw_arc(center, 16.0, angle, end, 4, Color("301b35"), 5.0)
		if i < _expiry_seconds:
			draw_arc(center, 16.0, angle, end, 4, tint, 2.5)


func _collect() -> void:
	if dead:
		return
	dead = true
	player.collect(value, kind)
	queue_free()
