extends "res://scripts/weapons/chain_weapon.gd"

## Evolved Nebula Chain: green life-current arcs that heal the bear for every
## link they strike. Requires Nebula Chain 6 + Nano Regen 3.

const COLOR := Color(0.55, 1.0, 0.72)
const BOLT := Color(0.78, 1.0, 0.92)


func weapon_id() -> String:
	return "life_circuit"


func tick(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	var hits := _fire_chain(CIRCUIT_REACH, COLOR)
	if hits == 0:
		timer = 0.22
		return
	var heal_amount := circuit_heal(data, hits)
	if player.heal(heal_amount, false, weapon_id()) > 0.0:
		var p: Vector2 = player.global_position + Vector2(0, -10)
		FX.ring(p, COLOR, 44.0, 0.35, "halo")
		FX.particles(p, "star", BOLT, 6, 0.4, 20, 70, 0.22, 180,
			Vector2(0, -50), true, 180)
	FX.flash(Color(0.4, 1.0, 0.6), 0.05, 0.16)
	FX.screen_shock(0.26, 0.012, 0.18, COLOR)
	FX.shake(3.6, 0.2)
	Audio.play("life_circuit", randf_range(0.96, 1.06), -5.0)
	timer = _next_interval(timer, cooldown())
