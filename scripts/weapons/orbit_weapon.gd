extends WeaponBase

const PROJECTILE := preload("res://scripts/projectile.gd")

## 위성이나 칼날 여러 개가 한 대상에 닿아도 무기별 재타격 간격을 유지한다.
var angle := 0.0
var hit_times := {}
var _next_cleanup := 0.0
var _interval := 0.0
var _frame_start := 0.0
var _orbit_contacts := {}
var _cover_contacts := {}
var _candidates: Array = []
var _rotation_step := 0.0


static func orbit_center(pos: Vector2) -> Vector2:
	return pos + Vector2(0, -14)


func inherit_evolution(previous: WeaponBase) -> void:
	angle = previous.get("angle")
	combat_time = previous.combat_time
	hit_times = previous.get("hit_times").duplicate()
	if previous.data.has("wave_cd"):
		set("wave_cd", previous.get("wave_cd"))
	super.inherit_evolution(previous)
	_place_orbit()


func adjust_cooldowns(previous: Dictionary, factor: float) -> void:
	for key in ["chain_cd", "wave_cd"]:
		if data.has(key) and previous.has(key):
			set(key, float(get(key)) * factor * float(data[key]) / float(previous[key]))
	var ratio := factor * float(data["hit_cd"]) / float(previous["hit_cd"])
	for id in hit_times:
		var elapsed := combat_time - float(hit_times[id])
		hit_times[id] = combat_time - elapsed * ratio


func _begin_orbit(delta: float) -> void:
	_frame_start = combat_time - delta
	_rotation_step = float(data["spin"]) * delta
	angle = fposmod(angle + _rotation_step, TAU)
	_interval = float(data["hit_cd"]) * float(player.cooldown_mult)
	if combat_time >= _next_cleanup:
		_next_cleanup = combat_time + 1.0
		for id in hit_times.keys():
			if _frame_start - float(hit_times[id]) >= _interval:
				hit_times.erase(id)


func _contact_fraction(target: Node2D, reach: float, start: Vector2, finish: Vector2,
		begin: float, end: float) -> float:
	var id := target.get_instance_id()
	var ready := float(hit_times.get(id, -INF)) + _interval
	if ready > end:
		return INF
	# 재타격 대기가 풀리기 전에 지나간 궤적은 제외하고 실제 접촉 시각부터 다시 센다.
	var limit := reach + float(target.get("radius"))
	var hit := 1.0
	if ready < end and end > begin:
		hit = PROJECTILE.contact_after(start - target.global_position, finish - start,
				limit, maxf(0.0, ready - begin), end - begin)
	elif finish.distance_squared_to(target.global_position) > limit * limit:
		return INF
	return hit


func _advance_orbit(delta: float, nodes: Array, reach: float, tint: Color, scale_fx: float, db: float) -> void:
	_begin_orbit(delta)
	_place_orbit(nodes)
	var pivot := orbit_center(player.movement_start)
	var fraction := 0.0
	# 대시가 꺾일 때마다 회전과 이동을 같은 시각에 맞춘다.
	for sample: Vector3 in player.dash_path:
		if sample.z <= fraction:
			continue
		var next := orbit_center(Vector2(sample.x, sample.y))
		_sweep_orbit(pivot, next, fraction, sample.z, nodes, reach, tint, scale_fx, db)
		pivot = next
		fraction = sample.z
	if fraction < 1.0:
		_sweep_orbit(pivot, orbit_center(player.global_position), fraction, 1.0, nodes, reach, tint, scale_fx, db)


func _sweep_orbit(from: Vector2, to: Vector2, first: float, last: float, nodes: Array,
		reach: float, tint: Color, scale_fx: float, db: float) -> void:
	# 한 구간 안에서 같은 대상의 재타격 대기가 다시 끝나지 않도록 나눈다.
	var duration := (last - first) * (combat_time - _frame_start)
	var steps := maxi(1, ceili(maxf((last - first) * _rotation_step / 0.25, duration / _interval)))
	var pivot := from
	var begin := lerpf(_frame_start, combat_time, first)
	var start_turn := (first - 1.0) * _rotation_step
	for i in steps:
		var t := float(i + 1) / steps
		var phase := lerpf(first, last, t)
		var end := lerpf(_frame_start, combat_time, phase)
		var next := from.lerp(to, t)
		var turn := (phase - 1.0) * _rotation_step
		_orbit_contacts.clear()
		_cover_contacts.clear()
		for node: Node2D in nodes:
			var start := pivot + node.position.rotated(start_turn)
			var finish := next + node.position.rotated(turn)
			var middle := start.lerp(finish, 0.5)
			var search := reach + start.distance_to(finish) * 0.5
			var nearby: Array = player.manager.projectile_obstacles(middle, search)
			_collect_contacts(nearby, _cover_contacts, reach, start, finish, begin, end)
			player.manager.query_circle_into(middle, search, _candidates)
			_collect_contacts(_candidates, _orbit_contacts, reach, start, finish, begin, end)
		# 수집이 끝난 뒤에 피해를 적용해 파괴된 엄폐물이 탐색 중 목록에서 빠지지 않게 한다.
		for obj in _cover_contacts:
			if obj.dead:
				continue
			var contact: Vector3 = _cover_contacts[obj]
			hit_times[obj.get_instance_id()] = lerpf(begin, end, contact.z)
			obj.take_damage(float(data.damage), Vector2(contact.x, contact.y))
		for enemy in _orbit_contacts:
			if enemy.dead or not Game.running:
				continue
			var contact: Vector3 = _orbit_contacts[enemy]
			hit_times[enemy.get_instance_id()] = lerpf(begin, end, contact.z)
			var center := pivot.lerp(next, contact.z)
			var direction := Vector2(contact.x, contact.y) - center
			var roll: Dictionary = player.roll_damage(float(data.damage))
			var blade := base_weapon_id == "blades"
			enemy.take_damage(roll.damage, roll.crit, center, 105.0 if blade else 150.0, element(), base_weapon_id)
			FX.slash(enemy.global_position + Vector2(0, -8), direction.angle() + PI * 0.5, tint, scale_fx)
			Audio.play("hit", randf_range(1.0, 1.16) if blade else randf_range(0.95, 1.15), db)
		pivot = next
		begin = end
		start_turn = turn


func _collect_contacts(targets: Array, contacts: Dictionary, reach: float, start: Vector2,
		finish: Vector2, begin: float, end: float) -> void:
	for target in targets:
		if not is_instance_valid(target) or target.dead:
			continue
		var hit := _contact_fraction(target, reach, start, finish, begin, end)
		if hit == INF or (contacts.has(target) and contacts[target].z <= hit):
			continue
		# 기록할 값은 접촉점과 구간 내 최초 접촉 비율이다.
		var point := start.lerp(finish, hit)
		contacts[target] = Vector3(point.x, point.y, hit)


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	state["angle"] = fposmod(angle, TAU)
	var recent := {}
	var interval := float(data["hit_cd"]) * float(player.cooldown_mult)
	for id in hit_times:
		var elapsed := combat_time - float(hit_times[id])
		if slots.has(id) and elapsed < interval:
			recent[slots[id]] = elapsed
	state["recent"] = recent
	for key in ["chain_cd", "wave_cd"]:
		if data.has(key):
			state[key] = get(key)
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	var phase = state.get("angle")
	if phase is float and is_finite(phase):
		angle = fposmod(phase, TAU)
	for key in ["chain_cd", "wave_cd"]:
		var remaining = state.get(key)
		if data.has(key) and remaining is float and is_finite(remaining):
			set(key, maxf(0.0, remaining))
	hit_times.clear()
	var recent = state.get("recent")
	if recent is Dictionary:
		for slot in recent:
			var elapsed = recent[slot]
			if slots.has(slot) and elapsed is float and is_finite(elapsed) and elapsed >= 0.0:
				hit_times[slots[slot].get_instance_id()] = combat_time - elapsed
	_place_orbit()


func _place_orbit(nodes: Array = []) -> void:
	# 정지된 강화 화면에서도 피해 판정을 실행하지 않고 위치만 맞춘다.
	if nodes.is_empty():
		nodes = get("sprites" if base_weapon_id == "satellite" else "blades")
	for i in nodes.size():
		var a := angle + TAU * float(i) / float(nodes.size())
		nodes[i].position = Vector2.from_angle(a) * float(data["radius"])
		nodes[i].rotation = a + PI * 0.5
