extends Node2D

## 동료의 전투 수치는 CompanionData에서 가져온다.

const CAST_TIME := 0.22
const FOLLOW_RADIUS := 49.0
const MAX_LAG := 10.0

var player
var manager
var level := 1
var companion_id := "star"
var data: Dictionary = {}
var _timer := 0.8
var _bob := 0.0
var _walk_phase := 0.0
var _facing := Vector2.DOWN
var _sector := 0
var _sprite: Sprite2D
var _body_material := CanvasItemMaterial.new()
var _face := CharacterData.Face.REST
var _healing := false
var _cast_left := 0.0
var _cast_dir := Vector2.DOWN


func setup(player_ref, manager_ref, companion_level: int, id: String = "star") -> void:
	player = player_ref
	manager = manager_ref
	level = maxi(1, companion_level)
	companion_id = id
	data = CompanionData.get_companion(id)
	_timer = 0.8
	_bob = randf() * TAU
	_sprite = Sprite2D.new()
	_sprite.texture = load(String(data.get("sheet", "res://assets/art/char/friend_star.png")))
	_sprite.hframes = 4
	_sprite.vframes = 5
	_sprite.frame = 0
	_sprite.scale = Vector2(0.72, 0.72)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_body_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sprite.material = _body_material
	add_child(_sprite)
	if data["kind"] == "heal":
		var moon := Sprite2D.new()
		moon.texture = load(data["icon"])
		moon.scale = Vector2.ONE * 0.5
		moon.position = Vector2(0, -25)
		# 얼굴 표정 셰이더가 달 장식에 적용되지 않도록 분리한다.
		moon.material = _body_material
		moon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.add_child(moon)
	z_index = 8
	if player != null and is_instance_valid(player):
		global_position = _follow_target()


func _follow_target() -> Vector2:
	# 화면 크기에 따라 공격 사거리가 달라지지 않도록 전장 좌표에서 달곰의 발치로 돌아간다.
	var center: Vector2 = player.global_position + Vector2(0, -18)
	var left_gap := center.x + GameData.ARENA_HALF
	var turn := 1.0 - smoothstep(64.0, 224.0, left_gap)
	var angle := lerpf(PI + 0.34, -0.34, turn)
	var limit := Vector2.ONE * GameData.ARENA_HALF
	return (center + Vector2.from_angle(angle) * FOLLOW_RADIUS).clamp(-limit, limit)


func _follow_position(target: Vector2, position_before: Vector2) -> Vector2:
	# 대시와 복귀 직후에도 동료가 달곰의 몸을 가로지르지 않게 추적 거리를 제한한다.
	var point := target + (position_before - target).limit_length(MAX_LAG)
	var limit := Vector2.ONE * GameData.ARENA_HALF
	return point.clamp(-limit, limit)


func run_state() -> Dictionary:
	return {
		"id": companion_id, "level": level, "timer": _timer, "bob": _bob,
		"cast_left": _cast_left, "cast_dir": _cast_dir,
		"healing": _healing and _cast_left > 0.0,
		"offset": global_position - player.global_position,
	}


func restore_run_state(state: Dictionary) -> void:
	# 이전 저장이나 동료 교체 시에도 복귀한 달곰 옆에서 시작한다.
	global_position = _follow_target()
	if state.get("id") != companion_id:
		return
	var interval := CompanionData.attack_interval(data, level)
	var saved_level := int(state.get("level", level))
	var remaining := float(state.get("timer", _timer))
	if saved_level > 0 and saved_level < level:
		remaining *= interval / CompanionData.attack_interval(data, saved_level)
	_timer = clampf(remaining, 0.0, maxf(0.8, interval))
	_bob = float(state.get("bob", _bob))
	var facing = state.get("cast_dir")
	if facing is Vector2 and facing.is_finite():
		_cast_dir = facing.normalized()
		_cast_left = clampf(float(state.get("cast_left", 0.0)), 0.0, CAST_TIME)
		_healing = state.get("healing", false) == true
	var offset = state.get("offset")
	if offset is Vector2 and offset.is_finite():
		global_position = _follow_position(global_position, player.global_position + offset)
	_animate(Vector2.ZERO, Settings.animation_scale_value())


func _process(delta: float) -> void:
	if not Game.running or player == null or not is_instance_valid(player) or player.dead:
		visible = false
		return
	visible = true
	_bob += delta * 3.0
	var motion := Settings.animation_scale_value()
	var target_pos := _follow_target()
	var previous := global_position
	global_position = _follow_position(target_pos, global_position.lerp(target_pos, 1.0 - exp(-delta * 6.0)))
	_cast_left = maxf(0.0, _cast_left - delta)
	_timer -= delta
	if _timer <= 0.0:
		var interval := CompanionData.attack_interval(data, level)
		_timer = interval + _timer if _timer > -interval else interval
		_fire()
	# 실제 이동량으로 발을 바꾼다. 추적이 끝날 때 남는 미세한 이동은 정지로 본다.
	var travel := global_position - previous
	var distance := travel.length()
	if distance > 8.0 * delta:
		# 대시로 동료가 크게 따라붙을 때도 보행 프레임이 한꺼번에 넘어가지 않게 한다.
		var steps := minf(distance / (Player.WALK_FRAME_DISTANCE * _sprite.scale.x), 14.0 * delta)
		_walk_phase = fposmod(_walk_phase + steps * motion, 4.0)
		_animate(travel / distance, motion)
	else:
		_walk_phase = 0.0
		_animate(Vector2.ZERO, motion)


func _animate(travel: Vector2, motion: float) -> void:
	var moving := not travel.is_zero_approx()
	var facing: Vector2 = travel if moving else player.look_dir
	var frame := roundi(_walk_phase) % 4 if moving and motion > 0.0 else 0
	# 둥실거리는 동작은 그림에만 적용해 모션 설정이 공격 대상 선택에 영향을 주지 않게 한다.
	var offset := Vector2(sin(_bob) * 2.0, cos(_bob * 1.3) * 3.0)
	if _cast_left > 0.0:
		facing = _cast_dir
		var phase := 1.0 - _cast_left / CAST_TIME
		offset -= facing * sin(phase * PI) * 5.0
		frame = (1 if phase < 0.5 else 3) if motion > 0.0 else 0
	# 이동 중에는 달곰과 같은 방향 경계 여유를 두고 기술 사용 시에는 표적을 바로 바라본다.
	if not facing.is_zero_approx() and (_cast_left > 0.0 or _facing.dot(facing) < cos(deg_to_rad(27.5))):
		_sector = roundi(Vector2.DOWN.angle_to(facing) / (PI * 0.25))
		_facing = Vector2.DOWN.rotated(_sector * PI * 0.25)
	var row := absi(_sector)
	_sprite.frame = row * 4 + frame
	_sprite.flip_h = _sector > 0 and row < 4
	_sprite.position = (offset * motion).round()
	var face := CharacterData.Face.REST
	if motion > 0.0 and row < 3:
		if _cast_left > 0.0:
			if _healing:
				face = CharacterData.Face.SMILE
			elif companion_id in ["star", "ember"]:
				face = CharacterData.Face.SPARK
			else:
				face = CharacterData.Face.FOCUS
		elif not moving and fmod(_bob, 12.0) >= 11.64:
			face = CharacterData.Face.BLINK
	if face != _face:
		_face = face
		_sprite.material = _body_material if face == CharacterData.Face.REST else CharacterData.face_material(face)


func _face_cast(point: Vector2) -> void:
	_cast_dir = global_position.direction_to(point)
	_cast_left = CAST_TIME


func _fire() -> void:
	var kind := String(data["kind"])
	var tint: Color = data["color"]
	var healed := 0.0
	_healing = false
	if kind == "heal" and player.hp < player.max_hp:
		healed = player.heal(CompanionData.healing(level), true, "companion")
		if healed > 0.0:
			_healing = true
			_face_cast(player.global_position)
			FX.ring(player.global_position, tint, 54.0, 0.35)
			Audio.play("heal", 1.15, -14.0)
	if not is_instance_valid(manager):
		return
	# 2연타만 두 번째 표적이 필요하므로 전체 적을 정렬하지 않는다.
	var first = null
	var second = null
	var nearest := INF
	var next_nearest := INF
	for enemy in manager.query_circle(global_position, 380.0):
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance < nearest:
			second = first
			next_nearest = nearest
			first = enemy
			nearest = distance
		elif kind == "double" and distance < next_nearest:
			second = enemy
			next_nearest = distance
	if first == null:
		# 공격도 회복도 하지 않았다면 다음 행동 기회를 소모하지 않는다.
		if healed <= 0.0:
			_timer = 0.18
		return
	var base := CompanionData.base_damage(data, level)
	_face_cast(first.global_position)
	if kind == "aoe":
		var center: Vector2 = first.global_position
		manager.damage_circle(center, 62.0, base, 34.0, player, String(data["element"]), "companion")
		FX.explosion(center, tint, 0.55)
		FX.laser_fx(global_position, center + Vector2(0, -8), tint, 3.0)
		Audio.play("pulse", 1.3, -16.0)
		return
	manager.begin_attack()
	_hit(first, base, kind == "crit")
	if kind == "double" and is_instance_valid(second) and not second.dead:
		_hit(second, base, false)
	manager.finish_attack()
	match kind:
		"crit":
			Audio.play("shoot", 0.8, -12.0)
		"double":
			Audio.play("laser", 1.55, -17.0)
		"heal":
			Audio.play("shoot", 1.35, -21.0)
		_:
			Audio.play("laser", 1.35, -18.0)


func _hit(target, base: float, guaranteed: bool) -> void:
	# 그림자의 기본 피해에는 전용 확정 치명타 배율이 이미 들어 있다.
	var damage := base * float(player.damage_mult)
	var critical := guaranteed
	if not guaranteed:
		var roll: Dictionary = player.roll_damage(base)
		damage = float(roll["damage"])
		critical = bool(roll["crit"])
	var point: Vector2 = target.global_position + Vector2(0, -8)
	target.take_damage(damage, critical, global_position, 42.0 if guaranteed else 36.0,
		String(data["element"]), "companion")
	FX.laser_fx(global_position, point, data["color"], 4.0 if guaranteed else 3.0)
	FX.hit(point, data["color"], critical)
