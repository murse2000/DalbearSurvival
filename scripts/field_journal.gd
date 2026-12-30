extends RefCounted

## 전투 중에는 이번 출전의 처치만 모으고, 정산할 때 계정 수첩에 합친다.
const BOND := [1, 4, 10]
const MASTERY := [50, 250, 1000]
const STYLES := ["기본", "별빛 파편", "쌍별 궤적", "금빛 성흔"]
const DISCOVERY_REWARD := 2
const SECRET_REWARD := 20
const TRAIL_REWARD := 10
const DAILY_SHARDS := 30
const WEEKLY_KILLS := 500
const WEEKLY_SHARDS := 100
const STORIES := {
	"dal": ["달베어가 달빛 한 줌을 빈 병에 담았다.", "바닥에 구멍이 나서 길에 별이 쏟아졌다.", "길 잃은 친구들이 그 별을 따라 돌아왔다."],
	"star": ["별곰이 밤하늘에서 사라진 별을 찾는다.", "장화 속에서 자꾸 반짝이는 소리가 났다.", "별을 돌려보냈더니 작은 별자리가 생겼다."],
	"frost": ["서리곰이 눈으로 모닥불을 만들었다.", "차가워서 아무도 곁에 앉을 수 없었다.", "불꽃곰이 불을 붙이자 온천이 되었다."],
	"ember": ["불꽃곰이 처음 구운 빵은 새까맸다.", "작은 불씨 하나만 남기고 밤새 연습했다.", "아침이 되자 빵마다 곰 발자국이 익었다."],
	"shade": ["그림자곰은 밤마다 혼자 춤을 추었다.", "등불 아래 발자국이 두 줄 더 늘었다.", "친구들이 따라 출 수 있게 보폭을 줄였다."],
}
const TRAIL := [
	["첫 발자국", "60초 생존 또는 승리", 1], ["흔적 찾기", "몬스터 5종 발견", 5],
	["손에 익은 무기", "무기 한 종류로 50회 처치", 50], ["별빛 동행", "달곰 두 명과 친밀도 1 달성", 2],
	["오늘의 작전", "일일 도전 승리", 1], ["쌍둥이 별", "무기 두 종류 숙련 1 달성", 2],
	["새벽의 수호자", "전투 3회 승리", 3],
]

var species := {}
var bonds := {}
var weapons := {}
var secrets := {}
var days := 0
var last_day := ""
var claimed := 0


static func rank_for(count: int, thresholds: Array) -> int:
	var rank := 0
	for threshold in thresholds:
		if count >= threshold:
			rank += 1
	return rank


static func _valid_count(id: Variant, amount: Variant, ids: Dictionary) -> bool:
	if not id is String or not amount is int or amount <= 0:
		return false
	if not ids.is_empty():
		return ids.has(id)
	if GameData.ENEMIES.has(id):
		return true
	# 변종 번호의 다른 표기를 별도 발견으로 세지 않는다.
	var stage := GameData.stage_from_chapter_enemy_id(id)
	return not stage.is_empty() and GameData.chapter_enemy_id(stage) == id


static func counters(raw: Variant, ids: Dictionary = {}) -> Dictionary:
	var result := {}
	if raw is Dictionary:
		for id in raw:
			if _valid_count(id, raw[id], ids):
				result[id] = raw[id]
	return result


static func valid(saved: Variant) -> bool:
	# 지급 기록 일부가 손상됐을 때 비어 있는 새 수첩으로 덮어쓰지 않는다.
	if not saved is Dictionary:
		return false
	var domains := {"species": {}, "bonds": CharacterData.CHARACTERS,
		"weapons": GameData.WEAPONS, "secrets": GameData.STAGES}
	for key in domains:
		var values = saved.get(key)
		if not values is Dictionary:
			return false
		for id in values:
			if not _valid_count(id, values[id], domains[key]):
				return false
			if key == "secrets" and values[id] > GameData.CHAPTER_STAGE_COUNT:
				return false
	if not saved.get("days") is int or saved.days < 0 or saved.days > TRAIL.size():
		return false
	return saved.get("last_day") is String and saved.get("claimed") is int \
		and saved.claimed >= 0 and saved.claimed < (1 << saved.days)


func snapshot() -> Dictionary:
	return {"species": species, "bonds": bonds, "weapons": weapons, "secrets": secrets,
		"days": days, "last_day": last_day, "claimed": claimed}


func restore(saved: Dictionary) -> void:
	# 구버전 기록이나 다른 계정 복구 시 현재 기기의 지급 상태를 이어받지 않는다.
	species = counters(saved.get("species"))
	bonds = counters(saved.get("bonds"), CharacterData.CHARACTERS)
	weapons = counters(saved.get("weapons"), GameData.WEAPONS)
	secrets = counters(saved.get("secrets"), GameData.STAGES)
	days = clampi(saved.days, 0, TRAIL.size()) if saved.get("days") is int else 0
	last_day = saved.last_day if saved.get("last_day") is String else ""
	claimed = saved.claimed if saved.get("claimed") is int else 0


func trail_values() -> Array:
	var peak := 0
	var trained := 0
	for count in weapons.values():
		peak = maxi(peak, count)
		if count >= MASTERY[0]:
			trained += 1
	return [days, species.size(), peak, bonds.size(), Game.stats.get("daily_clears", 0),
		trained, Game.stats.get("wins", 0)]


func chapter_goal(chapter: String) -> Dictionary:
	var index := GameData.STAGE_ORDER.find(chapter)
	var tier := floori(index / 4.0)
	match index % 4:
		0:
			var target := 100 + tier * 50
			return {"text": "%d마리 처치 후 승리" % target, "met": Game.kills >= target}
		1:
			var target := 10 + tier * 2
			return {"text": "레벨 %d 이상으로 승리" % target, "met": Game.level >= target}
		2:
			var target := 2 + mini(tier, 2)
			return {"text": "무기 %d종으로 적을 처치하고 승리" % target, "met": Game.run_weapon_kills.size() >= target}
		_:
			var limit := 235 - tier * 5
			return {"text": "%d초 안에 보스 격파" % limit, "met": Game.last_boss_killed and Game.time <= limit}


func settle(victory: bool, date: String) -> int:
	var bonus := 0
	for id in Game.run_species:
		if not species.has(id):
			bonus += DISCOVERY_REWARD
		species[id] = int(species.get(id, 0)) + int(Game.run_species[id])
	for id in Game.run_weapon_kills:
		weapons[id] = int(weapons.get(id, 0)) + int(Game.run_weapon_kills[id])
	if victory or Game.time >= 60.0:
		var hero: String = Game.selected_character
		bonds[hero] = int(bonds.get(hero, 0)) + 1
		# 첫 일주일은 연속 접속이 아닌 실제로 함께 싸운 날짜로 센다.
		if date > last_day and days < TRAIL.size():
			days += 1
			last_day = date
	var values := trail_values()
	for i in days:
		if (claimed & (1 << i)) == 0 and values[i] >= TRAIL[i][2]:
			claimed |= 1 << i
			bonus += TRAIL_REWARD
	if victory and Game.mode == "campaign":
		var chapter: String = Game.current_chapter()
		if not secrets.has(chapter) and chapter_goal(chapter).met:
			secrets[chapter] = GameData.stage_number(Game.stage_id)
			bonus += SECRET_REWARD
	return bonus
