extends "res://scripts/weapons/orbit_weapon.gd"

## Evolved Satellite: six satellites plus a periodic chain lightning.
## Requires Satellite 6 + Coolant 3.

var sprites: Array[Node2D] = []
var halo: Sprite2D
var chain_cd := 1.5


func weapon_id() -> String:
	return "orbit_constellation"


func _on_setup() -> void:
	_build()
	chain_cd = 1.5 * player.cooldown_mult


func _build() -> void:
	for s in sprites:
		if is_instance_valid(s):
			s.hide()
			s.queue_free()
	sprites.clear()
	if halo == null:
		halo = Sprite2D.new()
		halo.texture = load("res://assets/particles/small/kenney_circle_05.png")
		halo.modulate = Color(0.55, 1.0, 0.85, 0.12)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		halo.material = mat
		add_child(halo)
	var count := int(data.get("count", 6))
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
		glow.modulate = Color(0.7, 1.0, 0.85, 0.6)
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = gm
		root.add_child(glow)
		sprites.append(root)
	_place_orbit()
	var r := float(data.get("radius", 80.0))
	halo.scale = Vector2.ONE * (r * 2.0 / 62.0)


func tick(delta: float) -> void:
	if sprites.is_empty():
		return
	_advance_orbit(delta, sprites, 23.0, Color(0.65, 1.0, 0.85), 0.24, -9.0)
	halo.rotation -= delta * 1.4
	chain_cd -= delta
	if chain_cd <= 0.0:
		if _chain():
			chain_cd = _next_interval(chain_cd, float(data["chain_cd"]) * player.cooldown_mult)
		else:
			chain_cd = 0.22


func _chain() -> bool:
	var origin_pos: Vector2 = player.global_position + Vector2(0, -14)
	var first = player.manager.nearest(origin_pos, 280.0)
	if first == null:
		return false
	var chain_points: Array = [origin_pos, first.global_position]
	var visited := {first.get_instance_id(): true}
	var current = first
	var victims: Array = [first]
	for i in int(data["chain_count"]) - 1:
		var next = null
		var best := 1e20
		for e in player.manager.query_circle(current.global_position, float(data["chain_range"])):
			if e.dead or visited.has(e.get_instance_id()):
				continue
			var d: float = current.global_position.distance_squared_to(e.global_position)
			if d < best:
				best = d
				next = e
		if next == null:
			break
		visited[next.get_instance_id()] = true
		chain_points.append(next.global_position)
		victims.append(next)
		current = next
	for e in victims:
		var roll: Dictionary = player.roll_damage(float(data["chain_damage"]))
		e.take_damage(roll["damage"], roll["crit"], origin_pos, 110.0, element(), base_weapon_id)
		player.manager.damage_obstacles_circle(e.global_position, 22.0,
			float(data["chain_damage"]) * 0.5)
	FX.chain_lightning(chain_points, Color(0.61, 1.0, 0.82))
	Audio.play("chain", 1.18, -10.0)
	return true
