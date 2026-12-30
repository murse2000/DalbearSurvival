extends Control

## Reusable settings panel for the title and the pause menu.
## Lives above the screen it is opened from; works while the tree is paused.
## 화면, 조작, 소리, 접근성, 계정, 라이선스를 탭으로 나눈다.

signal closed

const LicenseReader := preload("res://scripts/ui/license_reader.gd")

const TABS := [
	{"id": "display", "label": "화면"},
	{"id": "controls", "label": "조작"},
	{"id": "audio", "label": "소리"},
	{"id": "access", "label": "접근성"},
	{"id": "account", "label": "계정"},
	{"id": "licenses", "label": "라이선스"},
]

const PAGES := {
	"display": [
		{"type": "choice", "key": "quality", "name": "그래픽 품질",
			"desc": "프레임과 연출 효과의 균형을 선택합니다.",
			"options": [
				{"value": "low", "label": "낮음"},
				{"value": "balanced", "label": "보통"},
				{"value": "high", "label": "고품질"},
			]},
		{"type": "choice", "key": "window_mode", "name": "창 모드",
			"desc": "창·테두리 없음·전체 화면을 즉시 적용합니다. F11로도 전환됩니다.",
			"options": [
				{"value": "windowed", "label": "창"},
				{"value": "borderless", "label": "테두리 없음"},
				{"value": "fullscreen", "label": "전체 화면"},
			]},
		{"type": "choice", "key": "fps_limit", "name": "FPS 제한",
			"desc": "프레임 상한을 제한해 발열과 전력 사용을 줄입니다.",
			"options": [
				{"value": "30", "label": "30"},
				{"value": "60", "label": "60"},
				{"value": "120", "label": "120"},
				{"value": "144", "label": "144"},
				{"value": "unlimited", "label": "무제한"},
			]},
		{"type": "toggle", "key": "vsync", "name": "수직 동기화",
			"desc": "화면 찢어짐을 줄입니다. 입력 지연이 느껴지면 끄세요."},
		{"type": "toggle", "key": "bloom", "name": "블룸 (빛 번짐)",
			"desc": "밝은 빛과 달빛의 번짐 효과를 켜거나 끕니다."},
		{"type": "choice", "key": "hud_size", "name": "인게임 HUD 크기",
			"desc": "타이머·체력·스킬 UI를 확대하거나 줄입니다.",
			"options": [
				{"value": "small", "label": "작게"},
				{"value": "normal", "label": "보통"},
				{"value": "large", "label": "크게"},
			]},
	],
	"controls": [
		{"type": "toggle", "key": "guided_controls", "name": "전투 조작 배우기",
			"desc": "이동·대시·궁극기를 사용하면 안내가 끝납니다. 다시 켜면 처음부터 안내합니다."},
		{"type": "toggle", "key": "haptics", "name": "진동 피드백",
			"desc": "스마트폰과 연결된 게임패드에 상황별 진동을 전달합니다."},
		{"type": "choice", "key": "haptic_strength", "name": "진동 세기",
			"desc": "피격·보스·궁극기 진동의 강도를 조절합니다.",
			"options": [
				{"value": "weak", "label": "약하게"},
				{"value": "normal", "label": "보통"},
				{"value": "strong", "label": "강하게"},
			]},
		{"type": "choice", "key": "joystick_side", "name": "조이스틱 위치",
			"desc": "왼손/오른손잡이에 맞춰 이동 버튼을 바꿉니다.",
			"options": [
				{"value": "left", "label": "왼쪽"},
				{"value": "right", "label": "오른쪽"},
			]},
		{"type": "toggle", "key": "one_handed", "name": "한 손 조작",
			"desc": "기술 버튼을 한쪽에 모읍니다. 대시를 짧게 끌면 그 방향으로 돌진합니다."},
		{"type": "choice", "key": "joystick_size", "name": "조이스틱 크기",
			"desc": "이동 조이스틱과 대시·궁극기 버튼 크기를 조절합니다.",
			"options": [
				{"value": "small", "label": "작게"},
				{"value": "normal", "label": "보통"},
				{"value": "large", "label": "크게"},
			]},
		{"type": "toggle", "key": "focus_pause", "name": "포커스 상실 시 일시정지",
			"desc": "다른 창으로 전환해도 전투가 계속되지 않도록 합니다."},
	],
	"access": [
		{"type": "choice", "key": "flash_intensity", "name": "화면 플래시",
			"desc": "폭발·보스 연출의 섬광 강도를 줄이거나 끕니다.",
			"options": [
				{"value": "off", "label": "끔"},
				{"value": "reduced", "label": "약하게"},
				{"value": "normal", "label": "보통"},
			]},
		{"type": "choice", "key": "motion_intensity", "name": "모션 강도",
			"desc": "달곰의 움직임과 잔상, 화면 흔들림·충격 줌·속도선의 강도를 조절합니다.",
			"options": [
				{"value": "off", "label": "끔"},
				{"value": "reduced", "label": "약하게"},
				{"value": "normal", "label": "보통"},
			]},
		{"type": "choice", "key": "colorblind", "name": "색약 팔레트",
			"desc": "적 탄막의 산성/일반 색을 구분하기 쉬운 색으로 바꿉니다.",
			"options": [
				{"value": "off", "label": "기본"},
				{"value": "deuteranopia", "label": "녹색약"},
				{"value": "protanopia", "label": "적색약"},
				{"value": "tritanopia", "label": "청색약"},
			]},
		{"type": "toggle", "key": "high_contrast", "name": "고대비 달곰과 탄막",
			"desc": "■ 몸 중심 · ◆ 돌진 시 발 위치 · 빈 표시는 무적 · 짧은 호는 탄환 방향"},
		{"type": "toggle", "key": "shake", "name": "화면 흔들림 사용",
			"desc": "모션 강도와 별개로 카메라 흔들림을 완전히 끕니다."},
		{"type": "choice", "key": "damage_display", "name": "피해 숫자",
			"desc": "중요 피해는 받은 피해와 치명타, 보스·중간 보스에게 준 피해만 표시합니다.",
			"options": [
				{"value": "off", "label": "끔"},
				{"value": "important", "label": "중요 피해"},
				{"value": "all", "label": "전체"},
			]},
	],
}

var _buttons := {}
var _choice_buttons := {}
var _tab_buttons := {}
var _close_button: Button
var _footer_note: Label
var _save_note: Label
var _retry_save: Button
var _panel: Panel
var _return_focus: Control
var _background_focus := {}
var _page_root: Control
var _reader: LicenseReader
var _reading_position := 0
var _account_status: Label
var _account_message: Label
var _account_buttons := {}
var _restore_requested := false
var _confirm_restore := false
var _upload_preview := {}
const RESTORE_FIELDS := ["최고 생존", "최고 레벨", "다이아", "달빛 조각", "전체 장비", "전설 장비", "전설 보장 진행"]
var _comparison: Array[Dictionary] = []
var _portrait := false
var _panel_w := 700.0
var _panel_h := 720.0
var _action_h := 52.0
var _tab := "display"
var _preview_cue := "자폭"
var _preview_timer: Timer
var _preview_group := ""
var _dragging_volume := false


func _is_portrait() -> bool:
	var size := get_viewport_rect().size
	return size.y > size.x


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 200
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_portrait = _is_portrait()
	_build()
	PlayGames.status_changed.connect(_on_play_games_status)
	PlayGames.sign_in_changed.connect(_on_play_games_sign_in)
	PlayGames.cloud_saved.connect(_on_play_games_cloud_saved)
	PlayGames.cloud_loaded.connect(_on_play_games_cloud_loaded)
	Settings.display_bounds_changed.connect(_on_viewport_resized)
	Settings.save_status_changed.connect(_refresh_save_status)
	Settings.save_status_changed.connect(_update_tab_styles)


func _on_viewport_resized() -> void:
	if _is_portrait() == _portrait:
		_fit_panel()
		return
	# 가로와 세로에서 같은 순서로 생성되는 항목만 복원한다.
	var focus := get_viewport().gui_get_focus_owner()
	var page_index := focus.get_index() if focus != null and focus.get_parent() == _page_root else -1
	var tab_id = _tab_buttons.find_key(focus)
	_remember_license_position()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_buttons.clear()
	_choice_buttons.clear()
	_tab_buttons.clear()
	_portrait = _is_portrait()
	_build()
	_sync()
	if not visible or not _comparison.is_empty():
		return
	if tab_id != null:
		_tab_buttons[tab_id].grab_focus()
	elif page_index >= 0 and page_index < _page_root.get_child_count():
		var item := _page_root.get_child(page_index) as Control
		if item != null and item.focus_mode != Control.FOCUS_NONE and not (item is Button and item.disabled):
			item.grab_focus()
		else:
			_close_button.grab_focus()
	else:
		_close_button.grab_focus()


func _fit_panel() -> void:
	var vp := Settings.display_bounds.size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var fit := minf(vp.x / (_panel_w + 24.0), vp.y / (_panel_h + 24.0))
	_panel.scale = Vector2.ONE * fit
	_panel.position = Settings.display_bounds.position + (vp - _panel.size * _panel.scale) * 0.5


func _build() -> void:
	_panel_w = 680.0 if _portrait else 720.0
	_panel_h = 960.0 if _portrait else 720.0
	_action_h = 72.0 if _portrait else 52.0

	var dim := UIKit.dimmer(0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := UIKit.panel(Color(0.047, 0.075, 0.114, 0.99),
		UIKit.GOLD.darkened(0.35), 3, 0)
	panel.size = Vector2(_panel_w, _panel_h)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	_panel = panel
	_fit_panel()

	var title := UIKit.label("설정", 44 if _portrait else 42, UIKit.GOLD, 7)
	title.position = Vector2(28, 14)
	title.size = Vector2(_panel_w - 56, 54)
	panel.add_child(title)

	_save_note = UIKit.label("", 16, UIKit.MINT)
	_save_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_save_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIKit.place(_save_note, 148, 12, _panel_w - 176, 48)
	panel.add_child(_save_note)
	_retry_save = UIKit.button("다시 저장", Vector2(134, 48))
	_retry_save.position = Vector2(_panel_w - 162, 12)
	_retry_save.add_theme_font_size_override("font_size", 18)
	_retry_save.pressed.connect(_retry_settings_save)
	panel.add_child(_retry_save)
	_refresh_save_status(false)

	var sub := UIKit.label("화면 · 조작 · 소리 · 접근성 · 계정 · 크레딧과 라이선스", 14, UIKit.MUTED)
	sub.position = Vector2(30, 66 if _portrait else 62)
	sub.size = Vector2(_panel_w - 60, 24)
	panel.add_child(sub)

	var line := ColorRect.new()
	line.color = Color(0.85, 0.68, 0.35, 0.32)
	line.position = Vector2(28, 94 if _portrait else 90)
	line.size = Vector2(_panel_w - 56, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(line)

	var tab_y := 106.0 if _portrait else 98.0
	var gap := 8.0
	var tab_w := (_panel_w - 56.0 - gap * (TABS.size() - 1)) / TABS.size()
	for i in TABS.size():
		var tab: Dictionary = TABS[i]
		var tid := String(tab["id"])
		var button := UIKit.button(String(tab["label"]), Vector2(tab_w, _action_h))
		button.position = Vector2(28.0 + float(i) * (tab_w + gap), tab_y)
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 19 if _portrait else 18)
		button.pressed.connect(_switch_tab.bind(tid))
		panel.add_child(button)
		_tab_buttons[tid] = button

	_page_root = Control.new()
	_page_root.position = Vector2(0, 192 if _portrait else 158)
	var close_y := _panel_h - 44.0 - _action_h
	_page_root.size = Vector2(_panel_w, close_y - _page_root.position.y - 6.0)
	panel.add_child(_page_root)

	_close_button = UIKit.button("닫기", Vector2(220, _action_h))
	_close_button.position = Vector2((_panel_w - 220) * 0.5, close_y)
	_close_button.add_theme_font_size_override("font_size", 22 if _portrait else 20)
	_close_button.add_theme_stylebox_override("focus",
		UIKit.style(Color(0, 0, 0, 0), UIKit.GOLD, 2, 0))
	_close_button.pressed.connect(close)
	panel.add_child(_close_button)

	_footer_note = UIKit.label("", 12, UIKit.MUTED)
	_footer_note.position = Vector2(0, _panel_h - 38.0)
	_footer_note.size = Vector2(_panel_w, 20)
	_footer_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_footer_note)

	_build_page()


func _remember_license_position() -> void:
	if is_instance_valid(_reader):
		_reading_position = _reader.reading_position()
		_reader = null


func _build_page() -> void:
	_remember_license_position()
	Audio.stop_warning_preview()
	for child in _page_root.get_children():
		_page_root.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_choice_buttons.clear()
	_account_buttons.clear()
	_account_status = null
	_account_message = null
	if _tab == "audio":
		_build_audio_page()
		_update_tab_styles()
		return
	if _tab == "licenses":
		_reader = LicenseReader.new()
		_reader.build(_page_root, _reading_position, _close_button)
		_update_tab_styles()
		return
	if _tab == "account":
		_build_account_page()
		_update_tab_styles()
		return
	var rows: Array = PAGES.get(_tab, [])
	if _tab == "display" and OS.has_feature("mobile"):
		rows = rows.filter(func(row): return row["key"] not in ["window_mode", "bloom"])
	var row_h := 90.0 if _portrait else 70.0
	if _tab == "controls" and not _portrait:
		row_h = 65.0
	for i in rows.size():
		var row: Dictionary = rows[i]
		if String(row["type"]) == "choice":
			_make_choice_row(_page_root, row, float(i) * row_h)
		else:
			_make_toggle_row(_page_root, row, float(i) * row_h)
	if _tab != "controls":
		_add_input_hint(_page_root, float(rows.size()) * row_h + 8.0)
	_update_tab_styles()
	_sync()


func _build_audio_page() -> void:
	_dragging_volume = false
	_preview_timer = Timer.new()
	_preview_timer.one_shot = true
	_preview_timer.ignore_time_scale = true
	_preview_timer.timeout.connect(func(): _play_volume_sample(_preview_group))
	_page_root.add_child(_preview_timer)
	var names := {"music": "배경 음악", "combat": "전투 효과음", "warning": "위험 알림", "menu": "메뉴 효과음"}
	var step_y := 90.0 if _portrait else 65.0
	var y := 4.0
	var warning_slider: HSlider
	for group in names:
		var label := UIKit.label(names[group], 20, UIKit.CREAM)
		label.position = Vector2(30, y + (_action_h - 28) * 0.5)
		_page_root.add_child(label)
		var value := UIKit.label("%d%%" % Settings.volumes[group], 19, UIKit.MINT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.position = Vector2(_panel_w - 106, y + (_action_h - 28) * 0.5)
		value.size = Vector2(76, 28)
		_page_root.add_child(value)
		var slider := HSlider.new()
		if group == "warning":
			warning_slider = slider
		slider.position = Vector2(180, y)
		slider.size = Vector2(_panel_w - 300, _action_h)
		slider.step = 1
		slider.value = Settings.volumes[group]
		slider.add_theme_stylebox_override("slider", UIKit.style(UIKit.BORDER, UIKit.BORDER, 0, 5, 5))
		slider.add_theme_stylebox_override("grabber_area", UIKit.style(UIKit.MINT, UIKit.MINT, 0, 5, 5))
		slider.add_theme_stylebox_override("grabber_area_highlight", UIKit.style(UIKit.GOLD, UIKit.GOLD, 0, 5, 5))
		slider.value_changed.connect(_on_volume_changed.bind(group, value))
		slider.drag_started.connect(func():
			_dragging_volume = true
			_preview_timer.stop()
		)
		slider.drag_ended.connect(func(changed: bool):
			_dragging_volume = false
			if changed:
				_play_volume_sample(group)
		)
		_page_root.add_child(slider)
		y += step_y
	_make_toggle_row(_page_root, {"key": "directional_audio", "name": "위험 방향 알림",
		"desc": "경고와 피격, 적의 발사·돌진음을 좌우로 구분합니다. 끄면 중앙에서 들립니다."}, y)
	y += step_y
	_make_toggle_row(_page_root, {"key": "warning_focus", "name": "위험 알림 강조",
		"desc": "경고·피격 시 음악과 일반 전투음을 낮추고 보스 경고를 우선합니다."}, y)
	y += step_y
	var previous := UIKit.button("‹", Vector2(_action_h, _action_h))
	previous.position = Vector2(30, y)
	previous.focus_mode = Control.FOCUS_ALL
	previous.tooltip_text = "이전 경고음"
	_page_root.add_child(previous)
	var selector := UIKit.button("%s  ›" % _preview_cue, Vector2(138, _action_h))
	selector.position = Vector2(38 + _action_h, y)
	selector.focus_mode = Control.FOCUS_ALL
	selector.tooltip_text = "다음 경고음"
	selector.add_theme_font_size_override("font_size", 18)
	var refresh_buttons: Array[Callable] = []
	var change_cue := func(step: int):
		_preview_timer.stop()
		var cues := Audio.WARNING_CUES.keys()
		_preview_cue = cues[posmod(cues.find(_preview_cue) + step, cues.size())]
		selector.text = "%s  ›" % _preview_cue
		for update in refresh_buttons:
			update.call(null)
		_preview_warning(0.0)
	previous.pressed.connect(change_cue.bind(-1))
	selector.pressed.connect(change_cue.bind(1))
	_page_root.add_child(selector)
	var preview_x := selector.position.x + selector.custom_minimum_size.x + 10.0
	var width := (_panel_w - preview_x - 50.0) / 3.0
	var directional: Button = _buttons["directional_audio"]
	for i in 3:
		var preview := UIKit.button(["왼쪽 듣기", "중앙 듣기", "오른쪽 듣기"][i], Vector2(width, _action_h))
		preview.position = Vector2(preview_x + i * (width + 10.0), y)
		preview.focus_mode = Control.FOCUS_ALL
		preview.add_theme_font_size_override("font_size", 18)
		var refresh := func(_value):
			var centered: bool = Audio.WARNING_CUES[_preview_cue][0] == "warn_heart"
			preview.disabled = warning_slider.value == 0.0 or (i != 1 and (centered or not directional.button_pressed))
		refresh_buttons.append(refresh)
		warning_slider.value_changed.connect(refresh)
		directional.toggled.connect(refresh)
		refresh.call(null)
		preview.pressed.connect(_preview_warning.bind((i - 1) * 150.0))
		_page_root.add_child(preview)


func _preview_warning(offset: float) -> void:
	Audio.play_cue(_preview_cue, offset, false, true)


func _on_volume_changed(amount: float, group: String, label: Label) -> void:
	if not Settings.save_failed and Settings.volumes[group] != roundi(amount):
		_save_note.text = "음량 저장 대기 중"
	Settings.set_volume(group, roundi(amount))
	label.text = "%d%%" % roundi(amount)
	# 방향키나 스틱을 길게 누르면 마지막 음량만 한 번 들려준다.
	if not _dragging_volume:
		_preview_group = group
		_preview_timer.start(0.22)


func _play_volume_sample(group: String) -> void:
	if not visible or _tab != "audio" or Settings.volumes[group] == 0:
		return
	match group:
		"combat":
			Audio.play("dash", 1.0, -5.0)
		"warning":
			_preview_warning(0.0)
		"menu":
			Audio.play("click", 1.0, -3.0)


func _build_account_page() -> void:
	if not _upload_preview.is_empty():
		var save_data: ConfigFile = _upload_preview.save
		var gear := _gear_counts(save_data.get_value("equipment", "inventory", false))
		var equipment := "장비 기록 없음" if gear.x < 0 else "장비 %d개 · 전설 %d개" % [gear.x, gear.y]
		var run := _run_summary(_upload_preview.get("run"))
		if run.is_empty():
			run = "이어할 전투 없음 · 계정에 남아 있는 전투도 삭제됩니다."
		if not _upload_preview.run_notice.is_empty():
			run = String(_upload_preview.run_notice) + "\n" + run
		var summary := "%s\n기기 기록으로 클라우드에 저장할까요?\n\n%s · 다이아 %s\n%s" % [
			PlayGames.status_text(), equipment, save_data.get_value("gacha", "diamonds", "기록 없음"), run]
		summary += "\n\n계정의 기록은 기기 기록으로 교체되며 합쳐지지 않습니다."
		summary += "\n저장에 성공하면 자동 업로드가 재개됩니다." if _upload_preview.run_notice.is_empty() else "\n전투 파일 문제가 남아 있으면 자동 업로드는 다시 보류됩니다."
		var notice := UIKit.label(summary, 17, UIKit.CREAM)
		notice.position = Vector2(30, 16)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.size = Vector2(_panel_w - 60, 270)
		_page_root.add_child(notice)
		var cancel := UIKit.button("취소", Vector2(220, _action_h))
		cancel.position = Vector2(30, 300)
		cancel.pressed.connect(_finish_upload_prompt.bind(false))
		_page_root.add_child(cancel)
		cancel.grab_focus()
		var upload := UIKit.button("기기 기록으로 저장", Vector2(300, _action_h))
		upload.position = Vector2(_panel_w - 330, 300)
		if not _upload_preview.run_notice.is_empty():
			upload.text = "백업으로 저장" if _upload_preview.get("run") != null and _upload_preview.run.has_section("meta") else "전투 없이 저장"
		upload.pressed.connect(_finish_upload_prompt.bind(true))
		_page_root.add_child(upload)
		return
	if not _comparison.is_empty():
		if _confirm_restore:
			_build_restore_confirmation()
		else:
			_build_restore_comparison()
		return
	var status := UIKit.label(PlayGames.status_text(), 18, UIKit.CREAM)
	status.position = Vector2(30, 6)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.size = Vector2(_panel_w - 60, 46)
	_page_root.add_child(status)
	_account_status = status

	var intro := UIKit.label(
		"Android에서 로그인하면 기기와 계정의 진행 기록을 비교할 수 있습니다.",
		14, UIKit.MUTED)
	intro.position = Vector2(30, 54)
	intro.size = Vector2(_panel_w - 60, 24)
	_page_root.add_child(intro)

	var cell := Vector2((_panel_w - 72) * 0.5, _action_h)
	var right := 42.0 + cell.x
	var cloud_y := 88.0 + _action_h + 12.0
	var note_y := cloud_y + _action_h + 12.0
	var account_y := note_y + 82.0
	var sign_in := UIKit.button("Google Play Games 로그인", cell)
	sign_in.position = Vector2(30, 88)
	sign_in.add_theme_font_size_override("font_size", 18)
	sign_in.pressed.connect(_on_play_games_sign_in_pressed)
	_page_root.add_child(sign_in)
	_account_buttons["sign_in"] = sign_in

	var sync := UIKit.button("업적·순위 동기화", cell)
	sync.position = Vector2(right, 88)
	sync.add_theme_font_size_override("font_size", 18)
	sync.pressed.connect(_on_play_games_sync_pressed)
	_page_root.add_child(sync)
	_account_buttons["sync"] = sync

	var save := UIKit.button("클라우드 저장", cell)
	save.position = Vector2(30, cloud_y)
	save.add_theme_font_size_override("font_size", 18)
	save.pressed.connect(_on_play_games_save_pressed)
	_page_root.add_child(save)
	_account_buttons["save"] = save

	var load := UIKit.button("클라우드 기록 비교", cell)
	load.position = Vector2(right, cloud_y)
	load.add_theme_font_size_override("font_size", 18)
	load.pressed.connect(_on_play_games_load_pressed)
	_page_root.add_child(load)
	_account_buttons["load"] = load

	var note := UIKit.label("", 14, UIKit.MUTED)
	note.name = "CloudSaveNote"
	note.position = Vector2(30, note_y)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size = Vector2(_panel_w - 60, 44)
	_page_root.add_child(note)

	var switch_note := UIKit.label("계정 전환: Play Games 앱 → 프로필 → 계정 선택", 14, UIKit.MUTED)
	switch_note.position = Vector2(30, note_y + 48)
	switch_note.size = Vector2(_panel_w - 60, 24)
	_page_root.add_child(switch_note)

	var switch_app := UIKit.button("Play Games 앱 열기", cell)
	switch_app.position = Vector2(30, account_y)
	switch_app.add_theme_font_size_override("font_size", 18)
	switch_app.pressed.connect(_on_play_games_open_app_pressed)
	_page_root.add_child(switch_app)
	_account_buttons["open_app"] = switch_app

	var refresh := UIKit.button("로그인 상태 확인", cell)
	refresh.position = Vector2(right, account_y)
	refresh.add_theme_font_size_override("font_size", 18)
	refresh.pressed.connect(_on_play_games_refresh_pressed)
	_page_root.add_child(refresh)
	_account_buttons["refresh"] = refresh

	_account_message = UIKit.label("", 13, UIKit.MINT)
	_account_message.position = Vector2(30, account_y + _action_h + 12)
	_account_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_account_message.size = Vector2(_panel_w - 60, 72)
	_page_root.add_child(_account_message)
	_sync_account()


func _sync_account() -> void:
	if _account_status == null:
		return
	_account_status.text = PlayGames.status_text()
	var note := _page_root.get_node("CloudSaveNote") as Label
	var pending := PlayGames.is_signed_in() and PlayGames.automatic_upload_held()
	note.text = "자동 업로드 보류 · 기존 기록은 먼저 비교하세요. 복원 또는 직접 저장 후 자동 저장됩니다." if pending else "로그인 및 기록 선택 후 자동 저장 · 전투 종료, 앱 전환, 진행 변경 후"
	note.add_theme_color_override("font_color", UIKit.GOLD_L if pending else UIKit.MUTED)
	var request := PlayGames.cloud_request_status()
	if not request.is_empty():
		note.text = request
		note.add_theme_color_override("font_color", UIKit.GOLD_L)
	var busy := _restore_requested or not request.is_empty()
	var signed := PlayGames.is_signed_in()
	var sign_in: Button = _account_buttons.get("sign_in")
	if sign_in != null:
		sign_in.disabled = not PlayGames.is_available() or signed
		sign_in.text = "로그인됨" if signed else "Google Play Games 로그인"
	for key in ["sync", "save"]:
		var button: Button = _account_buttons.get(key)
		if button != null:
			button.disabled = not signed or (key == "save" and busy)
	var load: Button = _account_buttons.get("load")
	if load != null:
		load.disabled = not signed or Game.running or busy
	var open_app: Button = _account_buttons.get("open_app")
	if open_app != null:
		open_app.disabled = not PlayGames.is_available()
	var refresh: Button = _account_buttons.get("refresh")
	if refresh != null:
		refresh.disabled = not PlayGames.is_available()
	if not signed and not PlayGames.last_error.is_empty() and _account_message != null:
		_account_message.text = PlayGames.last_error
		_account_message.add_theme_color_override("font_color", UIKit.CORAL)
	elif signed and _account_message != null and _account_message.text.begins_with("로그인에 실패"):
		_account_message.text = ""
		_account_message.add_theme_color_override("font_color", UIKit.MINT)


func _on_play_games_status() -> void:
	if not _upload_preview.is_empty() and not PlayGames.is_signed_in():
		_finish_upload_prompt(false)
	if _tab == "account":
		_sync_account()


func _on_play_games_sign_in(signed: bool, _name: String) -> void:
	if not _upload_preview.is_empty():
		_finish_upload_prompt(false)
	if not signed and _restore_requested:
		_dismiss_restore()
	if _tab == "account":
		_sync_account()
		if not signed and not PlayGames.last_error.is_empty() and _account_message != null:
			_account_message.text = PlayGames.last_error
			_account_message.add_theme_color_override("font_color", UIKit.CORAL)
		elif signed and _account_message != null:
			_account_message.text = "이 기기에서 이어갈 기록을 선택해 주세요. 기존 기록이 있다면 먼저 클라우드 기록을 비교하세요." if PlayGames.automatic_upload_held() else "로그인되었습니다. 클라우드 저장을 사용할 수 있습니다."
			_account_message.add_theme_color_override("font_color", UIKit.MINT)


func _on_play_games_cloud_saved(ok: bool, message: String) -> void:
	if _account_message != null:
		_sync_account()
		_account_message.text = message
		_account_message.add_theme_color_override("font_color", UIKit.MINT if ok else UIKit.CORAL)


func _on_play_games_cloud_loaded(ok: bool, message: String) -> void:
	if _restore_requested:
		_restore_requested = false
		_confirm_restore = false
		_comparison.clear()
		_build_page()
	if _account_message != null:
		_account_message.text = message
		_account_message.add_theme_color_override("font_color", UIKit.MINT if ok else UIKit.CORAL)


func _on_play_games_sign_in_pressed() -> void:
	PlayGames.sign_in()
	Audio.play_click()


func _on_play_games_open_app_pressed() -> void:
	var opened := PlayGames.open_play_games_app()
	if _account_message != null:
		_account_message.text = "Play Games 앱에서 프로필을 바꾼 뒤 DALBEAR를 다시 실행하세요." if opened \
			else "Play Games 앱을 열지 못했습니다. 기기의 Play Games 앱에서 계정을 전환해 주세요."
		_account_message.add_theme_color_override("font_color", UIKit.MINT if opened else UIKit.CORAL)
	Audio.play_click()


func _on_play_games_refresh_pressed() -> void:
	PlayGames.refresh_account()
	if _account_message != null:
		_account_message.text = "로그인 상태를 다시 확인하는 중입니다."
		_account_message.add_theme_color_override("font_color", UIKit.MUTED)
	Audio.play_click()


func _on_play_games_sync_pressed() -> void:
	_account_message.text = PlayGames.sync_pending()
	_account_message.add_theme_color_override("font_color", UIKit.CREAM)
	Audio.play_click()


func _on_play_games_save_pressed() -> void:
	_upload_preview = PlayGames.prepare_manual_upload()
	if _upload_preview.is_empty():
		_account_message.text = "저장할 계정과 기기 기록을 확인할 수 없습니다. 기기 저장을 마친 뒤 다시 시도해 주세요."
		_account_message.add_theme_color_override("font_color", UIKit.CORAL)
		return
	_build_page()
	Audio.play_click()


func _finish_upload_prompt(confirmed: bool) -> void:
	if _upload_preview.is_empty():
		return
	var preview := _upload_preview
	_upload_preview = {}
	_build_page()
	_account_buttons["save"].grab_focus()
	if confirmed:
		PlayGames.save_cloud(false, preview)
	Audio.play_click()


func _on_play_games_load_pressed() -> void:
	_restore_requested = true
	_account_message.text = ""
	_sync_account()
	PlayGames.load_cloud(_show_restore_comparison)
	_sync_account()
	Audio.play_click()


func _run_summary(run: ConfigFile) -> String:
	if run == null or not run.has_section("meta"):
		return ""
	var stage := GameData.stage(String(run.get_value("meta", "stage", "")))
	var mode := String(run.get_value("meta", "mode", "campaign"))
	var label := "일일" if mode == "daily" else ("무한" if mode == "endless" else "캠페인")
	if mode == "daily":
		var daily = run.get_value("meta", "daily_info", {})
		if daily is Dictionary and daily.get("date") is String:
			label += " " + daily["date"].left(10)
	var difficulty := GameData.difficulty(String(run.get_value("meta", "difficulty", "normal")))
	var id := String(run.get_value("meta", "selected_character", ""))
	var hero := CharacterData.display_name(id) if CharacterData.CHARACTERS.has(id) else "달곰 기록 없음"
	return "%s · %s\n%s %s · %s\nLv.%d · %s" % [label, hero, stage["stage_label"], stage["short"],
		difficulty["name"], maxi(1, int(run.get_value("meta", "level", 1))),
		GameData.format_time(float(run.get_value("meta", "time", 0)))]


func _gear_counts(items: Variant) -> Vector2i:
	if not items is Array:
		return Vector2i(-1, -1)
	var counts := Vector2i.ZERO
	for item in items:
		# 복원할 때 제외되는 슬롯은 비교 수량에서도 빼고 전설 장비를 따로 센다.
		if not item is Dictionary or not EquipmentData.ITEM_SLOT_LABELS.has(item.get("slot", "")):
			continue
		counts.x += 1
		if EquipmentData.is_legendary(item):
			counts.y += 1
	return counts


func _show_restore_comparison(record: Dictionary, local_run: ConfigFile, save: ConfigFile, run: ConfigFile) -> void:
	# 이전 형식에 없는 보유량은 0으로 단정하지 않는다.
	var local_gear := _gear_counts(Game.inventory)
	var cloud_gear := _gear_counts(save.get_value("equipment", "inventory", false))
	_comparison.assign([{
		"최고 생존": int(record.best_time), "최고 레벨": int(record.best_level),
		"다이아": Game.diamonds, "달빛 조각": Game.shards,
		"전체 장비": local_gear.x, "전설 장비": local_gear.y,
		"전설 보장 진행": Game.gacha_pity, "run": _run_summary(local_run),
	}, {
		"최고 생존": int(save.get_value("record", "best_time", 0)),
		"최고 레벨": int(save.get_value("record", "best_level", 0)),
		"다이아": save.get_value("gacha", "diamonds", -1),
		"달빛 조각": save.get_value("equipment", "shards", -1),
		"전체 장비": cloud_gear.x, "전설 장비": cloud_gear.y,
		"전설 보장 진행": save.get_value("gacha", "pity", -1), "run": _run_summary(run),
	}])
	_build_page()


func _restore_value(key: String, amount: int) -> String:
	if amount < 0:
		return "기록 없음"
	if key == "최고 생존":
		return GameData.format_time(amount)
	if key == "전설 보장 진행":
		return "%d / %d" % [amount, EquipmentData.GACHA_PITY_LIMIT]
	return str(amount)


func _build_restore_comparison() -> void:
	var width := (_panel_w - 76.0) * 0.5
	for i in 2:
		var x := 30.0 + i * (width + 16.0)
		var accent := UIKit.MINT if i == 0 else UIKit.GOLD
		var card := UIKit.panel(Color(0.07, 0.11, 0.16), accent.darkened(0.4), 2, 0)
		card.position = Vector2(x, 14)
		card.size = Vector2(width, 266)
		_page_root.add_child(card)
		var heading := UIKit.label("이 기기" if i == 0 else "클라우드", 20, accent)
		heading.position = Vector2(18, 7)
		card.add_child(heading)
		var y := 36
		for key in RESTORE_FIELDS:
			var amount := int(_comparison[i][key])
			var value := _restore_value(key, amount)
			var lower := i == 1 and amount < int(_comparison[0][key])
			var line := UIKit.label("%s  %s%s" % [key, value, " ↓" if lower and amount >= 0 else ""], 15, UIKit.CORAL if lower else UIKit.CREAM)
			line.position = Vector2(18, y)
			card.add_child(line)
			y += 22
		var run_text := String(_comparison[i]["run"])
		var summary := UIKit.label("이어할 전투 없음" if run_text.is_empty() else run_text, 15, accent)
		summary.position = Vector2(18, y + 4)
		card.add_child(summary)
		var action := UIKit.button("기기 기록 유지" if i == 0 else "복원 내용 확인", Vector2(width, _action_h))
		action.position = Vector2(x, 384 if _portrait else 364)
		_page_root.add_child(action)
		if i == 0:
			action.pressed.connect(_dismiss_restore)
			action.grab_focus()
		else:
			action.pressed.connect(_set_restore_confirmation.bind(true))
	var notice := "복원 시 기기 설정과 진행 기록이 교체됩니다. ↓ 표시는 줄어드는 항목입니다.\n기기 기록을 유지하면 직접 저장하거나 복원할 때까지 자동 업로드를 보류합니다."
	if not _comparison[0]["run"].is_empty():
		notice += "\n기기의 이어하기 기록이 삭제됩니다." if _comparison[1]["run"].is_empty() else "\n기기의 이어하기 기록도 클라우드 전투로 교체됩니다."
	var warning := UIKit.label(notice, 15, UIKit.CORAL)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.size = Vector2(_panel_w - 60, 70)
	warning.position = Vector2(30, 288)
	_page_root.add_child(warning)


func _set_restore_confirmation(active: bool) -> void:
	if not _restore_requested or _comparison.is_empty():
		return
	_confirm_restore = active
	_build_page()
	Audio.play_click()


func _build_restore_confirmation() -> void:
	var title := UIKit.label("클라우드 기록으로 교체할까요?", 24, UIKit.GOLD)
	title.position = Vector2(30, 10)
	_page_root.add_child(title)
	var detail := UIKit.label("기기와 클라우드의 장비와 재화는 합쳐지지 않습니다.", 16, UIKit.CREAM)
	detail.position = Vector2(30, 50)
	_page_root.add_child(detail)
	var changes := PackedStringArray()
	for key in RESTORE_FIELDS:
		var before := int(_comparison[0][key])
		var after := int(_comparison[1][key])
		if after < before:
			changes.append("%s    %s → %s" % [key, _restore_value(key, before), _restore_value(key, after)])
	if not _comparison[0]["run"].is_empty():
		changes.append("기기의 이어하기 기록이 삭제됩니다." if _comparison[1]["run"].is_empty() else "기기의 이어하기 기록이 클라우드 전투로 교체됩니다.")
	if changes.is_empty():
		changes.append("표시된 수치가 줄지 않아도 장비 구성과 진행 기록은 교체됩니다.")
	var warning := UIKit.label("\n".join(changes), 16, UIKit.CORAL)
	warning.position = Vector2(30, 86)
	_page_root.add_child(warning)
	# 연속 터치가 복원으로 이어지지 않도록 이전 화면의 버튼과 겹치지 않게 배치한다.
	var back := UIKit.button("비교로 돌아가기", Vector2(260, _action_h))
	back.position = Vector2(30, 292)
	back.pressed.connect(_set_restore_confirmation.bind(false))
	_page_root.add_child(back)
	back.grab_focus()
	var confirm := UIKit.button("기기 기록 교체", Vector2(260, _action_h))
	confirm.position = Vector2(_panel_w - 290, 292)
	confirm.pressed.connect(PlayGames.confirm_cloud_restore)
	_page_root.add_child(confirm)


func _dismiss_restore() -> void:
	if not _restore_requested:
		return
	PlayGames.cancel_cloud_restore()
	_restore_requested = false
	_confirm_restore = false
	_comparison.clear()
	_build_page()
	_close_button.grab_focus()


func _exit_tree() -> void:
	if visible:
		Audio.stop_warning_preview()
	if _restore_requested:
		PlayGames.cancel_cloud_restore()


func _add_input_hint(parent: Control, y: float) -> void:
	var text := "키보드: 방향키 · ENTER · ESC   |   게임패드: 스틱/D-PAD · A · B · START"
	if OS.has_feature("mobile"):
		text = "설정을 터치하면 바로 적용됩니다."
	var hint := UIKit.label(text, 12, UIKit.MUTED)
	hint.position = Vector2(30, y)
	hint.size = Vector2(_panel_w - 60, 20)
	parent.add_child(hint)


func _make_choice_row(parent: Control, row: Dictionary, y: float) -> void:
	var key := String(row["key"])
	var name_label := UIKit.label(String(row["name"]), 22 if _portrait else 20, UIKit.CREAM)
	name_label.position = Vector2(30, y)
	name_label.size = Vector2(224, 28)
	parent.add_child(name_label)

	# FPS 제한은 다섯 버튼에 같은 터치 폭을 확보한다.
	var options: Array = row["options"]
	var area_w := 384.0 if _portrait and options.size() == 5 else 330.0
	var bx := _panel_w - 28.0 - area_w
	var desc := UIKit.label("", 14 if _portrait else 12, UIKit.MUTED)
	desc.position = Vector2(30, y + (30 if _portrait else 27))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size = Vector2(bx - 44, 56 if _portrait else 36)
	parent.add_child(desc)
	desc.text = String(row["desc"])

	var gap := 6.0
	var bw := (area_w - gap * float(options.size() - 1)) / float(options.size())
	_choice_buttons[key] = {}
	for i in options.size():
		var opt: Dictionary = options[i]
		var value := String(opt["value"])
		var button := UIKit.button(String(opt["label"]), Vector2(bw, _action_h))
		button.position = Vector2(bx + float(i) * (bw + gap), y)
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 16 if _portrait or options.size() < 5 else 14)
		button.pressed.connect(_on_choice.bind(key, value))
		parent.add_child(button)
		_choice_buttons[key][value] = button


func _make_toggle_row(parent: Control, row: Dictionary, y: float) -> void:
	var key := String(row["key"])
	var name_label := UIKit.label(String(row["name"]), 22 if _portrait else 20, UIKit.CREAM)
	name_label.position = Vector2(30, y)
	name_label.size = Vector2(360, 28)
	parent.add_child(name_label)

	var desc := UIKit.label("", 14 if _portrait else 12, UIKit.MUTED)
	desc.position = Vector2(30, y + (30 if _portrait else 27))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size = Vector2(_panel_w - 190, 48 if _portrait else 32)
	parent.add_child(desc)
	desc.text = String(row["desc"])

	var toggle := UIKit.button("", Vector2(116, _action_h))
	toggle.position = Vector2(_panel_w - 144, y)
	toggle.toggle_mode = true
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.add_theme_font_size_override("font_size", 19)
	toggle.button_pressed = Settings.get_option(key)
	UIKit.apply_tab_style(toggle, toggle.button_pressed)
	toggle.text = "켜짐" if toggle.button_pressed else "꺼짐"
	toggle.toggled.connect(_on_toggle.bind(key))
	parent.add_child(toggle)
	_buttons[key] = toggle


func _retry_settings_save() -> void:
	Audio.play_click()
	Settings.save_settings()
	if Settings.save_failed:
		_save_note.text = "저장 실패 · 기기 저장 공간을 확인하세요"


func _refresh_save_status(saved_now := true) -> void:
	# 재시도에 성공해 버튼을 숨길 때 키보드와 패드의 초점을 현재 탭으로 돌린다.
	if _retry_save.has_focus() and not Settings.save_failed:
		_tab_buttons[_tab].grab_focus()
	_retry_save.visible = Settings.save_failed
	_save_note.size.x = _panel_w - (322 if Settings.save_failed else 176)
	_save_note.add_theme_color_override("font_color", UIKit.CORAL if Settings.save_failed or Settings.using_defaults else UIKit.MINT)
	if Settings.save_failed:
		_save_note.text = "설정 저장 실패 · 닫을 때 다시 시도합니다"
	elif Settings.restored_backup:
		_save_note.text = "이전 설정을 복구했습니다"
	elif Settings.using_defaults:
		_save_note.text = "저장된 설정을 읽을 수 없어 기본값을 사용 중입니다"
	else:
		_save_note.text = "설정 저장 완료" if saved_now and visible else ""


func _update_tab_styles() -> void:
	if not _upload_preview.is_empty():
		_footer_note.text = "확인 중 계정이나 기기 기록이 바뀌면 수동 저장을 취소합니다."
	elif _confirm_restore:
		_footer_note.text = "기기 기록 교체를 선택하기 전까지 현재 기록이 유지됩니다."
	elif not _comparison.is_empty():
		_footer_note.text = "기록 비교 중에는 자동 업로드가 보류됩니다."
	elif Settings.save_failed:
		_footer_note.text = "변경한 설정은 현재 게임에만 적용된 상태입니다."
	elif OS.has_feature("mobile"):
		_footer_note.text = "위에서 문서를 선택하고 이전 쪽과 다음 쪽으로 이동하세요." if _tab == "licenses" else "설정은 자동으로 저장됩니다."
	else:
		_footer_note.text = "문서 이동  ·  위쪽 항목 선택     쪽 넘기기  ·  Page Up/Down 또는 X/Y" if _tab == "licenses" else "자동 저장  ·  탭 이동 Page Up/Down 또는 LB/RB  ·  닫기 ESC/B"
	for tid in _tab_buttons.keys():
		var button: Button = _tab_buttons[tid]
		var selected: bool = String(tid) == _tab
		button.set_pressed_no_signal(selected)
		UIKit.apply_tab_style(button, selected)


func _switch_tab(tid: String) -> void:
	if tid == _tab:
		_update_tab_styles()
		return
	_dismiss_restore()
	_upload_preview.clear()
	_tab = tid
	_build_page()
	Audio.play_click()


func open_account() -> void:
	_switch_tab("account")
	var compare: Button = _account_buttons.get("load")
	if compare != null and not compare.disabled:
		compare.grab_focus()


func open() -> void:
	if visible:
		return
	_refresh_save_status(false)
	_return_focus = get_viewport().gui_get_focus_owner()
	# 로비와 일시정지 메뉴의 버튼이 설정 창 뒤에서 입력을 받지 않게 한다.
	for sibling in get_parent().get_children():
		if sibling is Control and sibling != self:
			_background_focus[sibling] = sibling.focus_behavior_recursive
			sibling.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_sync()
	visible = true
	Audio.play_click()
	if _close_button != null:
		_close_button.grab_focus()


func go_back() -> void:
	if not _upload_preview.is_empty():
		_finish_upload_prompt(false)
	elif _confirm_restore:
		_set_restore_confirmation(false)
	else:
		close()


func close() -> void:
	if not visible:
		return
	if _tab == "audio":
		_preview_timer.stop()
		_dragging_volume = false
	Audio.stop_warning_preview()
	_dismiss_restore()
	if not _upload_preview.is_empty():
		_upload_preview.clear()
		_build_page()
	Settings.flush_audio_settings()
	visible = false
	for sibling in _background_focus:
		if is_instance_valid(sibling):
			sibling.focus_behavior_recursive = _background_focus[sibling]
	_background_focus.clear()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null
	closed.emit()


func _sync() -> void:
	if _tab == "account":
		_sync_account()
		return
	for key in _buttons.keys():
		var b: Button = _buttons[key]
		var on := Settings.get_option(String(key))
		b.set_pressed_no_signal(on)
		UIKit.apply_tab_style(b, on)
		b.text = "켜짐" if on else "꺼짐"
	for key in _choice_buttons.keys():
		var value := Settings.get_choice(String(key))
		var row: Dictionary = _choice_buttons[key]
		for option_value in row.keys():
			var b: Button = row[option_value]
			b.set_pressed_no_signal(String(option_value) == value)
			UIKit.apply_tab_style(b, b.button_pressed)


func _on_toggle(pressed: bool, key: String) -> void:
	Settings.set_option(key, pressed)
	var b: Button = _buttons.get(key)
	if b != null:
		UIKit.apply_tab_style(b, pressed)
		b.text = "켜짐" if pressed else "꺼짐"
	Audio.play("click", 1.2, -8.0)


func _on_choice(key: String, value: String) -> void:
	Settings.set_choice(key, value)
	_sync()
	Audio.play("click", 1.2, -8.0)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_BACKSPACE:
			go_back()
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			step = -1 if event.keycode == KEY_PAGEUP else 1
			if _reader != null:
				_reader.turn_page(step)
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_B:
			go_back()
			get_viewport().set_input_as_handled()
		elif event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			step = -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
		elif _reader != null and event.button_index in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			_reader.turn_page(-1 if event.button_index == JOY_BUTTON_X else 1)
			get_viewport().set_input_as_handled()
	if step != 0 and not _restore_requested:
		var tabs := _tab_buttons.keys()
		var next := String(tabs[posmod(tabs.find(_tab) + step, tabs.size())])
		_switch_tab(next)
		_tab_buttons[next].grab_focus()
		get_viewport().set_input_as_handled()
