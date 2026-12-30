extends Node2D

## Stage/difficulty-aware spawner, spatial hash and combat queries.

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const PROJECTILE_SCRIPT := preload("res://scripts/projectile.gd")
const PICKUP_SCRIPT := preload("res://scripts/pickup.gd")
const DESTRUCTIBLE_SCRIPT := preload("res://scripts/destructible.gd")
const CELL := 72.0
const MAX_ENEMIES := 340
const MAX_ENEMIES_MOBILE := 280
var _max_enemies := MAX_ENEMIES_MOBILE if OS.has_feature("mobile") else MAX_ENEMIES

var player
var actors: Node2D
var projectiles: Node2D
var _effect_view := Rect2()
var _effect_frame := -1
var pickups: Node2D
var _gem_group_timer := 0.0
var obstacles: Node2D
var enemies: Array[Node2D] = []
var obstacle_list: Array[Node2D] = []
const COVER_MARGIN := CELL * 0.5
const EMPTY_COVER := []
const EMPTY_CELL := []
var _cover_cells := {}
var grid := {}
var _grid_cells: Array = []
var _grid_margin := 0.0
var _pull_margin := 0.0
var spawn_timer := 1.0
var _spawn_fraction := 0.0
var boss_spawned := false
var _attack_depth := 0
var _victory_pending := false
var miniboss_spawned := {}
var _mini_ready_at := 0.0
var _grid_tick := 0
const ENDLESS_MINI_START := 160.0
const ENDLESS_MINI_INTERVAL := 75.0
const ENDLESS_BOSS_INTERVAL := 90.0
const WAVE_BREAK := 12.0
var _next_endless_boss := 0.0
var _next_endless_mini := ENDLESS_MINI_START
var _endless_mini_index := 0
var _spit_queue: Array[Node2D] = []
var _spit_delay := 0.0
var _rng := RandomNumberGenerator.new()


func _refresh_enemy_cap() -> void:
	var base := MAX_ENEMIES_MOBILE if OS.has_feature("mobile") else MAX_ENEMIES
	_max_enemies = Settings.enemy_cap(base)


func _ready() -> void:
	_refresh_enemy_cap()
	Settings.changed.connect(_refresh_enemy_cap)
	_rng.randomize()


func setup(p, actors_ref: Node2D, proj_ref: Node2D, pick_ref: Node2D,
		obstacles_ref: Node2D = null) -> void:
	player = p
	actors = actors_ref
	projectiles = proj_ref
	pickups = pick_ref
	obstacles = obstacles_ref
	_next_endless_boss = Game.stage_boss_time()


func encounter_state() -> Dictionary:
	# 실행마다 달라지는 객체 ID 대신 이번 저장 안에서만 쓰는 번호를 기록한다.
	var enemy_slots := {}
	var mobs := []
	for e in enemies:
		if not is_instance_valid(e) or e.dead or e.is_queued_for_deletion():
			continue
		if e == Game.boss:
			enemy_slots[e.get_instance_id()] = -1
		elif e == Game.miniboss:
			enemy_slots[e.get_instance_id()] = -2
		elif not e.boss and not e.miniboss:
			enemy_slots[e.get_instance_id()] = mobs.size()
			mobs.append(e.encounter_snapshot())
	var shots := []
	if projectiles != null:
		for shot in projectiles.get_children():
			if shot is PROJECTILE_SCRIPT and not shot.dead and not shot.is_queued_for_deletion():
				shots.append(shot.flight_state(enemy_slots))
	var drops := []
	if pickups != null:
		for drop in pickups.get_children():
			if drop is PICKUP_SCRIPT and not drop.dead and not drop.is_queued_for_deletion():
				drops.append(drop.save_drop_state())
	var cover := []
	for obj in obstacle_list:
		if is_instance_valid(obj) and not obj.dead and not obj.is_queued_for_deletion():
			# 문자열 키로 엄폐물을 구분해 적과 보스의 숫자 슬롯에 겹치지 않게 한다.
			enemy_slots[obj.get_instance_id()] = "cover_%d" % cover.size()
			cover.append({"kind": obj.kind, "position": obj.global_position, "hp": obj.hp})
	var weapons := {}
	for id in player.weapons:
		weapons[id] = player.weapons[id].battle_state(enemy_slots)
	return {
		"mobs": mobs, "shots": shots, "drops": drops, "cover": cover,
		"weapons": weapons,
		"rng_state": _rng.state,
		"spawn_timer": spawn_timer,
		"spawn_fraction": _spawn_fraction,
		"boss_at": _next_endless_boss,
		"mini_at": _next_endless_mini,
		"mini_index": _endless_mini_index,
		"scheduled_minis": miniboss_spawned.keys(),
		"mini_ready_at": _mini_ready_at,
	}


func restore_encounters(state: Dictionary) -> void:
	spawn_timer = clampf(float(state.get("spawn_timer", spawn_timer)), 0.0, 5.0)
	_spawn_fraction = clampf(float(state.get("spawn_fraction", 0.0)), 0.0, 1.0)
	miniboss_spawned.clear()
	var spawned = state.get("scheduled_minis")
	if spawned is Array:
		var schedule: Array = Game.stage_data().get("minibosses", [])
		for i in spawned:
			if i is int and i >= 0 and i < schedule.size() and float(schedule[i][0]) <= Game.time:
				miniboss_spawned[i] = true
	else:
		mark_passed_minibosses(Game.time)
	var ready_at = state.get("mini_ready_at", 0.0)
	if (ready_at is float or ready_at is int) and is_finite(float(ready_at)):
		_mini_ready_at = clampf(float(ready_at), 0.0, Game.time + WAVE_BREAK)
	if not Game.is_endless():
		return
	boss_spawned = Game.endless_boss_wave > 0 or is_instance_valid(Game.boss)
	# 예전 저장 파일은 경과 시간과 보스 회차로 다음 소환 시점을 추정한다.
	var first_boss := Game.stage_boss_time()
	var boss_at := first_boss + Game.endless_boss_wave * ENDLESS_BOSS_INTERVAL
	var mini_count := maxi(0, floori((Game.time - ENDLESS_MINI_START) / ENDLESS_MINI_INTERVAL) + 1)
	_endless_mini_index = maxi(0, int(state.get("mini_index", mini_count)))
	var mini_at := ENDLESS_MINI_START + _endless_mini_index * ENDLESS_MINI_INTERVAL
	_next_endless_boss = float(state.get("boss_at", maxf(boss_at, Game.time + WAVE_BREAK) if boss_spawned else first_boss))
	_next_endless_mini = float(state.get("mini_at", mini_at))


func _valid_field_entry(entry, moving: bool = false) -> bool:
	if not entry is Dictionary:
		return false
	var pos = entry.get("position")
	if not pos is Vector2 or not pos.is_finite():
		return false
	var velocity = entry.get("velocity")
	return not moving or (velocity is Vector2 and velocity.is_finite())


func restore_field(state: Dictionary) -> void:
	var slots := {}
	if is_instance_valid(Game.boss):
		slots[-1] = Game.boss
	if is_instance_valid(Game.miniboss):
		slots[-2] = Game.miniboss
	var mobs = state.get("mobs", [])
	if mobs is Array:
		for i in mini(mobs.size(), MAX_ENEMIES):
			var entry = mobs[i]
			if not _valid_field_entry(entry):
				continue
			var kind := String(entry.get("kind", ""))
			if not GameData.enemy_exists(kind):
				continue
			var data := GameData.enemy_data(kind)
			if data.get("boss", false) or data.get("mini_boss", false):
				continue
			var enemy = ENEMY_SCENE.instantiate()
			actors.add_child(enemy)
			enemy.global_position = entry["position"]
			enemy.setup(kind, self, bool(entry.get("elite", false)), true)
			enemy.restore_encounter(float(entry.get("hp_ratio", 1.0)), entry)
			enemies.append(enemy)
			slots[i] = enemy
	_rebuild_grid()
	var shots = state.get("shots", [])
	if shots is Array and projectiles != null:
		for entry in shots:
			if not _valid_field_entry(entry, true):
				continue
			var shot := PROJECTILE_SCRIPT.new()
			projectiles.add_child(shot)
			shot.restore_flight(entry, player, self, slots)
	var drops = state.get("drops", [])
	if drops is Array and pickups != null:
		for entry in drops:
			if not _valid_field_entry(entry, true) or entry.get("kind") not in ["xp", "heart"]:
				continue
			var drop := PICKUP_SCRIPT.new()
			pickups.add_child(drop)
			drop.setup(player, entry["position"], entry["kind"], maxi(1, int(entry.get("value", 1))), entry["velocity"])
			drop.restore_drop_state(entry)
	# 빈 배열은 전부 파괴한 전장이다. 기록이 없는 옛 저장만 새로 배치한다.
	var cover = state.get("cover")
	if cover is Array and obstacles != null:
		for i in cover.size():
			var entry = cover[i]
			if not _valid_field_entry(entry) or not GameData.DESTRUCTIBLES.has(entry.get("kind")):
				continue
			_spawn_obstacle(entry["kind"], entry["position"])
			var obj = obstacle_list.back()
			slots["cover_%d" % i] = obj
			obj.hp = clampf(float(entry.get("hp", obj.max_hp)), 0.001, obj.max_hp)
	else:
		spawn_stage_obstacles()
	var weapons = state.get("weapons")
	if weapons is Dictionary:
		for id in player.weapons:
			var entry = weapons.get(id)
			if entry is Dictionary and entry.get("id") == player.weapons[id].weapon_id():
				player.weapons[id].restore_battle(entry, slots)
	if state.get("rng_state") is int:
		_rng.state = state["rng_state"]


func _next_scheduled_mini(schedule: Array) -> int:
	var next := -1
	for i in schedule.size():
		if not miniboss_spawned.has(i) and (next < 0 or schedule[i][0] < schedule[next][0]):
			next = i
	return next


func next_boss_time() -> float:
	if not boss_spawned:
		return Game.stage_boss_time()
	if Game.is_endless() and not is_instance_valid(Game.boss):
		return _next_endless_boss
	return INF


func _mini_window_open(at: float, boss_at: float) -> bool:
	# 일반 전선의 최종전에는 밀린 중간 보스를 추가하지 않는다.
	if boss_spawned and not Game.is_endless():
		return false
	return at >= _mini_ready_at and at + WAVE_BREAK <= boss_at


func next_encounter() -> Dictionary:
	var at := next_boss_time()
	var mini := false
	if not is_instance_valid(Game.miniboss):
		var schedule: Array = Game.stage_data().get("minibosses", [])
		var next := _next_scheduled_mini(schedule)
		var mini_at := float(schedule[next][0]) if next >= 0 else INF
		if Game.is_endless() and not schedule.is_empty():
			mini_at = minf(mini_at, _next_endless_mini)
		mini_at = maxf(mini_at, _mini_ready_at)
		if is_finite(mini_at) and _mini_window_open(maxf(Game.time, mini_at), at):
			at = mini_at
			mini = true
	if not is_finite(at):
		return {}
	return {"at": at, "mini": mini}


func queue_spit(enemy: Node2D) -> void:
	_spit_queue.append(enemy)


func _advance_spitters(delta: float) -> void:
	_spit_delay = maxf(0.0, _spit_delay - delta)
	if _spit_delay > 0.0:
		return
	# 먼저 준비한 적부터 조준한다. 사망하거나 사정거리 밖으로 나간 적은 차례를 쓰지 않는다.
	while not _spit_queue.is_empty():
		var enemy = _spit_queue.pop_front()
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.begin_spit():
			continue
		# 난이도별 출현 간격을 따라가되 보스전에서는 다른 공격을 피할 여유를 더 준다.
		_spit_delay = 0.32 * float(Game.difficulty_data()["spawn"])
		if is_instance_valid(Game.boss) or is_instance_valid(Game.miniboss):
			_spit_delay *= 1.5
		break


func _process(delta: float) -> void:
	if not Game.running:
		return
	_advance_spitters(delta)
	_gem_group_timer -= delta
	if _gem_group_timer <= 0.0:
		_gem_group_timer = 2.0
		if pickups != null and pickups.get_child_count() >= 96 and is_instance_valid(player):
			_group_ground_gems()
	spawn_timer -= delta
	if not boss_spawned and Game.time >= Game.stage_boss_time():
		boss_spawned = true
		_spawn_boss()
	if Game.is_endless():
		if boss_spawned and (Game.boss == null or not is_instance_valid(Game.boss) or bool(Game.boss.get("dead"))) \
				and Game.time >= _next_endless_boss:
			_spawn_boss()
	# 저장 및 표시 대상인 중간 보스가 살아 있으면 다음 순서를 소비하지 않는다.
	if not is_instance_valid(Game.miniboss) and _mini_window_open(Game.time, next_boss_time()):
		var schedule: Array = Game.stage_data().get("minibosses", [])
		var next := _next_scheduled_mini(schedule)
		if next >= 0 and Game.time >= float(schedule[next][0]):
			_spawn_miniboss(String(schedule[next][1]))
			if is_instance_valid(Game.miniboss):
				miniboss_spawned[next] = true
		elif Game.is_endless() and not schedule.is_empty() and Game.time >= _next_endless_mini:
			_spawn_miniboss(String(schedule[_endless_mini_index % schedule.size()][1]))
			if is_instance_valid(Game.miniboss):
				_endless_mini_index += 1
				_next_endless_mini = Game.time + ENDLESS_MINI_INTERVAL
	if spawn_timer > 0.0:
		return
	var stage := Game.stage_data()
	var interval := reinforcement_interval()
	# 프레임 경계를 넘긴 시간은 이월하되 긴 멈춤 뒤 밀린 무리를 한꺼번에 풀지 않는다.
	spawn_timer = maxf(0.0, interval + spawn_timer)
	if enemies.size() >= _max_enemies:
		return
	_spawn_fraction += GameData.spawn_batch_average(Game.time, float(stage["duration"]))
	var batch := floori(_spawn_fraction)
	_spawn_fraction -= batch
	var weights := GameData.stage_spawn_weights(Game.stage_id, Game.time)
	var total := 0.0
	for weight in weights.values():
		total += float(weight)
	var elite_chance := GameData.elite_chance(Game.time, Game.difficulty_data()["elite"], Game.run_elite_bonus)
	# 카메라 이동과 세로 화면의 확대율을 반영한 월드 좌표 시야를 무리마다 한 번 구한다.
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	var batch_start := enemies.size()
	# 무리마다 한 번 뽑아 각 자리에 같은 확률 구간을 배정한다. 남은 구간은 전원 일반 적이다.
	var elite_roll := _rng.randf() if elite_chance > 0.0 else 1.0
	for i in mini(batch, _max_enemies - batch_start):
		var elite := i * elite_chance <= elite_roll and elite_roll < (i + 1) * elite_chance
		_spawn_random(weights, total, elite, view, batch_start)


func reinforcement_interval() -> float:
	# 지연 등장과 무한 모드, 이어하기에서도 실제 등장 이후 경과 시간을 따른다.
	var boss_age := float(Game.boss.age) if is_instance_valid(Game.boss) and not Game.boss.dead else INF
	var mini_age := float(Game.miniboss.age) if is_instance_valid(Game.miniboss) and not Game.miniboss.dead else INF
	var interval := GameData.spawn_interval(Game.stage_id, Game.time, Game.difficulty_id, boss_age, mini_age) * Game.run_spawn_mult
	if Game.is_endless():
		interval *= maxf(0.55, pow(0.97, maxf(0.0, Game.time - 240.0) / 10.0))
	return interval


func _physics_process(_delta: float) -> void:
	_grid_tick += 1
	# Rebuilding the spatial hash every other physics tick is enough: enemies
	# move only a couple of pixels between ticks, while the rebuild itself is
	# one of the hottest loops once hundreds of units are alive.
	if _grid_tick % 2 == 0:
		_rebuild_grid()


func _rebuild_grid() -> void:
	# 이전에 사용한 칸의 적 참조만 비우고 배열은 다음 배치에서 재사용한다.
	for i in grid.size():
		_grid_cells[i].clear()
	grid.clear()
	_grid_margin = 0.0
	_pull_margin = 0.0
	for e in enemies:
		if not is_instance_valid(e) or e.dead:
			continue
		_grid_margin = maxf(_grid_margin, float(e.radius))
		var key := Vector2i(floori(e.global_position.x / CELL), floori(e.global_position.y / CELL))
		if not grid.has(key):
			var index := grid.size()
			if index == _grid_cells.size():
				_grid_cells.append([])
			grid[key] = _grid_cells[index]
		grid[key].append(e)


func _spawn_random(weights: Dictionary, total: float, elite: bool, view: Rect2, batch_start: int) -> void:
	var r := _rng.randf() * total
	var kind := "blob"
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			kind = k
			break
	var pos := _spawn_position(_rng.randf_range(400.0, 540.0), 70.0, view, batch_start)
	spawn_enemy(kind, pos, elite)


func spawn_enemy(kind: String, pos: Vector2, elite: bool = false) -> void:
	if actors == null or enemies.size() >= _max_enemies:
		return
	if not GameData.enemy_exists(kind):
		return
	var e = ENEMY_SCENE.instantiate()
	actors.add_child(e)
	e.global_position = pos
	e.setup(kind, self, elite)
	enemies.append(e)
	if elite:
		FX.rune(pos, Color(1.0, 0.8, 0.4), 60.0, 0.55)
		Audio.play("levelup", 1.4, -14.0)


func summon_space_free(pos: Vector2, body: float) -> bool:
	var limit := GameData.ARENA_HALF - body
	if enemies.size() >= _max_enemies or absf(pos.x) > limit or absf(pos.y) > limit:
		return false
	for wall in projectile_obstacles(pos, body):
		if is_instance_valid(wall) and not wall.dead:
			var bound: float = body + wall.radius
			if pos.distance_squared_to(wall.global_position) < bound * bound:
				return false
	return true


func spawn_minion(kind: String, pos: Vector2) -> void:
	spawn_enemy(kind, pos, false)


func spawn_bloblings(pos: Vector2) -> void:
	for i in 2:
		var a := TAU * float(i) / 2.0 + _rng.randf_range(-0.5, 0.5)
		spawn_enemy("blobling", pos + Vector2.from_angle(a) * 18.0, false)


func _spawn_position(distance: float, margin: float, view := Rect2(), batch_start := -1) -> Vector2:
	var origin: Vector2 = player.global_position
	var limit := GameData.ARENA_HALF - margin
	var angle := _rng.randf_range(0.0, TAU)
	var best := origin.move_toward(Vector2.ZERO, distance)
	var best_score := -INF
	var screen := view.grow(margin)
	# 보스는 등장 거리를 유지하면서 몸체가 화면 안에 들어오는 방향을 우선한다.
	var boss_view := Rect2()
	var boss_space_found := false
	if batch_start < 0:
		boss_view = get_canvas_transform().affine_inverse() * get_viewport_rect()
		boss_view = boss_view.grow(-minf(margin * 0.5, minf(boss_view.size.x, boss_view.size.y) * 0.25))
	# 먼저 같은 거리의 12방향을 탐색하고, 일반 적만 시야 밖으로 한 번 더 탐색한다.
	var attempts := 24 if batch_start >= 0 else 12
	for i in attempts:
		var direction := Vector2.from_angle(angle + (i * 5 % 12) * TAU / 12.0)
		var point := origin + direction * distance
		if i >= 12:
			if not screen.has_point(point):
				continue
			# 이동 방향에서 가장 먼저 닿는 화면 경계를 넘어야 전장 모서리에서도 출현이 보이지 않는다.
			var edge_x := screen.end.x if direction.x > 0.0 else screen.position.x
			var edge_y := screen.end.y if direction.y > 0.0 else screen.position.y
			var dx := (edge_x - origin.x) / direction.x if not is_zero_approx(direction.x) else INF
			var dy := (edge_y - origin.y) / direction.y if not is_zero_approx(direction.y) else INF
			var extended := minf(dx, dy) + 1.0
			if extended >= GameData.ARENA_HALF:
				continue
			point = origin + direction * extended
		if absf(point.x) > limit or absf(point.y) > limit:
			continue
		var clearance := margin
		for wall in obstacle_list:
			if not is_instance_valid(wall) or wall.dead:
				continue
			var bound: float = margin + wall.radius
			var squared := point.distance_squared_to(wall.global_position)
			if squared < bound * bound:
				clearance = minf(clearance, sqrt(squared) - wall.radius)
		if batch_start < 0:
			var nearest := point.clamp(boss_view.position, boss_view.end)
			var outside := point.distance_to(nearest)
			if clearance >= margin and outside == 0.0:
				return point
			# 장애물과 겹치지 않는 자리를 먼저 고르고, 그중 시야와 가장 가까운 곳을 쓴다.
			var free_space := clearance >= margin
			var priority := -outside if free_space else clearance
			if (free_space and not boss_space_found) or (free_space == boss_space_found and priority > best_score):
				boss_space_found = free_space
				best_score = priority
				best = point
			continue
		var visible_spawn := screen.has_point(point)
		var crowded := false
		for j in range(batch_start, enemies.size()):
			if point.distance_squared_to(enemies[j].global_position) < margin * margin:
				crowded = true
				break
		if i < 12 and clearance >= margin and not visible_spawn and not crowded:
			return point
		# 엄폐물과 겹치지 않는 후보 중 화면 밖의 빈자리, 가까운 자리 순으로 고른다.
		var score := clearance
		if clearance < margin:
			score -= margin * 2.0
		if visible_spawn:
			score -= margin
		if crowded:
			score -= margin * 0.5
		score -= point.distance_to(origin) / GameData.ARENA_HALF
		if score > best_score:
			best_score = score
			best = point
	return best


func _spawn_boss() -> void:
	if actors == null:
		return
	var stage := Game.stage_data()
	var kind := String(stage["boss"])
	var pos := _spawn_position(330.0, 120.0)
	var e = ENEMY_SCENE.instantiate()
	actors.add_child(e)
	e.global_position = pos
	if Game.is_endless():
		Game.endless_boss_wave += 1
		_next_endless_boss = Game.time + ENDLESS_BOSS_INTERVAL
		_mini_ready_at = maxf(_mini_ready_at, Game.time + WAVE_BREAK)
	e.setup(kind, self, false)
	enemies.append(e)
	spawn_timer = maxf(spawn_timer, reinforcement_interval())
	Audio.switch_battle_music(true)
	FX.boss_spawn(pos)
	FX.flash(Color(0.7, 0.4, 1.0), 0.5, 1.0)
	FX.shake(12.0, 1.0)
	Audio.play("boss", 1.0, 0.0)
	var boss_name := String(GameData.enemy_data(kind)["name"])
	var chapter_boss := GameData.stage_number(Game.stage_id) == GameData.CHAPTER_STAGE_COUNT
	if chapter_boss:
		var named := GameData.chapter_boss_name(Game.stage_id)
		if named != "":
			boss_name = named
	if Game.is_endless():
		Game.warning.emit("무한 %d차 보스 · %s" % [Game.endless_boss_wave, boss_name], 4.0)
	else:
		Game.warning.emit(("%s 강림 — 챕터 보스" % boss_name) if chapter_boss else ("%s 접근 — 전선이 흔들린다" % boss_name), 4.0)
	Haptics.play("boss")


func restore_boss(kind: String, pos: Vector2, hp_ratio: float, state: Dictionary = {}) -> void:
	if not GameData.ENEMIES.has(kind) or not GameData.enemy_data(kind).get("boss", false):
		return
	var before := enemies.size()
	spawn_enemy(kind, pos, false)
	if enemies.size() == before:
		return
	var e = enemies.back()
	e.restore_encounter(hp_ratio, state)
	boss_spawned = true


func _spawn_miniboss(kind: String) -> void:
	if not GameData.ENEMIES.has(kind):
		return
	var pos := _spawn_position(320.0, 90.0)
	var e = _create_miniboss(kind, pos)
	if e == null:
		return
	spawn_timer = maxf(spawn_timer, reinforcement_interval())
	FX.rune(pos, e.color, 150.0, 0.9, 0.7)
	FX.ring(pos, e.color, 110.0, 0.7, "halo")
	FX.flash(e.color, 0.25, 0.6)
	FX.shake(8.0, 0.6)
	Audio.play("boss", 0.82, -1.0)
	Game.warning.emit("중간 보스 · %s 접근!" % e.display_name, 3.6)
	Haptics.play("miniboss")


func _create_miniboss(kind: String, pos: Vector2):
	if actors == null:
		return null
	var e = ENEMY_SCENE.instantiate()
	actors.add_child(e)
	e.global_position = pos
	e.setup(kind, self, false)
	enemies.append(e)
	return e


func mark_passed_minibosses(t: float) -> void:
	var schedule: Array = Game.stage_data().get("minibosses", [])
	for i in schedule.size():
		if t >= float(schedule[i][0]):
			miniboss_spawned[i] = true


func restore_miniboss(kind: String, pos: Vector2, hp_ratio: float, state: Dictionary = {}) -> void:
	if not GameData.ENEMIES.has(kind) or not GameData.enemy_data(kind).get("mini_boss", false):
		return
	var e = _create_miniboss(kind, pos)
	if e == null:
		return
	e.restore_encounter(hp_ratio, state)
	Game.miniboss = e


func on_miniboss_died(e: Node2D) -> void:
	enemies.erase(e)
	if Game.miniboss == e:
		Game.miniboss = null
		_mini_ready_at = Game.time + WAVE_BREAK
	Haptics.play("boss_down", 0.55)


func on_enemy_died(e: Node2D) -> void:
	enemies.erase(e)


func begin_attack() -> void:
	_attack_depth += 1


func finish_attack() -> void:
	_attack_depth -= 1
	# 연계와 엄폐물 폭발까지 모두 처리한 뒤 최상위 공격에서 한 번만 정산한다.
	if _attack_depth == 0 and _victory_pending:
		_victory_pending = false
		Game.stage_clear(true)


func on_boss_died(e: Node2D) -> void:
	enemies.erase(e)
	Game.boss = null
	Game.note_boss_kill()
	if Game.is_endless():
		clear_enemy_projectiles()
		_next_endless_boss = maxf(_next_endless_boss, Game.time + WAVE_BREAK)
		Audio.switch_battle_music(false)
		Game.warning.emit("보스 %d마리 격파  ·  적 탄환 제거" % Game.endless_boss_kills, 2.8)
	Haptics.play("boss_down")
	if not Game.is_endless():
		if _attack_depth > 0:
			_victory_pending = true
		else:
			Game.stage_clear(true)


func trigger_victory() -> void:
	Game.stage_clear(true)


func field_effects_visible(point: Vector2) -> bool:
	# 화면 경계에서 빛이 끊기지 않도록 탄환과 드롭이 여유를 둔 시야를 공유한다.
	var frame := Engine.get_process_frames()
	if frame != _effect_frame:
		_effect_frame = frame
		_effect_view = (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(64.0)
	return _effect_view.has_point(point)


func spawn_player_projectile(pos: Vector2, vel: Vector2, damage: float, pierce: int, source, weapon: String = "") -> void:
	if projectiles == null:
		return
	var p = PROJECTILE_SCRIPT.new()
	projectiles.add_child(p)
	p.base_weapon_id = weapon
	p.setup_friendly(source, self, pos, vel, damage, pierce)


func spawn_enemy_orb(pos: Vector2, vel: Vector2, damage: float, variant: String = "orb",
		attacker: String = "", attack: String = "탄환") -> void:
	if projectiles == null:
		return
	var p = PROJECTILE_SCRIPT.new()
	projectiles.add_child(p)
	p.setup_enemy(pos, vel, damage, player, variant, self)
	p.attacker = attacker
	p.attack = attack


func clear_enemy_projectiles() -> int:
	if projectiles == null:
		return 0
	var removed := 0
	for p in projectiles.get_children():
		if p is PROJECTILE_SCRIPT and not p.friendly and not p.dead and not p.is_queued_for_deletion():
			p.set_process(false)
			p.hide()
			p.queue_free()
			removed += 1
	return removed


func area_hit_radius(radius: float) -> float:
	return radius + player.radius


func player_in_damage_area(pos: Vector2, radius: float, overrun := 0.0) -> bool:
	return is_instance_valid(player) and not player.dead \
		and pos.distance_to(player.position_at_hit(overrun) + GameData.PLAYER_PROJECTILE_TARGET) <= area_hit_radius(radius)


func player_damage_area(pos: Vector2, radius: float, amount: float, attacker: String, attack: String, overrun: float) -> void:
	if player_in_damage_area(pos, radius, overrun) and not player.protected_at_hit(overrun):
		var center: Vector2 = player.position_at_hit(overrun) + GameData.PLAYER_PROJECTILE_TARGET
		player.take_damage(amount, attacker, attack, pos - center)


func _group_ground_gems() -> void:
	# 반복 병합해도 원래 위치에서 직접 획득 반경을 넘지 않도록 칸의 대각선을 제한한다.
	var cell_size := PICKUP_SCRIPT.COLLECT_RADIUS / sqrt(2.0)
	var cells := {}
	var target: Vector2 = player.global_position + PICKUP_SCRIPT.TARGET_OFFSET
	var keep_distance := float(player.pickup_radius) + 64.0
	for drop in pickups.get_children():
		if not drop is PICKUP_SCRIPT or not drop.can_group_xp():
			continue
		if drop.global_position.distance_squared_to(target) <= keep_distance * keep_distance:
			continue
		var cell := Vector2i((drop.global_position / cell_size).floor())
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(drop)
	for gems in cells.values():
		if gems.size() < 2:
			continue
		gems.sort_custom(func(a, b): return a.age < b.age)
		gems[0].group_xp(gems)


func drop_boss_rewards(pos: Vector2, xp: int, mini_boss: bool) -> void:
	var count := 7 if mini_boss else 12
	var spread := 38.0 if mini_boss else 52.0
	# 가장자리에서 보석이 한 점에 겹치지 않도록 원 전체를 안으로 옮긴다.
	var margin := Vector2.ONE * spread
	var center := pos.clamp(PICKUP_SCRIPT.DROP_MIN + margin, PICKUP_SCRIPT.DROP_MAX - margin)
	var share := floori(float(xp) / count)
	var extra := xp % count
	for i in count:
		var angle := TAU * float(i) / count
		drop_xp(center + Vector2.from_angle(angle) * spread, share + int(i < extra), true)
	if mini_boss:
		drop_heart(center + Vector2(0, 8))
	else:
		drop_heart(center + Vector2(-36, 4))
		drop_heart(center + Vector2(36, -4))


func drop_xp(pos: Vector2, value: int, big: bool = false) -> void:
	if pickups == null:
		return
	var pk = PICKUP_SCRIPT.new()
	pickups.add_child(pk)
	var toss := Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(20.0, 80.0)
	pk.setup(player, pos, "xp", maxi(1, value), toss if not big else toss * 1.5)


func drop_heart(pos: Vector2) -> void:
	if pickups == null:
		return
	var pk = PICKUP_SCRIPT.new()
	pickups.add_child(pk)
	var toss := Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * 30.0
	pk.setup(player, pos, "heart", 1, toss)


func nearest(pos: Vector2, max_range: float, exclude: Node2D = null):
	var best = null
	var best_d := max_range * max_range
	for e in enemies:
		if not is_instance_valid(e) or e == exclude or e.dead or not e.targetable:
			continue
		var d: float = pos.distance_squared_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _volley_boss(pos: Vector2, reach: float) -> Node2D:
	for enemy in [Game.boss, Game.miniboss]:
		if not is_instance_valid(enemy) or enemy.dead or not enemy.targetable:
			continue
		if pos.distance_squared_to(enemy.global_position) <= reach * reach:
			return enemy
	return null


func volley_preview(pos: Vector2, weapon: String) -> String:
	var stats := GameData.weapon_stats(weapon, 1)
	var major := _volley_boss(pos, stats.reach)
	if major == null:
		return ""
	# 발사 뒤의 이동과 흡인은 제외하고 현재 위치에서 겹치는 폭발만 센다.
	var points := meteor_targets(pos, stats, true) if weapon == "galaxy_meteor" else evolved_volley_targets(pos, stats.reach, stats)
	var reach := float(stats.radius) + float(major.radius)
	var hits := 0
	for point in points:
		if point.distance_squared_to(major.global_position) <= reach * reach:
			hits += 1
	return "%s 예상 %d발" % ["중간 보스" if major.miniboss else "보스", hits]


func meteor_targets(pos: Vector2, stats: Dictionary, evolved: bool) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var count := int(stats.strikes)
	var radius := float(stats.radius)
	var reach := float(stats.reach) if evolved else 660.0
	var major: Node2D = _volley_boss(pos, reach) if evolved else null
	if major != null:
		points.append(major.global_position)
		points.append(major.global_position.move_toward(pos, radius * 0.45))
	# 진화형은 흡인으로 폭발 범위까지 끌어올 수 있는 적도 포함한다.
	var area := float(stats.get("pull_radius", radius))
	var anchor := _spread_strikes(points, pos, reach, area, count, major)
	# 다른 무리를 모두 덮은 뒤 남는 유성은 보스 주변에 둔다.
	if major != null:
		anchor = major.global_position
	_fill_volley(points, anchor, pos, radius, count)
	return points


func _fill_volley(points: Array[Vector2], anchor: Vector2, pos: Vector2, radius: float, count: int) -> void:
	if points.is_empty() or points.size() >= count:
		return
	# 남는 포격은 접근 방향부터 양옆으로 펼친다. 이미 조준한 지점과 전장 밖은 피한다.
	var limit := Vector2.ONE * GameData.ARENA_HALF
	var approach := anchor.angle_to_point(pos)
	for step in [0, 2, -2, 4, -4, 6, 1, -1, 3, -3, 5, -5]:
		var point := anchor + Vector2.from_angle(approach + step * PI / 6.0) * radius * 0.55
		if point != point.clamp(-limit, limit) or not _strike_clear(point, points, radius * 0.4):
			continue
		points.append(point)
		if points.size() == count:
			break
	# 모서리에서도 정해진 발사 수와 중심 적에 대한 타격을 유지한다.
	while points.size() < count:
		points.append(anchor.clamp(-limit, limit))


func ultimate_target_count() -> int:
	# 최초 폭발만 집계한다. 후속타 위치는 폭발 후 살아남은 적에 따라 정해진다.
	return _scan_circle(player.global_position + Player.ULTIMATE_OFFSET, Player.ULTIMATE_RADIUS, null, false)


func ultimate_targets(pos: Vector2, count: int, radius: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var reach := 320.0
	var major := _volley_boss(pos, reach)
	if major != null:
		points.append(major.global_position)
	_spread_strikes(points, pos, reach, radius, count, major)
	# 남는 타격은 한 적에게 몰지 않고 주변을 덮는다. 가장자리에서는 전장 안쪽으로 돌린다.
	var limit := Vector2.ONE * GameData.ARENA_HALF
	var start := points.size()
	var rotation := randf() * TAU
	for i in range(start, count):
		var distance := randf_range(120.0, reach)
		var angle := rotation + TAU * (i - start) / (count - start)
		var point := pos
		for step in 12:
			var candidate := pos + Vector2.from_angle(angle + step * TAU / 12.0) * distance
			if candidate != candidate.clamp(-limit, limit):
				continue
			point = candidate
			if _strike_clear(point, points, radius):
				break
		points.append(point)
	return points


func _strike_clear(center: Vector2, points: Array[Vector2], area: float) -> bool:
	for point in points:
		if point.distance_squared_to(center) <= area * area:
			return false
	return true


func _spread_strikes(points: Array[Vector2], pos: Vector2, reach: float, area: float, count: int, major: Node2D) -> Vector2:
	var centers := PackedVector2Array()
	var counts := PackedInt32Array()
	var anchor := Vector2.ZERO
	var most := -1
	var nearest_distance := INF
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.dead or not enemy.targetable or enemy == major:
			continue
		var center: Vector2 = enemy.global_position
		var distance := pos.distance_squared_to(center)
		if distance > reach * reach or not _strike_clear(center, points, area):
			continue
		var hits := _scan_circle(center, area, null, false)
		if hits > most or (hits == most and distance < nearest_distance):
			anchor = center
			most = hits
			nearest_distance = distance
		if count == 1:
			continue
		centers.append(center)
		counts.append(hits)
	# 이미 조준한 폭발 반경 밖에서 가장 많은 적을 맞힐 수 있는 위치를 고른다.
	if most < 0:
		return points[0] if not points.is_empty() else Vector2.ZERO
	elif points.is_empty():
		points.append(anchor)
	while points.size() < count:
		var best := -1
		for i in centers.size():
			if counts[i] < 0:
				continue
			if not _strike_clear(centers[i], points, area):
				counts[i] = -1
				continue
			if best < 0 or counts[i] > counts[best]:
				best = i
		if best < 0:
			break
		points.append(centers[best])
	return anchor


func evolved_volley_targets(pos: Vector2, reach: float, stats: Dictionary) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var count := int(stats.strikes)
	var radius := float(stats.radius)
	var major := _volley_boss(pos, reach)
	if major != null:
		# 한 발은 현재 위치, 한 발은 접근 경로에 둔다. 발사 후에는 추적하지 않는다.
		var anchor := major.global_position
		points.append(anchor)
		points.append(anchor.move_toward(pos, radius * 0.45))
	# 사거리 전체에서 기존 폭발 범위 밖의 가장 가까운 적부터 조준한다.
	var center := points[0] if not points.is_empty() else pos
	while points.size() < count:
		var best := reach * reach
		var next := pos
		for enemy in enemies:
			if not is_instance_valid(enemy) or enemy == major or enemy.dead or not enemy.targetable:
				continue
			var distance := pos.distance_squared_to(enemy.global_position)
			if distance < best and _strike_clear(enemy.global_position, points, radius):
				best = distance
				next = enemy.global_position
		if best == reach * reach:
			break
		if points.is_empty():
			center = next
		points.append(next)
	_fill_volley(points, center, pos, radius, count)
	return points


func separation_push(pos: Vector2, self_ref: Node2D, body_radius: float) -> Vector2:
	# Allocation-free version of the old query_circle + distance loop, used by
	# every enemy each frame. Returns the push-out vector from up to 6
	# overlapping neighbours.
	var push := Vector2.ZERO
	var count := 0
	var reach := body_radius + 16.0 + _pull_margin
	var minx := floori((pos.x - reach) / CELL)
	var maxx := floori((pos.x + reach) / CELL)
	var miny := floori((pos.y - reach) / CELL)
	var maxy := floori((pos.y + reach) / CELL)
	for cx in range(minx, maxx + 1):
		for cy in range(miny, maxy + 1):
			var arr: Array = grid.get(Vector2i(cx, cy), EMPTY_CELL)
			for e in arr:
				if e == self_ref or not is_instance_valid(e) or e.dead:
					continue
				var dx: float = pos.x - e.global_position.x
				var dy: float = pos.y - e.global_position.y
				var min_dist: float = body_radius + float(e.radius)
				var d2 := dx * dx + dy * dy
				if d2 >= min_dist * min_dist or d2 < 0.0001:
					continue
				var d := sqrt(d2)
				var scale := (min_dist - d) / d * 5.0
				push.x += dx * scale
				push.y += dy * scale
				count += 1
				if count >= 6:
					return push
	return push


func query_circle(pos: Vector2, radius: float, first_only := false) -> Array:
	var result: Array = []
	_scan_circle(pos, radius, result, first_only)
	return result


func query_circle_into(pos: Vector2, radius: float, result: Array) -> void:
	result.clear()
	_scan_circle(pos, radius, result, false)


func _scan_circle(pos: Vector2, radius: float, result, first_only: bool) -> int:
	var count := 0
	var reach := radius + _grid_margin + _pull_margin
	var minx := floori((pos.x - reach) / CELL)
	var maxx := floori((pos.x + reach) / CELL)
	var miny := floori((pos.y - reach) / CELL)
	var maxy := floori((pos.y + reach) / CELL)
	for cx in range(minx, maxx + 1):
		for cy in range(miny, maxy + 1):
			var arr: Array = grid.get(Vector2i(cx, cy), EMPTY_CELL)
			for e in arr:
				if not is_instance_valid(e) or e.dead or not e.targetable:
					continue
				var limit: float = radius + e.radius
				if pos.distance_squared_to(e.global_position) <= limit * limit:
					count += 1
					if result != null:
						result.append(e)
					if first_only:
						return count
	return count


func has_enemy_within(pos: Vector2, radius: float) -> bool:
	return _scan_circle(pos, radius, null, true) > 0


func spawn_stage_obstacles() -> void:
	if obstacles == null or not obstacle_list.is_empty():
		return
	var chapter_id := GameData.chapter_of(Game.stage_id)
	var kinds := GameData.obstacle_kinds(chapter_id)
	var count := 24 if chapter_id in ["hive", "ship"] or GameData.NEW_STAGE_OBSTACLES.has(chapter_id) else 22
	for i in count:
		var placed := false
		for tries in 28:
			var a := _rng.randf_range(0.0, TAU)
			var d := _rng.randf_range(145.0, 205.0) if i < 5 else (
				_rng.randf_range(260.0, 520.0) if i < 11 else _rng.randf_range(520.0, 1200.0))
			var pos: Vector2 = player.global_position + Vector2.from_angle(a) * d
			pos.x = clampf(pos.x, -GameData.ARENA_HALF + 90.0, GameData.ARENA_HALF - 90.0)
			pos.y = clampf(pos.y, -GameData.ARENA_HALF + 90.0, GameData.ARENA_HALF - 90.0)
			if pos.distance_to(player.global_position) < 110.0:
				continue
			var clear := true
			for other in obstacle_list:
				if is_instance_valid(other) and pos.distance_to(other.global_position) < other.radius + 75.0:
					clear = false
					break
			if not clear:
				continue
			_spawn_obstacle(String(kinds[i % kinds.size()]), pos)
			placed = true
			break
		if not placed:
			continue


func _spawn_obstacle(kind: String, pos: Vector2) -> void:
	if obstacles == null:
		return
	var o = DESTRUCTIBLE_SCRIPT.new()
	obstacles.add_child(o)
	o.global_position = pos
	o.setup(kind, self)
	obstacle_list.append(o)
	_index_cover(o, true)


func _index_cover(obstacle: Node2D, adding: bool) -> void:
	# 고정 장애물의 반경에 탄환 검색 여유를 더해 인접 칸에도 미리 등록한다.
	var pos := obstacle.global_position
	var reach := float(obstacle.radius) + COVER_MARGIN
	for y in range(floori((pos.y - reach) / CELL), floori((pos.y + reach) / CELL) + 1):
		for x in range(floori((pos.x - reach) / CELL), floori((pos.x + reach) / CELL) + 1):
			var key := Vector2i(x, y)
			if adding:
				if not _cover_cells.has(key):
					_cover_cells[key] = []
				_cover_cells[key].append(obstacle)
			elif _cover_cells.has(key):
				_cover_cells[key].erase(obstacle)
				if _cover_cells[key].is_empty():
					_cover_cells.erase(key)


func projectile_obstacles(center: Vector2, search_radius: float) -> Array:
	# 한 칸에 등록한 여유보다 긴 이동은 전 구간의 후보를 유지한다.
	if search_radius > COVER_MARGIN:
		return obstacle_list
	var key := Vector2i(floori(center.x / CELL), floori(center.y / CELL))
	return _cover_cells.get(key, EMPTY_COVER)


func damage_obstacles_circle(pos: Vector2, radius: float, amount: float) -> void:
	# 파괴된 장애물이 즉시 목록에서 빠져도 같은 범위 안의 다음 대상을 처리한다.
	for o in obstacle_list.duplicate():
		if not is_instance_valid(o) or o.dead:
			continue
		if pos.distance_to(o.global_position) <= radius + o.radius:
			o.take_damage(amount, pos)


func damage_obstacles_line(start: Vector2, end: Vector2, width: float, amount: float) -> void:
	# 직선 공격이나 연쇄 폭발로 원본 목록이 줄어도 다음 장애물을 건너뛰지 않는다.
	for o in obstacle_list.duplicate():
		if not is_instance_valid(o) or o.dead:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(o.global_position, start, end)
		if o.global_position.distance_to(closest) <= width * 0.5 + o.radius:
			o.take_damage(amount, closest)


func resolve_obstacles(pos: Vector2, body_radius: float) -> Vector2:
	# 처음 밀려나기 전까지는 시작 위치에 닿을 수 있는 장애물만 검사한다.
	var candidates := projectile_obstacles(pos, body_radius)
	var index := 0
	while index < candidates.size():
		var o: Node2D = candidates[index]
		index += 1
		if not is_instance_valid(o) or o.dead:
			continue
		var delta := pos - o.global_position
		var min_dist: float = o.radius + body_radius
		var distance_sq := delta.length_squared()
		if distance_sq >= min_dist * min_dist:
			continue
		var direction := Vector2.RIGHT if distance_sq < 0.0001 else delta / sqrt(distance_sq)
		pos = o.global_position + direction * min_dist
		# 밀려난 위치가 다른 칸일 수 있다. 기존 배치 순서에서 아직 처리하지 않은 벽을 이어서 확인한다.
		if candidates.size() < obstacle_list.size():
			candidates = obstacle_list
			index = obstacle_list.find(o) + 1
	return pos


func on_obstacle_died(o: Node2D) -> void:
	_index_cover(o, false)
	obstacle_list.erase(o)


func pull_enemies(center: Vector2, radius: float, distance: float) -> void:
	var moved := false
	for enemy in query_circle(center, radius):
		if enemy.boss or enemy.global_position == center:
			continue
		enemy.global_position = enemy.global_position.move_toward(center, distance)
		moved = true
	if not moved:
		return
	# 격자 갱신 전 여러 번 끌려간 적도 검색하되 실제 피격 거리는 늘리지 않는다.
	_pull_margin += distance
	if _pull_margin >= CELL:
		_rebuild_grid()


func damage_circle(pos: Vector2, radius: float, base_damage: float, knock: float, source,
		element: String = "", weapon: String = "") -> int:
	begin_attack()
	var hits := 0
	for e in query_circle(pos, radius):
		if not is_instance_valid(e) or e.dead or not e.targetable:
			continue
		var roll: Dictionary = source.roll_damage(base_damage)
		e.take_damage(roll["damage"], roll["crit"], pos, knock, element, weapon)
		hits += 1
	damage_obstacles_circle(pos, radius, base_damage)
	finish_attack()
	return hits


func damage_synergy(pos: Vector2, radius: float, amount: float) -> void:
	begin_attack()
	# 발동 공격의 공격력과 치명타가 이미 반영되어 있으므로 다시 추첨하지 않는다.
	for e in query_circle(pos, radius):
		if is_instance_valid(e) and not e.dead and e.hp > 0.0:
			e.take_damage(amount, false, pos, 80.0, "", "synergy")
	damage_obstacles_circle(pos, radius, amount)
	finish_attack()


func query_segment(start: Vector2, end: Vector2, radius: float) -> Array:
	var length := start.distance_to(end)
	if length == 0.0:
		return query_circle(start, radius)
	var hits: Array = []
	for e in query_circle(start.lerp(end, 0.5), radius + length * 0.5):
		var closest := Geometry2D.get_closest_point_to_segment(e.global_position, start, end)
		var reach := radius + float(e.radius)
		if closest.distance_squared_to(e.global_position) <= reach * reach:
			hits.append(e)
	return hits


func damage_line(start: Vector2, end: Vector2, width: float, base_damage: float, source,
		element: String = "", weapon: String = "") -> void:
	begin_attack()
	for e in query_segment(start, end, width * 0.5):
		if not is_instance_valid(e) or e.dead:
			continue
		var roll: Dictionary = source.roll_damage(base_damage)
		e.take_damage(roll["damage"], roll["crit"], start, 120.0, element, weapon)
	damage_obstacles_line(start, end, width, base_damage)
	finish_attack()


func nova_preview(damage: float) -> Dictionary:
	var count := 0
	var lethal := 0
	for e in enemies:
		if is_instance_valid(e) and not e.dead and e.targetable:
			count += 1
			if e.incoming_damage(damage) >= e.hp:
				lethal += 1
	return {"targets": count, "lethal": lethal}


func damage_all(base_damage: float, source, element: String = "", weapon: String = "") -> void:
	begin_attack()
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead or not e.targetable:
			continue
		var roll: Dictionary = source.roll_damage(base_damage)
		e.take_damage(roll["damage"], roll["crit"], player.global_position, 120.0, element, weapon)
	damage_obstacles_circle(player.global_position, 1800.0, base_damage)
	finish_attack()
