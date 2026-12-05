class_name TutArrow
extends Control
## Animated guide for the first flight: "lr" = a finger sliding left and right,
## "up" = a finger flicking up, "down" = chevrons pointing down at a button.

var kind := "lr"
var col := Color("#8ff8ff")
var _t := 0.0


func _init(k := "lr", c := Color("#8ff8ff")) -> void:
	kind = k
	col = c
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(320, 160)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _chevron(c: Vector2, dir: Vector2, s: float, a: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([c - dir * s + side * s, c, c - dir * s - side * s])
	draw_polyline(pts, Color(0, 0, 0, a * 0.5), 15.0, true)
	draw_polyline(pts, Color(col, a), 9.0, true)


func _finger(p: Vector2, a: float) -> void:
	draw_circle(p, 26.0, Color(1, 1, 1, 0.25 * a))
	draw_circle(p, 16.0, Color(1, 1, 1, 0.9 * a))


func _draw() -> void:
	var c := size / 2.0
	match kind:
		"lr":
			var x := sin(_t * 2.6) * 110.0
			for k in 3:
				var a := 0.35 + 0.65 * fposmod(_t * 2.0 - k * 0.3, 1.0)
				_chevron(c + Vector2(-150 + k * 26, 0), Vector2.LEFT, 28, a)
				_chevron(c + Vector2(150 - k * 26, 0), Vector2.RIGHT, 28, a)
			_finger(c + Vector2(x, 10), 1.0)
		"up":
			var k := fposmod(_t * 1.2, 1.0)
			_finger(c + Vector2(0, 60 - k * 130), 1.0 - k * 0.6)
			for i in 3:
				var a := 0.35 + 0.65 * fposmod(_t * 2.0 - i * 0.3, 1.0)
				_chevron(c + Vector2(0, -20 - i * 32), Vector2.UP, 30, a)
		"down":
			for i in 3:
				var a := 0.35 + 0.65 * fposmod(_t * 2.0 - i * 0.3, 1.0)
				_chevron(c + Vector2(0, -40 + i * 30 + sin(_t * 5.0) * 6.0), Vector2.DOWN, 26, a)
