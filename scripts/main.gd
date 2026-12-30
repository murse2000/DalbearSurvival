extends Node2D

## Builds a run: battlefield, player, camera, post FX, HUD and overlays.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const WORLD_SCRIPT := preload("res://scripts/world.gd")
const MANAGER_SCRIPT := preload("res://scripts/enemy_manager.gd")
const CAMERA_SCRIPT := preload("res://scripts/camera.gd")
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const OVERLAY_SCRIPT := preload("res://scripts/ui/overlay.gd")
const TOUCH_SCRIPT := preload("res://scripts/ui/touch_controls.gd")
const COMPANION_SCRIPT := preload("res://scripts/companion.gd")

var player
var world
var manager
var companion
var camera: Camera2D
var hud
var overlay
var touch_controls
var post_mat: ShaderMaterial
var canvas_mod: Node

var _end_shown := false
var _levelup_pending := false
var _backgrounded := false
var _replay_warnings := false
var _retry_background_save := false
var _touch_portrait := false
const RELIC_TIMES := RelicData.OFFER_TIMES

var _relic_index := 0
var _checkpoint_timer := 8.0
var _pressure_timer := 0.0
var _health_warning := 0
var _checkpoint_retry: SceneTreeTimer
var _checkpoint_failed := false
var _closing_run := false
var _dev_mode := false
var _fade: ColorRect
var _args: PackedStringArray


func _ready() -> void:
	randomize()
	# 일시정지 메뉴에서 음소거 후 바로 해제해도 끊긴 심박 경고를 재개할 수 있게 한다.
	Settings.audio_changed.connect(func():
		if Settings.volumes["warning"] == 0:
			_health_warning = 0
	)
	_args = Game.development_args()
	for a in _args:
		if a.begins_with("--capture") or a.begins_with("--test") \
				or a.begins_with("--evolution") or a.begins_with("--bench") \
				or a == "--smoke-start":
			_dev_mode = true
	for a in _args:
		if a.begins_with("--stage="):
			var sid := a.substr(8)
			if GameData.is_valid_stage(sid):
				Game.stage_id = sid
		elif a.begins_with("--diff="):
			var did := a.substr(7)
			if GameData.DIFFICULTIES.has(did):
				Game.difficulty_id = did
		elif a.begins_with("--friend="):
			var fid := a.substr(9)
			if CharacterData.CHARACTERS.has(fid):
				Game.select_character(fid)
		elif a == "--touch-right":
			Settings.joystick_side = "right"
		elif a == "--touch-large":
			Settings.joystick_size = "large"
		elif a == "--hud-large":
			Settings.hud_size = "large"
		elif a == "--companion":
			Game.altar_levels["companion"] = 3
	var explicit_stage := false
	for a in _args:
		if a.begins_with("--stage="):
			explicit_stage = true
	if not explicit_stage:
		if "--capture-boss" in _args:
			Game.stage_id = "ship"
		elif "--capture-final" in _args:
			Game.stage_id = "genesis"
		elif "--capture-queen" in _args:
			Game.stage_id = "hive"
		elif "--capture-hive" in _args:
			Game.stage_id = "hive"
		elif "--capture-ship" in _args:
			Game.stage_id = "ship"
	if "--test-checkpoint-resume" in _args:
		Game.prepare_resume_checkpoint()
	if "--endless" in _args:
		Game.mode = "endless"
	elif "--daily" in _args:
		Game.prepare_daily()
		Game.mode = "daily"
		Game.stage_id = String(Game.daily_info.get("stage", "forest"))
		Game.difficulty_id = String(Game.daily_info.get("diff", "normal"))
		Game._apply_run_mods(Game.daily_info.get("modifier", {}))
	var run_snapshot: Dictionary = Game.consume_run_snapshot()
	Game.begin_run()
	if run_snapshot.is_empty():
		Game.levelup_open = false
	Engine.time_scale = 1.0
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	_build_world()
	_build_player()
	_build_companion(run_snapshot)
	if not run_snapshot.is_empty():
		_restore_run(run_snapshot)
	elif "--test-enemy-projectile" not in _args:
		manager.spawn_stage_obstacles()
	_build_camera()
	_build_post()
	if not run_snapshot.is_empty():
		# 지속 공격을 복원하기 전에 전투 효과 레이어가 준비되어야 한다.
		manager.restore_field(run_snapshot.get("encounters", {}))
		for enemy in manager.enemies:
			enemy.prepare_restored_warnings()
	# 새 전투와 이어하기 모두 실제 엄폐물 위치가 확정된 뒤 장식을 놓는다.
	world.build_props(manager.obstacle_list)
	_build_ui()
	_build_touch()
	# 이어하기에서는 남은 돌진과 적 공격 예고를 첫 프레임부터 보여 준다.
	if run_snapshot.is_empty():
		_build_fade()
	Game.run_ended.connect(_on_run_ended)
	Game.level_up_requested.connect(_on_level_up_requested)
	Game.warning.connect(hud.show_warning)
	Game.run_autosave_finished.connect(_on_checkpoint_result)
	Audio.battle_close_requested.connect(_request_battle_close)
	var run_meta: Dictionary = run_snapshot.get("meta", {})
	Audio.begin_battle_music(is_instance_valid(Game.boss), run_meta.get("battle_music", {}))
	if not run_snapshot.is_empty():
		_finish_restore(run_snapshot)
		# 복원 중에는 보상 변경 신호가 연결되기 전이므로 교체된 선택지만 즉시 저장한다.
		var restored_ids: Array = overlay.pending_reward_ids()
		if not restored_ids.is_empty() and restored_ids != run_meta.get("reward_ids", []):
			_save_progress()
	elif not _dev_mode:
		_save_progress()
	Audio.interruption_changed.connect(_on_interruption_changed)
	if Audio.interrupted:
		_on_app_background()
	overlay.reward_changed.connect(_save_progress)
	player.revived.connect(_save_progress)
	var stage := Game.stage_data()
	if not _checkpoint_failed:
		Game.warning.emit("%s · %s — %s" % [String(stage["name"]), String(stage["short"]), String(stage["subtitle"])], 4.5)
	Audio.duck_music(overlay.is_blocking())
	Audio.set_music_volume(-16.0, 0.65)
	Audio.set_music_pitch(float(stage.get("music_pitch", 1.0)))
	if "--test-checkpoint-write" in _args:
		_test_checkpoint_write()
	elif "--test-checkpoint-resume" in _args or "--test-title-resume" in _args:
		_test_checkpoint_resume()
	elif "--capture-game" in _args:
		_capture_game()
	elif "--capture-endless" in _args:
		_capture_endless()
	elif "--capture-daily" in _args:
		_capture_daily()
	elif "--capture-endless-end" in _args:
		_capture_endless_end()
	elif "--capture-status" in _args:
		_capture_status()
	elif "--capture-base" in _args:
		_capture_base()
	elif "--capture-lighting" in _args:
		_capture_lighting()
	elif "--capture-boss" in _args or "--capture-final" in _args:
		_capture_boss()
	elif "--capture-queen" in _args:
		_capture_queen()
	elif "--capture-hive" in _args:
		_capture_game()
	elif "--capture-ship" in _args:
		_capture_game()
	elif "--capture-levelup" in _args:
		_capture_levelup()
	elif "--capture-rewards" in _args:
		_capture_rewards()
	elif "--capture-banish" in _args:
		_capture_banish()
	elif "--capture-combo" in _args:
		_capture_combo()
	elif "--test-reroll-banish" in _args:
		_test_reroll_banish()
	elif "--test-settings-effects" in _args:
		_test_settings_effects()
	elif "--test-platform-accessibility" in _args:
		_test_platform_accessibility()
	elif "--test-haptics" in _args:
		_test_haptics()
	elif "--test-play-games" in _args:
		_test_play_games()
	elif "--test-gacha" in _args:
		_test_gacha()
	elif "--test-settings-close" in _args:
		_test_settings_close()
	elif "--test-equipment-run" in _args:
		_test_equipment_run()
	elif "--test-touch" in _args:
		_test_touch()
	elif "--capture-pause" in _args:
		_capture_pause()
	elif "--capture-pause-settings" in _args:
		_capture_pause_settings()
	elif "--capture-victory" in _args:
		_capture_end(true)
	elif "--capture-defeat" in _args:
		_capture_end(false)
	elif "--capture-death" in _args:
		_capture_death()
	elif "--capture-timer" in _args:
		_capture_timer_victory()
	elif "--capture-clear" in _args:
		_capture_boss_clear()
	elif "--test-patterns" in _args:
		_test_patterns()
	elif "--test-modes" in _args:
		_test_modes()
	elif "--test-mobile-options" in _args:
		_test_mobile_options()
	elif "--test-status" in _args:
		_test_status()
	elif "--test-sets" in _args:
		_test_sets()
	elif "--test-weekly" in _args:
		_test_weekly()
	elif "--test-companions" in _args:
		_test_companions()
	elif "--test-final-fronts" in _args:
		_test_final_fronts()
	elif "--test-upgrade" in _args:
		_test_upgrade()
	elif "--capture-evolution" in _args:
		_capture_evolution()
	elif "--capture-evolution-gameplay" in _args:
		_capture_evolution_gameplay()
	elif "--capture-abilities" in _args:
		_capture_abilities()
	elif "--test-abilities" in _args:
		_test_abilities()
	elif "--capture-new-skills" in _args:
		_capture_new_skills()
	elif "--test-new-skills" in _args:
		_test_new_skills()
	elif "--test-evolutions" in _args:
		_test_evolutions()
	elif "--test-relics" in _args:
		_test_relics()
	elif "--capture-relics" in _args:
		_capture_relics()
	elif "--test-balance" in _args:
		_test_balance()
	elif "--bench-enemies" in _args or _has_bench_arg():
		_bench_enemies()
	elif "--test-late-balance" in _args:
		_test_late_balance()
	elif "--test-world-expansion" in _args:
		_test_world_expansion()
	elif "--test-progression" in _args:
		_test_progression()
	elif "--capture-world-expansion" in _args:
		_capture_world_expansion()
	elif "--capture-crit" in _args:
		_capture_crit()
	elif "--test-enemy-projectile" in _args:
		_test_enemy_projectile()
	elif "--test-background-pause" in _args:
		_test_background_pause()
	for a in _args:
		if a.begins_with("--evolution-test="):
			_test_evolution(a.substr(17))
	if "--smoke-start" in _args:
		await get_tree().create_timer(2.5, true, false, true).timeout
		print("SMOKE START OK")
		Audio.quit_game()


func _build_world() -> void:
	world = WORLD_SCRIPT.new()
	world.name = "World"
	add_child(world)
	world.build(Game.stage_id)

	manager = MANAGER_SCRIPT.new()
	manager.name = "EnemyManager"
	manager.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(manager)

	canvas_mod = LightRig.create_ambient(self, _ambient_color(0.0))
	if LightRig.lit_enabled():
		# A faint cool moon fill keeps silhouettes readable while the moving
		# point lights do the dramatic work.
		var moon := LitDirectionalLight2D.new()
		moon.color = Color(0.38, 0.48, 0.82)
		moon.energy = 0.24
		moon.height = 80.0
		add_child(moon)


func _build_player() -> void:
	player = PLAYER_SCENE.instantiate()
	world.actors.add_child(player)
	player.global_position = Vector2.ZERO
	manager.setup(player, world.actors, world.projectiles, world.pickups, world.obstacles)
	player.setup(manager)
	world.target = player


func _build_companion(snapshot: Dictionary = {}) -> void:
	var entry := Game.run_companion(snapshot)
	if entry.is_empty():
		return
	companion = COMPANION_SCRIPT.new()
	add_child(companion)
	companion.setup(player, manager, entry["level"], entry["id"])
	player.companion = companion


func _restore_run(snapshot: Dictionary) -> void:
	var player_data = snapshot.get("player", {})
	if player_data is Dictionary:
		player.restore_run_state(player_data)
	if is_instance_valid(companion):
		companion.restore_run_state(snapshot.get("companion", {}))
	var boss_data = snapshot.get("boss", {})
	if boss_data is Dictionary and not boss_data.is_empty():
		var kind := String(boss_data.get("kind", ""))
		var pos = boss_data.get("position", player.global_position + Vector2(260, 0))
		if not pos is Vector2:
			pos = player.global_position + Vector2(260, 0)
		var ratio := float(boss_data.get("hp_ratio", 1.0))
		manager.restore_boss(kind, pos, ratio, boss_data)
	manager.restore_encounters(snapshot.get("encounters", {}))
	var mini_data = snapshot.get("miniboss", {})
	if mini_data is Dictionary and not mini_data.is_empty():
		var mini_kind := String(mini_data.get("kind", ""))
		var mini_pos = mini_data.get("position", player.global_position + Vector2(260, 0))
		if not mini_pos is Vector2:
			mini_pos = player.global_position + Vector2(260, 0)
		manager.restore_miniboss(mini_kind, mini_pos, float(mini_data.get("hp_ratio", 1.0)), mini_data)
	_checkpoint_timer = 8.0


func _finish_restore(snapshot: Dictionary) -> void:
	# 유성 예약이 별도 키로 저장되던 이전 전투도 이어간다.
	if player.weapons.has("meteor") and not snapshot.get("encounters", {}).has("weapons"):
		player.weapons["meteor"].restore_meteors(snapshot.get("player", {}).get("meteors", {}))
	var meta: Dictionary = snapshot.get("meta", {})
	var saved_ids: Array = meta.get("reward_ids", [])
	# 시간이 지나도 실제로 받은 유물만 수령 완료로 처리한다.
	_relic_index = mini(player.relics.size(), RELIC_TIMES.size())
	# 보호가 없는 복귀는 보상 선택을 모두 마친 뒤에도 직접 재개하도록 한다.
	overlay.pause_after_restore = player.invuln <= 0.0
	if Game.pending_levelups <= 0:
		_check_relics(saved_ids)
		if not get_tree().paused:
			if overlay.pause_after_restore:
				overlay.show_restore_pause()
			else:
				Game.warning.emit("전선 복귀 · 무적 적용", minf(player.invuln, 2.0))
		return
	Game.levelup_open = true
	get_tree().paused = true
	Audio.duck_music(true)
	overlay.show_levelup(player.get_upgrade_choices(3, saved_ids))


func _build_camera() -> void:
	camera = Camera2D.new()
	camera.set_script(CAMERA_SCRIPT)
	camera.name = "Camera"
	add_child(camera)
	camera.set_target(player)
	camera.global_position = player.global_position


func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostFX"
	layer.layer = 8
	add_child(layer)
	var rect := ColorRect.new()
	rect.name = "PostRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://assets/shaders/post_fx.gdshader")
	# Phones skip the 16-tap bloom ring; desktop uses the selected preset.
	post_mat.set_shader_parameter("bloom_quality", Settings.bloom_quality())
	rect.material = post_mat
	layer.add_child(rect)
	FX.setup(camera, world.fx_root, world.damage_root, world.decals, post_mat)


func _build_ui() -> void:
	hud = HUD_SCRIPT.new()
	hud.layer = 20
	add_child(hud)
	hud.bind(player, manager, world)
	if not _dev_mode:
		player.control_used.connect(Settings.learn_control)
		hud.enable_control_guide()

	overlay = OVERLAY_SCRIPT.new()
	overlay.layer = 30
	add_child(overlay)
	overlay.bind(player, hud)
	overlay.reward_applied.connect(_check_relics)
	player.active_pad_disconnected.connect(_pause_for_interruption.bind("게임패드 연결 끊김"))
	overlay.save_and_leave.visible = not _dev_mode
	overlay.checkpoint_requested.connect(_save_paused_run)
	overlay.save_and_leave_requested.connect(_save_and_leave)
	overlay.daily_review_requested.connect(_review_daily)

	Game.xp_changed.emit(Game.xp, Game.xp_need, Game.level)
	Game.kills_changed.emit(Game.kills)


func _build_touch() -> void:
	var forced := "--touch" in _args
	var available := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	if not forced and not available:
		return
	var layer := CanvasLayer.new()
	layer.name = "TouchControls"
	layer.layer = 25
	add_child(layer)
	touch_controls = TOUCH_SCRIPT.new()
	layer.add_child(touch_controls)
	touch_controls.bind(player, overlay, hud)
	touch_controls.set_active(true)
	var size := get_viewport().get_visible_rect().size
	_touch_portrait = size.y > size.x
	get_viewport().size_changed.connect(_on_touch_viewport_changed)
	player.touch_controls = touch_controls
	overlay.set_touch_mode()
	if player.input_device < 0:
		player.select_input_device(Player.TOUCH)


func _on_touch_viewport_changed() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0 or size.x == size.y:
		return
	var portrait := size.y > size.x
	if portrait == _touch_portrait:
		return
	_touch_portrait = portrait
	if not _backgrounded:
		_pause_for_interruption("화면 회전")


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.03, 0.05, 1.0)
	_fade.anchor_right = 1.0
	_fade.anchor_bottom = 1.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_callback(layer.queue_free)


func _exit_tree() -> void:
	if Audio.battle_close_requested.is_connected(_request_battle_close):
		Audio.battle_close_requested.disconnect(_request_battle_close)
	FX.teardown()
	if Audio.interruption_changed.is_connected(_on_interruption_changed):
		Audio.interruption_changed.disconnect(_on_interruption_changed)


func _request_battle_close() -> void:
	if Game.settlement_pending:
		if Game.save_run_result():
			Audio.quit_game()
		else:
			overlay.request_settlement_exit()
		return
	if not Game.running or _dev_mode:
		Audio.quit_game()
		return
	# 포커스를 잃은 뒤 종료 요청이 와도 직전 저장의 성공 여부에 의존하지 않는다.
	_closing_run = true
	_pause_for_interruption("창 닫기")
	if _save_progress():
		get_tree().paused = true
		PlayGames.flush_cloud_if_dirty()
		Audio.quit_game()
		return
	_closing_run = false
	# 백그라운드에서는 저장 결과 알림이 생략되므로 복귀 후 성공 시 안내를 해제한다.
	_checkpoint_failed = true
	_retry_background_save = _backgrounded
	overlay.set_checkpoint_notice("저장 실패로 종료 취소 · 저장 공간을 확인하세요")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_requested()


func _on_interruption_changed(active: bool) -> void:
	if active:
		_on_app_background()
	else:
		_on_app_foreground()


func _on_app_background() -> void:
	if _backgrounded or _closing_run:
		return
	_backgrounded = true
	_replay_warnings = true
	if Game.settlement_pending:
		if is_instance_valid(overlay):
			overlay.cancel_settlement_exit()
		Game.save_run_result()
		return
	if not Game.running or player == null:
		return
	_retry_background_save = not _dev_mode and not _save_progress()
	if not _dev_mode and not _retry_background_save:
		PlayGames.flush_cloud_if_dirty()
	_pause_for_interruption("앱 전환")
	if not _dev_mode and overlay._pause_visible and not _retry_background_save:
		overlay.show_checkpoint_saved()


func _pause_for_interruption(reason: String) -> void:
	if not Game.running or _end_shown or not is_instance_valid(overlay):
		return
	if overlay._levelup_visible or overlay._relic_visible:
		overlay.pause_after_rewards(reason)
		return
	if overlay.is_blocking() or get_tree().paused:
		return
	# 중단 직전의 짧은 피격 연출과 터치 입력을 재개 시점에 넘기지 않는다.
	Engine.time_scale = 1.0
	if is_instance_valid(touch_controls):
		touch_controls._reset()
		touch_controls.visible = false
	overlay._show_pause(reason)


func _on_app_foreground() -> void:
	if not _backgrounded:
		return
	_backgrounded = false
	if _retry_background_save:
		_retry_background_save = false
		if Game.running and not Game.settlement_pending:
			# 백그라운드에서 타이머가 만료됐다면 복귀 시 최신 상태로 다시 시도한다.
			if _checkpoint_failed and _checkpoint_retry == null:
				_retry_checkpoint()
			else:
				_save_progress()
	if Game.settlement_pending:
		Game.save_run_result()
		return
	if not Game.running or overlay == null:
		return
	# Returning from the home screen must not spend the player's pause buffer
	# or auto-run the fight. Keep the pause menu up until they choose continue.
	if overlay.is_blocking() or get_tree().paused:
		if overlay._pause_visible:
			get_tree().paused = true
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _ambient_color(progress: float) -> Color:
	var base: Color = Game.stage_data()["tint"]
	if LightRig.lit_enabled():
		var night := Color(0.20, 0.23, 0.32)
		var dawn := Color(0.58, 0.49, 0.39)
		var amb := night.lerp(dawn, pow(clampf(progress, 0.0, 1.0), 2.8))
		return Color(amb.r * base.r, amb.g * base.g, amb.b * base.b, 1.0)
	# Native GL fallback needs a little more ambient because its point lights
	# are additive and capped, but still keeps the lantern-lit night mood.
	var native_night := Color(0.10, 0.13, 0.20)
	var native_dawn := Color(0.58, 0.50, 0.40)
	var native_amb := native_night.lerp(native_dawn, pow(clampf(progress, 0.0, 1.0), 2.8))
	return Color(native_amb.r * base.r, native_amb.g * base.g, native_amb.b * base.b, 1.0)


func _process(delta: float) -> void:
	if player != null and is_instance_valid(player):
		var st := Game.stage_data()
		var p := clampf(Game.time / float(st["duration"]), 0.0, 1.0)
		canvas_mod.color = _ambient_color(p)
		var ratio := clampf(player.hp / maxf(1.0, player.max_hp), 0.0, 1.0)
		Haptics.set_low_hp(Game.running and ratio < 0.3, 1.0 - ratio)
		if Game.running and not get_tree().paused and ratio > 0.0:
			# 앱 전환 때 끊긴 경고만 다시 알리고 공격의 남은 시간과 조준점은 유지한다.
			if _replay_warnings and not Audio.interrupted:
				_replay_warnings = false
				_health_warning = 0
				for enemy in manager.enemies:
					if is_instance_valid(enemy):
						enemy.replay_attack_warnings()
			_update_health_warning(ratio)
			_pressure_timer -= delta
			if _pressure_timer <= 0.0:
				_pressure_timer = 0.5
				Audio.update_pressure(manager.query_circle(player.global_position, 175.0).size(), ratio)
		if hud != null and hud.has_method("tick"):
			hud.tick(delta)
		if Game.running and not _dev_mode and not get_tree().paused:
			_checkpoint_timer -= delta
			if _checkpoint_timer <= 0.0:
				_checkpoint_timer = 8.0
				Game.autosave_run(player, overlay.pending_reward_ids() if overlay != null else [])
			_check_relics()


func _update_health_warning(ratio: float) -> void:
	# 음소거 중에는 단계를 소비하지 않고, 해제 시 현재 체력에 맞는 경고만 울린다.
	if Settings.volumes["warning"] == 0 or Audio.interrupted:
		_health_warning = 0
		return
	# 각 경계보다 5%p 이상 회복한 뒤에만 같은 경고를 다시 허용한다.
	if ratio >= 0.35 and _health_warning > 0:
		Audio.stop_heartbeat()
		_health_warning = 0
	elif ratio < 0.10 and _health_warning < 2:
		# 반복 제한 중에는 경고 단계를 소비하지 않고 여전히 위급할 때만 다시 알린다.
		if Audio.play_cue("체력 10%", 0.0):
			_health_warning = 2
	elif ratio < 0.30 and _health_warning == 0:
		if Audio.play_cue("체력 30%", 0.0):
			_health_warning = 1
	elif ratio >= 0.15 and _health_warning == 2:
		Audio.stop_heartbeat()
		_health_warning = 1


func _save_paused_run() -> void:
	# 앱 전환과 창 닫기는 각 처리 경로에서 직접 저장한다.
	if _backgrounded or _closing_run or _dev_mode or not Game.running or not overlay._pause_visible:
		return
	_save_progress()


func _review_daily() -> void:
	if Game.settlement_pending or not Game.is_daily():
		return
	# 전날의 이어하기 기록은 오늘의 조건을 확인하고 교체를 확정할 때까지 보존한다.
	if Game.running and not _dev_mode and not _save_progress():
		return
	var tree := get_tree()
	if tree.change_scene_to_file(Game.STAGE_SELECT_SCENE) != OK:
		overlay._show_transition_error("오늘의 도전을 열지 못했습니다. 다시 시도하세요.")
		return
	Game.open_daily_on_select = true
	Game.running = false
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	tree.paused = false


func _save_and_leave() -> void:
	if _dev_mode or not Game.running or not overlay._pause_visible:
		return
	if not _save_progress():
		return
	var tree := get_tree()
	Game.running = false
	if tree.change_scene_to_file(Game.TITLE_SCENE) != OK:
		Game.running = true
		overlay.show_save_error("저장 완료 · 로비로 이동할 수 없습니다")
		return
	Engine.time_scale = 1.0
	Audio.duck_music(false)
	tree.paused = false


func _save_progress() -> bool:
	if _dev_mode or not Game.running or player == null:
		return false
	_checkpoint_timer = 8.0
	var ids: Array = overlay.pending_reward_ids() if overlay != null else []
	var saved := Game.save_run_checkpoint(player, ids)
	_on_checkpoint_result(saved)
	return saved


func _on_checkpoint_result(saved: bool) -> void:
	if saved:
		_checkpoint_recovered()
		if overlay._pause_visible and not _backgrounded:
			overlay.show_checkpoint_saved()
		return
	if _dev_mode or _backgrounded or _end_shown or player.dead:
		return
	if _checkpoint_failed:
		if _checkpoint_retry == null:
			overlay.set_checkpoint_notice("전투 미저장 · 저장 공간을 확인해 주세요")
		return
	_checkpoint_failed = true
	overlay.set_checkpoint_notice("저장 실패 · 잠시 후 다시 저장합니다")
	Game.warning.emit("전투 저장 실패 · 잠시 후 다시 저장합니다", 3.0)
	_checkpoint_retry = get_tree().create_timer(3.0, true, false, true)
	_checkpoint_retry.timeout.connect(_retry_checkpoint)


func _retry_checkpoint() -> void:
	_checkpoint_retry = null
	if _backgrounded or not Game.running or Game.settlement_pending or _end_shown:
		return
	# 이전 기록을 덮어쓰지 않도록 재시도 시점의 카드와 전투 상태를 다시 수집한다.
	if not _save_progress():
		Game.warning.emit("전투 미저장 · 저장 공간을 확인해 주세요", 4.5)


func _checkpoint_recovered() -> void:
	if not _checkpoint_failed:
		return
	_checkpoint_failed = false
	if _checkpoint_retry != null:
		_checkpoint_retry.timeout.disconnect(_retry_checkpoint)
		_checkpoint_retry = null
	overlay.set_checkpoint_notice("")
	if Game.running and not _backgrounded and not _end_shown:
		Game.warning.emit("전투 기록 저장 완료", 2.0)


func _check_relics(saved_ids: Array = []) -> void:
	if overlay == null or overlay.is_blocking() or player == null:
		return
	if _levelup_pending or Game.pending_levelups > 0:
		return
	if not RelicData.offer_due(_relic_index, Game.time):
		return
	var choices: Array = player.relic_choices(3, saved_ids)
	_relic_index += 1
	if not choices.is_empty():
		overlay.show_relics(choices)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_pause_from_input()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
			_toggle_pause_from_input()


func _toggle_pause_from_input() -> void:
	if overlay == null or not Game.running:
		return
	if overlay.is_blocking():
		return
	overlay.toggle_pause()
	get_viewport().set_input_as_handled()


func _on_back_requested() -> void:
	if _backgrounded:
		return
	if Game.settlement_pending:
		if is_instance_valid(overlay) and overlay.cancel_settlement_exit():
			return
		if not Game.save_run_result() and is_instance_valid(overlay):
			overlay.request_settlement_exit()
		return
	# Android back: close settings, then pause, then leave the run.
	if overlay != null and overlay._settings_panel != null and overlay._settings_panel.visible:
		overlay._settings_panel.go_back()
		return
	if overlay != null and overlay._end_visible:
		overlay._go_stage_select()
		return
	if overlay != null and Game.running:
		if overlay._pause_visible or (overlay._levelup_visible and overlay._guide.visible):
			overlay._resume()
		elif not overlay.is_blocking():
			overlay.toggle_pause()
		return
	Game.go_title()


func _on_level_up_requested() -> void:
	if _levelup_pending or overlay == null:
		return
	_levelup_pending = true
	player.invuln = maxf(player.invuln, 1.0)
	FX.levelup_burst(player.global_position + Vector2(0, -10))
	FX.flash(Color(1.0, 0.9, 0.6), 0.28, 0.6)
	Audio.play("levelup", 1.0, -2.0)
	Haptics.play("levelup")
	Audio.duck_music(true)
	# 피격 연출의 시간 배율은 무시하되 일시정지 메뉴가 열리면 강화 전환도 멈춘다.
	await get_tree().create_timer(0.32, false, false, true).timeout
	_levelup_pending = false
	if not Game.running:
		return
	get_tree().paused = true
	overlay.show_levelup(player.get_upgrade_choices(3))


func _on_run_ended(victory: bool, boss_killed: bool) -> void:
	if _end_shown:
		return
	_end_shown = true
	manager.clear_enemy_projectiles()
	Engine.time_scale = 1.0
	Audio.clear_battle_warnings()
	Audio.duck_music(true)
	# 격파음과 마지막 피격음이 먼저 들리도록 결과 연출 안에서 시작 시점을 나눈다.
	var lead := 0.32 if victory and boss_killed else (0.0 if victory else 0.18)
	var result_sound := create_tween().set_ignore_time_scale(true)
	result_sound.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var cue := Audio.play.bind("victory" if victory else "gameover", 1.0, -2.0 if victory else -1.0)
	result_sound.tween_callback(cue).set_delay(lead)
	if victory:
		FX.levelup_burst(player.global_position)
		FX.flash(Color(1.0, 0.95, 0.75), 0.55, 1.2)
		FX.grade(Color(0.9, 0.75, 0.5), 0.2, 2.0)
		FX.shake(8.0, 0.6)
	await get_tree().create_timer(1.6 if victory else 1.2, true, false, true).timeout
	# 승패 연출 뒤 캠프 음악으로 이어서 결과 열람과 로비 복귀 때 같은 곡을 유지한다.
	Audio.play_theme(Audio.CAMP)
	get_tree().paused = true
	overlay.show_end(victory, boss_killed)
	# 결과 화면의 음량 감쇠를 반영한 뒤 전환 시간을 적용한다.
	Audio.set_music_volume(-18.0, 0.65)


func _capture_abilities() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	player.ultimate_charge = player.ultimate_max
	Game.levelup_open = true
	var kinds := ["blob", "drone", "grey", "blob", "jelly", "drone", "blob", "grey", "jelly", "blob"]
	for i in kinds.size():
		var a := TAU * float(i) / float(kinds.size()) + 0.1
		manager.spawn_enemy(kinds[i], player.global_position + Vector2.from_angle(a) * (150.0 + (i % 3) * 40.0), false)
	await get_tree().create_timer(0.4, true, false, true).timeout
	player._try_dash(Vector2.RIGHT)
	await get_tree().create_timer(0.12, true, false, true).timeout
	player._try_ultimate()
	await get_tree().create_timer(0.35, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("abilities")


func _test_abilities() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	player.ultimate_charge = player.ultimate_max
	Game.levelup_open = true
	for i in 8:
		var a := TAU * float(i) / 8.0
		manager.spawn_enemy("blob", player.global_position + Vector2.from_angle(a) * 160.0, false)
	await get_tree().create_timer(0.3, true, false, true).timeout
	player._try_dash(Vector2.RIGHT)
	if player.dash_time <= 0.0 or player.dash_cd <= 0.0:
		push_error("대시가 발동하지 않았습니다.")
		Audio.quit_game(1)
		return
	await get_tree().create_timer(0.1, true, false, true).timeout
	var charge_before: float = player.ultimate_charge
	player._try_ultimate()
	if player.ultimate_charge >= charge_before:
		push_error("궁극기가 충전량을 소모하지 않았습니다.")
		Audio.quit_game(1)
		return
	await get_tree().create_timer(2.0, true, false, true).timeout
	print("ABILITY TEST OK dash_cd=", player.dash_cd, " charge=", player.ultimate_charge,
		" kills=", Game.kills, " enemies=", manager.enemies.size())
	Audio.quit_game()


func _prepare_new_skills(level: int = 4) -> void:
	for id in ["meteor", "chain", "singularity", "blades"]:
		if not player.weapon_levels.has(id):
			player.add_weapon(id)
		while int(player.weapon_levels.get(id, 0)) < level:
			player.upgrade_weapon(id)
	player.recalc_stats()


func _test_new_skills() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	manager.spawn_timer = 999.0
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	player.invuln = 999.0
	var kills_before := Game.kills
	_prepare_new_skills(4)
	var kinds := ["blob", "grey", "jelly", "drone", "mech"]
	for i in 30:
		var a := TAU * float(i) / 30.0 + 0.17
		var d := 145.0 + float(i % 5) * 30.0
		manager.spawn_enemy(kinds[i % kinds.size()], player.global_position + Vector2.from_angle(a) * d, false)
	await get_tree().create_timer(4.2, true, false, true).timeout
	var new_weapons_ok := true
	for id in ["meteor", "chain", "singularity", "blades"]:
		if int(player.weapon_levels.get(id, 0)) < 4:
			new_weapons_ok = false
	var slots_ok: bool = hud != null and hud._weapon_slots.size() == 8
	var kills_gained := Game.kills - kills_before
	print("NEW SKILLS TEST weapons=%s slots=%s kills=%d enemies=%d levels=%s" % [
		new_weapons_ok, slots_ok, kills_gained, manager.enemies.size(), player.weapon_levels,
	])
	if not new_weapons_ok or not slots_ok or kills_gained < 5:
		push_error("NEW SKILLS TEST FAILED")
		Audio.quit_game(1)
		return
	print("NEW SKILLS TEST OK")
	Audio.quit_game()


func _test_balance() -> void:
	# 진화로 기존 무기가 교체되므로 전탄 명중 기준 초당 직격 피해가 줄면 안 된다.
	for base_id in ["moon_shot", "pulse", "laser", "meteor", "chain", "singularity", "satellite", "blades"]:
		for level in range(2, 7):
			if _direct_dps(GameData.weapon_stats(base_id, level)) < _direct_dps(GameData.weapon_stats(base_id, level - 1)):
				push_error("강화 후 직격 피해 감소: %s Lv.%d" % [base_id, level])
				Audio.quit_game(1)
				return
		var evo_id := String(GameData.evolution_for(base_id)["id"])
		var base := GameData.weapon_stats(base_id, 6)
		var evo := GameData.weapon_stats(evo_id, 1)
		if _direct_dps(evo) < _direct_dps(base):
			push_error("진화 후 직격 피해 감소: " + evo_id)
			Audio.quit_game(1)
			return
	var reqs: Array = []
	for lv in [1, 2, 5, 10, 20, 30]:
		reqs.append(GameData.xp_requirement(int(lv)))
	var spawn_at_60 := GameData.spawn_interval("forest", 60.0, "normal")
	print("BALANCE TEST xp=%s spawn60=%.3f" % [reqs, spawn_at_60])
	if int(reqs[3]) < 150 or int(reqs[4]) < 350 or spawn_at_60 > 0.65:
		push_error("BALANCE TEST FAILED")
		Audio.quit_game(1)
		return
	print("BALANCE TEST OK")
	Audio.quit_game()


func _direct_dps(stats: Dictionary) -> float:
	var count := 1
	for key in ["count", "strikes", "beams", "chains"]:
		count *= int(stats.get(key, 1))
	if stats.has("spin"):
		# 한 지점에서 회전당 한 번씩 맞는 적의 피격 간격과 재피격 제한을 비교한다.
		return float(stats["damage"]) / maxf(TAU / (count * float(stats["spin"])), float(stats["hit_cd"]))
	return float(stats["damage"]) * count / float(stats["cooldown"])


func _test_late_balance() -> void:
	# Benchmarks the late campaign: a fully built bear against end-of-stage
	# enemies, so the 6-15 HP curve stays in line with player power.
	await get_tree().create_timer(0.8, true, false, true).timeout
	Game.time = 216.0
	manager.spawn_timer = 999.0
	manager.boss_spawned = true
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	player.invuln = 999.0
	for id in ["core", "star", "coolant", "armor", "heart"]:
		player.passive_levels[id] = 5
	for id in ["moon_shot", "satellite", "pulse", "laser", "meteor", "chain",
			"singularity", "blades"]:
		if not player.weapon_levels.has(id):
			player.add_weapon(id)
		while int(player.weapon_levels.get(id, 0)) < 6:
			player.upgrade_weapon(id)
	player.recalc_stats()
	for id in ["moon_shot", "satellite", "pulse", "laser"]:
		player.evolve_weapon(id)
	var pair: Array = GameData.NEW_STAGE_ENEMIES.get(GameData.chapter_of(Game.stage_id), ["dune_stalker", "sand_spitter"])
	var start_hp := 0.0
	for i in 64:
		var a := TAU * float(i) / 64.0
		manager.spawn_enemy(String(pair[i % 2]),
			player.global_position + Vector2.from_angle(a) * (230.0 + float(i % 4) * 45.0), false)
	for e in manager.enemies:
		if is_instance_valid(e):
			start_hp += e.max_hp
	var kills_before := Game.kills
	await get_tree().create_timer(8.0, true, false, true).timeout
	var alive := 0
	var alive_hp := 0.0
	for e in manager.enemies:
		if is_instance_valid(e) and not e.dead:
			alive += 1
			alive_hp += e.hp
	var hp_scale := GameData.enemy_hp_mult(Game.stage_id, Game.time, Game.difficulty_id)
	var kills := Game.kills - kills_before
	print("LATE BALANCE TEST stage=%s scale=%.2f kills=%d alive=%d dealt=%.0f dps=%.0f" % [
		Game.stage_id, hp_scale, kills, alive,
		start_hp - alive_hp, (start_hp - alive_hp) / 8.0,
	])
	if kills < 16:
		push_error("LATE BALANCE TEST FAILED")
		Audio.quit_game(1)
		return
	print("LATE BALANCE TEST OK")
	Audio.quit_game()


func _has_bench_arg() -> bool:
	for a in _args:
		if a.begins_with("--bench-enemies="):
			return true
	return false


func _bench_enemies() -> void:
	var count := 200
	for a in _args:
		if a.begins_with("--bench-enemies="):
			count = maxi(1, int(a.substr(16)))
	await get_tree().create_timer(0.8, true, false, true).timeout
	if "--bench-no-bloom" in _args:
		Settings.bloom = false
	Game.time = 200.0
	manager.spawn_timer = 99999.0
	manager.boss_spawned = true
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	player.invuln = 999.0
	var idle := "--bench-idle" in _args
	if not idle:
		for id in ["core", "star", "coolant", "armor", "heart"]:
			player.passive_levels[id] = 5
		for id in ["moon_shot", "satellite", "pulse", "laser", "meteor", "chain",
				"singularity", "blades"]:
			if not player.weapon_levels.has(id):
				player.add_weapon(id)
			while int(player.weapon_levels.get(id, 0)) < 6:
				player.upgrade_weapon(id)
		player.recalc_stats()
		for id in ["moon_shot", "satellite", "pulse", "laser"]:
			player.evolve_weapon(id)
	var pair: Array = GameData.NEW_STAGE_ENEMIES.get(GameData.chapter_of(Game.stage_id), ["blob", "drone"])
	for i in count:
		var a := TAU * float(i) / float(count)
		var d := 120.0 + float(i % 9) * 110.0
		manager.spawn_enemy(String(pair[i % 2]),
			player.global_position + Vector2.from_angle(a) * d, false)
	await get_tree().create_timer(2.0, true, false, true).timeout
	var frames := 0
	var process_time := 0.0
	var alive_sum := 0
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 6_000_000:
		await get_tree().process_frame
		frames += 1
		process_time += Performance.get_monitor(Performance.TIME_PROCESS)
		var missing: int = count - manager.enemies.size()
		for i in mini(missing, 12):
			var a := randf() * TAU
			manager.spawn_enemy(String(pair[i % 2]),
				player.global_position + Vector2.from_angle(a) * randf_range(500.0, 900.0), false)
		alive_sum += manager.enemies.size()
	var seconds := maxf(0.001, float(Time.get_ticks_usec() - start) / 1000000.0)
	print("BENCH enemies=%d idle=%s fps=%.1f proc_ms=%.2f alive=%.0f draw=%d objects=%d" % [
		count, idle, float(frames) / seconds, process_time / float(frames) * 1000.0,
		float(alive_sum) / float(maxi(1, frames)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
	])
	Audio.quit_game()


func _test_relics() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	var errors: Array = []
	var hp_before: float = player.max_hp
	var damage_before: float = player.damage_mult
	if not player.add_relic("moon_heart"):
		errors.append("moon_heart add failed")
	if player.damage_mult <= damage_before:
		errors.append("moon_heart did not raise damage")
	if player.max_hp >= hp_before:
		errors.append("moon_heart did not lower max hp")
	if not player.add_relic("phoenix_heart"):
		errors.append("phoenix_heart add failed")
	if player.revive_charges != 1:
		errors.append("revive charges=%d" % player.revive_charges)
	if not player.add_relic("moon_lens"):
		errors.append("moon_lens add failed")
	if player.xp_mult <= 1.0:
		errors.append("xp mult=%.2f" % player.xp_mult)
	if player.add_relic("moon_heart"):
		errors.append("duplicate relic accepted")
	player.invuln = 0.0
	player.hp = 1.0
	player.take_damage(999.0)
	if player.dead or player.hp <= 0.0:
		errors.append("revive did not save the bear")
	if player.revive_charges != 0:
		errors.append("revive not consumed")
	var choices: Array = RelicData.random_choices(3, player.relics)
	if choices.size() != 3:
		errors.append("choices=%d" % choices.size())
	else:
		overlay.show_relics(choices)
		await get_tree().process_frame
		if not overlay.is_blocking():
			errors.append("relic overlay not blocking")
		overlay._choose_relic(0)
		await get_tree().process_frame
		if player.relics.size() != 4:
			errors.append("overlay choice not applied")
	_relic_index = 0
	Game.time = 45.1
	var relics_before: int = player.relics.size()
	_check_relics()
	await get_tree().process_frame
	if not overlay.is_blocking():
		errors.append("timed relic trigger did not open")
	else:
		overlay._choose_relic(0)
		await get_tree().process_frame
		if player.relics.size() != relics_before + 1:
			errors.append("timed relic choice not applied")
	print("RELICS TEST relics=%s max_hp=%.0f damage=%.2f xp=%.2f errors=%s" % [
		player.relics, player.max_hp, player.damage_mult, player.xp_mult, errors,
	])
	if not errors.is_empty():
		push_error("RELICS TEST FAILED")
		Audio.quit_game(1)
		return
	print("RELICS TEST OK")
	Audio.quit_game()


func _capture_relics() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	player.invuln = 999.0
	var choices: Array = RelicData.random_choices(3, [])
	overlay.show_relics(choices)
	await get_tree().create_timer(0.5, true, false, true).timeout
	await _capture("relics")


func _test_world_expansion() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	player.invuln = 999.0
	manager.spawn_timer = 999.0
	var obstacles_ok: bool = manager.obstacle_list.size() >= 10
	var first_obstacle = manager.obstacle_list[0] if obstacles_ok else null
	var obstacle_hp := 0.0
	var obstacle_destroyed := false
	if first_obstacle != null and is_instance_valid(first_obstacle):
		obstacle_hp = first_obstacle.hp
		manager.damage_obstacles_circle(first_obstacle.global_position, 10.0, 999.0)
		await get_tree().create_timer(0.15, true, false, true).timeout
		obstacle_destroyed = not is_instance_valid(first_obstacle) or first_obstacle.dead
	var collision_ok := true
	if not manager.obstacle_list.is_empty():
		var o = manager.obstacle_list[0]
		if is_instance_valid(o):
			var resolved: Vector2 = manager.resolve_obstacles(o.global_position, player.radius)
			collision_ok = resolved.distance_to(o.global_position) >= o.radius + player.radius - 0.5
	for kind in ["thorn", "moth", "larva", "sporeling", "crawler", "nullifier"]:
		manager.spawn_enemy(kind, player.global_position + Vector2(randf_range(-260, 260), randf_range(-200, 200)), true)
	var schedule: Array = Game.stage_data().get("minibosses", [])
	var first_mini := 70.0
	if not schedule.is_empty():
		first_mini = float(schedule[0][0])
	Game.time = first_mini + 0.2
	manager.boss_spawned = false
	await get_tree().create_timer(0.5, true, false, true).timeout
	var mini_ok: bool = Game.miniboss != null and is_instance_valid(Game.miniboss) and Game.miniboss.miniboss
	for mini_kind in ["moon_stalker", "spore_mother", "hive_tyrant", "bulwark", "void_reaver"]:
		manager._spawn_miniboss(mini_kind)
	await get_tree().create_timer(0.8, true, false, true).timeout
	var new_enemies := 0
	for e in manager.enemies:
		if is_instance_valid(e) and String(e.kind) in ["thorn", "moth", "larva", "sporeling", "crawler", "nullifier"]:
			new_enemies += 1
	print("WORLD EXPANSION TEST obstacles=%d hp=%.0f destroyed=%s collision=%s mini=%s new_enemies=%d" % [
		manager.obstacle_list.size(), obstacle_hp, obstacle_destroyed, collision_ok, mini_ok, new_enemies,
	])
	if not obstacles_ok or not obstacle_destroyed or not collision_ok or not mini_ok or new_enemies < 4:
		push_error("WORLD EXPANSION TEST FAILED")
		Audio.quit_game(1)
		return
	print("WORLD EXPANSION TEST OK")
	Audio.quit_game()


func _capture_world_expansion() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	player.invuln = 999.0
	manager.spawn_timer = 999.0
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.2
		manager.spawn_enemy(["thorn", "moth", "larva", "sporeling", "crawler", "nullifier"][i],
			player.global_position + Vector2.from_angle(a) * (190.0 + i * 20.0), false)
	Game.time = 70.2
	manager.boss_spawned = true
	await get_tree().create_timer(1.5, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("world_expansion")


func _test_progression() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	Game.stage_records.clear()
	var forest_open := Game.is_stage_unlocked("forest")
	var hive_locked := not Game.is_stage_unlocked("hive")
	Game.record_stage_result("forest", "normal", true, false, 200.0, 10, 100)
	var hive_open := Game.is_stage_unlocked("hive")
	var ship_locked := not Game.is_stage_unlocked("ship")
	Game.record_stage_result("hive", "normal", true, false, 200.0, 12, 120)
	Game.record_stage_result("ship", "normal", true, false, 200.0, 14, 140)
	Game.record_stage_result("crater", "normal", true, false, 200.0, 16, 160)
	var void_open := Game.is_stage_unlocked("void")
	var dunes_locked := not Game.is_stage_unlocked("dunes")
	Game.record_stage_result("void", "normal", true, false, 200.0, 18, 180)
	var dunes_open := Game.is_stage_unlocked("dunes")
	var frost_locked := not Game.is_stage_unlocked("frost")
	# Walk the rest of the chain: clearing each front opens exactly the next one.
	var chain_ok := dunes_open and frost_locked
	for i in range(5, GameData.STAGE_ORDER.size() - 1):
		var cleared_id: String = GameData.STAGE_ORDER[i]
		var next_id: String = GameData.STAGE_ORDER[i + 1]
		Game.record_stage_result(cleared_id, "normal", true, false, 200.0, 20 + i, 200 + i)
		chain_ok = chain_ok and Game.is_stage_unlocked(next_id)
		if i + 2 < GameData.STAGE_ORDER.size():
			chain_ok = chain_ok and not Game.is_stage_unlocked(GameData.STAGE_ORDER[i + 2])
	var sheet: Texture2D = load(CharacterData.sheet(Game.selected_character))
	var frame_width := sheet.get_width() / 4
	var frame_height := sheet.get_height() / 5
	var diagonal_ok := sheet.get_height() % 5 == 0 and sheet.get_width() % 4 == 0
	player._update_facing(Vector2(1, 1).normalized())
	diagonal_ok = diagonal_ok and player._row == 1
	player._update_facing(Vector2(-1, 1).normalized())
	diagonal_ok = diagonal_ok and player._row == 1 and player._flip
	player._update_facing(Vector2(1, -1).normalized())
	diagonal_ok = diagonal_ok and player._row == 3
	# 대각선 프레임이 정면·후면 그림과 다른지 확인한다.
	var sheet_img := sheet.get_image()
	var front_diag_differs := false
	var back_diag_differs := false
	for x in frame_width:
		for y in frame_height:
			if sheet_img.get_pixel(x, frame_height + y) != sheet_img.get_pixel(x, y):
				front_diag_differs = true
			if sheet_img.get_pixel(x, 3 * frame_height + y) != sheet_img.get_pixel(x, 4 * frame_height + y):
				back_diag_differs = true
	diagonal_ok = diagonal_ok and front_diag_differs and back_diag_differs
	var content_ok := GameData.STAGE_ORDER.size() == 20 \
		and GameData.STAGES.size() == 20 \
		and GameData.CHAPTER_BOSSES.size() == 20 \
		and GameData.campaign_order().size() == 200 \
		and GameData.NEW_STAGE_ENEMIES.size() == 15 \
		and GameData.NEW_STAGE_OBSTACLES.size() == 15
	for id in ["dunes", "frost", "mire", "ruins", "citadel", "trench", "sunspot", "maze", "orbit",
			"dawn", "mirror", "chrono", "grave", "heart", "genesis"]:
		var st: Dictionary = GameData.stage(id)
		content_ok = content_ok and GameData.ENEMIES.has(String(st["boss"]))
		content_ok = content_ok and st.has("ground") and st.has("thumb")
		content_ok = content_ok and (st["enemies"] as Array).size() == 2
		for eid in st["enemies"]:
			content_ok = content_ok and GameData.ENEMIES.has(String(eid))
		for eid in st["enemy_icons"]:
			content_ok = content_ok and GameData.ENEMIES.has(String(eid))
		for mini in st["minibosses"]:
			content_ok = content_ok and GameData.ENEMIES.has(String(mini[1]))
		for relic in GameData.NEW_STAGE_OBSTACLES[id]:
			content_ok = content_ok and GameData.DESTRUCTIBLES.has(String(relic))
	for id in ["dune_queen", "frost_colossus", "mire_mother", "iron_executor",
			"citadel_guardian", "trench_devourer", "solar_tyrant", "maze_oracle",
			"orbit_breaker", "dawn_seraph", "mirror_warden", "chrono_devourer",
			"grave_collector", "moon_captain", "genesis_mother"]:
		content_ok = content_ok and GameData.ENEMIES.has(id)
	var unique_kind := GameData.chapter_enemy_id("forest_05")
	manager.spawn_enemy(unique_kind, player.global_position + Vector2(120, 0), false)
	var unique_spawn_ok := false
	for e in manager.enemies:
		if is_instance_valid(e) and String(e.get("kind")) == unique_kind:
			unique_spawn_ok = true
	content_ok = content_ok and unique_spawn_ok
	print("PROGRESSION TEST stages=%d forest=%s hive_locked=%s hive=%s ship_locked=%s void=%s dunes_locked=%s dunes=%s chain=%s diagonal=%s content=%s" % [
		GameData.STAGE_ORDER.size(), forest_open, hive_locked, hive_open, ship_locked,
		void_open, dunes_locked, dunes_open, chain_ok, diagonal_ok, content_ok,
	])
	if not forest_open or not hive_locked or not hive_open or not ship_locked \
			or not void_open or not dunes_locked or not dunes_open or not chain_ok \
			or not diagonal_ok or not content_ok:
		push_error("PROGRESSION TEST FAILED")
		Audio.quit_game(1)
		return
	print("PROGRESSION TEST OK")
	Audio.quit_game()


func _capture_crit() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	player.invuln = 999.0
	manager.spawn_timer = 999.0
	manager.spawn_enemy("grey", player.global_position + Vector2(150, -10), false)
	await get_tree().create_timer(0.1, true, false, true).timeout
	if not manager.enemies.is_empty():
		var e = manager.enemies.back()
		if is_instance_valid(e):
			e.take_damage(999.0, true, player.global_position, 10.0)
	await get_tree().create_timer(0.18, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("crit")


func _capture_new_skills() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	manager.spawn_timer = 999.0
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	player.invuln = 999.0
	_prepare_new_skills(5)
	var kinds := ["blob", "grey", "jelly", "drone", "mech"]
	for i in 34:
		var a := TAU * float(i) / 34.0 + 0.11
		var d := 145.0 + float(i % 5) * 28.0
		manager.spawn_enemy(kinds[i % kinds.size()], player.global_position + Vector2.from_angle(a) * d, i % 11 == 0)
	await get_tree().create_timer(1.35, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("new_skills")


func _capture_evolution() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	_setup_evolution("moon_shot", "core")
	Game.add_xp(12)
	await get_tree().create_timer(1.0, true, false, true).timeout
	await _capture("evolution")


func _capture_evolution_gameplay() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	_setup_evolution("moon_shot", "core")
	Game.add_xp(12)
	await get_tree().create_timer(1.0, true, false, true).timeout
	if overlay != null and overlay.is_blocking():
		overlay._choose(0)
	await get_tree().create_timer(0.5, true, false, true).timeout
	for i in 9:
		var a := TAU * float(i) / 9.0 + 0.2
		manager.spawn_enemy("blob", player.global_position + Vector2.from_angle(a) * 170.0, i == 8)
	await get_tree().create_timer(2.4, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("evolution_gameplay")


func _setup_evolution(base_id: String, passive_id: String) -> void:
	if not player.weapon_levels.has(base_id):
		player.add_weapon(base_id)
	while int(player.weapon_levels.get(base_id, 0)) < 6:
		player.upgrade_weapon(base_id)
	player.passive_levels[passive_id] = maxi(3, int(player.passive_levels.get(passive_id, 0)))
	player.recalc_stats()
	player.check_evolution_ready()


func _test_evolutions() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	var errors: Array = []
	for base in GameData.EVOLUTIONS.keys():
		var evo: Dictionary = GameData.EVOLUTIONS[base]
		if not player.weapon_levels.has(base):
			player.add_weapon(base)
		while int(player.weapon_levels.get(base, 0)) < 6:
			player.upgrade_weapon(base)
		player.passive_levels[String(evo["passive"])] = 3
		player.evolve_weapon(base)
		if String(player.evolutions.get(base, "")) != String(evo["id"]):
			errors.append("%s:evolve" % base)
			continue
		var weapon = player.weapons.get(base)
		if weapon == null or String(weapon.weapon_id()) != String(evo["id"]):
			errors.append("%s:id" % base)
	for i in 14:
		var a := TAU * float(i) / 14.0
		manager.spawn_enemy("blob", player.global_position + Vector2.from_angle(a) * 170.0, false)
	await get_tree().create_timer(3.0, true, false, true).timeout
	print("EVOLUTIONS TEST evolved=%d/%d errors=%s" % [
		player.evolutions.size(), GameData.EVOLUTIONS.size(), errors,
	])
	if player.evolutions.size() != GameData.EVOLUTIONS.size() or not errors.is_empty():
		push_error("EVOLUTIONS TEST FAILED")
		Audio.quit_game(1)
		return
	print("EVOLUTIONS TEST OK")
	Audio.quit_game()


func _test_evolution(which: String) -> void:
	var base := "moon_shot"
	var passive := "core"
	match which:
		"orbit":
			base = "satellite"
			passive = "coolant"
		"gravity":
			base = "pulse"
			passive = "armor"
		"nebula":
			base = "laser"
			passive = "star"
		"galaxy":
			base = "meteor"
			passive = "magnet"
		"life":
			base = "chain"
			passive = "nano"
		"dash":
			base = "singularity"
			passive = "boots"
		"tempest":
			base = "blades"
			passive = "heart"
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	_setup_evolution(base, passive)
	Game.add_xp(12)
	await get_tree().create_timer(1.0, true, false, true).timeout
	if overlay == null or not overlay.is_blocking():
		push_error("EVOLUTION TEST: overlay did not open")
		Audio.quit_game(1)
		return
	overlay._choose(0)
	await get_tree().create_timer(0.6, true, false, true).timeout
	for i in 6:
		var a := TAU * float(i) / 6.0
		manager.spawn_enemy("blob", player.global_position + Vector2.from_angle(a) * 150.0, false)
	await get_tree().create_timer(2.5, true, false, true).timeout
	print("EVOLUTION TEST OK base=", base, " evolutions=", player.evolutions,
		" weapons=", player.weapon_levels, " passives=", player.passive_levels)
	Audio.quit_game()


func _capture_game() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.add_weapon("satellite")
	player.add_weapon("pulse")
	player.add_weapon("laser")
	for i in 3:
		player.upgrade_weapon("moon_shot")
	player.upgrade_weapon("satellite")
	player.upgrade_weapon("laser")
	Game.time = 143.0
	Game.kills = 87
	Game.level = 9
	Game.xp = 34
	Game.xp_need = 61
	Game.kills_changed.emit(Game.kills)
	Game.xp_changed.emit(Game.xp, Game.xp_need, Game.level)
	var kinds := ["blob", "blob", "drone", "drone", "grey", "jelly", "blob", "drone", "grey", "jelly", "blob", "mech"]
	var chapter_id := GameData.chapter_of(Game.stage_id)
	if GameData.NEW_STAGE_ENEMIES.has(chapter_id):
		var pair: Array = GameData.NEW_STAGE_ENEMIES[chapter_id]
		kinds = [String(pair[0]), String(pair[1]), String(pair[0]), String(pair[0]),
			String(pair[1]), String(pair[0]), String(pair[1]), String(pair[0]),
			String(pair[1]), String(pair[0]), String(pair[0]), String(pair[1])]
	elif Game.stage_id == "hive":
		kinds = ["spitter", "bomber", "burrower", "spitter", "blob", "drone", "spitter", "bomber", "brute", "spitter", "burrower", "blob"]
	elif Game.stage_id == "ship":
		kinds = ["sentinel", "phase", "splitter", "drone", "grey", "phase", "sentinel", "splitter", "mech", "phase", "sentinel", "drone"]
	for i in kinds.size():
		var a := TAU * float(i) / float(kinds.size()) + 0.2
		var d := 235.0 + (i % 5) * 36.0
		manager.spawn_enemy(kinds[i], player.global_position + Vector2.from_angle(a) * d, i == 10)
	await get_tree().create_timer(2.0, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	player.invuln = 999.0
	await get_tree().create_timer(0.5, true, false, true).timeout
	if "--capture-diagonal" in _args:
		player._update_facing(Vector2(1, 1))
		await get_tree().create_timer(0.3, true, false, true).timeout
		await _capture("diagonal")
		return
	var shot := "gameplay" if Game.stage_id == "forest" else "stage_" + Game.stage_id
	if "--touch" in _args:
		shot = "touch_gameplay"
	await _capture(shot)


func _capture_base() -> void:
	await get_tree().create_timer(1.0, true, false, true).timeout
	var kinds := ["blob", "blob", "drone", "grey", "blob", "drone", "jelly", "blob"]
	for i in kinds.size():
		var a := TAU * float(i) / float(kinds.size()) + 0.4
		var d := 150.0 + (i % 3) * 45.0
		manager.spawn_enemy(kinds[i], player.global_position + Vector2.from_angle(a) * d, false)
	await get_tree().create_timer(1.6, true, false, true).timeout
	await _capture("base")


func _capture_lighting() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	player.invuln = 999.0
	Game.time = 66.0
	var kinds := ["blob", "drone", "grey", "jelly", "spitter", "bomber"]
	for i in 18:
		var a := TAU * float(i) / 18.0 + 0.13
		var d := 150.0 + float(i % 5) * 42.0
		manager.spawn_enemy(kinds[i % kinds.size()], player.global_position + Vector2.from_angle(a) * d, i % 7 == 0)
	await get_tree().create_timer(1.7, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("lighting")


func _capture_boss() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.add_weapon("satellite")
	player.add_weapon("pulse")
	player.add_weapon("laser")
	for i in 5:
		player.upgrade_weapon("moon_shot")
		player.upgrade_weapon("laser")
	Game.time = 178.0
	Game.level = 18
	Game.kills = 420
	Game.xp = 40
	Game.xp_need = 101
	Game.kills_changed.emit(Game.kills)
	Game.xp_changed.emit(Game.xp, Game.xp_need, Game.level)
	manager.boss_spawned = true
	var pos: Vector2 = player.global_position + Vector2(0, -170)
	manager.spawn_enemy(String(Game.stage_data()["boss"]), pos, false)
	await get_tree().create_timer(1.4, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await get_tree().create_timer(1.2, true, false, true).timeout
	var shot := "boss" if Game.stage_id == "ship" else "boss_" + Game.stage_id
	await _capture(shot)


func _capture_queen() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.add_weapon("satellite")
	player.add_weapon("pulse")
	player.add_weapon("laser")
	for i in 5:
		player.upgrade_weapon("moon_shot")
		player.upgrade_weapon("laser")
	Game.time = 178.0
	Game.level = 18
	Game.kills = 380
	Game.xp = 40
	Game.xp_need = 101
	Game.kills_changed.emit(Game.kills)
	Game.xp_changed.emit(Game.xp, Game.xp_need, Game.level)
	manager.boss_spawned = true
	var pos: Vector2 = player.global_position + Vector2(0, -160)
	manager.spawn_enemy("boss_queen", pos, false)
	await get_tree().create_timer(1.4, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await get_tree().create_timer(1.2, true, false, true).timeout
	await _capture("queen")


func _capture_levelup() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	Game.add_xp(40)
	await get_tree().create_timer(0.7, true, false, true).timeout
	await _capture("levelup")


func _capture_rewards() -> void:
	await get_tree().create_timer(0.9, true, false, true).timeout
	player.invuln = 999.0
	Game.time = 216.0
	Game.level = 18
	Game.kills = 420
	Game.end_run(true, true)
	await get_tree().create_timer(2.0, true, false, true).timeout
	await _capture("rewards")


func _capture_banish() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	Game.add_xp(40)
	await get_tree().create_timer(0.7, true, false, true).timeout
	if overlay != null and overlay.is_blocking():
		overlay._toggle_banish()
	await get_tree().create_timer(0.35, true, false, true).timeout
	await _capture("banish")


func _capture_combo() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	player.invuln = 999.0
	for i in 8:
		var a := TAU * float(i) / 8.0
		manager.spawn_enemy("blob", player.global_position + Vector2.from_angle(a) * 190.0, false)
	Game.kills = 49
	Game.kills_changed.emit(Game.kills)
	await get_tree().create_timer(0.12, true, false, true).timeout
	Game.kills = 50
	Game.kills_changed.emit(Game.kills)
	await get_tree().create_timer(0.15, true, false, true).timeout
	if hud != null:
		hud.warning_panel.visible = false
	await _capture("combo")


func _test_reroll_banish() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	player.invuln = 999.0
	Game.add_xp(40)
	await get_tree().create_timer(1.0, true, false, true).timeout
	if overlay == null or not overlay.is_blocking():
		push_error("REROLL BANISH TEST: overlay did not open")
		Audio.quit_game(1)
		return
	var rerolls_before: int = Game.rerolls
	overlay._reroll()
	await get_tree().create_timer(0.3, true, false, true).timeout
	if Game.rerolls != rerolls_before - 1:
		push_error("REROLL BANISH TEST: reroll count wrong")
		Audio.quit_game(1)
		return
	var target_idx := -1
	for i in overlay._choices.size():
		var kind := String(overlay._choices[i].get("kind", ""))
		if kind in ["weapon", "passive", "evolution"]:
			target_idx = i
			break
	if target_idx < 0:
		push_error("REROLL BANISH TEST: no bannable card")
		Audio.quit_game(1)
		return
	var target_id := String(overlay._choices[target_idx].get("id", ""))
	var banishes_before: int = Game.banishes
	overlay._toggle_banish()
	if not overlay._banish_mode:
		push_error("REROLL BANISH TEST: banish mode did not open")
		Audio.quit_game(1)
		return
	overlay._banish(target_idx)
	if overlay._confirm_goal_banish == target_idx:
		if Game.banishes != banishes_before or player.banned.has(target_id):
			push_error("진화 차단 확인 전에 제외 횟수나 후보가 변경됨")
			Audio.quit_game(1)
			return
		overlay._banish(target_idx)
	await get_tree().create_timer(0.3, true, false, true).timeout
	if Game.banishes != banishes_before - 1:
		push_error("REROLL BANISH TEST: banish count wrong")
		Audio.quit_game(1)
		return
	if not player.banned.has(target_id):
		push_error("REROLL BANISH TEST: player.banned missing ", target_id)
		Audio.quit_game(1)
		return
	for c in overlay._choices:
		if String(c.get("id", "")) == target_id:
			push_error("REROLL BANISH TEST: banned card still offered ", target_id)
			Audio.quit_game(1)
			return
	print("REROLL BANISH TEST OK target=", target_id, " banned=", player.banned,
		" rerolls=", Game.rerolls, " banishes=", Game.banishes,
		" choices=", overlay._choices.size())
	Audio.quit_game()


func _capture_pause() -> void:
	await get_tree().create_timer(0.9, true, false, true).timeout
	Game.time = 142.0
	Game.level = 9
	Game.kills = 88
	overlay.toggle_pause()
	await get_tree().create_timer(0.4, true, false, true).timeout
	await _capture("pause")


func _capture_pause_settings() -> void:
	await get_tree().create_timer(0.9, true, false, true).timeout
	Game.time = 142.0
	Game.level = 9
	Game.kills = 88
	overlay.toggle_pause()
	await get_tree().create_timer(0.3, true, false, true).timeout
	overlay._settings_panel.open()
	await get_tree().create_timer(0.4, true, false, true).timeout
	await _capture("pause_settings")


func _test_settings_effects() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	var old_bloom: bool = Settings.bloom
	var old_shake: bool = Settings.shake
	var old_numbers: bool = Settings.damage_numbers

	Settings.set_option("bloom", false)
	await get_tree().process_frame
	await get_tree().process_frame
	var bloom_value = post_mat.get_shader_parameter("bloom_strength")
	if not is_equal_approx(float(bloom_value), 0.0):
		push_error("SETTINGS EFFECTS: bloom not disabled: ", bloom_value)
		_restore_settings(old_bloom, old_shake, old_numbers)
		Audio.quit_game(1)
		return

	FX._shake_amp = 0.0
	FX._shake_time = 0.0
	Settings.set_option("shake", false)
	FX.shake(10.0, 1.0)
	if FX._shake_amp > 0.0:
		push_error("SETTINGS EFFECTS: shake not disabled")
		_restore_settings(old_bloom, old_shake, old_numbers)
		Audio.quit_game(1)
		return

	var before := 0
	if FX.damage_root != null and is_instance_valid(FX.damage_root):
		before = FX.damage_root.get_child_count()
	Settings.set_option("damage_numbers", false)
	FX.damage_number(player.global_position + Vector2(0, -30), 123.0, Color.WHITE, true)
	var after := 0
	if FX.damage_root != null and is_instance_valid(FX.damage_root):
		after = FX.damage_root.get_child_count()
	if after != before:
		push_error("SETTINGS EFFECTS: damage number was created while disabled")
		_restore_settings(old_bloom, old_shake, old_numbers)
		Audio.quit_game(1)
		return

	_restore_settings(old_bloom, old_shake, old_numbers)
	print("SETTINGS EFFECTS TEST OK bloom=", bloom_value, " shake_amp=", FX._shake_amp,
		" damage_children=", after)
	Audio.quit_game()


func _test_platform_accessibility() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	var errors: Array = []
	var old := {
		"window_mode": Settings.window_mode,
		"vsync": Settings.vsync,
		"fps_limit": Settings.fps_limit,
		"flash_intensity": Settings.flash_intensity,
		"motion_intensity": Settings.motion_intensity,
		"colorblind": Settings.colorblind,
		"high_contrast": Settings.high_contrast,
		"focus_pause": Settings.focus_pause,
		"shake": Settings.shake,
	}
	Settings.set_choice("window_mode", "borderless")
	Settings.set_choice("fps_limit", "60")
	Settings.set_option("vsync", false)
	Settings.set_choice("flash_intensity", "reduced")
	Settings.set_choice("motion_intensity", "reduced")
	Settings.set_choice("colorblind", "deuteranopia")
	Settings.set_option("high_contrast", true)
	Settings.set_option("focus_pause", false)
	Settings.save_settings()
	Settings.load_settings()
	if Settings.window_mode != "borderless":
		errors.append("window mode did not persist")
	if Settings.fps_limit != "60" or Settings.vsync:
		errors.append("display pacing did not persist")
	if Settings.flash_intensity != "reduced" or Settings.motion_intensity != "reduced":
		errors.append("effect intensity did not persist")
	if Settings.colorblind != "deuteranopia" or not Settings.high_contrast:
		errors.append("accessibility palette did not persist")
	if Settings.focus_pause:
		errors.append("focus pause did not persist")
	if not is_equal_approx(Settings.flash_scale_value(), 0.45):
		errors.append("flash scale mismatch")
	if not is_equal_approx(Settings.motion_scale_value(), 0.42):
		errors.append("motion scale mismatch")
	var window_before := Settings.window_mode
	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	Settings._unhandled_input(f11)
	if Settings.window_mode == window_before:
		errors.append("F11 did not toggle window mode")
	Settings.set_choice("window_mode", window_before)
	if overlay != null:
		overlay._settings_panel.open()
		_on_back_requested()
		if overlay._settings_panel.visible:
			errors.append("Android back did not close settings")
		overlay.toggle_pause()
		_on_back_requested()
		if overlay._pause_visible:
			errors.append("Android back did not resume pause")
		var pad_start := InputEventJoypadButton.new()
		pad_start.button_index = JOY_BUTTON_START
		pad_start.pressed = true
		_unhandled_input(pad_start)
		if not overlay._pause_visible:
			errors.append("gamepad START did not pause")
		overlay._resume()

	Settings.set_choice("flash_intensity", "off")
	Settings.set_option("high_contrast", false)
	Settings.set_choice("colorblind", "deuteranopia")
	manager.spawn_enemy_orb(player.global_position + Vector2(120, 0), Vector2.ZERO, 1.0)
	var orb = manager.projectiles.get_child(manager.projectiles.get_child_count() - 1)
	if orb == null or orb.color.b > 0.4:
		errors.append("colorblind orb palette did not apply")
	Settings.set_option("high_contrast", true)
	manager.spawn_enemy_orb(player.global_position + Vector2(140, 0), Vector2.ZERO, 1.0)
	var hc_orb = manager.projectiles.get_child(manager.projectiles.get_child_count() - 1)
	if hc_orb == null or not hc_orb._outline.visible:
		errors.append("high contrast orb outline did not apply")

	FX._shake_amp = 0.0
	FX._shake_time = 0.0
	Settings.set_choice("motion_intensity", "off")
	FX.shake(10.0, 1.0)
	if FX._shake_amp > 0.0:
		errors.append("motion off still shook the camera")
	Settings.set_choice("motion_intensity", "normal")
	FX.shake(10.0, 1.0)
	if FX._shake_amp <= 0.0:
		errors.append("motion normal did not shake the camera")
	FX._shake_amp = 0.0
	FX._shake_time = 0.0

	post_mat.set_shader_parameter("flash", 0.0)
	Settings.set_choice("flash_intensity", "off")
	FX.flash(Color.WHITE, 0.8, 0.1)
	if float(post_mat.get_shader_parameter("flash")) > 0.03:
		errors.append("flash off still flashed")
	Settings.set_choice("flash_intensity", "normal")
	FX.flash(Color.WHITE, 0.8, 0.1)
	if float(post_mat.get_shader_parameter("flash")) < 0.3:
		errors.append("flash normal was too weak")

	manager.clear_enemy_projectiles()
	Settings.set_choice("window_mode", String(old["window_mode"]))
	Settings.set_choice("fps_limit", String(old["fps_limit"]))
	Settings.set_option("vsync", bool(old["vsync"]))
	Settings.set_choice("flash_intensity", String(old["flash_intensity"]))
	Settings.set_choice("motion_intensity", String(old["motion_intensity"]))
	Settings.set_choice("colorblind", String(old["colorblind"]))
	Settings.set_option("high_contrast", bool(old["high_contrast"]))
	Settings.set_option("focus_pause", bool(old["focus_pause"]))
	Settings.set_option("shake", bool(old["shake"]))
	Settings.save_settings()
	if errors.is_empty():
		print("PLATFORM ACCESSIBILITY TEST PASS window=%s fps=%s colorblind=%s" % [
			Settings.window_mode, Settings.fps_limit, Settings.colorblind,
		])
		print("TEST PASS")
	else:
		print("PLATFORM ACCESSIBILITY TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_haptics() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	var errors: Array = []
	var old_haptics := Settings.haptics
	var old_strength := Settings.haptic_strength
	Settings.set_option("haptics", true)
	Settings.set_choice("haptic_strength", "weak")
	var weak := Settings.haptic_scale_value()
	Settings.set_choice("haptic_strength", "strong")
	var strong := Settings.haptic_scale_value()
	if weak >= strong or not is_equal_approx(weak, 0.45):
		errors.append("haptic strength scaling mismatch")
	for event_id in ["tick", "dash", "hurt", "levelup", "relic", "boss", "boss_down", "ultimate"]:
		if not Haptics.EVENTS.has(event_id):
			errors.append("missing haptic event: %s" % event_id)
	var before := Haptics.play_count()
	Haptics.play("boss")
	if Haptics.play_count() <= before or Haptics.last_event() != "boss":
		errors.append("haptic event was not dispatched")
	Settings.set_option("haptics", false)
	var muted_count := Haptics.play_count()
	Haptics.play("hurt")
	if Haptics.play_count() != muted_count:
		errors.append("haptics still fired while disabled")
	Settings.set_choice("haptic_strength", "strong")
	Settings.save_settings()
	Settings.load_settings()
	if Settings.haptics or Settings.haptic_strength != "strong":
		errors.append("haptic settings did not persist")
	Haptics.set_low_hp(false)
	Settings.set_option("haptics", old_haptics)
	Settings.set_choice("haptic_strength", old_strength)
	Settings.save_settings()
	if errors.is_empty():
		print("HAPTICS TEST PASS weak=%.2f strong=%.2f events=%d" % [
			weak, strong, Haptics.EVENTS.size(),
		])
		print("TEST PASS")
	else:
		print("HAPTICS TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_play_games() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	var errors: Array = []
	if PlayGamesConfig.GAME_ID != "583342371197":
		errors.append("Play Games game id mismatch")
	if PlayGamesConfig.OAUTH_CLIENT_ID.is_empty():
		errors.append("OAuth client id missing")
	if PlayGames.status_text().is_empty():
		errors.append("Play Games status text missing")
	if PlayGames.available:
		errors.append("Play Games should be unavailable in this headless test")
	if not PlayGames.PENDING_PATH.ends_with("dalbear_play_games_pending.cfg"):
		errors.append("pending queue path missing")
	if PlayGames.open_play_games_app():
		errors.append("Play Games app launch should be unavailable in this headless test")
	if FileAccess.file_exists(PlayGames.LOCAL_SAVE_PATH):
		var payload := PlayGames._make_cloud_payload()
		var parsed = JSON.parse_string(payload.get_string_from_utf8())
		if not parsed is Dictionary or String(parsed.get("format", "")) != "dalbear-cloud":
			errors.append("cloud save payload is not a DALBEAR bundle")
		elif FileAccess.file_exists(PlayGames.RUN_SAVE_PATH) and not parsed.has("run"):
			errors.append("cloud save payload is missing the run checkpoint")
	if errors.is_empty():
		print("PLAY GAMES TEST PASS available=%s signed_in=%s game_id=%s auto_save=on" % [
			PlayGames.available, PlayGames.signed_in, PlayGamesConfig.GAME_ID,
		])
		print("TEST PASS")
	else:
		print("PLAY GAMES TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_gacha() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var errors: Array = []
	var old_diamonds := Game.diamonds
	var old_pity := Game.gacha_pity
	var old_count := Game.gacha_count
	var old_inventory: Array = Game.inventory.duplicate(true)
	var old_uid := Game.next_item_uid
	var old_shards := Game.shards
	var old_history: Array = Game.gacha_history.duplicate(true)
	var old_free := Game.gacha_free_date
	var old_login := Game.gacha_login_date
	var old_streak := Game.gacha_login_streak
	Game.diamonds = 2000
	Game.gacha_pity = EquipmentData.GACHA_PITY_LIMIT - 1
	var result := Game.gacha_pull(10)
	if not result.get("ok", false):
		errors.append("10-pull failed")
	if (result.get("items", []) as Array).size() != 10:
		errors.append("10-pull item count")
	if Game.diamonds != 1100:
		errors.append("diamond cost mismatch: %d" % Game.diamonds)
	var any_legendary := false
	var any_high := false
	for item in result.get("items", []):
		if String(item.get("rarity", "")) == "legendary":
			any_legendary = true
		if String(item.get("rarity", "")) in ["epic", "legendary"]:
			any_high = true
	if not any_legendary:
		errors.append("pity did not force legendary")
	if not any_high:
		errors.append("10-pull did not include epic+")
	var gacha_legendary := EquipmentData.make_gacha_legendary()
	if String(gacha_legendary.get("rarity", "")) != "legendary" or not bool(gacha_legendary.get("gacha_only", false)):
		errors.append("gacha legendary template invalid")
	Game.diamonds = old_diamonds
	Game.gacha_pity = old_pity
	Game.gacha_count = old_count
	Game.inventory = old_inventory
	Game.next_item_uid = old_uid
	Game.shards = old_shards
	Game.gacha_history = old_history
	Game.gacha_free_date = old_free
	Game.gacha_login_date = old_login
	Game.gacha_login_streak = old_streak
	Game.save_settings()
	if errors.is_empty():
		print("GACHA TEST PASS legendary_pool=%d pity=%d" % [
			EquipmentData.GACHA_LEGENDARIES.size(), EquipmentData.GACHA_PITY_LIMIT,
		])
		print("TEST PASS")
	else:
		print("GACHA TEST FAIL")
		for error in errors:
			print("  ", error)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _restore_settings(bloom: bool, shake: bool, numbers: bool) -> void:
	Settings.set_option("bloom", bloom)
	Settings.set_option("shake", shake)
	Settings.set_option("damage_numbers", numbers)


func _test_settings_close() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	overlay.toggle_pause()
	await get_tree().create_timer(0.3, true, false, true).timeout
	if not overlay._pause_visible:
		push_error("SETTINGS CLOSE TEST: pause did not open")
		Audio.quit_game(1)
		return
	overlay._settings_panel.open()
	await get_tree().create_timer(0.3, true, false, true).timeout
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().create_timer(0.3, true, false, true).timeout
	if overlay._settings_panel.visible:
		push_error("SETTINGS CLOSE TEST: ESC did not close settings")
		Audio.quit_game(1)
		return
	if not overlay._pause_visible or not get_tree().paused:
		push_error("SETTINGS CLOSE TEST: ESC resumed the game instead of returning to pause")
		Audio.quit_game(1)
		return
	print("SETTINGS CLOSE TEST OK pause_visible=", overlay._pause_visible,
		" paused=", get_tree().paused)
	Audio.quit_game()


func _test_equipment_run() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	var errors: Array = []
	if Game.equipped.size() < 11:
		errors.append("hub slots=%d" % Game.equipped.size())
	if player.max_hp <= 100.0:
		errors.append("gear max_hp not applied: %.1f" % player.max_hp)
	if player.damage_mult <= 1.0:
		errors.append("gear damage not applied: %.3f" % player.damage_mult)
	if player.weapon_levels.size() < 2:
		errors.append("two equipped weapons did not start: %s" % player.weapon_levels)
	if not player.weapon_levels.has("moon_shot"):
		errors.append("main weapon missing")
	if not player.weapon_levels.has("satellite"):
		errors.append("secondary weapon missing")
	var bonuses := Game.equipment_bonuses()
	if float(bonuses.get("damage_pct", 0.0)) <= 0.0:
		errors.append("bonus damage missing")
	if errors.is_empty():
		print("EQUIPMENT RUN TEST OK hp=%.1f damage=%.3f weapons=%s armor=%.1f crit=%.3f" % [
			player.max_hp, player.damage_mult, player.weapon_levels, player.armor, player.crit,
		])
	else:
		for error in errors:
			push_error("EQUIPMENT RUN TEST: " + String(error))
		print("EQUIPMENT RUN TEST FAILED: ", errors)
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_touch() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	if touch_controls == null:
		push_error("TOUCH TEST: controls were not created")
		Audio.quit_game(1)
		return
	player.invuln = 999.0
	var start_x: float = player.global_position.x
	touch_controls.move_vector = Vector2(1, 0)
	await get_tree().create_timer(0.25, true, false, true).timeout
	var moved: float = player.global_position.x - start_x
	touch_controls.move_vector = Vector2.ZERO
	touch_controls._joy_origin = Vector2(640, 360)
	touch_controls._update_move(Vector2(700, 360))
	var floating_ok: bool = touch_controls.move_vector.x > 0.5
	touch_controls._joy_origin = Vector2(150, 548)
	touch_controls._knob_pos = Vector2(150, 548)
	touch_controls.move_vector = Vector2.ZERO
	player.ultimate_charge = player.ultimate_max
	touch_controls._dash_requested = true
	await get_tree().create_timer(0.1, true, false, true).timeout
	var dashed: bool = player.dash_cd > 0.0
	var kills_before_ult: int = Game.kills
	touch_controls._ult_requested = true
	await get_tree().create_timer(0.2, true, false, true).timeout
	# 궁극기 타격으로 처치한 적은 발동 직후부터 다시 충전된다.
	var recharge: float = (Game.kills - kills_before_ult) * player.ULTIMATE_PER_KILL
	var ultimate_used: bool = player.ultimate_charge < player.ultimate_max and player.ultimate_charge <= recharge + 0.001
	if moved < 8.0:
		push_error("TOUCH TEST: joystick did not move player (%.1f)" % moved)
		Audio.quit_game(1)
		return
	if not floating_ok:
		push_error("TOUCH TEST: floating joystick origin did not move")
		Audio.quit_game(1)
		return
	if not dashed:
		push_error("TOUCH TEST: dash button did not trigger dash")
		Audio.quit_game(1)
		return
	if not ultimate_used:
		push_error("TOUCH TEST: ultimate button did not consume charge")
		Audio.quit_game(1)
		return
	print("TOUCH TEST OK moved=%.1f floating=%s dash_cd=%.2f ultimate_charge=%.1f" % [
		moved, floating_ok, player.dash_cd, player.ultimate_charge,
	])
	Audio.quit_game()


func _test_enemy_projectile() -> void:
	# 발사 차례가 오기 전에 제거된 적은 대기열에서 안전하게 건너뛴다.
	var removed := Node2D.new()
	manager.queue_spit(removed)
	removed.free()
	manager._advance_spitters(0.0)
	if not manager._spit_queue.is_empty() or manager._spit_delay > 0.0:
		push_error("제거된 적이 발사 차례를 소비함")
		Audio.quit_game(1)
		return
	await get_tree().create_timer(0.8, true, false, true).timeout
	manager.spawn_timer = 999.0
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	await get_tree().create_timer(0.1, true, false, true).timeout
	player.global_position = Vector2.ZERO
	player.invuln = 0.0
	player.hp = player.max_hp
	# 체력 재생으로 피격이 상쇄돼도 실제로 받은 피해는 누적 기록에 남는다.
	var before_static := Game.run_damage_taken
	manager.spawn_enemy_orb(player.global_position + Vector2(0, -12), Vector2.ZERO, 7.0)
	await get_tree().create_timer(0.25, true, false, true).timeout
	var static_damage := Game.run_damage_taken - before_static
	await get_tree().create_timer(0.9, true, false, true).timeout
	player.invuln = 0.0
	player.hp = player.max_hp
	var before_moving := Game.run_damage_taken
	manager.spawn_enemy_orb(player.global_position + Vector2(-120, -12), Vector2(205, 0), 7.0)
	await get_tree().create_timer(0.85, true, false, true).timeout
	var moving_damage := Game.run_damage_taken - before_moving
	await get_tree().create_timer(0.9, true, false, true).timeout
	player.invuln = 0.0
	player.hp = player.max_hp
	var before_fast := Game.run_damage_taken
	manager.spawn_enemy_orb(player.global_position + Vector2(-120, -12), Vector2(4000, 0), 7.0)
	await get_tree().create_timer(0.18, true, false, true).timeout
	var fast_damage := Game.run_damage_taken - before_fast
	# 같은 고속탄의 경로에 엄폐물을 배치해 플레이어보다 먼저 맞는지 확인한다.
	player.invuln = 0.0
	manager._spawn_obstacle(GameData.obstacle_kinds(GameData.chapter_of(Game.stage_id))[0], player.global_position + Vector2(-70, -12))
	var cover = manager.obstacle_list.back()
	var cover_hp: float = cover.hp
	var before_cover := Game.run_damage_taken
	manager.spawn_enemy_orb(player.global_position + Vector2(-120, -12), Vector2(4000, 0), 7.0)
	await get_tree().create_timer(0.18, true, false, true).timeout
	var cover_ok: bool = cover.hp < cover_hp and Game.run_damage_taken == before_cover
	manager.on_obstacle_died(cover)
	cover.queue_free()
	# 무적 중 닿은 탄환은 피해를 주지 않고 남아 있어야 한다.
	await get_tree().create_timer(0.9, true, false, true).timeout
	player.invuln = 999.0
	player.hp = player.max_hp
	var before_blocked: int = manager.projectiles.get_child_count()
	manager.spawn_enemy_orb(player.global_position + Vector2(0, -12), Vector2.ZERO, 7.0)
	await get_tree().create_timer(0.2, true, false, true).timeout
	var blocked_ok: bool = player.hp >= player.max_hp - 0.01 \
		and manager.projectiles.get_child_count() > before_blocked
	for p in manager.projectiles.get_children():
		if is_instance_valid(p) and p.get("friendly") == false:
			p.queue_free()
	player.invuln = 0.0
	for w in player.weapons.values():
		if is_instance_valid(w):
			w.set_process(false)
			w.set_physics_process(false)
	await get_tree().create_timer(0.9, true, false, true).timeout
	player.invuln = 0.0
	player.hp = player.max_hp
	var before_spitter := Game.run_damage_taken
	manager.spawn_enemy("spitter", player.global_position + Vector2(260, 0), false)
	# 첫 공격의 최대 대기 시간과 예고, 탄환 비행을 포함하되 두 번째 발사 전까지 확인한다.
	manager.enemies.back().attack_cd = 2.0
	await get_tree().create_timer(4.0, true, false, true).timeout
	var spitter_damage := Game.run_damage_taken - before_spitter
	print("ENEMY PROJECTILE TEST static=%.1f moving=%.1f fast=%.1f spitter=%.1f blocked=%s hp=%.1f" % [
		static_damage, moving_damage, fast_damage, spitter_damage, blocked_ok, player.hp,
	])
	if static_damage < 1.0 or moving_damage < 1.0 or fast_damage < 1.0 or spitter_damage < 1.0 or not blocked_ok or not cover_ok:
		push_error("ENEMY PROJECTILE TEST FAILED")
		Audio.quit_game(1)
		return
	print("ENEMY PROJECTILE TEST OK")
	Audio.quit_game()


func _test_background_pause() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	manager.spawn_timer = 999.0
	for e in manager.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	manager.enemies.clear()
	player.invuln = 999.0
	var time_before: float = Game.time
	_dev_mode = false
	Audio.notification(NOTIFICATION_APPLICATION_PAUSED)
	await get_tree().create_timer(0.3, true, false, true).timeout
	_dev_mode = true
	var bus := AudioServer.get_bus_index("Master")
	var paused_after_home: bool = get_tree().paused and overlay._pause_visible
	var muted_in_background: bool = bus >= 0 and AudioServer.is_bus_mute(bus)
	var time_frozen: bool = absf(Game.time - time_before) < 0.05
	var checkpoint_saved: bool = Game.has_run_checkpoint()
	Audio.notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().create_timer(0.15, true, false, true).timeout
	var still_paused_on_return: bool = get_tree().paused and overlay._pause_visible
	var unmuted_on_return: bool = bus < 0 or not AudioServer.is_bus_mute(bus)
	if overlay._pause_visible:
		overlay._resume()
	await get_tree().create_timer(0.15, true, false, true).timeout
	var resumed: bool = not get_tree().paused and not overlay._pause_visible
	Game.clear_run_checkpoint()
	print("BACKGROUND PAUSE TEST pause=%s frozen=%s muted=%s checkpoint=%s return_paused=%s unmuted=%s resume=%s" % [
		paused_after_home, time_frozen, muted_in_background, checkpoint_saved,
		still_paused_on_return, unmuted_on_return, resumed,
	])
	if not paused_after_home or not time_frozen or not muted_in_background \
			or not checkpoint_saved or not still_paused_on_return \
			or not unmuted_on_return or not resumed:
		push_error("BACKGROUND PAUSE TEST FAILED")
		Audio.quit_game(1)
		return
	print("BACKGROUND PAUSE TEST OK")
	Audio.quit_game()


func _test_checkpoint_write() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	Game.clear_run_checkpoint()
	Game.stage_id = "hive"
	Game.difficulty_id = "dark"
	Game.selected_stage = "hive"
	Game.selected_difficulty = "dark"
	Game.time = 73.0
	Game.level = 6
	Game.xp = 8
	Game.xp_need = 41
	Game.kills = 54
	Game.rerolls = 1
	Game.banishes = 0
	player.invuln = 999.0
	player.passive_levels["core"] = 3
	player.passive_levels["heart"] = 1
	if not player.weapon_levels.has("pulse"):
		player.add_weapon("pulse")
	player.upgrade_weapon("pulse")
	player.weapon_levels["moon_shot"] = 6
	player.evolve_weapon("moon_shot")
	player.banned["boots"] = true
	player.add_relic("moon_heart")
	player.recalc_stats()
	player.hp = player.max_hp * 0.62
	player.global_position = Vector2(123, -77)
	player.ultimate_charge = 63.0
	if "--boss" in _args:
		Game.time = 175.0
		var boss_kind := String(GameData.stage("hive")["boss"])
		manager.spawn_enemy(boss_kind, player.global_position + Vector2(260, 0), false)
		if Game.boss != null and is_instance_valid(Game.boss):
			Game.boss.hp = Game.boss.max_hp * 0.5
		manager._spawn_miniboss("hive_tyrant")
		if Game.miniboss != null and is_instance_valid(Game.miniboss):
			Game.miniboss.hp = Game.miniboss.max_hp * 0.5
	if "--levelup" in _args:
		Game.pending_levelups = 1
		Game.levelup_open = true
	var ok := Game.save_run_checkpoint(player)
	print("CHECKPOINT WRITE %s time=%.1f level=%d kills=%d hp=%.1f weapons=%s" % [
		"OK" if ok else "FAILED", Game.time, Game.level, Game.kills, player.hp,
		player.weapon_levels,
	])
	print("CHECKPOINT PATH ", ProjectSettings.globalize_path(Game.RUN_SAVE_PATH),
		" exists=", FileAccess.file_exists(Game.RUN_SAVE_PATH),
		" size=", FileAccess.get_size(Game.RUN_SAVE_PATH) if FileAccess.file_exists(Game.RUN_SAVE_PATH) else -1,
		" has=", Game.has_run_checkpoint())
	Audio.quit_game(0 if ok else 1)


func _test_checkpoint_resume() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	var weapons_ok := int(player.weapon_levels.get("pulse", 0)) >= 2 \
		and String(player.evolutions.get("moon_shot", "")) != ""
	var passives_ok := int(player.passive_levels.get("core", 0)) == 3 \
		and int(player.passive_levels.get("heart", 0)) == 1
	var progress_ok: bool = Game.stage_id == "hive" and Game.difficulty_id == "dark" \
		and Game.time >= 72.9 and Game.level == 6 and Game.kills >= 54 \
		and Game.rerolls == 1 and Game.banishes == 0 and player.banned.has("boots")
	var player_ok: bool = absf(player.global_position.x - 123.0) < 1.0 \
		and absf(player.global_position.y + 77.0) < 1.0 \
		and player.hp > player.max_hp * 0.5 and player.invuln > 1.0 \
		and absf(player.ultimate_charge - 63.0) < 0.5
	var combo_ok: bool = hud != null and hud._combo == 0
	var relics_ok: bool = "moon_heart" in player.relics and player.damage_mult > 1.0
	var overlay_ok: bool = Game.pending_levelups == 0 \
		or (get_tree().paused and overlay != null and overlay._levelup_visible)
	var boss_ok := true
	var mini_ok := true
	if "--boss" in _args:
		boss_ok = Game.boss != null and is_instance_valid(Game.boss) \
			and not bool(Game.boss.get("dead")) \
			and absf(float(Game.boss.get("hp")) / maxf(1.0, float(Game.boss.get("max_hp"))) - 0.5) < 0.05
		mini_ok = Game.miniboss != null and is_instance_valid(Game.miniboss) \
			and bool(Game.miniboss.get("miniboss")) \
			and absf(float(Game.miniboss.get("hp")) / maxf(1.0, float(Game.miniboss.get("max_hp"))) - 0.5) < 0.05
	print("CHECKPOINT RESUME time=%.1f level=%d kills=%d hp=%.1f pos=%s weapons=%s evolutions=%s passives=%s relics=%s combo=%s levelup=%s boss=%s mini=%s" % [
		Game.time, Game.level, Game.kills, player.hp, player.global_position,
		player.weapon_levels, player.evolutions, player.passive_levels, player.relics, combo_ok, overlay_ok, boss_ok, mini_ok,
	])
	Game.clear_run_checkpoint()
	if not weapons_ok or not passives_ok or not progress_ok or not player_ok or not combo_ok or not relics_ok or not overlay_ok or not boss_ok or not mini_ok:
		push_error("CHECKPOINT RESUME TEST FAILED")
		Audio.quit_game(1)
		return
	print("CHECKPOINT RESUME TEST OK")
	Audio.quit_game()


func _capture_end(victory: bool) -> void:
	await get_tree().create_timer(0.9, true, false, true).timeout
	Game.time = 216.0
	Game.level = 18
	Game.kills = 420
	Game.last_boss_killed = victory
	Game.record["best_time"] = 216.0
	Game.record["best_level"] = 18
	Game.record["best_kills"] = 420
	Game.record["victory"] = victory
	Game.record_stage_result(Game.stage_id, Game.difficulty_id, victory, victory, 216.0, 18, 420)
	overlay.show_end(victory, victory)
	await get_tree().create_timer(0.5, true, false, true).timeout
	await _capture("victory" if victory else "defeat")


func _capture_death() -> void:
	await get_tree().create_timer(1.0, true, false, true).timeout
	player.invuln = 0.0
	player.hp = 1.0
	player.take_damage(999.0)
	await get_tree().create_timer(2.4, true, false, true).timeout
	await _capture("death")


func _capture_timer_victory() -> void:
	await get_tree().create_timer(1.0, true, false, true).timeout
	Game.time = 238.8
	await get_tree().create_timer(4.0, true, false, true).timeout
	await _capture("timer_victory")


func _capture_boss_clear() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.add_weapon("satellite")
	player.add_weapon("pulse")
	player.add_weapon("laser")
	for i in 4:
		player.upgrade_weapon("moon_shot")
		player.upgrade_weapon("laser")
	Game.time = 175.0
	Game.level = 16
	Game.kills = 310
	Game.kills_changed.emit(Game.kills)
	Game.xp_changed.emit(Game.xp, Game.xp_need, Game.level)
	manager.boss_spawned = true
	var pos: Vector2 = player.global_position + Vector2(0, -170)
	manager.spawn_enemy(String(Game.stage_data()["boss"]), pos, false)
	var b = Game.boss
	if b != null and is_instance_valid(b):
		b.hp = 1.0
	await get_tree().create_timer(0.8, true, false, true).timeout
	if b != null and is_instance_valid(b) and not b.dead:
		b.take_damage(999.0, true, b.global_position, 0.0)
	await get_tree().create_timer(3.6, true, false, true).timeout
	await _capture("final_clear" if Game.stage_id == "ship" else "stage_clear")


func _test_patterns() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	Game.levelup_open = true
	manager.boss_spawned = true
	Game.time = 178.0
	var kinds := ["spitter", "bomber", "burrower", "brute", "sentinel", "phase", "splitter"]
	for i in kinds.size():
		var a := TAU * float(i) / float(kinds.size())
		manager.spawn_enemy(kinds[i], player.global_position + Vector2.from_angle(a) * 210.0, false)
	var boss_kind := String(Game.stage_data()["boss"])
	manager.spawn_enemy(boss_kind, player.global_position + Vector2(0, -160), false)
	var b = Game.boss
	if b != null and is_instance_valid(b):
		b.max_hp = 99999.0
		b.hp = 99999.0
		b.set("boss_orb_cd", 0.2)
		b.set("boss_summon_cd", 0.6)
		b.set("slam_cd", 0.5)
		b.set("boss_beam_cd", 1.0)
		b.set("spiral_cd", 0.5)
		if GameData.stage_number(Game.stage_id) == GameData.CHAPTER_STAGE_COUNT:
			var expected := GameData.chapter_boss_name(Game.stage_id)
			if not bool(b.get("chapter_boss")) or String(b.get("display_name")) != expected:
				push_error("CHAPTER BOSS TEST: identity mismatch")
				Audio.quit_game(1)
				return
			if (b.get("chapter_skill") as Dictionary).is_empty():
				push_error("CHAPTER BOSS TEST: skill missing")
				Audio.quit_game(1)
				return
			b.set("chapter_skill_cd", 0.1)
	else:
		push_error("패턴 검사에 필요한 보스가 생성되지 않았습니다.")
		Audio.quit_game(1)
		return
	await get_tree().create_timer(8.0, true, false, true).timeout
	print("PATTERN TEST OK stage=", Game.stage_id, " enemies=", manager.enemies.size())
	Audio.quit_game()


func _test_upgrade() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	Game.add_xp(40)
	await get_tree().create_timer(1.0, true, false, true).timeout
	if overlay == null or not overlay.is_blocking():
		push_error("UPGRADE TEST: overlay did not open")
		Audio.quit_game(1)
		return
	overlay._choose(0)
	await get_tree().create_timer(0.5, true, false, true).timeout
	if overlay.is_blocking():
		overlay._choose(0)
	await get_tree().create_timer(0.5, true, false, true).timeout
	if overlay.is_blocking() or get_tree().paused or not Game.running:
		push_error("강화 선택 후 전투가 재개되지 않았습니다.")
		Audio.quit_game(1)
		return
	print("UPGRADE TEST OK weapons=", player.weapon_levels, " passives=", player.passive_levels,
		" paused=", get_tree().paused, " running=", Game.running)
	Audio.quit_game()


func _advance_attack_warning(enemy, before: int) -> void:
	# 예고만으로 성공 처리하지 않고 실제 탄환이 생성될 때까지 최대 2초 진행한다.
	for frame in 120:
		if manager.projectiles.get_child_count() > before or enemy.slam_charge >= 0.0:
			break
		enemy._process(1.0 / 60.0)


func _test_final_fronts() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var regions := {}
	for front in GameData.STAGE_ORDER:
		var data: Dictionary = GameData.STAGES[front]
		var atlas := load(String(data["thumb"])) as Texture2D
		var rect: Rect2 = data["thumb_region"]
		var key := str(data["thumb"], rect)
		if atlas == null or not rect.has_area() or not Rect2(Vector2.ZERO, atlas.get_size()).encloses(rect) or regions.has(key):
			errors.append("전선 이미지 범위 또는 중복 오류: " + front)
		regions[key] = true
	var old_stage := Game.stage_id
	var old_time := Game.time
	var old_invuln: float = float(player.invuln)
	player.invuln = 999.0
	manager.spawn_timer = 9999.0
	for id in ["mirror", "chrono", "grave", "heart", "genesis"]:
		Game.stage_id = id
		var st: Dictionary = GameData.stage(id)
		if not GameData.ENEMIES.has(String(st["boss"])):
			errors.append("%s boss data missing" % id)
		if not GameData.ENEMIES.has(String(st["minibosses"][0][1])):
			errors.append("%s miniboss data missing" % id)
		if not ResourceLoader.exists(String(st["thumb"])):
			errors.append("%s thumb missing" % id)
		if not ResourceLoader.exists(String(st["ground"])):
			errors.append("%s ground missing" % id)
		for enemy_id in st["enemies"]:
			if not GameData.ENEMIES.has(String(enemy_id)):
				errors.append("%s enemy missing: %s" % [id, enemy_id])
		for obstacle_id in GameData.NEW_STAGE_OBSTACLES.get(id, []):
			if not GameData.DESTRUCTIBLES.has(String(obstacle_id)):
				errors.append("%s relic missing: %s" % [id, obstacle_id])
		for e in manager.enemies.duplicate():
			if is_instance_valid(e):
				e.queue_free()
		manager.enemies.clear()
		Game.boss = null
		Game.miniboss = null
		manager.spawn_enemy(String(st["boss"]), player.global_position + Vector2(180, 0), false)
		var boss_node = manager.enemies.back() if not manager.enemies.is_empty() else null
		if boss_node == null or not bool(boss_node.get("boss")):
			errors.append("%s boss spawn failed" % id)
		if boss_node != null and is_instance_valid(boss_node):
			var boss_before: int = int(manager.projectiles.get_child_count())
			boss_node.set("boss_orb_cd", 0.0)
			boss_node.set("boss_beam_cd", 999.0)
			boss_node.set("boss_summon_cd", 999.0)
			boss_node._boss_attacks(0.02)
			_advance_attack_warning(boss_node, boss_before)
			if manager.projectiles.get_child_count() <= boss_before \
					and float(boss_node.get("slam_charge")) < 0.0:
				errors.append("%s boss pattern did not fire" % id)
			boss_node.queue_free()
		manager.clear_enemy_projectiles()
		manager.enemies.clear()
		Game.boss = null
		manager._spawn_miniboss(String(st["minibosses"][0][1]))
		if Game.miniboss == null or String(Game.miniboss.get("kind")) != String(st["minibosses"][0][1]):
			errors.append("%s miniboss spawn failed" % id)
		if Game.miniboss != null and is_instance_valid(Game.miniboss):
			var mini_node = Game.miniboss
			var mini_before: int = int(manager.projectiles.get_child_count())
			mini_node.set("mini_attack_cd", 0.0)
			mini_node.set("mini_teleport_cd", 999.0)
			mini_node.set("mini_summon_cd", 999.0)
			mini_node._miniboss_behavior(0.02, Vector2.RIGHT, 220.0)
			_advance_attack_warning(mini_node, mini_before)
			if manager.projectiles.get_child_count() <= mini_before \
					and float(mini_node.get("slam_charge")) < 0.0:
				errors.append("%s miniboss pattern did not fire" % id)
			mini_node.queue_free()
		manager.enemies.clear()
		Game.miniboss = null
	Game.stage_id = old_stage
	Game.time = old_time
	player.invuln = old_invuln
	manager.spawn_timer = 1.0
	if errors.is_empty():
		print("FINAL FRONTS TEST PASS stages=5 bosses=5 minibosses=5 enemies=%d" % GameData.ENEMIES.size())
		print("TEST PASS")
	else:
		print("FINAL FRONTS TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_companions() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var old_altar: Dictionary = Game.altar_levels.duplicate(true)
	var old_selected := Game.selected_companion
	Game.altar_levels["companion"] = 0
	Game.selected_companion = "star"
	if Game.companion_unlocked("star"):
		errors.append("star unlocked without altar level")
	var locked := Game.select_companion("frost")
	if locked.get("ok", false):
		errors.append("frost selectable while locked")
	Game.altar_levels["companion"] = 5
	for id in CompanionData.ids():
		if not Game.companion_unlocked(String(id)):
			errors.append("not unlocked at max altar: %s" % id)
	var picked := Game.select_companion("ember")
	if not picked.get("ok", false) or Game.selected_companion != "ember":
		errors.append("ember select failed")
	if companion != null and is_instance_valid(companion):
		companion.queue_free()
		companion = null
	_build_companion()
	if companion == null or companion.companion_id != "ember":
		errors.append("selected companion did not spawn")
	if companion != null and is_instance_valid(companion):
		companion.queue_free()
		companion = null
	if Game.select_companion("unknown").get("ok", false):
		errors.append("unknown companion accepted")
	Game.altar_levels = old_altar
	Game.selected_companion = old_selected
	Game.save_settings()
	if errors.is_empty():
		print("COMPANIONS TEST PASS roster=%d selected=%s" % [
			CompanionData.all().size(), old_selected,
		])
		print("TEST PASS")
	else:
		print("COMPANIONS TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_weekly() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var old_key := Game.weekly_key
	var old_records: Dictionary = Game.weekly_records.duplicate(true)
	Game.weekly_key = Game.current_week_key()
	Game.weekly_records = {}
	Game.record_weekly_campaign("forest", "normal", 100.0, 5, 40, false)
	Game.record_weekly_campaign("hive", "dark", 130.0, 9, 60, true)
	Game.record_weekly_endless("forest", 420.0, 18, 300)
	Game.record_weekly_daily(120.0, 70, true)
	var camp: Dictionary = Game.weekly_records.get("campaign", {})
	if float(camp.get("best_time", 0.0)) < 130.0:
		errors.append("weekly campaign best not updated")
	if String(camp.get("stage", "")) != "hive":
		errors.append("weekly campaign stage not stored")
	var endless: Dictionary = Game.weekly_records.get("endless", {})
	if float(endless.get("best_time", 0.0)) < 420.0:
		errors.append("weekly endless best missing")
	var daily: Dictionary = Game.weekly_records.get("daily", {})
	if int(daily.get("clears", 0)) < 1:
		errors.append("weekly daily clear missing")
	if Game.weekly_lines().is_empty():
		errors.append("weekly lines empty")
	if Game.current_week_key() == "":
		errors.append("week key empty")
	Game.weekly_key = old_key
	Game.weekly_records = old_records
	Game.save_settings()
	if errors.is_empty():
		print("WEEKLY TEST PASS key=%s runs=%d" % [Game.current_week_key(), int(old_records.get("runs", 0))])
		print("TEST PASS")
	else:
		print("WEEKLY TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_sets() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	var old_inv: Array = Game.inventory.duplicate(true)
	var old_eq: Dictionary = Game.equipped.duplicate(true)
	var old_char := Game.selected_character
	Game.selected_character = "star"
	var added: Array = []
	for template in EquipmentData.signature_set("star"):
		var item := EquipmentData.make_signature_item("star", template, 1)
		var stored := Game.add_item(item, false)
		added.append(stored)
		var target := String(template.get("slot", "weapon"))
		var targets := EquipmentData.target_slots(target)
		var result := Game.equip_item(String(stored.get("uid", "")), String(targets[0]))
		if not result.get("ok", false):
			errors.append("could not equip %s: %s" % [target, result.get("message", "")])
	if Game.signature_set_count("star") < 3:
		errors.append("signature count below 3")
	var bonus := Game.set_bonuses()
	if float(bonus.get("cooldown_pct", 0.0)) <= 0.0:
		errors.append("2-set cooldown bonus missing")
	if float(bonus.get("crit", 0.0)) <= 0.0:
		errors.append("3-set crit bonus missing")
	if not EquipmentData.set_bonus_text("star", 3).contains("별빛 추적"):
		errors.append("set text missing")
	Game.inventory = old_inv
	Game.equipped = old_eq
	Game.selected_character = old_char
	Game.save_settings()
	if errors.is_empty():
		print("SETS TEST PASS count=%d cooldown=%.2f crit=%.2f" % [
			Game.signature_set_count("star") if Game.selected_character == "star" else 3,
			float(bonus.get("cooldown_pct", 0.0)), float(bonus.get("crit", 0.0)),
		])
		print("TEST PASS")
	else:
		print("SETS TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_status() -> void:
	await get_tree().create_timer(0.4, true, false, true).timeout
	var errors: Array = []
	if GameData.weapon_element("meteor") != "fire":
		errors.append("meteor element missing")
	if GameData.weapon_element("singularity") != "void":
		errors.append("singularity element missing")
	var synergy := GameData.status_synergy("frost", "fire")
	if String(synergy.get("name", "")) != "열충격":
		errors.append("fire/frost synergy missing")
	manager.spawn_timer = 999.0
	manager.spawn_enemy("blob", player.global_position + Vector2(120, 0), false)
	var e: Variant = manager.enemies.back() if not manager.enemies.is_empty() else null
	if e == null:
		errors.append("could not spawn test enemy")
	else:
		e.max_hp = 1000.0
		e.hp = 1000.0
		var hp_before: float = float(e.hp)
		e.take_damage(1.0, false, player.global_position, 0.0, "fire")
		if float(e.status_times.get("fire", 0.0)) <= 0.0:
			errors.append("fire status not applied")
		e.take_damage(1.0, false, player.global_position, 0.0, "frost")
		if float(e.status_times.get("frost", 0.0)) <= 0.0:
			errors.append("frost status not applied")
		if e.hp >= hp_before:
			errors.append("synergy did not deal damage")
		e._update_statuses(0.1)
		if e.speed >= e.base_speed:
			errors.append("frost did not slow")
		if not manager.enemies.has(e):
			errors.append("test enemy lost")
		manager.enemies.erase(e)
		e.queue_free()
	var old_companion := int(Game.altar_levels.get("companion", 0))
	if companion != null and is_instance_valid(companion):
		companion.queue_free()
		companion = null
	Game.altar_levels["companion"] = 1
	_build_companion()
	if companion == null or not is_instance_valid(companion):
		errors.append("altar companion did not spawn")
	elif companion.level < 1:
		errors.append("altar companion level missing")
	if companion != null and is_instance_valid(companion):
		companion.queue_free()
	companion = null
	Game.altar_levels["companion"] = old_companion
	manager.spawn_timer = 1.0
	if errors.is_empty():
		print("STATUS TEST PASS synergy=%s fire/frost active" % String(synergy.get("name", "")))
		print("TEST PASS")
	else:
		print("STATUS TEST FAIL")
		for err in errors:
			print("  ", err)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_mobile_options() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var errors: Array = []
	var old_quality := Settings.get_choice("quality")
	var old_hud := Settings.get_choice("hud_size")
	var old_side := Settings.get_choice("joystick_side")
	var old_size := Settings.get_choice("joystick_size")
	var old_bloom := Settings.bloom
	var old_numbers := Settings.damage_numbers

	Settings.set_option("damage_numbers", false)
	Settings.set_choice("quality", "low")
	var low_cap := Settings.fx_cap()
	var low_particles := Settings.particle_scale()
	if Settings.damage_numbers_enabled():
		errors.append("low preset still shows damage numbers")
	if low_cap >= 200:
		errors.append("low preset FX cap too high: %d" % low_cap)
	if not is_equal_approx(Settings.particle_scale(), low_particles):
		errors.append("particle scale unstable")
	Settings.set_choice("quality", "high")
	if Settings.damage_numbers_enabled():
		errors.append("화질 변경으로 피해량 표시 설정이 초기화됨")
	Settings.set_option("damage_numbers", true)
	var high_cap := Settings.fx_cap()
	if high_cap <= low_cap:
		errors.append("high preset FX cap not larger")
	if Settings.particle_scale() <= low_particles:
		errors.append("high preset particles not larger")
	if not Settings.damage_numbers_enabled():
		errors.append("high preset damage numbers disabled")

	Settings.set_choice("hud_size", "large")
	hud._fit_ui()
	if hud._hud_scale <= 1.0:
		errors.append("large HUD scale not applied")
	Settings.set_choice("hud_size", "small")
	hud._fit_ui()
	if hud._hud_scale >= 1.0:
		errors.append("small HUD scale not applied")
	Settings.set_choice("hud_size", "normal")
	hud._fit_ui()

	var tc = TOUCH_SCRIPT.new()
	add_child(tc)
	tc.bind(player, overlay)
	tc.set_active(true)
	Settings.set_choice("joystick_side", "right")
	Settings.set_choice("joystick_size", "large")
	tc._apply_layout(Vector2(1280, 720))
	if tc._joy_c.x < 640.0:
		errors.append("right-handed joystick did not mirror")
	if tc._joy_r <= 80.0:
		errors.append("large joystick did not grow")
	Settings.set_choice("joystick_side", "left")
	Settings.set_choice("joystick_size", "normal")
	tc._apply_layout(Vector2(1280, 720))
	if tc._joy_c.x > 640.0 or tc._joy_r > 80.0:
		errors.append("normal joystick did not restore")
	tc.queue_free()

	Settings.save_settings()
	Settings.load_settings()
	if Settings.get_choice("hud_size") != "normal" or Settings.get_choice("joystick_side") != "left":
		errors.append("choices did not persist")

	Settings.set_choice("quality", old_quality)
	Settings.set_choice("hud_size", old_hud)
	Settings.set_choice("joystick_side", old_side)
	Settings.set_choice("joystick_size", old_size)
	Settings.set_option("bloom", old_bloom)
	Settings.set_option("damage_numbers", old_numbers)
	hud._fit_ui()
	if errors.is_empty():
		print("MOBILE OPTIONS TEST PASS low_fx=%d high_fx=%d hud=%.2f touch=%.2f" % [
			low_cap, high_cap, hud._hud_scale, Settings.joystick_scale_value(),
		])
		print("TEST PASS")
	else:
		print("MOBILE OPTIONS TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _test_modes() -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var errors: Array = []
	var old_mode := Game.mode
	var old_info: Dictionary = Game.daily_info.duplicate(true)
	var old_hp := Game.run_hp_mult
	var old_damage := Game.run_damage_mult
	var old_speed := Game.run_speed_mult
	var old_spawn := Game.run_spawn_mult
	var old_pickup := Game.run_pickup_bonus
	var old_elite := Game.run_elite_bonus
	var old_stats: Dictionary = Game.stats.duplicate(true)
	var old_endless: Dictionary = Game.endless_records.duplicate(true)
	var old_daily: Dictionary = Game.daily_records.duplicate(true)
	var old_stages: Dictionary = Game.stage_records.duplicate(true)
	var old_ach: Dictionary = Game.achievements.duplicate(true)
	var old_time := Game.time
	var old_wave := Game.endless_boss_wave

	Game.prepare_daily()
	var info: Dictionary = Game.daily_info
	if String(info.get("date", "")) != Game.daily_key():
		errors.append("daily date mismatch")
	if not GameData.is_valid_stage(String(info.get("stage", ""))):
		errors.append("daily stage invalid")
	if not GameData.DIFFICULTIES.has(String(info.get("diff", ""))):
		errors.append("daily diff invalid")
	var first_seed := int(info.get("seed", 0))
	Game.prepare_daily()
	if int(Game.daily_info.get("seed", 0)) != first_seed:
		errors.append("daily seed not deterministic")
	var mod: Dictionary = info.get("modifier", {})
	if mod.is_empty() or String(mod.get("name", "")) == "":
		errors.append("daily modifier missing")

	Game.mode = "daily"
	Game.stage_id = String(info.get("stage", "forest"))
	Game.difficulty_id = String(info.get("diff", "normal"))
	Game.record_daily_result(123.0, 7, 45, true)
	var drec: Dictionary = Game.daily_record()
	if int(drec.get("clears", 0)) < 1 or float(drec.get("best_time", 0.0)) < 123.0:
		errors.append("daily record not written")

	Game.mode = "endless"
	Game.stage_id = "forest"
	Game.record_endless_result(321.0, 12, 120)
	var erec: Dictionary = Game.endless_best("forest")
	if float(erec.get("best_time", 0.0)) < 321.0 or int(erec.get("best_kills", 0)) < 120:
		errors.append("endless record not written")

	Game.stage_records["genesis:normal"] = {"clears": 1}
	if not Game.is_endless_unlocked():
		errors.append("endless not unlocked by genesis clear")

	Game.mode = "endless"
	Game.time = 540.0
	Game.run_hp_mult = 1.0
	Game.run_damage_mult = 1.0
	Game.run_speed_mult = 1.0
	var scaled_enemy = load("res://scenes/enemy.tscn").instantiate()
	add_child(scaled_enemy)
	scaled_enemy.setup("blob", manager, false)
	var scaled_hp := float(scaled_enemy.max_hp)
	scaled_enemy.queue_free()
	Game.mode = "campaign"
	Game.time = 0.0
	var base_enemy = load("res://scenes/enemy.tscn").instantiate()
	add_child(base_enemy)
	base_enemy.setup("blob", manager, false)
	var base_hp := float(base_enemy.max_hp)
	base_enemy.queue_free()
	if scaled_hp <= base_hp * 1.1:
		errors.append("endless scaling too weak: %.1f vs %.1f" % [scaled_hp, base_hp])

	Game.mode = "endless"
	Game.time = 170.0
	Game.endless_boss_wave = 0
	Game.running = true
	manager.boss_spawned = true
	manager._next_endless_boss = 170.0
	manager._spawn_boss()
	if Game.endless_boss_wave != 1:
		errors.append("endless boss wave not counted")
	var first_boss = Game.boss
	if first_boss == null:
		errors.append("endless first boss missing")
	else:
		manager.on_boss_died(first_boss)
		if not Game.running:
			errors.append("endless boss death ended the run")
		if first_boss != null and is_instance_valid(first_boss):
			first_boss.queue_free()
	Game.time = 261.0
	manager._process(0.0)
	if Game.boss == null:
		errors.append("endless next boss did not spawn")
	if Game.boss != null and is_instance_valid(Game.boss):
		Game.boss.queue_free()
	Game.boss = null

	Game.mode = old_mode
	Game.daily_info = old_info
	Game.run_hp_mult = old_hp
	Game.run_damage_mult = old_damage
	Game.run_speed_mult = old_speed
	Game.run_spawn_mult = old_spawn
	Game.run_pickup_bonus = old_pickup
	Game.run_elite_bonus = old_elite
	Game.stats = old_stats
	Game.endless_records = old_endless
	Game.daily_records = old_daily
	Game.stage_records = old_stages
	Game.achievements = old_ach
	Game.time = old_time
	Game.endless_boss_wave = old_wave
	Game.save_settings()
	if errors.is_empty():
		print("MODES TEST PASS: daily=%s/%s/%s endless_best=%.0f" % [
			String(info.get("stage", "")), String(info.get("diff", "")),
			String(mod.get("name", "")), float(erec.get("best_time", 0.0)),
		])
		print("TEST PASS")
	else:
		print("MODES TEST FAIL")
		for e in errors:
			print("  ", e)
		print("TEST FAIL")
	Audio.quit_game(0 if errors.is_empty() else 1)


func _capture_endless() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	Game.mode = "endless"
	Game.time = 312.0
	Game.kills = 530
	Game.level = 22
	Game.kills_changed.emit(Game.kills)
	var kinds := ["blob", "drone", "grey", "jelly", "spitter", "bomber", "brute", "sentinel"]
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.2
		var d := 220.0 + (i % 5) * 42.0
		manager.spawn_enemy(kinds[i % kinds.size()], player.global_position + Vector2.from_angle(a) * d, i % 6 == 0)
	manager.boss_spawned = true
	await get_tree().create_timer(1.6, true, false, true).timeout
	await _capture("endless")


func _capture_daily() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	if not Game.is_daily():
		Game.prepare_daily()
		Game.mode = "daily"
		Game.stage_id = String(Game.daily_info.get("stage", "forest"))
		Game.difficulty_id = String(Game.daily_info.get("diff", "normal"))
		Game._apply_run_mods(Game.daily_info.get("modifier", {}))
	Game.time = 96.0
	Game.kills = 148
	Game.level = 11
	Game.kills_changed.emit(Game.kills)
	var kinds := ["blob", "drone", "grey", "jelly", "mech"]
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.1
		manager.spawn_enemy(kinds[i % kinds.size()], player.global_position + Vector2.from_angle(a) * (220.0 + (i % 4) * 40.0), i == 8)
	await get_tree().create_timer(1.4, true, false, true).timeout
	await _capture("daily")


func _capture_status() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	player.invuln = 999.0
	Game.time = 120.0
	var kinds := ["blob", "drone", "grey", "jelly", "spitter", "bomber", "brute", "sentinel"]
	for i in kinds.size():
		var a := TAU * float(i) / float(kinds.size()) + 0.1
		manager.spawn_enemy(kinds[i], player.global_position + Vector2.from_angle(a) * (150.0 + (i % 3) * 45.0), false)
	var enemies: Array = manager.enemies.duplicate()
	for i in enemies.size():
		if i % 3 == 0:
			enemies[i].apply_element("fire", player.global_position, 18.0)
		elif i % 3 == 1:
			enemies[i].apply_element("frost", player.global_position, 18.0)
		else:
			enemies[i].apply_element("void", player.global_position, 18.0)
	await get_tree().create_timer(0.25, true, false, true).timeout
	if enemies.size() >= 2:
		enemies[0].take_damage(12.0, true, player.global_position, 60.0, "frost")
		enemies[1].take_damage(12.0, true, player.global_position, 60.0, "shock")
	await get_tree().create_timer(0.55, true, false, true).timeout
	hud.warning_panel.visible = false
	await _capture("status")


func _capture_endless_end() -> void:
	await get_tree().create_timer(0.8, true, false, true).timeout
	Game.mode = "endless"
	Game.time = 487.0
	Game.level = 19
	Game.kills = 642
	Game.record_endless_result(487.0, 19, 642)
	Game.last_rewards = {}
	overlay.show_end(false, false)
	await get_tree().create_timer(0.8, true, false, true).timeout
	await _capture("endless_end")


func _capture(name: String) -> void:
	# Avoid frame_post_draw: it can stall when the window is occluded.
	await get_tree().process_frame
	var view := get_viewport_rect().size
	if view.y > view.x:
		name += "_portrait"
	var dir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/" + name + ".png")
	print("CAPTURED: ", dir + "/" + name + ".png")
	Audio.quit_game()
