extends WeaponBase

## Star Laser: a piercing beam toward the nearest alien.


func weapon_id() -> String:
	return "laser"


static func beam_end(manager, start: Vector2, reach: float) -> Vector2:
	var target = manager.nearest(start, reach)
	if target == null:
		return start
	var direction: Vector2 = start.direction_to(target.global_position)
	return start + (Vector2.RIGHT if direction.is_zero_approx() else direction) * reach


func tick(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var start := origin()
	var end := beam_end(player.manager, start, float(data["length"]))
	if end == start:
		timer = 0.2
		return
	player.manager.damage_line(start, end, float(data["width"]), float(data["damage"]), player, element(), base_weapon_id)
	FX.laser_fx(start, end, Color(0.72, 1.0, 0.9), float(data["width"]))
	Audio.play("laser", randf_range(0.96, 1.05), -4.0)
	timer = _next_interval(timer, cooldown())
