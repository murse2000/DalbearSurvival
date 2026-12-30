extends WeaponBase

## Evolved Pulse: a gravity well pulls enemies in, then collapses.
## Requires Pulse 6 + Alloy Skin 3.

var pulling := false
var pull_timer := 0.0
var pull_pos := Vector2.ZERO
var well: Sprite2D
var well_rotation := 0.0


func weapon_id() -> String:
	return "gravity_collapse"


func cooldown() -> float:
	return GameData.gravity_wait(player.cooldown_mult)


func adjust_cooldowns(previous: Dictionary, factor: float) -> void:
	if pulling or timer <= 0.0:
		return
	# 진화 직전에는 펄스의 남은 비율을, 이후 강화 때는 폭발 후 대기의 남은 비율을 옮긴다.
	var old_mult := float(player.cooldown_mult) / factor
	var old_wait := GameData.gravity_wait(old_mult) if previous.has("pull_time") else float(previous["cooldown"]) * old_mult
	timer *= cooldown() / old_wait


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	if pulling:
		state["position"] = pull_pos
		state["remaining"] = pull_timer
		state["spin"] = well_rotation
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	# 이전 버전에서 저장된 대기가 새 주기보다 길면 한 주기 이내로 제한한다.
	timer = minf(timer, cooldown())
	var point = state.get("position")
	var left = state.get("remaining")
	if not point is Vector2 or not point.is_finite() or not left is float or not is_finite(left) or left <= 0.0:
		return
	pulling = true
	pull_pos = point
	pull_timer = left
	var rotation_value = state.get("spin")
	if rotation_value is float and is_finite(rotation_value):
		well_rotation = rotation_value
	_spawn_well()
	well.rotation = well_rotation


func tick(delta: float) -> void:
	if pulling:
		var elapsed := minf(delta, pull_timer)
		pull_timer -= delta
		player.manager.pull_enemies(pull_pos, float(data["pull_radius"]), float(data["pull_speed"]) * elapsed)
		if well != null and is_instance_valid(well):
			well_rotation += elapsed * 4.0
			well.rotation = well_rotation
			var age := float(data["pull_time"]) - maxf(0.0, pull_timer)
			well.scale = Vector2.ONE * (1.6 + age * 2.2)
			well.modulate.a = 0.35 + age * 0.5
		if pull_timer <= 0.0:
			_finish()
		return
	timer -= delta
	if timer <= 0.0:
		_cast()


func _cast() -> void:
	var target = player.manager.nearest(player.global_position + Vector2(0, -10), 520.0)
	if target == null:
		timer = minf(0.25, cooldown())
		return
	pull_pos = target.global_position
	pulling = true
	pull_timer = float(data["pull_time"])
	well_rotation = 0.0
	FX.ring(pull_pos, Color(0.78, 0.48, 1.0), float(data["radius"]), pull_timer, "halo")
	FX.particles(pull_pos, "star", Color(0.72, 0.45, 1.0), 24, 0.8, 30, 120, 0.32, 180,
		Vector2.ZERO, true, 200)
	_spawn_well()
	Audio.play("gravity_pull", 1.1, -5.0)
	FX.shake(2.5, 0.3)


func _spawn_well() -> void:
	well = Sprite2D.new()
	well.texture = load("res://assets/art/fx/glow_green.png")
	well.position = pull_pos
	well.scale = Vector2.ONE * 1.6
	well.modulate = Color(0.65, 0.35, 1.0, 0.4)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	well.material = mat
	FX.fx_root.add_child(well)
	FX.well_rune(well, Color(0.78, 0.48, 1.0), float(data["radius"]), pull_timer)


func _finish() -> void:
	pulling = false
	player.manager.damage_circle(pull_pos, float(data["radius"]), float(data["damage"]),
		float(data["knock"]), player, element(), base_weapon_id)
	FX.explosion(pull_pos, Color(0.72, 0.45, 1.0), 1.25)
	FX.flash(Color(0.7, 0.4, 1.0), 0.18, 0.4)
	FX.shake(8.0, 0.5)
	Audio.play("gravity_burst", 1.12, -2.0)
	if well != null and is_instance_valid(well):
		well.queue_free()
	well = null
	timer = _next_interval(timer + pull_timer, cooldown())


func _exit_tree() -> void:
	if well != null and is_instance_valid(well):
		well.queue_free()
