extends WeaponBase

## 엄폐물에 가리지 않은 가까운 적을 조준하고, 빗나가는 보조탄은 다른 적에게 배분한다.
const REACH := 460.0
const MUZZLE_OFFSET := 14.0
const BOLT := preload("res://scripts/projectile.gd")

var _side := 1.0


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	state["side"] = _side
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	_side = -1.0 if state.get("side") == -1.0 else 1.0


func weapon_id() -> String:
	return "moon_shot"


func tick(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var o := origin()
	var directions := aim_volley(player.manager, o, data, _side)
	if directions.is_empty():
		timer = 0.18
		return
	for d in directions:
		player.manager.spawn_player_projectile(
			o + d * MUZZLE_OFFSET,
			d * float(data["speed"]),
			float(data["damage"]),
			int(data["pierce"]),
			player, base_weapon_id
		)
	_side = -_side
	var dir := directions[0]
	FX.muzzle(o + dir * 24.0, dir.angle(), Color(1.0, 0.86, 0.52))
	Audio.play("shoot", randf_range(0.94, 1.06), -4.0)
	FX.shake(0.8, 0.07)
	timer = _next_interval(timer, cooldown())


static func preview_role(manager, o: Vector2, stats: Dictionary, weapon) -> String:
	var side: float = weapon._side if is_instance_valid(weapon) else 1.0
	var hits := {}
	var directions := aim_volley(manager, o, stats, side, hits)
	if not hits.is_empty():
		return "탄도 내 %d명" % hits.size()
	if not directions.is_empty():
		var muzzle := o + directions[0] * MUZZLE_OFFSET
		if is_finite(BOLT.orb_cover_fraction(muzzle, directions[0] * (REACH - MUZZLE_OFFSET), manager)):
			return "엄폐물 조준"
	return ""


static func aim_volley(manager, o: Vector2, stats: Dictionary, side: float, preview = null) -> PackedVector2Array:
	var directions := PackedVector2Array()
	var target = manager.nearest(o, REACH)
	if target == null:
		return directions
	var covered: Dictionary = {} if preview == null else preview
	var pierce := int(stats["pierce"])
	var dir: Vector2 = o.direction_to(target.global_position)
	if dir.is_zero_approx():
		dir = Vector2.DOWN
	if not _covers(manager, o, dir, target, pierce):
		# 모두 가려졌으면 원래 방향을 유지해 길을 막는 장애물을 파괴한다.
		var alternate := _alternate_target(manager, o, covered, target, pierce)
		if alternate != null:
			target = alternate
			dir = o.direction_to(target.global_position)
	var count := int(stats["count"])
	for i in count:
		var a := 0.0 if i == 0 else deg_to_rad(8.0) * (side if i == 1 else -side)
		var d := dir.rotated(a)
		if i > 0 and not _covers(manager, o, d, target, pierce):
			var alternate := _alternate_target(manager, o, covered, target, pierce)
			if alternate != null:
				d = o.direction_to(alternate.global_position)
		directions.append(d)
		# 전투에서는 다음 탄을 배분할 때만, 미리보기에서는 마지막 탄까지 집계한다.
		if i + 1 < count or preview != null:
			for hit in BOLT.predicted_hits(o + d * MUZZLE_OFFSET, d * (REACH - MUZZLE_OFFSET), manager, 1 + pierce):
				covered[hit.enemy] = true
	return directions


static func _covers(manager, start: Vector2, direction: Vector2, enemy, pierce: int, covered := {}) -> bool:
	var muzzle := start + direction * MUZZLE_OFFSET
	return BOLT.can_hit_before_cover(muzzle, direction * (REACH - MUZZLE_OFFSET), enemy,
		manager, covered, pierce)


static func _alternate_target(manager, start: Vector2, covered: Dictionary, primary, pierce: int) -> Node2D:
	var best := REACH * REACH
	var aim: Node2D
	for enemy in manager.enemies:
		if not is_instance_valid(enemy) or enemy == primary or enemy.dead or not enemy.targetable:
			continue
		var offset: Vector2 = enemy.global_position - start
		var distance := offset.length_squared()
		if distance >= best or offset.is_zero_approx() or covered.has(enemy):
			continue
		if _covers(manager, start, offset.normalized(), enemy, pierce, covered):
			best = distance
			aim = enemy
	return aim
