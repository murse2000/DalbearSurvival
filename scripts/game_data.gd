class_name GameData
extends RefCounted

## All balance data in one place. Pure static data, no nodes.

const ARENA_HALF := 1700.0
const PLAYER_LIMIT := ARENA_HALF - 30.0
const PLAYER_PROJECTILE_TARGET := Vector2(0, -12)
const PLAYER_PROJECTILE_PADDING := 2.0
const DEFAULT_DURATION := 240.0
const STAGE_ORDER := ["forest", "hive", "ship", "crater", "void",
	"dunes", "frost", "mire", "ruins", "citadel", "trench", "sunspot", "maze", "orbit", "dawn",
	"mirror", "chrono", "grave", "heart", "genesis"]

## Every chapter has one visual / behavioural family. Stage enemies keep the
## family palette and silhouette while gaining a stage-specific crest.
const CHAPTER_ENEMY_CONCEPTS := {
	"forest": "이끼 기생체", "hive": "포자 군체", "ship": "기계 파수병",
	"crater": "잿불 마귀", "void": "공허 망령", "dunes": "모래 독니",
	"frost": "서리 정령", "mire": "독안개 충", "ruins": "폐허 기계",
	"citadel": "성채 기사", "trench": "심연 아귀", "sunspot": "흑점 화령",
	"maze": "미궁 환영", "orbit": "궤도 절단자", "dawn": "새벽 사도",
	"mirror": "거울 파편", "chrono": "시계태엽충", "grave": "별의 시체",
	"heart": "심장 수호충", "genesis": "태초의 파편",
}
const STAGE_ENEMY_SUFFIXES := ["유생", "정찰병", "포식자", "기생체", "수호자",
	"사냥꾼", "변이체", "전령", "군주", "각성체"]
static var _chapter_enemy_cache: Dictionary = {}


## Each new front has its own enemy roster; no existing enemy is re-used.
const NEW_STAGE_ENEMIES := {
	"dunes": ["dune_stalker", "sand_spitter"],
	"frost": ["frost_wisp", "ice_crab"],
	"mire": ["mire_lurker", "toxic_moth"],
	"ruins": ["rust_hound", "cog_sentry"],
	"citadel": ["moon_knight", "astral_seer"],
	"trench": ["abyss_jaw", "deep_larva"],
	"sunspot": ["solar_flare", "magma_wing"],
	"maze": ["maze_weaver", "prism_eye"],
	"orbit": ["orbit_drone", "void_cutter"],
	"dawn": ["dawn_herald", "light_eater"],
	"mirror": ["mirror_wisp", "glass_hound"],
	"chrono": ["chrono_moth", "time_warden"],
	"grave": ["grave_larva", "star_corpse"],
	"heart": ["moon_priest", "heart_guard"],
	"genesis": ["genesis_seraph", "first_dawn"],
}

## Each new front also has its own destructible relics, so terrain never
## recycles the forest/hive/ship props from earlier fronts.
const NEW_STAGE_OBSTACLES := {
	"dunes": ["relic_dunes_a", "relic_dunes_b"],
	"frost": ["relic_frost_a", "relic_frost_b"],
	"mire": ["relic_mire_a", "relic_mire_b"],
	"ruins": ["relic_ruins_a", "relic_ruins_b"],
	"citadel": ["relic_citadel_a", "relic_citadel_b"],
	"trench": ["relic_trench_a", "relic_trench_b"],
	"sunspot": ["relic_sunspot_a", "relic_sunspot_b"],
	"maze": ["relic_maze_a", "relic_maze_b"],
	"orbit": ["relic_orbit_a", "relic_orbit_b"],
	"dawn": ["relic_dawn_a", "relic_dawn_b"],
	"mirror": ["relic_mirror_a", "relic_mirror_b"],
	"chrono": ["relic_chrono_a", "relic_chrono_b"],
	"grave": ["relic_grave_a", "relic_grave_b"],
	"heart": ["relic_heart_a", "relic_heart_b"],
	"genesis": ["relic_genesis_a", "relic_genesis_b"],
}

const WEAPONS := {
	"moon_shot": {
		"name": "달빛 탄환",
		"tag": "MOON SHOT",
		"desc": "가까운 적 중 엄폐물에 가리지 않은 적을 먼저 노립니다.",
		"icon": "res://assets/art/ui/icon_moon_shot.png",
		"scene": "res://scripts/weapons/moon_shot_weapon.gd",
		"max_level": 6,
		"color": Color(1.0, 0.816, 0.424),
	},
	"satellite": {
		"name": "위성 드론",
		"tag": "ORBIT DRONE",
		"desc": "냉기 위성이 곰 주위를 돌며 접근하는 적을 밀어냅니다.",
		"icon": "res://assets/art/ui/icon_satellite.png",
		"scene": "res://scripts/weapons/satellite_weapon.gd",
		"max_level": 6,
		"color": Color(0.549, 0.886, 0.729),
	},
	"pulse": {
		"name": "문 펄스",
		"tag": "MOON PULSE",
		"desc": "달빛 충격파로 주변 적을 밀치고 피해를 줍니다.",
		"icon": "res://assets/art/ui/icon_pulse.png",
		"scene": "res://scripts/weapons/pulse_weapon.gd",
		"max_level": 6,
		"color": Color(0.6, 0.93, 0.95),
	},
	"laser": {
		"name": "성광 레이저",
		"tag": "STAR LASER",
		"desc": "가장 가까운 적에게 관통 레이저를 발사합니다.",
		"icon": "res://assets/art/ui/icon_laser.png",
		"scene": "res://scripts/weapons/laser_weapon.gd",
		"max_level": 6,
		"color": Color(0.75, 0.95, 0.85),
	},
	"meteor": {
		"name": "유성 낙하",
		"tag": "METEOR FALL",
		"desc": "하늘에서 달빛 유성을 소환해 적 밀집 지역을 폭격합니다.",
		"icon": "res://assets/art/ui/icon_meteor.png",
		"scene": "res://scripts/weapons/meteor_weapon.gd",
		"max_level": 6,
		"color": Color(1.0, 0.58, 0.25),
	},
	"chain": {
		"name": "성운 연쇄",
		"tag": "NEBULA CHAIN",
		"desc": "가까운 적부터 전류가 튕기며 감전시킵니다. 추가 줄기는 사거리 안의 보스를 우선합니다.",
		"icon": "res://assets/art/ui/icon_chain.png",
		"scene": "res://scripts/weapons/chain_weapon.gd",
		"max_level": 6,
		"color": Color(0.55, 0.92, 1.0),
	},
	"singularity": {
		"name": "월식 특이점",
		"tag": "ECLIPSE SINGULARITY",
		"desc": "적을 끌어당기며 중심부에 지속 피해를 주고 폭발합니다.",
		"icon": "res://assets/art/ui/icon_singularity.png",
		"scene": "res://scripts/weapons/singularity_weapon.gd",
		"max_level": 6,
		"color": Color(0.78, 0.45, 1.0),
	},
	"blades": {
		"name": "월광 칼날",
		"tag": "MOONLIT BLADES",
		"desc": "달빛 칼날이 곰 주위를 회전하며 적을 베고 참격파를 방출합니다.",
		"icon": "res://assets/art/ui/icon_blades.png",
		"scene": "res://scripts/weapons/blades_weapon.gd",
		"max_level": 6,
		"color": Color(1.0, 0.82, 0.42),
	},
}

const WEAPON_STATS := {
	"moon_shot": [
		{"cooldown": 0.78, "damage": 10.0, "count": 1, "speed": 430.0, "pierce": 0},
		{"cooldown": 0.71, "damage": 13.0, "count": 1, "speed": 445.0, "pierce": 0},
		{"cooldown": 0.64, "damage": 17.0, "count": 2, "speed": 460.0, "pierce": 0},
		{"cooldown": 0.57, "damage": 22.0, "count": 2, "speed": 480.0, "pierce": 1},
		{"cooldown": 0.50, "damage": 28.0, "count": 3, "speed": 500.0, "pierce": 1},
		{"cooldown": 0.43, "damage": 36.0, "count": 3, "speed": 530.0, "pierce": 2},
	],
	"satellite": [
		{"damage": 12.0, "count": 2, "radius": 48.0, "spin": 2.8, "hit_cd": 0.50},
		{"damage": 16.0, "count": 2, "radius": 52.0, "spin": 3.1, "hit_cd": 0.46},
		{"damage": 20.0, "count": 3, "radius": 56.0, "spin": 3.4, "hit_cd": 0.43},
		{"damage": 25.0, "count": 3, "radius": 60.0, "spin": 3.7, "hit_cd": 0.40},
		{"damage": 31.0, "count": 4, "radius": 65.0, "spin": 4.1, "hit_cd": 0.36},
		{"damage": 38.0, "count": 4, "radius": 72.0, "spin": 4.5, "hit_cd": 0.32},
	],
	"pulse": [
		{"cooldown": 3.0, "damage": 16.0, "radius": 96.0, "knock": 130.0},
		{"cooldown": 2.8, "damage": 22.0, "radius": 110.0, "knock": 150.0},
		{"cooldown": 2.55, "damage": 29.0, "radius": 126.0, "knock": 170.0},
		{"cooldown": 2.3, "damage": 38.0, "radius": 142.0, "knock": 200.0},
		{"cooldown": 2.0, "damage": 49.0, "radius": 160.0, "knock": 230.0},
		{"cooldown": 1.7, "damage": 64.0, "radius": 182.0, "knock": 270.0},
	],
	"laser": [
		{"cooldown": 2.4, "damage": 34.0, "width": 20.0, "length": 430.0},
		{"cooldown": 2.2, "damage": 44.0, "width": 22.0, "length": 460.0},
		{"cooldown": 2.0, "damage": 57.0, "width": 24.0, "length": 490.0},
		{"cooldown": 1.8, "damage": 72.0, "width": 27.0, "length": 530.0},
		{"cooldown": 1.55, "damage": 92.0, "width": 31.0, "length": 580.0},
		{"cooldown": 1.3, "damage": 118.0, "width": 38.0, "length": 650.0},
	],
	"meteor": [
		{"cooldown": 3.0, "damage": 38.0, "radius": 62.0, "strikes": 1, "burn_damage": 0.0},
		{"cooldown": 2.8, "damage": 50.0, "radius": 68.0, "strikes": 1, "burn_damage": 6.0},
		{"cooldown": 2.55, "damage": 64.0, "radius": 74.0, "strikes": 2, "burn_damage": 9.0},
		{"cooldown": 2.3, "damage": 82.0, "radius": 80.0, "strikes": 2, "burn_damage": 13.0},
		{"cooldown": 2.05, "damage": 104.0, "radius": 88.0, "strikes": 3, "burn_damage": 18.0},
		{"cooldown": 1.8, "damage": 132.0, "radius": 96.0, "strikes": 3, "burn_damage": 24.0},
	],
	"chain": [
		{"cooldown": 2.6, "damage": 30.0, "chains": 1, "jumps": 4, "range": 180.0},
		{"cooldown": 2.4, "damage": 38.0, "chains": 1, "jumps": 5, "range": 190.0},
		{"cooldown": 2.2, "damage": 48.0, "chains": 2, "jumps": 5, "range": 205.0},
		{"cooldown": 1.95, "damage": 60.0, "chains": 2, "jumps": 6, "range": 220.0},
		{"cooldown": 1.7, "damage": 76.0, "chains": 3, "jumps": 7, "range": 235.0},
		{"cooldown": 1.45, "damage": 96.0, "chains": 3, "jumps": 8, "range": 255.0},
	],
	"singularity": [
		{"cooldown": 5.6, "damage": 90.0, "radius": 105.0, "pull_radius": 230.0, "pull_time": 0.75, "pull_speed": 180.0, "tick_damage": 4.0, "tick_interval": 0.25},
		{"cooldown": 5.2, "damage": 112.0, "radius": 116.0, "pull_radius": 250.0, "pull_time": 0.82, "pull_speed": 200.0, "tick_damage": 6.0, "tick_interval": 0.23},
		{"cooldown": 4.8, "damage": 138.0, "radius": 128.0, "pull_radius": 275.0, "pull_time": 0.9, "pull_speed": 220.0, "tick_damage": 8.0, "tick_interval": 0.21},
		{"cooldown": 4.4, "damage": 168.0, "radius": 140.0, "pull_radius": 300.0, "pull_time": 0.98, "pull_speed": 245.0, "tick_damage": 11.0, "tick_interval": 0.19},
		{"cooldown": 3.9, "damage": 204.0, "radius": 155.0, "pull_radius": 328.0, "pull_time": 1.05, "pull_speed": 272.0, "tick_damage": 14.0, "tick_interval": 0.17},
		{"cooldown": 3.3, "damage": 248.0, "radius": 172.0, "pull_radius": 360.0, "pull_time": 1.15, "pull_speed": 300.0, "tick_damage": 18.0, "tick_interval": 0.15},
	],
	"blades": [
		{"damage": 12.0, "count": 2, "radius": 58.0, "spin": 3.0, "hit_cd": 0.42, "wave_cd": 4.5, "wave_damage": 22.0},
		{"damage": 16.0, "count": 2, "radius": 63.0, "spin": 3.3, "hit_cd": 0.38, "wave_cd": 4.2, "wave_damage": 30.0},
		{"damage": 21.0, "count": 3, "radius": 69.0, "spin": 3.6, "hit_cd": 0.34, "wave_cd": 3.8, "wave_damage": 40.0},
		{"damage": 27.0, "count": 3, "radius": 76.0, "spin": 4.0, "hit_cd": 0.30, "wave_cd": 3.4, "wave_damage": 54.0},
		{"damage": 35.0, "count": 4, "radius": 84.0, "spin": 4.4, "hit_cd": 0.26, "wave_cd": 3.0, "wave_damage": 72.0},
		{"damage": 45.0, "count": 5, "radius": 92.0, "spin": 4.8, "hit_cd": 0.22, "wave_cd": 2.5, "wave_damage": 96.0},
	],
	"moon_barrage": [
		{"cooldown": 1.35, "damage": 116.0, "strikes": 3, "radius": 76.0, "reach": 620.0},
	],
	"orbit_constellation": [
		{"damage": 38.0, "count": 6, "radius": 82.0, "spin": 4.5, "hit_cd": 0.24,
			"chain_cd": 2.4, "chain_damage": 34.0, "chain_range": 150.0, "chain_count": 5},
	],
	"gravity_collapse": [
		{"cooldown": 2.6, "damage": 136.0, "radius": 205.0, "pull_radius": 300.0,
			"pull_time": 0.8, "pull_speed": 220.0, "knock": 320.0},
	],
	"nebula_slash": [
		{"cooldown": 1.3, "damage": 118.0, "side_damage": 64.0, "width": 38.0, "length": 700.0, "beams": 3},
	],
	"galaxy_meteor": [
		{"cooldown": 1.7, "damage": 92.0, "radius": 84.0, "strikes": 5,
			"burn_damage": 22.0, "pull_radius": 150.0, "reach": 700.0},
	],
	"life_circuit": [
		{"cooldown": 1.5, "damage": 120.0, "chains": 3, "jumps": 8, "range": 260.0,
			"heal": 1.2, "max_heal": 12.0},
	],
	"singularity_dash": [
		{"cooldown": 3.2, "damage": 260.0, "radius": 172.0, "pull_radius": 360.0,
			"pull_time": 1.15, "pull_speed": 300.0, "tick_damage": 18.0,
			"tick_interval": 0.15, "travel_speed": 260.0},
	],
	"moonlight_tempest": [
		{"damage": 45.0, "count": 7, "radius": 102.0, "spin": 5.2, "hit_cd": 0.2,
			"wave_cd": 2.2, "wave_damage": 108.0, "wave_heal": 4.0},
	],
}

const PASSIVES := {
	"boots": {
		"name": "제트 부츠",
		"tag": "JET BOOTS",
		"desc": "이동 속도 +8%",
		"icon": "res://assets/art/ui/icon_boots.png",
		"max_level": 5,
		"color": Color(0.9, 0.78, 0.56),
	},
	"core": {
		"name": "에너지 코어",
		"tag": "POWER CORE",
		"desc": "공격 피해 +12%",
		"icon": "res://assets/art/ui/icon_core.png",
		"max_level": 5,
		"color": Color(1.0, 0.816, 0.424),
	},
	"coolant": {
		"name": "냉각 장치",
		"tag": "COOLANT",
		"desc": "공격 대기시간 -7%",
		"icon": "res://assets/art/ui/icon_coolant.png",
		"max_level": 5,
		"color": Color(0.72, 0.9, 1.0),
	},
	"heart": {
		"name": "곰의 심장",
		"tag": "BEAR HEART",
		"desc": "최대 체력 +20, 즉시 회복",
		"icon": "res://assets/art/ui/icon_heart.png",
		"max_level": 5,
		"color": Color(0.92, 0.42, 0.4),
	},
	"magnet": {
		"name": "자력 코일",
		"tag": "MAGNET COIL",
		"desc": "경험치 획득 범위 +28",
		"icon": "res://assets/art/ui/icon_magnet.png",
		"max_level": 5,
		"color": Color(0.85, 0.86, 0.9),
	},
	"star": {
		"name": "행운의 별",
		"tag": "LUCKY STAR",
		"desc": "치명타 확률 +5%",
		"icon": "res://assets/art/ui/icon_star.png",
		"max_level": 5,
		"color": Color(1.0, 0.88, 0.5),
	},
	"armor": {
		"name": "합금 외피",
		"tag": "ALLOY SKIN",
		"desc": "받는 피해 -1",
		"icon": "res://assets/art/ui/icon_armor.png",
		"max_level": 5,
		"color": Color(0.8, 0.84, 0.9),
	},
	"nano": {
		"name": "나노 재생",
		"tag": "NANO REGEN",
		"desc": "초당 체력 +0.5 회복",
		"icon": "res://assets/art/ui/icon_nano.png",
		"max_level": 5,
		"color": Color(0.55, 0.886, 0.729),
	},
}

const ENEMIES := {
	"blob": {
		"name": "젤리 침입자",
		"hp": 14.0,
		"speed": 42.0,
		"damage": 4.0,
		"xp": 1,
		"radius": 10.0,
		"texture": "res://assets/art/char/enemy_slime.png",
		"height": 26.0,
		"color": Color(0.55, 0.85, 0.55),
		"flying": false,
	},
	"drone": {
		"name": "정찰 드론",
		"hp": 10.0,
		"speed": 82.0,
		"damage": 4.0,
		"xp": 2,
		"radius": 12.0,
		"texture": "res://assets/art/char/enemy_bat_0.png",
		"height": 26.0,
		"color": Color(0.72, 0.68, 0.95),
		"flying": true,
	},
	"grey": {
		"name": "회색 침략자",
		"hp": 30.0,
		"speed": 54.0,
		"damage": 7.0,
		"xp": 3,
		"radius": 10.0,
		"texture": "res://assets/art/char/enemy_skeleton.png",
		"height": 38.0,
		"color": Color(0.75, 0.85, 0.8),
		"flying": false,
	},
	"jelly": {
		"name": "플라즈마 해파리",
		"hp": 24.0,
		"speed": 62.0,
		"damage": 6.0,
		"xp": 4,
		"radius": 12.0,
		"texture": "res://assets/art/char/enemy_ghost.png",
		"height": 36.0,
		"color": Color(0.7, 0.55, 0.95),
		"flying": true,
	},
	"mech": {
		"name": "전투 로봇",
		"hp": 120.0,
		"speed": 36.0,
		"damage": 11.0,
		"xp": 12,
		"radius": 18.0,
		"texture": "res://assets/art/char/enemy_stump.png",
		"height": 48.0,
		"color": Color(0.72, 0.78, 0.84),
		"flying": false,
	},
	"spitter": {
		"name": "산성 사수",
		"hp": 24.0,
		"speed": 46.0,
		"damage": 6.0,
		"xp": 3,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_spitter.png",
		"height": 36.0,
		"color": Color(0.58, 0.94, 0.6),
		"flying": false,
		"behavior": "spitter",
	},
	"bomber": {
		"name": "자폭 벌레",
		"hp": 20.0,
		"speed": 72.0,
		"damage": 13.0,
		"xp": 3,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_bomber.png",
		"height": 30.0,
		"color": Color(1.0, 0.6, 0.28),
		"flying": false,
		"behavior": "bomber",
	},
	"burrower": {
		"name": "땅굴 포식자",
		"hp": 36.0,
		"speed": 62.0,
		"damage": 9.0,
		"xp": 4,
		"radius": 12.0,
		"texture": "res://assets/art/char/enemy_burrower.png",
		"height": 32.0,
		"color": Color(0.66, 0.42, 0.8),
		"flying": false,
		"behavior": "burrower",
	},
	"brute": {
		"name": "군체 약탈자",
		"hp": 160.0,
		"speed": 30.0,
		"damage": 16.0,
		"xp": 16,
		"radius": 21.0,
		"texture": "res://assets/art/char/enemy_brute.png",
		"height": 58.0,
		"color": Color(0.72, 0.42, 0.6),
		"flying": false,
		"behavior": "brute",
	},
	"sentinel": {
		"name": "격벽 포탑",
		"hp": 90.0,
		"speed": 18.0,
		"damage": 11.0,
		"xp": 9,
		"radius": 17.0,
		"texture": "res://assets/art/char/enemy_sentinel.png",
		"height": 48.0,
		"color": Color(0.4, 0.9, 0.85),
		"flying": true,
		"behavior": "sentinel",
	},
	"phase": {
		"name": "위상 사냥꾼",
		"hp": 32.0,
		"speed": 74.0,
		"damage": 9.0,
		"xp": 5,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 40.0,
		"color": Color(0.72, 0.52, 0.95),
		"flying": false,
		"behavior": "phase",
	},
	"splitter": {
		"name": "분열체",
		"hp": 46.0,
		"speed": 42.0,
		"damage": 6.0,
		"xp": 4,
		"radius": 13.0,
		"texture": "res://assets/art/char/enemy_splitter.png",
		"height": 34.0,
		"color": Color(0.8, 0.45, 0.9),
		"flying": false,
		"behavior": "splitter",
	},
	"blobling": {
		"name": "분열 조각",
		"hp": 8.0,
		"speed": 64.0,
		"damage": 3.0,
		"xp": 1,
		"radius": 7.0,
		"texture": "res://assets/art/char/enemy_slime.png",
		"height": 18.0,
		"color": Color(0.55, 0.85, 0.55),
		"flying": false,
		"behavior": "blobling",
	},
	"thorn": {
		"name": "가시 덩굴",
		"hp": 46.0,
		"speed": 58.0,
		"damage": 8.0,
		"xp": 4,
		"radius": 12.0,
		"texture": "res://assets/art/char/enemy_burrower.png",
		"height": 38.0,
		"color": Color(0.48, 0.88, 0.48),
		"flying": false,
		"behavior": "brute",
	},
	"moth": {
		"name": "달나방",
		"hp": 16.0,
		"speed": 104.0,
		"damage": 5.0,
		"xp": 2,
		"radius": 9.0,
		"texture": "res://assets/art/char/enemy_bat_0.png",
		"height": 26.0,
		"color": Color(1.0, 0.78, 0.5),
		"flying": true,
		"scale": 0.86,
	},
	"larva": {
		"name": "군체 유충",
		"hp": 9.0,
		"speed": 98.0,
		"damage": 4.0,
		"xp": 1,
		"radius": 7.0,
		"texture": "res://assets/art/char/enemy_slime.png",
		"height": 19.0,
		"color": Color(0.9, 0.95, 0.45),
		"flying": false,
		"scale": 0.72,
	},
	"sporeling": {
		"name": "포자 사수",
		"hp": 27.0,
		"speed": 50.0,
		"damage": 6.0,
		"xp": 3,
		"radius": 10.0,
		"texture": "res://assets/art/char/enemy_ghost.png",
		"height": 29.0,
		"color": Color(0.65, 1.0, 0.55),
		"flying": true,
		"behavior": "spitter",
	},
	"crawler": {
		"name": "격벽 크롤러",
		"hp": 30.0,
		"speed": 90.0,
		"damage": 8.0,
		"xp": 3,
		"radius": 10.0,
		"texture": "res://assets/art/char/enemy_burrower.png",
		"height": 28.0,
		"color": Color(0.45, 0.88, 0.9),
		"flying": false,
		"scale": 0.9,
	},
	"nullifier": {
		"name": "공허 소거자",
		"hp": 34.0,
		"speed": 68.0,
		"damage": 9.0,
		"xp": 5,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 36.0,
		"color": Color(0.68, 0.45, 1.0),
		"flying": false,
		"behavior": "phase",
	},
	"magma": {
		"name": "마그마 포식자",
		"hp": 190.0,
		"speed": 34.0,
		"damage": 18.0,
		"xp": 18,
		"radius": 22.0,
		"texture": "res://assets/art/char/enemy_brute.png",
		"height": 58.0,
		"color": Color(1.0, 0.42, 0.18),
		"flying": false,
		"behavior": "brute",
	},
	"cinder": {
		"name": "잿불 사수",
		"hp": 34.0,
		"speed": 52.0,
		"damage": 8.0,
		"xp": 5,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_spitter.png",
		"height": 36.0,
		"color": Color(1.0, 0.55, 0.24),
		"flying": false,
		"behavior": "spitter",
	},
	"riftling": {
		"name": "균열 망령",
		"hp": 44.0,
		"speed": 78.0,
		"damage": 11.0,
		"xp": 6,
		"radius": 11.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 38.0,
		"color": Color(0.72, 0.38, 1.0),
		"flying": false,
		"behavior": "phase",
	},
	"void_moth": {
		"name": "심연 나방",
		"hp": 20.0,
		"speed": 112.0,
		"damage": 6.0,
		"xp": 3,
		"radius": 9.0,
		"texture": "res://assets/art/char/enemy_bat_0.png",
		"height": 26.0,
		"color": Color(0.75, 0.5, 1.0),
		"flying": true,
		"scale": 0.86,
	},
	"dune_stalker": {
		"name": "사막 추적자", "hp": 58.0, "speed": 62.0, "damage": 11.0, "xp": 18,
		"radius": 14.0, "texture": "res://assets/art/char/new_enemy_dune_stalker.png",
		"height": 38.0, "color": Color(0.82, 0.48, 0.24), "flying": false, "behavior": "brute",
	},
	"sand_spitter": {
		"name": "모래 사수", "hp": 42.0, "speed": 52.0, "damage": 9.0, "xp": 14,
		"radius": 11.0, "texture": "res://assets/art/char/new_enemy_sand_spitter.png",
		"height": 34.0, "color": Color(0.9, 0.68, 0.34), "flying": false, "behavior": "spitter",
	},
	"frost_wisp": {
		"name": "서리 정령", "hp": 44.0, "speed": 74.0, "damage": 9.0, "xp": 16,
		"radius": 10.0, "texture": "res://assets/art/char/new_enemy_frost_wisp.png",
		"height": 32.0, "color": Color(0.55, 0.84, 0.98), "flying": true,
	},
	"ice_crab": {
		"name": "빙갑 게", "hp": 68.0, "speed": 44.0, "damage": 12.0, "xp": 20,
		"radius": 16.0, "texture": "res://assets/art/char/new_enemy_ice_crab.png",
		"height": 32.0, "color": Color(0.48, 0.72, 0.9), "flying": false, "behavior": "brute",
	},
	"mire_lurker": {
		"name": "수렁 잠복자", "hp": 62.0, "speed": 58.0, "damage": 10.0, "xp": 19,
		"radius": 13.0, "texture": "res://assets/art/char/new_enemy_mire_lurker.png",
		"height": 36.0, "color": Color(0.48, 0.6, 0.28), "flying": false, "behavior": "burrower",
	},
	"toxic_moth": {
		"name": "독나방", "hp": 40.0, "speed": 108.0, "damage": 9.0, "xp": 14,
		"radius": 9.0, "texture": "res://assets/art/char/new_enemy_toxic_moth.png",
		"height": 28.0, "color": Color(0.62, 0.78, 0.3), "flying": true, "scale": 0.9,
	},
	"rust_hound": {
		"name": "녹슨 사냥개", "hp": 60.0, "speed": 86.0, "damage": 11.0, "xp": 22,
		"radius": 13.0, "texture": "res://assets/art/char/new_enemy_rust_hound.png",
		"height": 34.0, "color": Color(0.58, 0.42, 0.3), "flying": false, "behavior": "brute",
	},
	"cog_sentry": {
		"name": "톱니 파수꾼", "hp": 74.0, "speed": 38.0, "damage": 10.0, "xp": 24,
		"radius": 15.0, "texture": "res://assets/art/char/new_enemy_cog_sentry.png",
		"height": 36.0, "color": Color(0.56, 0.6, 0.64), "flying": false, "behavior": "sentinel",
	},
	"moon_knight": {
		"name": "월광 기사", "hp": 64.0, "speed": 60.0, "damage": 12.0, "xp": 26,
		"radius": 15.0, "texture": "res://assets/art/char/new_enemy_moon_knight.png",
		"height": 40.0, "color": Color(0.62, 0.56, 0.8), "flying": false, "behavior": "brute",
	},
	"astral_seer": {
		"name": "별안 현자", "hp": 48.0, "speed": 50.0, "damage": 11.0, "xp": 24,
		"radius": 12.0, "texture": "res://assets/art/char/new_enemy_astral_seer.png",
		"height": 34.0, "color": Color(0.48, 0.44, 0.76), "flying": true, "behavior": "spitter",
	},
	"abyss_jaw": {
		"name": "심연 아가리", "hp": 76.0, "speed": 52.0, "damage": 13.0, "xp": 28,
		"radius": 18.0, "texture": "res://assets/art/char/new_enemy_abyss_jaw.png",
		"height": 44.0, "color": Color(0.38, 0.28, 0.56), "flying": false, "behavior": "brute",
	},
	"deep_larva": {
		"name": "심층 유충", "hp": 44.0, "speed": 100.0, "damage": 10.0, "xp": 18,
		"radius": 9.0, "texture": "res://assets/art/char/new_enemy_deep_larva.png",
		"height": 28.0, "color": Color(0.42, 0.34, 0.56), "flying": false, "scale": 0.85,
	},
	"solar_flare": {
		"name": "태양불꽃", "hp": 54.0, "speed": 70.0, "damage": 12.0, "xp": 26,
		"radius": 12.0, "texture": "res://assets/art/char/new_enemy_solar_flare.png",
		"height": 36.0, "color": Color(0.92, 0.48, 0.18), "flying": true,
	},
	"magma_wing": {
		"name": "마그마 날개", "hp": 66.0, "speed": 92.0, "damage": 13.0, "xp": 28,
		"radius": 14.0, "texture": "res://assets/art/char/new_enemy_magma_wing.png",
		"height": 38.0, "color": Color(0.84, 0.3, 0.16), "flying": true,
	},
	"maze_weaver": {
		"name": "미궁 직조자", "hp": 78.0, "speed": 66.0, "damage": 14.0, "xp": 30,
		"radius": 16.0, "texture": "res://assets/art/char/new_enemy_maze_weaver.png",
		"height": 42.0, "color": Color(0.5, 0.42, 0.72), "flying": false, "behavior": "phase",
	},
	"prism_eye": {
		"name": "프리즘 눈", "hp": 56.0, "speed": 45.0, "damage": 12.0, "xp": 30,
		"radius": 15.0, "texture": "res://assets/art/char/new_enemy_prism_eye.png",
		"height": 38.0, "color": Color(0.38, 0.5, 0.72), "flying": true, "behavior": "sentinel",
	},
	"orbit_drone": {
		"name": "궤도 드론", "hp": 52.0, "speed": 100.0, "damage": 13.0, "xp": 28,
		"radius": 12.0, "texture": "res://assets/art/char/new_enemy_orbit_drone.png",
		"height": 34.0, "color": Color(0.36, 0.62, 0.7), "flying": true,
	},
	"void_cutter": {
		"name": "공허 절단자", "hp": 82.0, "speed": 74.0, "damage": 15.0, "xp": 34,
		"radius": 14.0, "texture": "res://assets/art/char/new_enemy_void_cutter.png",
		"height": 40.0, "color": Color(0.4, 0.28, 0.62), "flying": false, "behavior": "phase",
	},
	"dawn_herald": {
		"name": "새벽 전령", "hp": 88.0, "speed": 58.0, "damage": 15.0, "xp": 38,
		"radius": 18.0, "texture": "res://assets/art/char/new_enemy_dawn_herald.png",
		"height": 46.0, "color": Color(0.84, 0.68, 0.36), "flying": false, "behavior": "brute",
	},
	"light_eater": {
		"name": "빛 포식자", "hp": 72.0, "speed": 80.0, "damage": 14.0, "xp": 38,
		"radius": 16.0, "texture": "res://assets/art/char/new_enemy_light_eater.png",
		"height": 42.0, "color": Color(0.74, 0.52, 0.26), "flying": true, "behavior": "sentinel",
	},
	"mirror_wisp": {
		"name": "거울 도깨비불", "hp": 102.0, "speed": 92.0, "damage": 24.0, "xp": 34,
		"radius": 14.0, "texture": "res://assets/art/char/new_enemy_mirror_wisp.png",
		"height": 40.0, "color": Color(0.6, 0.92, 0.98), "flying": true, "behavior": "spitter",
	},
	"glass_hound": {
		"name": "유리 사냥개", "hp": 128.0, "speed": 78.0, "damage": 26.0, "xp": 38,
		"radius": 17.0, "texture": "res://assets/art/char/new_enemy_glass_hound.png",
		"height": 48.0, "color": Color(0.66, 0.86, 0.94), "flying": false, "behavior": "brute",
	},
	"chrono_moth": {
		"name": "시계 나방", "hp": 115.0, "speed": 100.0, "damage": 25.0, "xp": 36,
		"radius": 14.0, "texture": "res://assets/art/char/new_enemy_chrono_moth.png",
		"height": 40.0, "color": Color(0.86, 0.7, 0.4), "flying": true, "behavior": "phase",
	},
	"time_warden": {
		"name": "시간 파수병", "hp": 158.0, "speed": 55.0, "damage": 28.0, "xp": 42,
		"radius": 19.0, "texture": "res://assets/art/char/new_enemy_time_warden.png",
		"height": 54.0, "color": Color(0.72, 0.58, 0.38), "flying": false, "behavior": "sentinel",
	},
	"grave_larva": {
		"name": "성해 유충", "hp": 134.0, "speed": 70.0, "damage": 26.0, "xp": 38,
		"radius": 15.0, "texture": "res://assets/art/char/new_enemy_grave_larva.png",
		"height": 42.0, "color": Color(0.56, 0.42, 0.72), "flying": false, "behavior": "burrower",
	},
	"star_corpse": {
		"name": "별의 잔해", "hp": 196.0, "speed": 42.0, "damage": 31.0, "xp": 46,
		"radius": 21.0, "texture": "res://assets/art/char/new_enemy_star_corpse.png",
		"height": 60.0, "color": Color(0.52, 0.56, 0.82), "flying": false, "behavior": "brute",
	},
	"moon_priest": {
		"name": "월광 사제", "hp": 154.0, "speed": 64.0, "damage": 28.0, "xp": 40,
		"radius": 16.0, "texture": "res://assets/art/char/new_enemy_moon_priest.png",
		"height": 46.0, "color": Color(0.86, 0.74, 0.5), "flying": false, "behavior": "spitter",
	},
	"heart_guard": {
		"name": "심장 수호병", "hp": 224.0, "speed": 48.0, "damage": 34.0, "xp": 50,
		"radius": 22.0, "texture": "res://assets/art/char/new_enemy_heart_guard.png",
		"height": 62.0, "color": Color(0.74, 0.46, 0.54), "flying": false, "behavior": "brute",
	},
	"genesis_seraph": {
		"name": "태초 세라핌", "hp": 180.0, "speed": 105.0, "damage": 31.0, "xp": 46,
		"radius": 17.0, "texture": "res://assets/art/char/new_enemy_genesis_seraph.png",
		"height": 48.0, "color": Color(0.96, 0.88, 0.62), "flying": true, "behavior": "phase",
	},
	"first_dawn": {
		"name": "첫 새벽의 그림자", "hp": 260.0, "speed": 52.0, "damage": 37.0, "xp": 56,
		"radius": 23.0, "texture": "res://assets/art/char/new_enemy_first_dawn.png",
		"height": 66.0, "color": Color(0.86, 0.68, 0.4), "flying": false, "behavior": "brute",
	},
	"elder_treant": {
		"name": "고목 수호자",
		"hp": 520.0,
		"speed": 28.0,
		"damage": 14.0,
		"xp": 30,
		"radius": 36.0,
		"texture": "res://assets/art/char/enemy_brute.png",
		"height": 82.0,
		"color": Color(0.45, 0.8, 0.42),
		"flying": false,
		"mini_boss": true,
		"mini_style": "slam",
		"scale": 1.35,
	},
	"moon_stalker": {
		"name": "월식 추적자",
		"hp": 460.0,
		"speed": 62.0,
		"damage": 13.0,
		"xp": 28,
		"radius": 26.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 64.0,
		"color": Color(0.7, 0.48, 1.0),
		"flying": false,
		"mini_boss": true,
		"mini_style": "charger",
		"scale": 1.2,
	},
	"spore_mother": {
		"name": "포자 모체",
		"hp": 560.0,
		"speed": 28.0,
		"damage": 15.0,
		"xp": 32,
		"radius": 36.0,
		"texture": "res://assets/art/char/enemy_queen.png",
		"height": 84.0,
		"color": Color(0.62, 1.0, 0.5),
		"flying": false,
		"mini_boss": true,
		"mini_style": "summon",
		"scale": 0.62,
	},
	"hive_tyrant": {
		"name": "군체 폭군",
		"hp": 700.0,
		"speed": 34.0,
		"damage": 17.0,
		"xp": 36,
		"radius": 40.0,
		"texture": "res://assets/art/char/enemy_brute.png",
		"height": 90.0,
		"color": Color(0.8, 0.4, 0.62),
		"flying": false,
		"mini_boss": true,
		"mini_style": "slam",
		"scale": 1.5,
	},
	"bulwark": {
		"name": "격벽 파괴자",
		"hp": 620.0,
		"speed": 26.0,
		"damage": 15.0,
		"xp": 34,
		"radius": 38.0,
		"texture": "res://assets/art/char/enemy_sentinel.png",
		"height": 80.0,
		"color": Color(0.35, 0.9, 0.9),
		"flying": true,
		"mini_boss": true,
		"mini_style": "beam",
		"scale": 1.35,
	},
	"void_reaver": {
		"name": "공허 사냥꾼",
		"hp": 580.0,
		"speed": 46.0,
		"damage": 16.0,
		"xp": 34,
		"radius": 30.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 70.0,
		"color": Color(0.72, 0.4, 1.0),
		"flying": true,
		"mini_boss": true,
		"mini_style": "caster",
		"scale": 1.25,
	},
	"magma_titan": {
		"name": "용암 거인",
		"hp": 760.0,
		"speed": 30.0,
		"damage": 18.0,
		"xp": 38,
		"radius": 42.0,
		"texture": "res://assets/art/char/enemy_brute.png",
		"height": 94.0,
		"color": Color(1.0, 0.35, 0.14),
		"flying": false,
		"mini_boss": true,
		"mini_style": "slam",
		"scale": 1.55,
	},
	"ash_witch": {
		"name": "잿빛 마녀",
		"hp": 640.0,
		"speed": 34.0,
		"damage": 16.0,
		"xp": 36,
		"radius": 32.0,
		"texture": "res://assets/art/char/enemy_queen.png",
		"height": 76.0,
		"color": Color(1.0, 0.52, 0.28),
		"flying": true,
		"mini_boss": true,
		"mini_style": "caster",
		"scale": 0.58,
	},
	"rift_hunter": {
		"name": "균열 추적자",
		"hp": 690.0,
		"speed": 70.0,
		"damage": 19.0,
		"xp": 38,
		"radius": 30.0,
		"texture": "res://assets/art/char/enemy_phase.png",
		"height": 70.0,
		"color": Color(0.7, 0.35, 1.0),
		"flying": true,
		"mini_boss": true,
		"mini_style": "charger",
		"scale": 1.25,
	},
	"star_eater": {
		"name": "별을 삼키는 자",
		"hp": 860.0,
		"speed": 30.0,
		"damage": 21.0,
		"xp": 42,
		"radius": 40.0,
		"texture": "res://assets/art/char/enemy_boss.png",
		"height": 88.0,
		"color": Color(0.55, 0.25, 0.95),
		"flying": true,
		"mini_boss": true,
		"mini_style": "summon",
		"scale": 0.62,
	},
	"dune_queen": {
		"name": "사막 여왕", "hp": 1000.0, "speed": 34.0, "damage": 24.0, "xp": 45,
		"radius": 42.0, "texture": "res://assets/art/char/new_mini_dune_queen.png",
		"height": 90.0, "color": Color(0.8, 0.45, 0.2), "flying": false,
		"mini_boss": true, "mini_style": "slam", "scale": 1.35,
	},
	"frost_colossus": {
		"name": "서리 거상", "hp": 1150.0, "speed": 28.0, "damage": 25.0, "xp": 48,
		"radius": 46.0, "texture": "res://assets/art/char/new_mini_frost_colossus.png",
		"height": 96.0, "color": Color(0.42, 0.7, 0.92), "flying": false,
		"mini_boss": true, "mini_style": "slam", "scale": 1.45,
	},
	"mire_mother": {
		"name": "수렁 모체", "hp": 1250.0, "speed": 30.0, "damage": 26.0, "xp": 50,
		"radius": 44.0, "texture": "res://assets/art/char/new_mini_mire_mother.png",
		"height": 92.0, "color": Color(0.4, 0.62, 0.26), "flying": false,
		"mini_boss": true, "mini_style": "summon", "scale": 1.35,
	},
	"iron_executor": {
		"name": "강철 집행자", "hp": 1400.0, "speed": 36.0, "damage": 28.0, "xp": 54,
		"radius": 44.0, "texture": "res://assets/art/char/new_mini_iron_executor.png",
		"height": 94.0, "color": Color(0.5, 0.54, 0.6), "flying": false,
		"mini_boss": true, "mini_style": "beam", "scale": 1.4,
	},
	"citadel_guardian": {
		"name": "성채 파수병", "hp": 1550.0, "speed": 32.0, "damage": 30.0, "xp": 58,
		"radius": 48.0, "texture": "res://assets/art/char/new_mini_citadel_guardian.png",
		"height": 100.0, "color": Color(0.55, 0.44, 0.76), "flying": false,
		"mini_boss": true, "mini_style": "caster", "scale": 1.5,
	},
	"trench_devourer": {
		"name": "해구 포식자", "hp": 1700.0, "speed": 38.0, "damage": 32.0, "xp": 62,
		"radius": 48.0, "texture": "res://assets/art/char/new_mini_trench_devourer.png",
		"height": 102.0, "color": Color(0.32, 0.24, 0.48), "flying": false,
		"mini_boss": true, "mini_style": "charger", "scale": 1.5,
	},
	"solar_tyrant": {
		"name": "흑점 폭군", "hp": 1850.0, "speed": 40.0, "damage": 34.0, "xp": 66,
		"radius": 50.0, "texture": "res://assets/art/char/new_mini_solar_tyrant.png",
		"height": 104.0, "color": Color(0.86, 0.4, 0.14), "flying": false,
		"mini_boss": true, "mini_style": "slam", "scale": 1.55,
	},
	"maze_oracle": {
		"name": "미궁 예언자", "hp": 2000.0, "speed": 34.0, "damage": 36.0, "xp": 70,
		"radius": 46.0, "texture": "res://assets/art/char/new_mini_maze_oracle.png",
		"height": 100.0, "color": Color(0.44, 0.36, 0.72), "flying": false,
		"mini_boss": true, "mini_style": "caster", "scale": 1.45,
	},
	"orbit_breaker": {
		"name": "궤도 파괴자", "hp": 2200.0, "speed": 30.0, "damage": 38.0, "xp": 74,
		"radius": 50.0, "texture": "res://assets/art/char/new_mini_orbit_breaker.png",
		"height": 108.0, "color": Color(0.3, 0.58, 0.66), "flying": false,
		"mini_boss": true, "mini_style": "beam", "scale": 1.55,
	},
	"dawn_seraph": {
		"name": "새벽 세라핌", "hp": 2500.0, "speed": 42.0, "damage": 42.0, "xp": 80,
		"radius": 52.0, "texture": "res://assets/art/char/new_mini_dawn_seraph.png",
		"height": 112.0, "color": Color(0.84, 0.66, 0.32), "flying": false,
		"mini_boss": true, "mini_style": "summon", "scale": 1.6,
	},
	"mirror_warden": {
		"name": "프리즘 파수꾼", "hp": 2600.0, "speed": 44.0, "damage": 56.0, "xp": 86,
		"radius": 54.0, "texture": "res://assets/art/char/new_mini_mirror_warden.png",
		"height": 114.0, "color": Color(0.58, 0.88, 0.96), "flying": false,
		"mini_boss": true, "mini_style": "mirror", "scale": 1.5,
	},
	"chrono_devourer": {
		"name": "시간 포식자", "hp": 2800.0, "speed": 46.0, "damage": 60.0, "xp": 92,
		"radius": 56.0, "texture": "res://assets/art/char/new_mini_chrono_devourer.png",
		"height": 118.0, "color": Color(0.74, 0.58, 0.34), "flying": false,
		"mini_boss": true, "mini_style": "chrono", "scale": 1.55,
	},
	"grave_collector": {
		"name": "성해 수집가", "hp": 3000.0, "speed": 44.0, "damage": 64.0, "xp": 98,
		"radius": 58.0, "texture": "res://assets/art/char/new_mini_grave_collector.png",
		"height": 120.0, "color": Color(0.54, 0.42, 0.74), "flying": false,
		"mini_boss": true, "mini_style": "grave", "scale": 1.6,
	},
	"moon_captain": {
		"name": "월광 기사단장", "hp": 3300.0, "speed": 48.0, "damage": 68.0, "xp": 104,
		"radius": 58.0, "texture": "res://assets/art/char/new_mini_moon_captain.png",
		"height": 122.0, "color": Color(0.86, 0.72, 0.44), "flying": false,
		"mini_boss": true, "mini_style": "captain", "scale": 1.6,
	},
	"genesis_mother": {
		"name": "새벽의 어머니", "hp": 3600.0, "speed": 50.0, "damage": 72.0, "xp": 112,
		"radius": 60.0, "texture": "res://assets/art/char/new_mini_genesis_mother.png",
		"height": 126.0, "color": Color(0.92, 0.8, 0.48), "flying": false,
		"mini_boss": true, "mini_style": "genesis", "scale": 1.65,
	},
	"boss_scout": {
		"name": "정찰 모선",
		"hp": 900.0,
		"speed": 30.0,
		"damage": 16.0,
		"xp": 45,
		"radius": 48.0,
		"texture": "res://assets/art/char/enemy_boss.png",
		"height": 112.0,
		"color": Color(0.6, 0.5, 0.9),
		"flying": true,
		"boss": true,
		"style": "scout",
		"scale": 0.62,
	},
	"boss_queen": {
		"name": "군체 여왕",
		"hp": 1600.0,
		"speed": 24.0,
		"damage": 18.0,
		"xp": 70,
		"radius": 52.0,
		"texture": "res://assets/art/char/enemy_queen.png",
		"height": 116.0,
		"color": Color(0.76, 0.5, 0.86),
		"flying": false,
		"boss": true,
		"style": "queen",
		"scale": 1.0,
	},
	"boss_final": {
		"name": "모선 '달을 삼킨 자'",
		"hp": 2600.0,
		"speed": 26.0,
		"damage": 22.0,
		"xp": 90,
		"radius": 62.0,
		"texture": "res://assets/art/char/enemy_boss.png",
		"height": 112.0,
		"color": Color(0.8, 0.4, 0.75),
		"flying": true,
		"boss": true,
		"style": "ship",
		"scale": 1.0,
	},
	"boss_leviathan": {
		"name": "재의 레비아탄",
		"hp": 3400.0,
		"speed": 25.0,
		"damage": 25.0,
		"xp": 110,
		"radius": 64.0,
		"texture": "res://assets/art/char/enemy_boss.png",
		"height": 120.0,
		"color": Color(1.0, 0.38, 0.18),
		"flying": true,
		"boss": true,
		"style": "ship",
		"scale": 1.08,
	},
	"boss_eclipse": {
		"name": "월식의 군주",
		"hp": 4400.0,
		"speed": 28.0,
		"damage": 30.0,
		"xp": 135,
		"radius": 70.0,
		"texture": "res://assets/art/char/enemy_boss.png",
		"height": 126.0,
		"color": Color(0.58, 0.24, 1.0),
		"flying": true,
		"boss": true,
		"style": "ship",
		"scale": 1.18,
	},
	"boss_dune": {
		"name": "사막의 스콜피온", "hp": 4800.0, "speed": 30.0, "damage": 28.0, "xp": 130,
		"radius": 64.0, "texture": "res://assets/art/char/new_boss_dune.png", "height": 124.0,
		"color": Color(0.84, 0.36, 0.16), "flying": true, "boss": true, "style": "queen", "scale": 1.10,
	},
	"boss_frost": {
		"name": "서리 거인", "hp": 5400.0, "speed": 28.0, "damage": 30.0, "xp": 140,
		"radius": 68.0, "texture": "res://assets/art/char/new_boss_frost.png", "height": 128.0,
		"color": Color(0.4, 0.68, 0.9), "flying": true, "boss": true, "style": "ship", "scale": 1.15,
	},
	"boss_mire": {
		"name": "독니 여왕", "hp": 6100.0, "speed": 30.0, "damage": 32.0, "xp": 150,
		"radius": 68.0, "texture": "res://assets/art/char/new_boss_mire.png", "height": 130.0,
		"color": Color(0.38, 0.6, 0.24), "flying": true, "boss": true, "style": "queen", "scale": 1.15,
	},
	"boss_ruins": {
		"name": "폐허의 강철신", "hp": 6900.0, "speed": 32.0, "damage": 34.0, "xp": 160,
		"radius": 70.0, "texture": "res://assets/art/char/new_boss_ruins.png", "height": 132.0,
		"color": Color(0.46, 0.5, 0.56), "flying": true, "boss": true, "style": "ship", "scale": 1.20,
	},
	"boss_citadel": {
		"name": "달빛 성채의 군주", "hp": 7800.0, "speed": 30.0, "damage": 36.0, "xp": 170,
		"radius": 72.0, "texture": "res://assets/art/char/new_boss_citadel.png", "height": 136.0,
		"color": Color(0.5, 0.4, 0.74), "flying": true, "boss": true, "style": "queen", "scale": 1.25,
	},
	"boss_trench": {
		"name": "심연 포식자", "hp": 8800.0, "speed": 34.0, "damage": 38.0, "xp": 180,
		"radius": 74.0, "texture": "res://assets/art/char/new_boss_trench.png", "height": 138.0,
		"color": Color(0.28, 0.2, 0.42), "flying": true, "boss": true, "style": "ship", "scale": 1.30,
	},
	"boss_solar": {
		"name": "흑점의 군주", "hp": 9900.0, "speed": 32.0, "damage": 41.0, "xp": 195,
		"radius": 76.0, "texture": "res://assets/art/char/new_boss_solar.png", "height": 140.0,
		"color": Color(0.9, 0.32, 0.1), "flying": true, "boss": true, "style": "queen", "scale": 1.35,
	},
	"boss_maze": {
		"name": "미궁의 현자", "hp": 11200.0, "speed": 36.0, "damage": 44.0, "xp": 210,
		"radius": 78.0, "texture": "res://assets/art/char/new_boss_maze.png", "height": 142.0,
		"color": Color(0.42, 0.3, 0.68), "flying": true, "boss": true, "style": "ship", "scale": 1.40,
	},
	"boss_orbit": {
		"name": "종말의 궤도신", "hp": 12600.0, "speed": 38.0, "damage": 47.0, "xp": 225,
		"radius": 80.0, "texture": "res://assets/art/char/new_boss_orbit.png", "height": 146.0,
		"color": Color(0.26, 0.54, 0.62), "flying": true, "boss": true, "style": "queen", "scale": 1.45,
	},
	"boss_dawn": {
		"name": "새벽을 삼킨 자", "hp": 14500.0, "speed": 40.0, "damage": 52.0, "xp": 250,
		"radius": 84.0, "texture": "res://assets/art/char/new_boss_dawn.png", "height": 150.0,
		"color": Color(0.86, 0.66, 0.28), "flying": true, "boss": true, "style": "ship", "scale": 1.55,
	},
	"boss_mirror": {
		"name": "거울의 거신", "hp": 16000.0, "speed": 42.0, "damage": 58.0, "xp": 270,
		"radius": 86.0, "texture": "res://assets/art/char/new_boss_mirror.png", "height": 152.0,
		"color": Color(0.58, 0.88, 0.96), "flying": true, "boss": true, "style": "mirror", "scale": 1.60,
	},
	"boss_chrono": {
		"name": "시계태엽 예언자", "hp": 17000.0, "speed": 44.0, "damage": 62.0, "xp": 290,
		"radius": 88.0, "texture": "res://assets/art/char/new_boss_chrono.png", "height": 154.0,
		"color": Color(0.8, 0.62, 0.36), "flying": true, "boss": true, "style": "chrono", "scale": 1.65,
	},
	"boss_grave": {
		"name": "별의 장례자", "hp": 18000.0, "speed": 46.0, "damage": 66.0, "xp": 310,
		"radius": 90.0, "texture": "res://assets/art/char/new_boss_grave.png", "height": 156.0,
		"color": Color(0.6, 0.48, 0.82), "flying": true, "boss": true, "style": "grave", "scale": 1.70,
	},
	"boss_heart": {
		"name": "달의 심장", "hp": 19000.0, "speed": 48.0, "damage": 70.0, "xp": 330,
		"radius": 92.0, "texture": "res://assets/art/char/new_boss_heart.png", "height": 158.0,
		"color": Color(0.9, 0.56, 0.62), "flying": true, "boss": true, "style": "heart", "scale": 1.75,
	},
	"boss_genesis": {
		"name": "태초의 달", "hp": 20000.0, "speed": 50.0, "damage": 75.0, "xp": 360,
		"radius": 96.0, "texture": "res://assets/art/char/new_boss_genesis.png", "height": 162.0,
		"color": Color(0.96, 0.86, 0.52), "flying": true, "boss": true, "style": "genesis", "scale": 1.80,
	},
}

const BASE_STATS := {
	"max_hp": 100.0,
	"speed": 122.0,
	"damage_mult": 1.0,
	"cooldown_mult": 1.0,
	"pickup_radius": 48.0,
	"armor": 0.0,
	"crit": 0.05,
	"crit_mult": 1.75,
	"regen": 0.0,
}

## Destructible terrain placed on each battlefield. `burst` is the shatter
## effect family; `drop` is the XP reward for breaking it.
const DESTRUCTIBLES := {
	"forest_tree": {
		"texture": "res://assets/art/world/tree_broad.png", "radius": 30.0,
		"hp": 230.0, "color": Color(0.55, 0.85, 0.55), "drop": 3, "burst": "",
	},
	"forest_rock": {
		"texture": "res://assets/art/world/rock_1.png", "radius": 24.0,
		"hp": 165.0, "color": Color(0.7, 0.72, 0.68), "drop": 2, "burst": "",
	},
	"forest_crystal": {
		"texture": "res://assets/art/world/alien_crystal.png", "radius": 18.0,
		"hp": 90.0, "color": Color(0.4, 0.95, 1.0), "drop": 2, "burst": "shard",
	},
	"hive_egg": {
		"texture": "res://assets/art/world/hive_egg.png", "radius": 22.0,
		"hp": 115.0, "color": Color(0.55, 1.0, 0.55), "drop": 2, "burst": "acid",
	},
	"hive_pod": {
		"texture": "res://assets/art/world/hive_pod.png", "radius": 26.0,
		"hp": 165.0, "color": Color(0.72, 0.45, 1.0), "drop": 3, "burst": "acid",
	},
	"hive_coral": {
		"texture": "res://assets/art/world/hive_coral.png", "radius": 28.0,
		"hp": 235.0, "color": Color(0.82, 0.48, 1.0), "drop": 3, "burst": "",
	},
	"ship_pod": {
		"texture": "res://assets/art/world/ship_pod.png", "radius": 24.0,
		"hp": 180.0, "color": Color(0.35, 0.92, 0.95), "drop": 3, "burst": "shock",
	},
	"ship_console": {
		"texture": "res://assets/art/world/ship_console.png", "radius": 22.0,
		"hp": 135.0, "color": Color(0.4, 0.88, 1.0), "drop": 2, "burst": "shock",
	},
	"ship_wall": {
		"texture": "res://assets/art/world/ship_wall.png", "radius": 34.0,
		"hp": 330.0, "color": Color(0.55, 0.78, 0.82), "drop": 4, "burst": "",
	},
	"crater_boulder": {
		"texture": "res://assets/art/world/rock_1.png", "radius": 28.0,
		"hp": 210.0, "color": Color(1.0, 0.53, 0.28), "drop": 3, "burst": "",
	},
	"crater_spire": {
		"texture": "res://assets/art/world/hive_pillar.png", "radius": 22.0,
		"hp": 135.0, "color": Color(1.0, 0.42, 0.18), "drop": 2, "burst": "shard",
	},
	"void_reactor": {
		"texture": "res://assets/art/world/ship_console.png", "radius": 24.0,
		"hp": 165.0, "color": Color(0.66, 0.54, 1.0), "drop": 2, "burst": "shock",
	},
	"void_crystal": {
		"texture": "res://assets/art/world/alien_crystal.png", "radius": 20.0,
		"hp": 115.0, "color": Color(0.85, 0.42, 1.0), "drop": 2, "burst": "shard",
	},
	"relic_dunes_a": {
		"texture": "res://assets/art/world/relic_dunes_a.png", "radius": 28.0,
		"hp": 210.0, "color": Color(0.86, 0.5, 0.24), "drop": 3, "burst": "",
	},
	"relic_dunes_b": {
		"texture": "res://assets/art/world/relic_dunes_b.png", "radius": 24.0,
		"hp": 170.0, "color": Color(0.92, 0.62, 0.3), "drop": 2, "burst": "shard",
	},
	"relic_frost_a": {
		"texture": "res://assets/art/world/relic_frost_a.png", "radius": 30.0,
		"hp": 240.0, "color": Color(0.55, 0.82, 0.96), "drop": 3, "burst": "shard",
	},
	"relic_frost_b": {
		"texture": "res://assets/art/world/relic_frost_b.png", "radius": 26.0,
		"hp": 190.0, "color": Color(0.65, 0.9, 1.0), "drop": 2, "burst": "shard",
	},
	"relic_mire_a": {
		"texture": "res://assets/art/world/relic_mire_a.png", "radius": 26.0,
		"hp": 230.0, "color": Color(0.52, 0.76, 0.3), "drop": 3, "burst": "acid",
	},
	"relic_mire_b": {
		"texture": "res://assets/art/world/relic_mire_b.png", "radius": 30.0,
		"hp": 260.0, "color": Color(0.64, 0.86, 0.36), "drop": 3, "burst": "acid",
	},
	"relic_ruins_a": {
		"texture": "res://assets/art/world/relic_ruins_a.png", "radius": 30.0,
		"hp": 300.0, "color": Color(0.62, 0.64, 0.66), "drop": 4, "burst": "shock",
	},
	"relic_ruins_b": {
		"texture": "res://assets/art/world/relic_ruins_b.png", "radius": 26.0,
		"hp": 240.0, "color": Color(0.76, 0.66, 0.4), "drop": 3, "burst": "shock",
	},
	"relic_citadel_a": {
		"texture": "res://assets/art/world/relic_citadel_a.png", "radius": 30.0,
		"hp": 330.0, "color": Color(0.62, 0.5, 0.86), "drop": 4, "burst": "shard",
	},
	"relic_citadel_b": {
		"texture": "res://assets/art/world/relic_citadel_b.png", "radius": 26.0,
		"hp": 270.0, "color": Color(0.72, 0.58, 0.96), "drop": 3, "burst": "shard",
	},
	"relic_trench_a": {
		"texture": "res://assets/art/world/relic_trench_a.png", "radius": 32.0,
		"hp": 360.0, "color": Color(0.4, 0.28, 0.58), "drop": 4, "burst": "acid",
	},
	"relic_trench_b": {
		"texture": "res://assets/art/world/relic_trench_b.png", "radius": 28.0,
		"hp": 300.0, "color": Color(0.56, 0.34, 0.72), "drop": 3, "burst": "acid",
	},
	"relic_sunspot_a": {
		"texture": "res://assets/art/world/relic_sunspot_a.png", "radius": 30.0,
		"hp": 390.0, "color": Color(0.96, 0.42, 0.14), "drop": 4, "burst": "shard",
	},
	"relic_sunspot_b": {
		"texture": "res://assets/art/world/relic_sunspot_b.png", "radius": 26.0,
		"hp": 320.0, "color": Color(1.0, 0.6, 0.2), "drop": 3, "burst": "shard",
	},
	"relic_maze_a": {
		"texture": "res://assets/art/world/relic_maze_a.png", "radius": 30.0,
		"hp": 420.0, "color": Color(0.5, 0.38, 0.78), "drop": 4, "burst": "shard",
	},
	"relic_maze_b": {
		"texture": "res://assets/art/world/relic_maze_b.png", "radius": 26.0,
		"hp": 350.0, "color": Color(0.64, 0.48, 0.9), "drop": 3, "burst": "shard",
	},
	"relic_orbit_a": {
		"texture": "res://assets/art/world/relic_orbit_a.png", "radius": 32.0,
		"hp": 460.0, "color": Color(0.38, 0.7, 0.76), "drop": 4, "burst": "shock",
	},
	"relic_orbit_b": {
		"texture": "res://assets/art/world/relic_orbit_b.png", "radius": 28.0,
		"hp": 380.0, "color": Color(0.5, 0.86, 0.88), "drop": 3, "burst": "shock",
	},
	"relic_dawn_a": {
		"texture": "res://assets/art/world/relic_dawn_a.png", "radius": 34.0,
		"hp": 520.0, "color": Color(0.92, 0.72, 0.34), "drop": 5, "burst": "shard",
	},
	"relic_dawn_b": {
		"texture": "res://assets/art/world/relic_dawn_b.png", "radius": 30.0,
		"hp": 430.0, "color": Color(1.0, 0.84, 0.48), "drop": 4, "burst": "shard",
	},
	"relic_mirror_a": {
		"texture": "res://assets/art/world/relic_mirror_a.png", "radius": 32.0,
		"hp": 580.0, "color": Color(0.62, 0.9, 0.98), "drop": 5, "burst": "shard",
	},
	"relic_mirror_b": {
		"texture": "res://assets/art/world/relic_mirror_b.png", "radius": 28.0,
		"hp": 470.0, "color": Color(0.76, 0.96, 1.0), "drop": 4, "burst": "shock",
	},
	"relic_chrono_a": {
		"texture": "res://assets/art/world/relic_chrono_a.png", "radius": 30.0,
		"hp": 620.0, "color": Color(0.86, 0.68, 0.38), "drop": 5, "burst": "shock",
	},
	"relic_chrono_b": {
		"texture": "res://assets/art/world/relic_chrono_b.png", "radius": 32.0,
		"hp": 560.0, "color": Color(0.98, 0.82, 0.48), "drop": 4, "burst": "shard",
	},
	"relic_grave_a": {
		"texture": "res://assets/art/world/relic_grave_a.png", "radius": 34.0,
		"hp": 680.0, "color": Color(0.58, 0.46, 0.78), "drop": 5, "burst": "acid",
	},
	"relic_grave_b": {
		"texture": "res://assets/art/world/relic_grave_b.png", "radius": 30.0,
		"hp": 610.0, "color": Color(0.72, 0.58, 0.9), "drop": 4, "burst": "acid",
	},
	"relic_heart_a": {
		"texture": "res://assets/art/world/relic_heart_a.png", "radius": 32.0,
		"hp": 740.0, "color": Color(0.88, 0.56, 0.64), "drop": 6, "burst": "shard",
	},
	"relic_heart_b": {
		"texture": "res://assets/art/world/relic_heart_b.png", "radius": 28.0,
		"hp": 650.0, "color": Color(1.0, 0.72, 0.78), "drop": 5, "burst": "shock",
	},
	"relic_genesis_a": {
		"texture": "res://assets/art/world/relic_genesis_a.png", "radius": 36.0,
		"hp": 820.0, "color": Color(0.94, 0.78, 0.42), "drop": 6, "burst": "shard",
	},
	"relic_genesis_b": {
		"texture": "res://assets/art/world/relic_genesis_b.png", "radius": 32.0,
		"hp": 720.0, "color": Color(1.0, 0.9, 0.6), "drop": 5, "burst": "shard",
	},
}

## Weapon evolutions: base weapon at level 6 + its partner passive at level 3.
const EVOLUTIONS := {
	"moon_shot": {
		"id": "moon_barrage",
		"name": "월광 포격",
		"tag": "MOON BARRAGE",
		"passive": "core",
		"passive_level": 3,
		"desc": "달빛 3발을 폭격합니다. 사거리 안에 보스나 중간 보스가 있으면 2발을 우선 배정합니다.",
		"icon": "res://assets/art/ui/icon_evo_barrage.png",
		"color": Color(1.0, 0.86, 0.42),
		"scene": "res://scripts/weapons/moon_barrage_weapon.gd",
	},
	"satellite": {
		"id": "orbit_constellation",
		"name": "궤도 위성군",
		"tag": "ORBITAL CONSTELLATION",
		"passive": "coolant",
		"passive_level": 3,
		"desc": "위성 6기가 궤도를 채우고, 주기적으로 적들을 감전시킵니다.",
		"icon": "res://assets/art/ui/icon_evo_orbit.png",
		"color": Color(0.55, 1.0, 0.8),
		"scene": "res://scripts/weapons/orbit_constellation_weapon.gd",
	},
	"pulse": {
		"id": "gravity_collapse",
		"name": "중력 붕괴",
		"tag": "GRAVITY COLLAPSE",
		"passive": "armor",
		"passive_level": 3,
		"desc": "중력장으로 적을 끌어당긴 뒤 거대한 폭발을 일으킵니다.",
		"icon": "res://assets/art/ui/icon_evo_gravity.png",
		"color": Color(0.78, 0.48, 1.0),
		"scene": "res://scripts/weapons/gravity_collapse_weapon.gd",
	},
	"laser": {
		"id": "nebula_slash",
		"name": "성운 절단",
		"tag": "NEBULA SLASH",
		"passive": "star",
		"passive_level": 3,
		"desc": "세 갈래 성운 빔이 화면을 가로지르며 모든 적을 관통합니다.",
		"icon": "res://assets/art/ui/icon_evo_nebula.png",
		"color": Color(0.62, 0.95, 0.95),
		"scene": "res://scripts/weapons/nebula_slash_weapon.gd",
	},
	"meteor": {
		"id": "galaxy_meteor",
		"name": "은하 유성우",
		"tag": "GALAXY METEOR",
		"passive": "magnet",
		"passive_level": 3,
		"desc": "유성 5발로 적을 끌어당겨 폭발과 잔불 피해를 줍니다. 보스나 중간 보스에 2발을 먼저 배정하고 다른 무리를 노린 뒤 남은 유성도 보스에 집중합니다.",
		"icon": "res://assets/art/ui/icon_evo_galaxy.png",
		"color": Color(0.86, 0.58, 1.0),
		"scene": "res://scripts/weapons/galaxy_meteor_weapon.gd",
	},
	"chain": {
		"id": "life_circuit",
		"name": "생명 회로",
		"tag": "LIFE CIRCUIT",
		"passive": "nano",
		"passive_level": 3,
		"desc": "추가 줄기는 보스를 우선합니다. 적중할 때마다 체력을 회복하며 모든 줄기가 회복 상한을 공유합니다.",
		"icon": "res://assets/art/ui/icon_evo_life.png",
		"color": Color(0.55, 1.0, 0.72),
		"scene": "res://scripts/weapons/life_circuit_weapon.gd",
	},
	"singularity": {
		"id": "singularity_dash",
		"name": "특이점 질주",
		"tag": "SINGULARITY DASH",
		"passive": "boots",
		"passive_level": 3,
		"desc": "특이점이 적을 향해 질주하며 끌어당기고, 도달하면 거대하게 붕괴합니다.",
		"icon": "res://assets/art/ui/icon_evo_dash.png",
		"color": Color(0.74, 0.44, 1.0),
		"scene": "res://scripts/weapons/singularity_dash_weapon.gd",
	},
	"blades": {
		"id": "moonlight_tempest",
		"name": "월광 회오리",
		"tag": "MOONLIGHT TEMPEST",
		"passive": "heart",
		"passive_level": 3,
		"desc": "일곱 칼날이 넓게 회전합니다. 참격파가 적을 맞히면 적 수와 관계없이 한 번 회복합니다.",
		"icon": "res://assets/art/ui/icon_evo_tempest.png",
		"color": Color(1.0, 0.86, 0.48),
		"scene": "res://scripts/weapons/moonlight_tempest_weapon.gd",
	},
}


static func evolution_for(base_id: String) -> Dictionary:
	return EVOLUTIONS.get(base_id, {})


const STAGES := {
	"forest": {
		"num": 1,
		"name": "제1전선",
		"short": "달빛 숲",
		"theme": "forest",
		"subtitle": "외계 함대 침공",
		"desc": "달빛 숲. 첫 번째 함대를 막아라.",
		"duration": 240.0,
		"boss_time": 170.0,
		"boss": "boss_scout",
		"enemies": ["blob", "drone", "jelly", "grey", "mech", "moth", "thorn"],
		"enemy_icons": ["moth", "blob", "thorn"],
		"minibosses": [[70.0, "elder_treant"], [135.0, "moon_stalker"]],
		"hp_scale": 1.0,
		"music_pitch": 1.0,
		"tint": Color(0.86, 0.94, 1.06),
		"accent": Color(0.55, 0.886, 0.729),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(4, 4, 366, 196),
		"goal": "새벽까지",
		"warnings": [[55.0, "외계 증원 부대 접근"], [120.0, "회색 침략자 상륙"]],
	},
	"hive": {
		"num": 2,
		"name": "제2전선",
		"short": "군체 분화구",
		"theme": "hive",
		"subtitle": "포자가 바람에 흩날린다",
		"desc": "군체 분화구. 여왕을 깨우지 마라.",
		"duration": 240.0,
		"boss_time": 170.0,
		"boss": "boss_queen",
		"enemies": ["spitter", "bomber", "burrower", "brute", "blob", "larva", "sporeling"],
		"enemy_icons": ["larva", "sporeling", "spitter"],
		"minibosses": [[70.0, "spore_mother"], [135.0, "hive_tyrant"]],
		"hp_scale": 1.16,
		"music_pitch": 0.9,
		"tint": Color(0.97, 0.84, 1.06),
		"accent": Color(0.78, 0.5, 0.92),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(377, 4, 366, 196),
		"goal": "군체 붕괴까지",
		"warnings": [[50.0, "포자 폭풍이 몰아친다"], [118.0, "군체가 깨어난다"]],
	},
	"ship": {
		"num": 3,
		"name": "제3전선",
		"short": "모선 심장부",
		"theme": "ship",
		"subtitle": "달을 삼킨 자의 배",
		"desc": "모선 심장부. 격벽을 돌파하라.",
		"duration": 240.0,
		"boss_time": 170.0,
		"boss": "boss_final",
		"enemies": ["sentinel", "phase", "splitter", "mech", "drone", "crawler", "nullifier"],
		"enemy_icons": ["crawler", "nullifier", "phase"],
		"minibosses": [[70.0, "bulwark"], [135.0, "void_reaver"]],
		"hp_scale": 1.32,
		"music_pitch": 1.08,
		"tint": Color(0.84, 0.97, 1.04),
		"accent": Color(0.42, 0.9, 0.86),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(751, 4, 366, 196),
		"goal": "탈출까지",
		"warnings": [[50.0, "격벽이 닫힌다"], [118.0, "경비 병력이 깨어난다"]],
	},
	"crater": {
		"num": 4,
		"name": "제4전선",
		"short": "잿빛 균열",
		"theme": "crater",
		"subtitle": "재와 용암이 흐른다",
		"desc": "잿빛 균열. 재의 레비아탄을 막아라.",
		"duration": 240.0,
		"boss_time": 170.0,
		"boss": "boss_leviathan",
		"enemies": ["magma", "cinder", "spitter", "brute", "bomber", "sporeling"],
		"enemy_icons": ["magma", "cinder", "brute"],
		"minibosses": [[70.0, "magma_titan"], [135.0, "ash_witch"]],
		"hp_scale": 1.55,
		"damage_scale": 1.20,
		"spawn_scale": 0.94,
		"music_pitch": 0.82,
		"tint": Color(1.12, 0.78, 0.70),
		"accent": Color(1.0, 0.46, 0.24),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(1124, 4, 366, 196),
		"goal": "균열 봉쇄까지",
		"warnings": [[50.0, "용암이 솟구친다"], [118.0, "재의 군단이 깨어난다"]],
	},
	"void": {
		"num": 5,
		"name": "제5전선",
		"short": "달의 뒷면",
		"theme": "void",
		"subtitle": "빛이 닿지 않는 곳",
		"desc": "달의 뒷면. 월식의 군주를 쓰러뜨려라.",
		"duration": 240.0,
		"boss_time": 170.0,
		"boss": "boss_eclipse",
		"enemies": ["riftling", "void_moth", "phase", "nullifier", "sentinel", "splitter"],
		"enemy_icons": ["riftling", "void_moth", "phase"],
		"minibosses": [[70.0, "rift_hunter"], [135.0, "star_eater"]],
		"hp_scale": 1.90,
		"damage_scale": 1.45,
		"spawn_scale": 0.84,
		"music_pitch": 1.18,
		"tint": Color(0.78, 0.72, 1.12),
		"accent": Color(0.62, 0.42, 1.0),
		"thumb": "res://assets/art/ui/cosmos.png",
		"thumb_region": Rect2(3, 3, 965, 532),
		"goal": "월식 종결까지",
		"warnings": [[50.0, "달빛이 꺼진다"], [118.0, "공허가 열린다"]],
	},
	"dunes": {
		"num": 6, "name": "제6전선", "short": "붉은 사막", "theme": "crater",
		"subtitle": "모래 아래에서 발톱이 움직인다", "desc": "붉은 사막. 사막의 스콜피온을 처치하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_dune",
		"enemies": ["dune_stalker", "sand_spitter"],
		"enemy_icons": ["dune_stalker", "sand_spitter"],
		"minibosses": [[105.0, "dune_queen"]],
		"hp_scale": 2.05, "damage_scale": 1.50, "spawn_scale": 0.82, "music_pitch": 0.78,
		"tint": Color(1.16, 0.72, 0.58), "accent": Color(1.0, 0.38, 0.18),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(4, 208, 366, 196),
		"ground": "res://assets/art/world/ground_dunes.png",
		"goal": "사막 봉쇄까지",
		"warnings": [[50.0, "모래 폭풍이 몰아친다"], [118.0, "발톱 군단이 솟아난다"]],
	},
	"frost": {
		"num": 7, "name": "제7전선", "short": "얼어붙은 호수", "theme": "void",
		"subtitle": "얼음 아래에서 빛이 숨 쉰다", "desc": "얼어붙은 호수. 서리 거인을 쓰러뜨려라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_frost",
		"enemies": ["frost_wisp", "ice_crab"],
		"enemy_icons": ["frost_wisp", "ice_crab"],
		"minibosses": [[105.0, "frost_colossus"]],
		"hp_scale": 2.22, "damage_scale": 1.56, "spawn_scale": 0.80, "music_pitch": 1.22,
		"tint": Color(0.72, 0.86, 1.18), "accent": Color(0.45, 0.82, 1.0),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(377, 208, 366, 196),
		"ground": "res://assets/art/world/ground_frost.png",
		"goal": "호수 동결까지",
		"warnings": [[50.0, "호수가 얼어붙는다"], [118.0, "서리 거인이 깨어난다"]],
	},
	"mire": {
		"num": 8, "name": "제8전선", "short": "독성 수렁", "theme": "hive",
		"subtitle": "숨 쉬는 것도 독이 된다", "desc": "독성 수렁. 독니 여왕을 처치하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_mire",
		"enemies": ["mire_lurker", "toxic_moth"],
		"enemy_icons": ["mire_lurker", "toxic_moth"],
		"minibosses": [[105.0, "mire_mother"]],
		"hp_scale": 2.42, "damage_scale": 1.62, "spawn_scale": 0.78, "music_pitch": 0.86,
		"tint": Color(0.92, 1.12, 0.62), "accent": Color(0.58, 0.94, 0.38),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(751, 208, 366, 196),
		"ground": "res://assets/art/world/ground_mire.png",
		"goal": "독원 정화까지",
		"warnings": [[50.0, "독안개가 번진다"], [118.0, "둥지가 부풀어 오른다"]],
	},
	"ruins": {
		"num": 9, "name": "제9전선", "short": "강철 폐허", "theme": "ship",
		"subtitle": "무너진 기계가 다시 걷는다", "desc": "강철 폐허. 폐허의 강철신을 파괴하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_ruins",
		"enemies": ["rust_hound", "cog_sentry"],
		"enemy_icons": ["rust_hound", "cog_sentry"],
		"minibosses": [[105.0, "iron_executor"]],
		"hp_scale": 2.64, "damage_scale": 1.69, "spawn_scale": 0.76, "music_pitch": 1.04,
		"tint": Color(0.72, 0.88, 0.98), "accent": Color(0.52, 0.78, 0.9),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(1124, 208, 366, 196),
		"ground": "res://assets/art/world/ground_ruins.png",
		"goal": "폐허 정리까지",
		"warnings": [[50.0, "기계 군단이 기동한다"], [118.0, "집행자가 내려온다"]],
	},
	"citadel": {
		"num": 10, "name": "제10전선", "short": "달빛 성채", "theme": "void",
		"subtitle": "달의 성벽이 하늘을 가른다", "desc": "달빛 성채. 달빛 성채의 군주를 넘어라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_citadel",
		"enemies": ["moon_knight", "astral_seer"],
		"enemy_icons": ["moon_knight", "astral_seer"],
		"minibosses": [[105.0, "citadel_guardian"]],
		"hp_scale": 2.88, "damage_scale": 1.76, "spawn_scale": 0.74, "music_pitch": 1.16,
		"tint": Color(0.84, 0.70, 1.16), "accent": Color(0.72, 0.48, 1.0),
		"thumb": "res://assets/art/ui/cosmos.png",
		"thumb_region": Rect2(3, 543, 965, 532),
		"ground": "res://assets/art/world/ground_citadel.png",
		"goal": "성채 함락까지",
		"warnings": [[50.0, "성벽이 닫힌다"], [118.0, "수호자가 왕좌에서 내려온다"]],
	},
	"trench": {
		"num": 11, "name": "제11전선", "short": "심연 해구", "theme": "hive",
		"subtitle": "아래로 갈수록 빛이 죽는다", "desc": "심연 해구. 심연 포식자를 사냥하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_trench",
		"enemies": ["abyss_jaw", "deep_larva"],
		"enemy_icons": ["abyss_jaw", "deep_larva"],
		"minibosses": [[105.0, "trench_devourer"]],
		"hp_scale": 3.14, "damage_scale": 1.84, "spawn_scale": 0.72, "music_pitch": 0.74,
		"tint": Color(0.66, 0.50, 0.88), "accent": Color(0.56, 0.32, 0.92),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(4, 412, 366, 196),
		"ground": "res://assets/art/world/ground_trench.png",
		"goal": "해구 봉인까지",
		"warnings": [[50.0, "해구가 갈라진다"], [118.0, "심연 포식자가 솟아오른다"]],
	},
	"sunspot": {
		"num": 12, "name": "제12전선", "short": "태양 흑점", "theme": "crater",
		"subtitle": "타오르는 흑점이 궤도를 삼킨다", "desc": "태양 흑점. 흑점의 군주를 격추하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_solar",
		"enemies": ["solar_flare", "magma_wing"],
		"enemy_icons": ["solar_flare", "magma_wing"],
		"minibosses": [[105.0, "solar_tyrant"]],
		"hp_scale": 3.42, "damage_scale": 1.92, "spawn_scale": 0.70, "music_pitch": 0.88,
		"tint": Color(1.20, 0.66, 0.40), "accent": Color(1.0, 0.56, 0.16),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(377, 412, 366, 196),
		"ground": "res://assets/art/world/ground_sunspot.png",
		"goal": "흑점 소멸까지",
		"warnings": [[50.0, "태양풍이 몰아친다"], [118.0, "흑점의 군주가 강림한다"]],
	},
	"maze": {
		"num": 13, "name": "제13전선", "short": "성운 미궁", "theme": "void",
		"subtitle": "별빛이 길을 속이고 다시 접힌다", "desc": "성운 미궁. 미궁의 현자를 찾아내라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_maze",
		"enemies": ["maze_weaver", "prism_eye"],
		"enemy_icons": ["maze_weaver", "prism_eye"],
		"minibosses": [[105.0, "maze_oracle"]],
		"hp_scale": 3.72, "damage_scale": 2.00, "spawn_scale": 0.68, "music_pitch": 1.24,
		"tint": Color(0.68, 0.62, 1.20), "accent": Color(0.56, 0.42, 1.0),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(751, 412, 366, 196),
		"ground": "res://assets/art/world/ground_maze.png",
		"goal": "미궁 탈출까지",
		"warnings": [[50.0, "별길이 접힌다"], [118.0, "현자가 모습을 드러낸다"]],
	},
	"orbit": {
		"num": 14, "name": "제14전선", "short": "종말 궤도", "theme": "ship",
		"subtitle": "마지막 궤도가 불타고 있다", "desc": "종말 궤도. 종말의 궤도신을 막아라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_orbit",
		"enemies": ["orbit_drone", "void_cutter"],
		"enemy_icons": ["orbit_drone", "void_cutter"],
		"minibosses": [[105.0, "orbit_breaker"]],
		"hp_scale": 4.04, "damage_scale": 2.08, "spawn_scale": 0.66, "music_pitch": 1.12,
		"tint": Color(0.76, 0.92, 1.10), "accent": Color(0.42, 0.94, 0.94),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(1124, 412, 366, 196),
		"ground": "res://assets/art/world/ground_orbit.png",
		"goal": "궤도 사수까지",
		"warnings": [[50.0, "궤도가 무너진다"], [118.0, "파괴자가 전면에 선다"]],
	},
	"dawn": {
		"num": 15, "name": "제15전선", "short": "새벽의 문", "theme": "void",
		"subtitle": "모든 밤이 끝나는 문 앞", "desc": "새벽의 문. 새벽을 삼킨 자와 최후의 결전.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_dawn",
		"enemies": ["dawn_herald", "light_eater"],
		"enemy_icons": ["dawn_herald", "light_eater"],
		"minibosses": [[105.0, "dawn_seraph"]],
		"hp_scale": 4.40, "damage_scale": 2.18, "spawn_scale": 0.64, "music_pitch": 1.30,
		"tint": Color(1.10, 0.86, 0.54), "accent": Color(1.0, 0.78, 0.34),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(900, 821, 290, 225),
		"ground": "res://assets/art/world/ground_dawn.png",
		"goal": "새벽을 맞이하라",
		"warnings": [[50.0, "새벽의 문이 열린다"], [118.0, "모든 밤이 한곳으로 모인다"]],
	},
	"mirror": {
		"num": 16, "name": "제16전선", "short": "거울 성운", "theme": "maze",
		"subtitle": "빛이 두 갈래로 갈라진다", "desc": "거울 성운. 거울의 거신을 깨워라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_mirror",
		"enemies": ["mirror_wisp", "glass_hound"],
		"enemy_icons": ["mirror_wisp", "glass_hound"],
		"minibosses": [[105.0, "mirror_warden"]],
		"hp_scale": 4.70, "damage_scale": 1.50, "spawn_scale": 0.66, "music_pitch": 1.34,
		"tint": Color(0.74, 1.02, 1.16), "accent": Color(0.46, 0.88, 1.0),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(4, 616, 366, 196),
		"ground": "res://assets/art/world/ground_mirror.png",
		"goal": "거울계 봉인까지",
		"warnings": [[50.0, "거울이 갈라진다"], [118.0, "비친 존재가 걸어 나온다"]],
	},
	"chrono": {
		"num": 17, "name": "제17전선", "short": "시간의 회랑", "theme": "ruins",
		"subtitle": "멈춘 밤이 다시 반복된다", "desc": "시간의 회랑. 시계태엽 예언자를 멈춰라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_chrono",
		"enemies": ["chrono_moth", "time_warden"],
		"enemy_icons": ["chrono_moth", "time_warden"],
		"minibosses": [[105.0, "chrono_devourer"]],
		"hp_scale": 5.00, "damage_scale": 1.52, "spawn_scale": 0.66, "music_pitch": 1.03,
		"tint": Color(1.10, 0.94, 0.62), "accent": Color(0.96, 0.72, 0.32),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(377, 616, 366, 196),
		"ground": "res://assets/art/world/ground_chrono.png",
		"goal": "시간선 복원까지",
		"warnings": [[50.0, "시간이 거꾸로 흐른다"], [118.0, "예언자가 종을 울린다"]],
	},
	"grave": {
		"num": 18, "name": "제18전선", "short": "별의 무덤", "theme": "void",
		"subtitle": "꺼진 별들이 잠든 곳", "desc": "별의 무덤. 별의 장례자를 배웅하라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_grave",
		"enemies": ["grave_larva", "star_corpse"],
		"enemy_icons": ["grave_larva", "star_corpse"],
		"minibosses": [[105.0, "grave_collector"]],
		"hp_scale": 5.30, "damage_scale": 1.55, "spawn_scale": 0.66, "music_pitch": 0.86,
		"tint": Color(0.78, 0.72, 1.14), "accent": Color(0.66, 0.52, 0.92),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(751, 616, 366, 196),
		"ground": "res://assets/art/world/ground_grave.png",
		"goal": "별의 안식을까지",
		"warnings": [[50.0, "별들이 하나씩 꺼진다"], [118.0, "장례 행렬이 시작된다"]],
	},
	"heart": {
		"num": 19, "name": "제19전선", "short": "달빛 심장", "theme": "citadel",
		"subtitle": "달의 심장이 마지막으로 뛴다", "desc": "달빛 심장. 달의 심장을 멈춰라.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_heart",
		"enemies": ["moon_priest", "heart_guard"],
		"enemy_icons": ["moon_priest", "heart_guard"],
		"minibosses": [[105.0, "moon_captain"]],
		"hp_scale": 5.60, "damage_scale": 1.60, "spawn_scale": 0.66, "music_pitch": 1.18,
		"tint": Color(1.16, 0.82, 0.86), "accent": Color(0.94, 0.56, 0.64),
		"thumb": "res://assets/art/ui/fronts.png",
		"thumb_region": Rect2(1124, 616, 366, 196),
		"ground": "res://assets/art/world/ground_heart.png",
		"goal": "심장 박동 정지까지",
		"warnings": [[50.0, "달빛이 붉게 맥동한다"], [118.0, "심장이 주인을 부른다"]],
	},
	"genesis": {
		"num": 20, "name": "제20전선", "short": "태초의 새벽", "theme": "dawn",
		"subtitle": "모든 시작이 끝나는 새벽", "desc": "태초의 새벽. 태초의 달과 마지막 결전.",
		"duration": 240.0, "boss_time": 170.0, "boss": "boss_genesis",
		"enemies": ["genesis_seraph", "first_dawn"],
		"enemy_icons": ["genesis_seraph", "first_dawn"],
		"minibosses": [[105.0, "genesis_mother"]],
		"hp_scale": 6.00, "damage_scale": 1.65, "spawn_scale": 0.66, "music_pitch": 1.40,
		"tint": Color(1.16, 1.04, 0.72), "accent": Color(1.0, 0.9, 0.58),
		"thumb": "res://assets/art/ui/cosmos.png",
		"thumb_region": Rect2(3, 1083, 965, 532),
		"ground": "res://assets/art/world/ground_genesis.png",
		"goal": "태초를 넘어서",
		"warnings": [[50.0, "첫 새벽이 열린다"], [118.0, "태초의 달이 내려온다"]],
	},
}

## Each chapter's tenth stage is guarded by an awakened version of its boss.
## `type` selects the extra attack pattern implemented by enemy.gd; the name,
## colour and reward are unique per chapter.
const CHAPTER_BOSSES := {
	"forest": {
		"name": "월광의 군주", "title": "달빛을 삼킨 자",
		"skill": {"name": "월광 참격", "type": "fan", "cooldown": 8.5,
			"damage": 0.55, "count": 9, "color": Color(0.62, 1.0, 0.72)},
		"hp_mult": 2.8, "damage_mult": 1.35, "reward": {"max_hp": 15},
	},
	"hive": {
		"name": "각성한 군체 여왕", "title": "포자의 어머니",
		"skill": {"name": "포자 폭풍", "type": "rain", "cooldown": 9.0,
			"damage": 0.52, "count": 10, "color": Color(0.86, 0.56, 1.0)},
		"hp_mult": 3.0, "damage_mult": 1.38, "reward": {"regen": 0.2},
	},
	"ship": {
		"name": "모선 파괴자", "title": "궤도를 불태우는 함장",
		"skill": {"name": "궤도 포격", "type": "rain", "cooldown": 8.2,
			"damage": 0.58, "count": 12, "color": Color(0.55, 1.0, 0.95)},
		"hp_mult": 3.1, "damage_mult": 1.40, "reward": {"damage_pct": 0.02},
	},
	"crater": {
		"name": "재의 레비아탄", "title": "용암의 심장",
		"skill": {"name": "용암 분출", "type": "nova", "cooldown": 8.0,
			"damage": 0.55, "count": 22, "color": Color(1.0, 0.48, 0.22)},
		"hp_mult": 3.2, "damage_mult": 1.42, "reward": {"armor": 1.0},
	},
	"void": {
		"name": "월식의 군주", "title": "빛이 닿지 않는 왕",
		"skill": {"name": "공허 붕괴", "type": "nova", "cooldown": 7.8,
			"damage": 0.60, "count": 24, "color": Color(0.66, 0.42, 1.0)},
		"hp_mult": 3.3, "damage_mult": 1.45, "reward": {"crit": 0.01},
	},
	"dunes": {
		"name": "사막의 스콜피온", "title": "모래를 움직이는 발톱",
		"skill": {"name": "모래 회오리", "type": "spiral", "cooldown": 8.4,
			"damage": 0.52, "count": 24, "color": Color(1.0, 0.48, 0.24)},
		"hp_mult": 3.4, "damage_mult": 1.46, "reward": {"speed_pct": 0.015},
	},
	"frost": {
		"name": "서리 거인", "title": "호수를 얼리는 거신",
		"skill": {"name": "빙결 파동", "type": "chrono", "cooldown": 8.6,
			"damage": 0.54, "count": 20, "color": Color(0.48, 0.86, 1.0)},
		"hp_mult": 3.5, "damage_mult": 1.48, "reward": {"max_hp": 20},
	},
	"mire": {
		"name": "독니 여왕", "title": "안개 속의 어머니",
		"skill": {"name": "독안개", "type": "summon", "cooldown": 9.2,
			"damage": 0.50, "count": 18, "color": Color(0.62, 1.0, 0.42)},
		"hp_mult": 3.6, "damage_mult": 1.50, "reward": {"pickup": 10.0},
	},
	"ruins": {
		"name": "폐허의 강철신", "title": "무너진 기계의 왕",
		"skill": {"name": "철벽 포격", "type": "fan", "cooldown": 8.0,
			"damage": 0.58, "count": 11, "color": Color(0.62, 0.82, 0.94)},
		"hp_mult": 3.7, "damage_mult": 1.52, "reward": {"cooldown_pct": 0.015},
	},
	"citadel": {
		"name": "달빛 성채의 군주", "title": "성벽을 내려온 왕",
		"skill": {"name": "성채 심판", "type": "beam", "cooldown": 9.0,
			"damage": 0.62, "count": 8, "color": Color(0.78, 0.52, 1.0)},
		"hp_mult": 3.8, "damage_mult": 1.55, "reward": {"damage_pct": 0.03},
	},
	"trench": {
		"name": "심연 포식자", "title": "해구 아래의 입",
		"skill": {"name": "심연 삼킴", "type": "summon", "cooldown": 9.4,
			"damage": 0.56, "count": 20, "color": Color(0.62, 0.36, 1.0)},
		"hp_mult": 3.9, "damage_mult": 1.58, "reward": {"armor": 1.0},
	},
	"sunspot": {
		"name": "흑점의 군주", "title": "태양을 삼킨 흑점",
		"skill": {"name": "흑점 폭발", "type": "nova", "cooldown": 7.6,
			"damage": 0.65, "count": 26, "color": Color(1.0, 0.62, 0.18)},
		"hp_mult": 4.0, "damage_mult": 1.60, "reward": {"crit": 0.01},
	},
	"maze": {
		"name": "미궁의 현자", "title": "길을 접는 자",
		"skill": {"name": "미궁 왜곡", "type": "mirror", "cooldown": 8.8,
			"damage": 0.52, "count": 10, "color": Color(0.66, 0.62, 1.0)},
		"hp_mult": 4.1, "damage_mult": 1.62, "reward": {"speed_pct": 0.015},
	},
	"orbit": {
		"name": "종말의 궤도신", "title": "궤도를 끊는 자",
		"skill": {"name": "궤도 절단", "type": "beam", "cooldown": 8.4,
			"damage": 0.66, "count": 10, "color": Color(0.42, 1.0, 0.94)},
		"hp_mult": 4.2, "damage_mult": 1.65, "reward": {"pickup": 12.0},
	},
	"dawn": {
		"name": "새벽을 삼킨 자", "title": "모든 밤의 끝",
		"skill": {"name": "새벽 심판", "type": "genesis", "cooldown": 8.5,
			"damage": 0.64, "count": 24, "color": Color(1.0, 0.82, 0.38)},
		"hp_mult": 4.3, "damage_mult": 1.68, "reward": {"max_hp": 25},
	},
	"mirror": {
		"name": "거울의 거신", "title": "비친 왕",
		"skill": {"name": "거울 분열", "type": "mirror", "cooldown": 8.2,
			"damage": 0.56, "count": 12, "color": Color(0.48, 0.94, 1.0)},
		"hp_mult": 4.4, "damage_mult": 1.70, "reward": {"regen": 0.25},
	},
	"chrono": {
		"name": "시계태엽 예언자", "title": "멈춘 밤의 예언",
		"skill": {"name": "시간 역행", "type": "chrono", "cooldown": 8.0,
			"damage": 0.62, "count": 24, "color": Color(1.0, 0.78, 0.34)},
		"hp_mult": 4.5, "damage_mult": 1.72, "reward": {"cooldown_pct": 0.02},
	},
	"grave": {
		"name": "별의 장례자", "title": "꺼진 별의 목자",
		"skill": {"name": "별의 장례", "type": "grave", "cooldown": 8.6,
			"damage": 0.60, "count": 12, "color": Color(0.72, 0.56, 1.0)},
		"hp_mult": 4.6, "damage_mult": 1.75, "reward": {"damage_pct": 0.035},
	},
	"heart": {
		"name": "달의 심장", "title": "마지막으로 뛰는 심장",
		"skill": {"name": "심장 정지", "type": "heart", "cooldown": 8.8,
			"damage": 0.68, "count": 18, "color": Color(1.0, 0.56, 0.66)},
		"hp_mult": 4.7, "damage_mult": 1.78, "reward": {"max_hp": 30},
	},
	"genesis": {
		"name": "태초의 어머니", "title": "첫 새벽의 어머니",
		"skill": {"name": "태초의 빛", "type": "genesis", "cooldown": 7.8,
			"damage": 0.72, "count": 28, "color": Color(1.0, 0.92, 0.58)},
		"hp_mult": 4.8, "damage_mult": 1.82, "reward": {"damage_pct": 0.04, "crit": 0.01},
	},
}

const DAILY_MODIFIERS := [
	{"id": "swarm", "name": "떼몰이", "desc": "적 출현 +25%", "spawn": 0.8,
		"color": Color(0.9, 0.72, 0.4)},
	{"id": "armored", "name": "중갑", "desc": "적 체력 +20%", "hp": 1.2,
		"color": Color(0.55, 0.78, 1.0)},
	{"id": "frenzy", "name": "광란", "desc": "적 이동 속도 +15%", "speed": 1.15,
		"color": Color(1.0, 0.5, 0.42)},
	{"id": "glass", "name": "유리 대포", "desc": "적 피해 +20% · 체력 -10%",
		"damage": 1.2, "hp": 0.9, "color": Color(1.0, 0.82, 0.4)},
	{"id": "magnet", "name": "자력 왜곡", "desc": "자력 범위 -30", "pickup": -30.0,
		"color": Color(0.72, 0.62, 1.0)},
	{"id": "elite", "name": "정예 출현", "desc": "정예 확률 최대 +4%p", "elite": 0.04,
		"color": Color(0.62, 1.0, 0.72)},
]

## Weapon elements drive status effects and pair synergies.
const WEAPON_ELEMENTS := {
	"moon_shot": "frost", "moon_barrage": "frost",
	"satellite": "frost", "orbit_constellation": "frost",
	"pulse": "frost", "moonlight_tempest": "frost",
	"laser": "shock", "nebula_slash": "shock",
	"chain": "shock", "life_circuit": "shock",
	"meteor": "fire", "galaxy_meteor": "fire",
	"singularity": "void", "gravity_collapse": "void",
	"singularity_dash": "void", "blades": "void",
}

const ELEMENT_NAMES := {"fire": "화염", "frost": "냉기", "shock": "전격", "void": "공허"}
const SYNERGY_COOLDOWN := 1.6
const STATUS_COLORS := {
	"fire": Color(1.0, 0.48, 0.22),
	"frost": Color(0.52, 0.82, 1.0),
	"shock": Color(1.0, 0.86, 0.3),
	"void": Color(0.72, 0.46, 1.0),
}

## Pairs are checked in either order. Base damage is the hit that triggered them.
const STATUS_SYNERGIES := [
	{"a": "fire", "b": "frost", "name": "열충격", "radius": 92.0, "mult": 1.5,
		"color": Color(1.0, 0.72, 0.35)},
	{"a": "fire", "b": "shock", "name": "과부하", "radius": 105.0, "mult": 1.4,
		"color": Color(1.0, 0.6, 0.2)},
	{"a": "frost", "b": "shock", "name": "감전", "radius": 86.0, "mult": 1.25,
		"color": Color(0.55, 0.9, 1.0)},
	{"a": "fire", "b": "void", "name": "소멸", "radius": 110.0, "mult": 1.8,
		"color": Color(0.95, 0.35, 0.55)},
	{"a": "frost", "b": "void", "name": "균열", "radius": 88.0, "mult": 1.5,
		"color": Color(0.7, 0.62, 1.0)},
	{"a": "shock", "b": "void", "name": "붕괴", "radius": 100.0, "mult": 1.7,
		"color": Color(0.8, 0.52, 1.0)},
]

const DIFFICULTY_ORDER := ["moon", "normal", "dark", "abyss"]
const DIFFICULTIES := {
	"moon": {
		"name": "달빛",
		"tag": "EASY",
		"desc": "적의 체력과 공격력이 낮고, 경험치를 더 얻습니다.",
		"hp": 0.8,
		"damage": 0.7,
		"spawn": 1.2,
		"speed": 0.95,
		"boss": 0.8,
		"xp": 1.25,
		"elite": 0.015,
		"color": Color(0.72, 0.9, 1.0),
	},
	"normal": {
		"name": "표준",
		"tag": "NORMAL",
		"desc": "의도된 기본 난이도. 달베어의 첫 번째 밤.",
		"hp": 1.0,
		"damage": 1.0,
		"spawn": 1.0,
		"speed": 1.0,
		"boss": 1.0,
		"xp": 1.0,
		"elite": 0.028,
		"color": Color(0.55, 0.886, 0.729),
	},
	"dark": {
		"name": "어둠",
		"tag": "HARD",
		"desc": "적이 강해지고 더 자주 몰려옵니다. 정예 출현 증가.",
		"hp": 1.35,
		"damage": 1.25,
		"spawn": 0.85,
		"speed": 1.08,
		"boss": 1.35,
		"xp": 0.95,
		"elite": 0.045,
		"color": Color(1.0, 0.68, 0.32),
	},
	"abyss": {
		"name": "심연",
		"tag": "NIGHTMARE",
		"desc": "한 대도 아프다. 최소한의 실수만 허용되는 밤.",
		"hp": 1.75,
		"damage": 1.55,
		"spawn": 0.7,
		"speed": 1.16,
		"boss": 1.8,
		"xp": 0.85,
		"elite": 0.07,
		"color": Color(0.9, 0.35, 0.55),
	},
}


const CHAPTER_STAGE_COUNT := 10
static var _campaign_cache: Array = []
static var _active_stage: Dictionary = {}


static func chapter_of(id: String) -> String:
	var cut := id.rfind("_")
	if cut > 0:
		var suffix := id.substr(cut + 1)
		if suffix.is_valid_int() and STAGES.has(id.substr(0, cut)):
			return id.substr(0, cut)
	return id if STAGES.has(id) else "forest"


static func stage_number(id: String) -> int:
	var cut := id.rfind("_")
	if cut > 0:
		var suffix := id.substr(cut + 1)
		if suffix.is_valid_int() and STAGES.has(id.substr(0, cut)):
			return clampi(suffix.to_int(), 1, CHAPTER_STAGE_COUNT)
	return CHAPTER_STAGE_COUNT


static func campaign_stage_id(chapter: String, number: int) -> String:
	var safe_chapter := chapter if STAGES.has(chapter) else "forest"
	return "%s_%02d" % [safe_chapter, clampi(number, 1, CHAPTER_STAGE_COUNT)]


static func campaign_order() -> Array:
	if _campaign_cache.is_empty():
		for chapter in STAGE_ORDER:
			for number in range(1, CHAPTER_STAGE_COUNT + 1):
				_campaign_cache.append(campaign_stage_id(String(chapter), number))
	return _campaign_cache


static func campaign_index(id: String) -> int:
	return campaign_order().find(id)


static func is_valid_stage(id: String) -> bool:
	if STAGES.has(id):
		return true
	var chapter := chapter_of(id)
	if not STAGES.has(chapter):
		return false
	var cut := id.rfind("_")
	if cut <= 0:
		return false
	var suffix := id.substr(cut + 1)
	return suffix.is_valid_int() and int(suffix) >= 1 and int(suffix) <= CHAPTER_STAGE_COUNT


static func chapter_enemy_id(stage_id: String) -> String:
	var chapter := chapter_of(stage_id)
	var chapter_index := STAGE_ORDER.find(chapter)
	var number := stage_number(stage_id)
	return "ch%02d_%02d" % [chapter_index + 1, number]


static func chapter_enemy(stage_id: String) -> Dictionary:
	var enemy_id := chapter_enemy_id(stage_id)
	if _chapter_enemy_cache.has(enemy_id):
		return _chapter_enemy_cache[enemy_id]
	var chapter := chapter_of(stage_id)
	var number := stage_number(stage_id)
	var chapter_info: Dictionary = STAGES.get(chapter, STAGES["forest"])
	var roster: Array = chapter_info.get("enemies", ["blob"])
	var base_kind := String(roster[0]) if not roster.is_empty() else "blob"
	var base: Dictionary = ENEMIES.get(base_kind, ENEMIES["blob"])
	var data := {
		"name": "%s %s" % [String(CHAPTER_ENEMY_CONCEPTS.get(chapter, "변이체")), String(STAGE_ENEMY_SUFFIXES[number - 1])],
		"hp": float(base.get("hp", 20.0)) * (0.80 + float(number) * 0.065),
		"speed": float(base.get("speed", 50.0)) * (0.94 + float(number) * 0.012),
		"damage": float(base.get("damage", 5.0)) * (0.84 + float(number) * 0.055),
		"xp": maxi(1, int(round(float(base.get("xp", 1)) * (0.8 + number * 0.12)))),
		"radius": float(base.get("radius", 11.0)) * (0.96 + float(number) * 0.008),
		"texture": "res://assets/art/char/chapter_enemies/%s.png" % enemy_id,
		"height": float(base.get("height", 34.0)) * (0.96 + float(number) * 0.01),
		"color": chapter_info.get("accent", Color(0.8, 0.8, 1.0)),
		"flying": bool(base.get("flying", false)),
		"behavior": String(base.get("behavior", "chase")),
		"chapter": chapter,
		"chapter_stage": number,
		"element": String(chapter_info.get("theme", "forest")),
	}
	_chapter_enemy_cache[enemy_id] = data
	return data


static func stage_from_chapter_enemy_id(id: String) -> String:
	var parts := id.split("_")
	if parts.size() != 2 or not parts[0].begins_with("ch"):
		return ""
	var chapter_number := int(parts[0].substr(2))
	var stage_number := int(parts[1])
	if chapter_number < 1 or chapter_number > STAGE_ORDER.size():
		return ""
	if stage_number < 1 or stage_number > CHAPTER_STAGE_COUNT:
		return ""
	return campaign_stage_id(String(STAGE_ORDER[chapter_number - 1]), stage_number)


const INVADERS := ["blob", "drone", "grey", "jelly", "mech", "spitter",
	"bomber", "burrower", "brute", "sentinel", "phase", "splitter"]
static var _invader_textures := {}


static func enemy_filter(texture: Texture2D) -> CanvasItem.TextureFilter:
	# 고해상도 침략자 시트만 축소 단계를 사용하고 소형 픽셀 원화는 그대로 표시한다.
	return CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS if texture is AtlasTexture else CanvasItem.TEXTURE_FILTER_NEAREST


static func enemy_texture(id: String) -> Texture2D:
	# 전장 카드와 실제 전투가 같은 시트의 같은 칸을 사용한다.
	var cell := INVADERS.find(id)
	if cell < 0:
		return load(String(enemy_data(id)["texture"]))
	if not _invader_textures.has(id):
		var atlas := AtlasTexture.new()
		atlas.atlas = preload("res://assets/art/char/invaders.png")
		var size := atlas.atlas.get_size() / Vector2(4, 3)
		atlas.region = Rect2(Vector2(cell % 4, floori(cell / 4.0)) * size, size)
		atlas.filter_clip = true
		_invader_textures[id] = atlas
	return _invader_textures[id]


static func enemy_data(id: String) -> Dictionary:
	if ENEMIES.has(id):
		return ENEMIES[id]
	var stage_id := stage_from_chapter_enemy_id(id)
	if stage_id != "":
		return chapter_enemy(stage_id)
	return ENEMIES["blob"]


static func enemy_exists(id: String) -> bool:
	return ENEMIES.has(id) or stage_from_chapter_enemy_id(id) != ""



static func boss_advice(kind: String) -> String:
	match kind:
		"scout":
			return "원형 탄막의 틈 표시를 따라 이동하세요. 폭주 뒤에는 탄이 늘어납니다."
		"charger":
			return "돌진 경로와 직각으로 피하거나 엄폐물 뒤로 이동하세요."
		"caster":
			return "원형 탄막의 틈을 통과한 뒤 순간이동 지점을 피하세요."
		"captain":
			return "순간이동 뒤 거리를 벌리고 충격파 원을 벗어나세요."
		"queen":
			return "산성탄 사이로 움직이며 발밑의 강타를 피하세요."
		"ship":
			return "광선 조준선을 벗어나고 나선탄 사이의 틈을 따라가세요."
		"fan":
			return "조준이 끝나면 부채꼴 바깥으로 대시하세요."
		"mirror":
			return "양쪽 탄막이 겹치는 중앙에서 벗어나세요."
		"rain", "grave":
			return "머리 위 낙하 경로를 보고 옆으로 피하세요."
		"spiral", "genesis":
			return "탄막 갈래 사이의 넓은 틈으로 이동하세요."
		"chrono":
			return "빠른 탄 뒤에 느린 탄이 오니 복귀를 늦추세요."
		"beam":
			return "조준선에서 벗어난 뒤 원형 탄막을 피하세요."
		"slam":
			return "발밑의 충격 지점에서 바로 벗어나세요."
		"heart":
			return "박동 경고가 뜨면 보스와 거리를 벌리세요."
		"summon":
			return "탄막을 피한 뒤 + 안에 서면 소환을 막을 수 있어요."
		_:
			return "보스와 거리를 벌려 탄환 사이로 빠져나가세요."


static func chapter_boss_data(chapter: String) -> Dictionary:
	return CHAPTER_BOSSES.get(chapter, {})


static func chapter_boss_for_stage(id: String) -> Dictionary:
	if stage_number(id) != CHAPTER_STAGE_COUNT:
		return {}
	return chapter_boss_data(chapter_of(id))


static func chapter_boss_name(id: String) -> String:
	var data := chapter_boss_for_stage(id)
	return String(data.get("name", "")) if not data.is_empty() else ""


static func reward_text(reward: Dictionary) -> String:
	var parts: Array = []
	for key in reward:
		match String(key):
			"max_hp":
				parts.append("최대 체력 +%d" % int(reward[key]))
			"damage_pct":
				parts.append("피해 +%s%%" % String.num(float(reward[key]) * 100.0, 2))
			"armor":
				parts.append("방어 +%d" % int(reward[key]))
			"cooldown_pct":
				parts.append("공격 대기 -%s%%" % String.num(float(reward[key]) * 100.0, 2))
			"crit":
				parts.append("치명타 +%s%%" % String.num(float(reward[key]) * 100.0, 2))
			"speed_pct":
				parts.append("이동 속도 +%s%%" % String.num(float(reward[key]) * 100.0, 2))
			"pickup":
				parts.append("자력 +%d" % int(reward[key]))
			"regen":
				parts.append("재생 +%.2f/s" % float(reward[key]))
			"xp_pct":
				parts.append("경험치 +%s%%" % String.num(float(reward[key]) * 100.0, 2))
	return " · ".join(parts)


static func stage(id: String) -> Dictionary:
	var chapter := chapter_of(id)
	var number := stage_number(id)
	var source: Dictionary = STAGES.get(chapter, STAGES["forest"])
	var out := source.duplicate(true)
	var step := float(number - 1)
	out["id"] = id
	out["chapter"] = chapter
	out["chapter_stage"] = number
	out["stage_label"] = "%d-%d" % [int(source.get("num", 1)), number]
	out["name"] = "%s %s" % [String(source.get("name", "전선")), out["stage_label"]]
	out["short"] = String(source.get("short", "전선"))
	# 후반에는 적 기본 능력치도 높아지므로 전장 번호에 따른 추가 배율을 완화한다.
	var late := smoothstep(5.0, 20.0, float(source["num"]))
	var hp_growth := 1.0 + step * lerpf(0.06, 0.035, late)
	var damage_growth := 1.0 + step * lerpf(0.025, 0.015, late)
	out["hp_scale"] = float(source.get("hp_scale", 1.0)) * hp_growth
	out["damage_scale"] = float(source.get("damage_scale", 1.0)) * damage_growth
	out["spawn_scale"] = float(source.get("spawn_scale", 1.0)) * (1.0 - step * 0.006)
	# 중간 보스는 챕터마다 기본 능력치가 다르므로 같은 챕터 안의 성장분만 더한다.
	var mini: Dictionary = ENEMIES[source["minibosses"][0][1]]
	out["mini_hp_mult"] = hp_growth
	out["mini_damage_mult"] = damage_growth
	out["mini_hp"] = float(mini.hp) * hp_growth
	out["mini_damage"] = float(mini.damage) * damage_growth
	out["is_chapter_boss"] = number == CHAPTER_STAGE_COUNT
	if number == CHAPTER_STAGE_COUNT:
		var chapter_boss := chapter_boss_for_stage(id)
		out["chapter_boss_name"] = String(chapter_boss.get("name", ""))
		out["chapter_boss_skill"] = String((chapter_boss.get("skill", {}) as Dictionary).get("name", ""))
		out["boss"] = String(source.get("boss", "boss_scout"))
	return out


static func stage_view(id: String) -> Dictionary:
	# 전투에서 공유하는 한 전선만 보관하고 시간표의 각 항목까지 변경을 막는다.
	if _active_stage.is_empty() or _active_stage["id"] != id:
		_active_stage = stage(id)
		for value in _active_stage.values():
			if value is Array:
				for item in value:
					if item is Array:
						item.make_read_only()
				value.make_read_only()
		_active_stage.make_read_only()
	return _active_stage


static func difficulty(id: String) -> Dictionary:
	return DIFFICULTIES.get(id, DIFFICULTIES["normal"])


static func stage_duration(id: String) -> float:
	return float(stage_view(id)["duration"])


static func stage_boss_time(id: String) -> float:
	return float(stage_view(id)["boss_time"])


static func next_stage_id(id: String) -> String:
	var order := campaign_order()
	var idx := order.find(id)
	if idx < 0 and STAGES.has(id):
		idx = order.find(campaign_stage_id(id, CHAPTER_STAGE_COUNT))
	if idx >= 0 and idx + 1 < order.size():
		return String(order[idx + 1])
	return ""


# 전장 정보에 표시하는 한 번의 적중과 실제 공격이 같은 배율을 사용한다.
const BOSS_ENRAGE_RATIO := 0.4
const CHARGE_DAMAGE := 1.6
const BLAST_DAMAGE := 1.35
const ACID_DAMAGE := 0.7
const VOLLEY_DAMAGE := 0.55
const BEAM_DAMAGE := 1.1
const BOSS_BEAM_DAMAGE := 0.9
const SLAM_DAMAGE := 1.25
const HEART_PULSE_DAMAGE := 0.85
const RAIN_DAMAGE := 0.5
const FAN_DAMAGE := 0.45
const WAVE_DAMAGE := 0.42


static func chapter_skill_cooldown(skill: Dictionary, enraged: bool) -> float:
	return float(skill.get("cooldown", 8.5)) * (0.68 if enraged else 1.0)


static func chapter_orb_scale(skill: Dictionary) -> float:
	var scale := float(skill.get("damage", 0.55))
	match skill.get("type", "nova"):
		"beam": return scale * 0.65
		"summon": return scale * 0.7
	return scale


static func representative_hit(enemy: Dictionary, skill: Dictionary = {}) -> Dictionary:
	if not skill.is_empty():
		var title := String(skill["name"])
		# 광선과 지면 공격은 기본 판정을 사용하고 탄막만 기술별 배율을 적용한다.
		match skill["type"]:
			"beam": return {"name": title + " 광선", "scale": BOSS_BEAM_DAMAGE, "orb_scale": chapter_orb_scale(skill)}
			"slam": return {"name": title, "scale": SLAM_DAMAGE}
			"heart": return {"name": title, "scale": HEART_PULSE_DAMAGE}
		return {"name": title + " 탄환", "scale": chapter_orb_scale(skill)}
	if enemy.get("boss", false):
		match enemy.get("style", ""):
			"queen": return {"name": "내려찍기", "scale": SLAM_DAMAGE}
			"ship", "mirror", "chrono", "genesis": return {"name": "광선", "scale": BOSS_BEAM_DAMAGE}
			"grave": return {"name": "낙하탄", "scale": RAIN_DAMAGE}
			"heart": return {"name": "심장 파동", "scale": HEART_PULSE_DAMAGE}
			_: return {"name": "원형 탄막", "scale": VOLLEY_DAMAGE}
	match enemy.get("mini_style", enemy.get("behavior", "")):
		"charger", "brute": return {"name": "돌진", "scale": CHARGE_DAMAGE}
		"slam", "genesis": return {"name": "내려찍기", "scale": SLAM_DAMAGE}
		"beam", "sentinel": return {"name": "광선", "scale": BEAM_DAMAGE}
		"caster", "chrono": return {"name": "원형 탄막", "scale": WAVE_DAMAGE}
		"mirror": return {"name": "부채꼴 탄막", "scale": FAN_DAMAGE}
		"grave": return {"name": "낙하탄", "scale": RAIN_DAMAGE}
		"captain": return {"name": "심장 파동", "scale": HEART_PULSE_DAMAGE}
		"summon": return {"name": "산성탄", "scale": VOLLEY_DAMAGE}
		"spitter": return {"name": "산성탄", "scale": ACID_DAMAGE}
		"bomber": return {"name": "자폭", "scale": BLAST_DAMAGE}
	return {"name": "접촉", "scale": 1.0}


static func boss_drop_xp(enemy: Dictionary, chapter_boss := false) -> int:
	# 기존 보석 묶음의 총량을 초반 최솟값으로 유지한다.
	var base := int(enemy["xp"])
	if enemy.get("mini_boss", false):
		return maxi(49, base)
	return maxi(96, roundi(base * 2.5) if chapter_boss else base)


static func boss_stats(enemy: Dictionary, stage_id: String, diff_id: String) -> Dictionary:
	# 전장 정보와 실제 생성이 공유하는 기본값이다. 도전 보정과 무한 회차는 전투에서 적용한다.
	var diff := difficulty(diff_id)
	var hp := float(enemy["hp"]) * float(diff["boss"])
	var damage := float(enemy["damage"]) * float(diff["damage"])
	if enemy.get("mini_boss", false):
		var st := stage_view(stage_id)
		hp *= float(st.mini_hp_mult)
		damage *= float(st.mini_damage_mult)
	if enemy.get("boss", false):
		var step := float(stage_number(stage_id) - 1)
		hp *= 1.0 + step * 0.07
		damage *= 1.0 + step * 0.035
		var chapter := chapter_boss_for_stage(stage_id)
		if not chapter.is_empty():
			# 10전장도 격파 시간은 70초다. 고유기 추가와 함께 겹치는 능력치 급등을 완화한다.
			hp *= _soft_limit(float(chapter["hp_mult"]), 1.75, 3.0)
			damage *= _soft_limit(float(chapter["damage_mult"]), 1.18, 1.5)
	return {"hp": hp, "damage": damage}


static func _soft_limit(value: float, start: float, ceiling: float) -> float:
	if value <= start:
		return value
	# 경계에서 증가율을 유지하고 이후에도 더 강한 적의 수치가 높도록 한다.
	var span := ceiling - start
	return start + span * (value - start) / (span + value - start)


static func mob_health(enemy: Dictionary, stage_id: String, t: float, diff_id: String, elite: bool = false) -> float:
	var st := stage_view(stage_id)
	var reference := float(st.mini_hp) * float(difficulty(diff_id).boss)
	var hp := float(enemy.hp) * enemy_hp_mult(stage_id, t, diff_id)
	hp = _soft_limit(hp, reference * 0.12, reference * 0.32)
	if elite:
		hp = _soft_limit(hp * elite_hp_mult(t), reference * 0.45, reference * 0.85)
	return hp


static func mob_damage(enemy: Dictionary, stage_id: String, t: float, diff_id: String) -> float:
	var st := stage_view(stage_id)
	var reference := float(st.mini_damage) * float(difficulty(diff_id).damage)
	var damage := float(enemy.damage) * enemy_damage_mult(stage_id, t, diff_id)
	# 정예의 최대 1.2배 보정 전 기준이다. 각 공격의 고유 피해 배율은 이후에 적용한다.
	return _soft_limit(damage, reference * 0.55, reference * 0.80)


static func enemy_hp_mult(stage_id: String, t: float, diff_id: String) -> float:
	var st := stage_view(stage_id)
	var d := difficulty(diff_id)
	var p := clampf(t / float(st["duration"]), 0.0, 1.0)
	return (1.0 + p * 1.8) * float(st["hp_scale"]) * float(d["hp"])


static func enemy_damage_mult(stage_id: String, t: float, diff_id: String) -> float:
	var st := stage_view(stage_id)
	var d := difficulty(diff_id)
	var p := clampf(t / float(st["duration"]), 0.0, 1.0)
	return (1.0 + p * 0.6) * float(d["damage"]) * float(st.get("damage_scale", 1.0))


const BOSS_ENTRY_SECONDS := 12.0
const MINI_ENTRY_SECONDS := 6.0


static func spawn_interval(stage_id: String, t: float, diff_id: String, boss_age := INF, mini_age := INF) -> float:
	var st := stage_view(stage_id)
	var d := difficulty(diff_id)
	var p := clampf(t / float(st["duration"]), 0.0, 1.0)
	# 동시 교전 중에는 중간 보스 등장 시의 증원 속도를 넘지 않는다.
	var cadence := 1.5
	var mini_entry := 1.2
	if boss_age < BOSS_ENTRY_SECONDS:
		cadence = lerpf(1.0, 1.5, smoothstep(0.0, BOSS_ENTRY_SECONDS, boss_age))
	if mini_age < MINI_ENTRY_SECONDS:
		cadence = minf(cadence, lerpf(mini_entry, 1.5, smoothstep(0.0, MINI_ENTRY_SECONDS, mini_age)))
	if is_finite(boss_age) and is_finite(mini_age):
		cadence = minf(cadence, mini_entry)
	return lerpf(1.05, 0.34, p) * float(d["spawn"]) / cadence * float(st.get("spawn_scale", 1.0))


static func spawn_batch_average(t: float, duration: float) -> float:
	var p := clampf(t / maxf(1.0, duration), 0.0, 1.0)
	# 한꺼번에 두 배로 뛰던 출현 수를 여러 번의 소환에 나누어 반영한다.
	return 1.0 + smoothstep(0.39, 0.53, p) + smoothstep(0.71, 0.81, p) + smoothstep(0.86, 0.97, p)


static func elite_progress(t: float) -> float:
	return smoothstep(40.0, 100.0, t)


static func elite_chance(t: float, difficulty_rate: float, bonus := 0.0) -> float:
	return (difficulty_rate + bonus) * elite_progress(t)


static func elite_hp_mult(t: float) -> float:
	return lerpf(2.5, 4.5, elite_progress(t))


static func elite_damage_mult(t: float) -> float:
	return lerpf(1.05, 1.2, elite_progress(t))


static func weapon_element(weapon_id: String) -> String:
	return String(WEAPON_ELEMENTS.get(weapon_id, ""))


static func status_color(element: String) -> Color:
	return STATUS_COLORS.get(element, Color.WHITE)


static func synergy_key(combo: Dictionary) -> String:
	return "%s+%s" % [combo["a"], combo["b"]]


static func status_synergy(a: String, b: String) -> Dictionary:
	if a == "" or b == "" or a == b:
		return {}
	for synergy in STATUS_SYNERGIES:
		var sa := String(synergy["a"])
		var sb := String(synergy["b"])
		if (sa == a and sb == b) or (sa == b and sb == a):
			return synergy
	return {}


static func stage_spawn_weights(stage_id: String, t: float) -> Dictionary:
	var weights := _chapter_spawn_weights(chapter_of(stage_id), t)
	var unique_id := chapter_enemy_id(stage_id)
	weights[unique_id] = 2.6 + clampf(t / 240.0, 0.0, 1.0) * 1.2
	return weights


# 새 적이 처음 등장할 때 기존 무리의 구성을 한 번에 바꾸지 않는다.
static func _reinforcement_weight(t: float, start: float, weight: float) -> float:
	return weight * smoothstep(start, start + 8.0, t)


static func _chapter_spawn_weights(chapter: String, t: float) -> Dictionary:
	if NEW_STAGE_ENEMIES.has(chapter):
		var pair: Array = NEW_STAGE_ENEMIES[chapter]
		return {
			String(pair[0]): 4.0 + _reinforcement_weight(t, 140.0, 1.0),
			String(pair[1]): 3.0 + _reinforcement_weight(t, 70.0, 1.5),
		}
	match chapter:
		"hive":
			var w := {"spitter": 4.2, "blob": maxf(2.0, 8.0 - t / 50.0), "larva": 3.0}
			if t > 35.0:
				w["sporeling"] = _reinforcement_weight(t, 35.0, 2.4)
			if t > 25.0:
				w["bomber"] = _reinforcement_weight(t, 25.0, 3.0)
			if t > 60.0:
				w["burrower"] = _reinforcement_weight(t, 60.0, 3.0)
			if t > 110.0:
				w["brute"] = _reinforcement_weight(t, 110.0, 1.8)
			if t > 140.0:
				w["drone"] = _reinforcement_weight(t, 140.0, 1.6)
			return w
		"ship":
			var w := {"drone": 4.0, "grey": 3.0, "crawler": 3.0}
			if t > 25.0:
				w["splitter"] = _reinforcement_weight(t, 25.0, 3.2)
			if t > 55.0:
				w["nullifier"] = _reinforcement_weight(t, 55.0, 2.2)
				w["sentinel"] = _reinforcement_weight(t, 55.0, 2.5)
			if t > 85.0:
				w["phase"] = _reinforcement_weight(t, 85.0, 2.8)
			if t > 125.0:
				w["mech"] = _reinforcement_weight(t, 125.0, 1.6)
			return w
		"crater":
			var w := {"magma": 3.0, "cinder": 3.5, "spitter": 2.5, "blob": 3.0}
			if t > 35.0:
				w["bomber"] = _reinforcement_weight(t, 35.0, 3.0)
			if t > 70.0:
				w["brute"] = _reinforcement_weight(t, 70.0, 2.2)
			if t > 105.0:
				w["sporeling"] = _reinforcement_weight(t, 105.0, 2.6)
			if t > 140.0:
				w["mech"] = _reinforcement_weight(t, 140.0, 1.6)
			return w
		"void":
			var w := {"riftling": 3.4, "void_moth": 2.8, "phase": 2.6, "drone": 2.8}
			if t > 35.0:
				w["nullifier"] = _reinforcement_weight(t, 35.0, 2.8)
			if t > 70.0:
				w["sentinel"] = _reinforcement_weight(t, 70.0, 2.4)
			if t > 105.0:
				w["splitter"] = _reinforcement_weight(t, 105.0, 2.6)
			if t > 140.0:
				w["mech"] = _reinforcement_weight(t, 140.0, 2.0)
			return w
		_:
			var w := {"blob": maxf(2.0, 10.0 - t / 40.0), "moth": 2.0}
			if t > 55.0:
				w["thorn"] = _reinforcement_weight(t, 55.0, 2.2)
			if t > 45.0:
				w["drone"] = _reinforcement_weight(t, 45.0, 3.5)
			if t > 80.0:
				w["grey"] = _reinforcement_weight(t, 80.0, 3.8)
			if t > 125.0:
				w["jelly"] = _reinforcement_weight(t, 125.0, 3.2)
			if t > 165.0:
				w["mech"] = _reinforcement_weight(t, 165.0, 2.2)
			return w


static func obstacle_texture(kind: String) -> Texture2D:
	if kind in ["forest_tree", "forest_rock"]:
		var region := AtlasTexture.new()
		region.atlas = preload("res://assets/art/world/glade_props.png")
		var half_width := region.atlas.get_width() * 0.5
		region.region = Rect2(0 if kind == "forest_tree" else half_width, 0, half_width, region.atlas.get_height())
		region.filter_clip = true
		return region
	var data: Dictionary = DESTRUCTIBLES.get(kind, {})
	return load(String(data.get("texture", "res://assets/art/world/rock_1.png")))


static func obstacle_kinds(chapter_id: String) -> Array:
	if NEW_STAGE_OBSTACLES.has(chapter_id):
		return NEW_STAGE_OBSTACLES[chapter_id]
	match chapter_id:
		"hive": return ["hive_egg", "hive_pod", "hive_coral"]
		"ship": return ["ship_pod", "ship_console", "ship_wall"]
		"crater": return ["crater_boulder", "crater_spire"]
		"void": return ["void_reactor", "void_crystal"]
	return ["forest_tree", "forest_rock", "forest_crystal"]


static func weapon_stats(id: String, level: int) -> Dictionary:
	var arr: Array = WEAPON_STATS[id]
	var idx: int = clampi(level - 1, 0, arr.size() - 1)
	return arr[idx]


static func chain_damage_factor(previous_hits: int) -> float:
	return maxf(0.58, 1.0 - float(previous_hits) * 0.075)


static func singularity_tick_radius(stats: Dictionary) -> float:
	return float(stats["pull_radius"]) * 0.65


static func gravity_wait(multiplier: float) -> float:
	# 중력 붕괴는 흡인 동작을 고정하고 폭발 후 대기에서 전체 주기의 단축분을 뺀다.
	var stats := weapon_stats("gravity_collapse", 1)
	var pull := float(stats["pull_time"])
	return (float(stats["cooldown"]) + pull) * multiplier - pull


# 전투 카드용 사본에만 배율을 적용한다. 치명타와 적별 효과는 적중 시 결정된다.
static func _card_stats(id: String, level: int, power: float, cooldown: float) -> Dictionary:
	var stats := weapon_stats(id, level).duplicate()
	for key in ["damage", "wave_damage", "side_damage", "burn_damage", "tick_damage", "chain_damage"]:
		if stats.has(key):
			stats[key] = float(stats[key]) * power
	for key in ["cooldown", "hit_cd", "wave_cd", "chain_cd"]:
		if stats.has(key):
			stats[key] = float(stats[key]) * cooldown
	if id == "gravity_collapse":
		stats["cooldown"] = gravity_wait(cooldown)
	if id in ["singularity", "singularity_dash"]:
		# 흡인 시작 시 바로 한 번 타격하고 폭발 시각의 타격은 제외한다.
		stats["tick_count"] = ceili(float(stats["pull_time"]) / float(stats["tick_interval"]))
	if stats.has("cooldown"):
		# 흡인이 끝난 뒤 대기가 시작된다. 유성의 낙하 시간은 대기와 겹친다.
		stats["cycle"] = float(stats.cooldown) + float(stats.get("pull_time", 0.0))
	return stats


# 한 번의 기본 타격 기준이다. 연쇄 감쇠와 적 상태에 따른 증폭은 적중 시 결정된다.
static func weapon_card_metrics(id: String, level: int, power: float, cooldown: float, critical: float) -> Dictionary:
	var s := _card_stats(id, level, power, cooldown)
	var metrics := {}
	if id in ["chain", "life_circuit"]:
		# 줄기마다 마지막 대상까지 이어졌을 때의 치명타를 같은 기준으로 비교한다.
		metrics["첫 타격 치명타"] = s.damage * critical
		metrics["끝 타격 치명타"] = s.damage * chain_damage_factor(int(s.jumps) - 1) * critical
		metrics["최대 대상 수"] = s.chains * s.jumps
		metrics["연쇄 거리"] = s.range
		return metrics
	metrics["폭발 치명타" if id in ["singularity", "singularity_dash"] else "주 공격 치명타"] = s.damage * critical
	if id in ["singularity", "singularity_dash"]:
		metrics["흡인 반경"] = s.pull_radius
		metrics["지속 피해 반경"] = singularity_tick_radius(s)
		metrics["지속 타격 간격(초)"] = s.tick_interval
		return metrics
	if s.has("hit_cd"):
		metrics["재타격(초)"] = s.hit_cd
	else:
		metrics["발동 주기(초)"] = s.cycle
	match id:
		"moon_shot":
			metrics["탄속"] = s.speed
			metrics["최대 타격 수"] = s.count * (1 + s.pierce)
		"moon_barrage":
			metrics["폭격 수"] = s.strikes
			metrics["폭발 반경"] = s.radius
		"satellite", "orbit_constellation":
			metrics["궤도 반경"] = s.radius
			metrics["한 바퀴(초)"] = TAU / s.spin
		"pulse", "gravity_collapse":
			metrics["반경"] = s.radius
			metrics["밀어내기"] = s.knock
		"laser", "nebula_slash":
			metrics["빔 너비"] = s.width
			metrics["사거리"] = s.length
		"meteor", "galaxy_meteor":
			metrics["폭발 반경"] = s.radius
			metrics["추가 폭발 피해"] = s.burn_damage
		"blades", "moonlight_tempest":
			metrics["궤도 반경"] = s.radius
			metrics["참격 간격(초)"] = s.wave_cd
	return metrics


static func weapon_detail(id: String, level: int, power := 1.0, cooldown := 1.0) -> String:
	var s := _card_stats(id, level, power, cooldown)
	var damage := String.num(s.damage, 1)
	match id:
		"moon_shot":
			return "피해 %s · 탄환 %d발 · %.2f초" % [damage, int(s.count), s.cooldown]
		"satellite":
			return "피해 %s · 위성 %d개 · 회전 %.1f" % [damage, int(s.count), s.spin]
		"pulse":
			return "피해 %s · 반경 %d · %.2f초" % [damage, int(s.radius), s.cooldown]
		"laser":
			return "피해 %s · 관통 · %.2f초" % [damage, s.cooldown]
		"meteor":
			return "피해 %s · 유성 %d발 · 반경 %d" % [damage, int(s.strikes), int(s.radius)]
		"chain":
			return "첫 피해 %s · %d줄기 × 최대 %d명 · 주기 %.2f초" % [damage, int(s.chains), int(s.jumps), s.cycle]
		"singularity":
			return "폭발 %s (반경 %d) · 지속 %s × 최대 %d회 · 주기 %.2f초" % [damage, int(s.radius), String.num(s.tick_damage, 1), s.tick_count, s.cycle]
		"blades":
			return "피해 %s · 칼날 %d개 · 참격 %s" % [damage, int(s.count), String.num(s.wave_damage, 1)]
	return ""


# 카드에는 기본 피해와 공격 간격을 먼저 표시하고 무기별 주요 변화 두 가지를 덧붙인다.
static func weapon_upgrade_detail(id: String, level: int, power := 1.0, cooldown := 1.0) -> String:
	var current := _card_stats(id, level, power, cooldown)
	var next := _card_stats(id, level + 1, power, cooldown)
	var fields := {"damage": "기본 피해"}
	if current.has("cycle"):
		fields["cycle"] = "발동 주기"
	else:
		fields["hit_cd"] = "재타격 간격"
	match id:
		"moon_shot":
			fields.merge({"count": "탄환 수", "pierce": "관통 횟수", "speed": "탄속"})
		"satellite":
			fields.merge({"count": "위성 수", "spin": "회전 속도", "radius": "반경"})
		"pulse":
			fields.merge({"radius": "반경", "knock": "밀어내기"})
		"laser":
			fields.merge({"width": "빔 너비", "length": "사거리"})
		"meteor":
			fields.merge({"strikes": "유성 수", "burn_damage": "추가 폭발 피해", "radius": "반경"})
		"chain":
			fields.merge({"chains": "줄기 수", "jumps": "연쇄 횟수", "range": "연쇄 거리"})
		"singularity":
			fields["radius"] = "폭발 반경"
		"blades":
			fields.merge({"count": "칼날 수", "wave_damage": "참격 피해", "wave_cd": "참격 간격"})
	var lines := PackedStringArray()
	for key in fields:
		if current[key] == next[key]:
			continue
		var unit := "초" if key in ["cycle", "hit_cd", "wave_cd"] else ""
		lines.append("%s  %s → %s%s" % [fields[key], String.num(current[key], 2), String.num(next[key], 2), unit])
		if lines.size() == 4:
			break
	if id == "singularity":
		lines.append("지속 최대 %s×%d → %s×%d" % [String.num(current.tick_damage, 1), current.tick_count,
			String.num(next.tick_damage, 1), next.tick_count])
	return "\n".join(lines)


static func evolution_upgrade_detail(base_id: String, power := 1.0, cooldown := 1.0, volley := "") -> String:
	var base := _card_stats(base_id, int(WEAPONS[base_id]["max_level"]), power, cooldown)
	var evolved := _card_stats(String(EVOLUTIONS[base_id]["id"]), 1, power, cooldown)
	var interval := "hit_cd" if base.has("hit_cd") else "cycle"
	var lines := PackedStringArray()
	if base.damage != evolved.damage:
		lines.append("기본 피해  %s → %s" % [String.num(base.damage, 1), String.num(evolved.damage, 1)])
	if base[interval] != evolved[interval]:
		var label := "재타격 간격" if interval == "hit_cd" else "발동 주기"
		lines.append("%s  %s → %s초" % [label, String.num(base[interval], 2), String.num(evolved[interval], 2)])
	match base_id:
		"moon_shot":
			lines.append("폭격 %d발 · 반경 %d" % [evolved.strikes, evolved.radius])
			lines.append("보스 우선 조준 2발" if volley.is_empty() else volley + " 적중")
		"satellite":
			lines.append("위성 수  %d → %d" % [base.count, evolved.count])
			lines.append("연쇄 %d명 · 피해 %s · %s초" % [evolved.chain_count, String.num(evolved.chain_damage, 1), String.num(evolved.chain_cd, 2)])
		"pulse":
			lines.append("%s초 흡인 후 반경 %d 폭발" % [String.num(evolved.pull_time, 2), evolved.radius])
			lines.append("초당 기본 피해  %.1f → %.1f" % [base.damage / base.cycle, evolved.damage / evolved.cycle])
		"laser":
			lines.append("관통 %d갈래 · 측면 피해 %s" % [evolved.beams, String.num(evolved.side_damage, 1)])
			lines.append("사거리  %d → %d" % [base.length, evolved.length])
		"meteor":
			var target := "보스 우선 2발" if volley.is_empty() else volley
			lines.append("유성 %d→%d발 · %s" % [base.strikes, evolved.strikes, target])
			lines.append("추가 폭발 피해  %s → %s" % [String.num(base.burn_damage, 1), String.num(evolved.burn_damage, 1)])
		"chain":
			lines.append("%d줄기 · 줄기당 최대 %d명" % [evolved.chains, evolved.jumps])
			lines.append("적마다 +%s · 발동당 최대 +%d" % [String.num(evolved.heal, 1), evolved.max_heal])
		"singularity":
			lines.append("%s초 이동 흡인 · 반경 %d" % [String.num(evolved.pull_time, 2), evolved.pull_radius])
			lines.append("지속 피해 %s × 최대 %d회" % [String.num(evolved.tick_damage, 1), evolved.tick_count])
		"blades":
			lines.append("칼날 수  %d → %d" % [base.count, evolved.count])
			lines.append("%s초마다 참격 · 적중 시 1회 +%d" % [String.num(evolved.wave_cd, 2), evolved.wave_heal])
	return "\n".join(lines)


static func passive_total(id: String, level: int) -> float:
	match id:
		"boots":
			return level * 0.08
		"core":
			return level * 0.12
		"coolant":
			return level * 0.07
		"heart":
			return level * 20.0
		"magnet":
			return level * 28.0
		"star":
			return level * 0.05
		"armor":
			return level * 1.0
		"nano":
			return level * 0.5
	return 0.0


static func passive_upgrade_detail(id: String, level: int) -> String:
	if level == 0:
		return passive_detail(id, 1)
	var before := passive_total(id, level)
	var after := passive_total(id, level + 1)
	var labels := {
		"boots": "이동 속도", "core": "공격 피해", "coolant": "공격 대기시간",
		"heart": "최대 체력", "magnet": "획득 범위", "star": "치명타 확률",
		"armor": "받는 피해", "nano": "초당 회복",
	}
	var sign := "-" if id in ["coolant", "armor"] else "+"
	var percent := id in ["boots", "core", "coolant", "star"]
	var unit := "%" if percent else ""
	var factor := 100.0 if percent else 1.0
	return "%s 누적 효과\n%s%s%s → %s%s%s" % [
		labels[id], sign, String.num(before * factor, 1), unit, sign, String.num(after * factor, 1), unit]


static func passive_detail(id: String, level: int) -> String:
	var total := passive_total(id, level)
	match id:
		"boots":
			return "이동 속도 +%d%% (총 +%d%%)" % [8, int(total * 100)]
		"core":
			return "공격 피해 +%d%% (총 +%d%%)" % [12, int(total * 100)]
		"coolant":
			return "공격 대기시간 -%d%% (총 -%d%%)" % [7, int(total * 100)]
		"heart":
			return "최대 체력 +20 (총 +%d)" % int(total)
		"magnet":
			return "획득 범위 +28 (총 +%d)" % int(total)
		"star":
			return "치명타 +%d%% (총 +%d%%)" % [5, int(total * 100)]
		"armor":
			return "받는 피해 -1 (총 -%d)" % int(total)
		"nano":
			return "초당 회복 +0.5 (총 +%.1f)" % total
	return ""


static func xp_requirement(level: int) -> int:
	var lv := maxi(1, level)
	if lv <= 1:
		return 12
	# Levels 2+ scale much faster than the old linear 6 + level * 5 curve.
	return int(round(10.0 + float(lv) * 5.5 + pow(float(lv), 1.62) * 2.4))


static func format_time(seconds: float) -> String:
	var s := int(maxf(0.0, seconds))
	return "%02d:%02d" % [int(s / 60), s % 60]
