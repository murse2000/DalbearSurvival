class_name Player
extends Node2D

signal hp_changed(current: float, maximum: float)
signal stats_changed
signal control_used(action: int)
signal input_device_changed
signal active_pad_disconnected
const KEYBOARD := -1
const TOUCH := -2
var input_device := KEYBOARD
signal revived
signal died

const WEAPON_SCRIPTS := {
	"moon_shot": preload("res://scripts/weapons/moon_shot_weapon.gd"),
	"satellite": preload("res://scripts/weapons/satellite_weapon.gd"),
	"pulse": preload("res://scripts/weapons/pulse_weapon.gd"),
	"laser": preload("res://scripts/weapons/laser_weapon.gd"),
	"meteor": preload("res://scripts/weapons/meteor_weapon.gd"),
	"chain": preload("res://scripts/weapons/chain_weapon.gd"),
	"singularity": preload("res://scripts/weapons/singularity_weapon.gd"),
	"blades": preload("res://scripts/weapons/blades_weapon.gd"),
}
const PICKUP_TEXTURES := {
	0: preload("res://assets/art/fx/gem_0.png"),
	1: preload("res://assets/art/fx/gem_1.png"),
	2: preload("res://assets/art/fx/gem_2.png"),
}
const DASH_SPEED := 560.0
const CARD_HEAL := 35.0
const HEART_HEAL := 20.0
const REVIVE_GUARD := 2.5
const RESUME_GUARD := 2.0
const RESUME_GUARD_INTERVAL := 8.0
const MIN_COOLDOWN_MULT := 0.3
const MAX_CRIT := 0.9
const CARD_GUARD := 3.0
const CARD_XP := 30
const CARD_NOVA := 120.0
const DASH_TIME := 0.16
const DASH_GUARD := DASH_TIME + 0.12
const DASH_IMPACTS := 8
const DASH_COOLDOWN := 2.0
const DASH_BUFFER := 0.12
const ULTIMATE_MAX := 100.0
const ULTIMATE_GUARD := 1.3
const ULTIMATE_RADIUS := 470.0
const ULTIMATE_OFFSET := Vector2(0, -10)
const ULTIMATE_PER_KILL := 1.6
const ULTIMATE_STRIKES := 6
const STRIKE_RADIUS := 88.0
const STRIKE_DELAY := 0.1
const STRIKE_INTERVAL := 0.07
const STRIKE_SPAN := STRIKE_DELAY + (ULTIMATE_STRIKES - 1) * STRIKE_INTERVAL

var max_hp := 100.0
var hp := 100.0
var speed := 122.0
var damage_mult := 1.0
var cooldown_mult := 1.0
var pickup_radius := 48.0
var armor := 0.0
var crit := 0.05
var crit_mult := 1.75
var regen := 0.0

var weapon_levels := {}
var weapon_damage := {}
var weapon_kills := Game.run_weapon_kills
var weapon_mastery := {}
var target_damage := {}
var target_damage_start := 0.0
var skill_damage_start := 0.0
const EMPTY_ULTIMATE_STATS := {"casts": 0, "burst_hits": 0, "strike_hits": 0, "cleared": 0, "since": 0.0}
var ultimate_stats := EMPTY_ULTIMATE_STATS.duplicate()
var synergy_totals := {}
var evolution_marks := {}
var weapon_acquired_at := {}
var companion_healing := 0.0
const HEAL_SOURCES := ["life_circuit", "moonlight_tempest", "companion", "regen", "heart", "card"]
var healing_totals := {}
var healing_start := 0.0
var summons_blocked := 0
var companion
var damage_start := 0.0
var passive_levels := {}
var weapons := {}
var evolutions := {}
var banned := {}
var evolution_goal := ""
var relics: Array = []
var relic_mods := {}
var gear_revives := 0
var run_bonuses: Dictionary = {}
var revive_charges := 0
var revives_used := 0
var xp_mult := 1.0
var xp_fraction := 0.0
var _evo_notified := {}
var character: Dictionary = {}
var character_color := Color(1.0, 0.82, 0.45)
var manager: Node
var touch_controls
var look_dir := Vector2.DOWN
var radius := 10.0
var dead := false
var fatal_hit := {}
const HIT_HISTORY_LIMIT := 5
var recent_hits: Array[Dictionary] = []
var hit_totals := {}
var partial_hit_totals := false
var _guard_duration := 0.0
var _resume_guard_ready_at := 0.0
var _revive_guard := false
# 프레임 중간의 공격 판정에 사용할 이동 경로와 보호 시간이다.
var frame_guard := 0.0
var _frame_delta := 0.0
var _walk_start_position := Vector2.ZERO
var _walk_duration := 0.0
# 장애물 보정 후의 월드 좌표와 프레임 내 경과 비율을 보상 판정에 공유한다.
var dash_path: Array[Vector3] = []
var movement_start := Vector2.ZERO
var invuln := 0.0:
	set(value):
		if value > invuln:
			_guard_duration = value
		if _revive_guard and (value <= 0.0 or value > invuln):
			_revive_guard = false
			_dash_gauge.queue_redraw()
		invuln = value
var dash_cd := 0.0
var dash_cd_max := DASH_COOLDOWN
var dash_time := 0.0
var _dash_impacts_done := 0
var dash_dir := Vector2.DOWN
var _queued_dash := Vector2.ZERO
var ultimate_charge := 0.0
var ultimate_max := ULTIMATE_MAX
var pending_strikes: Array[Dictionary] = []
var _strike_marks: Node2D
var _cast_left := 0.0

var _space_down := false
var _dash_pressed := false
var _ultimate_pressed := false
var _q_down := false
var _joy_dash_down := false
var _joy_ult_down := false
var _last_kills := 0
const DashEcho := preload("res://scripts/dash_echo.gd")
var _dash_echoes: Array[DashEcho] = []
var _last_echo := Vector2.ZERO

var _sprite: Sprite2D
var _cape: Node2D
var _attack_left := 0.0
var _attack_side := 0.0
var _face := CharacterData.Face.REST
var _body_material := CanvasItemMaterial.new()
var _rim: Sprite2D
var _hit_marker: Node2D
var _impact_sectors := 0
var _body_warning := false
var _contact_warning := false
var _dash_gauge: Node2D
var _dash_step := 32
var _guard_step := 0
var _dash_arc := PackedVector2Array()
var _aura: Sprite2D
var _backlight: Sprite2D
var _light: Node2D
var _light_base: float
var _holder: Node2D
var _row := 0
var _flip := false
const WALK_FRAME_DISTANCE := 13.0
const LANDING_TIME := 0.12
var _walk_phase := 0.0
var _landing := 0.0
var _facing := Vector2.DOWN
@onready var _shadow: Sprite2D = $Shadow
@onready var _shadow_scale := _shadow.scale
var _flash := 0.0
var _hit_from := Vector2.ZERO
var _hit_cue_left := 0.0
var _heal_cue_left := 0.0
var regen_fraction := 0.0
var _moving := false
var _time := 0.0
var _restoring := false


func _ready() -> void:
	z_as_relative = true
	_sprite = $Sprite
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_aura = $Aura
	_holder = $WeaponHolder
	character = Game.character_data()
	character_color = character.get("color", Color(1.0, 0.82, 0.45))
	_sprite.texture = load(CharacterData.sheet(Game.selected_character))
	_sprite.hframes = 4
	_sprite.vframes = 5
	_rim = Sprite2D.new()
	_rim.texture = _sprite.texture
	_rim.hframes = 4
	_rim.vframes = 5
	_rim.position = _sprite.position
	_rim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rim.z_index = 11
	var rim_mat := ShaderMaterial.new()
	rim_mat.shader = load("res://assets/shaders/player_rim.gdshader")
	_rim.material = rim_mat
	add_child(_rim)
	dash_cd_max = float(character.get("dash_cd", DASH_COOLDOWN))
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_aura.material = mat
	_aura.modulate = Color(character_color.r, character_color.g, character_color.b, 0.16)
	_backlight = Sprite2D.new()
	_backlight.texture = load("res://assets/art/fx/glow_gold.png")
	_backlight.position = Vector2(0, -38)
	_backlight.scale = Vector2(2.6, 2.6)
	_backlight.z_index = -1
	_backlight.modulate = Color(character_color.r, character_color.g, character_color.b, 0.14)
	_backlight.material = mat
	add_child(_backlight)
	# 전투 조명에 얼굴색이 묻히지 않도록 본체만 고유 색상을 유지한다.
	_body_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sprite.material = _body_material
	var mantle := Game.equipped_item("cape")
	if not mantle.is_empty():
		_cape = Node2D.new()
		_cape.hide()
		_cape.material = _body_material
		_cape.draw.connect(_draw_cape.bind(EquipmentData.display_color(mantle)))
		_sprite.add_child(_cape)
	_strike_marks = Node2D.new()
	_strike_marks.top_level = true
	_strike_marks.material = _body_material
	_strike_marks.z_as_relative = false
	_strike_marks.z_index = 1
	_strike_marks.draw.connect(_draw_strike_marks)
	add_child(_strike_marks)
	_strike_marks.global_position = Vector2.ZERO
	for i in range(0, DASH_IMPACTS, 2):
		var echo := DashEcho.new()
		echo.setup(_sprite, character_color, Game.selected_character)
		add_child(echo)
		_dash_echoes.append(echo)
	_dash_gauge = Node2D.new()
	_dash_gauge.material = _body_material
	_dash_gauge.z_index = 12
	for i in 33:
		_dash_arc.append(Vector2(0, 1) + Vector2.from_angle(PI * (1.0 - i / 32.0)) * Vector2(18, 6))
	_dash_gauge.draw.connect(_draw_dash_gauge)
	Settings.changed.connect(_dash_gauge.queue_redraw)
	add_child(_dash_gauge)
	_hit_marker = Node2D.new()
	_hit_marker.position = GameData.PLAYER_PROJECTILE_TARGET
	_hit_marker.material = _body_material
	_hit_marker.z_as_relative = false
	_hit_marker.z_index = 23
	_hit_marker.draw.connect(_draw_hit_marker)
	add_child(_hit_marker)
	Settings.changed.connect(_refresh_player_contrast)
	_refresh_player_contrast()
	_light = LightRig.add_point_light(self, Color(1.0, 0.78, 0.46), 460.0, 1.88,
		true, Vector2(0, -95), 2)
	_light_base = float(_light.get("energy"))
	max_hp = 0.0
	hp = 0.0
	run_bonuses = _starting_bonuses(Game.equipped)
	recalc_stats()
	hp = max_hp
	_equip_starting_weapons()
	# 이어하기에서는 전투 저장본의 목표가 이 기본값을 덮어쓴다.
	evolution_goal = Game.starting_evolution_goal
	gear_revives = Game.gacha_effect_count("revive")
	_rebuild_relic_mods()
	ultimate_charge = ultimate_max * Game.starting_ultimate_ratio()
	hp_changed.emit(hp, max_hp)
	stats_changed.emit()
	Game.kills_changed.connect(_on_kills_changed)
	_last_kills = Game.kills
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		select_input_device(pads[0])
	Input.joy_connection_changed.connect(_on_pad_connection)
	_space_down = Input.is_physical_key_pressed(KEY_SPACE)
	_q_down = Input.is_physical_key_pressed(KEY_Q)


func setup(manager_ref: Node) -> void:
	manager = manager_ref


func _process(delta: float) -> void:
	if dead:
		return
	_time += delta
	_frame_delta = delta
	_attack_left = maxf(0.0, _attack_left - delta)
	frame_guard = minf(delta, invuln)
	invuln = maxf(0.0, invuln - delta)
	_flash = maxf(0.0, _flash - delta)
	if _heal_cue_left > 0.0:
		_heal_cue_left = maxf(0.0, _heal_cue_left - delta)
		if _heal_cue_left == 0.0:
			_dash_gauge.queue_redraw()
	if _hit_cue_left > 0.0:
		_hit_cue_left = maxf(0.0, _hit_cue_left - delta)
		if _hit_cue_left == 0.0:
			_dash_gauge.queue_redraw()
	# 터치처럼 입력을 받은 시점의 대기시간으로 예약 가능 여부를 판단한다.
	var dash_available := dash_cd <= DASH_BUFFER
	dash_cd = maxf(0.0, dash_cd - delta)
	if not Game.running:
		return
	if not pending_strikes.is_empty():
		_advance_strikes(delta)
		if not Game.running:
			return

	var input := Vector2.ZERO
	if input_device == KEYBOARD:
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			input.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			input.x += 1.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			input.y += 1.0
	elif input_device >= 0:
		var joy := Vector2(Input.get_joy_axis(input_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(input_device, JOY_AXIS_LEFT_Y))
		if joy.length() > 0.25:
			input = joy
		else:
			input.x = int(_pad_pressed(JOY_BUTTON_DPAD_RIGHT)) - int(_pad_pressed(JOY_BUTTON_DPAD_LEFT))
			input.y = int(_pad_pressed(JOY_BUTTON_DPAD_DOWN)) - int(_pad_pressed(JOY_BUTTON_DPAD_UP))
	elif is_instance_valid(touch_controls) and touch_controls.visible:
		var touch_move: Vector2 = touch_controls.move_vector
		if touch_move.length() > 0.08:
			input = touch_move
	_handle_abilities(input, dash_available)
	_moving = input.length() > 0.05
	var dash_delta := minf(dash_time, delta)
	var walk_delta := delta - dash_delta
	movement_start = global_position
	dash_path.clear()
	if dash_delta > 0.0:
		_move_dash(dash_delta)
		look_dir = dash_dir
		_walk_phase = 0.0
		if dash_time <= 0.0:
			_landing = LANDING_TIME
	_walk_start_position = global_position
	_walk_duration = walk_delta
	_landing = maxf(0.0, _landing - walk_delta)
	if _moving and walk_delta > 0.0:
		if not (Settings.learned_controls & Settings.LEARN_MOVE):
			control_used.emit(Settings.LEARN_MOVE)
		input = input.normalized()
		look_dir = input
		var walk_start := position
		position += input * speed * walk_delta
		position = position.clamp(-Vector2.ONE * GameData.PLAYER_LIMIT, Vector2.ONE * GameData.PLAYER_LIMIT)
		if manager != null:
			position = manager.resolve_obstacles(position, radius)
		# 벽에 막히거나 비스듬히 미끄러질 때 실제로 이동한 만큼만 발을 내딛는다.
		var distance := minf(walk_start.distance_to(position), speed * walk_delta)
		_moving = distance > 0.05 * speed * walk_delta
		_walk_phase = fposmod(_walk_phase + distance / WALK_FRAME_DISTANCE, 4.0) if _moving else 0.0
		_update_facing(input)
	elif dash_delta > 0.0:
		_moving = dash_time > 0.0
	else:
		_walk_phase = 0.0

	_update_pose()
	_sync_dash_gauge()
	var aura_color := character_color
	var pulse := sin(_time * 2.6) * Settings.animation_scale_value()
	aura_color.a = 0.10 + pulse * 0.03
	_aura.modulate = aura_color
	if _light != null and is_instance_valid(_light):
		_light.energy = _light_base * (1.0 + pulse * 0.12 / 1.88)

	# 체력 재생
	if regen > 0.0 and hp < max_hp:
		regen_fraction += regen * delta
		if regen_fraction >= 1.0:
			var amount := floorf(regen_fraction)
			regen_fraction -= amount
			heal(amount, false, "regen")


func _sync_dash_gauge() -> void:
	var step := clampi(floori(32.0 * (1.0 - dash_cd / dash_cd_max)), 0, 32)
	var guard := ceili(8.0 * invuln / _guard_duration) if invuln > 0.0 and _guard_duration > 0.0 else 0
	if _hit_marker.visible and (guard > 0) != (_guard_step > 0):
		_hit_marker.queue_redraw()
	if step != _dash_step or guard != _guard_step:
		_dash_step = step
		_guard_step = guard
		_dash_gauge.queue_redraw()


static func resume_guard_wait(snap: Dictionary) -> float:
	var wait_left = snap.get("movement", {}).get("resume_guard_wait", 0.0)
	if wait_left is float and is_finite(wait_left):
		return clampf(wait_left, 0.0, RESUME_GUARD_INTERVAL)
	return 0.0


static func resume_guard_time(snap: Dictionary) -> float:
	var saved := float(snap.get("invuln", 0.0))
	var minimum := RESUME_GUARD if resume_guard_wait(snap) <= 0.0 else 0.0
	return clampf(saved, minimum, CARD_GUARD) if is_finite(saved) else minimum


func movement_state() -> Dictionary:
	var state := {"direction": dash_dir if dash_time > 0.0 else look_dir}
	if invuln > 0.0:
		state["guard_duration"] = _guard_duration
	if _resume_guard_ready_at > Game.time:
		state["resume_guard_wait"] = _resume_guard_ready_at - Game.time
	if _revive_guard:
		state["revive_guard"] = true
	if dash_time > 0.0:
		state["remaining"] = dash_time
		state["impacts"] = _dash_impacts_done
	return state


func _restore_movement(state: Dictionary) -> void:
	# 저장 전에 시작한 돌진만 이어가고 메뉴에서 누른 입력은 넘기지 않는다.
	cancel_queued_dash()
	_dash_pressed = false
	_ultimate_pressed = false
	_sync_held_actions()
	dash_time = 0.0
	_dash_impacts_done = 0
	var direction = state.get("direction")
	if not direction is Vector2 or not direction.is_finite() or direction.is_zero_approx():
		return
	look_dir = direction.normalized()
	_update_facing(look_dir)
	var remaining = state.get("remaining")
	var impacts = state.get("impacts")
	if not remaining is float or not is_finite(remaining) or remaining <= 0.0:
		return
	if not impacts is int or impacts < 0 or impacts >= DASH_IMPACTS:
		return
	# 저장 정밀도에 따른 타격 경계 오차로 같은 엄폐물을 두 번 치지 않도록 한다.
	_dash_impacts_done = impacts
	var left := DASH_IMPACTS - _dash_impacts_done
	dash_time = clampf(remaining, DASH_TIME * (left - 1) / DASH_IMPACTS, DASH_TIME * left / DASH_IMPACTS)
	dash_dir = look_dir
	_last_echo = global_position


func _move_dash(duration: float) -> void:
	# 한 프레임에 여러 타격 시점을 지나도 같은 이동 거리마다 한 번씩만 판정한다.
	var remaining := dash_time - duration
	var limit := GameData.PLAYER_LIMIT
	var motion := Settings.animation_scale_value()
	_update_facing(dash_dir)
	while dash_time > remaining:
		var next_hit := DASH_TIME * (DASH_IMPACTS - _dash_impacts_done - 1) / DASH_IMPACTS
		var stop := maxf(remaining, next_hit)
		position += dash_dir * DASH_SPEED * (dash_time - stop)
		position = position.clamp(Vector2.ONE * -limit, Vector2.ONE * limit)
		dash_time = stop
		if stop == next_hit:
			_dash_impacts_done += 1
			if manager != null:
				manager.damage_obstacles_circle(position, radius + 34.0, 75.0)
		if manager != null:
			position = manager.resolve_obstacles(position, radius)
		var elapsed := duration - (stop - remaining)
		dash_path.append(Vector3(global_position.x, global_position.y, elapsed / _frame_delta))
		# 두 타격 구간마다 한 장씩 남긴다. 벽에 막힌 자리에 잔상을 겹치지 않는다.
		if stop == next_hit and _dash_impacts_done % 2 == 1 and motion > 0.0:
			var slot := _dash_impacts_done >> 1
			if (motion >= 1.0 or slot % 2 == 0) and global_position.distance_squared_to(_last_echo) >= 64.0:
				var pose := _row * 4 + (1 if slot < 2 else 3)
				_dash_echoes[slot].leave(global_position, pose, _flip, stop - remaining)
				_last_echo = global_position


func sprite_screen_rect() -> Rect2:
	return _sprite.get_global_transform_with_canvas() * _sprite.get_rect()


func _refresh_player_contrast() -> void:
	var contrast := Settings.high_contrast_enabled()
	var rim_mat := _rim.material as ShaderMaterial
	rim_mat.set_shader_parameter("rim_color", Color.WHITE if contrast else character_color.lightened(0.25))
	rim_mat.set_shader_parameter("high_contrast", contrast)
	_hit_marker.visible = (contrast or _body_warning or _contact_warning) and not dead
	_hit_marker.queue_redraw()


func set_hit_warning(sectors: int, body: bool, contact: bool) -> void:
	if sectors == _impact_sectors and body == _body_warning and contact == _contact_warning:
		return
	_impact_sectors = sectors
	_body_warning = body
	_contact_warning = contact
	_hit_marker.visible = (body or contact or Settings.high_contrast_enabled()) and not dead
	_hit_marker.queue_redraw()


func _draw_hit_marker() -> void:
	# 달곰 쪽 판정 경계만 표시한다. 적 탄환의 반경은 탄환 자체에 표시된다.
	var ink := Color("21162e")
	var reach := radius + GameData.PLAYER_PROJECTILE_PADDING
	var contrast := Settings.high_contrast_enabled()
	# 여러 방향이 겹칠 때는 호를 좁혀 각 방향의 끝점을 구분한다.
	var half_arc := 0.32 if (_impact_sectors & (_impact_sectors - 1)) != 0 else 0.58
	for sector in 8:
		if (_impact_sectors & (1 << sector)) == 0:
			continue
		var bearing := sector * PI * 0.25
		var tint := Color.WHITE if contrast else Color("ff936e")
		# 아래쪽 탄환의 호와 발 판정점이 같은 위치라 동시 경고 때만 양옆을 남긴다.
		var split := _contact_warning and sector == 2
		if split:
			_draw_impact_arc(reach, bearing - 0.64, bearing - 0.38, ink, tint)
			_draw_impact_arc(reach, bearing + 0.38, bearing + 0.64, ink, tint)
		else:
			_draw_impact_arc(reach, bearing - half_arc, bearing + half_arc, ink, tint)
		var tip := (Vector2.from_angle(bearing) * (reach + (10.0 if split else 5.0))).round()
		_hit_marker.draw_rect(Rect2(tip - Vector2(3, 3), Vector2(6, 6)), ink)
		_hit_marker.draw_rect(Rect2(tip - Vector2(2, 2), Vector2(4, 4)), tint)
	if contrast:
		for i in 4:
			if (_impact_sectors & (1 << (2 * i + 1))) != 0:
				continue
			var angle := (i + 0.5) * PI * 0.5
			_hit_marker.draw_arc(Vector2.ZERO, reach, angle - 0.32, angle + 0.32, 6, ink, 4.0)
			_hit_marker.draw_arc(Vector2.ZERO, reach, angle - 0.32, angle + 0.32, 6, Color.WHITE, 2.0)
	# 판정점은 방향 표시보다 위에 그려 무적 여부를 가리지 않는다.
	if _contact_warning:
		_draw_foot_point(-GameData.PLAYER_PROJECTILE_TARGET, ink)
	if contrast or _body_warning:
		_draw_hit_point(Vector2.ZERO, ink)


func _draw_impact_arc(reach: float, start: float, end: float, ink: Color, tint: Color) -> void:
	_hit_marker.draw_arc(Vector2.ZERO, reach, start, end, 10, ink, 6.0)
	_hit_marker.draw_arc(Vector2.ZERO, reach, start, end, 10, tint, 3.0)


func _draw_foot_point(center: Vector2, ink: Color) -> void:
	# 픽셀 마름모의 중심을 비워 무적 상태를 구분한다.
	for y in range(-5, 6):
		var span := 5 - absi(y)
		_hit_marker.draw_rect(Rect2(center + Vector2(-span, y), Vector2(span * 2 + 1, 1)), ink)
		if span > 0:
			_hit_marker.draw_rect(Rect2(center + Vector2(1 - span, y), Vector2(span * 2 - 1, 1)), Color.WHITE)
		if _guard_step > 0 and span >= 3:
			_hit_marker.draw_rect(Rect2(center + Vector2(3 - span, y), Vector2(span * 2 - 5, 1)), ink)


func _draw_hit_point(center: Vector2, ink: Color) -> void:
	_hit_marker.draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), ink)
	_hit_marker.draw_rect(Rect2(center - Vector2(3, 3), Vector2(6, 6)), Color.WHITE)
	if _guard_step > 0:
		_hit_marker.draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), ink)


func _draw_dash_gauge() -> void:
	# 앞쪽 반원은 회피 충전량을, 완성된 마름모는 사용 가능 상태를 나타낸다.
	var ready_now := _dash_step == 32
	var ink := Color("281e37")
	var tint := Color.WHITE if Settings.high_contrast_enabled() else Color("ffe597")
	if _heal_cue_left > 0.0 and _hit_cue_left <= 0.0 and not (_revive_guard and _guard_step > 0):
		# 회복 숫자를 따라 움직이지 않고 달곰 양옆에 짧게 남는 픽셀 십자다.
		var mint := Color.WHITE if Settings.high_contrast_enabled() else Color("76ffbc")
		for side in [-1, 1]:
			var center := Vector2(side * 36, -26)
			_dash_gauge.draw_rect(Rect2(center - Vector2(7, 3), Vector2(14, 6)), ink)
			_dash_gauge.draw_rect(Rect2(center - Vector2(3, 7), Vector2(6, 14)), ink)
			_dash_gauge.draw_rect(Rect2(center - Vector2(5, 1), Vector2(10, 2)), mint)
			_dash_gauge.draw_rect(Rect2(center - Vector2(1, 5), Vector2(2, 10)), mint)
	if _hit_cue_left > 0.0:
		# 보호막과 발밑 게이지 바깥에 공격이 들어온 쪽을 짧게 표시한다.
		var tip := Vector2(0, -18) + _hit_from * 45.0
		var base := tip - _hit_from * 8.0
		var wing := _hit_from.orthogonal() * 7.0
		var chevron := PackedVector2Array([(base + wing).round(), tip.round(), (base - wing).round()])
		_dash_gauge.draw_polyline(chevron, ink, 7.0)
		_dash_gauge.draw_polyline(chevron, Color.WHITE if Settings.high_contrast_enabled() else Color("ff827f"), 3.0)
	# 준비되면 금빛 별 하나, 발동하면 남은 후속 타격마다 작은 별 하나를 표시한다.
	var casting := not pending_strikes.is_empty()
	if casting or ultimate_charge >= ultimate_max:
		var count := mini(ULTIMATE_STRIKES, pending_strikes.size()) if casting else 1
		var star := character_color.lightened(0.35) if casting else tint
		if Settings.high_contrast_enabled():
			star = Color.WHITE
		for i in count:
			var x := (i - 2.5) * 10.0 if casting else 0.0
			var center := Vector2(x, -48.0 + roundf(absf(x) * 0.24))
			var arm := 3.0 if casting else 5.0
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				var tip: Vector2 = axis * arm
				_dash_gauge.draw_line(center - tip, center + tip, ink, 5.0)
			_dash_gauge.draw_rect(Rect2(center - Vector2(arm, 1), Vector2(arm * 2, 2)), star)
			_dash_gauge.draw_rect(Rect2(center - Vector2(1, arm), Vector2(2, arm * 2)), star)
	if _guard_step > 0:
		# 양쪽 보호막은 위에서부터 한 칸씩 사라져 발밑의 돌진 충전과 구분된다.
		var shield := Color.WHITE if Settings.high_contrast_enabled() else Color("74ffe2")
		if _revive_guard:
			shield = Color.WHITE if Settings.high_contrast_enabled() else Color("ffcf78")
		for side in [-1, 1]:
			if _revive_guard:
				# 하트 표식은 보호막 잔량과 분리해 마지막 한 칸까지 부활 상태를 구분한다.
				var heart := Vector2(side * 25, -40)
				_dash_gauge.draw_rect(Rect2(heart + Vector2(-6, -4), Vector2(12, 7)), ink)
				_dash_gauge.draw_rect(Rect2(heart + Vector2(-3, 3), Vector2(6, 2)), ink)
				_dash_gauge.draw_rect(Rect2(heart + Vector2(-4, -2), Vector2(3, 3)), shield)
				_dash_gauge.draw_rect(Rect2(heart + Vector2(1, -2), Vector2(3, 3)), shield)
				_dash_gauge.draw_rect(Rect2(heart + Vector2(-2, 0), Vector2(4, 3)), shield)
			for i in 8:
				var x: int = side * (24 if i in [0, 7] else 27)
				var y := -6 - 4 * i
				_dash_gauge.draw_rect(Rect2(x - 3, y - 1, 6, 5), ink)
				if i < _guard_step:
					_dash_gauge.draw_rect(Rect2(x - 2, y, 4, 3), shield)
	_dash_gauge.draw_polyline(_dash_arc, ink, 4.0)
	if _dash_step > 0:
		_dash_gauge.draw_polyline(_dash_arc.slice(0, _dash_step + 1), tint, 2.0)
	if ready_now:
		_dash_gauge.draw_colored_polygon(PackedVector2Array([Vector2(0, 3), Vector2(5, 8), Vector2(0, 13), Vector2(-5, 8)]), ink)
		_dash_gauge.draw_colored_polygon(PackedVector2Array([Vector2(0, 5), Vector2(3, 8), Vector2(0, 11), Vector2(-3, 8)]), tint)


func note_weapon_hit(target: Vector2) -> void:
	# 광역 공격 한 번에 여러 마리를 맞혀도 몸짓은 한 번만 재생한다.
	if _attack_left <= 0.0:
		_attack_side = signf(target.x - global_position.x)
		_attack_left = 0.38


func _draw_cape(tint: Color) -> void:
	# 시트의 등 부분에만 장비 등급 색과 금색 단추를 얹는다.
	var ink := Color("381c31")
	_cape.draw_rect(Rect2(-5, 6, 10, 2), ink)
	_cape.draw_rect(Rect2(-6, 8, 12, 2), ink)
	_cape.draw_rect(Rect2(-7, 10, 14, 3), ink)
	_cape.draw_rect(Rect2(-4, 7, 8, 1), tint.lightened(0.2))
	_cape.draw_rect(Rect2(-5, 8, 10, 3), tint)
	_cape.draw_rect(Rect2(-6, 10, 12, 2), tint.darkened(0.25))
	_cape.draw_rect(Rect2(-2, 10, 4, 2), tint)
	_cape.draw_rect(Rect2(-1, 7, 2, 2), Color("ffe49b"))


func _update_pose() -> void:
	var motion := Settings.animation_scale_value()
	var flash := Settings.flash_scale_value()
	# 보행 시트에서 상체만 들리므로 지면을 딛는 발의 높이는 그대로 둔다.
	var stride := absf(sin(_walk_phase * PI * 0.5)) if _moving else 0.0
	var lift := 0.0 if _moving else sin(_time * 2.2) * 0.7
	var lean := 0.045 * sin(_walk_phase * PI * 0.5) if _moving else 0.0
	var frame := roundi(_walk_phase) % 4
	var shadow_factor := 1.0 - stride * 0.05
	if dash_time > 0.0:
		var arc := sin(PI * dash_time / DASH_TIME)
		lift = arc * 4.0
		lean = dash_dir.x * arc * 0.16
		shadow_factor = 1.0 - arc * 0.24
		frame = 1 if dash_time > DASH_TIME * 0.5 else 3
	elif _landing > 0.0:
		var settle := sin(PI * _landing / LANDING_TIME)
		lift -= settle * 1.5
		shadow_factor += settle * 0.12
	elif _revive_guard and invuln > REVIVE_GUARD - 0.5:
		var phase := clampf((REVIVE_GUARD - invuln) / 0.5, 0.0, 1.0)
		var rise := sin(PI * phase)
		lift += rise * 4.0
		shadow_factor -= rise * 0.2
		if not _moving and motion > 0.0:
			frame = 1 if phase < 0.5 else 3
	elif _flash > 0.0:
		# 피격 반동은 발밑의 실제 충돌 위치를 움직이지 않는다.
		var recoil := sin(PI * _flash / 0.12)
		lift += recoil * (2.0 * _hit_from.y - 1.0)
		lean = -_hit_from.x * recoil * 0.12
		shadow_factor += recoil * 0.1
	elif _cast_left > 0.0:
		var rise := sin(PI * _cast_left / STRIKE_SPAN)
		lift += rise * 5.0
		lean = sin(TAU * _cast_left / STRIKE_SPAN) * 0.10
		shadow_factor -= rise * 0.22
		if not _moving and motion > 0.0:
			frame = 1 if _cast_left > STRIKE_SPAN * 0.5 else 3
	elif _attack_left > 0.2:
		var strike := sin(PI * (_attack_left - 0.2) / 0.18)
		lean = _attack_side * strike * 0.09
		lift += strike * 1.5
	_shadow.scale = _shadow_scale * lerpf(1.0, shadow_factor, motion)
	_update_expression(motion)
	_sprite.frame = _row * 4 + frame
	_sprite.flip_h = _flip
	_sprite.position.y = -18.0 - roundf(lift * motion)
	_sprite.rotation = lean * motion
	if _cape != null:
		_cape.visible = _row > 0
		_cape.show_behind_parent = _row < 3
		_cape.position.x = roundf(-_facing.x * 7.0 - stride * _facing.x * motion)
		_cape.position.y = -1.0 if frame in [1, 3] else 0.0
	var alpha := 1.0
	if invuln > 0.0 and not Settings.high_contrast_enabled():
		alpha = lerpf(1.0, 0.82 + 0.18 * absf(sin(_time * 8.0)), flash)
	var brightness := 1.0 + 1.4 * flash * clampf(_flash / 0.12, 0.0, 1.0)
	_sprite.modulate = Color(brightness, brightness, brightness, alpha)
	_rim.frame = _sprite.frame
	_rim.flip_h = _flip
	_rim.transform = _sprite.transform


func _update_expression(motion: float) -> void:
	var face := CharacterData.Face.REST
	if _row < 3 and motion > 0.0:
		if _revive_guard and invuln > REVIVE_GUARD - 0.5:
			face = CharacterData.Face.SMILE
		elif _flash > 0.0:
			face = CharacterData.Face.HURT
		elif dash_time > 0.0:
			face = CharacterData.Face.FOCUS
		elif _cast_left > 0.0:
			face = CharacterData.Face.SPARK
		elif _heal_cue_left > 0.0:
			face = CharacterData.Face.SMILE
		elif hp < max_hp * 0.3 and fmod(_time, 1.6) < 0.65:
			face = CharacterData.Face.HURT
		elif _attack_left > 0.2:
			face = CharacterData.Face.FOCUS
		elif not _moving and fmod(_time, 4.0) >= 3.88:
			face = CharacterData.Face.BLINK
	if face != _face:
		_face = face
		_sprite.material = _body_material if face == CharacterData.Face.REST else CharacterData.face_material(face)


func _update_facing(input: Vector2) -> void:
	# 실제 이동 방향은 유지하고 그림만 8방향 경계에 5도의 여유를 둔다.
	if _facing.dot(input) >= cos(deg_to_rad(27.5)):
		return
	var sector := roundi(Vector2.DOWN.angle_to(input) / (PI * 0.25))
	_facing = Vector2.DOWN.rotated(sector * PI * 0.25)
	_row = absi(sector)
	_flip = sector > 0 and _row < 4


func _pad_pressed(button: int) -> bool:
	return input_device >= 0 and Input.is_joy_button_pressed(input_device, button)


func select_input_device(device: int) -> void:
	if input_device == device:
		return
	if input_device == TOUCH and is_instance_valid(touch_controls):
		touch_controls.cancel_input()
	cancel_queued_dash()
	_dash_pressed = false
	_ultimate_pressed = false
	input_device = device
	_sync_held_actions()
	input_device_changed.emit()


func _on_pad_connection(device: int, connected: bool) -> void:
	if not connected and device == input_device:
		_dash_pressed = false
		_ultimate_pressed = false
		cancel_queued_dash()
		select_input_device(TOUCH if is_instance_valid(touch_controls) else KEYBOARD)
		active_pad_disconnected.emit()


func _input(event: InputEvent) -> void:
	# 두 프레임 사이에 버튼을 놓아도 누른 순간을 다음 이동 처리까지 보존한다.
	if dead or not Game.running or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# 음량 키나 메뉴 단축키로 조작 장치가 바뀌면 이동과 예약 대시가 취소된다.
		if event.physical_keycode not in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_LEFT, KEY_RIGHT,
				KEY_UP, KEY_DOWN, KEY_SPACE, KEY_Q]:
			return
		select_input_device(KEYBOARD)
		if event.physical_keycode == KEY_SPACE:
			_dash_pressed = true
		elif event.physical_keycode == KEY_Q:
			_ultimate_pressed = true
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		# 다른 패드의 잔여 움직임으로 이번 프레임에 받은 기술 입력을 지우지 않는다.
		if _dash_pressed or _ultimate_pressed or has_queued_dash():
			return
		if input_device == TOUCH and is_instance_valid(touch_controls) and touch_controls.has_active_touch():
			return
		if absf(event.axis_value) > 0.25:
			select_input_device(event.device)
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index not in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
				JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_B, JOY_BUTTON_Y]:
			return
		select_input_device(event.device)
		if event.button_index == JOY_BUTTON_B:
			_dash_pressed = true
		elif event.button_index == JOY_BUTTON_Y:
			_ultimate_pressed = true


func _handle_abilities(input: Vector2, dash_available: bool) -> void:
	if dash_cd <= 0.0 and not _queued_dash.is_zero_approx():
		_try_dash(queued_dash_direction(input))
	var space_now := input_device == KEYBOARD and Input.is_physical_key_pressed(KEY_SPACE)
	var joy_dash := _pad_pressed(JOY_BUTTON_B)
	if dash_available and (_dash_pressed or (space_now and not _space_down) or (joy_dash and not _joy_dash_down)):
		_try_dash(input)
	_dash_pressed = false
	_space_down = space_now
	_joy_dash_down = joy_dash

	var q_now := input_device == KEYBOARD and Input.is_physical_key_pressed(KEY_Q)
	var joy_ult := _pad_pressed(JOY_BUTTON_Y)
	if _ultimate_pressed or (q_now and not _q_down) or (joy_ult and not _joy_ult_down):
		_try_ultimate()
	_ultimate_pressed = false
	_q_down = q_now
	_joy_ult_down = joy_ult

	if input_device == TOUCH and is_instance_valid(touch_controls):
		var touch_dash: Vector2 = touch_controls.consume_dash(input if input.length() > 0.1 else look_dir)
		if not touch_dash.is_zero_approx():
			_try_dash(touch_dash)
		if touch_controls.consume_ultimate():
			_try_ultimate()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_dash_pressed = false
		_ultimate_pressed = false
		cancel_queued_dash()
		# 같은 프레임에 메뉴를 열고 닫아도 이전 터치가 기술로 발동하지 않게 한다.
		if what == NOTIFICATION_PAUSED and is_instance_valid(touch_controls):
			touch_controls.cancel_input()
	elif what == NOTIFICATION_UNPAUSED:
		# 메뉴를 닫은 입력이 회피나 궁극기로 이어지지 않게 한다.
		_sync_held_actions()


func _sync_held_actions() -> void:
	_space_down = Input.is_physical_key_pressed(KEY_SPACE)
	_q_down = Input.is_physical_key_pressed(KEY_Q)
	_joy_dash_down = _pad_pressed(JOY_BUTTON_B)
	_joy_ult_down = _pad_pressed(JOY_BUTTON_Y)


func cancel_queued_dash() -> void:
	_queued_dash = Vector2.ZERO


func ultimate_covers_impact(seconds: float) -> bool:
	return ultimate_charge >= ultimate_max and seconds < ULTIMATE_GUARD


func dash_covers_impact(seconds: float) -> bool:
	# 예약 입력은 재사용 대기가 끝난 순간부터 무적이 시작된다.
	return dash_cd <= DASH_BUFFER and (dash_cd <= 0.0 or dash_cd < seconds) and seconds - dash_cd < DASH_GUARD


func has_queued_dash() -> bool:
	return not _queued_dash.is_zero_approx()


func queued_dash_direction(input: Vector2) -> Vector2:
	return input.normalized() if input.length() > 0.1 else _queued_dash


func _try_dash(input: Vector2) -> void:
	if dead or not Game.running or dash_cd > DASH_BUFFER:
		return
	var direction := input.normalized() if input.length() > 0.1 else look_dir
	if direction.length() < 0.1:
		direction = Vector2.DOWN
	if dash_cd > 0.0:
		_queued_dash = direction
		return
	_queued_dash = Vector2.ZERO
	dash_dir = direction
	dash_time = DASH_TIME
	_landing = 0.0
	_dash_impacts_done = 0
	control_used.emit(Settings.LEARN_DASH)
	dash_cd = dash_cd_max
	_last_echo = global_position
	invuln = maxf(invuln, DASH_GUARD)
	var fx_color := character_color.lerp(Color.WHITE, 0.35)
	Audio.play("dash", randf_range(0.96, 1.05), -3.0)
	Haptics.play("dash")
	FX.ring(global_position + Vector2(0, -10), fx_color, 30.0, 0.25)
	FX.particles(global_position + Vector2(0, -12), "star", fx_color,
		10, 0.35, 40, 130, 0.24, 180, Vector2(0, 60), true, 200)
	FX.flash(fx_color, 0.035, 0.2)
	FX.shake(2.2, 0.12)
	FX.punch(0.02)
	FX.speed_lines(0.18, fx_color)
	FX.screen_shock(0.16, 0.007, 0.18, fx_color)


func _try_ultimate() -> void:
	if dead or not Game.running or ultimate_charge < ultimate_max:
		return
	ultimate_charge = 0.0
	ultimate_stats.casts += 1
	control_used.emit(Settings.LEARN_ULT)
	invuln = maxf(invuln, ULTIMATE_GUARD)
	var center := global_position + ULTIMATE_OFFSET
	var fx_color := character_color.lerp(Color.WHITE, 0.25)
	Audio.play("ultimate", 1.0, -1.0)
	Haptics.play("ultimate")
	FX.rune(center, fx_color, 230.0, 0.9, 0.7)
	FX.ring(center, fx_color, 120.0, 0.9)
	FX.ring(center, fx_color, 260.0, 1.2, "halo")
	FX.laser_fx(center + Vector2(0, -560), center, fx_color, 86.0)
	FX.explosion(center, fx_color, 1.5)
	FX.flash(fx_color, 0.62, 1.0)
	FX.boost_bloom(2.0)
	FX.shake(12.0, 0.8)
	FX.punch(0.1)
	FX.grade(fx_color, 0.18, 1.8)
	FX.screen_shock(0.9, 0.06, 0.9, fx_color)
	FX.hitstop(0.055, 0.08)
	if manager != null:
		# 보스 처치로 전장이 정리되기 전에 이번 발동으로 지운 탄환만 센다.
		ultimate_stats.cleared += manager.clear_enemy_projectiles()
		ultimate_stats.burst_hits += manager.damage_circle(center, ULTIMATE_RADIUS, 180.0, 360.0, self, "", "ultimate")
	if not Game.running or manager == null:
		return
	_cast_left = STRIKE_SPAN
	var points: Array[Vector2] = manager.ultimate_targets(center, ULTIMATE_STRIKES, STRIKE_RADIUS)
	for i in points.size():
		pending_strikes.append({"position": points[i], "remaining": STRIKE_DELAY + STRIKE_INTERVAL * i})
	_strike_marks.queue_redraw()
	_dash_gauge.queue_redraw()


func _draw_strike_marks() -> void:
	# 타격이 예약된 실제 위치에만 표시하며 적의 원형 공격 경고와 형태를 구분한다.
	var tint := Color.WHITE if Settings.high_contrast_enabled() else character_color.lightened(0.4)
	for strike in pending_strikes:
		var point: Vector2 = strike.position
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			var arm: Vector2 = axis * 8.0
			_strike_marks.draw_line(point - arm, point + arm, Color("271b38"), 5.0)
		_strike_marks.draw_rect(Rect2(point - Vector2(7, 1), Vector2(14, 2)), tint)
		_strike_marks.draw_rect(Rect2(point - Vector2(1, 7), Vector2(2, 14)), tint)
		_strike_marks.draw_rect(Rect2(point - Vector2(3, 3), Vector2(6, 6)), tint)


func _advance_strikes(delta: float) -> void:
	_cast_left = maxf(0.0, _cast_left - delta)
	var i := 0
	while i < pending_strikes.size():
		var strike := pending_strikes[i]
		strike["remaining"] -= delta
		if strike["remaining"] > 0.0:
			i += 1
			continue
		# 타격으로 레벨업 저장이 발생해도 같은 타격을 다시 적용하지 않는다.
		pending_strikes.remove_at(i)
		_strike_marks.queue_redraw()
		_dash_gauge.queue_redraw()
		_ultimate_strike(strike["position"])
		if not Game.running:
			_strike_marks.hide()
			return


func _restore_strikes(saved: Variant) -> void:
	pending_strikes.clear()
	_cast_left = 0.0
	if saved is Array:
		for entry in saved:
			if not entry is Dictionary:
				continue
			var point = entry.get("position")
			var delay = entry.get("remaining")
			if not point is Vector2 or not point.is_finite():
				continue
			if not delay is float or not is_finite(delay) or delay <= 0.0 or delay > STRIKE_SPAN:
				continue
			pending_strikes.append({"position": point, "remaining": delay})
			_cast_left = maxf(_cast_left, delay)
	_strike_marks.queue_redraw()
	_dash_gauge.queue_redraw()


func _ultimate_strike(p: Vector2) -> void:
	if not is_inside_tree() or not Game.running or manager == null:
		return
	var fx_color := character_color.lerp(Color.WHITE, 0.25)
	FX.laser_fx(p + Vector2(0, -360), p, fx_color, 30.0)
	FX.explosion(p, fx_color, 0.8)
	FX.screen_shock(0.22, 0.008, 0.12, fx_color)
	ultimate_stats.strike_hits += manager.damage_circle(p, STRIKE_RADIUS, 70.0, 160.0, self, "", "ultimate_strike")


func ultimate_kills_left() -> int:
	return maxi(0, ceili((ultimate_max - ultimate_charge) / ULTIMATE_PER_KILL))


func _on_kills_changed(kills: int) -> void:
	var gained := kills - _last_kills
	_last_kills = kills
	if gained <= 0:
		return
	var was_full := ultimate_charge >= ultimate_max
	ultimate_charge = minf(ultimate_max, ultimate_charge + gained * ULTIMATE_PER_KILL)
	if not was_full and ultimate_charge >= ultimate_max:
		_dash_gauge.queue_redraw()
		Audio.play("levelup", 1.35, -10.0)
		FX.float_text(global_position + Vector2(0, -44), "궁극기 준비!", Color(0.55, 1.0, 0.9), 22)
		FX.ring(global_position, Color(0.55, 1.0, 0.9), 42.0, 0.4)


func recalc_stats() -> void:
	if character.is_empty():
		character = Game.character_data()
	var values := _combat_stats(relic_mods, passive_levels)
	max_hp = values["max_hp"]
	speed = values["speed"]
	damage_mult = values["damage_mult"]
	var previous_cooldown := cooldown_mult
	cooldown_mult = values["cooldown_mult"]
	if not is_equal_approx(previous_cooldown, cooldown_mult):
		for weapon in weapons.values():
			weapon.adjust_cooldowns(weapon.data, cooldown_mult / previous_cooldown)
	pickup_radius = values["pickup_radius"]
	armor = values["armor"]
	crit = values["crit"]
	regen = values["regen"]
	xp_mult = values["xp_mult"]
	crit_mult = 1.75
	dash_cd_max = float(character.get("dash_cd", DASH_COOLDOWN))
	hp = values["hp"]
	hp_changed.emit(hp, max_hp)
	stats_changed.emit()


func relic_choices(count: int, saved_ids: Array = []) -> Array:
	var excluded: Array = relics.duplicate()
	for id in RelicData.RELICS:
		if id in relics:
			continue
		var mods: Dictionary = RelicData.RELICS[id]["mods"]
		if max_hp + float(mods.get("max_hp", 0.0)) <= 0.0:
			excluded.append(id)
			continue
		# 상한 때문에 이득이 모두 사라지고 불이익만 남은 유물은 제시하지 않는다.
		var beneficial := false
		for key in mods:
			if float(mods[key]) <= 0.0:
				continue
			if key == "crit" and crit >= MAX_CRIT:
				continue
			if key == "cooldown_pct" and cooldown_mult <= MIN_COOLDOWN_MULT:
				continue
			beneficial = true
			break
		if not beneficial:
			excluded.append(id)
	return RelicData.random_choices(count, excluded, saved_ids)


func preview_relic(mods: Dictionary) -> Dictionary:
	var combined := relic_mods.duplicate()
	for key in mods:
		combined[key] = float(combined.get(key, 0.0)) + float(mods[key])
	var values := _combat_stats(combined, passive_levels)
	values["revive_charges"] = revive_charges + int(mods.get("revive", 0))
	return values


func preview_passive(id: String, level: int) -> Dictionary:
	var levels := passive_levels.duplicate()
	levels[id] = level
	return _combat_stats(relic_mods, levels)


static func _starting_bonuses(layout: Dictionary, upgraded: Dictionary = {}) -> Dictionary:
	# 장비와 제단의 배율이 서로 곱해지므로 합산하기 전의 값을 보관한다.
	return {
		"gear": Game.equipment_bonuses(layout, upgraded),
		"set_bonus": Game.set_bonuses(layout),
		"altar": Game.altar_bonuses(),
		"chapter": Game.chapter_bonuses(),
	}


static func starting_loadout(layout: Dictionary = Game.equipped, upgraded: Dictionary = {}) -> Dictionary:
	# 출전 전에는 전투 중 얻는 패시브와 유물, 일일 도전 보정을 제외한다.
	var values := _build_stats(Game.character_data(), {}, {}, _starting_bonuses(layout, upgraded))
	values["weapons"] = starting_weapon_levels(layout, upgraded)
	values["rerolls"] = Game.starting_rerolls(layout)
	values["revive_charges"] = Game.gacha_effect_count("revive", layout)
	values["ultimate_ratio"] = Game.starting_ultimate_ratio(layout)
	return values


func _combat_stats(rm: Dictionary, levels: Dictionary) -> Dictionary:
	var values := _build_stats(character, rm, levels, run_bonuses)
	values["pickup_radius"] += Game.run_pickup_bonus
	var next_max := float(values["max_hp"])
	values["hp"] = clampf(hp + maxf(0.0, next_max - max_hp), 0.0, next_max)
	return values


static func _build_stats(base: Dictionary, rm: Dictionary, levels: Dictionary, bonuses: Dictionary) -> Dictionary:
	var values := {}
	var heart := GameData.passive_total("heart", int(levels.get("heart", 0)))
	var boots := GameData.passive_total("boots", int(levels.get("boots", 0)))
	var core := GameData.passive_total("core", int(levels.get("core", 0)))
	var coolant := GameData.passive_total("coolant", int(levels.get("coolant", 0)))
	var magnet := GameData.passive_total("magnet", int(levels.get("magnet", 0)))
	var star := GameData.passive_total("star", int(levels.get("star", 0)))
	var alloy := GameData.passive_total("armor", int(levels.get("armor", 0)))
	var nano := GameData.passive_total("nano", int(levels.get("nano", 0)))
	var gear: Dictionary = bonuses.gear
	var chapter: Dictionary = bonuses.chapter
	var base_hp := float(base.get("max_hp", GameData.BASE_STATS["max_hp"]))
	var base_speed := float(base.get("speed", GameData.BASE_STATS["speed"]))
	var base_damage := float(base.get("damage", 1.0))
	var base_cooldown := float(base.get("cooldown", 1.0))
	var base_pickup := float(base.get("pickup", 48.0))
	var base_armor := float(base.get("armor", 0.0))
	var base_crit := float(base.get("crit", 0.05))
	var base_regen := float(base.get("regen", 0.0))
	var altar: Dictionary = bonuses.altar
	var set_bonus: Dictionary = bonuses.set_bonus
	values["max_hp"] = base_hp + heart + float(gear.get("max_hp", 0.0)) + float(rm.get("max_hp", 0.0)) \
		+ float(altar.get("max_hp", 0.0)) + float(set_bonus.get("max_hp", 0.0)) \
		+ float(chapter.get("max_hp", 0.0))
	values["speed"] = base_speed * (1.0 + boots) * (1.0 + float(gear.get("speed_pct", 0.0))) \
		* (1.0 + float(rm.get("speed_pct", 0.0))) \
		* (1.0 + float(altar.get("speed_pct", 0.0)) + float(set_bonus.get("speed_pct", 0.0))) \
		* (1.0 + float(chapter.get("speed_pct", 0.0)))
	values["damage_mult"] = base_damage * (1.0 + core) * (1.0 + float(gear.get("damage_pct", 0.0))) \
		* (1.0 + float(rm.get("damage_pct", 0.0))) \
		* (1.0 + float(altar.get("damage_pct", 0.0)) + float(set_bonus.get("damage_pct", 0.0))) \
		* (1.0 + float(chapter.get("damage_pct", 0.0)))
	values["cooldown_mult"] = maxf(MIN_COOLDOWN_MULT, base_cooldown * (1.0 - coolant) \
		* (1.0 - float(gear.get("cooldown_pct", 0.0))) \
		* (1.0 - float(rm.get("cooldown_pct", 0.0))) \
		* (1.0 - float(set_bonus.get("cooldown_pct", 0.0))) \
		* (1.0 - float(chapter.get("cooldown_pct", 0.0))))
	values["pickup_radius"] = base_pickup + magnet + float(gear.get("pickup", 0.0)) \
		+ float(rm.get("pickup", 0.0)) + float(altar.get("pickup", 0.0)) \
		+ float(chapter.get("pickup", 0.0))
	values["armor"] = base_armor + alloy + float(gear.get("armor", 0.0)) \
		+ float(rm.get("armor", 0.0)) + float(set_bonus.get("armor", 0.0)) \
		+ float(chapter.get("armor", 0.0))
	values["crit"] = clampf(base_crit + star + float(gear.get("crit", 0.0)) \
		+ float(rm.get("crit", 0.0)) + float(altar.get("crit", 0.0)) \
		+ float(set_bonus.get("crit", 0.0)) + float(chapter.get("crit", 0.0)), 0.0, MAX_CRIT)
	values["regen"] = base_regen + nano + float(gear.get("regen", 0.0)) \
		+ float(rm.get("regen", 0.0)) + float(set_bonus.get("regen", 0.0)) \
		+ float(chapter.get("regen", 0.0))
	values["xp_mult"] = 1.0 + float(rm.get("xp_mult", 0.0)) + float(altar.get("xp_pct", 0.0)) \
		+ float(chapter.get("xp_pct", 0.0))
	return values


func add_relic(id: String) -> bool:
	if id == "" or id in relics or not RelicData.RELICS.has(id):
		return false
	relics.append(id)
	_rebuild_relic_mods()
	recalc_stats()
	stats_changed.emit()
	Game.note_relics(relics.size())
	return true


static func checkpoint_revives(saved: Dictionary) -> int:
	var gear := int(saved.get("gear_revives", -1))
	if gear < 0:
		gear = Game.gacha_effect_count("revive")
	var owned = saved.get("relics", [])
	return remaining_revives(gear, owned if owned is Array else [], int(saved.get("revives_used", 0)))


static func remaining_revives(gear: int, owned: Array, used: int) -> int:
	var total := gear
	for id in RelicData.RELICS:
		if id in owned:
			total += int(RelicData.RELICS[id]["mods"].get("revive", 0))
	return maxi(0, total - used)


func _rebuild_relic_mods() -> void:
	relic_mods.clear()
	revive_charges = remaining_revives(gear_revives, relics, revives_used)
	for id in relics:
		var info := RelicData.get_relic(String(id))
		var mods: Dictionary = info.get("mods", {})
		for key in mods:
			var value := float(mods[key])
			if key != "revive":
				relic_mods[key] = float(relic_mods.get(key, 0.0)) + value


static func starting_weapon_levels(layout: Dictionary = Game.equipped, upgraded: Dictionary = {}) -> Dictionary:
	var levels := {}
	for entry in Game.equipped_weapons(layout):
		var item: Dictionary = entry["item"]
		if not upgraded.is_empty() and item["uid"] == upgraded["uid"]:
			item = upgraded
		var wid := String(item["weapon_id"])
		if WEAPON_SCRIPTS.has(wid):
			levels[wid] = clampi(EquipmentData.starting_weapon_level(item), 1, int(GameData.WEAPONS[wid]["max_level"]))
	if levels.is_empty():
		levels[String(Game.character_data().get("fallback_weapon", "moon_shot"))] = 1
	return levels


func _equip_starting_weapons() -> void:
	var levels := starting_weapon_levels()
	for wid in levels:
		add_weapon(wid)
		for step in range(1, int(levels[wid])):
			upgrade_weapon(wid)


static func _valid_run_bonuses(saved: Variant) -> bool:
	# 구버전이나 불완전한 기록은 현재 출전 보너스 전체를 유지한다.
	if not saved is Dictionary:
		return false
	for source in ["gear", "set_bonus", "altar", "chapter"]:
		var group = saved.get(source)
		if not group is Dictionary:
			return false
		for value in group.values():
			if not (value is int or value is float) or not is_finite(float(value)) or value < 0:
				return false
	return true


static func checkpoint_starting_stats(id: String, saved: Variant) -> Dictionary:
	if not _valid_run_bonuses(saved):
		return {}
	return _build_stats(CharacterData.get_character(id), {}, {}, saved)


func restore_run_state(snap: Dictionary) -> bool:
	if snap.is_empty():
		return false
	_restoring = true
	if _valid_run_bonuses(snap.get("run_bonuses")):
		run_bonuses = snap["run_bonuses"].duplicate(true)
	for id in weapons.keys():
		var old = weapons[id]
		if old != null and is_instance_valid(old):
			old.queue_free()
	weapons.clear()
	weapon_levels.clear()
	weapon_damage.clear()
	weapon_mastery.clear()
	weapon_kills.clear()
	var saved_kills = snap.get("weapon_kills", {})
	if saved_kills is Dictionary:
		for id in GameData.WEAPONS:
			var count = saved_kills.get(id)
			if count is int and count > 0 and count <= Game.kills:
				weapon_kills[id] = count
	target_damage.clear()
	var tracked_from = snap.get("target_damage_start", Game.time)
	target_damage_start = Game.time
	if (tracked_from is float or tracked_from is int) and tracked_from >= 0.0 and tracked_from <= Game.time:
		target_damage_start = float(tracked_from)
	evolution_marks.clear()
	weapon_acquired_at.clear()
	companion_healing = maxf(0.0, float(snap.get("companion_healing", 0.0)))
	healing_start = float(snap.get("healing_start", Game.time))
	healing_totals.clear()
	var saved_healing = snap.get("healing_totals")
	if saved_healing is Dictionary:
		for source in HEAL_SOURCES:
			var entry = saved_healing.get(source)
			if not entry is Dictionary:
				continue
			var applied = entry.get("applied")
			var excess = entry.get("excess")
			if applied is float and excess is float and is_finite(applied) and is_finite(excess) and applied >= 0.0 and excess >= 0.0:
				healing_totals[source] = {"applied": applied, "excess": excess}
				# 이전 저장의 누적 회복량에 복귀 후 발동 횟수만 섞이지 않게 한다.
				var triggers = entry.get("triggers")
				if triggers is int and triggers > 0:
					healing_totals[source]["triggers"] = triggers
	summons_blocked = maxi(0, int(snap.get("summons_blocked", 0)))
	damage_start = float(snap.get("damage_start", 0.0))
	skill_damage_start = float(snap.get("skill_damage_start", Game.time))
	# 이전 버전의 피해 기록과 새 적중 통계의 집계 기간은 다를 수 있다.
	var saved_ult = snap.get("ultimate_stats")
	ultimate_stats = EMPTY_ULTIMATE_STATS.duplicate()
	ultimate_stats.since = Game.time
	if saved_ult is Dictionary:
		var since = saved_ult.get("since")
		if since is float and since >= 0.0 and since <= Game.time:
			ultimate_stats.since = since
			for key in ["casts", "burst_hits", "strike_hits", "cleared"]:
				var count = saved_ult.get(key)
				if count is int and count >= 0:
					ultimate_stats[key] = count
	_restore_recent_hits(snap.get("recent_hits", []))
	_restore_hit_totals(snap)
	var saved_damage = snap.get("weapon_damage", {})
	if saved_damage is Dictionary:
		for id in GameData.WEAPONS.keys() + ["companion", "synergy", "cover_burst", "ultimate", "ultimate_strike", "nova"]:
			var amount = saved_damage.get(id, 0.0)
			if (amount is float or amount is int) and is_finite(float(amount)) and amount > 0:
				weapon_damage[id] = float(amount)
	var split = snap.get("target_damage", {})
	if split is Dictionary:
		for id in GameData.WEAPONS:
			var entry = split.get(id)
			if not entry is Dictionary:
				continue
			var boss_loss = entry.get("boss")
			var normal_loss = entry.get("normal")
			if not (boss_loss is float or boss_loss is int) or not (normal_loss is float or normal_loss is int):
				continue
			var total := float(boss_loss) + float(normal_loss)
			var recorded := float(weapon_damage.get(id, 0.0))
			if is_finite(total) and boss_loss >= 0 and normal_loss >= 0 and total > 0.0 \
					and (total <= recorded or is_equal_approx(total, recorded)):
				target_damage[id] = {"boss": float(boss_loss), "normal": float(normal_loss)}
	_restore_synergy_totals(snap.get("synergy_totals", {}))
	passive_levels.clear()
	evolutions.clear()
	banned.clear()
	_evo_notified.clear()
	relics.clear()
	# 이전 버전에는 출전 장비의 부활 횟수가 없어 초기화 때 읽은 값을 유지한다.
	if int(snap.get("gear_revives", -1)) >= 0:
		gear_revives = int(snap["gear_revives"])
	revives_used = maxi(0, int(snap.get("revives_used", 0)))
	xp_fraction = clampf(float(snap.get("xp_fraction", 0.0)), 0.0, 0.999999)
	regen_fraction = clampf(float(snap.get("regen_fraction", 0.0)), 0.0, 0.999999)
	var relic_data = snap.get("relics", [])
	if relic_data is Array:
		for id in relic_data:
			var rid := String(id)
			if RelicData.RELICS.has(rid) and not (rid in relics):
				relics.append(rid)
	_rebuild_relic_mods()

	var passive_data = snap.get("passive_levels", {})
	if passive_data is Dictionary:
		for id in passive_data.keys():
			if GameData.PASSIVES.has(String(id)):
				passive_levels[String(id)] = maxi(0, int(passive_data[id]))
	var weapon_data = snap.get("weapon_levels", {})
	var acquired = snap.get("weapon_acquired_at", {})
	if weapon_data is Dictionary:
		for id in weapon_data.keys():
			var wid := String(id)
			if not GameData.WEAPONS.has(wid):
				continue
			add_weapon(wid)
			# 이어하기 시점은 최초 획득 시점이 아니므로 이전 저장에는 시간을 추정하지 않는다.
			var start = acquired.get(wid) if acquired is Dictionary else null
			if (start is float or start is int) and is_finite(float(start)) and start >= 0.0 and start <= Game.time:
				weapon_acquired_at[wid] = float(start)
			else:
				weapon_acquired_at.erase(wid)
			var target := clampi(int(weapon_data[id]), 1, int(GameData.WEAPONS[wid]["max_level"]))
			for step in range(1, target):
				upgrade_weapon(wid)
	var evo_data = snap.get("evolutions", {})
	var marks = snap.get("evolution_marks", {})
	if evo_data is Dictionary:
		for id in evo_data.keys():
			var base_id := String(id)
			if GameData.EVOLUTIONS.has(base_id):
				evolve_weapon(base_id)
				var mark = marks.get(base_id) if marks is Dictionary else null
				if not evolutions.has(base_id) or not mark is Dictionary:
					continue
				var at = mark.get("time")
				var dealt = mark.get("damage")
				if not (at is float or at is int) or not (dealt is float or dealt is int):
					continue
				if at >= maxf(damage_start, float(weapon_acquired_at.get(base_id, 0.0))) and at <= Game.time and dealt >= 0.0 and dealt <= float(weapon_damage.get(base_id, 0.0)):
					evolution_marks[base_id] = {"time": at, "damage": dealt}

	# 후보 제외는 복원된 무기의 보유 여부에 영향을 주지 않는다.
	var banned_data = snap.get("banned", {})
	if banned_data is Dictionary:
		for id in banned_data.keys():
			if bool(banned_data[id]):
				banned[String(id)] = true
	evolution_goal = String(snap.get("evolution_goal", ""))
	if not can_target_evolution(evolution_goal):
		evolution_goal = ""

	recalc_stats()
	var saved_pos = snap.get("position", Vector2.ZERO)
	if saved_pos is Vector2:
		var limit := GameData.PLAYER_LIMIT
		global_position = Vector2(
			clampf(saved_pos.x, -limit, limit),
			clampf(saved_pos.y, -limit, limit)
		)
	hp = minf(float(snap.get("hp", max_hp)), max_hp)
	ultimate_charge = clampf(float(snap.get("ultimate_charge", 0.0)), 0.0, ultimate_max)
	_restore_strikes(snap.get("pending_strikes", []))
	var movement: Dictionary = snap.get("movement", {})
	var saved_guard := float(snap.get("invuln", 0.0))
	saved_guard = clampf(saved_guard, 0.0, CARD_GUARD) if is_finite(saved_guard) else 0.0
	# 로비 왕복으로 무적 시간을 채우지 않도록 전투 시간으로만 대기한다.
	var wait_left := resume_guard_wait(snap)
	_resume_guard_ready_at = Game.time + (wait_left if wait_left > 0.0 else RESUME_GUARD_INTERVAL)
	invuln = resume_guard_time(snap)
	_revive_guard = movement.get("revive_guard", false) == true and saved_guard == invuln and invuln > 0.0 and saved_guard <= REVIVE_GUARD
	var duration = movement.get("guard_duration", saved_guard)
	_guard_duration = invuln
	if _revive_guard:
		_guard_duration = REVIVE_GUARD
	elif saved_guard == invuln and duration is float and is_finite(duration):
		_guard_duration = clampf(duration, invuln, CARD_GUARD)
	dash_cd = clampf(float(snap.get("dash_cd", 0.0)), 0.0, dash_cd_max)
	_restore_movement(movement)
	_sync_dash_gauge()
	_dash_gauge.queue_redraw()
	_last_kills = Game.kills
	_flash = 0.0
	_restoring = false
	hp_changed.emit(hp, max_hp)
	stats_changed.emit()
	return true


func add_weapon(id: String) -> void:
	if banned.has(id):
		return
	if weapon_levels.has(id):
		upgrade_weapon(id)
		return
	var script: Script = WEAPON_SCRIPTS.get(id)
	if script == null:
		return
	var w = script.new()
	_holder.add_child(w)
	w.base_weapon_id = id
	w.setup(self, 1)
	weapons[id] = w
	weapon_levels[id] = 1
	weapon_mastery[id] = Game.mastery_level(id)
	weapon_acquired_at[id] = Game.time
	stats_changed.emit()


func upgrade_weapon(id: String) -> void:
	if evolutions.has(id) or banned.has(id):
		return
	var lv := int(weapon_levels.get(id, 1)) + 1
	var info: Dictionary = GameData.WEAPONS[id]
	if lv > int(info.max_level):
		return
	weapon_levels[id] = lv
	if weapons.has(id) and is_instance_valid(weapons[id]):
		weapons[id].set_level(lv)
	stats_changed.emit()


func _weapon_at_max(base_id: String) -> bool:
	return int(weapon_levels.get(base_id, 0)) >= int(GameData.WEAPONS[base_id]["max_level"])


func evolve_weapon(base_id: String) -> void:
	if banned.has(base_id):
		return
	var evo := GameData.evolution_for(base_id)
	if evo.is_empty() or evolutions.has(base_id):
		return
	if not _weapon_at_max(base_id):
		return
	if int(passive_levels.get(String(evo["passive"]), 0)) < int(evo["passive_level"]):
		return
	var previous = weapons.get(base_id)
	var script: Script = load(String(evo["scene"]))
	var w = script.new()
	_holder.add_child(w)
	w.base_weapon_id = base_id
	w.setup(self, 1)
	if is_instance_valid(previous):
		previous.set_process(false)
		previous.hide()
		if not _restoring:
			w.inherit_evolution(previous)
		previous.queue_free()
	weapons[base_id] = w
	evolutions[base_id] = String(evo["id"])
	if not _restoring:
		# 진화 당시의 전투 시간과 누적 피해를 보관해 두 구간을 분리한다.
		evolution_marks[base_id] = {"time": Game.time, "damage": float(weapon_damage.get(base_id, 0.0))}
	if evolution_goal == base_id:
		evolution_goal = ""
	_evo_notified[base_id + ":ready"] = true
	stats_changed.emit()
	Game.note_evolution(evolutions.size())
	if not _restoring:
		FX.evolution_burst(global_position + Vector2(0, -10), evo.color)
		Audio.play("levelup", 0.85, -2.0)
		Game.warning.emit("무기 진화! %s" % String(evo["name"]), 3.2)


func check_evolution_ready() -> void:
	for base_id in GameData.EVOLUTIONS.keys():
		if not can_target_evolution(base_id) or not _weapon_at_max(base_id):
			continue
		var evo: Dictionary = GameData.EVOLUTIONS[base_id]
		var base_info: Dictionary = GameData.WEAPONS[base_id]
		var passive_info: Dictionary = GameData.PASSIVES[evo["passive"]]
		var need := int(evo["passive_level"])
		if int(passive_levels.get(String(evo["passive"]), 0)) < need:
			var hint_key := String(base_id) + ":hint"
			if not _evo_notified.has(hint_key):
				_evo_notified[hint_key] = true
				Game.warning.emit("%s 완성 · %s %dLv → %s" % [
					String(base_info["name"]), String(passive_info["name"]), need, String(evo["name"])
				], 3.2)
				FX.float_text(global_position + Vector2(0, -38), "진화 조건", Color(1.0, 0.82, 0.4), 20)
		else:
			var ready_key := String(base_id) + ":ready"
			if not _evo_notified.has(ready_key):
				_evo_notified[ready_key] = true
				Game.warning.emit("진화 조건 충족! %s → %s" % [
					String(base_info["name"]), String(evo["name"])
				], 3.4)
				FX.float_text(global_position + Vector2(0, -42), "진화 가능!", Color(1.0, 0.86, 0.45), 24)
				Audio.play("levelup", 1.25, -10.0)


func apply_upgrade(choice: Dictionary) -> void:
	match String(choice.get("kind", "")):
		"weapon":
			var id := String(choice["id"])
			if weapon_levels.has(id):
				upgrade_weapon(id)
			else:
				add_weapon(id)
		"passive":
			var id := String(choice["id"])
			passive_levels[id] = int(passive_levels.get(id, 0)) + 1
			recalc_stats()
		"heal":
			if hp >= max_hp:
				invuln = maxf(invuln, CARD_GUARD)
				FX.ring(global_position, character_color, 90.0, 0.6, "halo")
				FX.float_text(global_position + Vector2(0, -34), "무적 %s초" % String.num(CARD_GUARD, 1), character_color, 20)
			else:
				heal(CARD_HEAL, true, "card")
		"xp":
			Game.add_xp(CARD_XP)
		"nova":
			if manager != null:
				manager.damage_all(CARD_NOVA, self, "", "nova")
			FX.flash(Color(0.7, 1.0, 0.9), 0.2, 0.4)
			FX.shake(6.0, 0.3)
		"evolution":
			evolve_weapon(String(choice["id"]))
	stats_changed.emit()
	check_evolution_ready()


func remaining_evolution_materials(base: String) -> int:
	return evolution_material_count(base, weapon_levels, passive_levels)


static func evolution_material_count(base: String, weapons_at_start: Dictionary, passives: Dictionary = {}) -> int:
	var evo: Dictionary = GameData.EVOLUTIONS[base]
	var weapon_needed := int(GameData.WEAPONS[base]["max_level"]) - int(weapons_at_start.get(base, 0))
	var passive_needed := int(evo["passive_level"]) - int(passives.get(evo["passive"], 0))
	return maxi(0, weapon_needed) + maxi(0, passive_needed)


func can_target_evolution(base: String) -> bool:
	if not GameData.EVOLUTIONS.has(base) or banned.has(base) or evolutions.has(base):
		return false
	var evo: Dictionary = GameData.EVOLUTIONS[base]
	return not banned.has(evo["passive"]) or int(passive_levels.get(evo["passive"], 0)) >= int(evo["passive_level"])


func advances_goal(card: Dictionary) -> bool:
	if not can_target_evolution(evolution_goal):
		return false
	var evo: Dictionary = GameData.EVOLUTIONS[evolution_goal]
	if card["kind"] == "passive":
		return card["id"] == evo["passive"] and int(card["level"]) <= int(evo["passive_level"])
	return card["id"] == evolution_goal


func _is_growth_card(card: Dictionary) -> bool:
	if card["kind"] == "weapon":
		return not card["is_new"]
	if card["kind"] == "passive":
		for base in weapon_levels:
			if not can_target_evolution(base):
				continue
			var evo: Dictionary = GameData.EVOLUTIONS[base]
			if card["id"] == evo["passive"] and int(card["level"]) <= int(evo["passive_level"]):
				return true
	return false


func _xp_card_detail() -> String:
	var remaining := Game.xp + CARD_XP
	var need := Game.xp_need
	var predicted := Game.level
	while remaining >= need:
		remaining -= need
		predicted += 1
		need = GameData.xp_requirement(predicted)
	var detail := "경험치 +%d\nLv.%d  ·  %d / %d" % [CARD_XP, predicted, remaining, need]
	if predicted > Game.level:
		return detail + "\n추가 선택 %d회" % (predicted - Game.level)
	return detail + "\n다음 레벨까지 %d" % (need - remaining)


func passive_at_limit(id: String) -> bool:
	return (id == "star" and crit >= MAX_CRIT) or (id == "coolant" and cooldown_mult <= MIN_COOLDOWN_MULT)


func _needed_for_evolution(id: String, level: int) -> bool:
	for base in GameData.EVOLUTIONS:
		var evo: Dictionary = GameData.EVOLUTIONS[base]
		if evo["passive"] == id and level < int(evo["passive_level"]) and can_target_evolution(base):
			return true
	return false


func get_upgrade_choices(count: int = 3, saved_ids: Array = [], previous: Array = [], replace_index: int = -1) -> Array:
	var pool: Array = []
	for id in GameData.WEAPONS.keys():
		if evolutions.has(id) or banned.has(id):
			continue
		var info: Dictionary = GameData.WEAPONS[id]
		var lv := int(weapon_levels.get(id, 0))
		if lv == 0:
			pool.append({
				"kind": "weapon", "id": id, "name": info.name, "tag": info.tag,
				"icon": info.icon, "desc": String(info.desc) + "\n" + GameData.weapon_detail(id, 1, damage_mult, cooldown_mult),
				"level": 1, "old_level": 0, "max_level": int(info.max_level),
				"color": info.color, "is_new": true, "weight": 1.8,
			})
		elif lv < int(info.max_level):
			pool.append({
				"kind": "weapon", "id": id, "name": info.name, "tag": info.tag,
				"icon": info.icon, "desc": GameData.weapon_upgrade_detail(id, lv, damage_mult, cooldown_mult),
				"level": lv + 1, "old_level": lv, "max_level": int(info.max_level),
				"color": info.color, "is_new": false, "weight": 1.2,
			})
	for id in GameData.PASSIVES.keys():
		if banned.has(id):
			continue
		var info: Dictionary = GameData.PASSIVES[id]
		var lv := int(passive_levels.get(id, 0))
		if lv >= int(info.max_level):
			continue
		# 상한에 도달해도 아직 획득하지 않은 무기의 진화 경로는 남긴다.
		if passive_at_limit(id) and not _needed_for_evolution(id, lv):
			continue
		pool.append({
			"kind": "passive", "id": id, "name": info.name, "tag": info.tag,
			"icon": info.icon, "desc": GameData.passive_upgrade_detail(id, lv),
			"level": lv + 1, "old_level": lv, "max_level": int(info.max_level),
			"color": info.color, "is_new": lv == 0, "weight": 1.0,
		})
	var evo_cards: Array = []
	for base_id in GameData.EVOLUTIONS.keys():
		if not can_target_evolution(base_id) or not _weapon_at_max(base_id):
			continue
		var evo: Dictionary = GameData.EVOLUTIONS[base_id]
		if int(passive_levels.get(String(evo["passive"]), 0)) < int(evo["passive_level"]):
			continue
		var base_info: Dictionary = GameData.WEAPONS[base_id]
		var passive_info: Dictionary = GameData.PASSIVES[evo["passive"]]
		var volley := ""
		if base_id in ["meteor", "moon_shot"] and is_instance_valid(manager):
			volley = manager.volley_preview(WeaponBase.attack_origin(global_position), evo.id)
		evo_cards.append({
			"kind": "evolution", "id": base_id, "evo_id": evo["id"],
			"name": evo["name"], "tag": evo["tag"], "icon": evo["icon"],
			"recipe": "%s %dLv + %s %dLv" % [
				String(base_info["name"]), int(base_info["max_level"]), String(passive_info["name"]),
				int(evo["passive_level"])
			],
			"desc": GameData.evolution_upgrade_detail(base_id, damage_mult, cooldown_mult, volley),
			"level": 1, "old_level": int(base_info["max_level"]), "max_level": 1,
			"color": evo["color"], "is_new": false, "weight": 0.0,
		})
	# 진화 후보를 비교할 수 있게 하되 일반 강화나 회복 자리도 하나 남긴다.
	var evo_slots := mini(evo_cards.size(), maxi(1, count - 1))
	# 이전 버전에서 진화 한 장과 함께 저장한 보조 카드도 복원한다.
	var reserved := evo_slots if saved_ids.is_empty() else mini(1, evo_slots)
	if pool.size() + reserved < count:
		var restored := minf(CARD_HEAL, max_hp - hp)
		var detail := "체력 +%s\n%s → %s / %s" % [
			String.num(restored, 1), String.num(hp, 1), String.num(hp + restored, 1), String.num(max_hp, 1)]
		if hp >= max_hp:
			detail = "현재 체력이 가득 찼습니다.\n전투 재개 후 %s초간 무적\n중복 선택 시 시간 유지" % String.num(CARD_GUARD, 1)
		pool.append({
			"kind": "heal", "id": "heal", "name": "달빛 보호" if hp >= max_hp else "달빛 회복", "tag": "MOON HEAL",
			"guard": hp >= max_hp,
			"icon": "res://assets/art/ui/icon_heart.png",
			"desc": detail, "level": 0, "old_level": 0, "max_level": 0,
			"color": Color(0.92, 0.45, 0.42), "is_new": false, "weight": 0.7,
		})
	if pool.size() + reserved < count:
		pool.append({
			"kind": "xp", "id": "xp", "name": "응축된 달빛", "tag": "MOON XP",
			"icon": "res://assets/art/ui/icon_moon.png",
			"desc": _xp_card_detail(), "level": 0, "old_level": 0, "max_level": 0,
			"color": Color(0.7, 0.9, 1.0), "is_new": false, "weight": 0.6,
		})
	if pool.size() + reserved < count:
		var damage := CARD_NOVA * damage_mult
		var preview: Dictionary = manager.nova_preview(damage) if manager != null else {"targets": 0, "lethal": 0}
		var targets := "적 %d마리 · 예상 처치 %d" % [preview.targets, preview.lethal] if preview.targets > 0 else "현재 공격할 적 없음"
		pool.append({
			"kind": "nova", "id": "nova", "name": "달빛 폭발", "tag": "MOON BURST",
			"icon": "res://assets/art/ui/icon_pulse.png",
			"desc": "%s\n일반 피해 %s 기준\n치명타 가능 · 주변 장애물 피해" % [targets, String.num(damage, 1)],
			"level": 0, "old_level": 0,
			"max_level": 0, "color": Color(0.6, 0.95, 1.0), "is_new": false, "weight": 0.6,
		})
	var picked: Array = []
	var saved_slots := {}
	var has_goal := false
	if not saved_ids.is_empty():
		var available := {}
		for card in pool + evo_cards:
			available["%s:%s" % [card["kind"], card["id"]]] = card
		# 기존 선택지를 먼저 확보하고 누락되거나 중복된 자리만 다시 뽑는다.
		for i in mini(count, saved_ids.size()):
			var key = saved_ids[i]
			if not key is String or not available.has(key):
				continue
			var saved: Dictionary = available[key]
			saved_slots[i] = saved
			available.erase(key)
			has_goal = has_goal or advances_goal(saved)
			if saved.kind == "evolution":
				evo_cards.erase(saved)
				evo_slots -= 1
			else:
				pool.erase(saved)
		count -= saved_slots.size()
		if count == 0:
			return saved_slots.values()
	var old_ids := {}
	for card in previous:
		old_ids[card["id"]] = true
	var fresh := pool.filter(func(card): return not old_ids.has(card["id"]))
	var fresh_evos := evo_cards.filter(func(card): return not old_ids.has(card["id"]))
	var goal_evos := evo_cards.filter(advances_goal)
	var fresh_goal := fresh.filter(advances_goal)
	if replace_index >= 0:
		picked = previous.duplicate()
		var kept_evos := 0
		for i in picked.size():
			if i != replace_index and picked[i].kind == "evolution":
				kept_evos += 1
		if kept_evos >= evo_slots:
			fresh_evos.clear()
			goal_evos.clear()
		var alternatives := fresh_evos if not fresh_evos.is_empty() else fresh
		if not goal_evos.is_empty() and not old_ids.has(evolution_goal):
			alternatives = goal_evos
		elif not fresh_goal.is_empty():
			alternatives = fresh_goal
		if alternatives.is_empty():
			return []
		picked[replace_index] = alternatives.pick_random()
		# 무기 제외로 같은 화면의 진화 재료가 쓸모없어지면 그 자리도 교체한다.
		if picked[replace_index].kind == "evolution":
			fresh_evos.erase(picked[replace_index])
			kept_evos += 1
		else:
			fresh.erase(picked[replace_index])
		var unused := fresh_evos.slice(0, maxi(0, evo_slots - kept_evos)) + fresh
		for i in picked.size():
			var kept: Dictionary = picked[i]
			if kept.kind != "passive" or not passive_at_limit(kept.id):
				continue
			if _needed_for_evolution(kept.id, int(kept.old_level)):
				continue
			if unused.is_empty():
				return []
			picked[i] = unused.pop_front()
		return picked
	# 완성한 목표 진화는 유지하고 나머지는 직전 화면에 없던 후보부터 채운다.
	for i in mini(evo_slots, count):
		var options := fresh_evos if not fresh_evos.is_empty() else evo_cards
		var evolution: Dictionary = goal_evos.pop_front() if not goal_evos.is_empty() else options.pick_random()
		picked.append(evolution)
		fresh_evos.erase(evolution)
		evo_cards.erase(evolution)
	var repeats := pool.filter(func(card): return old_ids.has(card["id"]))
	if picked.size() < count:
		var priority: Array = []
		var choice_level := Game.upgrade_choice_level()
		var guaranteed := not has_goal and not evolution_goal.is_empty() and choice_level % 2 == 0
		if guaranteed or not previous.is_empty():
			priority = fresh_goal
			if guaranteed and priority.is_empty():
				priority = repeats.filter(advances_goal)
			if previous.is_empty() and not weapon_levels.has(evolution_goal):
				priority = priority.filter(func(card): return card["kind"] == "weapon")
		if previous.is_empty() and picked.is_empty() and priority.is_empty():
			if choice_level <= 4:
				priority = fresh.filter(func(card): return card["kind"] == "weapon" and not card["is_new"])
			if priority.is_empty():
				priority = fresh.filter(_is_growth_card)
		if not priority.is_empty():
			var growth: Dictionary = priority.pick_random()
			picked.append(growth)
			fresh.erase(growth)
			repeats.erase(growth)
	while picked.size() < count and (not fresh.is_empty() or not repeats.is_empty()):
		var candidates := fresh if not fresh.is_empty() else repeats
		var total := 0.0
		for card in candidates:
			total += float(card["weight"])
		var roll := randf() * total
		for i in candidates.size():
			roll -= float(candidates[i]["weight"])
			if roll <= 0.0 or i == candidates.size() - 1:
				picked.append(candidates.pop_at(i))
				break
	# 저장 순서대로 삽입해 빈칸 앞뒤의 카드 위치를 모두 유지한다.
	for index in saved_slots:
		picked.insert(index, saved_slots[index])
	return picked


func roll_damage(base: float) -> Dictionary:
	var dmg := base * damage_mult
	var is_crit := randf() < crit
	if is_crit:
		dmg *= crit_mult
	return {"damage": dmg, "crit": is_crit}


func record_synergy(key: String, dealt: float) -> void:
	var entry: Dictionary = synergy_totals.get(key, {"count": 0, "damage": 0.0})
	entry["count"] += 1
	entry["damage"] += dealt
	synergy_totals[key] = entry


func _restore_synergy_totals(saved: Variant) -> void:
	synergy_totals.clear()
	if not saved is Dictionary:
		return
	var remaining := float(weapon_damage.get("synergy", 0.0))
	for combo in GameData.STATUS_SYNERGIES:
		var key := GameData.synergy_key(combo)
		var entry = saved.get(key)
		if not entry is Dictionary:
			continue
		var count = entry.get("count")
		var amount = entry.get("damage")
		if not count is int or count <= 0 or not (amount is int or amount is float):
			continue
		if not is_finite(float(amount)) or amount < 0.0:
			continue
		var damage := minf(remaining, float(amount))
		synergy_totals[key] = {"count": count, "damage": damage}
		remaining -= damage


func _restore_recent_hits(saved: Variant) -> void:
	recent_hits.clear()
	if not saved is Array:
		return
	for entry in saved.slice(maxi(0, saved.size() - HIT_HISTORY_LIMIT)):
		if not entry is Dictionary or not entry.get("attack") is String or not entry.get("attacker") is String:
			continue
		var valid := true
		for key in ["time", "damage", "hp"]:
			var value = entry.get(key)
			if not (value is float or value is int) or not is_finite(float(value)) or value < 0:
				valid = false
				break
		if valid and entry["time"] <= Game.time and entry.get("revived") is bool:
			var hit: Dictionary = entry.duplicate()
			if hit["attack"] == "심장 박동":
				hit["attack"] = "심장 파동"
			recent_hits.append(hit)


func _record_hit_loss(hit: Dictionary) -> void:
	var attack := String(hit["attack"])
	var totals: Dictionary = hit_totals.get(attack, {"count": 0, "loss": 0.0})
	totals["count"] += 1
	# 치명타가 남은 체력을 초과한 부분은 실제 체력 손실에서 제외한다.
	totals["loss"] += minf(hit["damage"], hit["hp"])
	hit_totals[attack] = totals


func _restore_hit_totals(snap: Dictionary) -> void:
	hit_totals.clear()
	partial_hit_totals = bool(snap.get("partial_hit_totals", false))
	var saved = snap.get("hit_totals")
	if saved is Dictionary:
		for attack in saved:
			var entry = saved[attack]
			if not attack is String or not entry is Dictionary:
				partial_hit_totals = true
				continue
			var count = entry.get("count")
			var loss = entry.get("loss")
			if count is int and count > 0 and (loss is int or loss is float) and is_finite(float(loss)) and loss > 0.0:
				# 이전 버전의 피격 명칭도 현재 예고와 같은 공격으로 집계한다.
				var key: String = "심장 파동" if attack == "심장 박동" else attack
				var totals: Dictionary = hit_totals.get(key, {"count": 0, "loss": 0.0})
				totals["count"] += count
				totals["loss"] += float(loss)
				hit_totals[key] = totals
			else:
				partial_hit_totals = true
	if hit_totals.is_empty() and (not recent_hits.is_empty() or Game.run_damage_taken > 0.0):
		# 이전 버전은 마지막 다섯 건만 남아 있으므로 전체 전투 기록과 구분한다.
		partial_hit_totals = true
		for hit in recent_hits:
			_record_hit_loss(hit)


func revival_health() -> float:
	return maxf(1.0, max_hp * 0.5)


static func damage_after_armor(amount: float, defense: float) -> float:
	return maxf(1.0, amount - defense)


func protected_at_hit(overrun: float) -> bool:
	return invuln > 0.0 or (frame_guard > 0.0 and overrun > _frame_delta - frame_guard)


func position_at_hit(overrun: float) -> Vector2:
	# 대시 중에는 무적이므로 대시가 끝난 뒤 걸은 구간만 역산한다.
	if _walk_duration <= 0.0:
		return global_position
	return global_position.lerp(_walk_start_position, clampf(overrun / _walk_duration, 0.0, 1.0))


func take_damage(amount: float, attacker: String = "", attack: String = "", source_dir := Vector2.ZERO) -> bool:
	if dead or invuln > 0.0 or not Game.running:
		return false
	var dmg := damage_after_armor(amount, armor)
	var before := hp
	hp = maxf(0.0, hp - dmg)
	var hit := {"time": Game.time, "attacker": attacker, "attack": attack, "incoming": amount,
			"armor": armor,
		"dash_cd": dash_cd, "dash_queued": has_queued_dash(), "ultimate_left": ultimate_kills_left(),
		"damage": dmg, "hp": before, "revived": hp <= 0.0 and revive_charges > 0}
	_hit_from = Vector2.ZERO
	_hit_cue_left = 0.0
	if not source_dir.is_zero_approx():
		var sector := posmod(roundi(source_dir.angle() / (PI * 0.25)), 8)
		hit["direction"] = sector
		_hit_from = Vector2.from_angle(sector * PI * 0.25)
		_hit_cue_left = 0.38
	_dash_gauge.queue_redraw()
	recent_hits.append(hit)
	_record_hit_loss(hit)
	if recent_hits.size() > HIT_HISTORY_LIMIT:
		recent_hits.pop_front()
	Game.note_damage_taken(before - hp)
	invuln = 0.75
	_flash = 0.12
	_heal_cue_left = 0.0
	hp_changed.emit(hp, max_hp)
	FX.hurt(global_position)
	FX.damage_number(global_position + Vector2(0, -30), dmg, Color(1.0, 0.45, 0.42), false, false, true)
	Audio.play("hurt", randf_range(0.9, 1.06), -2.0, _hit_from.x)
	Haptics.play("hurt", clampf(dmg / maxf(1.0, max_hp) * 2.2, 0.35, 1.35))
	FX.set_low_hp(hp < max_hp * 0.3)
	if hp <= 0.0:
		if revive_charges > 0:
			revive_charges -= 1
			revives_used += 1
			hp = revival_health()
			invuln = REVIVE_GUARD
			_revive_guard = true
			_flash = 0.0
			_dash_gauge.queue_redraw()
			FX.set_low_hp(false)
			hp_changed.emit(hp, max_hp)
			revived.emit()
			FX.flash(Color(1.0, 0.75, 0.35), 0.3, 0.7)
			FX.ring(global_position, Color(1.0, 0.82, 0.4), 120.0, 0.6, "halo")
			FX.enemy_death(global_position, Color(1.0, 0.8, 0.4), true)
			Game.warning.emit("부활!  ·  체력 50%% 회복  ·  남은 부활 %d회" % revive_charges, 2.8)
			Audio.play("levelup", 0.7, -2.0)
			Haptics.play("levelup", 1.2)
		else:
			# 부활로 넘긴 공격은 패배 원인으로 남기지 않는다.
			fatal_hit = hit
			_die()
	return true


func heal(amount: float, show_fx: bool = true, source: String = "") -> float:
	if dead or amount <= 0.0:
		return 0.0
	var before := hp
	hp = minf(max_hp, hp + amount)
	var applied := maxf(0.0, hp - before)
	if not source.is_empty():
		var totals: Dictionary = healing_totals.get(source, {"applied": 0.0, "excess": 0.0, "triggers": 0})
		if totals.has("triggers"):
			totals.triggers += 1
		totals.applied += applied
		totals.excess += maxf(0.0, amount - applied)
		healing_totals[source] = totals
		if source == "companion":
			companion_healing += applied
	if applied > 0.0:
		hp_changed.emit(hp, max_hp)
		FX.set_low_hp(hp < max_hp * 0.3)
		var weapon_heal := source == "life_circuit" or source == "moonlight_tempest"
		if (show_fx or weapon_heal) and _heal_cue_left <= 0.0:
			if show_fx:
				Haptics.play("heal")
			_heal_cue_left = 0.45
			_dash_gauge.queue_redraw()
		if show_fx or weapon_heal:
			var offset := Vector2(0, -34)
			if source == "life_circuit":
				offset.x = -54
			elif source == "moonlight_tempest":
				offset.x = 54
			var amount_text := "+<0.1" if applied < 0.1 else "+" + String.num(applied, 1)
			FX.float_text(global_position + offset, amount_text, Color(0.6, 1.0, 0.75), 20)
	return applied


func _die() -> void:
	if dead:
		return
	dead = true
	Game.end_run(false)
	FX.enemy_death(global_position + Vector2(0, -10), Color(0.95, 0.8, 0.55), true)
	FX.flash(Color(0.9, 0.2, 0.15), 0.35, 0.8)
	FX.shake(12.0, 0.7)
	_sprite.visible = false
	_strike_marks.hide()
	_aura.visible = false
	if _rim != null:
		_rim.visible = false
	_dash_gauge.hide()
	_hit_marker.hide()
	_shadow.hide()
	if _backlight != null:
		_backlight.visible = false
	set_process(false)
	died.emit()


func prefers_manual_heart() -> bool:
	return hp < max_hp and max_hp - hp < HEART_HEAL and hp >= max_hp * 0.3


func pickup_experience(value: int) -> float:
	return float(value) * float(Game.difficulty_data()["xp"]) * xp_mult + xp_fraction


func collect(value: int, kind: String = "xp") -> void:
	if dead:
		return
	if kind == "heart":
		heal(HEART_HEAL, true, "heart")
		Audio.play("heal", 1.0, -2.0)
		FX.pickup_fx(global_position, Color(1.0, 0.5, 0.5), 5)
	else:
		# 조각 단위로 반올림하지 않고 난이도와 성장 보너스를 합산해 이월한다.
		var earned := pickup_experience(value)
		var whole := floori(earned + 0.000001)
		xp_fraction = maxf(0.0, earned - whole)
		if whole > 0:
			Game.add_xp(whole)
		Audio.play_pickup(value)
		FX.pickup_fx(global_position + Vector2(0, -8), Color(0.65, 0.9, 1.0), value)


func set_low_hp_state() -> void:
	FX.set_low_hp(hp < max_hp * 0.3)
