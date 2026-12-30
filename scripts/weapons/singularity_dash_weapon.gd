extends WeaponBase

## Evolved Eclipse Singularity: the eclipse well now travels toward the pack,
## dragging enemies with it before collapsing. Requires Singularity 6 + Jet Boots 3.

const COLOR := Color(0.74, 0.44, 1.0)
const SINGULARITY := preload("res://scripts/weapons/singularity_weapon.gd")

var active := false
var well_pos := Vector2.ZERO
var life := 0.0
var tick_cd := 0.0
var spin := 0.0
var well: Node2D
var well_mark: Sprite2D
var well_glow: Sprite2D
var well_ring: Sprite2D


func weapon_id() -> String:
	return "singularity_dash"


func inherit_evolution(previous: WeaponBase) -> void:
	# 두 특이점의 저장 형식이 같아 위치와 남은 흡인 및 다음 타격 시점을 그대로 넘긴다.
	restore_battle(previous.battle_state({}), {})
	super.inherit_evolution(previous)


func battle_state(slots: Dictionary) -> Dictionary:
	var state := super.battle_state(slots)
	if active:
		state["position"] = well_pos
		state["remaining"] = life
		state["spin"] = spin
		state["tick_cd"] = tick_cd
	return state


func restore_battle(state: Dictionary, slots: Dictionary) -> void:
	super.restore_battle(state, slots)
	var point = state.get("position")
	var left = state.get("remaining")
	if not point is Vector2 or not point.is_finite() or not left is float or not is_finite(left) or left <= 0.0:
		return
	active = true
	well_pos = point
	life = left
	var rotation_value = state.get("spin")
	if rotation_value is float and is_finite(rotation_value):
		spin = rotation_value
	var next_tick = state.get("tick_cd")
	if next_tick is float and is_finite(next_tick):
		tick_cd = clampf(next_tick, 0.0, float(data["tick_interval"]))
	_spawn_well()
	well.rotation = spin


func tick(delta: float) -> void:
	if active:
		var elapsed := minf(delta, life)
		life -= delta
		spin += delta * 6.0
		var target = player.manager.nearest(well_pos, 700.0)
		if target != null:
			well_pos = well_pos.move_toward(target.global_position,
				float(data["travel_speed"]) * elapsed)
		player.manager.pull_enemies(well_pos, float(data["pull_radius"]), float(data["pull_speed"]) * elapsed)
		tick_cd = SINGULARITY.apply_ticks(self, well_pos, tick_cd, elapsed)
		if not Game.running:
			active = false
			if is_instance_valid(well):
				well.queue_free()
			return
		if well != null and is_instance_valid(well):
			well.position = well_pos
			if is_instance_valid(well_mark):
				well_mark.global_position = well.global_position
			well.rotation = spin
			well.scale = Vector2.ONE * (1.0 + (float(data["pull_time"]) - maxf(0.0, life)) * 0.5)
			if well_glow != null and is_instance_valid(well_glow):
				well_glow.modulate.a = 0.35 + absf(sin(spin * 1.7)) * 0.25
			if well_ring != null and is_instance_valid(well_ring):
				well_ring.rotation = -spin * 0.8
		if life <= 0.0:
			_finish()
		return
	timer -= delta
	if timer <= 0.0:
		_cast()


func _cast() -> void:
	var target = player.manager.nearest(origin(), 620.0)
	if target == null:
		timer = 0.22
		return
	# 먼 표적도 첫 지속 피해 반경 안에서 출발해, 흡인되지 않는 보스까지 도달하게 한다.
	var travel := float(data.travel_speed) * float(data.pull_time)
	well_pos = target.global_position.move_toward(origin(), minf(travel, GameData.singularity_tick_radius(data)))
	active = true
	life = float(data["pull_time"])
	tick_cd = 0.0
	spin = 0.0
	_spawn_well()
	FX.ring(well_pos, COLOR, 100.0, 0.6, "halo")
	FX.screen_shock(0.2, 0.008, 0.12, COLOR)
	FX.shake(3.0, 0.25)
	Audio.play("gravity_pull", 0.86, -4.0)


func _spawn_well() -> void:
	well = Node2D.new()
	well.position = well_pos
	well.z_index = 6
	FX.fx_root.add_child(well)
	well_mark = FX.well_rune(well, COLOR, float(data["radius"]), life)
	well_glow = Sprite2D.new()
	well_glow.texture = load("res://assets/art/fx/glow_green.png")
	well_glow.modulate = Color(0.6, 0.28, 0.95, 0.5)
	well_glow.scale = Vector2.ONE * 1.35
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	well_glow.material = gm
	well.add_child(well_glow)
	well_ring = Sprite2D.new()
	well_ring.texture = load("res://assets/particles/small/kenney_circle_05.png")
	well_ring.modulate = Color(0.82, 0.55, 1.0, 0.7)
	well_ring.scale = Vector2.ONE * 0.9
	well.add_child(well_ring)
	var core := Sprite2D.new()
	core.texture = load("res://assets/particles/small/kenney_circle_03.png")
	core.modulate = Color(0.035, 0.012, 0.07, 0.96)
	core.scale = Vector2.ONE * 0.62
	well.add_child(core)


func _finish() -> void:
	active = false
	player.manager.damage_circle(well_pos, float(data["radius"]), float(data["damage"]),
		320.0, player, element(), base_weapon_id)
	FX.explosion(well_pos, COLOR, 1.35)
	FX.ring(well_pos, Color.WHITE, float(data["radius"]) * 1.2, 0.55, "halo")
	FX.flash(Color(0.74, 0.44, 1.0), 0.17, 0.34)
	FX.screen_shock(0.55, 0.035, 0.5, COLOR)
	FX.shake(8.0, 0.45)
	Audio.play("gravity_burst", 0.84, -2.0)
	if well != null and is_instance_valid(well):
		well.queue_free()
	well = null
	well_glow = null
	well_ring = null
	timer = _next_interval(timer + life, cooldown())


func _exit_tree() -> void:
	if well != null and is_instance_valid(well):
		well.queue_free()
