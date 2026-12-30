extends WeaponBase

## Moon Pulse: expanding shockwave that damages and knocks back everything
## around the bear.


func weapon_id() -> String:
	return "pulse"


static func pulse_center(pos: Vector2) -> Vector2:
	return pos + Vector2(0, -6)


func tick(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var radius := float(data["radius"])
	var center := pulse_center(player.global_position)
	if not player.manager.has_enemy_within(center, radius):
		timer = 0.1
		return
	player.manager.damage_circle(
		center,
		radius,
		float(data["damage"]),
		float(data["knock"]),
		player,
		element(), base_weapon_id
	)
	FX.pulse_fx(center, radius, Color(0.58, 0.94, 1.0))
	Audio.play("pulse", 1.0, -3.0)
	timer = _next_interval(timer, cooldown())
