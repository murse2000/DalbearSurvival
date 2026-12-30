extends Node2D

## 무기, 탄환, 돌진으로 파괴되는 전장 엄폐물.

const BURST_RADIUS := {"acid": 74.0, "shock": 82.0, "shard": 58.0}
const FRAGILE_RATIO := 0.25
const BLOCK_DURATION := 0.8
const MARKER_RANGE := 110.0

var manager
var kind := ""
var radius := 24.0
var hp := 100.0
var max_hp := 100.0
var color := Color.WHITE
var drop_value := 1
var burst := ""
var dead := false
var _sprite: Sprite2D
var _shadow: Sprite2D
var _flash := 0.0
var _base_scale := Vector2.ONE
var _footprint: Node2D
var _impact_tween: Tween
var _block_time := 0.0
var _block_sectors := PackedFloat32Array()
var _hp_before_block := 0.0


func setup(kind_id: String, manager_ref) -> void:
	_block_sectors.resize(8)
	kind = kind_id
	manager = manager_ref
	var data: Dictionary = GameData.DESTRUCTIBLES.get(kind, {})
	radius = float(data.get("radius", 24.0))
	hp = float(data.get("hp", 100.0))
	max_hp = hp
	color = data.get("color", Color.WHITE)
	drop_value = int(data.get("drop", 1))
	burst = String(data.get("burst", ""))
	var tex := GameData.obstacle_texture(kind)
	_shadow = Sprite2D.new()
	_shadow.texture = load("res://assets/art/char/shadow_big.png")
	_shadow.modulate = Color(1, 1, 1, 0.38)
	_shadow.scale = Vector2(1.15, 0.75)
	_shadow.position = Vector2(0, 3)
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.offset = Vector2(0, -tex.get_height() * 0.5)
	# 숲의 나무와 석문은 기존 충돌 반경에 맞춰 표시한다.
	if tex is AtlasTexture:
		_sprite.scale = Vector2.ONE * radius * 2.6 / tex.get_width()
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	elif kind in ["crater_boulder", "crater_spire", "void_reactor", "void_crystal"]:
		_sprite.scale = Vector2.ONE * radius * 2.4 / tex.get_width()
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.modulate = color.lerp(Color.WHITE, 0.35)
	add_child(_sprite)
	_base_scale = _sprite.scale
	_footprint = Node2D.new()
	var marker_material := CanvasItemMaterial.new()
	marker_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_footprint.material = marker_material
	_footprint.draw.connect(_draw_footprint)
	Settings.changed.connect(_footprint.queue_redraw)
	_footprint.hide()
	add_child(_footprint)
	LightRig.make_receiver(_sprite)
	var tex_size := tex.get_size() * _base_scale
	LightRig.add_occluder(self, tex_size, Vector2(0, -tex_size.y * 0.5))
	if kind in ["forest_crystal", "hive_egg", "ship_pod"]:
		LightRig.add_point_light(self, color, 125.0, 0.42, false,
			Vector2(0, -tex_size.y * 0.45))


func scenery_bounds() -> Rect2:
	# 그림과 발밑 충돌 표시, 내구도 막대가 쓰는 영역을 함께 비운다.
	var body := _sprite.global_transform * _sprite.get_rect()
	var half_width := maxf(radius, 22.0)
	var foot := Rect2(global_position - Vector2(half_width, radius), Vector2(half_width * 2.0, radius * 2.0 + 13.0))
	var shield := Rect2(-40, roundf(radius) + 1, 16, 17)
	shield.position += global_position
	var bounds := body.merge(foot).merge(shield)
	if BURST_RADIUS.has(burst):
		var reach := Vector2.ONE * float(BURST_RADIUS[burst])
		bounds = bounds.merge(Rect2(global_position - reach, reach * 2.0))
	return bounds.grow(6.0)


func _draw_footprint() -> void:
	# 분리된 짧은 호로 이동 경계를 표시해 적의 공격 예고 원과 구분한다.
	var ink := Color("221b32")
	var edge := Color.WHITE if Settings.high_contrast_enabled() else color.lightened(0.45)
	var fragile := hp <= max_hp * FRAGILE_RATIO
	if fragile and BURST_RADIUS.has(burst):
		_draw_burst_range(ink)
	for i in 4:
		var angle := PI * 0.5 * i
		_footprint.draw_arc(Vector2.ZERO, radius, angle - 0.42, angle + 0.42, 8, ink, 4.0)
		_footprint.draw_arc(Vector2.ZERO, radius, angle - 0.42, angle + 0.42, 8, edge, 2.0)
	if hp < max_hp:
		var y := roundf(radius) + 5.0
		var ratio := hp / max_hp
		var fill := Color("ff916b") if fragile else Color("70ebcf")
		_footprint.draw_rect(Rect2(-22, y, 44, 8), ink)
		if _block_time > 0.0:
			_footprint.draw_rect(Rect2(-20, y + 2, ceilf(40.0 * _hp_before_block / max_hp), 4), Color("e5ae54"))
		_footprint.draw_rect(Rect2(-20, y + 2, ceilf(40.0 * ratio), 4), Color.WHITE if Settings.high_contrast_enabled() else fill)
		for tick in [-10, 0, 10]:
			_footprint.draw_rect(Rect2(tick, y + 2, 1, 4), ink)
	if _block_time > 0.0 or fragile:
		_draw_block(ink, fragile)


func _draw_burst_range(ink: Color) -> void:
	# 적 공격의 연속된 경고선과 구별하도록 파괴 효과의 범위는 점선으로 그린다.
	var reach: float = BURST_RADIUS[burst]
	var tint := Color("9bff82") if burst == "acid" else Color("73eeff")
	if Settings.high_contrast_enabled():
		tint = Color.WHITE
	for i in 20:
		var angle := TAU * i / 20.0
		var start := Vector2.from_angle(angle - 0.065) * reach
		var end := Vector2.from_angle(angle + 0.065) * reach
		_footprint.draw_line(start, end, ink, 4.0)
		_footprint.draw_line(start, end, tint, 2.0)


func _draw_block(ink: Color, fragile: bool) -> void:
	var tint := Color.WHITE if Settings.high_contrast_enabled() else Color("83efff")
	for i in _block_sectors.size():
		if _block_sectors[i] <= 0.0:
			continue
		var angle := i * PI * 0.25
		_footprint.draw_arc(Vector2.ZERO, radius, angle - 0.31, angle + 0.31, 8, ink, 7.0)
		_footprint.draw_arc(Vector2.ZERO, radius, angle - 0.31, angle + 0.31, 8, tint, 3.0)
		var tip := (Vector2.from_angle(angle) * (radius + 5.0)).round()
		_footprint.draw_rect(Rect2(tip - Vector2(3, 3), Vector2(6, 6)), ink)
		_footprint.draw_rect(Rect2(tip - Vector2(2, 2), Vector2(4, 4)), tint)
	if fragile and not Settings.high_contrast_enabled():
		tint = Color("ff916b")
	# 방패는 충돌 방향에 관계없이 내구도 막대 왼쪽에 세운다.
	var center := Vector2(-32, roundf(radius) + 9.0)
	var shield := PackedVector2Array([
		center + Vector2(-7, -7), center + Vector2(7, -7), center + Vector2(7, 1),
		center + Vector2(4, 5), center + Vector2(0, 8), center + Vector2(-4, 5),
		center + Vector2(-7, 1), center + Vector2(-7, -7)])
	_footprint.draw_colored_polygon(shield.slice(0, 7), ink)
	_footprint.draw_polyline(shield, tint, 2.0)
	if fragile:
		_footprint.draw_polyline(PackedVector2Array([
			center + Vector2(2, -7), center + Vector2(-2, -1),
			center + Vector2(2, -1), center + Vector2(-1, 7)]), tint, 2.0)
	else:
		_footprint.draw_line(center + Vector2(0, -3), center + Vector2(0, 3), tint, 2.0)


func _process(delta: float) -> void:
	if dead:
		return
	if _block_time > 0.0:
		_block_time = 0.0
		for i in _block_sectors.size():
			if _block_sectors[i] <= 0.0:
				continue
			_block_sectors[i] = maxf(0.0, _block_sectors[i] - delta)
			_block_time = maxf(_block_time, _block_sectors[i])
			if _block_sectors[i] == 0.0:
				_footprint.queue_redraw()
	if is_instance_valid(manager) and is_instance_valid(manager.player):
		var reach := radius + MARKER_RANGE + (20.0 if _footprint.visible else 0.0)
		var near_player := global_position.distance_squared_to(manager.player.global_position) <= reach * reach
		var show_marker := near_player or _block_time > 0.0
		if show_marker != _footprint.visible:
			_footprint.visible = show_marker
			if show_marker:
				_footprint.queue_redraw()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		if _sprite != null:
			var base := color.lerp(Color.WHITE, 0.35)
			_sprite.modulate = base.lerp(Color(2.2, 2.2, 2.2), Settings.flash_scale_value() * _flash / 0.08)


func take_damage(amount: float, from_pos: Vector2, blocked_shot: bool = false) -> void:
	if dead:
		return
	if blocked_shot:
		# 한 번에 날아온 탄막은 첫 충돌 직전부터의 손실을 함께 표시한다.
		if _block_time <= BLOCK_DURATION - 0.3:
			_hp_before_block = hp
		_block_time = BLOCK_DURATION
		var sector := posmod(roundi(global_position.angle_to_point(from_pos) / (PI * 0.25)), 8)
		_block_sectors[sector] = BLOCK_DURATION
		_footprint.show()
	elif _block_time > 0.0:
		_hp_before_block = maxf(0.0, _hp_before_block - amount)
	hp -= amount
	if _footprint.visible:
		_footprint.queue_redraw()
	_flash = 0.08
	if blocked_shot:
		FX.hit(from_pos, Color("83efff"), false)
	else:
		FX.hit(global_position + Vector2(0, -radius * 0.7), color, false)
		FX.shake(0.8, 0.08)
	if _impact_tween != null and _impact_tween.is_valid():
		_impact_tween.kill()
	var motion := Settings.animation_scale_value()
	_sprite.scale = _base_scale * (1.0 + 0.08 * motion)
	if motion > 0.0 and hp > 0.0:
		_impact_tween = create_tween()
		_impact_tween.tween_property(_sprite, "scale", _base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if hp <= 0.0:
		_shatter(from_pos)


func _shatter(from_pos: Vector2) -> void:
	if dead:
		return
	dead = true
	if manager != null:
		if _block_time > 0.0 and is_instance_valid(manager.player) and global_position.distance_to(manager.player.global_position) <= radius + MARKER_RANGE:
			FX.float_text(global_position - Vector2(0, radius), "엄폐물 파괴", Color.WHITE if Settings.high_contrast_enabled() else Color("ffbb84"), 18)
		manager.on_obstacle_died(self)
		manager.drop_xp(global_position, drop_value, false)
	var shard_color := color
	FX.explosion(global_position + Vector2(0, -radius * 0.5), shard_color, 0.8)
	if not BURST_RADIUS.has(burst):
		FX.ring(global_position, shard_color, radius * 2.2, 0.45)
	FX.particles(global_position + Vector2(0, -radius * 0.5), "dirt", shard_color,
		12, 0.7, 40, 180, 0.35, 180, Vector2(0, 220), false)
	FX.particles(global_position + Vector2(0, -radius * 0.5), "spark", shard_color,
		10, 0.5, 60, 220, 0.28, 180, Vector2(0, 90), true)
	FX.shake(3.5, 0.25)
	Audio.play("kill", 0.75, -4.0)
	if burst == "acid" and manager != null:
		FX.flash(Color(0.5, 1.0, 0.5), 0.06, 0.18)
		FX.ring(global_position, Color(0.5, 1.0, 0.5), BURST_RADIUS[burst], 0.45)
		manager.damage_circle(global_position, BURST_RADIUS[burst], 12.0, 100.0, manager.player, "", "cover_burst")
	elif burst == "shock" and manager != null:
		FX.flash(Color(0.4, 0.9, 1.0), 0.07, 0.2)
		FX.ring(global_position, Color(0.4, 0.9, 1.0), BURST_RADIUS[burst], 0.45)
		manager.damage_circle(global_position, BURST_RADIUS[burst], 15.0, 120.0, manager.player, "", "cover_burst")
	elif burst == "shard" and manager != null:
		FX.ring(global_position, Color(0.45, 1.0, 1.0), BURST_RADIUS[burst], 0.45)
		FX.particles(global_position, "star", Color(0.45, 1.0, 1.0), 14, 0.55, 60, 230, 0.3, 180, Vector2.ZERO, true)
		manager.damage_circle(global_position, BURST_RADIUS[burst], 8.0, 60.0, manager.player, "", "cover_burst")
	queue_free()
