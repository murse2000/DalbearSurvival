class_name WeaponBase
extends Node2D

var player
var base_weapon_id := ""
var level := 1
var data: Dictionary = {}
var timer := 0.25
var combat_time := 0.0


func setup(p, lv: int) -> void:
	player = p
	level = lv
	data = GameData.weapon_stats(weapon_id(), level)
	timer = 0.25 + randf() * 0.15
	_on_setup()


func battle_state(_slots: Dictionary) -> Dictionary:
	return {"id": weapon_id(), "timer": timer}


func restore_battle(state: Dictionary, _slots: Dictionary) -> void:
	var remaining = state.get("timer")
	if remaining is float and is_finite(remaining):
		timer = maxf(0.0, remaining)


func inherit_evolution(previous: WeaponBase) -> void:
	# 진화 직전까지 채운 비율을 새 공격 주기에 적용한다.
	timer = maxf(0.0, previous.timer)
	adjust_cooldowns(previous.data, 1.0)


func set_level(lv: int) -> void:
	var previous := data
	level = lv
	data = GameData.weapon_stats(weapon_id(), level)
	adjust_cooldowns(previous, 1.0)
	_on_level_changed()


func weapon_id() -> String:
	return ""


func element() -> String:
	return GameData.weapon_element(weapon_id())


func cooldown() -> float:
	return float(data.get("cooldown", 1.0)) * player.cooldown_mult


func adjust_cooldowns(previous: Dictionary, factor: float) -> void:
	if timer > 0.0 and data.has("cooldown"):
		timer *= factor * float(data["cooldown"]) / float(previous["cooldown"])


func _next_interval(remaining: float, interval: float) -> float:
	# 발동 프레임의 초과 시간만 이월하고, 긴 정지 후 밀린 공격을 몰아서 발사하지 않는다.
	return interval + remaining if remaining > -interval else interval


static func attack_origin(pos: Vector2) -> Vector2:
	return pos + Vector2(0, -15)


func origin() -> Vector2:
	return attack_origin(player.global_position)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if not Game.running:
		return
	combat_time += delta
	# 동시 타격만 묶고 같은 프레임에 밀려 들어온 유성 등 지연 공격은 각각 처리한다.
	var group_hits := is_instance_valid(Game.boss) and not Game.is_endless() and base_weapon_id in [
		"satellite", "blades", "chain", "laser"]
	if group_hits:
		player.manager.begin_attack()
	tick(delta)
	if group_hits:
		player.manager.finish_attack()


func tick(_delta: float) -> void:
	pass


func _on_setup() -> void:
	pass


func _on_level_changed() -> void:
	pass
