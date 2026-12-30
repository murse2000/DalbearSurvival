extends WeaponBase

## Eclipse Singularity: a small eclipse grabs nearby enemies, then implodes.
## The vortex is intentionally loud: purple grade, shockwave and a collapse flash.

const VOID_COLOR := Color(0.72, 0.42, 1.0)
const TARGET_RANGE := 560.0

var pulling := false
var pull_timer := 0.0
var tick_cd := 0.0
var pull_pos := Vector2.ZERO
var well: Node2D
var well_mark: Sprite2D
var well_glow: Sprite2D
var well_ring: Sprite2D
var spin := 0.0


func weapon_id() -> String:
	return "singularity"


func _on_level_changed() -> void:
	# 흡인 도중 강화하면 이번 폭발에도 새 반경이 적용된다.
	if pulling and is_instance_valid(well_mark):
		well_mark.scale = Vector2.ONE * (2.0 * float(data["radius"]) / well_mark.texture.get_width())


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	if pulling:
		state["position"] = pull_pos
		state["remaining"] = pull_timer
		state["tick_cd"] = tick_cd
		state["spin"] = spin
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	var point = state.get("position")
	var left = state.get("remaining")
	if not point is Vector2 or not point.is_finite() or not left is float or not is_finite(left) or left <= 0.0:
		return
	pulling = true
	pull_pos = point
	pull_timer = left
	var next_tick = state.get("tick_cd")
	if next_tick is float and is_finite(next_tick):
		tick_cd = clampf(next_tick, 0.0, float(data["tick_interval"]))
	var rotation_value = state.get("spin")
	if rotation_value is float and is_finite(rotation_value):
		spin = rotation_value
	_spawn_well()
	well.rotation = spin


static func apply_ticks(weapon: WeaponBase, center: Vector2, remaining: float, elapsed: float) -> float:
	# 흡인이 끝나는 순간은 폭발만 처리하고, 프레임 사이에 지난 타격 간격은 보존한다.
	var stats := weapon.data
	while Game.running and remaining < elapsed and not is_equal_approx(remaining, elapsed):
		weapon.player.manager.damage_circle(center, GameData.singularity_tick_radius(stats),
			float(stats["tick_damage"]), 30.0, weapon.player, weapon.element(), weapon.base_weapon_id)
		remaining += float(stats["tick_interval"])
	return maxf(0.0, remaining - elapsed)


func tick(delta: float) -> void:
	if pulling:
		var elapsed := minf(delta, pull_timer)
		pull_timer -= delta
		spin += delta * 5.0
		player.manager.pull_enemies(pull_pos, float(data["pull_radius"]), float(data["pull_speed"]) * elapsed)
		tick_cd = apply_ticks(self, pull_pos, tick_cd, elapsed)
		if not Game.running:
			pulling = false
			if is_instance_valid(well):
				well.queue_free()
			return
		if well != null and is_instance_valid(well):
			well.rotation = spin
			well.scale = Vector2.ONE * (1.15 + (float(data["pull_time"]) - maxf(0.0, pull_timer)) * 0.45)
			if well_glow != null and is_instance_valid(well_glow):
				well_glow.modulate.a = 0.35 + absf(sin(spin * 1.7)) * 0.25
			if well_ring != null and is_instance_valid(well_ring):
				well_ring.rotation = -spin * 0.7
		if pull_timer <= 0.0:
			_finish()
		return
	timer -= delta
	if timer <= 0.0:
		_cast()


func _cast() -> void:
	var target = player.manager.nearest(origin(), TARGET_RANGE)
	if target == null:
		timer = 0.25
		return
	pull_pos = target.global_position
	pulling = true
	pull_timer = float(data["pull_time"])
	tick_cd = 0.0
	spin = 0.0
	_spawn_well()
	FX.ring(pull_pos, VOID_COLOR, float(data["radius"]), pull_timer, "halo")
	FX.particles(pull_pos, "star", VOID_COLOR, 28, 0.9, 25, 110, 0.32, 180,
		Vector2.ZERO, true, 220)
	FX.grade(Color(0.55, 0.25, 0.9), 0.14, 1.1)
	FX.screen_shock(0.22, 0.008, 0.12, VOID_COLOR)
	FX.shake(3.0, 0.25)
	Audio.play("gravity_pull", 0.95, -4.0)


func _spawn_well() -> void:
	well = Node2D.new()
	well.position = pull_pos
	well.z_index = 6
	FX.fx_root.add_child(well)
	well_mark = FX.well_rune(well, VOID_COLOR, float(data["radius"]), pull_timer)
	well_glow = Sprite2D.new()
	well_glow.texture = load("res://assets/art/fx/glow_green.png")
	well_glow.modulate = Color(0.55, 0.25, 0.9, 0.5)
	well_glow.scale = Vector2.ONE * 1.35
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	well_glow.material = gm
	well.add_child(well_glow)
	well_ring = Sprite2D.new()
	well_ring.texture = load("res://assets/particles/small/kenney_circle_05.png")
	well_ring.modulate = Color(0.78, 0.5, 1.0, 0.7)
	well_ring.scale = Vector2.ONE * 0.9
	well.add_child(well_ring)
	var core := Sprite2D.new()
	core.texture = load("res://assets/particles/small/kenney_circle_03.png")
	core.modulate = Color(0.035, 0.012, 0.07, 0.96)
	core.scale = Vector2.ONE * 0.62
	well.add_child(core)


func _finish() -> void:
	pulling = false
	var radius := float(data["radius"])
	var damage := float(data["damage"])
	player.manager.damage_circle(pull_pos, radius, damage, 320.0, player, element(), base_weapon_id)
	FX.explosion(pull_pos, VOID_COLOR, 1.35)
	FX.ring(pull_pos, Color.WHITE, radius * 1.25, 0.55, "halo")
	FX.flash(Color(0.72, 0.42, 1.0), 0.17, 0.34)
	FX.screen_shock(0.62, 0.04, 0.55, VOID_COLOR)
	FX.grade(Color(0.65, 0.3, 0.95), 0.2, 1.4)
	FX.shake(9.0, 0.5)
	FX.particles(pull_pos, "star", VOID_COLOR, 36, 0.75, 60, 300, 0.38, 180,
		Vector2(0, -30), true, 400)
	Audio.play("gravity_burst", 0.94, -2.0)
	if well != null and is_instance_valid(well):
		well.queue_free()
	well = null
	well_glow = null
	well_ring = null
	timer = _next_interval(timer + pull_timer, cooldown())


func _exit_tree() -> void:
	if well != null and is_instance_valid(well):
		well.queue_free()
