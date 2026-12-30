extends Node2D

## 초상화 가장자리에 달곰의 특성을 나타내는 픽셀 문양을 그린다.
const SYMBOLS := {
	"dal":   ["..###..", ".##....", "##.....", "##.....", "###...#", ".#####.", "..###.."],
	"star":  ["...#...", "..###..", "#######", ".#####.", "..###..", ".##.##.", ".#...#."],
	"frost": [".#.#.#.", "..###..", ".#.#.#.", "#######", ".#.#.#.", "..###..", ".#.#.#."],
	"ember": ["...#...", "...##..", ".#.##..", ".#####.", "###.###", "##...##", ".#####."],
	"shade": [".#####.", "###.###", "##...##", "#..#..#", "##...##", "###.###", ".#####."],
}

var _pixels := PackedVector2Array()
var _accent: Color
var _unit: float
var _home: Vector2
var _elapsed := 0.0


func setup(id: String, anchor: Vector2, unit: float) -> void:
	_home = anchor
	position = anchor
	_unit = unit
	_accent = CharacterData.color(id)
	var rows: Array = SYMBOLS[id]
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				_pixels.append(Vector2(x - 3, y - 3) * unit)
	set_process(false)


func greet() -> void:
	position = _home
	_elapsed = 0.0
	set_process(Settings.animation_scale_value() > 0.0)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	var motion := Settings.animation_scale_value()
	if motion <= 0.0 or _elapsed >= 0.56:
		position = _home
		set_process(false)
	else:
		position.y = _home.y - roundf(3.0 * _unit * motion * sin(PI * _elapsed / 0.56))
	queue_redraw()


func _draw() -> void:
	var cell := Vector2.ONE * _unit
	for pixel in _pixels:
		draw_rect(Rect2(pixel - cell, cell * 3.0), UIKit.INK)
	for pixel in _pixels:
		draw_rect(Rect2(pixel, cell), _accent.lightened(0.42) if pixel.y < 0 else _accent)
	if is_processing() and _elapsed > 0.1:
		var gap := _unit * (5.0 + floorf(_elapsed * 6.0))
		for side in [-1.0, 1.0]:
			var point := Vector2(side * gap, _unit * 2.0)
			draw_rect(Rect2(point - Vector2(_unit, 0), Vector2(3, 1) * _unit), UIKit.CREAM)
			draw_rect(Rect2(point - Vector2(0, _unit), Vector2(1, 3) * _unit), UIKit.CREAM)
