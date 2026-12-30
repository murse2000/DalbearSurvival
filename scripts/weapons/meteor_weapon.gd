extends WeaponBase

## 발사 당시의 유성 단계와 위치를 유지하고, 착탄과 추가 폭발을 전투 시간에 맞춰 처리한다.

const METEOR_COLOR := Color(1.0, 0.58, 0.25)
const GALAXY_COLOR := Color(0.86, 0.58, 1.0)
var pending: Array[Dictionary] = []


func weapon_id() -> String:
	return "meteor"


func tick(delta: float) -> void:
	if not pending.is_empty():
		_advance_meteors(delta)
		if not Game.running:
			return
	_fire_volley(delta)


func _fire_volley(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var targets: Array[Vector2] = player.manager.meteor_targets(origin(), data, false)
	if targets.is_empty():
		timer = 0.22
		return
	for i in targets.size():
		_schedule(targets[i], i * 0.08)
	Audio.play("meteor_fall", randf_range(0.96, 1.04), -7.0)
	FX.screen_shock(0.18, 0.006, 0.10, METEOR_COLOR)
	timer = _next_interval(timer, cooldown())


func _schedule(p: Vector2, delay: float) -> void:
	var evolved := weapon_id() == "galaxy_meteor"
	var wait := delay + (0.36 if evolved else 0.34)
	_mark_impact(p, float(data["radius"]), wait, evolved)
	pending.append({"point": p, "remaining": wait, "level": level, "evolved": evolved, "burst": false})


func _mark_impact(point: Vector2, radius: float, wait: float, evolved: bool) -> void:
	var tint := GALAXY_COLOR if evolved else METEOR_COLOR
	FX.rune(point, tint, radius, wait, 0.6 if evolved else 0.62)
	FX.ring(point, tint, radius, wait, "halo")


func _advance_meteors(delta: float) -> void:
	# 한 프레임에 여러 착탄과 후속 폭발이 겹쳐도 실제 예약 순서대로 처리한다.
	while not pending.is_empty() and Game.running:
		var next := 0
		for i in range(1, pending.size()):
			if pending[i]["remaining"] < pending[next]["remaining"]:
				next = i
		var shot := pending[next]
		var step := minf(delta, float(shot["remaining"]))
		for entry in pending:
			entry["remaining"] -= step
		delta -= step
		if shot["remaining"] > 0.0:
			return
		var evolved := bool(shot["evolved"])
		var stats := GameData.weapon_stats("galaxy_meteor" if evolved else "meteor", shot["level"])
		var burst := bool(shot["burst"])
		# 적중으로 보상 선택이나 저장이 발생하기 전에 다음 상태를 확정한다.
		if not burst and stats["burn_damage"] > 0.0:
			shot["burst"] = true
			shot["remaining"] = 0.38 if evolved else 0.34
		else:
			pending.remove_at(next)
		_resolve_meteor(shot["point"], stats, evolved, burst)


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	state["pending"] = pending.duplicate(true)
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	restore_meteors(state)


func restore_meteors(state: Variant) -> void:
	if not state is Dictionary:
		return
	var cooldown_left = state.get("timer")
	if cooldown_left is float and is_finite(cooldown_left):
		# 저장 전에 이미 강화 배율을 반영했으므로 복구 시 남은 시간을 다시 줄이지 않는다.
		timer = clampf(cooldown_left, 0.0, float(GameData.weapon_stats("meteor", 1)["cooldown"]) * maxf(1.0, player.cooldown_mult))
	var shots = state.get("pending")
	if not shots is Array:
		return
	for shot in shots:
		if not shot is Dictionary:
			continue
		var point = shot.get("point")
		var wait = shot.get("remaining")
		var lv = shot.get("level")
		var evolved = shot.get("evolved")
		var burst = shot.get("burst")
		if not point is Vector2 or not point.is_finite() or not wait is float or not is_finite(wait):
			continue
		if not lv is int or not evolved is bool or not burst is bool:
			continue
		if evolved and weapon_id() != "galaxy_meteor":
			continue
		if lv < 1 or lv > (1 if evolved else player.weapon_levels["meteor"]) or wait < 0.0 or wait > 0.65:
			continue
		# 같은 시각의 다른 타격 도중 저장되면 아직 처리하지 않은 착탄도 0초일 수 있다.
		var stats := GameData.weapon_stats("galaxy_meteor" if evolved else "meteor", lv)
		if burst and stats["burn_damage"] <= 0.0:
			continue
		pending.append(shot.duplicate())
		if wait == 0.0:
			continue
		if burst:
			FX.ring(point, GALAXY_COLOR if evolved else METEOR_COLOR, float(stats["radius"]) * 0.9, wait, "halo")
		else:
			_mark_impact(point, float(stats["radius"]), wait, evolved)


func _resolve_meteor(p: Vector2, stats: Dictionary, _evolved: bool, burst: bool) -> void:
	var radius := float(stats["radius"])
	if burst:
		_burn(p, radius, float(stats["burn_damage"]))
		return
	var damage := float(stats["damage"])
	var gold := Color(1.0, 0.84, 0.45)
	FX.laser_fx(p + Vector2(0, -520), p, gold, 24.0)
	FX.explosion(p, METEOR_COLOR, 0.9)
	FX.ring(p, METEOR_COLOR, radius, 0.45)
	FX.ring(p, gold, radius * 0.72, 0.35, "halo")
	FX.particles(p, "spark", METEOR_COLOR, 16, 0.55, 40, 250, 0.34, 180,
		Vector2(0, -40), true, 320)
	FX.particles(p, "smoke", Color(0.9, 0.35, 0.16), 8, 0.7, 20, 80, 0.5, 180,
		Vector2(0, -18), true, 160)
	FX.flash(Color(1.0, 0.55, 0.22), 0.045, 0.15)
	FX.shake(4.5, 0.22)
	FX.screen_shock(0.24, 0.012, 0.12, METEOR_COLOR)
	player.manager.damage_circle(p, radius, damage, 190.0, player, element(), base_weapon_id)
	Audio.play("meteor_hit", randf_range(0.94, 1.06), -4.0)


func _burn(p: Vector2, radius: float, burn: float) -> void:
	if not is_inside_tree() or not Game.running or not is_instance_valid(player):
		return
	player.manager.damage_circle(p, radius * 0.9, burn, 35.0, player, element(), base_weapon_id)
	FX.ring(p, Color(1.0, 0.35, 0.12), radius * 0.72, 0.35)
	FX.particles(p, "smoke2", Color(1.0, 0.42, 0.16), 10, 0.6, 20, 80, 0.4, 180,
		Vector2(0, -26), true, 140)
