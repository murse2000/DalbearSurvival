extends "res://scripts/weapons/meteor_weapon.gd"

## 은하 유성우는 진화 전에 발사한 일반 유성까지 이어받는다.

const COLOR := GALAXY_COLOR
const GOLD := Color(1.0, 0.86, 0.5)


func weapon_id() -> String:
	return "galaxy_meteor"


func inherit_evolution(previous: WeaponBase) -> void:
	super.inherit_evolution(previous)
	pending = previous.get("pending")


func _fire_volley(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var targets: Array[Vector2] = player.manager.meteor_targets(origin(), data, true)
	if targets.is_empty():
		timer = 0.22
		return
	for i in targets.size():
		_schedule(targets[i], float(i) * 0.07)
	Audio.play("meteor_fall", 0.9, -6.0)
	FX.screen_shock(0.22, 0.008, 0.12, COLOR)
	timer = _next_interval(timer, cooldown())


func _resolve_meteor(p: Vector2, stats: Dictionary, evolved: bool, burst: bool) -> void:
	if not evolved:
		super._resolve_meteor(p, stats, evolved, burst)
		return
	if burst:
		_galaxy_burn(p, float(stats["radius"]), float(stats["burn_damage"]))
		return
	# 진화한 유성의 첫 폭발에만 흡인을 적용한다.
	player.manager.pull_enemies(p, float(stats["pull_radius"]), 90.0)
	var radius := float(stats["radius"])
	var damage := float(stats["damage"])
	FX.laser_fx(p + Vector2(0, -520), p, GOLD, 26.0)
	FX.explosion(p, COLOR, 1.0)
	FX.ring(p, COLOR, radius, 0.45)
	FX.ring(p, GOLD, radius * 0.7, 0.35, "halo")
	FX.particles(p, "star", COLOR, 18, 0.55, 60, 260, 0.34, 180,
		Vector2(0, 60), true, 320)
	FX.particles(p, "smoke", Color(0.7, 0.35, 1.0), 6, 0.7, 20, 80, 0.5, 180,
		Vector2(0, -20), true, 140)
	FX.flash(Color(0.72, 0.45, 1.0), 0.05, 0.16)
	FX.shake(5.0, 0.25)
	player.manager.damage_circle(p, radius, damage, 210.0, player, element(), base_weapon_id)
	Audio.play("meteor_hit", randf_range(0.82, 0.92), -4.0)


func _galaxy_burn(p: Vector2, radius: float, burn: float) -> void:
	if not is_inside_tree() or not Game.running or not is_instance_valid(player):
		return
	player.manager.damage_circle(p, radius * 0.9, burn, 40.0, player, element(), base_weapon_id)
	FX.ring(p, Color(0.9, 0.42, 1.0), radius * 0.7, 0.35)
	FX.particles(p, "smoke2", Color(0.85, 0.45, 1.0), 10, 0.6, 20, 80, 0.4, 180,
		Vector2(0, -26), true, 140)
