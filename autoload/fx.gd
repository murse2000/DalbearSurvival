extends Node

## VFX director: particles, shockwaves, beams, damage numbers, screen shake,
## impact punch, bloom pulses and the full-screen post-process.

const P := "res://assets/particles/small/kenney_"
const MAX_FX := 260
const MOBILE_FX := 90
const TEX_PATHS := {
	"star": P + "star_08.png",
	"star4": P + "star_02.png",
	"spark": P + "spark_05.png",
	"bolt": P + "spark_06.png",
	"streak": P + "spark_07.png",
	"trace": P + "trace_05.png",
	"dirt": P + "dirt_02.png",
	"smoke": P + "smoke_03.png",
	"smoke2": P + "smoke_06.png",
	"flare": P + "flare_01.png",
	"magic": P + "magic_02.png",
	"starfield": P + "magic_04.png",
	"ring": P + "circle_03.png",
	"halo": P + "circle_05.png",
	"light": P + "light_03.png",
	"rune": P + "symbol_02.png",
	"slash": P + "slash_02.png",
	"muzzle": P + "muzzle_02.png",
	"twirl": P + "twirl_01.png",
	"dirt2": P + "flame_05.png",
}

var camera: Camera2D
var fx_root: Node2D
var damage_root: Node2D
var decal_root: Node2D
var post: ShaderMaterial

var _tex := {}
var _add_mat: CanvasItemMaterial
var unshaded := CanvasItemMaterial.new()
var _font: Font

var _shake_amp := 0.0
var _shake_time := 0.0
var _shake_dur := 0.1
var _ab := 0.0
var _warp := 0.0
var _hurt_pulse := 0.0
var _low_hp := 0.0
var _bloom_base := 0.78
var _bloom_boost := 0.0
var _zoom := 1.0
var _shock := 0.0
var _speed_lines := 0.0
var _speed_color := Color(1.0, 0.82, 0.45)
var _saturation := 1.0
var _hitstop_token := 0
var _boss_slow: Tween
var _impact_wait := 0.0
var _crit_wait := 0.0
var _light_burst_count := 0
var _flash_tween: Tween
var _grade_tween: Tween
var _numbers: Array[Label] = []
var _recent_hits := {}
const HIT_GROUP_SECONDS := 0.16
var _decals: Array[Node] = []
var _rng := RandomNumberGenerator.new()
var _number_frame := -1
var _number_count := 0
var _important_count := 0


func _fx_cap() -> int:
	return Settings.fx_cap()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	for key in TEX_PATHS:
		_tex[key] = load(TEX_PATHS[key])
	_font = load("res://assets/fonts/Galmuri11.ttf")
	# 어두운 전장에서도 탄과 위성, 피해 숫자의 원래 색을 유지한다.
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	Settings.changed.connect(_on_settings_changed)


func _on_settings_changed() -> void:
	if post == null or not is_instance_valid(post):
		return
	if Settings.motion_scale_value() <= 0.0:
		_reset_screen_motion()
		_apply_screen_motion()
		if is_instance_valid(camera) and camera.has_method("reset_impact"):
			camera.reset_impact()
	if Settings.flash_scale_value() <= 0.0:
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		post.set_shader_parameter("flash", 0.0)
	post.set_shader_parameter("bloom_quality", Settings.bloom_quality())
	post.set_shader_parameter("bloom_strength", 0.0 if not Settings.bloom_enabled() else _bloom_base)


func setup(cam: Camera2D, fx: Node2D, dmg: Node2D, decals: Node2D, post_mat: ShaderMaterial) -> void:
	camera = cam
	fx_root = fx
	damage_root = dmg
	decal_root = decals
	post = post_mat
	if post != null:
		post.set_shader_parameter("bloom_strength", 0.0 if not Settings.bloom_enabled() else _bloom_base)
		post.set_shader_parameter("bloom_quality", Settings.bloom_quality())
		post.set_shader_parameter("vignette", 0.62)


func _process(delta: float) -> void:
	_impact_wait = maxf(0.0, _impact_wait - delta)
	_crit_wait = maxf(0.0, _crit_wait - delta)
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
	_ab = maxf(0.0, _ab - delta * 0.055)
	_warp = maxf(0.0, _warp - delta * 0.55)
	_hurt_pulse = maxf(0.0, _hurt_pulse - delta * 3.6)
	_bloom_boost = maxf(0.0, _bloom_boost - delta * 2.8)
	_zoom = lerpf(_zoom, 1.0, 1.0 - exp(-delta * 12.0))
	_shock = maxf(0.0, _shock - delta * 2.4)
	_speed_lines = maxf(0.0, _speed_lines - delta * 1.9)
	_saturation = lerpf(_saturation, 1.0, 1.0 - exp(-delta * 3.2))
	if post != null:
		_apply_screen_motion()
		post.set_shader_parameter("hurt", maxf(_hurt_pulse, _low_hp * 0.35))
		post.set_shader_parameter("bloom_strength", 0.0 if not Settings.bloom_enabled() else _bloom_base + _bloom_boost)
		post.set_shader_parameter("speed_color", _speed_color)
		post.set_shader_parameter("saturation", _saturation)


func _apply_screen_motion() -> void:
	post.set_shader_parameter("aberration", _ab)
	post.set_shader_parameter("warp", _warp)
	post.set_shader_parameter("zoom", _zoom)
	post.set_shader_parameter("shock", _shock)
	post.set_shader_parameter("speed_lines", _speed_lines)


func _reset_screen_motion() -> void:
	_shake_amp = 0.0
	_shake_time = 0.0
	_ab = 0.0
	_warp = 0.0
	_zoom = 1.0
	_shock = 0.0
	_speed_lines = 0.0


func teardown() -> void:
	# 재도전 시 직전 전투의 피격과 연출이 첫 프레임에 남지 않도록 한다.
	_reset_screen_motion()
	_hurt_pulse = 0.0
	_low_hp = 0.0
	_bloom_boost = 0.0
	_saturation = 1.0
	camera = null
	fx_root = null
	damage_root = null
	decal_root = null
	post = null
	_numbers.clear()
	_recent_hits.clear()
	_decals.clear()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	if _grade_tween != null and _grade_tween.is_valid():
		_grade_tween.kill()
	if _boss_slow != null and _boss_slow.is_valid():
		_boss_slow.kill()
	_impact_wait = 0.0
	_crit_wait = 0.0
	_hitstop_token += 1
	Engine.time_scale = 1.0


# ------------------------------------------------------------------ primitives
func _add(node: Node2D, additive: bool = false, parent: Node2D = null) -> void:
	var p := parent if parent != null else fx_root
	if p == null or not is_instance_valid(p):
		node.queue_free()
		return
	p.add_child(node)
	if additive:
		node.material = _add_mat


func _sprite(pos: Vector2, key: String, color: Color, scale: float, additive: bool = true) -> Sprite2D:
	if fx_root == null or not is_instance_valid(fx_root) or fx_root.get_child_count() > _fx_cap():
		return null
	var s := Sprite2D.new()
	s.texture = _tex.get(key)
	s.position = pos
	s.modulate = color
	s.scale = Vector2.ONE * scale
	_add(s, additive)
	return s


func _fade_sprite(pos: Vector2, key: String, color: Color, start_scale: float,
		end_scale: float, dur: float, additive: bool = true, rot: float = 0.0) -> void:
	if fx_root == null or not is_instance_valid(fx_root) or fx_root.get_child_count() > _fx_cap():
		return
	var s := _sprite(pos, key, color, start_scale, additive)
	if not is_instance_valid(s):
		return
	s.rotation = rot
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * end_scale, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(s, "modulate:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_property(s, "rotation", rot + _rng.randf_range(-0.4, 0.4), dur)
	tw.chain().tween_callback(s.queue_free)


func ring(pos: Vector2, color: Color, radius: float, dur: float = 0.35, key: String = "ring") -> void:
	if fx_root == null or not is_instance_valid(fx_root):
		return
	var s := _sprite(pos, key, color, 0.05, true)
	if not is_instance_valid(s):
		return
	var target := radius / 62.0
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * target, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw.tween_property(s, "modulate:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)


# 흡인 중심의 확대·회전과 독립적으로 폭발 범위를 유지하고 중심 노드와 함께 제거한다.
func well_rune(well: Node2D, color: Color, radius: float, duration: float) -> Sprite2D:
	if fx_root.get_child_count() > _fx_cap():
		return null
	var mark := Sprite2D.new()
	mark.texture = _tex["magic"]
	mark.top_level = true
	mark.scale = Vector2.ONE * (2.0 * radius / mark.texture.get_width())
	mark.modulate = Color(color, 0.38)
	_add(mark, true, well)
	mark.global_position = well.global_position
	var tw := mark.create_tween().set_parallel(true)
	tw.tween_property(mark, "rotation", PI * duration, duration)
	tw.tween_property(mark, "modulate:a", 0.65, duration)
	return mark


func rune(pos: Vector2, color: Color, radius: float, dur: float = 0.7, alpha: float = 0.85) -> void:
	if fx_root == null or not is_instance_valid(fx_root):
		return
	var s := _sprite(pos, "magic", color, radius / 64.0, true)
	if not is_instance_valid(s):
		return
	s.modulate.a = alpha
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * (radius / 48.0), dur).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "rotation", s.rotation + PI * 1.4, dur)
	tw.tween_property(s, "modulate:a", 0.0, dur)
	tw.chain().tween_callback(s.queue_free)


func particles(pos: Vector2, key: String, color: Color, amount: int, lifetime: float,
		speed_min: float, speed_max: float, size: float, spread: float = 180.0,
		gravity: Vector2 = Vector2.ZERO, additive: bool = true, spin: float = 0.0,
		direction: Vector2 = Vector2.UP) -> void:
	if fx_root == null or not is_instance_valid(fx_root) or fx_root.get_child_count() > _fx_cap():
		return
	var p := CPUParticles2D.new()
	p.texture = _tex.get(key)
	p.position = pos
	p.amount = maxi(1, int(round(float(amount) * Settings.particle_scale())))
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.92
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	p.direction = direction
	p.spread = spread
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = gravity
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.15
	p.angular_velocity_min = -spin
	p.angular_velocity_max = spin
	p.damping_min = 20.0
	p.damping_max = 60.0
	p.color = color
	p.local_coords = false
	p.emitting = true
	_add(p, additive)
	var t := get_tree().create_timer(lifetime + 0.5, false, false, false)
	t.timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
	)


# ------------------------------------------------------------------ screen
func shake(amount: float, duration: float) -> void:
	var motion := Settings.motion_scale_value()
	if motion <= 0.0:
		return
	_shake_amp = maxf(_shake_amp, amount * motion)
	_shake_dur = maxf(_shake_dur, duration)
	_shake_time = maxf(_shake_time, duration)


func get_shake_offset() -> Vector2:
	if Settings.motion_scale_value() <= 0.0:
		_shake_amp = 0.0
		_shake_time = 0.0
		return Vector2.ZERO
	if _shake_time <= 0.0:
		_shake_amp = 0.0
		return Vector2.ZERO
	var f := _shake_time / maxf(0.001, _shake_dur)
	f = f * f
	return Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake_amp * f


func punch(amount: float) -> void:
	var motion := Settings.motion_scale_value()
	if motion <= 0.0:
		return
	if camera != null and is_instance_valid(camera) and camera.has_method("punch"):
		camera.punch(amount * motion)


func flash(color: Color = Color(1, 1, 1), amount: float = 0.55, dur: float = 0.35) -> void:
	if post == null:
		return
	var intensity := Settings.flash_scale_value()
	if intensity <= 0.0:
		return
	var scaled := clampf(amount * intensity, 0.0, 1.0)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	post.set_shader_parameter("flash_color", color)
	post.set_shader_parameter("flash", scaled)
	_flash_tween = create_tween()
	_flash_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_flash_tween.tween_property(post, "shader_parameter/flash", 0.0, dur).set_ease(Tween.EASE_OUT)


func grade(color: Color, amount: float = 0.35, dur: float = 1.6) -> void:
	if post == null:
		return
	if _grade_tween != null and _grade_tween.is_valid():
		_grade_tween.kill()
	post.set_shader_parameter("grade_color", color)
	post.set_shader_parameter("grade_amount", amount)
	_grade_tween = create_tween()
	_grade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_grade_tween.tween_property(post, "shader_parameter/grade_amount", 0.0, dur).set_ease(Tween.EASE_IN)


func set_low_hp(on: bool) -> void:
	_low_hp = 1.0 if on else 0.0


func boost_bloom(amount: float) -> void:
	_bloom_boost = maxf(_bloom_boost, amount)


func impact(amount: float = 0.04, warp: float = 0.02, ab: float = 0.012) -> void:
	var motion := Settings.motion_scale_value()
	if motion <= 0.0:
		return
	punch(amount)
	_warp = maxf(_warp, warp * motion)
	_ab = maxf(_ab, ab * motion)


func screen_shock(strength: float = 0.55, zoom_amount: float = 0.025,
		line_amount: float = 0.0, color: Color = Color(1.0, 0.82, 0.45)) -> void:
	var motion := Settings.motion_scale_value()
	if motion <= 0.0:
		return
	strength *= motion
	zoom_amount *= motion
	line_amount *= motion
	_shock = maxf(_shock, strength)
	_zoom = maxf(_zoom, 1.0 + zoom_amount)
	_speed_lines = maxf(_speed_lines, line_amount)
	if line_amount > 0.0:
		_speed_color = color
	_saturation = maxf(_saturation, 1.0 + strength * 0.22)


func speed_lines(amount: float = 0.55, color: Color = Color(1.0, 0.82, 0.45)) -> void:
	var motion := Settings.motion_scale_value()
	if motion <= 0.0:
		return
	_speed_lines = maxf(_speed_lines, amount * motion)
	_speed_color = color


func light_burst(pos: Vector2, color: Color, light_range: float = 180.0,
		energy: float = 1.4, duration: float = 0.3) -> void:
	if fx_root == null or not is_instance_valid(fx_root):
		return
	var cap := mini(Settings.light_cap(), 14 if LightRig.lit_enabled() else 6)
	if _light_burst_count >= cap:
		return
	var light := LightRig.add_point_light(fx_root, color, light_range, energy, false, pos)
	if light == null:
		return
	_light_burst_count += 1
	var tw := light.create_tween()
	tw.tween_property(light, "energy", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_light_burst_count = maxi(0, _light_burst_count - 1)
		if is_instance_valid(light):
			light.queue_free()
	)


func hitstop(duration: float = 0.055, scale: float = 0.08) -> void:
	var motion := Settings.animation_scale_value()
	if motion <= 0.0 or (_boss_slow != null and _boss_slow.is_valid()):
		return
	if _impact_wait > 0.0 and duration < 0.05:
		return
	_impact_wait = 0.42
	_hitstop_token += 1
	var token := _hitstop_token
	Engine.time_scale = lerpf(1.0, scale, motion)
	await get_tree().create_timer(duration, true, false, true).timeout
	if token == _hitstop_token:
		Engine.time_scale = 1.0


func combo_tick(pos: Vector2, combo: int, color: Color) -> void:
	if combo < 3:
		return
	var t := clampf(float(combo) / 80.0, 0.0, 1.0)
	ring(pos + Vector2(0, -12), color, 18.0 + 22.0 * t, 0.2, "halo")
	particles(pos + Vector2(0, -14), "star", color, 3 + int(3 * t), 0.25,
		35, 110 + 80 * t, 0.2, 180, Vector2(0, -20), true, 180)


func combo_burst(pos: Vector2, combo: int) -> void:
	var t := clampf(float(combo) / 100.0, 0.0, 1.0)
	var color := Color(1.0, 0.82, 0.4).lerp(Color(1.0, 0.32, 0.62), t)
	ring(pos, color, 90.0 + 80.0 * t, 0.55)
	ring(pos, color.lerp(Color.WHITE, 0.25), 160.0 + 130.0 * t, 0.75, "halo")
	rune(pos, color, 120.0 + 90.0 * t, 0.9, 0.65)
	particles(pos, "star", color, 24 + int(22 * t), 0.9, 90, 300 + 160 * t, 0.34, 180, Vector2(0, -30), true, 480)
	# 캐릭터 중앙은 비워 두고 콤보의 바깥 고리와 별을 강조한다.
	grade(color, 0.04 + 0.06 * t, 0.55)
	light_burst(pos, color, 160.0 + 80.0 * t, 0.65 + 0.25 * t, 0.3)
	boost_bloom(0.15 + t * 0.2)
	speed_lines(0.12 + t * 0.15, color)
	screen_shock(0.25 + t * 0.5, 0.012 + t * 0.035, 0.0, color)
	shake(4.0 + 7.0 * t, 0.25 + 0.3 * t)
	punch(0.035 + 0.05 * t)
	if combo >= 50:
		hitstop(0.035, 0.12)
	Audio.play("levelup", 1.32 - t * 0.18, -9.0)


# ------------------------------------------------------------------ combat fx
func _release_number(label: Label, key: String) -> void:
	_numbers.erase(label)
	if not key.is_empty() and _recent_hits.get(key) == label:
		_recent_hits.erase(key)


func _merge_number(key: String, amount: float, crit: bool) -> bool:
	var label: Label = _recent_hits.get(key)
	if not is_instance_valid(label) or label.is_queued_for_deletion():
		return false
	if Game.time - float(label.get_meta("hit_time")) > HIT_GROUP_SECONDS:
		return false
	var total := float(label.get_meta("damage")) + amount
	var hits := int(label.get_meta("hits")) + 1
	label.set_meta("damage", total)
	label.set_meta("hits", hits)
	label.text = "%d%s · %d타" % [roundi(total), "!" if crit else "", hits]
	if hits == 2 and crit:
		label.add_theme_font_size_override("font_size", 28)
	return true


func damage_number(pos: Vector2, amount: float, color: Color, crit: bool = false,
		boss_hit: bool = false, incoming: bool = false, target_id: int = 0, burn: bool = false) -> void:
	if not Settings.damage_numbers_enabled():
		return
	if Settings.important_damage_only and not (crit or boss_hit or incoming):
		return
	if damage_root == null or not is_instance_valid(damage_root):
		return
	# 실제 피해량과 판정은 그대로 두고 같은 적의 같은 종류 숫자만 합친다.
	var key := ""
	if target_id != 0 and not incoming:
		key = "%d:%d" % [target_id, 2 if burn else (1 if crit else 0)]
		if _merge_number(key, amount, crit):
			return
	var mobile := OS.has_feature("mobile")
	var q := Settings.quality_index()
	var max_numbers := maxi(8, int(float([12, 24, 55][q]) * (0.6 if mobile else 1.0)))
	# 광역 공격이 한 프레임의 표시 한도를 채워도 피격 수치는 따로 표시한다.
	var frame := Engine.get_process_frames()
	if frame != _number_frame:
		_number_frame = frame
		_number_count = 0
		_important_count = 0
	var priority := 2 if boss_hit else (1 if crit else 0)
	if not incoming:
		var limit := maxi(2, int(float(4 if mobile else 8) * (0.6 if q == 0 else 1.0)))
		if _number_count >= limit and (priority == 0 or _important_count >= priority + 1):
			return
		while _numbers.size() >= max_numbers:
			var oldest: Label = _numbers[0]
			for active in _numbers:
				if int(active.get_meta("priority")) < int(oldest.get_meta("priority")):
					oldest = active
				if int(oldest.get_meta("priority")) == 0:
					break
			if int(oldest.get_meta("priority")) > priority:
				return
			_numbers.erase(oldest)
			oldest.queue_free()
		if _number_count >= limit:
			_important_count += 1
		_number_count += 1
	var l := Label.new()
	l.material = unshaded
	l.text = ("-%d" % roundi(amount)) if incoming else ("%d%s" % [roundi(amount), "!" if crit else ""])
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(300, 42)
	var motion := Settings.animation_scale_value()
	var offset := 0.0 if incoming else _rng.randf_range(-10, 10) * motion
	l.position = pos + Vector2(-150 + offset, -42 if incoming or crit else -22)
	l.scale = Vector2.ONE * 0.5 * (1.0 + 0.35 * motion if crit else 1.0)
	l.pivot_offset = Vector2(150, 21)
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", 36 if crit else (30 if incoming else 21))
	l.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32) if crit else color)
	l.add_theme_color_override("font_outline_color", Color(0.18, 0.01, 0.03, 1.0) if crit else Color(0.03, 0.04, 0.07, 1.0))
	l.add_theme_constant_override("outline_size", 8 if crit else 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_root.add_child(l)
	if incoming:
		l.z_index = 3
	else:
		l.z_index = priority
		l.set_meta("priority", priority)
		if not key.is_empty():
			l.set_meta("hit_time", Game.time)
			l.set_meta("damage", amount)
			l.set_meta("hits", 1)
			_recent_hits[key] = l
		l.tree_exiting.connect(_release_number.bind(l, key), CONNECT_ONE_SHOT)
		_numbers.append(l)
	var dur := 0.62 if crit else 0.5
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - (34 if crit else 24) * motion, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, dur * 0.65).set_delay(dur * 0.35)
	tw.tween_property(l, "scale", Vector2(0.5, 0.5), 0.12).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(l.queue_free)


func float_text(pos: Vector2, text: String, color: Color, size: int = 20) -> void:
	if damage_root == null or not is_instance_valid(damage_root):
		return
	var l := Label.new()
	l.material = unshaded
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(220, 30)
	l.position = pos + Vector2(-110, -30)
	l.scale = Vector2(0.5, 0.5)
	l.pivot_offset = Vector2(110, 15)
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_root.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 30 * Settings.animation_scale_value(), 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func crit_burst(pos: Vector2, amount: float = 0.0) -> void:
	# 한 공격이 여러 마리에게 적중해도 전체 화면 연출과 효과음은 한 번만 재생한다.
	if _crit_wait > 0.0:
		return
	_crit_wait = 0.32
	var red := Color(1.0, 0.08, 0.13)
	var hot := Color(1.0, 0.52, 0.22)
	ring(pos, hot, 48.0, 0.26, "halo")
	_fade_sprite(pos, "star4", hot, 0.65, 1.3, 0.24)
	light_burst(pos, red, 150.0, 1.8, 0.24)
	shake(3.0, 0.14)
	if amount >= 20.0:
		hitstop(0.025, 0.18)
	Audio.play("critical", _rng.randf_range(0.97, 1.04), -5.0)


func hit(pos: Vector2, color: Color, crit: bool = false, amount := 0.0,
		direction := Vector2.ZERO, mastery := 0) -> void:
	if fx_root == null:
		return
	var heavy := amount >= 120.0
	var motion := Settings.animation_scale_value()
	var axis := Vector2.UP if direction.is_zero_approx() else direction
	# 파편은 타격 방향을 따르고 숙련 외형은 기존 파티클 예산 안에서 교체한다.
	if crit or fx_root.get_child_count() < _fx_cap() * 3 / 4:
		var key := "star4" if mastery > 0 else "star"
		particles(pos, key, color, 8 if crit or heavy else 4, 0.3, 50 * motion, 175 * motion,
				0.28, 58.0, Vector2(0, 90) * motion, true, 300 * motion, axis)
		if mastery >= 2 and motion > 0.0:
			for side in [-1, 1]:
				slash(pos + axis.orthogonal() * side * 4.0, axis.angle(), color, 0.20)
		if mastery >= 3:
			_fade_sprite(pos, "star4", Color("ffe58a"), 0.6, 0.9, 0.22)
	_fade_sprite(pos, "flare", color, 0.25 if not crit else 0.4, 0.5, 0.12)
	if crit:
		crit_burst(pos, amount)
	elif heavy and _impact_wait <= 0.0 and motion > 0.0:
		punch(0.025)
		hitstop(0.024, 0.3)


func muzzle(pos: Vector2, angle: float, color: Color) -> void:
	if fx_root == null:
		return
	var s := _sprite(pos, "muzzle", color, 0.24, true)
	if is_instance_valid(s):
		s.rotation = angle
		s.scale = Vector2(0.26, 0.18)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "scale", Vector2(0.40, 0.28), 0.07)
		tw.tween_property(s, "modulate:a", 0.0, 0.09)
		tw.chain().tween_callback(s.queue_free)


func slash(pos: Vector2, angle: float, color: Color, scale: float = 0.4) -> void:
	var s := _sprite(pos, "slash", color, scale, true)
	if not is_instance_valid(s):
		return
	s.rotation = angle
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * scale * 1.5, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "rotation", angle + 0.5, 0.18)
	tw.tween_property(s, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(s.queue_free)


func enemy_death(pos: Vector2, color: Color, big: bool = false) -> void:
	if fx_root == null:
		return
	var mobile := OS.has_feature("mobile")
	var n := (18 if mobile else 26) if big else (8 if mobile else 13)
	particles(pos, "star", color, n, 0.5, 70, 220, 0.32, 180, Vector2(0, 190), true, 420)
	particles(pos, "dirt", color.darkened(0.15), n / 2 + 3, 0.65, 40, 150, 0.34, 120, Vector2(0, 240), false)
	if not mobile:
		particles(pos, "smoke", Color(color.r, color.g, color.b, 0.55), 4, 0.8, 20, 60, 0.45, 90, Vector2(0, -30), false)
	_fade_sprite(pos, "flare", color, 0.5, 1.1, 0.22)
	ring(pos, color, 34 if not big else 64, 0.3, "halo")
	if not mobile:
		death_decal(pos, color)
	shake(3.0 if not big else 7.0, 0.15 if not big else 0.3)
	if big:
		flash(color, 0.18, 0.3)
		punch(0.035)
		screen_shock(0.28, 0.012, 0.15, color)
		hitstop(0.025, 0.25)


func death_decal(pos: Vector2, color: Color) -> void:
	if not Settings.decals_enabled():
		return
	if decal_root == null or not is_instance_valid(decal_root):
		return
	var s := Sprite2D.new()
	s.texture = _tex["dirt"]
	s.position = pos
	s.rotation = _rng.randf_range(0, TAU)
	s.scale = Vector2.ONE * _rng.randf_range(0.35, 0.65)
	s.modulate = Color(color.r * 0.7, color.g * 0.8, color.b * 0.75, 0.30)
	decal_root.add_child(s)
	_decals.append(s)
	while _decals.size() > 45:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var tw := s.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(s, "modulate:a", 0.0, 4.0)
	tw.tween_callback(s.queue_free)


func pickup_fx(pos: Vector2, color: Color, value: int = 1) -> void:
	particles(pos, "star", color, 3 + mini(value, 6), 0.35, 40, 120, 0.24, 180, Vector2(0, 40), true, 260)
	if value >= 5:
		ring(pos, color, 30, 0.3, "halo")
		_fade_sprite(pos, "star4", color, 0.3, 0.6, 0.2)


func hurt(player_pos: Vector2) -> void:
	# Contact damage is constant in a horde game: keep it to a red edge pulse,
	# shake and sparks instead of washing the whole screen red.
	_hurt_pulse = 0.75
	shake(5.0, 0.24)
	impact(0.045, 0.014, 0.004)
	particles(player_pos + Vector2(0, -12), "star", Color(1.0, 0.45, 0.4), 10, 0.35, 80, 180, 0.26, 180, Vector2(0, 160), true, 300)


func chain_lightning(points: Array, color: Color) -> void:
	if fx_root == null or not is_instance_valid(fx_root) or points.size() < 2:
		return
	var line := Line2D.new()
	line.z_index = 7
	line.width = 3.0
	line.default_color = color
	line.material = _add_mat
	var jagged := PackedVector2Array()
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		for s in 6:
			var t := float(s) / 6.0
			var p := a.lerp(b, t) + Vector2(_rng.randf_range(-5, 5), _rng.randf_range(-5, 5))
			jagged.append(p)
	jagged.append(points[points.size() - 1])
	line.points = jagged
	fx_root.add_child(line)
	for p in points:
		_fade_sprite(p, "flare", color, 0.18, 0.4, 0.18)
	var tw := line.create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.22)
	tw.tween_callback(line.queue_free)
	Audio.play("laser", 1.25, -9.0)


func explosion(pos: Vector2, color: Color, size: float = 1.0) -> void:
	if fx_root == null or not is_instance_valid(fx_root):
		return
	ring(pos, color, 70.0 * size, 0.4, "ring")
	ring(pos, color, 110.0 * size, 0.55, "halo")
	rune(pos, color, 80.0 * size, 0.5, 0.5)
	particles(pos, "star", color, int(16 * size) + 4, 0.5, 90, 260 * size, 0.32, 180, Vector2(0, 120), true, 300)
	particles(pos, "smoke", Color(color.r, color.g, color.b, 0.5), 4, 0.8, 30, 90, 0.45, 100, Vector2(0, -30), false)
	_fade_sprite(pos, "flare", color, 0.5 * size, 1.4 * size, 0.3)
	flash(Color(color.r, color.g, color.b), 0.10, 0.25)
	boost_bloom(0.25)
	shake(5.0 * size, 0.3)
	punch(0.04 * size)
	screen_shock(0.22 * size, 0.009 * size, 0.10, color)
	light_burst(pos, color, 155.0 * size, 1.35 * size, 0.32)
	death_decal(pos, color)


func pulse_fx(pos: Vector2, radius: float, color: Color) -> void:
	ring(pos, color, radius, 0.45, "ring")
	ring(pos + Vector2(0, -8), color, radius * 0.7, 0.32, "halo")
	rune(pos + Vector2(0, -4), color, radius * 0.8, 0.55, 0.45)
	# keep the center clear so the bear stays readable
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.2
		var p := pos + Vector2.from_angle(a) * radius * 0.58
		particles(p, "star", color, 4, 0.5, radius * 0.7, radius * 1.4, 0.3, 100, Vector2.ZERO, true, 300)
	flash(color, 0.08, 0.2)
	boost_bloom(0.25)
	shake(4.5, 0.25)
	punch(0.035)
	screen_shock(0.30, 0.016, 0.18, color)


func laser_fx(start: Vector2, end: Vector2, color: Color, width: float) -> void:
	if fx_root == null or not is_instance_valid(fx_root):
		return
	var dir := end - start
	var length := dir.length()
	if length < 2.0:
		return
	var holder := Node2D.new()
	holder.position = start
	holder.rotation = dir.angle()
	fx_root.add_child(holder)
	var beam := Sprite2D.new()
	beam.texture = load("res://assets/art/fx/laser_beam.png")
	beam.offset.x = beam.texture.get_width() * 0.5
	beam.scale = Vector2(length / 96.0, maxf(0.7, width / 24.0))
	beam.modulate = color
	holder.add_child(beam)
	beam.material = _add_mat
	var glow := Sprite2D.new()
	glow.texture = beam.texture
	glow.offset.x = beam.offset.x
	glow.scale = Vector2(length / 96.0, maxf(1.6, width / 12.0))
	glow.modulate = Color(color.r, color.g, color.b, 0.18)
	holder.add_child(glow)
	glow.material = _add_mat
	# electric arcs along the beam
	for i in 2:
		var arc := Sprite2D.new()
		arc.texture = _tex["streak"]
		arc.centered = false
		arc.position.y = _rng.randf_range(-width * 0.5, width * 0.5)
		arc.scale = Vector2(length / 128.0, _rng.randf_range(0.25, 0.6))
		arc.modulate = Color(0.95, 1.0, 0.95, 0.55)
		arc.rotation = _rng.randf_range(-0.08, 0.08)
		holder.add_child(arc)
		arc.material = _add_mat
	# muzzle + tip
	_fade_sprite(start, "flare", color, 0.55, 1.1, 0.18)
	_fade_sprite(end, "star4", color, 0.45, 0.9, 0.26)
	for i in 8:
		var pp := start + dir * _rng.randf_range(0.2, 1.0)
		particles(pp, "star", color, 2, 0.35, 20, 90, 0.22, 180, Vector2.ZERO, true, 200)
	flash(color, 0.20, 0.24)
	boost_bloom(0.45)
	shake(5.5, 0.22)
	punch(0.04)
	screen_shock(0.36, 0.018, 0.22, color)
	var tw := holder.create_tween()
	tw.tween_property(holder, "modulate:a", 0.0, 0.24).set_ease(Tween.EASE_IN)
	tw.tween_callback(holder.queue_free)


func levelup_burst(pos: Vector2) -> void:
	if fx_root == null:
		return
	ring(pos, Color(1.0, 0.86, 0.4), 150, 0.8)
	ring(pos, Color(0.7, 1.0, 0.85), 210, 1.0, "halo")
	rune(pos, Color(1.0, 0.82, 0.35), 170, 1.1)
	particles(pos, "star", Color(1.0, 0.9, 0.5), 60, 1.2, 80, 320, 0.36, 180, Vector2(0, -40), true, 450)
	particles(pos, "spark", Color(1.0, 0.95, 0.7), 20, 0.8, 120, 320, 0.3, 80, Vector2.ZERO, true, 0)
	_fade_sprite(pos, "flare", Color(1.0, 0.9, 0.6), 1.2, 3.0, 0.6)
	flash(Color(1.0, 0.87, 0.52), 0.42, 0.65)
	boost_bloom(1.2)
	shake(6.0, 0.4)
	punch(0.07)
	screen_shock(0.65, 0.045, 0.55, Color(1.0, 0.86, 0.42))
	light_burst(pos, Color(1.0, 0.86, 0.42), 380.0, 2.6, 0.7)
	grade(Color(1.0, 0.75, 0.35), 0.16, 1.0)


func evolution_burst(pos: Vector2, tint: Color) -> void:
	if fx_root == null:
		return
	rune(pos, tint, 115.0, 0.7)
	ring(pos, tint, 175.0, 0.65, "halo")
	particles(pos, "star4", tint.lightened(0.3), 25, 0.8, 70, 230, 0.38, 180, Vector2.ZERO, true, 240)
	if Settings.animation_scale_value() > 0.0:
		for i in 5:
			var angle := TAU * i / 5.0
			slash(pos + Vector2.from_angle(angle) * 48.0, angle + PI * 0.5, tint, 0.58)
	flash(tint, 0.30, 0.62)
	screen_shock(0.65, 0.045, 0.55, tint)
	shake(7.0, 0.5)


func boss_spawn(pos: Vector2) -> void:
	if fx_root == null:
		return
	rune(pos, Color(0.75, 0.45, 1.0), 220, 1.6)
	rune(pos, Color(0.45, 1.0, 0.75), 320, 1.9)
	ring(pos, Color(0.75, 0.45, 1.0), 260, 1.0)
	ring(pos, Color(1.0, 0.5, 0.8), 340, 1.4, "halo")
	particles(pos, "star", Color(0.8, 0.55, 1.0), 50, 1.4, 60, 260, 0.4, 180, Vector2(0, -60), true, 400)
	# descending beam
	var beam := Sprite2D.new()
	beam.texture = load("res://assets/art/char/boss_beam.png")
	beam.position = pos + Vector2(0, -150)
	beam.scale = Vector2(2.4, 1.5)
	beam.modulate = Color(0.7, 1.0, 0.85, 0.9)
	beam.material = _add_mat
	_add(beam, true)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(beam, "modulate:a", 0.0, 1.5)
	tw.tween_property(beam, "scale:x", 4.0, 1.5)
	tw.chain().tween_callback(beam.queue_free)
	flash(Color(0.65, 0.4, 1.0), 0.4, 0.8)
	grade(Color(0.6, 0.35, 0.9), 0.35, 2.4)
	boost_bloom(0.8)
	shake(11.0, 0.8)
	punch(0.09)
	screen_shock(0.62, 0.04, 0.58, Color(0.75, 0.45, 1.0))
	light_burst(pos, Color(0.75, 0.45, 1.0), 420.0, 2.2, 0.75)


func boss_death(pos: Vector2) -> void:
	_boss_death_sequence(pos)


func _boss_death_sequence(pos: Vector2) -> void:
	if fx_root == null:
		return
	# 연속 폭발의 타격 정지가 감속을 덮어쓰지 않도록 실제 시간 기준으로 한 번만 제어한다.
	_hitstop_token += 1
	Engine.time_scale = 1.0
	_boss_slow = create_tween().set_ignore_time_scale(true)
	_boss_slow.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_boss_slow.tween_property(Engine, "time_scale", lerpf(1.0, 0.35, Settings.animation_scale_value()), 0.08)
	_boss_slow.tween_interval(0.38)
	_boss_slow.tween_property(Engine, "time_scale", 1.0, 0.26)
	var battle := fx_root
	for i in 6:
		var offset := Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-60, 50))
		enemy_death(pos + offset, Color(1.0, 0.6 - i * 0.05, 0.25 + i * 0.06))
		light_burst(pos + offset, Color(1.0, 0.62, 0.28), 230.0, 1.8, 0.55)
		await get_tree().create_timer(0.12, true, false, true).timeout
		if not is_instance_valid(battle) or battle != fx_root:
			return
	flash(Color(1.0, 1.0, 0.92), 0.9, 1.2)
	ring(pos, Color(1.0, 0.9, 0.6), 520, 1.4)
	particles(pos, "star", Color(1.0, 0.85, 0.5), 90, 2.0, 100, 480, 0.45, 180, Vector2(0, 120), true, 500)
	light_burst(pos, Color(1.0, 0.82, 0.42), 620.0, 3.4, 1.2)
	boost_bloom(1.8)
	shake(16.0, 1.3)
	punch(0.12)
	screen_shock(1.0, 0.075, 0.9, Color(1.0, 0.82, 0.4))
	grade(Color(1.0, 0.78, 0.35), 0.3, 2.2)
