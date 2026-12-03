extends Node2D
## 特殊技與攔截的擴散圓。壽命用 Tween，不跟慢動作變長。

var _color := Color.WHITE
var _u := 0.0
var _tween: Tween


func play(color: Color) -> void:
	_color = color
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.tween_method(_set_u, 0.0, 1.0, 0.7)
	_tween.finished.connect(queue_free)


func set_hold(on: bool) -> void:
	if _tween != null and _tween.is_valid():
		if on:
			_tween.pause()
		else:
			_tween.play()


func _set_u(u: float) -> void:
	_u = u
	queue_redraw()


func _draw() -> void:
	var color := _color
	color.a = 1.0 - _u
	draw_arc(Vector2.ZERO, 8.0 + _u * 42.0, 0, TAU, 22, color, 3.0)
