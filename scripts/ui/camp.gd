extends Control

const EMBLEM := preload("res://scripts/chapter_emblem.gd")
const PREVIEW := preload("res://scripts/ui/bear_preview.gd")
const SHADOW := preload("res://assets/art/char/shadow.png")
const GREETINGS := {
	"dal": ["달빛 충전 완료!", "오늘도 같이 지켜 줄게!"],
	"star": ["저 별이 우리 길잡이야.", "소원 빌었어? 난 벌써 빌었지!"],
	"frost": ["모닥불은 조금 멀리서…", "따뜻한 코코아는 좋아해."],
	"ember": ["불씨는 내가 지킬게!", "군고구마 다 익었다!"],
	"shade": ["쉿, 발소리 들려?", "네 그림자에 숨어 있었지!"],
}
const WIDE := [Vector2(878, 650), Vector2(1172, 646), Vector2(771, 635), Vector2(965, 653)]
const TALL := [Vector2(150, 699), Vector2(610, 725), Vector2(231, 715), Vector2(417, 735)]

var _bears: Array[Button] = []
var _awards: Array[String] = []
var _display := Button.new()
var _bubble := UIKit.label("", 17, UIKit.CREAM)
var _timeout := Timer.new()
var _next := 0
var _last := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 배경에 그려진 달베어와 모닥불 앞의 네 친구가 각각 인사한다.
	for id in CharacterData.ORDER:
		var button := Button.new()
		button.flat = true
		for state in ["hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = CharacterData.display_name(id)
		button.pressed.connect(_greet.bind(id))
		add_child(button)
		_bears.append(button)
		if id != "dal":
			button.size = Vector2(80, 86)
			var bear := PREVIEW.new()
			bear.setup(id, Vector2(40, 43), 2.25)
			button.add_child(bear)
			bear.rest_at_camp(_bears.size())
	_display.flat = true
	_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_display.size = Vector2(300, 72)
	_display.tooltip_text = "챕터 첫 격파 기념 문장 · 눌러서 보기"
	_display.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_display.pressed.connect(_inspect)
	_display.draw.connect(_draw_pennants)
	add_child(_display)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bubble.size = Vector2(336, 62)
	_bubble.hide()
	add_child(_bubble)
	_timeout.one_shot = true
	_timeout.timeout.connect(_bubble.hide)
	add_child(_timeout)


func refresh() -> void:
	_awards.clear()
	for chapter in GameData.STAGE_ORDER:
		if Game.chapter_boss_claimed(chapter):
			_awards.append(chapter)
	_next = 0
	_display.visible = not _awards.is_empty()
	_display.queue_redraw()
	_bubble.hide()
	# 탐사와 첫 보스 격파에 따라 캠프에 합류한다. 현재 출전 중인 달곰은 항상 보인다.
	for i in range(1, _bears.size()):
		var id: String = CharacterData.ORDER[i]
		var joined := i <= 2 or (i == 3 and Game.journal_count() > 0) or (i == 4 and not _awards.is_empty())
		_bears[i].visible = joined or id == Game.selected_character or Game.bond_level(id) > 0
		_bears[i].get_child(0).set_process(_bears[i].visible)


func arrange(portrait: bool, folded: bool) -> void:
	_bears[0].position = Vector2(220, 395) if portrait else Vector2(788, 128)
	_bears[0].size = Vector2(248, 262) if portrait else Vector2(330, 352)
	var feet := TALL if portrait else WIDE
	for i in range(1, _bears.size()):
		_bears[i].position = feet[i - 1] - Vector2(40, 82)
	_display.position = Vector2(210, 316) if portrait else Vector2(558, 13)
	if folded:
		_display.position = Vector2(165, 423)
	_bubble.position = _display.position + Vector2(-18, 5)
	queue_redraw()


func _draw() -> void:
	for i in range(1, _bears.size()):
		if _bears[i].visible:
			draw_texture_rect(SHADOW, Rect2(_bears[i].position + Vector2(7, 70), Vector2(66, 18)), false)


func _greet(id: String) -> void:
	var index := CharacterData.ORDER.find(id)
	if index != 0:
		_bears[index].get_child(0).greet()
	var phrase: String = GREETINGS[id][int(_last == id)]
	_last = "" if _last == id else id
	_show("%s   ·   친밀도 %d\n%s" % [CharacterData.display_name(id), Game.bond_level(id), phrase], CharacterData.color(id))
	Audio.play_bear(id)


func _show(message: String, tint: Color) -> void:
	_bubble.text = message
	_bubble.add_theme_stylebox_override("normal", UIKit.style(UIKit.BG, tint, 2, 0, 9))
	_bubble.show()
	_timeout.start(2.8)


func _inspect() -> void:
	var chapter := _awards[_next]
	var data: Dictionary = GameData.STAGES[chapter]
	_show("%s 문장  ·  %d/%d\n%s 첫 격파" % [data.short, _next + 1, _awards.size(),
		GameData.chapter_boss_data(chapter).name], data.accent)
	_next = (_next + 1) % _awards.size()
	Audio.play_click()


func _draw_pennants() -> void:
	# 10개씩 두 줄로 걸어 마지막 전선까지 획득한 문장을 하나도 가리지 않는다.
	for i in _awards.size():
		var chapter := _awards[i]
		var count := mini(10, _awards.size() - (i - i % 10))
		var at := Vector2(150 + (i % 10 - (count - 1) * 0.5) * 30, 37 if i >= 10 else 1)
		var tint: Color = GameData.STAGES[chapter].accent
		var flag := PackedVector2Array([at + Vector2(-13, 2), at + Vector2(13, 2),
			at + Vector2(13, 26), at + Vector2(0, 33), at + Vector2(-13, 26)])
		_display.draw_colored_polygon(flag, UIKit.INK.lerp(tint, 0.22))
		_display.draw_polyline(flag, tint, 2.0)
		_display.draw_rect(Rect2(at - Vector2(15, 0), Vector2(30, 3)), UIKit.GOLD)
		_display.draw_texture_rect(EMBLEM.texture(chapter), Rect2(at + Vector2(-11, 5), Vector2(22, 22)), false, tint.lightened(0.25))
