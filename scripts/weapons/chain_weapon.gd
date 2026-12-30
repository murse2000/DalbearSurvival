extends WeaponBase

## Nebula Chain: lightning leaps through packs, with multiple branches at
## higher levels. Every link gets a jagged arc and a small impact flare.

const CHAIN_COLOR := Color(0.55, 0.94, 1.0)
const CHAIN_REACH := 600.0
const CIRCUIT_REACH := 620.0


func weapon_id() -> String:
	return "chain"


# 첫 줄기는 가까운 적을 막고, 추가 줄기는 사거리 안의 보스를 우선한다.
static func chain_paths(manager, start: Vector2, stats: Dictionary, reach: float) -> Array:
	var candidates: Array = manager.query_circle(start, reach)
	var paths := []
	var used := {}
	for branch in int(stats.chains):
		var first = null
		if branch > 0:
			for major in [Game.boss, Game.miniboss]:
				if is_instance_valid(major) and candidates.has(major) and not used.has(major):
					first = major
					break
		if first == null:
			first = _closest_unused(candidates, start, used)
		if first == null:
			break
		used[first] = true
		paths.append([first])

	# 한 줄기가 주변 대상을 독점하지 않도록 한 번에 한 칸씩 뻗는다.
	for step in range(1, int(stats.jumps)):
		var extended := false
		for path in paths:
			if path.size() != step:
				continue
			var pos: Vector2 = path.back().global_position
			var next = _closest_unused(manager.query_circle(pos, stats.range), pos, used)
			if next != null:
				path.append(next)
				used[next] = true
				extended = true
		if not extended:
			break
	return paths


static func _closest_unused(candidates: Array, pos: Vector2, used: Dictionary):
	var best = null
	var distance := INF
	for enemy in candidates:
		if used.has(enemy):
			continue
		var d := pos.distance_squared_to(enemy.global_position)
		if d < distance:
			distance = d
			best = enemy
	return best


static func circuit_heal(stats: Dictionary, hits: int) -> float:
	return minf(hits * float(stats["heal"]), float(stats["max_heal"]))


static func target_count(manager, start: Vector2, stats: Dictionary, reach: float) -> int:
	var total := 0
	for path in chain_paths(manager, start, stats, reach):
		total += path.size()
	return total


func _fire_chain(reach: float, tint: Color) -> int:
	var start := origin()
	var hits := 0
	for path in chain_paths(player.manager, start, data, reach):
		var points: Array = [start]
		for enemy in path:
			# 앞선 연쇄나 엄폐물 폭발로 사라진 대상은 피해와 회복에서 제외한다.
			if not is_instance_valid(enemy) or enemy.dead or not enemy.targetable:
				continue
			var falloff := GameData.chain_damage_factor(points.size() - 1)
			var damage := float(data.damage) * falloff
			var roll: Dictionary = player.roll_damage(damage)
			points.append(enemy.global_position)
			enemy.take_damage(roll.damage, roll.crit, start, 85.0, element(), base_weapon_id)
			player.manager.damage_obstacles_circle(points.back(), 22.0, damage * 0.6)
			hits += 1
		if points.size() > 1:
			FX.chain_lightning(points, tint)
	return hits


func tick(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	if _fire_chain(CHAIN_REACH, CHAIN_COLOR) == 0:
		timer = 0.22
		return
	FX.flash(Color(0.45, 0.8, 1.0), 0.06, 0.18)
	FX.screen_shock(0.28, 0.014, 0.20, CHAIN_COLOR)
	FX.shake(3.8, 0.2)
	if int(data["chains"]) >= 3:
		FX.speed_lines(0.22, CHAIN_COLOR)
	Audio.play("chain", randf_range(0.96, 1.06), -5.0)
	timer = _next_interval(timer, cooldown())
