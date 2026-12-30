extends Node2D

## Builds the battlefield for the chosen stage: ground, alien props, border,
## ground clutter, fog, fireflies.

const A := "res://assets/art/"
const HALF := GameData.ARENA_HALF
const EMBLEM := preload("res://scripts/chapter_emblem.gd")

var actors: Node2D
var decals: Node2D
var pickups: Node2D
var projectiles: Node2D
var obstacles: Node2D
var fx_root: Node2D
var damage_root: Node2D
var target: Node2D
var stage_id := "forest"
var stage_key := "forest"
var _chapter := "forest"
var _accent := Color.WHITE
var _scenery: Node2D
var _edge_markers: Array[Node2D] = []
var _motion := 1.0

var _fog: Array[Sprite2D] = []
var _fog_origins := PackedVector2Array()
var _fireflies: Array[CPUParticles2D] = []
var _wind := Vector2.ZERO
var _lights: Array = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func build(stage: String) -> void:
	stage_key = stage
	# 바닥과 색은 원래 전선을 따르고, 다른 전선을 참조한 테마는 기본 소품 세트까지 찾는다.
	var data := GameData.stage(stage)
	_chapter = String(data["chapter"])
	_accent = data.get("accent", Color.WHITE)
	stage_id = theme_for(data)
	_rng.seed = stage_key.hash()
	z_as_relative = false
	_build_containers()
	_build_ground(ground_path(data))
	_build_decals()
	_build_decor()
	_build_border()
	_build_edge_markers()
	_build_fog()
	_build_fireflies()
	Settings.changed.connect(_apply_scenery_settings)
	_apply_scenery_settings()


func _build_containers() -> void:
	decals = _node("Decals")
	decals.z_index = -6
	var decor := _node("Decor")
	decor.z_index = -5
	# 충돌하지 않는 소품은 엄폐물과 캐릭터보다 뒤에 그린다.
	_scenery = _node("Scenery")
	_scenery.z_index = -2
	_scenery.y_sort_enabled = true
	actors = _node("Actors")
	actors.y_sort_enabled = true
	# 같은 높이의 배경 소품 뒤에 그리던 보상을 소품 앞으로 올리고 적 본체는 위에 둔다.
	pickups = _node("Pickups")
	projectiles = _node("Projectiles")
	projectiles.z_index = 5
	obstacles = _node("Obstacles")
	obstacles.z_index = -1
	fx_root = _node("VFX")
	fx_root.z_index = 8
	damage_root = _node("Damage")
	damage_root.z_index = 13
	_node("Fog").z_index = -4
	_node("Fireflies").z_index = -3


func _node(node_name: String) -> Node2D:
	var n := Node2D.new()
	n.name = node_name
	add_child(n)
	return n


static func theme_for(data: Dictionary) -> String:
	var theme := String(data.get("theme", data["chapter"]))
	return String(GameData.STAGES.get(theme, {}).get("theme", theme))


static func ground_path(st: Dictionary) -> String:
	if st.has("ground"):
		return String(st["ground"])
	match theme_for(st):
		"hive", "crater":
			return A + "world/ground_hive.png"
		"ship", "void":
			return A + "world/ground_ship.png"
	return A + "world/moon_glade.png"


func _outer_tint() -> Color:
	match stage_id:
		"hive":
			return Color(0.56, 0.42, 0.66, 1.0)
		"ship":
			return Color(0.42, 0.52, 0.62, 1.0)
		"crater":
			return Color(0.78, 0.38, 0.28, 1.0)
		"void":
			return Color(0.38, 0.30, 0.62, 1.0)
	return Color(0.52, 0.64, 0.62, 1.0)


func _build_ground(tex_path: String) -> void:
	var outer := Sprite2D.new()
	outer.name = "ForestFloor"
	outer.texture = load(tex_path)
	outer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	outer.region_enabled = true
	outer.region_rect = Rect2(0, 0, 5600, 5600)
	outer.centered = false
	outer.position = Vector2(-2800, -2800)
	outer.modulate = _outer_tint()
	outer.z_index = -22
	add_child(outer)
	LightRig.make_receiver(outer)

	var g := Sprite2D.new()
	g.name = "Ground"
	g.texture = load(tex_path)
	g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	g.region_enabled = true
	g.region_rect = Rect2(0, 0, HALF * 2.0, HALF * 2.0)
	g.centered = false
	g.position = Vector2(-HALF, -HALF)
	g.z_index = -20
	add_child(g)
	LightRig.make_receiver(g)


func _build_decals() -> void:
	var center_tex := A + "world/crop_circle_0.png"
	var center_tint := Color(1, 1, 1, 0.55)
	match stage_id:
		"hive":
			center_tex = A + "world/crop_circle_1.png"
			center_tint = Color(0.85, 0.55, 1.0, 0.42)
		"ship":
			center_tex = A + "world/crop_circle_1.png"
			center_tint = Color(0.45, 0.9, 0.9, 0.22)
		"crater":
			center_tex = A + "world/crop_circle_1.png"
			center_tint = Color(1.0, 0.48, 0.28, 0.38)
		"void":
			center_tex = A + "world/crop_circle_1.png"
			center_tint = Color(0.62, 0.4, 1.0, 0.32)
	var spawn_circle := Sprite2D.new()
	spawn_circle.texture = load(center_tex)
	spawn_circle.scale = Vector2(2.2, 2.2)
	spawn_circle.modulate = center_tint.lerp(Color(_accent, center_tint.a), 0.55)
	decals.add_child(spawn_circle)
	LightRig.make_receiver(spawn_circle)

	var count := 7 if stage_id == "forest" else 9
	for i in count:
		var s := Sprite2D.new()
		s.texture = load(A + "world/crop_circle_%d.png" % (i % 2))
		s.position = Vector2(_rng.randf_range(-1450, 1450), _rng.randf_range(-1450, 1450))
		s.rotation = _rng.randf_range(0.0, TAU)
		s.scale = Vector2.ONE * _rng.randf_range(0.8, 2.4)
		match stage_id:
			"hive":
				s.modulate = Color(0.8, 0.5, 1.0, _rng.randf_range(0.18, 0.34))
			"ship":
				s.modulate = Color(0.5, 0.95, 0.95, _rng.randf_range(0.10, 0.22))
			"crater":
				s.modulate = Color(1.0, 0.42, 0.24, _rng.randf_range(0.16, 0.30))
			"void":
				s.modulate = Color(0.62, 0.42, 1.0, _rng.randf_range(0.14, 0.28))
			_:
				s.modulate = Color(1, 1, 1, _rng.randf_range(0.28, 0.5))
		decals.add_child(s)
		LightRig.make_receiver(s)
	for i in 10:
		var s := Sprite2D.new()
		s.texture = load(A + "world/scorch_%d.png" % (i % 2))
		s.position = Vector2(_rng.randf_range(-1550, 1550), _rng.randf_range(-1550, 1550))
		s.rotation = _rng.randf_range(0.0, TAU)
		s.scale = Vector2.ONE * _rng.randf_range(0.7, 1.8)
		s.modulate = Color(0.7, 0.6, 0.9, 0.55) if stage_id == "hive" else Color(1, 1, 1, 0.5)
		decals.add_child(s)
		LightRig.make_receiver(s)


func _build_decor() -> void:
	var decor := get_node("Decor")
	_build_chapter_marks(decor)
	match stage_id:
		"hive":
			_multimesh(decor, A + "world/hive_spore.png", 260, 0.9, 1.6, Color(0.9, 1.0, 0.9, 0.9))
			_multimesh(decor, A + "world/hive_tendril.png", 190, 0.8, 1.5, Color(0.9, 0.8, 1.0, 0.95))
			_multimesh(decor, A + "world/hive_bone.png", 150, 0.8, 1.4, Color(1.0, 0.95, 0.85, 0.8))
			_multimesh(decor, A + "world/hive_mound.png", 26, 0.5, 0.9, Color(1, 1, 1, 0.9))
			_multimesh(decor, A + "world/hive_spore.png", 18, 1.6, 2.0, Color(0.85, 1.0, 0.65, 0.75))
		"ship":
			_multimesh(decor, A + "world/ship_light.png", 190, 0.9, 1.4, Color(0.8, 1.0, 1.0, 0.85))
			_multimesh(decor, A + "world/ship_bolt.png", 280, 0.8, 1.3, Color(0.85, 0.9, 1.0, 0.8))
			_multimesh(decor, A + "world/ship_cable.png", 150, 0.8, 1.4, Color(0.7, 1.0, 1.0, 0.8))
			_multimesh(decor, A + "world/ship_grate.png", 120, 0.8, 1.4, Color(0.8, 0.9, 1.0, 0.8))
		"crater":
			_multimesh(decor, A + "world/hive_spore.png", 240, 0.9, 1.6, Color(1.0, 0.55, 0.3, 0.8))
			_multimesh(decor, A + "world/hive_bone.png", 160, 0.8, 1.4, Color(1.0, 0.72, 0.5, 0.7))
			_multimesh(decor, A + "world/rock_0.png", 180, 0.6, 1.2, Color(0.8, 0.42, 0.28, 0.8))
			_multimesh(decor, A + "world/scorch_0.png", 55, 0.8, 1.5, Color(1.0, 0.4, 0.2, 0.5))
		"void":
			_multimesh(decor, A + "world/ship_light.png", 170, 0.9, 1.4, Color(0.7, 0.55, 1.0, 0.85))
			_multimesh(decor, A + "world/ship_bolt.png", 250, 0.8, 1.3, Color(0.55, 0.4, 0.9, 0.8))
			_multimesh(decor, A + "world/ship_cable.png", 90, 0.5, 1.0, Color(0.55, 0.35, 1.0, 0.8))
			_multimesh(decor, A + "world/ship_grate.png", 100, 0.8, 1.4, Color(0.6, 0.5, 0.9, 0.7))
		_:
			_multimesh(decor, A + "world/grass_tuft_0.png", 720, 0.8, 1.4, Color(0.9, 1.0, 0.92, 0.85))
			_multimesh(decor, A + "world/grass_tuft_1.png", 560, 0.8, 1.3, Color(0.92, 1.0, 0.9, 0.8))
			_multimesh(decor, A + "world/grass_tuft_2.png", 400, 0.7, 1.2, Color(0.85, 0.95, 0.95, 0.8))
			_multimesh(decor, A + "world/flower_0.png", 260, 0.9, 1.2, Color(1, 1, 1, 0.95))
			_multimesh(decor, A + "world/flower_1.png", 210, 0.9, 1.2, Color(1, 1, 1, 0.9))
			_multimesh(decor, A + "world/flower_2.png", 140, 0.9, 1.2, Color(0.9, 1.0, 0.95, 0.9))
			_multimesh(decor, A + "world/pebble.png", 300, 0.8, 1.3, Color(0.9, 0.95, 1.0, 0.8))
			_multimesh(decor, A + "world/alien_mushroom.png", 110, 0.9, 1.4, Color(1, 1, 1, 0.95))
			_multimesh(decor, A + "world/bush_0.png", 110, 0.8, 1.2, Color(0.9, 1.0, 0.95, 0.95))
			_multimesh(decor, A + "world/bush_1.png", 85, 0.8, 1.2, Color(0.9, 1.0, 0.95, 0.95))


func _build_chapter_marks(parent: Node2D) -> void:
	# 전장 중앙과 각 구역에 같은 문양을 새기고 전투 중에는 다시 그리지 않는다.
	var marks := Node2D.new()
	marks.name = "ChapterMarks"
	marks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	marks.draw.connect(_draw_chapter_marks.bind(marks))
	parent.add_child(marks)


func _draw_chapter_marks(layer: Node2D) -> void:
	var ink := Color(_accent.lightened(0.25), 0.28)
	var shade := Color(_accent.darkened(0.75), 0.34)
	var emblem := EMBLEM.texture(_chapter)
	var number := GameData.stage_number(stage_key)
	var final_front := number == GameData.CHAPTER_STAGE_COUNT and not Game.is_endless()
	# 출발점 위쪽의 문양과 열 칸의 별자리로 챕터와 현재 전선을 표시한다.
	var gold := Color("ffda89", 0.76)
	var crest := EMBLEM.texture("crown") if final_front else emblem
	layer.draw_texture_rect(crest, Rect2(-22, -127, 44, 44), false, shade)
	layer.draw_texture_rect(crest, Rect2(-22, -130, 44, 44), false, gold if final_front else Color(_accent.lightened(0.4), 0.7))
	if not Game.is_endless():
		for i in GameData.CHAPTER_STAGE_COUNT:
			var side := -1 if i < 5 else 1
			var step := 4 - i if i < 5 else i - 5
			var point := Vector2(side * (36 + step * 14), -106 + step * step * 2)
			var radius := 5 if i + 1 == number else 3
			var light := gold if i + 1 == number else (Color(_accent, 0.64) if i < number else ink)
			layer.draw_rect(Rect2(point - Vector2.ONE * (radius + 1), Vector2.ONE * (radius + 1) * 2), shade)
			layer.draw_rect(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2), light, i < number)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var center := Vector2(x, y) * 620.0
			if _chapter not in ["mirror", "chrono", "heart", "genesis"]:
				if center != Vector2.ZERO or final_front:
					layer.draw_texture_rect(emblem, Rect2(center - Vector2(33, 33), Vector2(66, 66)), false, ink)
				continue
			var size := 1.0 if center == Vector2.ZERO else 0.65
			layer.draw_set_transform(center, 0.0, Vector2.ONE * size)
			match _chapter:
				"mirror":
					for side in [-1.0, 1.0]:
						var shard := PackedVector2Array([Vector2(18 * side, -18), Vector2(56 * side, -54),
							Vector2(86 * side, 10), Vector2(42 * side, 54), Vector2(18 * side, -18)])
						layer.draw_colored_polygon(shard.slice(0, 4), shade)
						layer.draw_polyline(shard, ink, 3.0)
						layer.draw_line(shard[1], shard[3], ink, 2.0)
				"chrono":
					for i in 12:
						var ray := Vector2.from_angle(i * TAU / 12.0)
						layer.draw_line(ray * (56 if i % 3 == 0 else 66), ray * 76, ink, 5.0)
					layer.draw_line(Vector2.ZERO, Vector2(-32, -16), ink, 6.0)
					layer.draw_line(Vector2.ZERO, Vector2(32, -46), ink, 4.0)
				"heart":
					var heart := PackedVector2Array([Vector2(0, -30), Vector2(24, -54), Vector2(48, -54),
						Vector2(72, -30), Vector2(72, 0), Vector2(0, 66), Vector2(-72, 0),
						Vector2(-72, -30), Vector2(-48, -54), Vector2(-24, -54), Vector2(0, -30)])
					layer.draw_polyline(heart, shade, 9.0)
					layer.draw_polyline(heart, ink, 4.0)
				"genesis":
					for i in 16:
						var ray := Vector2.from_angle(i * TAU / 16.0)
						var reach := 92.0 if i % 4 == 0 else (66.0 if i % 2 == 0 else 48.0)
						var edge := ray.orthogonal() * 5.0
						layer.draw_colored_polygon(PackedVector2Array([ray * 28 - edge, ray * reach, ray * 28 + edge]), ink)


func _multimesh(parent: Node2D, tex_path: String, count: int, smin: float, smax: float, color: Color) -> void:
	var tex: Texture2D = load(tex_path)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.instance_count = count
	var quad := QuadMesh.new()
	quad.size = Vector2(tex.get_width(), tex.get_height())
	mm.mesh = quad
	for i in count:
		var pos := Vector2(_rng.randf_range(-HALF + 40, HALF - 40), _rng.randf_range(-HALF + 40, HALF - 40))
		var s := _rng.randf_range(smin, smax)
		var rot := _rng.randf_range(-0.2, 0.2)
		if tex_path.contains("flower") or tex_path.contains("pebble") or tex_path.contains("bone"):
			rot = _rng.randf_range(0.0, TAU)
		elif tex_path.contains("grass_tuft"):
			rot = _rng.randf_range(-0.6, 0.6)
		# 크기 변화가 배치 좌표까지 확대해 전장 밖으로 밀어내지 않도록 한다.
		var t := Transform2D(rot, pos).scaled_local(Vector2(s, s))
		mm.set_instance_transform_2d(i, t)
		var c := color
		c.a *= _rng.randf_range(0.7, 1.0)
		mm.set_instance_color(i, c)
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = mm
	mmi.texture = tex
	parent.add_child(mmi)
	LightRig.make_receiver(mmi)


func _add_sprite(parent: Node2D, tex_path: String, pos: Vector2, scale_f: float = 1.0,
		rot: float = 0.0, tint: Color = Color.WHITE) -> Sprite2D:
	var tex: Texture2D = load(tex_path)
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.offset = Vector2(0, -tex.get_height() * 0.5)
	s.scale = Vector2.ONE * scale_f
	s.rotation = rot
	s.modulate = tint
	parent.add_child(s)
	LightRig.make_receiver(s)
	return s


func _build_border() -> void:
	match stage_id:
		"hive", "crater":
			_build_hive_border()
		"ship", "void":
			_build_ship_border()
		_:
			_build_forest()
	# 한 번 그린 경계 장식은 전투 중 다시 그리지 않는다.
	var trim := _node("ChapterBorder")
	trim.z_index = -2
	trim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	trim.draw.connect(_draw_border_trim.bind(trim))


func _draw_border_trim(layer: Node2D) -> void:
	var emblem := EMBLEM.texture(_chapter)
	var ink := Color("1c1932")
	var stone := _accent.darkened(0.56)
	var light := _accent.lightened(0.24)
	var seal := Color("ffda89") if GameData.stage_number(stage_key) == GameData.CHAPTER_STAGE_COUNT and not Game.is_endless() else light
	for normal in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var origin: Vector2 = normal * HALF
		var along: Vector2 = normal.orthogonal()
		layer.draw_line(origin - along * HALF, origin + along * HALF, ink, 8.0)
		layer.draw_line(origin - along * HALF, origin + along * HALF, stone, 4.0)
		for i in range(-8, 9):
			var center := origin + along * (i * 200)
			for side in [-1, 1]:
				var start : Vector2 = center + along * (24 * side)
				layer.draw_line(start, center + along * (78 * side), light, 2.0)
			# 네 방향 모두 인장은 똑바로 세우고 이동 제한 화살표와 간격을 둔다.
			var plaque: Vector2 = center + normal * 18
			layer.draw_rect(Rect2(plaque - Vector2(17, 17), Vector2(34, 34)), ink)
			layer.draw_rect(Rect2(plaque - Vector2(15, 15), Vector2(30, 30)), stone)
			layer.draw_rect(Rect2(plaque - Vector2(13, 13), Vector2(26, 26)), ink)
			layer.draw_texture_rect(emblem, Rect2(plaque - Vector2(11, 11), Vector2(22, 22)), false, seal)


func _place_border_prop(side: int, path: String, pos: Vector2, size: float, angle: float, tint: Color) -> void:
	# 바닥에 맞춘 스프라이트의 상단과 회전한 모서리까지 전장 밖에 둔다.
	var sprite := _add_sprite(_scenery, path, pos, size, angle, tint.lerp(_accent, 0.18))
	var bounds := sprite.transform * sprite.get_rect()
	match side:
		0: sprite.position.y -= maxf(0.0, bounds.end.y + HALF)
		1: sprite.position.y += maxf(0.0, HALF - bounds.position.y)
		2: sprite.position.x -= maxf(0.0, bounds.end.x + HALF)
		3: sprite.position.x += maxf(0.0, HALF - bounds.position.x)


func _build_edge_markers() -> void:
	# 각 변을 따로 표시해 모서리에서는 두 이동 제한선을 함께 보여 준다.
	for normal in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var edge := Node2D.new()
		edge.z_index = -2
		edge.position = normal * GameData.PLAYER_LIMIT
		edge.rotation = Vector2.UP.angle_to(normal)
		edge.draw.connect(_draw_edge_marker.bind(edge))
		edge.hide()
		add_child(edge)
		_edge_markers.append(edge)


func _draw_edge_marker(edge: Node2D) -> void:
	var ink := Color("16142c")
	var light := Color.WHITE if Settings.high_contrast_enabled() else _accent.lightened(0.48)
	var end := Vector2(GameData.PLAYER_LIMIT, 0)
	edge.draw_line(-end, end, ink, 5.0)
	edge.draw_line(-end, end, light, 2.0)
	# 화살촉을 경계 바깥 여백에 두고 끝을 전장 안쪽으로 향하게 한다.
	for i in range(-25, 26):
		var x := i * 64.0
		var arrow := PackedVector2Array([Vector2(x - 7, -18), Vector2(x, -11), Vector2(x + 7, -18)])
		edge.draw_polyline(arrow, ink, 6.0)
		edge.draw_polyline(arrow, light, 3.0)


func _build_forest() -> void:
	var trees := ["tree_pine_0", "tree_pine_1", "tree_pine_2", "tree_broad", "dead_tree"]
	for side in 4:
		for i in 64:
			var along := _rng.randf_range(-2150.0, 2150.0)
			var depth := _rng.randf_range(1735.0, 2110.0)
			var pos := Vector2.ZERO
			match side:
				0: pos = Vector2(along, -depth)
				1: pos = Vector2(along, depth)
				2: pos = Vector2(-depth, along)
				3: pos = Vector2(depth, along)
			var tree_name: String = trees[_rng.randi_range(0, trees.size() - 1)]
			var scale_f := _rng.randf_range(1.0, 1.65)
			if tree_name == "dead_tree":
				scale_f *= 0.9
			var tint := Color(0.78, 0.9, 0.85, 1.0).lerp(Color(1, 1, 1), _rng.randf_range(0.0, 0.45))
			_place_border_prop(side, A + "world/" + tree_name + ".png", pos, scale_f, _rng.randf_range(-0.08, 0.08), tint)


func _build_hive_border() -> void:
	var texs := ["hive_pillar", "hive_pillar", "hive_spike", "hive_spike", "hive_coral"]
	for side in 4:
		for i in 80:
			var along := _rng.randf_range(-2200.0, 2200.0)
			var depth := _rng.randf_range(1725.0, 2140.0)
			var pos := Vector2.ZERO
			match side:
				0: pos = Vector2(along, -depth)
				1: pos = Vector2(along, depth)
				2: pos = Vector2(-depth, along)
				3: pos = Vector2(depth, along)
			var name: String = texs[_rng.randi_range(0, texs.size() - 1)]
			var s := _rng.randf_range(1.0, 1.8)
			var tint := Color(0.75, 0.55, 0.9, 1.0).lerp(Color(1, 1, 1), _rng.randf_range(0.0, 0.35))
			_place_border_prop(side, A + "world/" + name + ".png", pos, s, _rng.randf_range(-0.1, 0.1), tint)


func _build_ship_border() -> void:
	var texs := ["ship_wall", "ship_wall", "ship_pylon", "ship_wall"]
	for side in 4:
		for i in 78:
			var along := _rng.randf_range(-2200.0, 2200.0)
			var depth := _rng.randf_range(1725.0, 2020.0)
			var pos := Vector2.ZERO
			match side:
				0: pos = Vector2(along, -depth)
				1: pos = Vector2(along, depth)
				2: pos = Vector2(-depth, along)
				3: pos = Vector2(depth, along)
			var name: String = texs[_rng.randi_range(0, texs.size() - 1)]
			var s := _rng.randf_range(0.9, 1.4)
			var tint := Color(0.65, 0.82, 0.9, 1.0).lerp(Color(1, 1, 1), _rng.randf_range(0.0, 0.3))
			_place_border_prop(side, A + "world/" + name + ".png", pos, s, 0.0, tint)


static func prop_path(prop_name: String) -> String:
	return A + "world/" + prop_name + ".png"


static func scenery_props(theme: String, chapter: String) -> Array:
	var props := []
	match theme:
		"hive":
			props = [
				["hive_egg", 18, 1.2], ["hive_coral", 16, 1.3], ["hive_pod", 12, 1.2],
				["hive_mound", 12, 1.3], ["hive_spike", 12, 1.1], ["alien_crystal", 6, 1.0],
				["crashed_saucer", 1, 1.25], ["hive_pillar", 4, 0.9],
			]
		"ship":
			props = [
				["ship_console", 12, 1.1], ["ship_pod", 12, 1.1], ["ship_pipes", 10, 1.2],
				["ship_vent", 10, 1.1], ["ship_pylon", 8, 1.0], ["crate", 6, 1.0],
				["barricade", 4, 1.0], ["ship_wall", 3, 0.9],
			]
		"crater":
			props = [
				["hive_egg", 14, 1.1], ["hive_coral", 18, 1.2], ["hive_pod", 12, 1.1],
				["rock_0", 16, 1.3], ["rock_1", 16, 1.2], ["alien_crystal", 10, 1.0],
				["crashed_saucer", 2, 1.25], ["scorch_0", 8, 1.0],
			]
		"void":
			props = [
				["ship_console", 12, 1.1], ["ship_pod", 10, 1.1], ["ship_pylon", 10, 1.1],
				["alien_crystal", 14, 1.1], ["ship_wall", 5, 0.9], ["crashed_saucer", 2, 1.2],
				["barricade", 4, 1.0], ["ship_vent", 10, 1.0],
			]
		_:
			props = [
				["crashed_saucer", 2, 1.35], ["crate", 7, 1.0], ["alien_crystal", 12, 1.0],
				["barricade", 6, 1.0], ["warning_sign", 5, 1.0], ["fallen_log", 7, 1.0],
				["rock_0", 9, 1.2], ["rock_1", 9, 1.1], ["bush_0", 6, 1.4], ["bush_1", 6, 1.4],
			]
	# 같은 전선에서 엄폐물과 통과 가능한 배경 소품이 같은 모습으로 등장하지 않게 한다.
	var cover_art := []
	for kind in GameData.obstacle_kinds(chapter):
		cover_art.append(GameData.DESTRUCTIBLES[kind]["texture"])
	return props.filter(func(entry): return prop_path(entry[0]) not in cover_art)


static func scenery_tint(theme: String, accent: Color) -> Color:
	var tint := Color.WHITE
	match theme:
		"ship": tint = Color(0.8, 0.92, 1.0)
		"hive": tint = Color(0.9, 0.78, 1.0)
		"crater": tint = Color(1.0, 0.66, 0.46)
		"void": tint = Color(0.7, 0.58, 1.0)
	# 경계 장식과 같은 비율로 챕터 색을 섞어 같은 지형에서도 전선을 구분한다.
	return tint.lerp(accent, 0.18)


func build_props(cover: Array) -> void:
	var props := scenery_props(stage_id, _chapter)
	var tint := scenery_tint(stage_id, _accent)
	var occupied: Array[Rect2] = []
	var to_scenery := _scenery.global_transform.affine_inverse()
	for wall in cover:
		occupied.append(to_scenery * wall.scenery_bounds())
	# 조명 수와 앞 소품의 재시도 횟수가 달라져도 각 소품은 같은 후보부터 살핀다.
	var layout := RandomNumberGenerator.new()
	for entry in props:
		var prop_name: String = entry[0]
		var path := prop_path(prop_name)
		var count: int = entry[1]
		var sc: float = entry[2]
		var texture: Texture2D = load(path)
		for i in count:
			layout.seed = ("%s:%s:%d" % [stage_key, prop_name, i]).hash()
			var prop_scale := sc * layout.randf_range(0.85, 1.15)
			var size := texture.get_size() * prop_scale
			var pos := Vector2.ZERO
			var placed := false
			for tries in 14:
				var a := layout.randf_range(0.0, TAU)
				var d := sqrt(layout.randf_range(230.0 ** 2, 1600.0 ** 2))
				pos = Vector2(cos(a), sin(a)) * d
				var bounds := Rect2(pos - Vector2(size.x * 0.5, size.y), size)
				if bounds.intersects(Rect2(-125, -160, 250, 245)):
					continue
				var blocked := false
				for other in occupied:
					if bounds.intersects(other):
						blocked = true
						break
				if blocked:
					continue
				# 작은 소품도 중심 간격을 확보해 한곳에 뭉치지 않게 한다.
				occupied.append(bounds.grow(16.0).merge(Rect2(pos - Vector2(85, 85), Vector2(170, 170))))
				placed = true
				break
			if not placed:
				continue
			var s := _add_sprite(_scenery, path, pos, prop_scale, 0.0, tint)
			var tex_size := Vector2(s.texture.get_width(), s.texture.get_height())
			if prop_name in ["crashed_saucer", "crate", "barricade", "fallen_log",
					"rock_0", "rock_1", "hive_pillar", "hive_coral", "ship_wall",
					"ship_pod", "ship_console"]:
				LightRig.add_occluder(s, tex_size, Vector2(0, -tex_size.y * 0.5))
			_add_prop_light(s, prop_name, i, tex_size)
			if prop_name == "crashed_saucer":
				var glow := Sprite2D.new()
				glow.texture = load(A + "fx/glow_green.png")
				glow.position = Vector2(0, -12)
				glow.scale = Vector2.ONE * 0.75
				glow.modulate = Color(0.5, 1.0, 0.7, 0.14)
				var mat := CanvasItemMaterial.new()
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				glow.material = mat
				s.add_child(glow)
			elif stage_id == "hive" and prop_name == "hive_egg":
				var glow := Sprite2D.new()
				glow.texture = load(A + "fx/glow_green.png")
				glow.position = Vector2(0, -18)
				glow.scale = Vector2.ONE * 0.5
				glow.modulate = Color(0.5, 1.0, 0.6, 0.22)
				var mat := CanvasItemMaterial.new()
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				glow.material = mat
				s.add_child(glow)
			elif stage_id == "ship" and (prop_name == "ship_pod" or prop_name == "ship_pylon"):
				var glow := Sprite2D.new()
				glow.texture = load(A + "fx/glow_green.png")
				glow.position = Vector2(0, -18)
				glow.scale = Vector2.ONE * 0.55
				glow.modulate = Color(0.4, 1.0, 0.95, 0.18)
				var mat := CanvasItemMaterial.new()
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				glow.material = mat
				s.add_child(glow)


func _add_prop_light(s: Sprite2D, prop_name: String, index: int, tex_size: Vector2) -> void:
	if _lights.size() >= 18:
		return
	var color := Color.WHITE
	var light_range := 150.0
	var energy := 0.7
	match prop_name:
		"crashed_saucer":
			color = Color(0.45, 1.0, 0.7)
			light_range = 260.0
			energy = 1.15
		"alien_crystal":
			if index % 3 != 0:
				return
			color = Color(0.35, 0.9, 1.0)
			light_range = 180.0
			energy = 0.72
		"hive_egg":
			if index % 4 != 0:
				return
			color = Color(0.55, 1.0, 0.55)
			light_range = 160.0
			energy = 0.82
		"hive_pod":
			if index % 3 != 0:
				return
			color = Color(0.68, 0.42, 1.0)
			light_range = 175.0
			energy = 0.76
		"hive_coral":
			if index % 5 != 0:
				return
			color = Color(0.82, 0.45, 1.0)
			light_range = 135.0
			energy = 0.58
		"ship_pod":
			if index % 3 != 0:
				return
			color = Color(0.3, 0.92, 0.95)
			light_range = 190.0
			energy = 0.8
		"ship_console":
			if index % 4 != 0:
				return
			color = Color(0.35, 0.88, 1.0)
			light_range = 150.0
			energy = 0.62
		"ship_pylon":
			if index % 3 != 0:
				return
			color = Color(0.35, 0.95, 0.9)
			light_range = 170.0
			energy = 0.7
		_:
			return
	var light := LightRig.add_point_light(s, color.lerp(_accent, 0.35), light_range, energy, false,
		Vector2(0, -tex_size.y * 0.5))
	if light == null:
		return
	_lights.append({
		"node": light, "base": float(light.get("energy")), "range": light_range,
		"phase": _rng.randf() * TAU, "speed": _rng.randf_range(1.2, 2.8),
	})


func _build_fog() -> void:
	var fog := get_node("Fog")
	var tex: Texture2D = load(A + "fx/fog.png")
	var tint := Color(0.7, 0.9, 0.9, 0.10)
	if stage_id == "hive":
		tint = Color(0.8, 0.45, 0.9, 0.13)
	elif stage_id == "ship":
		tint = Color(0.4, 0.9, 0.95, 0.10)
	elif stage_id == "crater":
		tint = Color(1.0, 0.42, 0.2, 0.12)
	elif stage_id == "void":
		tint = Color(0.55, 0.35, 1.0, 0.13)
	tint = tint.lerp(Color(_accent, tint.a), 0.6)
	for i in 4:
		var s := Sprite2D.new()
		s.texture = tex
		s.scale = Vector2(4.5, 3.0) * _rng.randf_range(0.8, 1.2)
		s.modulate = Color(tint.r, tint.g, tint.b, tint.a + i * 0.015)
		s.z_index = 0
		s.position = Vector2(_rng.randf_range(-400, 400), _rng.randf_range(-300, 300))
		fog.add_child(s)
		_fog.append(s)
		_fog_origins.append(s.position)


func _build_fireflies() -> void:
	var root := get_node("Fireflies")
	var colors := [Color(1.0, 0.86, 0.48, 0.85), Color(0.55, 1.0, 0.8, 0.7)]
	match stage_id:
		"hive":
			colors = [Color(0.65, 1.0, 0.55, 0.75), Color(0.95, 0.5, 1.0, 0.6)]
		"ship":
			colors = [Color(0.45, 1.0, 0.95, 0.8), Color(1.0, 0.55, 0.9, 0.55)]
		"crater":
			colors = [Color(1.0, 0.55, 0.24, 0.85), Color(1.0, 0.28, 0.16, 0.6)]
		"void":
			colors = [Color(0.6, 0.42, 1.0, 0.8), Color(0.9, 0.4, 1.0, 0.55)]
	for c in colors:
		_fireflies.append(_make_fireflies(root, c.lerp(Color(_accent, c.a), 0.55)))
	style_weather(_fireflies[0], _chapter)
	_wind = _fireflies[0].direction


static func style_weather(p: CPUParticles2D, chapter: String) -> void:
	# 한 층은 작은 빛으로 남기고 나머지 한 층에만 전선별 날씨를 입힌다.
	var shape: String
	var drift: Vector2
	match chapter:
		"forest", "grave":
			shape = "...##/..###/.###+/.##+./+...."
			drift = Vector2(14, 21)
			p.angular_velocity_min = -70
			p.angular_velocity_max = 70
		"frost":
			shape = "#..#..#/.#.#.#./..###../#######/..+#+../.+.#.+./+..+..+"
			drift = Vector2(-12, 32)
			p.angular_velocity_min = -22
			p.angular_velocity_max = 22
		"dunes", "ruins":
			shape = "...####/++##..."
			drift = Vector2(64, -7)
		"hive", "mire", "trench":
			shape = ".###./##..#/#...+/+...+/.+++."
			drift = Vector2(4, -23)
		"crater", "sunspot":
			shape = "..#/..#/.##/##+/.+."
			drift = Vector2(13, -36)
		"ship", "orbit":
			shape = "..##/..##/..++/..++"
			drift = Vector2(-3, 26)
		"chrono":
			shape = "#####/.###./..+../.#.#./+++++"
			drift = Vector2(-24, 4)
		"heart":
			shape = ".#.#./#####/.###./..+.."
			drift = Vector2(2, -18)
		"genesis":
			shape = "...#.../.#.#.#./..###../###.###/..+++../.+.+.+./...+..."
			drift = Vector2(9, -24)
			p.angular_velocity_min = 14
			p.angular_velocity_max = 26
		"mirror", "maze", "citadel":
			shape = "..#../.###./.##+./.++../.+..."
			drift = Vector2(-16, 12)
		_:
			shape = "..#../..#../#####/..+../..+.."
			drift = Vector2(6, -14)
	p.texture = EMBLEM.pixel_texture(shape)
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.direction = drift.normalized()
	p.spread = 16.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = drift.length() * 0.55
	p.initial_velocity_max = drift.length()
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.72, 1.0])
	var soft := Color(1, 1, 1, 0.48)
	var clear := Color(1, 1, 1, 0)
	fade.colors = PackedColorArray([clear, soft, soft, clear])
	p.color_ramp = fade


func _make_fireflies(parent: Node2D, color: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = load(A + "fx/firefly.png")
	p.amount = 55
	p.lifetime = 6.0
	p.preprocess = 4.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 360.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 12.0
	p.gravity = Vector2(0, -1.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.color = color
	p.local_coords = false
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	p.emitting = true
	parent.add_child(p)
	return p


func _apply_scenery_settings() -> void:
	_motion = Settings.animation_scale_value()
	var contrast := Settings.high_contrast_enabled()
	for edge in _edge_markers:
		edge.queue_redraw()
	get_node("Fog").visible = not contrast
	get_node("Decor").modulate.a = 0.38 if contrast else 0.85
	get_node("ChapterBorder").modulate.a = 0.35 if contrast else 0.86
	_scenery.modulate.a = 0.42 if contrast else 0.82
	for p in _fireflies:
		p.visible = not contrast and _motion > 0.0
		p.emitting = p.visible
		p.speed_scale = _motion
		var count := roundi(55.0 * Settings.particle_scale())
		if p.amount != count:
			p.amount = count


func _process(delta: float) -> void:
	_time += delta * _motion
	for entry in _lights:
		var light = entry["node"]
		if light == null or not is_instance_valid(light):
			continue
		var base: float = float(entry["base"])
		var phase: float = float(entry["phase"])
		var speed: float = float(entry["speed"])
		light.energy = base * (0.82 + 0.18 * absf(sin(_time * speed + phase)))
	if target != null and is_instance_valid(target):
		for edge in _edge_markers:
			var distance := edge.to_local(target.global_position).y
			edge.visible = distance < 220.0
			if edge.visible:
				edge.modulate.a = 1.0 - smoothstep(90.0, 220.0, distance)
		if not _fireflies[0].visible:
			return
		# 먼 안개는 느리게 따라오며 전선마다 다른 바람이 잎과 가까운 안개를 함께 움직인다.
		var wind := _wind.rotated(sin(_time * 0.56) * 0.38)
		_fireflies[0].direction = wind
		for i in _fog.size():
			var depth := (i + 1) * 0.04 * _motion
			var drift := wind * sin(_time * (0.07 + depth) + i * 2.0) * 165.0
			_fog[i].global_position = target.global_position * (1.0 - depth) + _fog_origins[i] + drift
		for p in _fireflies:
			p.global_position = target.global_position
