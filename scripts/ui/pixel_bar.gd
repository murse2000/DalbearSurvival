class_name PixelBar
extends Control

var value := 0.0
var max_value := 1.0
var fill_color := Color(1.0, 0.816, 0.424)
var back_color := Color(0.035, 0.055, 0.085, 0.95)
var border_color := Color(0.13, 0.19, 0.26)
var display_ratio := 0.0
var smoothing := 6.0
const CHANGE_DURATION := 0.55
var _change_left := 0.0
var _previous_ratio := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func set_values(v: float, m: float, snap: bool = false) -> void:
	value = v
	max_value = maxf(0.001, m)
	if snap:
		display_ratio = clampf(value / max_value, 0.0, 1.0)
	queue_redraw()


func set_health(current: float, maximum: float, new_target: bool = false) -> void:
	# 대상 교체와 최대 체력 변경에는 피격·회복 잔상을 만들지 않는다.
	if new_target or not is_equal_approx(maximum, max_value):
		_change_left = 0.0
	elif current != value:
		_previous_ratio = display_ratio
		_change_left = CHANGE_DURATION
	set_values(current, maximum, true)


func _process(delta: float) -> void:
	_change_left = maxf(0.0, _change_left - delta)
	var target := clampf(value / max_value, 0.0, 1.0) if max_value > 0.0 else 0.0
	if absf(display_ratio - target) < 0.0005:
		display_ratio = target
	else:
		display_ratio = lerpf(display_ratio, target, 1.0 - exp(-delta * smoothing))
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, back_color)
	var w := size.x * display_ratio
	if w > 2.0:
		draw_rect(Rect2(2, 2, maxf(0.0, w - 4), size.y - 4), fill_color)
		draw_rect(Rect2(2, 2, maxf(0.0, w - 4), 2.0), fill_color.lightened(0.4))
		draw_rect(Rect2(2, size.y - 3, maxf(0.0, w - 4), 1.0), fill_color.darkened(0.35))
	if _change_left > 0.0 and size.x > 4.0:
		var gained := display_ratio > _previous_ratio
		var shade := Color("69edba") if gained else Color("ffbf68")
		if Settings.high_contrast_enabled():
			shade = Color.WHITE if gained else Color("ffe261")
		shade.a = minf(1.0, _change_left / (CHANGE_DURATION * 0.6))
		var start := clampf(size.x * _previous_ratio - 2.0, 2.0, size.x - 2.0)
		var end := clampf(w - 2.0, 2.0, size.x - 2.0)
		# 손실량은 빈 구간의 가는 띠로만 그려 현재 체력과 구분한다.
		var height := size.y - 4.0 if gained else 4.0
		draw_rect(Rect2(minf(start, end), size.y - 2.0 - height, absf(end - start), height), shade)
	# 25% 단위 눈금
	for i in range(1, 4):
		var x := size.x * 0.25 * i
		draw_line(Vector2(x, size.y * 0.55), Vector2(x, size.y - 2.0), Color(0, 0, 0, 0.22), 1.0)
	draw_rect(rect, border_color, false, 2.0)
