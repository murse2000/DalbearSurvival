extends Control

## 선택한 전장 하나만 실제 전투 소재로 꾸민다.
const World := preload("res://scripts/world.gd")
const SHADOW := preload("res://assets/art/char/shadow.png")
const LIGHT := preload("res://assets/art/fx/glow_gold.png")

var _ground: Texture2D
var _boss := false
var _tint: Color
var _accent: Color
var caption: String


func setup(stage_id: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var stage := GameData.stage(stage_id)
	_ground = load(World.ground_path(stage))
	_tint = stage.tint
	_accent = stage.accent
	_boss = stage.is_chapter_boss
	var opponent_id := String(stage.boss) if _boss else GameData.chapter_enemy_id(stage_id)
	var opponent := GameData.enemy_data(opponent_id)
	var name_text := GameData.chapter_boss_name(stage_id) if _boss else String(opponent.name)
	caption = "%s  ·  %s" % [stage.stage_label, name_text]
	var enemy := Sprite2D.new()
	enemy.texture = GameData.enemy_texture(opponent_id)
	enemy.texture_filter = GameData.enemy_filter(enemy.texture)
	var extent := 68.0 if _boss else 46.0
	var bounds := enemy.texture.get_size()
	var dimensions := (bounds * (extent / maxf(bounds.x, bounds.y))).round()
	enemy.centered = false
	enemy.scale = dimensions / bounds
	enemy.position = Vector2(58 - dimensions.x * 0.5, 103 - dimensions.y).round()
	add_child(enemy)
	if not Settings.high_contrast_enabled():
		_add_scenery(stage)
	# 같은 전장에 다시 들어오거나 화면을 회전해도 같은 엄폐물을 보여 준다.
	var kinds := GameData.obstacle_kinds(stage.chapter)
	var kind := String(kinds[(int(stage.chapter_stage) - 1) % kinds.size()])
	var cover := Sprite2D.new()
	cover.texture = GameData.obstacle_texture(kind)
	cover.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if cover.texture is AtlasTexture else CanvasItem.TEXTURE_FILTER_NEAREST
	var tint: Color = GameData.DESTRUCTIBLES[kind].get("color", Color.WHITE)
	cover.modulate = tint.lerp(Color.WHITE, 0.35)
	cover.offset.y = -cover.texture.get_height() * 0.5
	cover.position = Vector2(108, 94)
	cover.scale = Vector2.ONE * minf(30.0 / cover.texture.get_width(), 42.0 / cover.texture.get_height())
	add_child(cover)
	var motion := Settings.animation_scale_value()
	if motion > 0.0 and not Settings.high_contrast_enabled():
		var weather := CPUParticles2D.new()
		World.style_weather(weather, stage.chapter)
		weather.local_coords = true
		weather.amount = roundi(14 * Settings.particle_scale())
		weather.lifetime = 2.5
		weather.preprocess = 2.0
		weather.speed_scale = motion
		weather.position = size * 0.5 - weather.direction * 20.0
		weather.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		weather.emission_rect_extents = size * 0.5
		weather.color = _accent.lightened(0.38)
		add_child(weather)
	var bear := preload("res://scripts/ui/bear_preview.gd").new()
	bear.setup(Game.selected_character, Vector2(158, 74), 2.0)
	add_child(bear)
	bear.animate(true, false)
	bear.greet()


func _add_scenery(stage: Dictionary) -> void:
	var theme := World.theme_for(stage)
	var props := World.scenery_props(theme, stage.chapter)
	var tint := World.scenery_tint(theme, _accent)
	tint.a = 0.82
	# 화면 전환과 무관하게 같은 전선의 양쪽 가장자리에 서로 다른 소품을 둔다.
	for i in mini(2, props.size()):
		var index := posmod(String(stage.chapter).hash() + int(stage.chapter_stage) + i, props.size())
		var prop := Sprite2D.new()
		prop.texture = load(World.prop_path(props[index][0]))
		var bounds := prop.texture.get_size()
		var width := 24.0 if _boss and i == 0 else 30.0
		prop.scale = Vector2.ONE * minf(width / bounds.x, 40.0 / bounds.y)
		prop.offset.y = -bounds.y * 0.5
		prop.position = Vector2(9, 91) if i == 0 else Vector2(size.x - 7, 101)
		prop.modulate = tint
		add_child(prop)


func _draw() -> void:
	# 풍경 하단을 네 픽셀 단위로 나누어 실제 전장 바닥과 연결한다.
	var strip := Vector2(size.x, 40)
	var source := (_ground.get_size() - strip) * 0.5
	for i in 5:
		var offset := Vector2(0, i * 4)
		var band := Vector2(strip.x, 4 if i < 4 else 24)
		var tint := _tint.darkened(0.18)
		tint.a = (i + 1) * 0.2
		draw_texture_rect_region(_ground, Rect2(Vector2(0, size.y - strip.y) + offset, band), Rect2(source + offset, band), tint)
	if not Settings.high_contrast_enabled():
		draw_texture_rect(LIGHT, Rect2(106, 24, 104, 104), false, Color(_accent, 0.48))
	draw_texture_rect(SHADOW, Rect2(128, 97, 60, 15), false, Color(1, 1, 1, 0.7))
	draw_texture_rect(SHADOW, Rect2(31, 96, 54, 12), false, Color(1, 1, 1, 0.7))
	draw_texture_rect(SHADOW, Rect2(92, 90, 32, 8), false, Color(1, 1, 1, 0.55))
