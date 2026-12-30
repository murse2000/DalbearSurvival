extends Node2D

var failures := PackedStringArray()
var player: Player
var manager := preload("res://scripts/enemy_manager.gd").new()
var shots := Node2D.new()


func _ready() -> void:
	# 실제 계정의 업적이나 정산을 발생시키지 않고 메모리에서만 전투를 재현한다.
	Game.stats = Game.INITIAL_STATS.duplicate()
	Game.stage_records = {}
	Game._reset()
	Game.stage_id = "forest_01"
	Game.difficulty_id = "normal"
	Game.mode = "campaign"
	add_child(manager)
	add_child(shots)
	player = preload("res://scenes/player.tscn").instantiate()
	add_child(player)
	manager.setup(player, self, shots, null)
	player.setup(manager)
	Game.running = true
	_check_hearts()
	_check_kills()
	_check_volley("forest_01", 8, 12)
	_check_volley("forest_04", 10, 12)
	_check_volley("hive_01", 5, 7)
	_check_volley("ship_01", 14, 18)
	Game.running = false
	_check_progression()
	await _check_impact()
	_check_distant_target()
	_check_music()
	FX.teardown()
	if failures.is_empty():
		print("COMBAT FEEDBACK TEST PASS")
	else:
		push_error("COMBAT FEEDBACK TEST FAIL " + ", ".join(failures))
	Audio.quit_game(0 if failures.is_empty() else 1)


func _check_hearts() -> void:
	var heart := preload("res://scripts/pickup.gd").new()
	var target := player.global_position + heart.TARGET_OFFSET
	add_child(heart)
	heart.setup(player, target + Vector2(32, 0), "heart", 1, Vector2.ZERO)
	heart.settle = 0.0
	player.hp = player.max_hp
	heart.restore_drop_state({"attracted": true, "landed": true})
	heart._process(0.1)
	if heart.dead or heart.attracted:
		failures.append("최대 체력에서 하트 소모")
	player.hp -= 1.0
	for frame in 30:
		heart._process(1.0 / 60.0)
	if not heart.dead or player.hp != player.max_hp:
		failures.append("체력 1 부족 시 하트 흡인")
	heart.queue_free()
	# 두 하트가 동시에 들어와도 먼저 도착한 하나만 소모해야 한다.
	player.hp -= Player.HEART_HEAL
	var drops := []
	for side in [-1, 1]:
		var drop := preload("res://scripts/pickup.gd").new()
		add_child(drop)
		drop.setup(player, target + Vector2(32 * side, 0), "heart", 1, Vector2.ZERO)
		drop.settle = 0.0
		drop._process(1.0 / 60.0)
		drops.append(drop)
	player.heal(1.0, false)
	for frame in 30:
		for drop in drops:
			drop._process(1.0 / 60.0)
	if player.hp != player.max_hp or drops[0].dead == drops[1].dead:
		failures.append("회복 중 하트 흡인과 여분 보존")
	for drop in drops:
		drop.queue_free()


func _check_music() -> void:
	for id in CharacterData.ORDER:
		if not Audio._streams.has("bear_" + id):
			failures.append("달곰 인사 " + id)
	if not Audio._streams.has("critical"):
		failures.append("치명타음")
	for pair in [["forest_01", Audio.MUSIC], ["frost_01", Audio.AURORA], ["ship_01", Audio.FORGE]]:
		Game.stage_id = pair[0]
		Audio.begin_battle_music(false, {"field": 5.0})
		Audio.duck_music(false)
		if Audio._music.stream.resource_path != pair[1] or not Audio.battle_music_state().has("field"):
			failures.append("전장 음악 " + Game.stage_id)
		Audio.update_pressure(14, 1.0)
		Audio.update_pressure(10, 0.8)
		if not Audio._intense or not Audio._tracks[Audio.PRESSURE].playing:
			failures.append("밀집 전투 타악기")
		Audio.update_pressure(2, 0.8)
		if Audio._intense:
			failures.append("위기 해제")
		Audio.update_pressure(1, 0.2)
		if not Audio._intense:
			failures.append("저체력 전환")
		Audio.switch_battle_music(true)
		if Audio._intense or Audio._music.stream.resource_path != Audio.BOSS:
			failures.append("보스 전환")
		Audio.switch_battle_music(false)
		if Audio._music.stream.resource_path != pair[1]:
			failures.append("전장 복귀")
	Audio.play_theme(Audio.CAMP)


func _check_kills() -> void:
	Game.journal.weapons = {"laser": 1000}
	player.restore_run_state({"weapon_levels": {"laser": 1, "meteor": 1, "satellite": 1}})
	if player.weapon_mastery.laser != 3 or player.weapons.satellite.sprites.size() != 2:
		failures.append("숙련 외형 또는 위성 수")
	manager.spawn_enemy("blob", Vector2(70, 40))
	var mob = manager.enemies.back()
	mob.hp = 10.0
	mob.take_damage(4.0, true, Vector2(0, 40), 100.0, "", "laser")
	if not player.weapon_kills.is_empty() or not mob.knockback.is_equal_approx(Vector2(125, 0)):
		failures.append("치명타 넉백 또는 생존 중 처치 기록")
	mob.take_damage(40.0, false, Vector2.ZERO, 0.0, "", "laser")
	mob.take_damage(40.0, false, Vector2.ZERO, 0.0, "", "meteor")
	manager.spawn_enemy("blob", Vector2(90, 40))
	mob = manager.enemies.back()
	mob.hp = 1.0
	mob.apply_element("fire", Vector2.ZERO, 50.0, "meteor")
	mob._update_statuses(mob.BURN_INTERVAL)
	manager.spawn_enemy("blob", Vector2(110, 40))
	mob = manager.enemies.back()
	mob.take_damage(mob.hp, false, Vector2.ZERO, 0.0, "", "synergy")
	var expected := {"laser": 1, "meteor": 1}
	if Game.kills != 3 or Game.run_species.get("blob") != 3 or Game.run_weapon_kills != expected:
		failures.append("직격·화상·연계 처치 분리")
	if player.weapon_damage.get("laser") != 10.0 or player.weapon_damage.get("meteor") != 1.0:
		failures.append("과잉 피해 제외")
	var cfg := Game._checkpoint_config(player, [])
	var snapshot := Game.decode_checkpoint(cfg)
	Game._apply_run_meta(snapshot.meta)
	player.restore_run_state(snapshot.player)
	if player.weapon_kills != expected or Game.run_weapon_kills != expected or Game.run_species.get("blob") != 3:
		failures.append("처치 기록 이어하기")
	cfg.erase_section_key("player", "weapon_kills")
	player.restore_run_state(Game.decode_checkpoint(cfg).player)
	if not player.weapon_kills.is_empty() or not Game.run_weapon_kills.is_empty():
		failures.append("이전 저장의 처치 기록 초기화")


func _check_volley(stage: String, before: int, after: int) -> void:
	Game.stage_id = stage
	var kind := String(Game.stage_data().boss)
	manager.spawn_enemy(kind, Vector2(190, 0))
	var boss = Game.boss
	var acid: bool = boss.boss_style == "queen"
	boss._prepare_volley(acid)
	var first: Vector2 = boss._volley_direction(0)
	boss._apply_hp_loss(boss.max_hp * 0.65, "")
	var state: Dictionary = boss.encounter_snapshot()
	manager.restore_boss(kind, boss.position, state.hp_ratio, state)
	var restored = Game.boss
	if not restored.enraged or restored._volley_count() != before:
		failures.append(stage + " 폭주 진입 시 예고 유지")
	var start := shots.get_child_count()
	restored._fire_volley()
	if shots.get_child_count() != start + before or not shots.get_child(start).velocity.normalized().is_equal_approx(first):
		failures.append(stage + " 예고와 발사 불일치")
	restored._prepare_volley(acid)
	if restored._volley_count() != after:
		failures.append(stage + " 폭주 이후 탄막")
	boss.queue_free()
	restored.queue_free()
	manager.enemies.clear()
	Game.boss = null


func _check_progression() -> void:
	for chapter in GameData.STAGE_ORDER:
		var info: Dictionary = GameData.ENEMIES[GameData.STAGES[chapter].boss]
		for difficulty in GameData.DIFFICULTY_ORDER:
			var prior := GameData.boss_stats(info, GameData.campaign_stage_id(chapter, 9), difficulty)
			var final := GameData.boss_stats(info, GameData.campaign_stage_id(chapter, 10), difficulty)
			if final.hp <= prior.hp or final.hp >= prior.hp * 3.0 or final.damage <= prior.damage or final.damage >= prior.damage * 1.5:
				failures.append("%s %s 보스 단계 배율" % [chapter, difficulty])


func _check_impact() -> void:
	var layer := Node2D.new()
	add_child(layer)
	FX.setup(null, layer, null, null, null)
	FX.hit(Vector2.ZERO, Color.WHITE, true, 128.0, Vector2.RIGHT, 3)
	var enabled := Settings.animation_scale_value() > 0.0
	if (Engine.time_scale < 1.0) != enabled:
		failures.append("치명타 타격 정지")
	FX.boss_death(Vector2.ZERO)
	await get_tree().create_timer(0.18, true, false, true).timeout
	var scale_before := Engine.time_scale
	FX.hitstop()
	if (scale_before < 1.0) != enabled or not is_equal_approx(Engine.time_scale, scale_before):
		failures.append("보스 감속 중 연출 충돌")
	await get_tree().create_timer(0.7, true, false, true).timeout
	if not is_equal_approx(Engine.time_scale, 1.0):
		failures.append("보스 감속 종료")


func _check_distant_target() -> void:
	# 일반 특이점의 사거리 안이지만 기존 질주 거리와 폭발 반경을 합친 것보다 먼 보스다.
	Game.stage_id = "forest_01"
	Game.running = true
	player.restore_run_state({"weapon_levels": {"singularity": 6}, "passive_levels": {"boots": 3},
			"evolutions": {"singularity": "singularity_dash"}})
	player.damage_mult = 1.0
	player.crit = 0.0
	manager.spawn_enemy("boss_scout", WeaponBase.attack_origin(player.position) + Vector2(550, 0))
	manager._rebuild_grid()
	var well = player.weapons.singularity
	well._cast()
	for frame in 70:
		well.tick(1.0 / 60.0)
	# 첫 타격 뒤 취약 적용, 지속 피해 8회와 마지막 폭발까지 모두 명중해야 한다.
	var expected := 18.0 + (18.0 * 7 + 260.0) * 1.25
	if well.active or not is_equal_approx(player.weapon_damage.get("singularity", 0.0), expected):
		failures.append("특이점 질주 원거리 적중")
	Game.running = false
