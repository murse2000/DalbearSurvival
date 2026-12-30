extends Node2D

## 이동 경로의 충돌과 탄환별 잔상 및 윤곽을 처리한다.

var friendly := true
var player
var manager
var velocity := Vector2.ZERO
var base_damage := 0.0
var base_weapon_id := ""
var hits_left := 1
const ORB_RADIUS := 11.0
const ORB_LIFETIME := 5.0
const INCOMING_WINDOW := 1.5
const TRAIL_POINTS := 7
const TRAIL_DURATION := 0.2
var radius := ORB_RADIUS
var color := Color(1, 1, 1)
var life := 2.0
var age := 0.0
var dead := false
var _hit_ids := {}
var _contacts: Array = []
var _variant := "orb"
var _incoming_alert := false
var attacker := ""
var attack := "탄환"
var _sprite: Sprite2D
var _glow: Sprite2D
var _trail: Line2D
var _outline: Node2D
static var _add_mat: CanvasItemMaterial
static var _trail_curve: Curve
static var _gradients := {}
var _initial_rotation := 0.0
var _trail_growing := false
var _glow_size := 0.5


static func _trail_gradient(key: String, head: Color, tail: Color) -> Gradient:
	if not _gradients.has(key):
		var grad := Gradient.new()
		grad.set_color(0, head)
		grad.set_color(1, tail)
		_gradients[key] = grad
	return _gradients[key]


func _ready() -> void:
	# 탄환마다 달라지는 궤적과 색상 선택만 개별로 관리한다.
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_trail_curve = Curve.new()
		_trail_curve.add_point(Vector2(0.0, 1.0))
		_trail_curve.add_point(Vector2(0.6, 0.55))
		_trail_curve.add_point(Vector2(1.0, 0.12))
	_trail = Line2D.new()
	_trail.z_as_relative = false
	_trail.z_index = 2
	_trail.width = 5.0
	_trail.width_curve = _trail_curve
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.material = _add_mat
	add_child(_trail)

	_glow = Sprite2D.new()
	_glow.texture = preload("res://assets/art/fx/glow_green.png")
	_glow.scale = Vector2.ONE * 0.5
	_glow.modulate = Color(1, 1, 1, 0.4)
	_glow.material = _add_mat
	# 모바일에서는 아군의 발광 효과를 생략한다.
	_glow.visible = not OS.has_feature("mobile")
	add_child(_glow)

	_sprite = Sprite2D.new()
	add_child(_sprite)
	_sprite.z_index = 1

func setup_friendly(p, m, pos: Vector2, vel: Vector2, damage: float, pierce: int) -> void:
	player = p
	manager = m
	global_position = pos
	velocity = vel
	base_damage = damage
	hits_left = pierce + 1
	friendly = true
	life = 1.8
	color = Color(1.0, 0.86, 0.5)
	_sprite.texture = preload("res://assets/art/fx/moon_bolt.png")
	_sprite.scale = Vector2.ONE * 1.05
	_sprite.modulate = Color.WHITE
	_glow.modulate = Color(1.0, 0.85, 0.45, 0.4)
	_glow.scale = Vector2.ONE * 0.5
	_trail.gradient = _trail_gradient("friendly", Color(1.0, 0.86, 0.52, 0.62), Color(1.0, 0.7, 0.3, 0.0))
	_initial_rotation = velocity.angle()
	_sprite.rotation = _initial_rotation
	_build_trail()


func setup_enemy(pos: Vector2, vel: Vector2, damage: float, p, variant: String, enemy_manager) -> void:
	_incoming_alert = false
	manager = enemy_manager
	_variant = variant
	# 잔상은 뒤에 남기고 회피할 탄체와 윤곽만 전면에 표시한다.
	_sprite.z_as_relative = false
	_sprite.z_index = 21
	_outline = Node2D.new()
	_outline.z_as_relative = false
	_outline.z_index = 22
	_outline.draw.connect(_draw_enemy_outline)
	add_child(_outline)
	player = p
	global_position = pos
	velocity = vel
	base_damage = damage
	friendly = false
	life = ORB_LIFETIME
	_sprite.texture = preload("res://assets/art/fx/orb_acid.png") if variant == "acid" else preload("res://assets/art/fx/orb.png")
	Settings.changed.connect(_apply_enemy_style)
	_apply_enemy_style()
	_build_trail()


func _build_trail() -> void:
	# 등속 직선 탄환의 잔상은 로컬 좌표에 한 번만 만들고 초기 길이만 늘린다.
	_trail.hide()
	if velocity.is_zero_approx():
		return
	_trail_growing = true
	_trail.rotation = velocity.angle()
	var length := velocity.length() * TRAIL_DURATION
	for i in TRAIL_POINTS:
		_trail.add_point(Vector2(-length * i / (TRAIL_POINTS - 1), 0.0))


func _update_flight_art() -> void:
	if _trail_growing and age > 0.0:
		_trail.scale.x = minf(1.0, age / TRAIL_DURATION)
		if not _trail.visible:
			_trail.show()
		_trail_growing = age < TRAIL_DURATION
	if manager != null and not manager.field_effects_visible(global_position):
		return
	var motion := Settings.animation_scale_value()
	_sprite.rotation = _initial_rotation + age * 9.0 * motion
	if _glow.visible:
		_glow.scale = Vector2.ONE * (_glow_size + sin(age * 18.0) * 0.06 * motion)


func _apply_enemy_style() -> void:
	var acid := _variant == "acid"
	var mode := Settings.colorblind_mode()
	if mode in ["deuteranopia", "protanopia"]:
		# Orange/cyan stay separable when red-green discrimination is reduced.
		color = Color(0.2, 0.9, 1.0) if acid else Color(1.0, 0.62, 0.12)
	elif mode == "tritanopia":
		color = Color(0.45, 1.0, 0.5) if acid else Color(1.0, 0.45, 0.82)
	else:
		color = Color(0.55, 1.0, 0.6) if acid else Color(0.9, 0.45, 1.0)
	_sprite.scale = Vector2.ONE * (1.45 if Settings.high_contrast_enabled() else 1.2)
	var sprite_tint := Color.WHITE if mode == "off" else color
	if Settings.high_contrast_enabled():
		sprite_tint = sprite_tint.lightened(0.28)
	_sprite.modulate = sprite_tint
	_glow.modulate = Color(color.r, color.g, color.b, 0.8 if Settings.high_contrast_enabled() else 0.4)
	_glow_size = 0.72 if Settings.high_contrast_enabled() else 0.45
	_glow.scale = Vector2.ONE * _glow_size
	_glow.visible = true
	var key := ("acid_" if acid else "orb_") + mode
	if mode != "off":
		_trail.gradient = _trail_gradient(key, Color(color, 0.72), Color(color * 0.45, 0.0))
	elif acid:
		_trail.gradient = _trail_gradient(key, Color(0.5, 1.0, 0.55, 0.55), Color(0.2, 0.7, 0.4, 0.0))
	else:
		_trail.gradient = _trail_gradient(key, Color(0.85, 0.5, 1.0, 0.55), Color(0.55, 0.2, 0.9, 0.0))
	_trail.width = 7.0 if Settings.high_contrast_enabled() else 4.5
	_outline.queue_redraw()


func _draw_enemy_outline() -> void:
	# 외곽선은 회전하지 않아 색상에 관계없이 산성탄과 일반탄을 구분할 수 있다.
	var contrast := Settings.high_contrast_enabled()
	var reach := radius + (6.0 if contrast else 2.0)
	var ink := Color(0.12, 0.04, 0.18, 0.95)
	var rim := Color.WHITE if contrast else color.lightened(0.36)
	var width := 2.5 if contrast else 1.5
	if _variant == "acid":
		var diamond := PackedVector2Array([Vector2.UP * reach, Vector2.RIGHT * reach,
			Vector2.DOWN * reach, Vector2.LEFT * reach, Vector2.UP * reach])
		_outline.draw_polyline(diamond, ink, width + 3.0)
		_outline.draw_polyline(diamond, rim, width)
	else:
		_outline.draw_arc(Vector2.ZERO, reach, 0.0, TAU, 20, ink, width + 3.0)
		_outline.draw_arc(Vector2.ZERO, reach, 0.0, TAU, 20, rim, width)


func flight_state(enemy_slots: Dictionary) -> Dictionary:
	var hits: Array[int] = []
	for id in _hit_ids:
		if enemy_slots.has(id):
			hits.append(enemy_slots[id])
	var state := {
		"position": global_position, "velocity": velocity, "age": age, "damage": base_damage,
		"friendly": friendly, "weapon": base_weapon_id, "variant": _variant,
		"attacker": attacker, "attack": attack,
		"hits_left": hits_left, "hits": hits,
	}
	if _incoming_alert:
		state["incoming_alert"] = true
	return state


func restore_flight(state: Dictionary, owner_player, enemy_manager, slots: Dictionary) -> void:
	var damage := maxf(0.0, float(state.get("damage", 0.0)))
	if state.get("friendly", false):
		base_weapon_id = String(state.get("weapon", ""))
		var pierce := maxi(0, int(state.get("hits_left", 1)) - 1)
		setup_friendly(owner_player, enemy_manager, state["position"], state["velocity"], damage, pierce)
		var hits = state.get("hits", [])
		if hits is Array:
			for slot in hits:
				if slots.has(slot):
					_hit_ids[slots[slot].get_instance_id()] = true
	else:
		setup_enemy(state["position"], state["velocity"], damage, owner_player, String(state.get("variant", "orb")), enemy_manager)
		_incoming_alert = state.get("incoming_alert", false) == true
		attacker = String(state.get("attacker", ""))
		attack = String(state.get("attack", "산성탄" if _variant == "acid" else "탄환"))
	age = clampf(float(state.get("age", 0.0)), 0.0, life)
	_update_flight_art()


static func _first_contact(offset: Vector2, step: Vector2, reach: float) -> float:
	# 상대 이동 경로가 충돌 원에 처음 들어오는 프레임 비율을 구한다.
	var gap := offset.length_squared() - reach * reach
	if gap <= 0.0:
		return 0.0
	var approach := -offset.dot(step)
	if approach <= 0.0:
		return INF
	var discriminant := approach * approach - step.length_squared() * gap
	if discriminant < 0.0:
		return INF
	var fraction := gap / (approach + sqrt(discriminant))
	return fraction if fraction <= 1.0 else INF


static func contact_after(offset: Vector2, step: Vector2, reach: float, delay: float, duration: float) -> float:
	if delay >= duration:
		return INF
	var start := delay / duration
	var hit := _first_contact(offset + step * start, step * (1.0 - start), reach)
	return start + hit * (1.0 - start)


static func player_contact(target_player, origin: Vector2, travel: Vector2, reach: float, delta: float, duration: float, delay := 0.0) -> float:
	var start := maxf(delay, target_player.frame_guard)
	if start >= duration or target_player.invuln > 0.0:
		return INF
	# 대시 구간을 빼고 무적 종료부터 탄환 소멸 또는 돌진 종료까지의 상대 경로만 사용한다.
	var fraction := start / duration
	var first: Vector2 = origin + travel * fraction - target_player.position_at_hit(delta - start)
	var last: Vector2 = origin + travel - target_player.position_at_hit(delta - duration)
	# 벽과의 충돌 순서를 비교할 수 있도록 전체 이동 구간 기준으로 환산한다.
	return fraction + _first_contact(first, last - first, reach) * (1.0 - fraction)


static func incoming_after_launch(origin: Vector2, vel: Vector2, target_player, enemy_manager, delay: float, window := INF) -> float:
	# 발사 직후와 같은 범위에서만 예측해 탄환이 생성될 때 경고가 끊기지 않게 한다.
	var horizon := minf(INCOMING_WINDOW, window - delay)
	var guard := maxf(0.0, float(target_player.invuln) - delay)
	if guard >= horizon:
		return INF
	return delay + _orb_contact_time(origin, vel, target_player, enemy_manager, horizon, guard)


func collect_incoming(screen: Rect2, camera: Transform2D, cues: Array[Dictionary], local_window: float, preview: bool) -> float:
	if friendly or dead or is_queued_for_deletion():
		return INF
	var horizon := minf(life - age, INCOMING_WINDOW)
	var guard := float(player.invuln)
	if guard >= horizon:
		if not preview:
			_incoming_alert = false
		return INF
	var point := camera * global_position
	# 화면 밖에서 경고한 탄환은 화면에 진입해도 충돌 경로를 벗어날 때까지 추적한다.
	var local_only := not _incoming_alert and screen.has_point(point)
	if local_only:
		horizon = minf(horizon, local_window)
		if guard >= horizon:
			return INF
	var seconds := _orb_contact_time(global_position, velocity, player, manager, horizon, guard)
	# 화면 안 탄환은 반환한 시간으로 달곰 둘레와 경고음을 갱신하고 정지 메뉴에서만 설명을 붙인다.
	if not preview:
		_incoming_alert = not local_only and is_finite(seconds)
	if is_finite(seconds) and (preview or not local_only):
		cues.append({"point": point, "seconds": seconds, "attack": "산성탄" if _variant == "acid" else "탄환"})
	return seconds


static func _orb_contact_time(origin: Vector2, vel: Vector2, target_player, enemy_manager, horizon: float, guard: float) -> float:
	var target: Vector2 = target_player.global_position + GameData.PLAYER_PROJECTILE_TARGET
	# 무적 종료 시에도 겹치는 탄환은 그 시점부터 피격될 수 있다.
	var step := vel * (horizon - guard)
	var hit := _first_contact(origin + vel * guard - target, step, ORB_RADIUS + float(target_player.radius) + GameData.PLAYER_PROJECTILE_PADDING)
	if hit == INF:
		return INF
	# 달곰까지의 구간만 조회한다. 동시에 닿으면 실제 탄환처럼 엄폐물이 먼저 막는다.
	var seconds := guard + (horizon - guard) * hit
	return seconds if orb_cover_fraction(origin, vel * seconds, enemy_manager) == INF else INF


static func _ordered_contacts(candidates: Array, origin: Vector2, path: Vector2, body_radius: float, wall_time: float, ignored: Dictionary) -> void:
	# 조준과 실제 관통 모두 적의 표면에 먼저 닿는 순서로 계산한다. 동시 충돌은 엄폐물이 우선한다.
	var count := 0
	for i in candidates.size():
		var enemy = candidates[i]
		if ignored.has(enemy.get_instance_id()):
			continue
		var entry := _first_contact(origin - enemy.global_position, path, body_radius + enemy.radius)
		if entry < wall_time:
			candidates[count] = {"enemy": enemy, "fraction": entry}
			count += 1
	if count < candidates.size():
		candidates.resize(count)
	if count > 1:
		candidates.sort_custom(func(a, b):
			if a.fraction == b.fraction:
				return a.enemy.get_instance_id() < b.enemy.get_instance_id()
			return a.fraction < b.fraction)


static func predicted_hits(origin: Vector2, path: Vector2, enemy_manager, limit: int) -> Array:
	var wall_time := orb_cover_fraction(origin, path, enemy_manager)
	var hits: Array = enemy_manager.query_segment(origin, origin + path * minf(1.0, wall_time), ORB_RADIUS)
	_ordered_contacts(hits, origin, path, ORB_RADIUS, wall_time, {})
	if hits.size() > limit:
		hits.resize(limit)
	return hits


static func can_hit_before_cover(origin: Vector2, path: Vector2, enemy, enemy_manager, covered := {}, pierce := 0) -> bool:
	var hit := _first_contact(origin - enemy.global_position, path, ORB_RADIUS + enemy.radius)
	# 실제 충돌 처리와 같이 동시에 닿으면 엄폐물이 먼저 막는다.
	if not is_finite(hit) or hit >= orb_cover_fraction(origin, path, enemy_manager):
		return false
	# 앞선 탄환이 맡은 적만으로 관통을 모두 소모하는 방향은 보조 조준에서 제외한다.
	for blocker in covered:
		var entry := _first_contact(origin - blocker.global_position, path, ORB_RADIUS + blocker.radius)
		if entry < hit or (entry == hit and blocker.get_instance_id() < enemy.get_instance_id()):
			if pierce <= 0:
				return false
			pierce -= 1
	return true


static func orb_cover_fraction(origin: Vector2, path: Vector2, enemy_manager) -> float:
	return cover_fraction(origin, path, enemy_manager, ORB_RADIUS)


static func cover_fraction(origin: Vector2, path: Vector2, enemy_manager, body_radius: float, allow_exit := false) -> float:
	# 탄환과 돌진 모두 이동체의 가장자리가 엄폐물에 처음 닿는 위치를 사용한다.
	var center := origin + path * 0.5
	var reach := body_radius + path.length() * 0.5
	var first := INF
	for wall in enemy_manager.projectile_obstacles(center, reach):
		if not is_instance_valid(wall) or wall.dead:
			continue
		var bound: float = reach + wall.radius
		if center.distance_squared_to(wall.global_position) > bound * bound:
			continue
		var offset: Vector2 = origin - wall.global_position
		if allow_exit and offset.dot(path) >= 0.0:
			continue
		first = minf(first, _first_contact(offset, path, body_radius + wall.radius))
	return first


func _process(delta: float) -> void:
	if dead:
		return
	var remaining := life - age
	if remaining <= 0.0:
		queue_free()
		return
	# 수명이 프레임 중간에 끝나도 그 지점까지의 충돌은 처리한다.
	var travel_time := minf(delta, remaining)
	age += travel_time
	var previous_position := global_position
	global_position += velocity * travel_time
	_update_flight_art()

	var step := global_position - previous_position
	var center := previous_position + step * 0.5
	var search_radius := radius + step.length() * 0.5
	var wall_time := INF
	var wall
	if manager != null:
		for obstacle in manager.projectile_obstacles(center, search_radius):
			if not is_instance_valid(obstacle) or obstacle.dead:
				continue
			var bound: float = search_radius + obstacle.radius
			if center.distance_squared_to(obstacle.global_position) > bound * bound:
				continue
			var entry := _first_contact(previous_position - obstacle.global_position, step, radius + obstacle.radius)
			if entry < wall_time:
				wall_time = entry
				wall = obstacle

	if friendly and manager != null:
		manager.query_circle_into(center, search_radius, _contacts)
		_ordered_contacts(_contacts, previous_position, step, radius, wall_time, _hit_ids)
		for contact in _contacts:
			var enemy = contact.enemy
			if not is_instance_valid(enemy) or enemy.dead:
				continue
			var id: int = enemy.get_instance_id()
			if _hit_ids.has(id):
				continue
			_hit_ids[id] = true
			var roll: Dictionary = player.roll_damage(base_damage)
			# 관통탄은 접촉 순서대로 처리하되 한 타격에서 파생된 연계까지 함께 정산한다.
			manager.begin_attack()
			enemy.take_damage(roll["damage"], roll["crit"], previous_position, 110.0, GameData.weapon_element(base_weapon_id), base_weapon_id)
			manager.finish_attack()
			FX.hit(enemy.global_position + Vector2(0, -8), color, roll["crit"])
			Audio.play("hit", randf_range(0.9, 1.15), -9.0)
			hits_left -= 1
			if hits_left <= 0 or not Game.running:
				global_position = previous_position + step * float(contact.fraction)
				_die()
				return
	elif not friendly:
		if player != null and is_instance_valid(player) and not player.dead:
			var origin := previous_position - GameData.PLAYER_PROJECTILE_TARGET
			var hit_radius: float = radius + float(player.radius) + GameData.PLAYER_PROJECTILE_PADDING
			var fraction := player_contact(player, origin, global_position - previous_position, hit_radius, delta, travel_time)
			if fraction < wall_time and player.take_damage(base_damage, attacker, attack, -velocity):
				global_position = previous_position.lerp(global_position, fraction)
				_die()
				return

	if is_instance_valid(wall) and not wall.dead:
		global_position = previous_position + step * wall_time
		wall.take_damage(base_damage * (1.0 if friendly else 0.55), global_position, not friendly)
		_die()
		return
	if age >= life or absf(global_position.x) > GameData.ARENA_HALF + 60.0 or absf(global_position.y) > GameData.ARENA_HALF + 60.0:
		queue_free()


func _die() -> void:
	if dead:
		return
	dead = true
	FX.hit(global_position, color, false)
	queue_free()
