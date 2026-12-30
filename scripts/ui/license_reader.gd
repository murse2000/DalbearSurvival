extends RichTextLabel

const DOCUMENTS := {
	"크레딧": "CREDITS.md",
	"게임 고지": "THIRD_PARTY_NOTICES.md",
	"폰트": "assets/fonts/OFL.md",
	"조명": "addons/lit/LICENSE",
	"Play Games": "addons/GodotPlayGameServices/LICENSE",
	"파티클": "assets/particles/LICENSE_kenney.txt",
	"UI 소재": "assets/ui/pixel_adventure/LICENSE.txt",
}

var _starts: Array[int] = []
var _buttons: Array[Button] = []
var _active := -1


func build(page: Control, paragraph: int, close_button: Button) -> void:
	# 두 줄의 문서 버튼과 아래의 페이지 버튼은 닫기 버튼과 같은 터치 높이를 쓴다.
	var button_h := close_button.size.y
	position = Vector2(28, 2 * button_h + 22)
	size = page.size - Vector2(56, position.y + 6)
	focus_mode = Control.FOCUS_ALL
	selection_enabled = true
	add_theme_font_size_override("normal_font_size", 16)
	add_theme_color_override("default_color", UIKit.CREAM)
	add_theme_stylebox_override("focus", UIKit.style(Color.TRANSPARENT, UIKit.GOLD, 2, 0, 6))
	page.add_child(self)
	# 전체 원문은 한 번에 이어 놓고, 줄바꿈 기준으로 각 문서의 첫 문단을 기록한다.
	var sections := {}
	for title in DOCUMENTS:
		var path := String(DOCUMENTS[title])
		var content := FileAccess.get_file_as_string("res://" + path)
		if content.is_empty():
			content = "이 문서를 열 수 없습니다."
		sections[title] = content
	sections["Godot"] = Engine.get_license_text()
	var credits := PackedStringArray()
	for component in Engine.get_copyright_info():
		credits.append(component["name"])
		for part in component["parts"]:
			credits.append("\n".join(part["copyright"]) + "\n" + part["license"])
	sections["엔진 저작권"] = "\n\n".join(credits)
	var licenses := Engine.get_license_info()
	var terms := PackedStringArray()
	for key in licenses:
		terms.append(key + "\n" + licenses[key])
	sections["엔진 라이선스"] = "\n\n".join(terms)

	for title in sections:
		if not _starts.is_empty():
			add_text("\n\n")
		_starts.append(get_paragraph_count() - 1)
		_heading(title, 23, UIKit.GOLD)
		if DOCUMENTS.has(title):
			push_color(UIKit.MUTED)
			add_text(String(DOCUMENTS[title]) + "\n")
			pop()
		add_text("\n")
		var body := String(sections[title]).replace("\r\n", "\n")
		if title in ["크레딧", "게임 고지"]:
			_append_notice(body)
		else:
			# 라이선스 본문은 마크업으로 해석하지 않고 원문 그대로 표시한다.
			add_text(body)
		var index := _buttons.size()
		var width := (size.x + 8.0) / 5.0
		var button := UIKit.button(title, Vector2(width - 8.0, button_h))
		button.add_theme_font_size_override("font_size", 15)
		button.position = Vector2(28 + width * (index % 5), 2 if index < 5 else button_h + 10)
		button.pressed.connect(_jump.bind(index))
		page.add_child(button)
		_buttons.append(button)
	# 아래쪽 닫기 버튼 양옆에 문서 이동 버튼을 배치한다.
	var footer := close_button.position - page.position
	for direction in [-1, 1]:
		var step := UIKit.button("이전 쪽" if direction < 0 else "다음 쪽", Vector2(150, button_h))
		step.add_theme_font_size_override("font_size", 18)
		var x := footer.x - step.custom_minimum_size.x - 16 if direction < 0 else footer.x + close_button.size.x + 16
		step.position = Vector2(x, footer.y)
		step.pressed.connect(turn_page.bind(direction))
		page.add_child(step)
	get_v_scroll_bar().value_changed.connect(_show_section)
	_show_section(0.0)
	if paragraph > 0:
		scroll_to_paragraph.call_deferred(mini(paragraph, get_paragraph_count() - 1))


func _heading(caption: String, pixels: int, tint: Color) -> void:
	push_font_size(pixels)
	push_color(tint)
	add_text(caption + "\n")
	pop()
	pop()


func _append_notice(body: String) -> void:
	for line in body.split("\n"):
		# 프로젝트 문서의 맨 위 제목은 문서 탭과 중복된다.
		if line.begins_with("# ") or line == "---":
			continue
		if line.begins_with("## "):
			_heading(line.substr(3), 20, UIKit.GOLD_L)
		elif line.begins_with("### "):
			_heading(line.substr(4), 18, UIKit.MINT)
		else:
			var plain := line.replace("**", "").replace("`", "")
			add_text(plain + "\n")


func _jump(index: int) -> void:
	scroll_to_paragraph(_starts[index])
	Audio.play_click()


func _show_section(offset: float) -> void:
	var index := _starts.size() - 1
	while index > 0 and get_paragraph_offset(_starts[index]) > offset + 1.0:
		index -= 1
	if index == _active:
		return
	if _active >= 0:
		UIKit.apply_tab_style(_buttons[_active], false)
	_active = index
	UIKit.apply_tab_style(_buttons[index], true)


func turn_page(direction: int) -> void:
	var bar := get_v_scroll_bar()
	# 문장이 페이지 경계에서 잘리지 않도록 이전 화면을 한 줄 정도 남긴다.
	bar.value += direction * maxf(1.0, bar.page - 28.0)


func reading_position() -> int:
	# 화면 회전으로 줄바꿈이 달라져도 맨 위에 보이던 문단을 유지한다.
	var offset := get_v_scroll_bar().value
	var low := 0
	var high := get_paragraph_count()
	while low + 1 < high:
		var mid := (low + high) >> 1
		if get_paragraph_offset(mid) <= offset + 1.0:
			low = mid
		else:
			high = mid
	return low
