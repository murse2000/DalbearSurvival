extends Node

## Persistent display / accessibility / feedback settings shared by the game
## and menus. New keys are additive so older save files keep working.

signal changed
signal audio_changed
signal display_bounds_changed
signal save_status_changed

var display_bounds := Rect2()

const PATH := "user://dalbear_settings.cfg"
const BACKUP := PATH + ".bak"
const TEMP := PATH + ".tmp"
const QUALITY_KEYS := ["low", "balanced", "high"]
const SIZE_KEYS := ["small", "normal", "large"]
const WINDOW_KEYS := ["windowed", "borderless", "fullscreen"]
const FPS_KEYS := ["30", "60", "120", "144", "unlimited"]
const FLASH_KEYS := ["off", "reduced", "normal"]
const MOTION_KEYS := ["off", "reduced", "normal"]
const COLORBLIND_KEYS := ["off", "deuteranopia", "protanopia", "tritanopia"]
const HAPTIC_KEYS := ["weak", "normal", "strong"]
const LEARN_MOVE := 1
const LEARN_DASH := 2
const LEARN_ULT := 4
const ALL_CONTROLS := LEARN_MOVE | LEARN_DASH | LEARN_ULT
const SAVED_OPTIONS := {
	"quality": QUALITY_KEYS, "window_mode": WINDOW_KEYS, "fps_limit": FPS_KEYS,
	"flash_intensity": FLASH_KEYS, "motion_intensity": MOTION_KEYS,
	"colorblind": COLORBLIND_KEYS, "haptic_strength": HAPTIC_KEYS,
	"hud_size": SIZE_KEYS, "joystick_size": SIZE_KEYS, "joystick_side": ["left", "right"],
}
var learned_controls := 0

var bloom := true
var shake := true
var damage_numbers := true
var important_damage_only := false
var quality := "balanced"
var hud_size := "normal"
var joystick_side := "left"
var one_handed := false
var joystick_size := "normal"
var window_mode := "windowed"
var vsync := true
var fps_limit := "unlimited"
var flash_intensity := "normal"
var motion_intensity := "normal"
var colorblind := "off"
var high_contrast := false
var focus_pause := true
var haptics := true
var haptic_strength := "normal"
var volumes := {"music": 100, "combat": 100, "warning": 100, "menu": 100}
var directional_audio := true
var warning_focus := true
var _audio_save: Timer
var save_failed := false
var restored_backup := false
var using_defaults := false
var _pending_promotion := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_audio_save = Timer.new()
	_audio_save.one_shot = true
	_audio_save.ignore_time_scale = true
	_audio_save.timeout.connect(save_settings)
	add_child(_audio_save)
	_apply_display()
	get_viewport().size_changed.connect(_update_display_bounds.bind(true))
	_update_display_bounds()
	if OS.has_feature("mobile"):
		# 180도 회전이나 시스템 바 변경은 화면 크기 변경 신호가 없을 수 있다.
		var timer := Timer.new()
		timer.ignore_time_scale = true
		timer.timeout.connect(_update_display_bounds)
		add_child(timer)
		timer.start(0.5)


func _update_display_bounds(resized := false) -> void:
	var viewport := get_viewport()
	var bounds := viewport.get_visible_rect()
	if not bounds.has_area():
		return
	# 세로 UI는 축소된 가로 기준 화면에서 다시 확대되므로 글꼴 해상도를 보존한다.
	var screen := viewport.get_screen_transform()
	var font_scale := 2.0 if bounds.size.y > bounds.size.x else 1.0
	var sampling := font_scale if screen.get_scale().x < font_scale else 0.0
	if viewport.oversampling_override != sampling:
		viewport.oversampling_override = sampling
	if OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area() and not is_zero_approx(screen.determinant()):
			var visible := bounds.intersection(screen.affine_inverse() * safe)
			if visible.has_area():
				bounds = visible
	if resized or display_bounds != bounds:
		display_bounds = bounds
		display_bounds_changed.emit()


func set_volume(group: String, value: int) -> void:
	if not volumes.has(group) or volumes[group] == value:
		return
	volumes[group] = clampi(value, 0, 100)
	audio_changed.emit()
	_audio_save.start(0.3)


func flush_audio_settings() -> void:
	if save_failed or (_audio_save != null and not _audio_save.is_stopped()):
		save_settings()


func learn_control(action: int) -> void:
	if (learned_controls & action) != 0:
		return
	learned_controls |= action
	save_settings()


func set_option(key: String, value: bool) -> void:
	match key:
		"guided_controls":
			learned_controls = 0 if value else ALL_CONTROLS
		"directional_audio":
			directional_audio = value
			audio_changed.emit()
		"warning_focus":
			warning_focus = value
			audio_changed.emit()
		"bloom":
			if bloom == value:
				return
			bloom = value
		"shake":
			if shake == value:
				return
			shake = value
		"damage_numbers":
			if damage_numbers == value:
				return
			damage_numbers = value
		"vsync":
			if vsync == value:
				return
			vsync = value
			_apply_display()
		"high_contrast":
			if high_contrast == value:
				return
			high_contrast = value
		"one_handed":
			if one_handed == value:
				return
			one_handed = value
		"focus_pause":
			if focus_pause == value:
				return
			focus_pause = value
		"haptics":
			if haptics == value:
				return
			haptics = value
		_:
			return
	save_settings()
	changed.emit()


func get_option(key: String) -> bool:
	match key:
		"guided_controls":
			return learned_controls != ALL_CONTROLS
		"directional_audio":
			return directional_audio
		"warning_focus":
			return warning_focus
		"bloom":
			return bloom
		"shake":
			return shake
		"damage_numbers":
			return damage_numbers
		"vsync":
			return vsync
		"high_contrast":
			return high_contrast
		"one_handed":
			return one_handed
		"focus_pause":
			return focus_pause
		"haptics":
			return haptics
	return true


func set_choice(key: String, value: String) -> void:
	match key:
		"damage_display":
			if value not in ["off", "important", "all"] or value == get_choice(key):
				return
			damage_numbers = value != "off"
			important_damage_only = value == "important"
		"quality":
			if not value in QUALITY_KEYS or quality == value:
				return
			quality = value
			if quality == "low":
				bloom = false
			elif quality == "high":
				bloom = true
		"hud_size":
			if not value in SIZE_KEYS or hud_size == value:
				return
			hud_size = value
		"joystick_side":
			if not value in ["left", "right"] or joystick_side == value:
				return
			joystick_side = value
		"joystick_size":
			if not value in SIZE_KEYS or joystick_size == value:
				return
			joystick_size = value
		"window_mode":
			if not value in WINDOW_KEYS or window_mode == value:
				return
			window_mode = value
			_apply_display()
		"fps_limit":
			if not value in FPS_KEYS or fps_limit == value:
				return
			fps_limit = value
			_apply_display()
		"flash_intensity":
			if not value in FLASH_KEYS or flash_intensity == value:
				return
			flash_intensity = value
		"motion_intensity":
			if not value in MOTION_KEYS or motion_intensity == value:
				return
			motion_intensity = value
		"colorblind":
			if not value in COLORBLIND_KEYS or colorblind == value:
				return
			colorblind = value
		"haptic_strength":
			if not value in HAPTIC_KEYS or haptic_strength == value:
				return
			haptic_strength = value
		_:
			return
	save_settings()
	changed.emit()


func get_choice(key: String) -> String:
	match key:
		"damage_display":
			if not damage_numbers:
				return "off"
			return "important" if important_damage_only else "all"
		"quality":
			return quality
		"hud_size":
			return hud_size
		"joystick_side":
			return joystick_side
		"joystick_size":
			return joystick_size
		"window_mode":
			return window_mode
		"fps_limit":
			return fps_limit
		"flash_intensity":
			return flash_intensity
		"motion_intensity":
			return motion_intensity
		"colorblind":
			return colorblind
		"haptic_strength":
			return haptic_strength
	return ""


func quality_index() -> int:
	return maxi(0, QUALITY_KEYS.find(quality))


func hud_scale_value() -> float:
	match hud_size:
		"small":
			return 0.9
		"large":
			return 1.12
	return 1.0


func joystick_scale_value() -> float:
	match joystick_size:
		"small":
			return 0.88
		"large":
			return 1.14
	return 1.0


func joystick_right() -> bool:
	return joystick_side == "right"


func fx_cap() -> int:
	var caps := [80, 160, 260]
	var cap: int = caps[quality_index()]
	if OS.has_feature("mobile"):
		cap = int(float(cap) * 0.7)
	return cap


func particle_scale() -> float:
	return [0.55, 0.85, 1.0][quality_index()]


func light_cap() -> int:
	return [2, 6, 14][quality_index()]


func damage_numbers_enabled() -> bool:
	return damage_numbers


func bloom_enabled() -> bool:
	return bloom


func bloom_quality() -> float:
	if OS.has_feature("mobile"):
		return 0.0
	return [0.35, 0.55, 1.0][quality_index()]


func decals_enabled() -> bool:
	return quality_index() > 0 and not OS.has_feature("mobile")


func enemy_cap(base: int) -> int:
	return int(float(base) * [0.7, 1.0, 1.0][quality_index()])


func flash_scale_value() -> float:
	match flash_intensity:
		"off":
			return 0.0
		"reduced":
			return 0.45
	return 1.0


func motion_scale_value() -> float:
	if not shake:
		return 0.0
	return animation_scale_value()


func animation_scale_value() -> float:
	match motion_intensity:
		"off":
			return 0.0
		"reduced":
			return 0.42
	return 1.0


func high_contrast_enabled() -> bool:
	return high_contrast


func colorblind_mode() -> String:
	return colorblind


func haptic_scale_value() -> float:
	if not haptics:
		return 0.0
	match haptic_strength:
		"weak":
			return 0.45
		"strong":
			return 1.3
	return 1.0


func toggle_fullscreen() -> void:
	if OS.has_feature("mobile"):
		return
	set_choice("window_mode", "windowed" if window_mode == "fullscreen" else "fullscreen")


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# 모바일 창과 시스템 표시 영역은 플랫폼에서 관리한다.
	if not OS.has_feature("mobile"):
		var mode := DisplayServer.WINDOW_MODE_WINDOWED
		if window_mode == "fullscreen":
			mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS,
				window_mode == "borderless")
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = 0 if fps_limit == "unlimited" else int(fps_limit)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


func save_settings() -> void:
	if _audio_save != null:
		_audio_save.stop()
	save_failed = not _store_settings(_settings_config())
	if not save_failed:
		restored_backup = false
		using_defaults = false
	save_status_changed.emit()


func _settings_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("format", "version", 1)
	for group in volumes:
		cfg.set_value("audio", group, volumes[group])
	cfg.set_value("audio", "directional", directional_audio)
	cfg.set_value("audio", "warning_focus", warning_focus)
	cfg.set_value("display", "bloom", bloom)
	cfg.set_value("display", "shake", shake)
	cfg.set_value("display", "damage_numbers", damage_numbers)
	cfg.set_value("display", "important_damage_only", important_damage_only)
	cfg.set_value("display", "quality", quality)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "fps_limit", fps_limit)
	cfg.set_value("display", "flash_intensity", flash_intensity)
	cfg.set_value("display", "motion_intensity", motion_intensity)
	cfg.set_value("display", "colorblind", colorblind)
	cfg.set_value("display", "high_contrast", high_contrast)
	cfg.set_value("display", "focus_pause", focus_pause)
	cfg.set_value("feedback", "haptics", haptics)
	cfg.set_value("feedback", "haptic_strength", haptic_strength)
	cfg.set_value("feedback", "learned_controls", learned_controls)
	cfg.set_value("ui", "hud_size", hud_size)
	cfg.set_value("touch", "joystick_side", joystick_side)
	cfg.set_value("touch", "one_handed", one_handed)
	cfg.set_value("touch", "joystick_size", joystick_size)
	cfg.set_value("complete", "version", 1)
	return cfg


func _read_settings(path: String, schema: ConfigFile) -> ConfigFile:
	if not FileAccess.file_exists(path):
		return null
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return null
	# 이전 버전의 설정은 빠진 항목에 기본값을 사용한다. 임시 파일은 완성된 새 형식만 읽는다.
	var current := cfg.has_section("format")
	if not current and (path == TEMP or cfg.has_section("complete")):
		return null
	var found := false
	for section in schema.get_sections():
		for key in schema.get_section_keys(section):
			if not cfg.has_section_key(section, key):
				if current:
					return null
				continue
			var value = cfg.get_value(section, key)
			if typeof(value) != typeof(schema.get_value(section, key)):
				return null
			if section in ["format", "complete"] and value != 1:
				return null
			# 잘못된 선택값을 기본값으로 바꾼 뒤 정상 백업을 덮어쓰지 않는다.
			if current:
				if SAVED_OPTIONS.has(key) and value not in SAVED_OPTIONS[key]:
					return null
				if section == "audio" and volumes.has(key) and (value < 0 or value > 100):
					return null
				if key == "learned_controls" and (value < 0 or value > ALL_CONTROLS):
					return null
			found = true
	return cfg if found else null


func _store_settings(cfg: ConfigFile) -> bool:
	# 복원한 유일한 사본을 원래 위치로 옮기지 못했다면 덮어쓰지 않는다.
	if _pending_promotion:
		if DirAccess.rename_absolute(TEMP, PATH) != OK:
			return false
		_pending_promotion = false
	# 먼저 새 파일을 끝까지 기록하고 정상 원본만 백업으로 교체한다.
	if cfg.save(TEMP) != OK:
		return false
	var written := _read_settings(TEMP, cfg)
	if written == null or written.encode_to_text() != cfg.encode_to_text():
		return false
	if _read_settings(PATH, cfg) != null and DirAccess.rename_absolute(PATH, BACKUP) != OK:
		return false
	return DirAccess.rename_absolute(TEMP, PATH) == OK


func load_settings() -> void:
	var schema := _settings_config()
	var cfg := _read_settings(PATH, schema)
	if cfg == null:
		# 백업 교체 직후 중단됐다면 완성된 최신 임시 파일을 먼저 복원한다.
		cfg = _read_settings(TEMP, schema)
		if cfg != null:
			# 다음 저장이 같은 임시 파일을 사용하기 전에 복구한 설정을 원래 위치로 옮긴다.
			_pending_promotion = DirAccess.rename_absolute(TEMP, PATH) != OK
			save_failed = _pending_promotion
		else:
			cfg = _read_settings(BACKUP, schema)
		restored_backup = cfg != null
	if cfg == null:
		using_defaults = FileAccess.file_exists(PATH) or FileAccess.file_exists(BACKUP) or FileAccess.file_exists(TEMP)
		return
	for group in volumes:
		volumes[group] = clampi(int(cfg.get_value("audio", group, 100)), 0, 100)
	directional_audio = bool(cfg.get_value("audio", "directional", true))
	warning_focus = bool(cfg.get_value("audio", "warning_focus", true))
	bloom = bool(cfg.get_value("display", "bloom", true))
	shake = bool(cfg.get_value("display", "shake", true))
	damage_numbers = bool(cfg.get_value("display", "damage_numbers", true))
	important_damage_only = bool(cfg.get_value("display", "important_damage_only", false))
	var loaded_quality := String(cfg.get_value("display", "quality", "balanced"))
	if loaded_quality in QUALITY_KEYS:
		quality = loaded_quality
	var loaded_hud := String(cfg.get_value("ui", "hud_size", "normal"))
	if loaded_hud in SIZE_KEYS:
		hud_size = loaded_hud
	one_handed = bool(cfg.get_value("touch", "one_handed", false))
	var loaded_side := String(cfg.get_value("touch", "joystick_side", "left"))
	if loaded_side in ["left", "right"]:
		joystick_side = loaded_side
	var loaded_touch := String(cfg.get_value("touch", "joystick_size", "normal"))
	if loaded_touch in SIZE_KEYS:
		joystick_size = loaded_touch
	var loaded_window := String(cfg.get_value("display", "window_mode", "windowed"))
	if loaded_window in WINDOW_KEYS:
		window_mode = loaded_window
	vsync = bool(cfg.get_value("display", "vsync", true))
	var loaded_fps := String(cfg.get_value("display", "fps_limit", "unlimited"))
	if loaded_fps in FPS_KEYS:
		fps_limit = loaded_fps
	var loaded_flash := String(cfg.get_value("display", "flash_intensity", "normal"))
	if loaded_flash in FLASH_KEYS:
		flash_intensity = loaded_flash
	var loaded_motion := String(cfg.get_value("display", "motion_intensity", "normal"))
	if loaded_motion in MOTION_KEYS:
		motion_intensity = loaded_motion
	var loaded_colorblind := String(cfg.get_value("display", "colorblind", "off"))
	if loaded_colorblind in COLORBLIND_KEYS:
		colorblind = loaded_colorblind
	high_contrast = bool(cfg.get_value("display", "high_contrast", false))
	focus_pause = bool(cfg.get_value("display", "focus_pause", true))
	haptics = bool(cfg.get_value("feedback", "haptics", true))
	var loaded_haptic := String(cfg.get_value("feedback", "haptic_strength", "normal"))
	learned_controls = int(cfg.get_value("feedback", "learned_controls", 0)) & ALL_CONTROLS
	if loaded_haptic in HAPTIC_KEYS:
		haptic_strength = loaded_haptic
	_apply_display()
