extends Node2D

# 치명타와 적 이동을 제외하고 실제 회전 무기의 접촉 횟수와 누적 피해를 비교한다.
class Target extends Node2D:
	var radius := 110.0
	var dead := false
	var hits := 0
	var total := 0.0

	func take_damage(amount: float, _impact, _source = null, _force = null, _element = null, _weapon = null) -> void:
		hits += 1
		total += amount


var manager: Node2D
var movement_start := Vector2.ZERO
var dash_path: Array[Vector3] = []
var cooldown_mult := 1.0
var enemy := Target.new()
var cover := Target.new()
var failures := PackedStringArray()


func projectile_obstacles(_center: Vector2, _radius: float) -> Array:
	return [cover]


func query_circle_into(_center: Vector2, _radius: float, result: Array) -> void:
	result.assign([enemy])


func roll_damage(amount: float) -> Dictionary:
	return {"damage": amount, "crit": false}


func _ready() -> void:
	manager = self
	add_child(enemy)
	add_child(cover)
	enemy.position = Vector2(0, -14)
	cover.position = enemy.position
	Game.running = true
	for id in ["satellite", "orbit_constellation", "blades", "moonlight_tempest"]:
		for fps in [30, 60, 120]:
			_simulate(id, fps, false)
			_simulate(id, fps, true)
	_check_crossings()
	Game.running = false
	if failures.is_empty():
		print("ORBIT CONTACT TEST PASS")
	else:
		push_error("ORBIT CONTACT TEST FAIL " + ", ".join(failures))
	Audio.quit_game(0 if failures.is_empty() else 1)


func _weapon(id: String):
	var weapon = load("res://scripts/weapons/%s_weapon.gd" % id).new()
	weapon.base_weapon_id = "satellite" if id in ["satellite", "orbit_constellation"] else "blades"
	weapon.setup(self, GameData.WEAPON_STATS[id].size())
	return weapon


func _simulate(id: String, fps: int, resume: bool) -> void:
	for target in [enemy, cover]:
		target.hits = 0
		target.total = 0.0
	var weapon = _weapon(id)
	# 0.7초 동안 모든 궤도가 같은 두 표적에 닿는다. 첫 타격은 0초에 일어난다.
	var frames := roundi(0.7 * fps)
	for i in frames:
		if resume and i == roundi(fps / 3.0):
			var slots := {enemy.get_instance_id(): 0, cover.get_instance_id(): 1}
			var state: Dictionary = weapon.battle_state(slots)
			weapon.free()
			weapon = _weapon(id)
			weapon.restore_battle(state, {0: enemy, 1: cover})
		weapon._process(1.0 / fps)
	var expected := 1 + floori(0.7 / float(weapon.data.hit_cd))
	for target in [enemy, cover]:
		if target.hits != expected or not is_equal_approx(target.total, expected * float(weapon.data.damage)):
			failures.append("%s %dfps 복원=%s %s %d/%d회 피해 %.1f" % [
					id, fps, resume, "적" if target == enemy else "엄폐물", target.hits, expected, target.total])
	weapon.free()


func _check_crossings() -> void:
	var weapon = _weapon("blades")
	enemy.position = Vector2.ZERO
	enemy.radius = 1.0
	weapon._interval = 0.2
	weapon.hit_times[enemy.get_instance_id()] = 0.0
	var contacts := {}
	# 0.2초에 재타격할 수 있지만 이 궤적은 0.19초에 이미 표적을 벗어난다.
	weapon._collect_contacts([enemy], contacts, 1.0, Vector2.ZERO, Vector2(6, 0), 0.18, 0.21)
	if not contacts.is_empty():
		failures.append("대기 중 지나간 궤적에 피해 발생")
	contacts.clear()
	# 계속 닿아 있다면 0.18초부터 0.21초 사이의 2/3 지점에서 대기가 끝난다.
	weapon._collect_contacts([enemy], contacts, 1.0, Vector2.ZERO, Vector2(1, 0), 0.18, 0.21)
	if not contacts.has(enemy) or not is_equal_approx(contacts[enemy].z, 2.0 / 3.0):
		failures.append("접촉 중 재타격 대기 종료 시점 불일치")
	weapon.hit_times.clear()
	for order in [[-8, -4], [-4, -8]]:
		contacts.clear()
		for x in order:
			weapon._collect_contacts([enemy], contacts, 1.0, Vector2(x, 0), Vector2(x + 8, 0), 0.0, 0.03)
		if not contacts.has(enemy) or not is_equal_approx(contacts[enemy].z, 0.25):
			failures.append("검사 순서에 따른 최초 접촉 시각 변경")
	weapon.free()
