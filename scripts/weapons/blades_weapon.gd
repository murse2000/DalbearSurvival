extends "res://scripts/weapons/orbit_weapon.gd"

const WAVE_EXTENSION := 54.0

## Moonlit Blades: fast crescent blades orbit the bear and periodically release
## a radial moonlight slash. Gold streaks and small hit-slashes sell the speed.

const BLADE_COLOR := Color(1.0, 0.84, 0.46)

var blades: Array[Node2D] = []
var wave_cd := 1.5


func weapon_id() -> String:
	return "blades"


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
		glow.modulate = Color(1.0, 0.72, 0.28, 0.32)
		glow.scale = Vector2.ONE * 0.4
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = gm
		root.add_child(glow)
		var blade := Sprite2D.new()
		blade.texture = slash_tex
		blade.modulate = BLADE_COLOR
		blade.scale = Vector2.ONE * 0.78
		var bm := CanvasItemMaterial.new()
		bm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		blade.material = bm
		root.add_child(blade)
		blades.append(root)
	_place_orbit()


func tick(delta: float) -> void:
	if blades.is_empty():
		return
	_advance_orbit(delta, blades, 25.0, BLADE_COLOR, 0.26, -10.0)
	wave_cd -= delta
	if wave_cd <= 0.0:
		_slash_wave()
		wave_cd = _next_interval(wave_cd, float(data["wave_cd"]) * player.cooldown_mult)


func _slash_wave() -> void:
	var center := orbit_center(player.global_position)
	var radius := float(data["radius"]) + WAVE_EXTENSION
	player.manager.damage_circle(center, radius, float(data["wave_damage"]), 150.0, player, element(), base_weapon_id)
	for i in 10:
		FX.slash(center, TAU * float(i) / 10.0 + angle * 0.2, BLADE_COLOR, 0.38)
	FX.ring(center, BLADE_COLOR, radius, 0.42, "halo")
	FX.screen_shock(0.22, 0.008, 0.18, BLADE_COLOR)
	FX.flash(Color(1.0, 0.82, 0.4), 0.04, 0.15)
	FX.shake(2.8, 0.18)
	Audio.play("blade_wave", randf_range(1.02, 1.12), -7.0)
