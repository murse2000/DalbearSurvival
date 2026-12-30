extends Node2D

## Alien enemy. One script for every species, configured by GameData.ENEMIES.
## Ground units chase; specialists use ranged shots, burrowing, charges,
## teleports, splitting, turret beams and stage-specific boss patterns.

const BLAST_RADIUS := 92.0
const FUSE_TIME := 0.9
const SLAM_RADIUS := 125.0
const PULSE_RADIUS := 215.0
const SLAM_TIME := 1.0
const PULSE_TIME := 0.72
const EMERGE_WARNING := 0.55

var kind := "blob"
var data: Dictionary = {}
var manager: Node
var player
var hp := 10.0
var max_hp := 10.0
var damage := 4.0
var speed := 40.0
var base_speed := 40.0
var xp_value := 1
var radius := 10.0
var height := 26.0
var display_name := ""
var color := Color.WHITE
var status_times := {"fire": 0.0, "frost": 0.0, "shock": 0.0, "void": 0.0}
var burn_dps := 0.0
var burn_weapon := ""
var burn_tick := 0.0
const BURN_INTERVAL := 0.45
const FROST_SLOW := 0.30
var _burn_pending := 0.0
var synergy_cd := 0.0
var vulnerable := 0.0
var elite := false
var boss := false
var miniboss := false
var behavior := "chase"
var boss_style := ""
var mini_style := ""
var chapter_boss := false
var chapter_skill: Dictionary = {}
var chapter_skill_cd := 0.0
var _chapter_orbs := false
var _chapter_beam := false
var _chapter_area := false
var mini_attack_cd := 2.0
var mini_summon_cd := 4.5
var mini_charge_cd := 2.0
var mini_teleport_cd := 3.0
const BLINK_WINDUP := 0.65
const BLINK_GRACE := 0.35
var _blink_target := Vector2.ZERO
var _blink_time := -1.0
var dead := false
var targetable := true
var knockback := Vector2.ZERO
var contact_cd := 0.0
var flash := 0.0
var age := 0.0
var seeded := 0.0
var flying := false
var bob_freq := 7.0
var bob_amp := 0.8
var _near := true

var sprite: Sprite2D
var shadow: Sprite2D
var aura: Sprite2D
var _light: Node2D
var sprite_base_y := 0.0
var visual_scale := 1.0

# specialist attack state
var attack_cd := 1.0
var fuse := -1.0
var exploded := false
var burrowed := false
var burrow_timer := 0.0
var charge_cd := 2.5
var charge_state := 0
var charge_time := 0.0
var charge_dir := Vector2.ZERO
var teleport_cd := 2.0
var beam_cd := 3.0
var beam_charge := -1.0
const BEAM_WINDUP := 0.95
const VOLLEY_WINDUP := 0.65
const SPIT_RANGE := 430.0
var _volley_time := -1.0
var _volley_acid := false
var _volley_shots := 0
var _volley_origin := Vector2.ZERO
var _volley_angle := 0.0
var _volley_warning_pending := false
var _spit_queued := false
const SPECIAL_WINDUP := 0.8
var _special_time := -1.0
var _special_paths := PackedVector2Array()
var _special_power := 0.0
var _special_attack := ""
var beam_line: Line2D
var beam_line2: Line2D
var beam_end := Vector2.ZERO
var beam_style := ""

# boss state
var boss_orb_cd := 2.5
const BOSS_RECOVERY := 0.25
var _boss_recovery := 0.0
var boss_summon_cd := 7.0
const SUMMON_WINDUP := 0.6
var _summon_left := 0.0
var _summons: Array[Dictionary] = []
var boss_beam_cd := 6.0
var slam_cd := 4.5
var slam_charge := -1.0
var slam_pos := Vector2.ZERO
var _pulse_warning := false
var _warning_visible := false
var _warning_layer: Node2D
const SPIRAL_SHOTS := 24
const SPIRAL_SPEED := 165.0
const SPIRAL_INTERVAL := 0.06
const SPIRAL_STEP := 0.43
const SPIRAL_WINDUP := 0.75
const SPIRAL_OFFSET := Vector2(0, -10)
var _spiral_warning := false
var spiral_cd := 5.0
var spiral_left := 0
var spiral_timer := 0.0
var spiral_angle := 0.0
var enraged := false
var _resume_warnings := false
var _remaining_dash := -1.0
var _charge_distance := -1.0

# 저장 파일에서 복원할 수 있는 수치만 지정한다.
const ENCOUNTER_TIMERS := [
	"age", "seeded", "contact_cd", "attack_cd", "chapter_skill_cd",
	"boss_orb_cd", "boss_summon_cd", "boss_beam_cd", "slam_cd", "_boss_recovery",
	"spiral_cd", "spiral_timer", "spiral_angle", "mini_attack_cd",
	"mini_summon_cd", "mini_charge_cd", "mini_teleport_cd",
	"burn_dps", "burn_tick", "synergy_cd", "vulnerable",
]
const MOB_TIMERS := [
	"age", "seeded", "contact_cd", "attack_cd", "charge_cd", "teleport_cd",
	"beam_cd", "burrow_timer", "fuse", "burn_dps", "burn_tick", "synergy_cd", "vulnerable",
]


func _play_warning(cue: String, offset_x: float) -> void:
	Audio.play_cue(cue, offset_x, boss or miniboss)


func _attack_sound(sound: String, origin: Vector2, pitch: float, db: float) -> void:
	Audio.play_enemy_attack(sound, origin.x - player.global_position.x, pitch, db, boss or miniboss)


func _ready() -> void:
	seeded = randf() * 10.0
	z_as_relative = true


func setup(kind_id: String, manager_ref: Node, is_elite: bool = false, restoring: bool = false) -> void:
	kind = kind_id
	manager = manager_ref
	player = manager_ref.player
	data = GameData.enemy_data(kind)
	boss = bool(data.get("boss", false))
	miniboss = bool(data.get("mini_boss", false))
	boss_style = String(data.get("style", ""))
	mini_style = String(data.get("mini_style", ""))
	behavior = String(data.get("behavior", "chase"))
	flying = bool(data.get("flying", false))
	if flying or kind in ["drone", "jelly", "sentinel", "moth", "sporeling"]:
		bob_freq = 4.0
		bob_amp = 3.0
	elite = is_elite and not miniboss
	display_name = String(data["name"])
	color = data["color"]
	var diff := GameData.difficulty(Game.difficulty_id)
	var chapter_data := GameData.chapter_boss_for_stage(Game.stage_id) if boss else {}
	if boss or miniboss:
		var stats := GameData.boss_stats(data, Game.stage_id, Game.difficulty_id)
		max_hp = stats["hp"]
		damage = stats["damage"]
		speed = float(data["speed"]) * float(diff["speed"])
		xp_value = GameData.boss_drop_xp(data, not chapter_data.is_empty())
		radius = float(data["radius"])
		height = float(data["height"])
		visual_scale = float(data.get("scale", 1.0))
	else:
		max_hp = GameData.mob_health(data, Game.stage_id, Game.time, Game.difficulty_id, elite)
		damage = GameData.mob_damage(data, Game.stage_id, Game.time, Game.difficulty_id)
		speed = float(data["speed"]) * float(diff["speed"])
		xp_value = int(data["xp"])
		radius = float(data["radius"])
		height = float(data["height"])
		visual_scale = float(data.get("scale", 1.0))
		if elite:
			damage *= GameData.elite_damage_mult(Game.time)
			xp_value *= 3
			radius *= 1.18
			height *= 1.22
			visual_scale *= 1.28
			display_name += " · 정예"
		if kind == "blobling":
			visual_scale = 0.68
	max_hp *= Game.run_hp_mult
	damage *= Game.run_damage_mult
	speed *= Game.run_speed_mult
	if boss and not chapter_data.is_empty():
		chapter_boss = true
		chapter_skill = (chapter_data.get("skill", {}) as Dictionary).duplicate(true)
		speed *= 1.06
		radius *= 1.12
		height *= 1.10
		visual_scale *= 1.14
		display_name = String(chapter_data.get("name", display_name))
		var skill_color: Color = chapter_skill.get("color", color)
		color = skill_color.lerp(color, 0.42)
		chapter_skill_cd = 5.5
	if Game.is_endless():
		var overtime := maxf(0.0, Game.time - 240.0)
		if boss:
			var scale_factors := Game.endless_boss_scale(Game.endless_boss_wave)
			max_hp *= float(scale_factors["hp"])
			damage *= float(scale_factors["damage"])
		else:
			max_hp *= pow(1.025, overtime / 10.0)
			damage *= pow(1.015, overtime / 10.0)
	base_speed = speed
	hp = max_hp
	attack_cd = randf_range(1.0, 2.0)
	teleport_cd = randf_range(1.2, 2.4)
	charge_cd = randf_range(1.8, 3.0)
	beam_cd = randf_range(2.4, 3.8)
	slam_cd = randf_range(4.0, 5.5)
	spiral_cd = randf_range(4.0, 6.0)
	_build_visuals(restoring)
	if behavior == "burrower":
		burrowed = true
		burrow_timer = 1.4
		targetable = false
		if sprite != null:
			sprite.visible = false
		if shadow != null:
			shadow.visible = false
	if boss:
		Game.boss = self
	elif miniboss:
		Game.miniboss = self


func _build_visuals(restoring: bool) -> void:
	var big_shadow := boss or elite or miniboss
	# Mobile skips plain-enemy contact shadows (one extra draw call each) but
	# keeps them for elites and bosses where they read as scale cues.
	if big_shadow or not OS.has_feature("mobile"):
		shadow = Sprite2D.new()
		shadow.texture = load("res://assets/art/char/shadow_big.png" if big_shadow else "res://assets/art/char/shadow.png")
		shadow.modulate = Color(1, 1, 1, 0.45 if boss or miniboss else 0.55)
		shadow.scale = Vector2(1.4, 1.1) if boss else Vector2(1.35 if (elite or miniboss) else 1.0, 0.9)
		add_child(shadow)

	if boss or elite or miniboss:
		aura = Sprite2D.new()
		aura.texture = load("res://assets/art/char/boss_aura.png")
		aura.modulate = Color(data["color"].r, data["color"].g, data["color"].b, 0.28)
		aura.scale = Vector2.ONE * ((1.15 if boss_style == "queen" else 1.0) if boss else (0.68 if miniboss else 0.45))
		var am := CanvasItemMaterial.new()
		am.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		aura.material = am
		add_child(aura)
		aura.position.y = 0.0 if boss else -height * 0.35

	sprite = Sprite2D.new()
	sprite.texture = GameData.enemy_texture(kind)
	sprite.texture_filter = GameData.enemy_filter(sprite.texture)
	var from_sheet := sprite.texture is AtlasTexture
	var target_scale := Vector2.ONE * visual_scale
	if from_sheet:
		target_scale *= height * 1.26 / sprite.texture.get_height()
	if boss:
		sprite.position.y = 0.0
		sprite_base_y = 0.0
		shadow.position.y = height * 0.42
		shadow.scale = Vector2(1.7, 1.2)
	else:
		sprite.position.y = -height * 0.5
		sprite_base_y = sprite.position.y
	add_child(sprite)
	sprite.z_index = 1
	LightRig.make_receiver(sprite, 0.32 if from_sheet else 0.0)
	if boss:
		_light = LightRig.add_point_light(self, color, 245.0, 1.3, false,
			Vector2(0, -height * visual_scale * 0.4))
	elif miniboss:
		_light = LightRig.add_point_light(self, color, 175.0, 0.95, false,
			Vector2(0, -height * visual_scale * 0.4))
	elif elite:
		# Point lights are the single most expensive canvas item on the GL
		# compatibility (Android) renderer. Bosses and mid-bosses keep theirs.
		if not OS.has_feature("mobile"):
			_light = LightRig.add_point_light(self, color, 92.0, 0.62, false,
				Vector2(0, -height * visual_scale * 0.4))
	if elite:
		sprite.modulate = Color(1.08, 1.05, 1.18)
	var motion := Settings.animation_scale_value()
	if restoring or motion == 0.0:
		sprite.scale = target_scale
		return
	# 등장 순간에도 실제 충돌 크기와 실루엣이 크게 어긋나지 않게 한다.
	sprite.scale = target_scale * (1.0 - 0.35 * motion)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", target_scale, 0.28 * motion).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func encounter_snapshot() -> Dictionary:
	var state := {
		"kind": kind, "position": global_position,
		"hp_ratio": clampf(hp / max_hp, 0.0, 1.0),
		"max_hp": max_hp, "damage": damage, "base_speed": base_speed,
	}
	if boss or miniboss:
		state["enraged"] = enraged
		state["spiral_left"] = spiral_left
		if not _summons.is_empty():
			state["summons"] = _summons.duplicate(true)
			state["summon_left"] = _summon_left
	else:
		state["elite"] = elite
		state["burrowed"] = burrowed
	if charge_state > 0:
		# 재예고 중 다시 저장해도 이미 이동한 거리를 되살리지 않는다.
		state["charge_state"] = 2 if _remaining_dash >= 0.0 else charge_state
		state["charge_dir"] = charge_dir
		state["charge_distance"] = _charge_distance
		state["charge_time"] = _remaining_dash if _remaining_dash >= 0.0 else charge_time
	if _blink_time >= 0.0:
		state["blink_target"] = _blink_target
	if not knockback.is_zero_approx():
		state["knockback"] = knockback
	if status_times.values().max() > 0.0:
		state["status_times"] = status_times.duplicate()
		state["burn_weapon"] = burn_weapon
		state["burn_pending"] = _burn_pending
	var timers := ENCOUNTER_TIMERS if boss or miniboss else MOB_TIMERS
	for key in timers:
		state[key] = get(key)
	if beam_charge >= 0.0:
		state["beam_style"] = beam_style
		state["beam_end"] = beam_end
		if _chapter_beam:
			state["chapter_beam"] = true
	if _volley_time >= 0.0 or _volley_warning_pending:
		state["volley_origin"] = _volley_origin
		state["volley_angle"] = _volley_angle
		state["volley_acid"] = _volley_acid
		state["volley_shots"] = _volley_count()
	if not _special_paths.is_empty():
		state["special_paths"] = _special_paths.duplicate()
		state["special_power"] = _special_power
		state["special_attack"] = _special_attack
		if _chapter_orbs:
			state["chapter_orbs"] = true
	if slam_charge >= 0.0:
		state["slam_pos"] = slam_pos
		state["pulse"] = _pulse_warning
		if _chapter_area:
			state["chapter_area"] = true
	return state


func restore_encounter(hp_ratio: float, state: Dictionary) -> void:
	# 생성 시점의 난이도를 유지해 경과 시간에 따른 능력치 재적용을 막는다.
	for key in ["max_hp", "damage", "base_speed"]:
		var stat = state.get(key)
		if stat is float and is_finite(stat) and stat > 0.0:
			set(key, stat)
	var push = state.get("knockback")
	if push is Vector2 and push.is_finite():
		knockback = push
	if behavior == "burrower":
		burrowed = bool(state.get("burrowed", burrowed))
		targetable = not burrowed
		sprite.visible = targetable
		if shadow != null:
			shadow.visible = targetable
	hp = max_hp * clampf(hp_ratio, 0.0, 1.0) if is_finite(hp_ratio) and hp_ratio > 0.0 else max_hp
	enraged = boss and (bool(state.get("enraged", false)) or hp < max_hp * GameData.BOSS_ENRAGE_RATIO)
	var timers := ENCOUNTER_TIMERS if boss or miniboss else MOB_TIMERS
	for key in timers:
		var value = state.get(key)
		if (value is float or value is int) and is_finite(float(value)):
			set(key, float(value))
	_boss_recovery = clampf(_boss_recovery, 0.0, BOSS_RECOVERY)
	spiral_left = clampi(int(state.get("spiral_left", 0)), 0, SPIRAL_SHOTS)
	if boss and boss_style == "ship" and spiral_left > 0:
		_spiral_warning = true
		spiral_timer = SPIRAL_WINDUP
	_resume_warnings = true
	if behavior == "bomber" and fuse >= 0.0:
		fuse = FUSE_TIME
	if burrowed and burrow_timer <= EMERGE_WARNING:
		burrow_timer = EMERGE_WARNING
	var effects = state.get("status_times", {})
	if effects is Dictionary:
		for key in status_times:
			status_times[key] = maxf(0.0, float(effects.get(key, 0.0)))
	# 복귀 직후 첫 이동 전에도 돌진 예고선이 저장된 기본 속도와 냉기를 반영한다.
	speed = base_speed * (1.0 - FROST_SLOW if float(status_times["frost"]) > 0.0 else 1.0)
	burn_weapon = String(state.get("burn_weapon", ""))
	var pending = state.get("burn_pending", 0.0)
	burn_tick = clampf(burn_tick, 0.0, BURN_INTERVAL)
	if pending is float and is_finite(pending) and float(status_times["fire"]) > 0.0:
		_burn_pending = maxf(0.0, pending)
	var aim = state.get("beam_end")
	if aim is Vector2 and aim.is_finite():
		beam_end = aim
		beam_style = String(state.get("beam_style", "ship"))
		beam_charge = BEAM_WINDUP
		_chapter_beam = chapter_boss and state.get("chapter_beam", false) == true
	var center = state.get("slam_pos")
	if (boss or (miniboss and mini_style in ["slam", "captain", "genesis"])) and center is Vector2 and center.is_finite():
		slam_pos = center
		_pulse_warning = mini_style == "captain" if miniboss else bool(state.get("pulse", false))
		slam_charge = PULSE_TIME if _pulse_warning else SLAM_TIME
		_chapter_area = chapter_boss and state.get("chapter_area", false) == true
	if boss or miniboss:
		_restore_special(state)
		_restore_summons(state)
	var origin = state.get("volley_origin")
	var angle = state.get("volley_angle")
	if (boss or miniboss or behavior == "spitter") and origin is Vector2 and origin.is_finite() and (angle is float or angle is int) and is_finite(angle):
		_volley_origin = origin
		_volley_angle = angle
		_volley_acid = bool(state.get("volley_acid", false))
		# 구버전의 예고는 원래 간격을 유지한다.
		var shots = state.get("volley_shots")
		if boss and shots is int and shots in [5, 7, 8, 10, 12, 14, 18]:
			_volley_shots = shots
		_volley_warning_pending = true
		if boss or miniboss:
			_volley_time = VOLLEY_WINDUP
		else:
			_spit_queued = true
			manager.queue_spit(self)
	var landing = state.get("blink_target")
	if (miniboss or behavior == "phase") and landing is Vector2 and landing.is_finite():
		_blink_target = landing
		_blink_time = BLINK_WINDUP
	var direction = state.get("charge_dir")
	if (behavior == "brute" or mini_style == "charger") and direction is Vector2 and direction.is_finite():
		charge_dir = direction.normalized()
		charge_state = clampi(int(state.get("charge_state", 0)), 0, 2)
		if charge_state == 2:
			_remaining_dash = clampf(float(state.get("charge_time", 0.0)), 0.0, _charge_duration())
			charge_state = 1
		if charge_state == 1:
			charge_time = _charge_windup()
			_charge_distance = float(state.get("charge_distance", -1.0))


func prepare_restored_warnings() -> void:
	# 엄폐물과 효과 레이어가 모두 복원된 뒤 정지 화면에서도 실제 경로를 표시한다.
	if charge_state == 1:
		var clearance := _charge_clearance()
		_charge_distance = clearance if _charge_distance < 0.0 else minf(_charge_distance, clearance)
	if beam_charge >= 0.0:
		_build_beam_lines()
	_refresh_warning_layer()


func replay_attack_warnings() -> void:
	# 이어하기 직후에는 첫 전투 프레임에서 예고를 준비하므로 중복 재생하지 않는다.
	if dead or _resume_warnings:
		return
	var offset := global_position.x - float(player.global_position.x)
	if beam_charge >= 0.0:
		_play_beam_warning()
	if slam_charge >= 0.0:
		_play_warning("심장 파동" if _pulse_warning else "내려찍기", slam_pos.x - player.global_position.x)
	if _blink_time >= 0.0:
		_play_warning("순간 이동", _blink_target.x - player.global_position.x)
	if _volley_time >= 0.0 and not _volley_warning_pending:
		_warn_volley()
	if not _special_paths.is_empty() and _special_time >= 0.0:
		_play_special_warning()
	if spiral_left > 0:
		_play_warning("나선 탄막", offset)
	_play_movement_warnings(offset)


func _play_movement_warnings(offset: float) -> void:
	if not _summons.is_empty():
		_play_warning("적 소환", offset)
	if charge_state == 1:
		_play_warning("돌진", offset)
	elif behavior == "bomber" and fuse >= 0.0:
		Audio.play_cue("자폭", offset)
	elif burrowed and burrow_timer <= EMERGE_WARNING:
		_play_warning("지중 출현", offset)


func _process(delta: float) -> void:
	if dead or not Game.running or not is_instance_valid(player):
		return
	# 복원한 예고음은 메뉴를 닫은 첫 전투 프레임에 한 번만 재생한다.
	var restored := _resume_warnings
	if restored:
		_resume_warnings = false
		replay_attack_warnings()
	age += delta
	var contact_delay := contact_cd
	contact_cd = maxf(0.0, contact_cd - delta)
	flash = maxf(0.0, flash - delta)
	_update_statuses(delta)
	if dead:
		return
	if boss or miniboss:
		# 예고가 끝나는 프레임에도 다음 독립 공격이 바로 시작되지 않게 한다.
		_boss_recovery = BOSS_RECOVERY if _boss_busy() else maxf(0.0, _boss_recovery - delta)
	if not _summons.is_empty():
		_summon_left -= delta
		if _summon_left <= 0.0:
			_release_summons()
	var player_pos: Vector2 = player.global_position
	var to: Vector2 = player_pos - global_position
	var dist := to.length()
	var dir := to / maxf(0.001, dist)
	# Full simulation (separation, obstacle push-out, attacks, bobbing) only for
	# enemies near the player. The camera shows roughly 640x360 world units at
	# zoom 2, so anything beyond 560 is off-screen; distant units just chase.
	_near = dist < 560.0
	knockback = knockback.lerp(Vector2.ZERO, 1.0 - exp(-delta * 7.5))
	if not _near and not boss and not miniboss and not _warning_visible and _blink_time < 0.0 and _volley_time < 0.0 and beam_charge < 0.0 and charge_state == 0:
		# 전장을 이탈한 적은 처치 보상 없이 출현 한도와 공간 검색에서 제외한다.
		if dist > GameData.ARENA_HALF:
			dead = true
			manager.on_enemy_died(self)
			queue_free()
			return
		global_position += (dir * speed + knockback) * delta
		_clamp_arena()
		return

	if not restored and not _special_paths.is_empty():
		_special_time -= delta
		if _special_time <= 0.0:
			_fire_special()
	if _volley_warning_pending and not _spit_queued:
		_volley_warning_pending = false
		_warn_volley()
	elif _volley_time >= 0.0:
		_volley_time -= delta
		if _volley_time <= 0.0:
			_volley_time = -1.0
			_fire_volley()
	var was_charging := charge_state == 2
	var was_burrowed := burrowed
	var previous_pos := global_position
	if _blink_time >= 0.0:
		if not restored:
			_blink_time -= delta
			if _blink_time <= 0.0:
				_finish_blink()
	elif boss:
		_boss_move(delta, dir, dist)
		_boss_attacks(delta)
	elif miniboss:
		_miniboss_behavior(delta, dir, dist)
	else:
		match behavior:
			"spitter":
				_spitter_behavior(delta, dir, dist)
			"bomber":
				_bomber_behavior(delta, dir, dist)
			"burrower":
				_burrower_behavior(delta, dir)
			"brute":
				_brute_behavior(delta, dir, dist)
			"sentinel":
				_sentinel_behavior(delta, dir, dist)
			"phase":
				_phase_behavior(delta, dir, dist)
			_:
				_default_move(delta, dir)

	if not boss and not miniboss and _near and not was_charging:
		global_position = manager.resolve_obstacles(global_position, radius)
	if charge_state == 1:
		if _charge_distance < 0.0:
			_charge_distance = _charge_clearance()
		_charge_distance = minf(_charge_distance, _charge_speed() * _charge_duration())

	_refresh_warning_layer()

	# 이동과 공격 시각은 유지하고 장식 동작에만 설정을 적용한다.
	var motion := Settings.animation_scale_value()
	if boss or miniboss:
		sprite.position.y = sprite_base_y + sin(age * 1.5) * (9.0 if boss else 6.0) * motion
		if boss_style != "queen":
			sprite.rotation = sin(age * 0.6) * 0.12 * motion
		if aura != null:
			aura.scale = Vector2.ONE * ((1.15 if boss_style == "queen" else 1.0) if boss
				else 0.68) * (1.0 + sin(age * 2.2) * 0.04 * motion)
			aura.modulate.a = 0.22 + sin(age * 3.0) * 0.05 * motion
	elif _near:
		sprite.position.y = sprite_base_y + sin(age * bob_freq + seeded) * bob_amp * motion

	var tint := Color.WHITE
	if enraged:
		tint = Color(1.25, 0.75, 0.75) if boss_style == "ship" else Color(0.8, 1.3, 0.8)
	elif miniboss:
		tint = Color(1.08, 1.04, 1.14)
	elif elite:
		tint = Color(1.08, 1.05, 1.18)
	for status_key in ["fire", "frost", "shock", "void"]:
		if float(status_times.get(status_key, 0.0)) > 0.0:
			tint = tint.lerp(GameData.status_color(status_key), 0.42)
	if _near or boss or miniboss:
		var flash_mod := Color(2.6, 2.6, 2.6) if flash > 0.0 else tint
		if sprite.modulate != flash_mod:
			sprite.modulate = flash_mod

	var can_touch := not burrowed and _contact_ready(0.0)
	var charge_hit := can_touch and was_charging and _charge_hit_player(previous_pos, delta, contact_delay)
	# 이동이 끝나면 다음 공격 예고에는 프레임 평균 대신 현재 속도를 사용한다.
	if float(status_times["frost"]) <= 0.0:
		speed = base_speed
	if not can_touch:
		return
	if charge_hit or _touches_player(player_pos):
		var dmg := damage * (GameData.CHARGE_DAMAGE if charge_hit else 1.0)
		# 돌진이 달곰을 지나친 프레임에도 처음 들어온 방향을 표시한다.
		var source_dir := -charge_dir if charge_hit else global_position - player_pos
		var attack := "돌진" if charge_hit else ("지중 출현" if was_burrowed else "접촉")
		player.take_damage(dmg, display_name, attack, source_dir)
		contact_cd = 0.85
		knockback += -dir * 60.0


func _refresh_warning_layer() -> void:
	var warning_now := not _summons.is_empty() or beam_charge >= 0.0 or _blink_time >= 0.0 or _spiral_warning or not _special_paths.is_empty() or _volley_time >= 0.0 or fuse >= 0.0 or slam_charge >= 0.0 or charge_state != 0 or (burrowed and burrow_timer <= EMERGE_WARNING)
	if warning_now and _warning_layer == null:
		# 예고가 있는 적만 피해 숫자 위에 경고선을 그린다.
		_warning_layer = Node2D.new()
		_warning_layer.z_as_relative = false
		_warning_layer.z_index = 18
		_warning_layer.draw.connect(_draw_warning)
		add_child(_warning_layer)
	_warning_visible = warning_now
	if _warning_layer != null:
		_warning_layer.visible = warning_now
		if warning_now:
			_warning_layer.queue_redraw()


func _draw_warning() -> void:
	if not _warning_visible or dead:
		return
	var contrast := Settings.high_contrast_enabled()
	var edge := Color.WHITE if contrast else Color(1.0, 0.48, 0.26)
	var ink := Color(0.19, 0.05, 0.14, 0.95)
	for entry in _summons:
		var reach := _summon_reach(entry.body)
		var point: Vector2 = entry.point
		var blocked := _summon_blocked(point, entry.body)
		_draw_summon_mark(to_local(point), reach, blocked, contrast, ink)
	if beam_charge >= 0.0 and is_instance_valid(beam_line):
		_draw_beam_warning(edge, ink)
	if not _special_paths.is_empty():
		_draw_special_warning(contrast, ink)
	if _spiral_warning:
		_draw_spiral_warning(edge, ink)
	if _blink_time >= 0.0:
		var landing := to_local(_blink_target)
		var reach := _contact_reach()
		var tint := Color.WHITE if contrast else Color(0.85, 0.65, 1.0)
		_draw_countdown(landing, reach, _blink_time / BLINK_WINDUP, tint, ink)
		for i in 4:
			var axis := Vector2.from_angle(i * PI * 0.5)
			_warning_layer.draw_line(landing + axis * (reach + 8.0), landing + axis * (reach - 6.0), tint, 3.0)
	if _volley_time >= 0.0:
		var center := to_local(_volley_origin)
		var progress := clampf(1.0 - _volley_time / VOLLEY_WINDUP, 0.0, 1.0)
		var tint := Color.WHITE if contrast else _volley_color()
		var reach := 155.0 if _volley_acid else 104.0
		if behavior == "spitter":
			reach = clampf(_volley_origin.distance_to(player.global_position) + 16.0, 100.0, SPIT_RANGE + 16.0)
		elif boss and not _volley_acid:
			reach = clampf(_volley_origin.distance_to(player.global_position) + 16.0, 150.0, 240.0)
			_draw_volley_gap(reach, ink, contrast)
		for i in _volley_count():
			var ray := _volley_direction(i)
			var tip := _orb_warning_tip(_volley_origin, ray * reach, tint, ink)
			if center.distance_squared_to(tip) <= 14.0 * 14.0:
				continue
			var start := center + ray * 14.0
			_warning_layer.draw_line(start, tip, ink, 4.0)
			_warning_layer.draw_line(start, tip, Color(tint, 0.55), 2.0)
			_warning_layer.draw_line(start, start.lerp(tip, progress), tint, 3.0)
		_warning_layer.draw_circle(center, 12.0, ink)
		_warning_layer.draw_circle(center, 3.0 + 8.0 * progress, tint)
	if charge_state != 0:
		var tip := _charge_path()
		var side := charge_dir.orthogonal() * _contact_reach()
		_warning_layer.draw_line(Vector2.ZERO, tip, Color(1.0, 0.17, 0.16, 0.20), side.length() * 2.0)
		for offset in [side, -side]:
			_warning_layer.draw_line(offset, tip + offset, ink, 4.0)
			_warning_layer.draw_line(offset, tip + offset, edge, 2.0)
		var head := tip * (1.0 - charge_time / _charge_windup()) if charge_state == 1 else tip
		var angle := charge_dir.angle()
		_warning_layer.draw_arc(Vector2.ZERO, side.length(), angle + PI * 0.5, angle + PI * 1.5, 24, ink, 4.0)
		_warning_layer.draw_arc(Vector2.ZERO, side.length(), angle + PI * 0.5, angle + PI * 1.5, 24, edge, 2.0)
		_warning_layer.draw_arc(tip, side.length(), angle - PI * 0.5, angle + PI * 0.5, 24, ink, 4.0)
		_warning_layer.draw_arc(tip, side.length(), angle - PI * 0.5, angle + PI * 0.5, 24, edge, 2.0)
		for sign_value in [-1.0, 1.0]:
			_warning_layer.draw_line(head, head - charge_dir * 10.0 + side.normalized() * 8.0 * sign_value, edge, 3.0)
	if fuse >= 0.0:
		_draw_area_warning(global_position, BLAST_RADIUS, fuse / FUSE_TIME, edge, ink)
	if slam_charge >= 0.0:
		var span := PULSE_TIME if _pulse_warning else SLAM_TIME
		_draw_area_warning(slam_pos, PULSE_RADIUS if _pulse_warning else SLAM_RADIUS, slam_charge / span, edge, ink)
	if burrowed:
		_draw_countdown(Vector2.ZERO, _contact_reach(), burrow_timer / EMERGE_WARNING, edge, ink)


func _draw_summon_mark(center: Vector2, reach: float, blocked: bool, contrast: bool, ink: Color) -> void:
	var tint := Color("75ffca") if blocked else Color("e5adff")
	if contrast:
		tint = Color.WHITE
	var progress := clampf(1.0 - _summon_left / SUMMON_WINDUP, 0.0, 1.0)
	# 네 조각으로 차오르는 소환진과 차단 표시를 색상 없이도 구별한다.
	for i in 4:
		var angle := i * PI * 0.5 + 0.08
		_warning_layer.draw_arc(center, reach, angle, angle + 1.41, 12, ink, 6.0)
		_warning_layer.draw_arc(center, reach, angle, angle + 1.41, 12, tint, 1.5)
		if progress > 0.0:
			_warning_layer.draw_arc(center, reach, angle, angle + 1.41 * progress, 12, tint, 4.0)
	_warning_layer.draw_circle(center, 10.0, ink)
	var axis := Vector2(5, 5) if blocked else Vector2(7, 0)
	_warning_layer.draw_line(center - axis, center + axis, tint, 3.0)
	axis = axis.orthogonal()
	_warning_layer.draw_line(center - axis, center + axis, tint, 3.0)


func _draw_volley_gap(reach: float, ink: Color, contrast: bool) -> void:
	# 이 탄막의 두 궤적 사이에서 달곰의 충돌 반경까지 확보되는 틈만 표시한다.
	var spacing := TAU / _volley_count()
	var clearance: float = ORB_SCRIPT.ORB_RADIUS + player.radius + GameData.PLAYER_PROJECTILE_PADDING
	var distance := maxf(reach - 16.0, (clearance + 6.0) / sin(spacing * 0.5))
	var bearing := _volley_origin.angle_to_point(player.global_position + GameData.PLAYER_PROJECTILE_TARGET)
	var sector := floorf((bearing - _volley_angle) / spacing)
	var angle := _volley_angle + (sector + 0.5) * spacing
	var center := to_local(_volley_origin)
	var half_gap := spacing * 0.5 - asin((clearance + 2.0) / distance)
	var target := _volley_origin + Vector2.from_angle(angle) * distance - GameData.PLAYER_PROJECTILE_TARGET
	if maxf(absf(target.x), absf(target.y)) > GameData.PLAYER_LIMIT:
		return
	if is_finite(ORB_SCRIPT.cover_fraction(
			player.global_position, target - player.global_position, manager, player.radius, true)):
		return
	_warning_layer.draw_arc(center, distance, angle - half_gap, angle + half_gap, 8, ink, 6.0)
	_warning_layer.draw_arc(center, distance, angle - half_gap, angle + half_gap, 8,
			Color.WHITE if contrast else Color("83ffcb"), 3.0)


func _draw_beam_warning(edge: Color, ink: Color) -> void:
	# 광선 양 끝의 둥근 판정까지 달곰 중심이 벗어나야 하는 경계를 그린다.
	var start := to_local(beam_line.get_point_position(0))
	var tip := to_local(beam_end)
	var direction := start.direction_to(tip)
	var reach := _beam_hit_radius(beam_line.width)
	var side := direction.orthogonal() * reach
	var angle := direction.angle() - PI * 0.5
	for color in [ink, edge]:
		var thickness := 4.0 if color == ink else 2.0
		_warning_layer.draw_line(start + side, tip + side, color, thickness)
		_warning_layer.draw_line(start - side, tip - side, color, thickness)
		_warning_layer.draw_arc(tip, reach, angle, angle + PI, 24, color, thickness)
		_warning_layer.draw_arc(start, reach, angle + PI, angle + TAU, 24, color, thickness)
	var progress := clampf(1.0 - beam_charge / BEAM_WINDUP, 0.0, 1.0)
	if progress > 0.0:
		var begin := -PI * 0.5
		_warning_layer.draw_arc(tip, reach - 5.0, begin, begin + TAU * progress, 48, ink, 5.0)
		_warning_layer.draw_arc(tip, reach - 5.0, begin, begin + TAU * progress, 48, Color(1.0, 0.91, 0.52), 3.0)


func area_threat_time() -> float:
	var seconds := fuse if fuse >= 0.0 else slam_charge
	if seconds < 0.0 or seconds < player.invuln:
		return INF
	var center := global_position if fuse >= 0.0 else slam_pos
	var blast := BLAST_RADIUS if fuse >= 0.0 else (PULSE_RADIUS if _pulse_warning else SLAM_RADIUS)
	return seconds if manager.player_in_damage_area(center, blast) else INF


func area_threat_name() -> String:
	if _chapter_area:
		return String(chapter_skill["name"])
	return "자폭" if fuse >= 0.0 else ("심장 파동" if _pulse_warning else "내려찍기")


func _escape_distance(direction: Vector2, zones: Array[Vector3], limit: float) -> float:
	# 후보 지점이 다른 폭발 안이면 같은 직선에서 그 폭발의 바깥까지 연장한다.
	var distance := 0.0
	for step in zones.size() + 1:
		var previous := distance
		for zone in zones:
			var center := Vector2(zone.x, zone.y)
			if center.distance_squared_to(direction * distance) > zone.z * zone.z:
				continue
			var side := center.cross(direction)
			distance = center.dot(direction) + sqrt(maxf(0.0, zone.z * zone.z - side * side)) + 6.0
			if distance >= limit:
				return INF
		if distance == previous:
			break
	return distance


class AttackLane:
	var start: Vector2
	var end: Vector2
	var reach: float

	func _init(a: Vector2, b: Vector2, radius: float) -> void:
		start = a
		end = b
		reach = radius


func _draw_area_warning(origin: Vector2, blast: float, remaining: float, edge: Color, ink: Color) -> void:
	var reach: float = manager.area_hit_radius(blast)
	_draw_countdown(to_local(origin), reach, remaining, edge, ink)
	var seconds := area_threat_time()
	if not is_finite(seconds):
		return
	var feet: Vector2 = player.global_position
	var target := feet + GameData.PLAYER_PROJECTILE_TARGET
	var zones: Array[Vector3] = [Vector3(origin.x - target.x, origin.y - target.y, reach)]
	var lanes: Array[AttackLane] = []
	if beam_charge >= player.invuln and is_instance_valid(beam_line):
		lanes.append(AttackLane.new(beam_line.get_point_position(0), beam_end, _beam_hit_radius(beam_line.width)))
	for other in manager.enemies:
		if other == self or not is_instance_valid(other) or other.dead:
			continue
		if other.beam_charge >= player.invuln and is_instance_valid(other.beam_line):
			lanes.append(AttackLane.new(other.beam_line.get_point_position(0), other.beam_end, _beam_hit_radius(other.beam_line.width)))
		if other.charge_state != 0:
			# 돌진은 발 위치로 판정하며 무적이나 접촉 대기 중에 지나갈 구간은 제외한다.
			var delay: float = other.charge_time if other.charge_state == 1 else 0.0
			var guard := maxf(0.0, maxf(player.invuln, other.contact_cd) - delay)
			var travel: Vector2 = other._charge_path()
			var skip: float = guard * other._charge_speed()
			if skip < travel.length():
				var a: Vector2 = other.global_position + other.charge_dir * skip
				var b: Vector2 = other.global_position + travel
				# 회피 후보는 몸 중심 좌표이므로 발 기준 돌진 경로도 같은 만큼 옮긴다.
				lanes.append(AttackLane.new(a + GameData.PLAYER_PROJECTILE_TARGET, b + GameData.PLAYER_PROJECTILE_TARGET, other._contact_reach()))
		var left: float = other.fuse if other.fuse >= 0.0 else other.slam_charge
		if left < 0.0 or left < player.invuln:
			continue
		var point: Vector2 = other.global_position if other.fuse >= 0.0 else other.slam_pos
		var other_blast := BLAST_RADIUS if other.fuse >= 0.0 else (PULSE_RADIUS if other._pulse_warning else SLAM_RADIUS)
		var bound: float = manager.area_hit_radius(other_blast)
		# 겹친 예고는 먼저 터지는 공격 하나만 방향을 표시한다.
		if point.distance_squared_to(target) <= bound * bound:
			if left < seconds or (left == seconds and other.get_instance_id() < get_instance_id()):
				return
		zones.append(Vector3(point.x - target.x, point.y - target.y, bound))
	var outward := origin.direction_to(target)
	if outward.is_zero_approx():
		outward = Vector2.UP
	# 피격 중심에서 벗어날 거리를 구하고, 실제 발 위치로 장애물을 확인한다.
	var shortest := INF
	var escape := Vector2.ZERO
	for turn in [0, 1, -1, 2, -2, 3, -3, 4]:
		var direction := outward.rotated(float(turn) * PI * 0.25)
		var distance := _escape_distance(direction, zones, shortest)
		if not is_finite(distance):
			continue
		var path := direction * distance
		var destination := feet + path
		if maxf(absf(destination.x), absf(destination.y)) > GameData.PLAYER_LIMIT:
			continue
		if ORB_SCRIPT.cover_fraction(feet, path, manager, player.radius, true) <= 1.0:
			continue
		var unsafe := false
		for lane in lanes:
			if _crosses_attack(target, target + path, lane.start, lane.end, lane.reach):
				unsafe = true
				break
		if unsafe:
			continue
		shortest = distance
		escape = direction
		if zones.size() == 1:
			break
	if escape.is_zero_approx():
		return
	var tip := to_local(target + escape * 36.0)
	var tail := tip - escape * 9.0
	var wing := escape.orthogonal() * 6.0
	var arrow := PackedVector2Array([tail + wing, tip, tail - wing])
	_warning_layer.draw_polyline(arrow, ink, 6.0)
	_warning_layer.draw_polyline(arrow, edge, 3.0)


func _crosses_attack(start: Vector2, destination: Vector2, a: Vector2, b: Vector2, reach: float) -> bool:
	# 이미 위험 구간 안에 있다면 밖으로 빠져나가는 경로는 허용한다.
	if destination.distance_to(Geometry2D.get_closest_point_to_segment(destination, a, b)) < reach:
		return true
	if start.distance_to(Geometry2D.get_closest_point_to_segment(start, a, b)) < reach:
		return false
	var closest := Geometry2D.get_closest_points_between_segments(start, destination, a, b)
	return closest[0].distance_to(closest[1]) < reach


func _draw_countdown(center: Vector2, reach: float, remaining: float, edge: Color, ink: Color) -> void:
	var progress := clampf(1.0 - remaining, 0.0, 1.0)
	_warning_layer.draw_circle(center, reach, Color(1.0, 0.12, 0.18, 0.10 + progress * 0.12))
	_warning_layer.draw_arc(center, reach, 0.0, TAU, 64, ink, 4.0)
	_warning_layer.draw_arc(center, reach, 0.0, TAU, 64, edge, 1.8)
	if progress > 0.0:
		_warning_layer.draw_arc(center, reach - 4.0, -PI * 0.5, TAU * progress - PI * 0.5, 64, Color(1.0, 0.91, 0.52), 3.0)


func _charge_hit_player(origin: Vector2, delta: float, contact_delay: float) -> bool:
	# 엄폐물이나 사거리 끝에서 멈춘 뒤의 접촉에는 돌진 배율을 적용하지 않는다.
	var travel := global_position - origin
	var duration := minf(delta, travel.length() / maxf(_charge_speed(), 0.001))
	return ORB_SCRIPT.player_contact(player, origin, travel, _contact_reach(), delta, duration, contact_delay) < INF


func _contact_reach() -> float:
	return radius + player.radius + 2.0


func _contact_ready(delay: float) -> bool:
	return behavior != "bomber" and contact_cd <= delay


func _touches_player(feet: Vector2) -> bool:
	var reach := _contact_reach()
	return global_position.distance_squared_to(feet) < reach * reach


func contact_threat_time() -> float:
	# 잠복 중에는 위치가 고정된 출현 예고만 사용한다. 이동할 적의 경로는 추측하지 않는다.
	if burrowed and burrow_timer > EMERGE_WARNING:
		return INF
	var delay := maxf(0.0, burrow_timer) if burrowed else 0.0
	if not _contact_ready(delay) or player.invuln > delay or not _touches_player(player.global_position):
		return INF
	return delay


func _charge_clearance() -> float:
	var distance := _charge_speed() * _charge_duration()
	for axis in 2:
		var component := charge_dir[axis]
		if not is_zero_approx(component):
			var wall := signf(component) * GameData.ARENA_HALF
			distance = minf(distance, (wall - global_position[axis]) / component)
	if distance <= 0.0 or charge_dir.is_zero_approx():
		return 0.0
	var fraction := ORB_SCRIPT.cover_fraction(global_position, charge_dir * distance, manager, radius, true)
	return distance * minf(1.0, fraction)


func _charge_path() -> Vector2:
	var distance := _charge_clearance() if _charge_distance < 0.0 else _charge_distance
	var duration := charge_time if charge_state == 2 else _charge_duration()
	return charge_dir * minf(distance, _charge_speed() * duration)


func _charge_impact_time(delay: float) -> float:
	var path := _charge_path()
	var duration := path.length() / maxf(_charge_speed(), 0.001)
	var guard := maxf(0.0, maxf(player.invuln, contact_cd) - delay)
	var hit := ORB_SCRIPT.contact_after(global_position - player.global_position, path, _contact_reach(), guard, duration)
	return delay + duration * hit if is_finite(hit) else INF


func _charge_threatens_player() -> bool:
	var path := _charge_path()
	var closest := global_position
	if not path.is_zero_approx():
		closest = Geometry2D.get_closest_point_to_segment(player.global_position, global_position, global_position + path)
	return closest.distance_to(player.global_position) < _contact_reach()


func _advance_charge(delta: float) -> bool:
	if charge_state == 1:
		charge_time -= delta
		if charge_time <= 0.0:
			# 감속이 풀리거나 엄폐물이 부서져도 마지막 예고선보다 멀리 가지 않는다.
			_charge_distance = _charge_path().length()
			charge_state = 2
			charge_time = _charge_duration()
			_remaining_dash = -1.0
			FX.ring(global_position, color if miniboss else Color(1.0, 0.55, 0.3), 58.0 if miniboss else 46.0, 0.35)
			_attack_sound("pulse", global_position, 0.55, -7.0)
		return true
	if charge_state != 2:
		return false
	var step := minf(_charge_distance, _charge_speed() * minf(delta, charge_time))
	global_position += charge_dir * step
	_charge_distance -= step
	charge_time -= delta
	_clamp_arena()
	if charge_time <= 0.0 or _charge_distance <= 0.0:
		charge_state = 0
		_charge_distance = -1.0
		if miniboss:
			mini_charge_cd = 3.2
		else:
			charge_cd = 3.4
	return true


func _charge_speed() -> float:
	return speed * (4.2 if miniboss else 4.6)


func _charge_duration() -> float:
	if _remaining_dash >= 0.0:
		return _remaining_dash
	return 0.46 if miniboss else 0.48


func _charge_windup() -> float:
	return 0.55 if miniboss else 0.65


func _default_move(delta: float, dir: Vector2) -> void:
	var v := dir * speed
	if kind == "drone":
		v += Vector2(-dir.y, dir.x) * sin(age * 3.0 + seeded) * 34.0
	elif kind == "jelly":
		v += Vector2(-dir.y, dir.x) * sin(age * 1.7 + seeded) * 22.0
	v += _separation()
	global_position += (v + knockback) * delta
	_clamp_arena()


func _clamp_arena() -> void:
	global_position.x = clampf(global_position.x, -GameData.ARENA_HALF, GameData.ARENA_HALF)
	global_position.y = clampf(global_position.y, -GameData.ARENA_HALF, GameData.ARENA_HALF)


func _separation() -> Vector2:
	if not _near:
		return Vector2.ZERO
	return manager.separation_push(global_position, self, radius)


# ---------------------------------------------------------------- specialists
func _spitter_behavior(delta: float, dir: Vector2, dist: float) -> void:
	var v := Vector2.ZERO
	if dist > 190.0:
		v = dir * speed
	elif dist < 115.0:
		v = -dir * speed * 0.85
	else:
		v = Vector2(-dir.y, dir.x) * speed * 0.55 * (1.0 if sin(age + seeded) > 0 else -1.0)
	v += _separation()
	global_position += (v + knockback) * delta
	_clamp_arena()
	attack_cd -= delta
	if attack_cd <= 0.0 and dist < SPIT_RANGE and _volley_time < 0.0 and not _spit_queued:
		_spit_queued = true
		manager.queue_spit(self)


func begin_spit() -> bool:
	_spit_queued = false
	if dead or not is_instance_valid(player) or player.dead:
		return false
	if _volley_warning_pending:
		# 이어하기는 저장된 발사점과 방향을 그대로 두고 예고 시간만 다시 부여한다.
		_volley_time = VOLLEY_WINDUP
		return true
	if global_position.distance_squared_to(player.global_position) >= SPIT_RANGE * SPIT_RANGE:
		return false
	_prepare_volley(true)
	attack_cd = 2.3 if not enraged else 1.8
	return true


func _bomber_behavior(delta: float, dir: Vector2, dist: float) -> void:
	if fuse >= 0.0:
		global_position += knockback * minf(delta, fuse)
		fuse -= delta
		if fuse <= 0.0:
			_explode(-fuse)
		return
	var v := dir * speed
	v += _separation()
	global_position += (v + knockback) * delta
	_clamp_arena()
	if dist < 78.0:
		fuse = FUSE_TIME
		Audio.play_cue("자폭", global_position.x - player.global_position.x)


func _burrower_behavior(delta: float, dir: Vector2) -> void:
	if burrowed:
		# 땅에서 나오기 직전에는 출현 지점을 고정한다.
		global_position += dir * speed * 1.7 * clampf(burrow_timer - EMERGE_WARNING, 0.0, delta)
		_clamp_arena()
		if burrow_timer > EMERGE_WARNING and burrow_timer - delta <= EMERGE_WARNING:
			_play_warning("지중 출현", global_position.x - player.global_position.x)
		burrow_timer -= delta
		if burrow_timer <= 0.0:
			burrowed = false
			targetable = true
			burrow_timer = 4.2
			if sprite != null:
				sprite.visible = true
			if shadow != null:
				shadow.visible = true
			FX.ring(global_position, color, 52.0, 0.45)
			FX.particles(global_position, "dirt", Color(0.6, 0.45, 0.5), 10, 0.55, 40, 150, 0.3, 180, Vector2(0, 180), false)
			Audio.play("kill", 0.7, -8.0)
	else:
		_default_move(delta, dir)
		burrow_timer -= delta
		if burrow_timer <= 0.0:
			burrowed = true
			targetable = false
			burrow_timer = 2.0
			if sprite != null:
				sprite.visible = false
			if shadow != null:
				shadow.visible = false
			FX.ring(global_position, Color(0.6, 0.4, 0.8), 40.0, 0.35)
			FX.particles(global_position, "dirt", Color(0.5, 0.35, 0.45), 8, 0.4, 30, 100, 0.25, 180, Vector2(0, 120), false)


func _brute_behavior(delta: float, dir: Vector2, dist: float) -> void:
	if _advance_charge(delta):
		return
	_default_move(delta, dir)
	charge_cd -= delta
	if charge_cd <= 0.0 and dist < 420.0:
		charge_state = 1
		charge_time = _charge_windup()
		charge_dir = dir
		FX.ring(global_position, Color(1.0, 0.6, 0.3), 50.0, 0.5)
		FX.float_text(global_position, "돌진!", Color(1.0, 0.65, 0.35), 18)
		Audio.play_cue("돌진", global_position.x - player.global_position.x)


func _sentinel_behavior(delta: float, dir: Vector2, dist: float) -> void:
	var v := Vector2.ZERO
	if dist > 260.0:
		v = dir * speed
	else:
		v = Vector2(-dir.y, dir.x) * speed * 0.35
	global_position += (v + knockback) * delta
	_clamp_arena()
	if beam_charge >= 0.0:
		beam_charge -= delta
		_update_beam()
		if beam_charge <= 0.0:
			_fire_beam()
	else:
		beam_cd -= delta
		if beam_cd <= 0.0 and dist < 560.0:
			_start_beam("sentinel")


func _phase_behavior(delta: float, dir: Vector2, dist: float) -> void:
	_default_move(delta, dir)
	teleport_cd -= delta
	if teleport_cd <= 0.0 and dist < 520.0:
		teleport_cd = 3.4
		_prepare_blink()


# ---------------------------------------------------------------- mini boss
func _miniboss_behavior(delta: float, dir: Vector2, dist: float) -> void:
	if mini_style == "charger":
		_miniboss_charger(delta, dir, dist)
		return
	var keep := 190.0
	if dist > keep + 55.0:
		global_position += dir * speed * delta
	elif dist < keep - 55.0:
		global_position += -dir * speed * 0.7 * delta
	else:
		global_position += Vector2(-dir.y, dir.x) * speed * 0.38 * delta
	if not _boss_busy():
		global_position += knockback.limit_length(speed * 0.5) * delta
	global_position.x = clampf(global_position.x, -GameData.ARENA_HALF + 70.0, GameData.ARENA_HALF - 70.0)
	global_position.y = clampf(global_position.y, -GameData.ARENA_HALF + 70.0, GameData.ARENA_HALF - 70.0)

	match mini_style:
		"slam":
			if slam_charge >= 0.0:
				slam_charge -= delta
				if slam_charge <= 0.0:
					_fire_slam()
			else:
				mini_attack_cd -= delta
				if mini_attack_cd <= 0.0 and dist < 380.0 and _boss_ready():
					_start_slam()
					mini_attack_cd = 4.4
		"summon":
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and dist < 520.0 and _boss_ready():
				_prepare_volley(true)
				mini_attack_cd = 3.3
			mini_summon_cd -= delta
			if mini_summon_cd <= 0.0 and _boss_ready():
				_miniboss_summon()
				mini_summon_cd = 7.0
		"beam":
			if beam_charge >= 0.0:
				beam_charge -= delta
				_update_beam()
				if beam_charge <= 0.0:
					_fire_beam()
			else:
				mini_attack_cd -= delta
				if mini_attack_cd <= 0.0 and dist < 620.0 and _boss_ready():
					_start_beam("sentinel")
					mini_attack_cd = 4.6
		"caster":
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and _boss_ready():
				_miniboss_nova()
				mini_attack_cd = 3.1
			mini_teleport_cd -= delta
			if mini_teleport_cd <= 0.0 and dist < 520.0 and _boss_ready():
				mini_teleport_cd = 4.8
				_prepare_blink()
		"mirror":
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and dist < 560.0 and _boss_ready():
				_mirror_fan()
				mini_attack_cd = 3.2
			mini_teleport_cd -= delta
			if mini_teleport_cd <= 0.0 and dist < 500.0 and _boss_ready():
				mini_teleport_cd = 4.2
				_prepare_blink()
		"chrono":
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and dist < 520.0 and _boss_ready():
				_chrono_wave()
				mini_attack_cd = 3.4
			mini_teleport_cd -= delta
			if mini_teleport_cd <= 0.0 and dist < 520.0 and _boss_ready():
				mini_teleport_cd = 3.8
				_prepare_blink()
		"grave":
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and dist < 620.0 and _boss_ready():
				_grave_rain()
				mini_attack_cd = 3.0
			mini_summon_cd -= delta
			if mini_summon_cd <= 0.0 and _boss_ready():
				_miniboss_summon()
				mini_summon_cd = 6.5
		"captain":
			if slam_charge >= 0.0:
				slam_charge -= delta
				if slam_charge <= 0.0:
					_fire_heart_pulse()
			else:
				mini_attack_cd -= delta
				if mini_attack_cd <= 0.0 and dist < 380.0 and _boss_ready():
					_heart_pulse()
					mini_attack_cd = 4.0
			mini_teleport_cd -= delta
			if mini_teleport_cd <= 0.0 and dist < 520.0 and _boss_ready():
				mini_teleport_cd = 4.6
				_prepare_blink()
		"genesis":
			if slam_charge >= 0.0:
				slam_charge -= delta
				if slam_charge <= 0.0:
					_fire_slam()
			else:
				mini_attack_cd -= delta
				if mini_attack_cd <= 0.0 and dist < 380.0 and _boss_ready():
					_start_slam()
					mini_attack_cd = 4.2
			mini_summon_cd -= delta
			if mini_summon_cd <= 0.0 and _boss_ready():
				_miniboss_summon()
				mini_summon_cd = 7.0
		_:
			mini_attack_cd -= delta
			if mini_attack_cd <= 0.0 and _boss_ready():
				_prepare_volley(false)
				mini_attack_cd = 3.4


func _miniboss_charger(delta: float, dir: Vector2, dist: float) -> void:
	if _advance_charge(delta):
		return
	var v := Vector2.ZERO
	if dist > 230.0:
		v = dir * speed
	else:
		v = Vector2(-dir.y, dir.x) * speed * 0.7
	global_position += (v + knockback.limit_length(speed * 0.5)) * delta
	_clamp_arena()
	mini_charge_cd -= delta
	if mini_charge_cd <= 0.0 and dist < 460.0 and _boss_ready():
		charge_state = 1
		charge_time = _charge_windup()
		charge_dir = dir
		FX.ring(global_position, color, 52.0, 0.5)
		FX.float_text(global_position, "추격!", color, 18)
		_play_warning("돌진", global_position.x - player.global_position.x)


func _miniboss_summon() -> void:
	var kinds := ["larva", "sporeling"] if mini_style == "summon" else ["blob", "grey"]
	var chapter_id := GameData.chapter_of(Game.stage_id)
	if GameData.NEW_STAGE_ENEMIES.has(chapter_id):
		kinds = GameData.NEW_STAGE_ENEMIES[chapter_id]
	_prepare_summons(kinds, 4, 95.0)


func _miniboss_nova() -> void:
	var count := 12
	var start := global_position + Vector2(0, -height * 0.25)
	for i in count:
		var a := TAU * float(i) / float(count) + age * 0.2
		_queue_special_orb(start, Vector2.from_angle(a) * 150.0, damage * GameData.WAVE_DAMAGE, "원형 탄막")


func _prepare_blink() -> void:
	var distance := randf_range(130.0, 180.0) if miniboss else randf_range(90.0, 140.0)
	var offset := Vector2.from_angle(randf() * TAU) * distance
	var limit := Vector2.ONE * (GameData.ARENA_HALF - (70.0 if miniboss else 40.0))
	# 경기장 가장자리에서 도착점이 플레이어와 겹치면 반대편을 시도한다.
	var center: Vector2 = player.global_position
	_blink_target = (center + offset).clamp(-limit, limit)
	if center.distance_to(_blink_target) < _contact_reach():
		_blink_target = (center - offset).clamp(-limit, limit)
	if not miniboss:
		_blink_target = manager.resolve_obstacles(_blink_target, radius)
	_warn_blink()


func _warn_blink() -> void:
	_blink_time = BLINK_WINDUP
	_play_warning("순간 이동", _blink_target.x - player.global_position.x)


func _finish_blink() -> void:
	_blink_time = -1.0
	var old := global_position
	global_position = _blink_target
	contact_cd = maxf(contact_cd, BLINK_GRACE)
	if miniboss:
		mini_attack_cd = maxf(mini_attack_cd, BLINK_GRACE)
	var tint: Color = color if miniboss else Color(0.75, 0.5, 1.0)
	FX.rune(old, tint, 44.0 if miniboss else 38.0, 0.4)
	FX.rune(global_position, tint, 48.0 if miniboss else 42.0, 0.4)
	FX.particles(old, "star", tint, 9, 0.45, 30, 100, 0.28, 180, Vector2.ZERO, true)


# ---------------------------------------------------------------- boss
func _boss_move(delta: float, dir: Vector2, dist: float) -> void:
	var keep := 190.0
	match boss_style:
		"queen":
			keep = 160.0
		"heart":
			keep = 170.0
		"grave":
			keep = 210.0
		"mirror", "chrono":
			keep = 230.0
		"genesis":
			keep = 245.0
	if dist > keep:
		global_position += dir * speed * delta
	else:
		global_position += Vector2(-dir.y, dir.x) * speed * 0.65 * delta
	# 예고 중에는 밀어내기로 발사 지점이 바뀌지 않게 한다.
	if not _boss_busy():
		global_position += knockback.limit_length(speed * 0.35) * delta
	global_position.x = clampf(global_position.x, -GameData.ARENA_HALF + 90.0, GameData.ARENA_HALF - 90.0)
	global_position.y = clampf(global_position.y, -GameData.ARENA_HALF + 90.0, GameData.ARENA_HALF - 90.0)


func _boss_busy() -> bool:
	# 이어하기 첫 프레임에는 상대가 아직 광선이나 내려찍기 예고를 복구하기 전일 수 있다.
	return beam_charge >= 0.0 or slam_charge >= 0.0 \
		or _volley_time >= 0.0 or spiral_left > 0 or charge_state != 0 or _blink_time >= 0.0 \
		or not _special_paths.is_empty() or not _summons.is_empty()


func _boss_ready() -> bool:
	if _boss_recovery > 0.0 or _boss_busy():
		return false
	var other = Game.miniboss if boss else Game.boss
	if not is_instance_valid(other) or other.dead:
		return true
	return other._boss_recovery <= 0.0 and not other._boss_busy()


func _boss_attacks(delta: float) -> void:
	# 챕터 기술도 보스의 기본 공격과 같은 충전 시간을 사용한다.
	if beam_charge >= 0.0:
		beam_charge -= delta
		_update_beam()
		if beam_charge <= 0.0:
			_fire_beam()
	if slam_charge >= 0.0:
		slam_charge -= delta
		if slam_charge <= 0.0:
			if _pulse_warning:
				_fire_heart_pulse()
			else:
				_fire_slam()
	if chapter_boss and not chapter_skill.is_empty():
		chapter_skill_cd -= delta
		if chapter_skill_cd <= 0.0 and _boss_ready():
			_cast_chapter_skill()
			chapter_skill_cd = GameData.chapter_skill_cooldown(chapter_skill, enraged)
	match boss_style:
		"queen":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_prepare_volley(true)
				boss_orb_cd = 2.2 if enraged else 3.0
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 7.5
			if slam_charge < 0.0:
				slam_cd -= delta
				if slam_cd <= 0.0 and _boss_ready():
					_start_slam()
		"ship":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_prepare_volley(false)
				boss_orb_cd = 2.1 if enraged else 3.2
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 8.0
			if beam_charge < 0.0:
				boss_beam_cd -= delta
				if boss_beam_cd <= 0.0 and _boss_ready():
					_start_beam("ship")
			spiral_cd -= delta
			if spiral_cd <= 0.0 and _boss_ready():
				spiral_left = SPIRAL_SHOTS
				spiral_angle = randf() * TAU
				spiral_cd = 6.5
				_warn_spiral()
			elif spiral_left > 0:
				spiral_timer -= delta
				if spiral_timer <= 0.0:
					_spiral_warning = false
					# 프레임 경계에서 넘긴 시간만 이월하고 긴 지연 뒤에도 한 프레임에 한 발만 쏜다.
					spiral_timer = SPIRAL_INTERVAL + spiral_timer if spiral_timer > -SPIRAL_INTERVAL else SPIRAL_INTERVAL
					var start := global_position + SPIRAL_OFFSET
					manager.spawn_enemy_orb(start, Vector2.from_angle(spiral_angle) * SPIRAL_SPEED, damage * 0.45, "orb", display_name, "나선 탄막")
					spiral_angle += SPIRAL_STEP
					spiral_left -= 1
		"mirror":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_mirror_fan()
				boss_orb_cd = 2.4 if enraged else 3.2
			boss_beam_cd -= delta
			if boss_beam_cd <= 0.0 and _boss_ready():
				_start_beam("mirror")
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 8.5
		"chrono":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_chrono_wave()
				boss_orb_cd = 2.8 if enraged else 3.6
			boss_beam_cd -= delta
			if boss_beam_cd <= 0.0 and _boss_ready():
				_start_beam("chrono")
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 9.0
		"grave":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_grave_rain()
				boss_orb_cd = 2.4 if enraged else 3.0
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 6.5 if enraged else 8.0
		"heart":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_heart_pulse()
				boss_orb_cd = 2.6 if enraged else 3.4
			boss_beam_cd -= delta
			if boss_beam_cd <= 0.0 and _boss_ready():
				_start_beam("heart")
		"genesis":
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_genesis_halo()
				boss_orb_cd = 2.5 if enraged else 3.4
			boss_beam_cd -= delta
			if boss_beam_cd <= 0.0 and _boss_ready():
				_start_beam("genesis")
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 7.0 if enraged else 9.0
		_:
			boss_orb_cd -= delta
			if boss_orb_cd <= 0.0 and _boss_ready():
				_prepare_volley(false)
				boss_orb_cd = 2.3 if enraged else 3.4
			boss_summon_cd -= delta
			if boss_summon_cd <= 0.0 and _boss_ready():
				_boss_summon()
				boss_summon_cd = 8.5


func _queue_special_orb(origin: Vector2, velocity: Vector2, power: float, attack: String) -> void:
	# 한 패턴의 탄환은 피해량과 공격명을 공유하며 위치와 속도를 쌍으로 저장한다.
	if _special_paths.is_empty():
		_special_power = power
		_special_attack = attack
	_special_paths.append(origin)
	_special_paths.append(velocity)
	if _special_time < 0.0:
		_start_special_warning()


func _start_special_warning() -> void:
	_special_time = SPECIAL_WINDUP
	_play_special_warning()


func _play_special_warning() -> void:
	var offset := 0.0 if _special_attack == "낙하탄" else _special_paths[0].x - float(player.global_position.x)
	if _special_attack == "부채꼴 탄막":
		offset = global_position.x - player.global_position.x
	_play_warning("일제 사격", offset)


func _restore_special(state: Dictionary) -> void:
	var paths = state.get("special_paths")
	if not paths is PackedVector2Array or paths.is_empty() or paths.size() % 2 != 0:
		return
	var power = state.get("special_power")
	var attack = state.get("special_attack")
	if not (power is float or power is int) or not is_finite(power) or power <= 0.0:
		return
	if attack not in ["부채꼴 탄막", "원형 탄막", "낙하탄"]:
		return
	for point in paths:
		if not point.is_finite():
			return
	_special_paths = paths.duplicate()
	_special_power = power
	_special_attack = attack
	_chapter_orbs = chapter_boss and state.get("chapter_orbs", false) == true
	_special_time = SPECIAL_WINDUP


func _orb_warning_tip(origin: Vector2, path: Vector2, tint: Color, ink: Color) -> Vector2:
	var fraction := ORB_SCRIPT.orb_cover_fraction(origin, path, manager)
	if fraction == INF:
		return to_local(origin + path)
	var tip := to_local(origin + path * fraction)
	var side := path.normalized().orthogonal() * 6.0
	_warning_layer.draw_line(tip - side, tip + side, ink, 5.0)
	_warning_layer.draw_line(tip - side, tip + side, tint, 3.0)
	return tip


func _draw_special_warning(contrast: bool, ink: Color) -> void:
	var tint := Color.WHITE if contrast else Color(1.0, 0.82, 0.42)
	var progress := clampf(1.0 - _special_time / SPECIAL_WINDUP, 0.0, 1.0)
	var falling := _special_attack == "낙하탄"
	for i in range(0, _special_paths.size(), 2):
		var start := to_local(_special_paths[i])
		var velocity := _special_paths[i + 1]
		var tip := _orb_warning_tip(_special_paths[i], velocity * (1.5 if falling else 0.72), tint, ink)
		if start.is_equal_approx(tip):
			continue
		var head := start.lerp(tip, progress)
		_warning_layer.draw_line(start, tip, ink, 4.0)
		_warning_layer.draw_line(start, tip, Color(tint, 0.48), 2.0)
		_warning_layer.draw_line(start, head, tint, 2.0)
		if start.distance_squared_to(head) < 49.0:
			continue
		var direction := velocity.normalized()
		var side := direction.orthogonal() * 4.0
		var tail := head - direction * 7.0
		_warning_layer.draw_line(tail + side, head, tint, 2.0)
		_warning_layer.draw_line(tail - side, head, tint, 2.0)


func _fire_special() -> void:
	# 발사 후 보스가 사라져도 탄환 자체에 피격 원인이 남는다.
	var source := _special_attack
	if _chapter_orbs:
		source = String(chapter_skill["name"])
		if chapter_skill["type"] == "beam":
			source += " 탄막"
	for i in range(0, _special_paths.size(), 2):
		manager.spawn_enemy_orb(_special_paths[i], _special_paths[i + 1], _special_power, "orb", display_name, source)
	if miniboss and mini_style == "caster":
		var start := _special_paths[0]
		FX.ring(start, color, 88.0, 0.35)
		FX.particles(start, "star", color, 14, 0.45, 40, 130, 0.3, 180, Vector2.ZERO, true)
		_attack_sound("pulse", start, 0.7, -7.0)
	else:
		# 낙하탄은 화면 여러 지점에서 동시에 떨어지므로 중앙에서 들려준다.
		var origin: Vector2 = player.global_position if _special_attack == "낙하탄" else _special_paths[0]
		if _special_attack == "부채꼴 탄막":
			origin = origin.lerp(_special_paths[-2], 0.5)
		_attack_sound("shoot", origin, 0.8, -6.0)
	_special_paths.clear()
	_special_time = -1.0
	_chapter_orbs = false


func _cast_chapter_skill() -> void:
	var skill := chapter_skill
	var skill_name := String(skill.get("name", "챕터 스킬"))
	var color_value: Color = skill.get("color", Color(1.0, 0.82, 0.42))
	var count := maxi(4, int(skill.get("count", 12)))
	var power := damage * GameData.chapter_orb_scale(skill)
	var start := global_position + Vector2(0, -12)
	FX.float_text(global_position + Vector2(0, -height * visual_scale * 0.62), skill_name, color_value, 23)
	FX.ring(start, color_value, 128.0, 0.45)
	FX.particles(start, "star", color_value, 18, 0.55, 50, 160, 0.35, 180, Vector2.ZERO, true)
	Audio.play("boss", 1.22, -5.0)
	FX.shake(2.5, 0.22)
	match String(skill.get("type", "nova")):
		"fan":
			var fan_aim: Vector2 = (player.global_position + Vector2(0, -10) - start).normalized()
			for i in count:
				var a := deg_to_rad(9.0) * (float(i) - float(count - 1) * 0.5)
				_queue_special_orb(start, fan_aim.rotated(a) * 205.0, power, "부채꼴 탄막")
		"rain":
			var rain_center: Vector2 = player.global_position
			for i in count:
				var pos := rain_center + Vector2(randf_range(-190.0, 190.0), randf_range(-310.0, -210.0))
				_queue_special_orb(pos, Vector2(randf_range(-20.0, 20.0), 235.0), power, "낙하탄")
				FX.rune(pos, color_value, 36.0, 0.28)
		"spiral":
			var arms := 3
			for arm in arms:
				for i in int(ceil(float(count) / float(arms))):
					var a := TAU * float(arm) / float(arms) + float(i) * 0.34 + age * 0.3
					_queue_special_orb(start, Vector2.from_angle(a) * (150.0 + float(i) * 5.0), power, "원형 탄막")
		"chrono":
			for i in count:
				var a := TAU * float(i) / float(count) + age * 0.45
				var bullet_speed := 225.0 if i % 2 == 0 else 120.0
				_queue_special_orb(start, Vector2.from_angle(a) * bullet_speed, power, "원형 탄막")
		"mirror":
			var mirror_aim: Vector2 = (player.global_position + Vector2(0, -10) - start).normalized()
			for side in [-1.0, 1.0]:
				var origin := start + Vector2(52.0 * side, -8.0)
				for i in int(ceil(float(count) / 2.0)):
					var a := deg_to_rad(10.0) * (float(i) - float(count) * 0.25)
					_queue_special_orb(origin, mirror_aim.rotated(a) * 215.0, power, "부채꼴 탄막")
		"beam":
			_chapter_beam = true
			_start_beam("ship")
			for i in 10:
				var a := TAU * float(i) / 10.0 + age
				_queue_special_orb(start, Vector2.from_angle(a) * 150.0, power, "원형 탄막")
		"slam":
			_chapter_area = true
			_start_slam()
		"summon":
			_boss_summon()
			for i in 8:
				var a := TAU * float(i) / 8.0
				_queue_special_orb(start, Vector2.from_angle(a) * 145.0, power, "원형 탄막")
		"genesis":
			for arc in 4:
				for i in int(ceil(float(count) / 4.0)):
					var a := TAU * float(arc) / 4.0 + float(i) * 0.12 + age * 0.3
					_queue_special_orb(start, Vector2.from_angle(a) * (140.0 + float(i) * 7.0), power, "원형 탄막")
		"grave":
			var grave_center: Vector2 = player.global_position
			for i in count:
				var pos := grave_center + Vector2(randf_range(-160.0, 160.0), randf_range(-280.0, -180.0))
				_queue_special_orb(pos, Vector2(randf_range(-25.0, 25.0), 225.0), power, "낙하탄")
		"heart":
			_chapter_area = true
			_heart_pulse()
		_:
			for i in count:
				var a := TAU * float(i) / float(count) + age * 0.3
				_queue_special_orb(start, Vector2.from_angle(a) * 175.0, power, "원형 탄막")
	_chapter_orbs = not _special_paths.is_empty()
	FX.flash(Color(color_value.r, color_value.g, color_value.b, 0.16), 0.16, 0.45)


func _mirror_fan() -> void:
	var aim: Vector2 = (player.global_position + Vector2(0, -10) - global_position).normalized()
	var offsets := [Vector2(-54, -12), Vector2(54, -12)]
	for offset in offsets:
		var start: Vector2 = global_position + offset
		for i in 6:
			var a := deg_to_rad(10.0) * (float(i) - 2.5)
			_queue_special_orb(start, aim.rotated(a) * 205.0, damage * GameData.FAN_DAMAGE, "부채꼴 탄막")
		FX.rune(start, Color(0.7, 0.96, 1.0), 54.0, 0.45)
	FX.float_text(global_position + Vector2(0, -40), "거울 분열", Color(0.8, 0.98, 1.0), 20)
	FX.ring(global_position, Color(0.62, 0.92, 1.0), 110.0, 0.35)
	_attack_sound("pulse", global_position, 1.25, -7.0)
	FX.shake(2.0, 0.18)


func _chrono_wave() -> void:
	var start := global_position + Vector2(0, -10)
	var count := 18
	for i in count:
		var a := TAU * float(i) / float(count) + age * 0.45
		var speed := 220.0 if i % 2 == 0 else 125.0
		_queue_special_orb(start, Vector2.from_angle(a) * speed, damage * GameData.WAVE_DAMAGE, "원형 탄막")
	FX.ring(start, Color(1.0, 0.86, 0.42), 130.0, 0.45)
	FX.speed_lines(0.42, Color(1.0, 0.88, 0.46))
	FX.float_text(global_position + Vector2(0, -42), "시간 왜곡", Color(1.0, 0.92, 0.6), 20)
	_attack_sound("pulse", start, 0.72, -7.0)
	FX.shake(2.4, 0.22)


func _grave_rain() -> void:
	var center: Vector2 = player.global_position
	for i in 8:
		var pos := center + Vector2(randf_range(-180.0, 180.0), randf_range(-300.0, -210.0))
		_queue_special_orb(pos, Vector2(randf_range(-18.0, 18.0), 235.0), damage * GameData.RAIN_DAMAGE, "낙하탄")
		FX.rune(pos, Color(0.66, 0.5, 1.0), 42.0, 0.35)
	FX.float_text(center + Vector2(0, -190), "별의 비", Color(0.78, 0.64, 1.0), 20)
	_attack_sound("pulse", center, 0.85, -8.0)


func _heart_pulse() -> void:
	slam_pos = global_position
	_pulse_warning = true
	slam_charge = PULSE_TIME
	FX.float_text(global_position + Vector2(0, -42), area_threat_name() + "!", Color(1.0, 0.62, 0.7), 22)
	_play_warning("심장 파동", slam_pos.x - player.global_position.x)


func _fire_heart_pulse() -> void:
	var overrun := -slam_charge
	slam_charge = -1.0
	_attack_sound("pulse", slam_pos, 0.58, -6.0)
	var source := area_threat_name()
	_chapter_area = false
	manager.player_damage_area(slam_pos, PULSE_RADIUS, damage * GameData.HEART_PULSE_DAMAGE, display_name, source, overrun)
	FX.explosion(slam_pos, Color(1.0, 0.4, 0.52), 1.2)
	FX.ring(slam_pos, Color(1.0, 0.72, 0.78), 250.0, 0.5)
	FX.shake(8.0, 0.4)


func _genesis_halo() -> void:
	var start := global_position + Vector2(0, -12)
	var count := 22
	for i in count:
		var a := TAU * float(i) / float(count) + age * 0.2
		_queue_special_orb(start, Vector2.from_angle(a) * 175.0, damage * 0.48, "원형 탄막")
	FX.ring(start, Color(1.0, 0.94, 0.62), 160.0, 0.5)
	FX.ring(start, Color(1.0, 0.86, 0.4), 210.0, 0.4, "halo")
	FX.float_text(global_position + Vector2(0, -46), "태초의 심판", Color(1.0, 0.97, 0.8), 22)
	_attack_sound("pulse", start, 0.58, -5.0)
	FX.flash(Color(1.0, 0.9, 0.55), 0.2, 0.4)
	FX.shake(3.0, 0.25)


const WARNING_DIRECTIONS := ["오른쪽", "우하단", "아래", "좌하단", "왼쪽", "좌상단", "위", "우상단"]
func _warn_spiral() -> void:
	_spiral_warning = true
	spiral_timer = SPIRAL_WINDUP
	Audio.play_cue("나선 탄막", global_position.x - player.global_position.x, true)


func _draw_spiral_warning(edge: Color, ink: Color) -> void:
	var progress := clampf(1.0 - spiral_timer / SPIRAL_WINDUP, 0.0, 1.0)
	# 길이가 가장 긴 선이 첫 탄이며 뒤따르는 탄은 시계 방향으로 짧아진다.
	for i in mini(4, spiral_left):
		var ray := Vector2.from_angle(spiral_angle + SPIRAL_STEP * i)
		var path := ray * (156.0 - 28.0 * i)
		var tip := _orb_warning_tip(global_position + SPIRAL_OFFSET, path, edge, ink)
		if SPIRAL_OFFSET.distance_squared_to(tip) <= 16.0 * 16.0:
			continue
		var start := SPIRAL_OFFSET + ray * 16.0
		_warning_layer.draw_line(start, tip, ink, 6.0)
		_warning_layer.draw_line(start, tip, Color(edge, 0.55), 3.0)
		_warning_layer.draw_line(start, start.lerp(tip, progress), edge, 4.0)
		if tip.is_equal_approx(SPIRAL_OFFSET + path):
			_warning_layer.draw_circle(tip, 5.0, ink)
			_warning_layer.draw_circle(tip, 3.0, edge)


enum WarningSource { VOLLEY, SPECIAL, BEAM, AREA, CHARGE, SPIRAL, BLINK }


func _warning_origin(origin: Vector2) -> String:
	var offset: Vector2 = origin - (player.global_position + Vector2(0, -10))
	if offset.length_squared() < 24.0 * 24.0:
		return "근접"
	return WARNING_DIRECTIONS[posmod(roundi(offset.angle() / (PI / 4.0)), 8)]


const NO_WINDUP := {}
const ORB_SCRIPT := preload("res://scripts/projectile.gd")


func path_windup(screen: Rect2, camera: Transform2D, local_window: float) -> Dictionary:
	if dead:
		return NO_WINDUP
	if charge_state in [1, 2]:
		return _path_windup(screen, camera, WarningSource.CHARGE)
	if beam_charge >= 0.0:
		return _path_windup(screen, camera, WarningSource.BEAM)
	if _volley_time >= 0.0:
		return _path_windup(screen, camera, WarningSource.VOLLEY, local_window)
	return NO_WINDUP


func _path_windup(screen: Rect2, camera: Transform2D, source: int, local_window := INF) -> Dictionary:
	var origin: Vector2
	var seconds: float
	var attack: String
	if source == WarningSource.CHARGE:
		origin = global_position
		seconds = charge_time if charge_state == 1 else 0.0
		attack = "돌진"
	elif source == WarningSource.BEAM:
		origin = global_position + Vector2(0, -12)
		seconds = beam_charge
		attack = "광선"
	else:
		origin = _volley_origin
		seconds = _volley_time
		attack = "산성탄" if _volley_acid else "탄막"
	var point := camera * origin
	# 화면 안에서는 바닥 예고선을 유지하고 회피 안내와 경고음에만 반영한다.
	var on_screen := screen.has_point(point)
	if on_screen and source == WarningSource.VOLLEY and seconds >= local_window:
		return NO_WINDUP
	if source == WarningSource.CHARGE:
		# 돌진이 시작된 뒤에도 남은 경로에서 실제로 닿을 때까지 초읽기를 이어간다.
		seconds = _charge_impact_time(seconds)
		if not is_finite(seconds):
			return NO_WINDUP
	elif source == WarningSource.BEAM:
		var width := _beam_width(_beam_visual(beam_style))
		if player.invuln > seconds or not _beam_hits_player(origin, beam_end, width):
			return NO_WINDUP
	else:
		var earliest := INF
		for i in _volley_count():
			var velocity := _volley_direction(i) * _volley_speed()
			earliest = minf(earliest, ORB_SCRIPT.incoming_after_launch(origin, velocity, player, manager, seconds, local_window if on_screen else INF))
		if not is_finite(earliest):
			return NO_WINDUP
		seconds = earliest
	return {"point": point, "seconds": seconds, "attack": attack, "on_screen": on_screen,
		"contact": source == WarningSource.CHARGE}


func collect_boss_windups(screen: Rect2, camera: Transform2D, cues: Array[Dictionary], local_window: float) -> void:
	if dead:
		return
	# 보스는 광선과 탄막을 동시에 준비할 수 있어 공격마다 따로 판정한다.
	if charge_state in [1, 2]:
		cues.append(_path_windup(screen, camera, WarningSource.CHARGE))
	if beam_charge >= 0.0:
		cues.append(_path_windup(screen, camera, WarningSource.BEAM))
	if _volley_time >= 0.0:
		cues.append(_path_windup(screen, camera, WarningSource.VOLLEY, local_window))
	# 두 곳에서 발사하는 탄막과 낙하탄은 실제 발사 위치별로 엄폐 여부를 판정한다.
	for i in range(0, _special_paths.size(), 2):
		var origin := _special_paths[i]
		var point := camera * origin
		var on_screen := screen.has_point(point)
		var impact := ORB_SCRIPT.incoming_after_launch(origin, _special_paths[i + 1], player, manager, _special_time, local_window if on_screen else INF)
		if is_finite(impact):
			var attack := "낙하탄" if _special_attack == "낙하탄" else "탄막"
			cues.append({"point": point, "seconds": impact, "attack": attack, "on_screen": on_screen})
	if spiral_left > 0:
		var start := global_position + SPIRAL_OFFSET
		var visible_start := screen.has_point(camera * start)
		# 발사가 시작된 뒤에도 다음 네 발을 추적하고 이미 발사한 탄은 투사체가 판정한다.
		for i in mini(4, spiral_left):
			var velocity := Vector2.from_angle(spiral_angle + SPIRAL_STEP * i) * SPIRAL_SPEED
			var delay := spiral_timer + SPIRAL_INTERVAL * i
			var impact := ORB_SCRIPT.incoming_after_launch(start, velocity, player, manager, delay, local_window if visible_start else INF)
			if is_finite(impact):
				cues.append({"point": camera * start, "seconds": impact, "attack": "나선탄", "on_screen": visible_start})


func chapter_skill_hint() -> String:
	# 다른 공격이 끝나야 시전할 수 있어 재사용 대기시간을 피격 초읽기로 표시하지 않는다.
	if not chapter_boss or chapter_skill.is_empty():
		return ""
	if chapter_skill_cd > 3.0:
		return "%s · 대기 %d초" % [chapter_skill["name"], ceili(chapter_skill_cd)]
	var action := "탄 사이로"
	match String(chapter_skill["type"]):
		"fan":
			action = "옆으로 대시"
		"rain", "grave":
			action = "낙하선 피하기"
		"chrono":
			action = "느린 탄 주의"
		"mirror":
			action = "중앙 피하기"
		"beam":
			action = "광선 피하기"
		"slam", "heart":
			action = "원 밖으로"
		"summon":
			action = "+ 안에서 차단"
	return "%s 준비 · %s" % [chapter_skill["name"], action]


func attack_warning() -> Dictionary:
	var soonest := INF
	var attack := ""
	var source := WarningSource.VOLLEY
	if _volley_time >= 0.0:
		soonest = _volley_time
		attack = "산성탄" if _volley_acid else "원형 탄막"
	if _blink_time >= 0.0 and _blink_time < soonest:
		soonest = _blink_time
		attack = "순간이동"
		source = WarningSource.BLINK
	if _spiral_warning and spiral_timer < soonest:
		soonest = spiral_timer
		attack = "나선 탄막"
		source = WarningSource.SPIRAL
	if _special_time >= 0.0 and _special_time < soonest:
		soonest = _special_time
		attack = _special_attack
		source = WarningSource.SPECIAL
	if beam_charge >= 0.0 and beam_charge < soonest:
		soonest = beam_charge
		attack = "광선"
		source = WarningSource.BEAM
	if slam_charge >= 0.0 and slam_charge < soonest:
		soonest = slam_charge
		attack = area_threat_name()
		source = WarningSource.AREA
	if charge_state == 1 and charge_time < soonest:
		soonest = charge_time
		attack = "돌진"
		source = WarningSource.CHARGE
	elif charge_state == 2:
		var impact := _charge_impact_time(0.0)
		if impact < soonest:
			soonest = impact
			attack = "돌진 중"
			source = WarningSource.CHARGE
	if attack.is_empty():
		# 연사 중에는 짧은 발사 간격 대신 남은 탄 수를 표시하고 다른 공격 예고를 우선한다.
		if spiral_left > 0:
			return {"seconds": spiral_timer, "text": "나선 탄막 · 시계 방향 · %d발 남음" % spiral_left}
		return {}
	var hint := ""
	if source == WarningSource.BLINK:
		hint = _warning_origin(_blink_target)
	elif source == WarningSource.SPIRAL:
		hint = "시계 방향" if spiral_left > 1 else "마지막 탄"
	elif source == WarningSource.AREA:
		var reach := PULSE_RADIUS if _pulse_warning else SLAM_RADIUS
		hint = "범위 밖"
		if manager.player_in_damage_area(slam_pos, reach):
			hint = "무적 중" if player.invuln > soonest else "범위 안"
	elif source == WarningSource.BEAM:
		if _chapter_beam:
			attack = String(chapter_skill["name"]) + " 광선"
		var width := _beam_width(_beam_visual(beam_style))
		hint = "범위 밖"
		if _beam_hits_player(global_position + Vector2(0, -12), beam_end, width):
			hint = "무적 중" if player.invuln > soonest else "엄폐 관통"
	elif source == WarningSource.SPECIAL:
		if attack == "낙하탄":
			hint = "상공"
		elif _special_paths[0] != _special_paths[-2]:
			hint = "두 지점"
		else:
			hint = _warning_origin(_special_paths[0])
		if _chapter_orbs:
			attack = String(chapter_skill["name"])
	elif source == WarningSource.CHARGE:
		hint = "충돌 예상" if charge_state == 2 else ("경로 안" if _charge_threatens_player() else "경로 밖")
	elif boss:
		hint = "옆으로 회피" if _volley_acid else "틈으로 이동"
	else:
		hint = _warning_origin(_volley_origin)
	return {"seconds": soonest, "text": "%s · %s  %.1f초" % [attack, hint, ceilf(soonest * 10.0) / 10.0]}


func _prepare_volley(acid: bool) -> void:
	# 예고가 시작된 뒤에는 이동해도 발사 지점과 조준 방향이 바뀌지 않는다.
	_volley_acid = acid
	# 예고 도중 폭주해도 발사 수는 다음 패턴부터 바꾼다.
	if boss:
		if acid:
			_volley_shots = 7 if enraged else 5
		elif boss_style == "ship":
			_volley_shots = 18 if enraged else 14
		else:
			var onboarding := Game.mode == "campaign" and Game.difficulty_id in ["moon", "normal"] \
					and GameData.stage_number(Game.stage_id) <= 3
			_volley_shots = 12 if enraged else (8 if onboarding else 10)
	if behavior == "spitter":
		_volley_angle = global_position.angle_to_point(player.global_position + Vector2(0, -10))
		_volley_origin = global_position + Vector2.from_angle(_volley_angle) * 12.0
	else:
		_volley_origin = global_position + Vector2(0, -20 if acid else -10)
		_volley_angle = _volley_origin.angle_to_point(player.global_position + Vector2(0, -10)) if acid else age * 0.3
	_volley_time = VOLLEY_WINDUP
	if behavior == "spitter" and not boss and not miniboss:
		# 관리자가 먼저 처리된 프레임의 경과 시간을 예고에서 차감하지 않는다.
		_volley_warning_pending = true
	else:
		_warn_volley()


func _warn_volley() -> void:
	_play_warning("산성탄" if _volley_acid or behavior == "spitter" else "일제 사격", _volley_origin.x - player.global_position.x)


func _volley_count() -> int:
	if behavior == "spitter":
		return 3 if elite else 2
	if _volley_shots > 0:
		return _volley_shots
	return 7 if _volley_acid else (18 if boss_style == "ship" else 12)


func _volley_direction(index: int) -> Vector2:
	var count := _volley_count()
	var offset := TAU * index / count
	if _volley_acid:
		var spread := 7.0 if behavior == "spitter" else 11.0
		offset = deg_to_rad(spread) * (index - (count - 1) * 0.5)
	return Vector2.from_angle(_volley_angle + offset)


func _volley_color() -> Color:
	return Color(0.55, 1.0, 0.6) if _volley_acid else Color(0.8, 0.45, 1.0)


func _volley_speed() -> float:
	if behavior == "spitter":
		return 205.0
	return 215.0 if _volley_acid else (165.0 if boss_style == "ship" else 135.0)


func _fire_volley() -> void:
	var velocity := _volley_speed()
	if behavior == "spitter":
		for i in _volley_count():
			manager.spawn_enemy_orb(_volley_origin, _volley_direction(i) * velocity, damage * GameData.ACID_DAMAGE, "acid", display_name, "산성탄")
		FX.muzzle(_volley_origin, _volley_angle, color)
		FX.particles(_volley_origin, "star", color, 3, 0.3, 20, 60, 0.2, 180, Vector2.ZERO, true)
		_attack_sound("shoot", _volley_origin, 0.72, -10.0)
		return
	for i in _volley_count():
		manager.spawn_enemy_orb(_volley_origin, _volley_direction(i) * velocity, damage * GameData.VOLLEY_DAMAGE,
			"acid" if _volley_acid else "orb", display_name, "산성탄" if _volley_acid else "원형 탄막")
	FX.ring(_volley_origin, _volley_color(), 70.0 if _volley_acid else 80.0, 0.3)
	FX.particles(_volley_origin, "star", _volley_color(), 12, 0.4, 40, 120, 0.3, 180, Vector2.ZERO, true, 250)
	if _volley_acid:
		_attack_sound("shoot", _volley_origin, 0.65, -6.0)
		FX.shake(1.5, 0.15)
	else:
		_attack_sound("pulse", _volley_origin, 0.7, -8.0)
		FX.shake(1.8, 0.18)


func _start_slam() -> void:
	slam_pos = player.global_position + GameData.PLAYER_PROJECTILE_TARGET
	_pulse_warning = false
	slam_charge = SLAM_TIME
	slam_cd = 5.2 if not enraged else 3.8
	FX.float_text(slam_pos, area_threat_name() + "!", Color(0.6, 1.0, 0.6), 22)
	_play_warning("내려찍기", 0.0)


func _fire_slam() -> void:
	var overrun := -slam_charge
	slam_charge = -1.0
	_attack_sound("pulse", slam_pos, 0.52, -6.0)
	var source := area_threat_name()
	_chapter_area = false
	manager.player_damage_area(slam_pos, SLAM_RADIUS, damage * GameData.SLAM_DAMAGE, display_name, source, overrun)
	FX.explosion(slam_pos, Color(0.55, 1.0, 0.6), 1.1)
	FX.shake(7.0, 0.4)


func _boss_summon() -> void:
	var count := 5 if enraged else 4
	var summon_kinds := ["drone", "grey"]
	var chapter_id := GameData.chapter_of(Game.stage_id)
	if GameData.NEW_STAGE_ENEMIES.has(chapter_id):
		summon_kinds = GameData.NEW_STAGE_ENEMIES[chapter_id]
	elif boss_style == "queen":
		summon_kinds = ["spitter", "bomber"]
	elif boss_style == "ship":
		summon_kinds = ["phase", "sentinel", "splitter"]
	_prepare_summons(summon_kinds, count, 110.0)


func _summon_reach(body: float) -> float:
	return body + player.radius + 12.0


func _summon_blocked(point: Vector2, body: float) -> bool:
	var reach := _summon_reach(body)
	return point.distance_squared_to(player.global_position) < reach * reach


func summon_hint() -> String:
	if _summons.is_empty():
		return ""
	var hint := "+ 안에 서면 차단"
	for entry in _summons:
		if _summon_blocked(entry.point, entry.body):
			hint = "× 차단 중"
			break
	return "소환 · %s %.1f초" % [hint, ceilf(_summon_left * 10.0) / 10.0]


func _prepare_summons(kinds: Array, count: int, distance: float) -> void:
	var start := randf() * TAU
	for i in count:
		var id := String(kinds[i % kinds.size()])
		var body := float(GameData.enemy_data(id)["radius"])
		for attempt in 12:
			var angle := start + TAU * (float(i) / count + float(attempt) / 12.0)
			var point := global_position + Vector2.from_angle(angle) * distance
			if _summon_blocked(point, body) or not manager.summon_space_free(point, body):
				continue
			var crowded := false
			for other in _summons:
				if point.distance_to(other.point) < body + other.body + 6.0:
					crowded = true
					break
			if not crowded:
				_summons.append({"kind": id, "point": point, "body": body})
				break
	if _summons.is_empty():
		return
	_summon_left = SUMMON_WINDUP
	FX.ring(global_position, color, distance, SUMMON_WINDUP)
	_play_warning("적 소환", global_position.x - player.global_position.x)


func _restore_summons(state: Dictionary) -> void:
	var entries = state.get("summons")
	var delay = state.get("summon_left")
	if not entries is Array or not delay is float or not is_finite(delay) or delay <= 0.0:
		return
	_summon_left = minf(delay, SUMMON_WINDUP)
	for entry in entries.slice(0, 5):
		if not entry is Dictionary:
			continue
		var id = entry.get("kind")
		var point = entry.get("point")
		if not id is String or not GameData.enemy_exists(id) or not point is Vector2 or not point.is_finite():
			continue
		var stats := GameData.enemy_data(id)
		if not stats.get("boss", false) and not stats.get("mini_boss", false):
			_summons.append({"kind": id, "point": point, "body": float(stats.radius)})


func _release_summons() -> void:
	# 예고한 자리에 달곰이 들어왔다면 다른 곳에서 기습하지 않고 해당 소환만 취소한다.
	var blocked := 0
	for entry in _summons:
		var point: Vector2 = entry.point
		if not manager.summon_space_free(point, entry.body):
			continue
		if _summon_blocked(point, entry.body):
			blocked += 1
			continue
		manager.spawn_minion(entry.kind, point)
		FX.particles(point, "star", color, 8, 0.5, 30, 110, 0.28, 180, Vector2.ZERO, true)
	_summons.clear()
	if blocked > 0:
		player.summons_blocked += blocked
		var notice := "소환 차단" if blocked == 1 else "소환 차단 ×%d" % blocked
		FX.float_text(player.global_position + Vector2(0, -52), notice, Color("75ffca"), 18)


func _beam_visual(style: String) -> Dictionary:
	match style:
		"sentinel":
			return {"glow": Color(1.0, 0.35, 0.2, 0.14), "core": Color(1.0, 0.75, 0.5, 0.85),
				"width": 16.0, "core_width": 3.0}
		"mirror":
			return {"glow": Color(0.55, 0.9, 1.0, 0.14), "core": Color(0.85, 0.98, 1.0, 0.9),
				"width": 24.0, "core_width": 4.0}
		"chrono":
			return {"glow": Color(1.0, 0.78, 0.35, 0.15), "core": Color(1.0, 0.94, 0.68, 0.9),
				"width": 22.0, "core_width": 4.0}
		"grave":
			return {"glow": Color(0.65, 0.45, 1.0, 0.16), "core": Color(0.86, 0.72, 1.0, 0.9),
				"width": 28.0, "core_width": 5.0}
		"heart":
			return {"glow": Color(1.0, 0.35, 0.5, 0.16), "core": Color(1.0, 0.7, 0.78, 0.9),
				"width": 26.0, "core_width": 5.0}
		"genesis":
			return {"glow": Color(1.0, 0.9, 0.55, 0.18), "core": Color(1.0, 0.99, 0.88, 0.95),
				"width": 32.0, "core_width": 6.0}
	return {"glow": Color(1.0, 0.15, 0.35, 0.16), "core": Color(1.0, 0.55, 0.65, 0.85),
		"width": 22.0, "core_width": 4.0}


func _beam_width(vis: Dictionary) -> float:
	return float(vis["width"]) * (2.1 if boss else 1.9)


func _start_beam(style: String = "ship") -> void:
	if beam_charge >= 0.0:
		return
	beam_style = style
	beam_charge = BEAM_WINDUP
	beam_end = player.global_position + GameData.PLAYER_PROJECTILE_TARGET
	_build_beam_lines()
	_play_beam_warning()


func _play_beam_warning() -> void:
	_play_warning("감시자 광선" if beam_style == "sentinel" else "보스 광선", global_position.x - player.global_position.x)
	if boss:
		FX.float_text(global_position, "빔 충전!", Color(1.0, 0.4, 0.45), 22)


func _build_beam_lines() -> void:
	var vis := _beam_visual(beam_style)
	var col: Color = vis["glow"]
	var col2: Color = vis["core"]
	var w1 := _beam_width(vis)
	var w2 := float(vis["core_width"])
	if Settings.high_contrast_enabled():
		w2 *= 1.5
		col = Color(1, 1, 1, 0.95)
		col2 = Color(1, 1, 1, 1)
	beam_line = Line2D.new()
	beam_line.width = w1
	beam_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	beam_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	beam_line.z_as_relative = false
	beam_line.z_index = 19
	beam_line.top_level = true
	beam_line.default_color = col
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	beam_line.material = mat
	FX.fx_root.add_child(beam_line)
	beam_line2 = Line2D.new()
	beam_line2.width = w2
	beam_line2.z_as_relative = false
	beam_line2.z_index = 20
	beam_line2.top_level = true
	beam_line2.default_color = col2
	beam_line2.material = mat
	FX.fx_root.add_child(beam_line2)
	_update_beam()


func _update_beam() -> void:
	if beam_line == null or not is_instance_valid(beam_line):
		return
	var start := global_position + Vector2(0, -12)
	beam_line.clear_points()
	beam_line.add_point(start)
	beam_line.add_point(beam_end)
	beam_line2.clear_points()
	beam_line2.add_point(start)
	beam_line2.add_point(beam_end)
	var progress := clampf(1.0 - beam_charge / BEAM_WINDUP, 0.0, 1.0)
	var vis := _beam_visual(beam_style)
	var glow: Color = vis["glow"]
	var core: Color = vis["core"]
	if Settings.high_contrast_enabled():
		glow = Color(1.0, 0.48, 0.12)
		core = Color.WHITE
	beam_line.default_color = Color(glow, 0.15 + 0.32 * progress)
	beam_line2.default_color = Color(core, 0.6 + 0.4 * progress)


func _beam_hit_radius(width: float) -> float:
	return width * 0.5 + 12.0


func _beam_hits_player(start: Vector2, end: Vector2, width: float, overrun := 0.0) -> bool:
	if not is_instance_valid(player):
		return false
	var target: Vector2 = player.position_at_hit(overrun) + GameData.PLAYER_PROJECTILE_TARGET
	var closest := Geometry2D.get_closest_point_to_segment(target, start, end)
	return target.distance_to(closest) < _beam_hit_radius(width)


func _fire_beam() -> void:
	var overrun := -beam_charge
	var start := global_position + Vector2(0, -12)
	var end := beam_end
	if beam_line != null and is_instance_valid(beam_line):
		beam_line.queue_free()
	if beam_line2 != null and is_instance_valid(beam_line2):
		beam_line2.queue_free()
	beam_line = null
	beam_line2 = null
	beam_charge = -1.0
	if boss:
		boss_beam_cd = 8.0 if not enraged else 5.5
	else:
		beam_cd = 3.4
	var vis := _beam_visual(beam_style)
	var width := _beam_width(vis)
	var col: Color = vis["core"]
	if Settings.high_contrast_enabled():
		col = Color(1, 1, 1, 1)
	var source := String(chapter_skill["name"]) + " 광선" if _chapter_beam else "광선"
	_chapter_beam = false
	if _beam_hits_player(start, end, width, overrun) and not player.protected_at_hit(overrun):
		player.take_damage(damage * (GameData.BOSS_BEAM_DAMAGE if boss else GameData.BEAM_DAMAGE), display_name, source, start - end)
	FX.laser_fx(start, end, col, width)
	_attack_sound("laser", start, 0.62 if boss else 1.0, -1.0)
	FX.flash(col, 0.16, 0.3)
	FX.shake(6.0, 0.3)


# ---------------------------------------------------------------- status
func _update_statuses(delta: float) -> void:
	synergy_cd = maxf(0.0, synergy_cd - delta)
	vulnerable = maxf(0.0, vulnerable - delta)
	var burning := minf(delta, float(status_times["fire"]))
	var frozen := float(status_times["frost"])
	for key in status_times.keys():
		status_times[key] = maxf(0.0, float(status_times[key]) - delta)
	# 냉기가 프레임 도중 풀리면 실제 이동 구간에서 감속된 시간만 반영한다.
	var movement_time := minf(delta, charge_time) if charge_state == 2 else delta
	var slowed_fraction := minf(frozen, movement_time) / movement_time if movement_time > 0.0 else float(frozen > 0.0)
	speed = base_speed * (1.0 - FROST_SLOW * slowed_fraction)
	if burning <= 0.0:
		return
	# 연속 적중은 지속 시간만 갱신하고, 실제로 불탄 시간만큼 피해를 모은다.
	burn_tick -= burning
	var expired := float(status_times["fire"]) <= 0.0
	if burn_tick > 0.0 and not is_zero_approx(burn_tick) and not expired:
		_burn_pending += burn_dps * burning
		return
	# 지나간 주기만 정산하고 다음 주기의 피해는 현재 위력으로 적립한다. 종료 시 잔량은 모두 지급한다.
	var carry := 0.0 if expired else fposmod(maxf(0.0, -burn_tick), BURN_INTERVAL)
	if is_equal_approx(carry, BURN_INTERVAL):
		carry = 0.0
	var burn_damage := _burn_pending + burn_dps * (burning - carry)
	_burn_pending = burn_dps * carry
	burn_tick = BURN_INTERVAL - carry
	_apply_hp_loss(burn_damage, burn_weapon)
	FX.damage_number(global_position + Vector2(0, -height * visual_scale * 0.72),
		burn_damage, Color(1.0, 0.55, 0.28), false, boss or miniboss, false, get_instance_id(), true)
	if expired:
		burn_dps = 0.0
		burn_weapon = ""
	if hp <= 0.0:
		_die()


func apply_element(element: String, source_pos: Vector2, base_damage: float, weapon: String = "",
		synergy_base: float = -1.0) -> void:
	if not GameData.STATUS_COLORS.has(element):
		return
	var status_color: Color = GameData.status_color(element)
	var was_new := float(status_times.get(element, 0.0)) <= 0.0
	status_times[element] = 3.0
	if element == "fire":
		var incoming := maxf(2.0, base_damage * 0.08)
		if incoming >= burn_dps:
			burn_dps = incoming
			burn_weapon = weapon
		if was_new:
			burn_tick = BURN_INTERVAL
	elif element == "void":
		vulnerable = maxf(vulnerable, 3.0)
	if was_new:
		FX.ring(global_position, status_color, radius + 20.0, 0.24)
		FX.particles(global_position + Vector2(0, -height * visual_scale * 0.45), "star",
			status_color, 4, 0.3, 28, 80, 0.22, 150, Vector2.ZERO, true)
	if synergy_cd > 0.0:
		return
	# 같은 적에게 여러 속성이 남아 있으면 이번 공격과 조합 가능한 최고 배율 하나만 쓴다.
	var best: Dictionary = {}
	for key in status_times:
		if key == element or float(status_times[key]) <= 0.0:
			continue
		var combo := GameData.status_synergy(element, key)
		if not combo.is_empty() and (best.is_empty() or combo["mult"] > best["mult"]):
			best = combo
	if not best.is_empty():
		synergy_cd = GameData.SYNERGY_COOLDOWN
		_trigger_synergy(best, synergy_base if synergy_base >= 0.0 else base_damage)


func _trigger_synergy(syn: Dictionary, base_damage: float) -> void:
	var syn_color: Color = syn["color"]
	var syn_radius := float(syn["radius"])
	FX.ring(global_position, syn_color, syn_radius, 0.36)
	FX.float_text(global_position + Vector2(0, -height * visual_scale - 22.0),
		String(syn["name"]), syn_color, 16)
	FX.particles(global_position + Vector2(0, -height * visual_scale * 0.4), "star",
		syn_color, 10, 0.45, 45, 150, 0.28, 180, Vector2.ZERO, true)
	Audio.play("pulse", 0.9, -6.0)
	if manager != null and manager.player != null and is_instance_valid(manager.player):
		# 폭발 한 번에 여러 적이 맞아도 발동은 한 번, 피해는 실제로 줄어든 체력만 집계한다.
		var before := float(manager.player.weapon_damage.get("synergy", 0.0))
		manager.damage_synergy(global_position, syn_radius, maxf(1.0, base_damage) * float(syn["mult"]))
		var dealt := float(manager.player.weapon_damage.get("synergy", 0.0)) - before
		manager.player.record_synergy(GameData.synergy_key(syn), dealt)


# ---------------------------------------------------------------- damage
func _apply_hp_loss(amount: float, weapon: String) -> void:
	if weapon != "" and hp > 0.0 and is_instance_valid(player):
		var loss := minf(hp, amount)
		player.weapon_damage[weapon] = float(player.weapon_damage.get(weapon, 0.0)) + loss
		if loss > 0.0 and GameData.WEAPONS.has(weapon):
			# 최초로 체력을 소진한 타격만 귀속한다. 화상과 연계의 후속 타격은 중복 집계하지 않는다.
			if amount >= hp:
				player.weapon_kills[weapon] = int(player.weapon_kills.get(weapon, 0)) + 1
			if not player.target_damage.has(weapon):
				player.target_damage[weapon] = {"boss": 0.0, "normal": 0.0}
			var group := "boss" if boss or miniboss else "normal"
			player.target_damage[weapon][group] += loss
	hp -= amount
	if boss and not enraged and hp > 0.0 and hp < max_hp * GameData.BOSS_ENRAGE_RATIO:
		enraged = true
		# 폭주 진입 때만 첫 공격을 앞당기고 이후에는 보스별 폭주 주기를 따른다.
		boss_orb_cd = minf(boss_orb_cd, 1.6)
		boss_summon_cd = minf(boss_summon_cd, 5.0)
		FX.grade(Color(0.9, 0.25, 0.35), 0.28, 3.0)
		FX.shake(8.0, 0.6)
		Game.warning.emit("%s · 폭주!" % display_name, 2.6)
		Audio.play("boss", 1.3, -5.0)


func incoming_damage(amount: float) -> float:
	return amount * (1.25 if vulnerable > 0.0 else 1.0)


func take_damage(amount: float, crit: bool, source_pos: Vector2, knock: float = 90.0,
		element: String = "", weapon: String = "") -> void:
	if dead or not targetable:
		return
	var final_damage := incoming_damage(amount)
	_apply_hp_loss(final_damage, weapon)
	flash = 0.08
	var above := global_position + Vector2(0, -height * visual_scale * 0.72)
	FX.damage_number(above, final_damage, Color(0.97, 0.95, 0.9), crit, boss or miniboss, false, get_instance_id())
	var direction := source_pos.direction_to(global_position)
	var mastery := 0
	var tint := color
	if GameData.WEAPONS.has(weapon):
		player.note_weapon_hit(global_position)
		mastery = int(player.weapon_mastery.get(weapon, 0))
		if mastery > 0:
			tint = GameData.WEAPONS[weapon].color
	if manager.field_effects_visible(global_position):
		FX.hit(global_position + Vector2(0, -height * visual_scale * 0.4), tint, crit,
				final_damage, direction, mastery)
	if element != "":
		# 화상은 실제 적중 피해를 쓰고, 연계는 폭발에 맞은 적마다 취약을 적용한다.
		apply_element(element, source_pos, final_damage, weapon, amount)
		if dead:
			return
	if boss:
		knockback += direction * knock * 0.06
		FX.shake(1.2, 0.08)
	elif miniboss:
		knockback += direction * knock * 0.18
		FX.shake(1.8, 0.1)
	else:
		var k := 0.35 if behavior == "brute" else 1.0
		knockback += direction * knock * k * (1.25 if crit else 1.0)
	if hp <= 0.0:
		_die()


func _explode(overrun: float) -> void:
	if dead or exploded:
		return
	exploded = true
	dead = true
	manager.on_enemy_died(self)
	Game.add_kill(kind)
	manager.player_damage_area(global_position, BLAST_RADIUS, damage * GameData.BLAST_DAMAGE, display_name, "자폭", overrun)
	manager.damage_obstacles_circle(global_position, BLAST_RADIUS, damage * GameData.BLAST_DAMAGE)
	FX.explosion(global_position, Color(1.0, 0.6, 0.25), 1.0)
	Audio.play("kill", 0.75, -2.0)
	Audio.play("pulse", 0.55, -6.0)
	manager.drop_xp(global_position, xp_value, false)
	if randf() < 0.025:
		manager.drop_heart(global_position)
	queue_free()


func _die() -> void:
	if dead:
		return
	dead = true
	Game.add_kill(kind)
	if beam_line != null and is_instance_valid(beam_line):
		beam_line.queue_free()
	if beam_line2 != null and is_instance_valid(beam_line2):
		beam_line2.queue_free()
	if boss:
		if not Game.is_endless():
			Game.warning.emit("%s 격추!" % display_name, 3.0)
		FX.boss_death(global_position)
		Audio.play("boss", 0.7, 0.0)
		if Game.is_endless():
			manager.drop_boss_rewards(global_position, xp_value, false)
		manager.on_boss_died(self)
	elif miniboss:
		manager.on_miniboss_died(self)
		Game.warning.emit("%s 격파!" % display_name, 3.2)
		FX.enemy_death(global_position, color, true)
		FX.explosion(global_position, color, 1.3)
		FX.flash(color, 0.2, 0.4)
		FX.shake(9.0, 0.6)
		FX.speed_lines(0.5, color)
		Audio.play("boss", 0.85, -2.0)
		manager.drop_boss_rewards(global_position, xp_value, true)
	else:
		manager.on_enemy_died(self)
		if behavior == "splitter":
			manager.spawn_bloblings(global_position)
		FX.enemy_death(global_position + Vector2(0, -height * 0.25), color, elite)
		Audio.play("kill", randf_range(0.9, 1.15), -5.0)
		var total := xp_value
		if total >= 10:
			var gems := mini(6, 2 + int(total / 4))
			var per_gem := floori(float(total) / gems)
			var remainder := total % gems
			for i in gems:
				var a := TAU * float(i) / float(gems) + randf() * 0.4
				manager.drop_xp(global_position + Vector2.from_angle(a) * 12.0, per_gem + int(i < remainder), false)
		else:
			manager.drop_xp(global_position, total, false)
		if elite:
			manager.drop_heart(global_position + Vector2(0, 6))
		elif randf() < 0.025:
			manager.drop_heart(global_position)
	queue_free()
