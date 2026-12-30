extends "res://scripts/weapons/orbit_weapon.gd"

## Evolved Moonlit Blades: seven blades orbit faster and every slash wave
## restores a little health. Requires Moonlit Blades 6 + Bear Heart 3.

const BLADE_COLOR := Color(1.0, 0.86, 0.48)
const HEAL_COLOR := Color(0.6, 1.0, 0.78)

var blades: Array[Node2D] = []
var wave_cd := 1.0


func weapon_id() -> String:
	return "moonlight_tempest"


func _on_setup() -> void:
	_build()
	wave_cd = float(data["wave_cd"]) * 0.55 * player.cooldown_mult


func _on_level_changed() -> void:
	_build()


func _build() -> void:
	for b in blades:
		if is_instance_valid(b):
			b.hide()
			b.queue_free()
	blades.clear()
	var slash_tex := load("res://assets/particles/small/kenney_slash_02.png")
	var glow_tex := load("res://assets/art/fx/glow_green.png")
	for i in int(data["count"]):
		var root := Node2D.new()
		add_child(root)
		var glow := Sprite2D.new()
		glow.texture = glow_tex
		glow.modulate = Color(1.0, 0.76, 0.3, 0.36)
		glow.scale = Vector2.ONE * 0.44
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = gm
		root.add_child(glow)
		var blade := Sprite2D.new()
		blade.texture = slash_tex
		blade.modulate = BLADE_COLOR
		blade.scale = Vector2.ONE * 0.82
		var bm := CanvasItemMaterial.new()
		bm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		blade.material = bm
		root.add_child(blade)
		blades.append(root)
	_place_orbit()


func tick(delta: float) -> void:
	if blades.is_empty():
		return
	_advance_orbit(delta, blades, 27.0, BLADE_COLOR, 0.26, -10.0)
	wave_cd -= delta
	if wave_cd <= 0.0:
		_slash_wave()
		wave_cd = _next_interval(wave_cd, float(data["wave_cd"]) * player.cooldown_mult)


func _slash_wave() -> void:
	var center: Vector2 = player.global_position + Vector2(0, -14)
	var radius := float(data["radius"]) + 58.0
	var hits: int = player.manager.damage_circle(center, radius, float(data["wave_damage"]), 160.0, player, element(), base_weapon_id)
	for i in 12:
		FX.slash(center, TAU * float(i) / 12.0 + angle * 0.2, BLADE_COLOR, 0.4)
	FX.ring(center, BLADE_COLOR, radius, 0.42, "halo")
	FX.screen_shock(0.22, 0.008, 0.18, BLADE_COLOR)
	FX.flash(Color(1.0, 0.82, 0.4), 0.04, 0.15)
	FX.shake(3.0, 0.18)
	# 여러 적을 맞혀도 참격 한 번당 한 번만 회복한다. 엄폐물은 제외한다.
	if hits > 0:
		var heal_amount := float(data.get("wave_heal", 0.0))
		if player.heal(heal_amount, false, weapon_id()) > 0.0:
			FX.ring(center, HEAL_COLOR, 52.0, 0.4, "halo")
			FX.particles(center, "star", HEAL_COLOR, 8, 0.45, 20, 80, 0.24, 180,
				Vector2(0, -50), true, 160)
	Audio.play("blade_wave", randf_range(0.86, 0.96), -7.0)
