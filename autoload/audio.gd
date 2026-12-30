extends Node

## Tiny pooled audio player with music ducking.

signal battle_close_requested
signal interruption_changed(active: bool)

const SFX := ["shoot", "hit", "kill", "pickup", "heal", "hurt", "levelup",
	"chain", "life_circuit", "meteor_fall", "meteor_hit", "gravity_pull", "gravity_burst", "blade_wave",
	"click", "laser", "pulse", "boss", "victory", "gameover", "dash", "ultimate",
	"gacha_charge", "gacha_impact", "gacha_legendary", "critical",
	"bear_dal", "bear_star", "bear_frost", "bear_ember", "bear_shade"]
const MUSIC := "res://assets/audio/music_loop.ogg"
const AURORA := "res://assets/audio/music_aurora.ogg"
const FORGE := "res://assets/audio/music_forge.ogg"
const PRESSURE := "res://assets/audio/music_pressure.ogg"
var _field := MUSIC
var _intense := false
var _drum_fade: Tween
var _pitch_variation := RandomNumberGenerator.new()
const CAMP := "res://assets/audio/music_camp.ogg"
const BOSS := "res://assets/audio/music_boss.ogg"

var _streams := {}
const SHARED_VOICES := 18
const HURT_VOICE := SHARED_VOICES
const HEART_VOICE := SHARED_VOICES + 1
const IMPACT_VOICE := HEART_VOICE + 1
const IMPACT_DIRECTIONS := ["", "left", "right"]
const MINOR_PER_DIRECTION := 2
const WARNING_GAP_MS := 160
var _pool: Array[AudioStreamPlayer] = []
var _priorities := PackedInt32Array()
var _started_at := PackedInt64Array()
var _preview: AudioStreamPlayer
var _direction_buses := PackedInt32Array()
const MENU_SOUNDS := ["click", "gacha_charge", "gacha_impact", "gacha_legendary"]
const IMPORTANT_SOUNDS := ["boss", "levelup", "ultimate"]
const WARNING_CUES := {
	"자폭": ["warn_fuse", 1.0, -8.0],
	"돌진": ["warn_charge", 1.0, -7.0],
	"산성탄": ["warn_acid", 1.0, -13.0],
	"나선 탄막": ["warn_spiral", 1.0, -10.0],
	"감시자 광선": ["warn_beam", 1.0, -11.0],
	"피격 임박": ["warn_close", 1.0, -8.0],
	"지중 출현": ["warn_emerge", 1.0, -8.0],
	"순간 이동": ["warn_blink", 1.0, -9.0],
	"내려찍기": ["warn_slam", 1.0, -7.0],
	"심장 파동": ["warn_slam", 0.78, -7.0],
	"적 소환": ["warn_summon", 1.0, -10.0],
	"일제 사격": ["warn_volley", 1.0, -11.0],
	"보스 광선": ["warn_beam", 0.78, -8.0],
	"체력 30%": ["warn_heart", 1.0, -7.0],
	"체력 10%": ["warn_heart", 1.24, -5.0],
}
const COMBAT_MIX := {
	"critical": [170, -4.0],
	"hit": [85, -5.0], "kill": [100, -3.0], "pickup": [90, -6.0],
	"shoot": [90, -4.0], "laser": [120, -4.0], "pulse": [120, -3.0],
	"chain": [120, -3.0], "life_circuit": [120, -3.0], "blade_wave": [100, -2.0],
	"meteor_fall": [160, -3.0], "meteor_hit": [130, -4.0],
	"gravity_pull": [160, -4.0], "gravity_burst": [140, -3.0],
}
var _last := {}
var _pickup_value := 0
var _pickup_timer: Timer
var _music: AudioStreamPlayer
var _tracks := {}
var _fading := {}
var _camp_position := 0.0
var _ducked := false
var _closing := false
var interrupted := false
var _app_paused := false
var _focus_lost := false
var _master_was_muted := false
var _music_base := -15.0
var _music_tween: Tween
var _battle_positions := {}
var _warning_tween: Tween
var _warning_mix := 0.0
var _major_tween: Tween
var _minor_reduction := 0.0
const WARNING_BUSES := ["warning", "left", "right", "minor", "minor_left", "minor_right"]
var _focus_until := 0
var _focus_group := "warning"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	# 음악·경고·타격이 동시에 몰릴 때 합산된 출력의 피크만 제한한다.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), limiter)
	for group in Settings.volumes:
		_add_bus(group, "Master")
	_add_bus("combat_fx", "combat")
	# 반복 공격과 획득음만 압축해 피격·경고·필살기의 첫 소리는 유지한다.
	var repeats := _add_bus("combat_repeats", "combat_fx")
	var compressor := AudioEffectCompressor.new()
	compressor.threshold = -12.0
	compressor.ratio = 3.0
	compressor.attack_us = 1500.0
	compressor.release_ms = 140.0
	AudioServer.add_bus_effect(repeats, compressor)
	_add_bus("minor", "warning")
	var prefixes := {"warning": "", "minor": "minor_", "combat_repeats": "enemy_", "combat": "hurt_"}
	for side in ["left", "right"]:
		for target in prefixes:
			var index := _add_bus(String(prefixes[target]) + side, target)
			var pan := AudioEffectPanner.new()
			var strength := 0.38 if target in ["combat_repeats", "combat"] else 0.55
			pan.pan = -strength if side == "left" else strength
			AudioServer.add_bus_effect(index, pan)
			_direction_buses.append(index)
	_pickup_timer = Timer.new()
	_pickup_timer.one_shot = true
	_pickup_timer.ignore_time_scale = true
	_pickup_timer.wait_time = float(COMBAT_MIX["pickup"][0]) / 1000.0
	_pickup_timer.timeout.connect(_flush_pickups)
	add_child(_pickup_timer)
	Settings.audio_changed.connect(_apply_volumes)
	_apply_volumes()
	var sounds := SFX.duplicate()
	for cue in WARNING_CUES.values():
		if not sounds.has(cue[0]):
			sounds.append(cue[0])
	for name in sounds:
		var path := "res://assets/audio/%s.wav" % name
		if ResourceLoader.exists(path):
			_streams[name] = load(path)
	# 피격·심박과 방향별 피격 임박 경고는 일반 효과음이 밀어낼 수 없다.
	for i in IMPACT_VOICE + IMPACT_DIRECTIONS.size():
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_pool.append(p)
	_priorities.resize(_pool.size())
	_started_at.resize(_pool.size())
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	for path in [CAMP, MUSIC, BOSS, AURORA, FORGE, PRESSURE]:
		var channel := AudioStreamPlayer.new()
		channel.bus = "music"
		channel.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(channel)
		_tracks[path] = channel
	play_theme(CAMP)


func _add_bus(group: String, target: String) -> int:
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, group)
	AudioServer.set_bus_send(index, target)
	return index


func _apply_volumes() -> void:
	# 방향 전용 버스의 패닝만 전환해 재생 중인 경고와 미리듣기도 설정을 따른다.
	for index in _direction_buses:
		AudioServer.set_bus_effect_enabled(index, 0, Settings.directional_audio)
	if Settings.volumes["combat"] == 0:
		_clear_pickups()
	if Settings.volumes["warning"] == 0:
		if is_instance_valid(_preview):
			stop_warning_preview()
		# 음소거로 끊긴 심박 경고는 해제 후 현재 체력에 따라 다시 재생할 수 있다.
		_last.erase("warn:체력 10%")
		_last.erase("warn:체력 30%")
	# 음소거한 소리가 채널을 점유하거나 다시 켰을 때 뒤늦게 들리지 않도록 한다.
	for voice in _pool:
		if not voice.playing:
			continue
		var group := "combat"
		if voice.bus in WARNING_BUSES:
			group = "warning"
		elif voice.bus == "menu":
			group = "menu"
		if Settings.volumes[group] == 0:
			voice.stop()
	if not Settings.warning_focus or Settings.volumes["warning"] == 0:
		_clear_major_focus()
	if not Settings.warning_focus or Settings.volumes[_focus_group] == 0:
		_clear_warning_mix()
	for group in Settings.volumes:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(group), Settings.volumes[group] == 0)
		if group != "music":
			_set_bus_gain(group, 0.0)
	_set_warning_mix(_warning_mix)


func _set_bus_gain(group: String, reduction: float) -> void:
	var gain := float(Settings.volumes[group]) / 100.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(group), linear_to_db(maxf(0.0001, gain)) - reduction)


func _set_warning_mix(weight: float) -> void:
	_warning_mix = weight
	_set_bus_gain("music", 3.0 * weight)
	# 피격음과 승패 효과음은 상위 전투 버스의 사용자 음량만 따른다.
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("combat_fx"), -7.0 * weight)


func _set_minor_reduction(db: float) -> void:
	_minor_reduction = db
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("minor"), -db)


func _clear_major_focus() -> void:
	if _major_tween != null and _major_tween.is_valid():
		_major_tween.kill()
	_set_minor_reduction(0.0)


func _focus_major_warning(hold_ms: int) -> void:
	# 이미 울리는 일반 경고와 새 경고에 같은 감쇠를 적용하고 방향은 유지한다.
	if _major_tween != null and _major_tween.is_valid():
		_major_tween.kill()
	_major_tween = create_tween().set_ignore_time_scale(true)
	_major_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_major_tween.tween_method(_set_minor_reduction, _minor_reduction, 6.0, 0.025)
	_major_tween.tween_interval(hold_ms / 1000.0)
	_major_tween.tween_method(_set_minor_reduction, 6.0, 0.0, 0.22)


func battle_music_state() -> Dictionary:
	var positions := _battle_positions.duplicate()
	if _music.playing and _music.stream != null:
		var path := _music.stream.resource_path
		if path == _field or path == BOSS:
			positions["boss" if path == BOSS else "field"] = _music.get_playback_position()
	return positions


func _clear_warning_mix() -> void:
	if _warning_tween != null and _warning_tween.is_valid():
		_warning_tween.kill()
	_focus_until = 0
	_set_warning_mix(0.0)


func clear_battle_warnings() -> void:
	# 이전 전투의 반복음과 대기 중인 획득음은 새 장면으로 넘기지 않는다.
	_clear_pickups()
	_pool[HURT_VOICE].stop()
	_last.erase("hurt")
	for voice in _pool:
		if voice.playing and (voice.bus in WARNING_BUSES or voice.bus in ["combat_repeats", "enemy_left", "enemy_right"]):
			voice.stop()
	for key in _last.keys():
		if COMBAT_MIX.has(key) or key.begins_with("enemy_") or key.begins_with("elite_") or key.begins_with("warn:") or key.begins_with("major_warn:"):
			_last.erase(key)
	_clear_major_focus()
	_clear_warning_mix()


func begin_battle_music(boss_alive: bool, saved: Variant) -> void:
	clear_battle_warnings()
	_set_pressure(false)
	match Game.stage_data().get("theme", "forest"):
		"void", "maze", "citadel", "dawn":
			_field = AURORA
		"crater", "ship", "ruins":
			_field = FORGE
		_:
			_field = MUSIC
	# 이전 전투의 페이드 종료 콜백이 새 전투의 저장 위치를 덮어쓰지 않게 분리한다.
	var positions := {}
	if saved is Dictionary:
		for track in ["field", "boss"]:
			var value = saved.get(track)
			if (value is float or value is int) and is_finite(float(value)) and value >= 0.0:
				positions[track] = float(value)
	var key := "boss" if boss_alive else "field"
	play_theme(BOSS if boss_alive else _field, float(positions.get(key, 0.0)))
	_battle_positions = positions


func switch_battle_music(boss_alive: bool) -> void:
	# 무한 모드의 전투와 보스전이 번갈아 나와도 두 곡의 앞부분만 반복되지 않게 한다.
	var path := BOSS if boss_alive else _field
	var key := "boss" if boss_alive else "field"
	play_theme(path, -1.0 if _tracks[path].playing else float(_battle_positions.get(key, 0.0)))


func update_pressure(nearby: int, health: float) -> void:
	# 진입과 해제 기준을 나눠 적이 경계에서 오갈 때 음량이 흔들리지 않게 한다.
	var high := nearby >= 14 or health <= 0.30
	if _intense:
		high = nearby >= 8 or health < 0.45
	_set_pressure(high and not _ducked and _music == _tracks[_field])


func _set_pressure(on: bool) -> void:
	if on == _intense:
		return
	_intense = on
	var drums: AudioStreamPlayer = _tracks[PRESSURE]
	if _drum_fade != null:
		_drum_fade.kill()
	if on:
		if drums.stream == null:
			var stream := load(PRESSURE) as AudioStreamOggVorbis
			stream.loop = true
			drums.stream = stream
		# 세 전장 음악의 120 BPM 박자에 8마디 타악기 루프를 맞춘다.
		drums.pitch_scale = _music.pitch_scale
		if not drums.playing:
			drums.volume_db = -60.0
		drums.play(fposmod(_music.get_playback_position(), drums.stream.get_length()))
		drums.stream_paused = interrupted
	_drum_fade = create_tween().set_ignore_time_scale(true)
	_drum_fade.tween_property(drums, "volume_db", _music_base - 3.0 if on else -60.0, 0.8 if on else 0.32)
	if not on:
		_drum_fade.tween_callback(drums.stop)


func _fade_track(channel: AudioStreamPlayer) -> void:
	var positions := _battle_positions
	var key := "boss" if channel == _tracks[BOSS] else "field"
	if channel != _tracks[CAMP]:
		positions[key] = channel.get_playback_position()
	var fade := create_tween().set_ignore_time_scale(true)
	fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(channel, "volume_db", -60.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade.tween_callback(func():
		if channel == _tracks[CAMP]:
			_camp_position = channel.get_playback_position()
		else:
			# 전환 중에도 재생된 구간을 다음 복귀 때 반복하지 않는다.
			positions[key] = channel.get_playback_position()
		channel.stop()
		_fading.erase(channel)
	)
	_fading[channel] = fade


func play_theme(path: String, from_seconds: float = -1.0) -> void:
	if _closing:
		return
	if path != _field:
		_set_pressure(false)
	if path == CAMP:
		clear_battle_warnings()
		_ducked = false
	var next: AudioStreamPlayer = _tracks[path]
	if next.stream == null:
		var stream := load(path) as AudioStreamOggVorbis
		stream.loop = true
		next.stream = stream
	var start := _camp_position if path == CAMP and from_seconds < 0.0 else from_seconds
	if start < 0.0 or start >= next.stream.get_length():
		start = 0.0
	if next == _music and next.playing:
		if from_seconds >= 0.0:
			next.seek(start)
			next.stream_paused = interrupted
		return
	# 전환 도중 되돌아오면 정지 예약만 취소하고 현재 재생 위치와 음량을 유지한다.
	if _fading.has(next):
		_fading[next].kill()
		_fading.erase(next)
	if _music != null and _music.playing:
		_fade_track(_music)
	next.pitch_scale = 1.0 if path == CAMP or _music == null else _music.pitch_scale
	_music = next
	if not next.playing:
		next.volume_db = -48.0
		next.play(start)
	elif from_seconds >= 0.0:
		next.seek(start)
	next.stream_paused = interrupted
	_duck_to(_music_target(), 0.6)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = what == NOTIFICATION_APPLICATION_PAUSED
			_update_interruption()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_lost = what == NOTIFICATION_APPLICATION_FOCUS_OUT and (OS.has_feature("mobile") or Settings.focus_pause)
			_update_interruption()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		Settings.flush_audio_settings()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _closing:
		# 전투 중에는 진행 기록이나 정산을 저장한 뒤에만 종료 연출을 시작한다.
		if battle_close_requested.has_connections():
			battle_close_requested.emit()
		elif not Game.settlement_pending:
			quit_game()


func _update_interruption() -> void:
	# 앱 복귀와 포커스 복귀가 따로 도착해도 마지막 중단 사유가 사라질 때만 재개한다.
	var active := _app_paused or _focus_lost
	if interrupted == active or _closing:
		return
	interrupted = active
	var master := AudioServer.get_bus_index("Master")
	if active:
		_master_was_muted = AudioServer.is_bus_mute(master)
		AudioServer.set_bus_mute(master, true)
		if is_node_ready():
			clear_battle_warnings()
			stop_warning_preview()
			for voice in _pool:
				voice.stop()
	for track in _tracks.values():
		track.stream_paused = active
	if not active:
		AudioServer.set_bus_mute(master, _master_was_muted)
	interruption_changed.emit(active)


func quit_game(exit_code: int = 0) -> void:
	if _closing:
		return
	Settings.flush_audio_settings()
	_duck_to(-60.0, 0.12)
	for channel in _fading:
		_fading[channel].kill()
		_music_tween.parallel().tween_property(channel, "volume_db", -60.0, 0.12)
	_fading.clear()
	_closing = true
	_music_tween.set_ignore_time_scale(true)
	# 페이드 도중 재생이 끝나는 클릭음도 포함해 오디오 서버가 보유한 재생 객체를 추적한다.
	var pending: Array[WeakRef] = []
	var channels := _pool.duplicate()
	channels.append(_preview)
	for track in _tracks.values():
		channels.append(track)
	for channel in channels:
		if channel.has_stream_playback():
			pending.append(weakref(channel.get_stream_playback()))
	await _music_tween.finished
	for channel in channels:
		channel.stop()
		channel.stream = null
	# 출력 장치가 정지해도 종료가 무한정 지연되지 않게 한다.
	var deadline := Time.get_ticks_msec() + 1000
	while not pending.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		while not pending.is_empty() and pending.back().get_ref() == null:
			pending.pop_back()
	get_tree().quit(exit_code)


func play_bear(id: String) -> void:
	if Settings.volumes["menu"] > 0 and id in CharacterData.ORDER:
		_play_voice("bear_" + id, _pitch_variation.randf_range(0.97, 1.03), -5.0, "menu", "bear", 480, 1)


func play(name: String, pitch: float = 1.0, db: float = 0.0, source_x: float = 0.0) -> void:
	var mix: Array = COMBAT_MIX.get(name, [30, 0.0])
	var group := "menu" if name in MENU_SOUNDS else "combat"
	var priority := 0 if COMBAT_MIX.has(name) else 1
	if name in IMPORTANT_SOUNDS:
		priority = 3
	if name in ["victory", "gameover"]:
		priority = 5
	elif name == "hurt":
		priority = 4
	if Settings.volumes[group] > 0:
		var bus := "combat_fx" if group == "combat" and priority < 4 else group
		if priority == 0:
			bus = "combat_repeats"
			if name in ["hit", "kill", "shoot", "critical"]:
				pitch *= _pitch_variation.randf_range(0.955, 1.045)
		elif name == "hurt" and Settings.directional_audio and absf(source_x) > 0.5:
			bus = "hurt_left" if source_x < 0.0 else "hurt_right"
		var played := _play_voice(name, pitch, db + float(mix[1]), bus, name, int(mix[0]), priority)
		if played and name == "hurt" and Settings.warning_focus:
			# 피격음은 전투 음량을 따르며 경고음 음소거와 독립적으로 강조한다.
			_focus_warning(120, "combat")


func _sound_side(offset_x: float) -> String:
	if not Settings.directional_audio or absf(offset_x) <= 44.0:
		return ""
	return "left" if offset_x < 0.0 else "right"


func play_enemy_attack(sound: String, offset_x: float, pitch: float, db: float, major: bool) -> void:
	if Settings.volumes["combat"] == 0:
		return
	var side := _sound_side(offset_x)
	var bus := "combat_repeats" if side.is_empty() else "enemy_" + side
	var mix: Array = COMBAT_MIX[sound]
	# 양쪽의 동시 공격은 구분하고 같은 방향의 연사는 한 번만 들려준다.
	var key := ("elite_" if major else "enemy_") + sound + bus
	_play_voice(sound, pitch, db + float(mix[1]), bus, key, maxi(160, int(mix[0])), 1 if major else 0)


func stop_heartbeat() -> void:
	_pool[HEART_VOICE].stop()


func play_cue(cue: String, offset_x: float, major: bool = false, preview: bool = false) -> bool:
	var params: Array = WARNING_CUES[cue]
	if params[0] == "warn_heart" and not preview:
		# 심박은 보스 예고 중에 작아지지만 일반 공격 경고를 밀어내지 않는다.
		if Settings.volumes["warning"] == 0:
			return false
		var played := _play_voice(params[0], params[1], params[2], "minor", "warn:" + cue, 4000, 2)
		if played and Settings.warning_focus:
			_focus_warning(250)
		return played
	return play_warning(params[0], offset_x, params[1], params[2], major, preview)


func stop_warning_preview() -> void:
	_preview.stop()


func play_warning(sound: String, offset_x: float, pitch: float, db: float, major: bool = false, preview: bool = false) -> bool:
	if Settings.volumes["warning"] == 0:
		return false
	var side := _sound_side(offset_x)
	var bus := "warning" if side.is_empty() else side
	# 방향 비교는 한 채널에서만 재생하고 전투의 반복 제한과 음량 강조를 건드리지 않는다.
	if preview:
		if not interrupted and not _closing and _streams.has(sound):
			_preview.stop()
			return _start_voice(_preview, sound, pitch, db, bus)
		return false
	# 같은 음원을 쓰는 내려찍기와 심장 파동도 음높이별로 따로 제한한다.
	var key := "warn:%s:%s:%d" % [bus, sound, roundi(pitch * 100.0)]
	var voice_key := "major_" + key if major else key
	if not major:
		bus = "minor" if side.is_empty() else "minor_" + side
	if not _play_voice(sound, pitch, db, bus, voice_key, WARNING_GAP_MS, 4 if major else 2):
		return false
	if major:
		# 일반 적은 보스 예고를 막지 못하며, 같은 방향의 후속 중복음만 제한한다.
		_last[key] = _last[voice_key]
	if not Settings.warning_focus:
		return true
	var hold_ms := 350 if major else 250
	if major:
		_focus_major_warning(hold_ms)
	_focus_warning(hold_ms)
	return true


func _focus_warning(hold_ms: int, group: String = "warning") -> void:
	# 짧은 피격음이나 일반 경고가 앞선 경고의 강조 구간을 줄이지 않게 한다.
	var until := Time.get_ticks_msec() + hold_ms
	if until <= _focus_until:
		return
	_focus_until = until
	_focus_group = group
	# 연속 경고는 현재 음량에서 이어가고 감쇠량을 누적하지 않는다.
	if _warning_tween != null and _warning_tween.is_valid():
		_warning_tween.kill()
	_warning_tween = create_tween().set_ignore_time_scale(true)
	_warning_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_warning_tween.tween_method(_set_warning_mix, _warning_mix, 1.0, 0.035)
	_warning_tween.tween_interval(hold_ms / 1000.0)
	_warning_tween.tween_method(_set_warning_mix, 1.0, 0.0, 0.35)


func _play_voice(sound: String, pitch: float, db: float, bus: String, key: String, gap: int, priority: int) -> bool:
	if interrupted or _closing or not _streams.has(sound):
		return false
	var now := Time.get_ticks_msec()
	if _last.has(key) and now - int(_last[key]) < gap:
		return false
	var slot := -1
	if key == "hurt":
		slot = HURT_VOICE
	elif sound == "warn_heart":
		slot = HEART_VOICE
	elif sound == "warn_close":
		# 반대편의 새 경고가 재생 중인 방향의 첫 소리를 끊지 않도록 한다.
		var side := "left" if bus.ends_with("left") else ("right" if bus.ends_with("right") else "")
		slot = IMPACT_VOICE + IMPACT_DIRECTIONS.find(side)
	elif key.begins_with("major_warn:"):
		# 같은 방향의 일반 예고가 먼저 울렸다면 그 채널에서 보스 예고를 시작한다.
		var minor_bus := "minor" if bus == "warning" else "minor_" + bus
		for i in SHARED_VOICES:
			var voice := _pool[i]
			if not voice.playing or voice.bus != minor_bus or now - _started_at[i] >= gap:
				continue
			if voice.stream == _streams[sound] and is_equal_approx(voice.pitch_scale, pitch):
				slot = i
				break
	if slot < 0:
		slot = _shared_slot(bus, priority)
	if slot < 0 or not _start_voice(_pool[slot], sound, pitch, db, bus):
		return false
	_last[key] = now
	_priorities[slot] = priority
	_started_at[slot] = now
	return true


func _shared_slot(bus: String, priority: int) -> int:
	# 같은 방향의 일반 경고가 겹치면 반대편이나 보스 예고 대신 오래된 일반 경고를 교체한다.
	if bus in ["minor", "minor_left", "minor_right"]:
		var count := 0
		var oldest := -1
		for i in SHARED_VOICES:
			if not _pool[i].playing or _pool[i].bus != bus:
				continue
			count += 1
			if oldest < 0 or _started_at[i] < _started_at[oldest]:
				oldest = i
		if count >= MINOR_PER_DIRECTION:
			return oldest
	# 반복음은 네 채널을 비워 두고, 혼잡할 때만 낮은 우선순위의 소리를 교체한다.
	var limit := SHARED_VOICES - 4 if priority == 0 else SHARED_VOICES
	var slot := -1
	var lowest := priority
	for i in limit:
		if not _pool[i].playing:
			slot = i
			break
		# 같은 등급의 교체 후보 중 오래 재생한 소리부터 끊어 새 공격의 시작음을 보호한다.
		if _priorities[i] < lowest or (slot >= 0 and _priorities[i] == lowest and _started_at[i] < _started_at[slot]):
			lowest = _priorities[i]
			slot = i
	return slot


func _start_voice(p: AudioStreamPlayer, sound: String, pitch: float, db: float, bus: String) -> bool:
	p.stream = _streams[sound]
	p.bus = bus
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.volume_db = db
	p.play()
	return p.playing


func play_pickup(value: int) -> void:
	if interrupted or _closing or Settings.volumes["combat"] == 0:
		return
	_pickup_value += value
	if _pickup_timer.is_stopped():
		_flush_pickups()


func _flush_pickups() -> void:
	# 첫 획득은 즉시 들려주고 이후 짧은 구간의 보석은 합산한 가치로 발음한다.
	var value := _pickup_value
	_pickup_value = 0
	if value <= 0 or _closing or get_tree().paused:
		return
	var pitch := 1.0 + clampf(float(value) / 30.0, 0.0, 0.35)
	_play_voice("pickup", pitch, -2.0 + float(COMBAT_MIX["pickup"][1]), "combat_repeats", "pickup", 0, 0)
	_pickup_timer.start()


func _clear_pickups() -> void:
	_pickup_timer.stop()
	_pickup_value = 0


func play_click() -> void:
	play("click", randf_range(0.96, 1.05), -3.0)
	Haptics.play("tick")


func _music_target() -> float:
	return _music_base - 6.0 if _ducked else _music_base


func duck_music(on: bool) -> void:
	if on:
		_set_pressure(false)
		_clear_pickups()
	_ducked = on
	_duck_to(_music_target(), 0.35)


func set_music_volume(db: float, fade: float = 0.5) -> void:
	_music_base = db
	_duck_to(_music_target(), fade)


func set_music_pitch(pitch: float) -> void:
	if _music != null:
		# 전장별 템포 차이는 유지하되 원곡의 음높이 변화를 줄인다.
		_music.pitch_scale = clampf(1.0 + (pitch - 1.0) * 0.3, 0.9, 1.1)


func _duck_to(db: float, duration: float) -> void:
	if _music == null or _closing:
		return
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_tween.set_ignore_time_scale(true)
	_music_tween.tween_property(_music, "volume_db", db, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func stop_music(fade: float = 1.0) -> void:
	_set_pressure(false)
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_tween.tween_property(_music, "volume_db", -50.0, fade)
	_music_tween.tween_callback(_music.stop)
