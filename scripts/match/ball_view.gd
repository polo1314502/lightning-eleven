extends Node2D
## 球。座標跟著模擬走，高度只影響畫法。

var _lift := 0.0


func sync(field: Node2D, ball: Dictionary) -> void:
	if ball.is_empty():
		visible = false
		return
	visible = true
	position = field.to_screen(float(ball.get("x", 0.0)), float(ball.get("y", 0.0)))
	_lift = 0.0
	if str(ball.get("mode", "")) == "air":
		_lift = float(ball.get("z", 0.0)) * 46.0
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.35))
	var center := Vector2(0, -_lift)
	_ellipse(center, 7.0, 4.5, Color("e07a1a"))
	draw_arc(center, 6.0, -0.6, 0.6, 6, Color("fff2dc"), 1.5)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var t := TAU * float(i) / 14.0
		pts.append(center + Vector2(cos(t) * rx, sin(t) * ry))
	draw_colored_polygon(pts, color)
