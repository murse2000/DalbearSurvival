extends Sprite2D

## 대시가 지나간 자리에 달곰의 실루엣과 작은 픽셀 문양을 남긴다.
const MARKS := {
	"dal":   [0b0011110, 0b0111000, 0b1110000, 0b1110000, 0b1110001, 0b0111111, 0b0011110],
	"star":  [0b0001000, 0b0001000, 0b0011100, 0b1111111, 0b0011100, 0b0001000, 0b0001000],
	"frost": [0b1001001, 0b0101010, 0b0011100, 0b1111111, 0b0011100, 0b0101010, 0b1001001],
	"ember": [0b0001000, 0b0001100, 0b0101110, 0b0111111, 0b1110111, 0b1100011, 0b0110110],
	"shade": [0b0000110, 0b0001100, 0b0011011, 0b0110110, 0b1101100, 0b0011000, 0b0110000],
}
const LIFE := 0.24
var _remaining := 0.0
var _tint: Color
var _mark := Node2D.new()


func setup(body: Sprite2D, tint: Color, id: String) -> void:
	top_level = true
	z_as_relative = false
	z_index = 9
	texture = body.texture
	hframes = body.hframes
	vframes = body.vframes
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	material = body.material
	_tint = tint
	_mark.material = material
	_mark.draw.connect(_draw_mark.bind(MARKS[id]))
	add_child(_mark)
	hide()
	set_process(false)


func _draw_mark(rows: Array) -> void:
	for y in rows.size():
		for x in 7:
			if int(rows[y]) & (1 << (6 - x)):
				_mark.draw_rect(Rect2(x - 3, y + 13, 1, 1), _tint.lightened(0.35))


func leave(pos: Vector2, pose: int, flipped: bool, elapsed: float) -> void:
	_remaining = LIFE - elapsed
	if _remaining <= 0.0:
		return
	global_position = pos.round() - Vector2(0, 18)
	frame = pose
	flip_h = flipped
	show()
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	_remaining -= delta
	var motion := Settings.animation_scale_value()
	if _remaining <= 0.0 or motion <= 0.0:
		hide()
		set_process(false)
		return
	var fade := _remaining / LIFE
	self_modulate = Color(_tint, 0.34 * fade * fade * motion)
	_mark.modulate.a = fade * motion
