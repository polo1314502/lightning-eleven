extends Node2D
## 主選單底部的靜態球場色帶。


func _draw() -> void:
	draw_rect(Rect2(0, 470, 1280, 250), Color("1a5c30"))
	for i in 13:
		var x := 20.0 + float(i) * 100.0
		draw_line(Vector2(x, 470), Vector2(x, 720), Color(1, 1, 1, 0.18), 2.0)
	draw_line(Vector2(0, 470), Vector2(1280, 470), Color(1, 1, 1, 0.45), 3.0)
	draw_rect(Rect2(0, 470, 90, 250), Color("7a1f2b"))
	draw_rect(Rect2(1190, 470, 90, 250), Color("1d3f86"))
