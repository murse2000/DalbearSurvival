extends WeaponBase

## 월광 포격은 사거리 내 보스와 달곰 근처의 적에게 폭격을 나누어 배치한다.

const WINDUP := 0.38
const RUNE_COLOR := Color(1.0, 0.86, 0.45)
var _pending: Array[Dictionary] = []


func weapon_id() -> String:
	return "moon_barrage"


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	state["pending"] = _pending.duplicate(true)
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	var shots = state.get("pending")
	if not shots is Array:
		return
	for entry in shots:
		if not entry is Dictionary:
			continue
		var point = entry.get("point")
		var delay = entry.get("remaining")
		if point is Vector2 and point.is_finite() and delay is float and delay > 0.0 and delay <= WINDUP:
			_schedule(point, delay)


func _schedule(point: Vector2, delay: float) -> void:
	_pending.append({"point": point, "remaining": delay})
	FX.rune(point, RUNE_COLOR, float(data["radius"]), delay, 0.55)
	FX.ring(point, RUNE_COLOR, float(data["radius"]), delay)


func tick(delta: float) -> void:
	# 한 차례 포격의 모든 지점은 같은 시각에 착탄한다. 첫 타격이 보스를 쓰러뜨려도 끝까지 처리한다.
	while not _pending.is_empty() and _pending[0]["remaining"] <= delta:
		var delay := float(_pending[0]["remaining"])
		player.manager.begin_attack()
		while not _pending.is_empty() and _pending[0]["remaining"] == delay:
			var shot: Dictionary = _pending.pop_front()
			_strike(shot["point"])
		player.manager.finish_attack()
		if not Game.running:
			return
	for shot in _pending:
		shot["remaining"] -= delta
	timer -= delta
	if timer > 0.0:
		return
	var targets: Array[Vector2] = player.manager.evolved_volley_targets(origin(), float(data.reach), data)
	if targets.is_empty():
		timer = 0.25
		return
	for p in targets:
		_schedule(p, WINDUP)
	Audio.play("laser", 0.8, -7.0)
	timer = _next_interval(timer, cooldown())


func _strike(p: Vector2) -> void:
	if not is_inside_tree() or not Game.running or not is_instance_valid(player):
		return
	FX.laser_fx(p + Vector2(0, -430), p, Color(1.0, 0.92, 0.62), 38.0)
	FX.explosion(p, Color(1.0, 0.84, 0.42), 0.85)
	player.manager.damage_circle(p, float(data["radius"]), float(data["damage"]), 120.0, player, element(), base_weapon_id)
	Audio.play("pulse", 0.8, -4.0)
