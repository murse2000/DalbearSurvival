extends "res://scripts/weapons/orbit_weapon.gd"

const CONTACT_REACH := 22.0


static func orbit_target_count(manager, pos: Vector2, radius: float) -> int:
	var center := orbit_center(pos)
	var count := 0
	# 현재 위치에서 한 바퀴 돌 때 궤도의 안쪽 경계까지 닿는 적만 센다.
	for enemy in manager.query_circle(center, radius + CONTACT_REACH):
		var inner := maxf(0.0, radius - CONTACT_REACH - float(enemy.radius))
		if center.distance_squared_to(enemy.global_position) >= inner * inner:
			count += 1
	return count

## Orbiting moon satellites. Every satellite has its own contact cooldown.

var sprites: Array[Node2D] = []
var halo: Sprite2D


func weapon_id() -> String:
	return "satellite"


func _on_setup() -> void:
	_build()


func _on_level_changed() -> void:
	_build()


func _build() -> void:
	for s in sprites:
		if is_instance_valid(s):
			s.hide()
			s.queue_free()
	sprites.clear()
	if halo == null:
		halo = Sprite2D.new()
		halo.texture = load("res://assets/particles/small/kenney_circle_05.png")
		halo.modulate = Color(0.55, 1.0, 0.8, 0.06)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		halo.material = mat
		add_child(halo)
	var count := int(data.get("count", 1))
	var sat_tex := load("res://assets/art/fx/satellite.png")
	var glow_tex := load("res://assets/art/fx/glow_green.png")
	for i in count:
		var root := Node2D.new()
		add_child(root)
		var s := Sprite2D.new()
		s.texture = sat_tex
		s.material = FX.unshaded
		s.scale = Vector2.ONE * 1.05
		root.add_child(s)
		var glow := Sprite2D.new()
		glow.texture = glow_tex
		glow.scale = Vector2.ONE * 0.55
		glow.modulate = Color(0.6, 1.0, 0.8, 0.55)
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = gm
		root.add_child(glow)
		sprites.append(root)
	_place_orbit()
	var r := float(data.get("radius", 48.0))
	halo.scale = Vector2.ONE * (r * 2.0 / 62.0)
	halo.rotation = 0.0


func tick(delta: float) -> void:
	if sprites.is_empty():
		return
	_advance_orbit(delta, sprites, CONTACT_REACH, Color(0.6, 1.0, 0.82), 0.26, -8.0)
	halo.rotation -= delta * 1.2
