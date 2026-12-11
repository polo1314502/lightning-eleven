extends Button
## 比賽指令的大圖示。icon_id 決定畫面上的站位或箭頭。

var icon_id := ""
var _marked := false


func configure(id: String, title: String, marked: bool, card_size: Vector2) -> void:
	icon_id = id
	_marked = marked
	text = ""
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = card_size
	var caption := get_node_or_null("Caption") as Label
	if caption == null:
		caption = Label.new()
		caption.name = "Caption"
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.clip_text = true
		caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		add_child(caption)
	caption.text = title
	caption.offset_left = 6
	caption.offset_right = -6
	caption.offset_top = -46
	caption.offset_bottom = -6
	caption.add_theme_font_size_override("font_size", 24 if card_size.y >= 300 else 18)
	caption.add_theme_color_override("font_color", Color("ffe9a8") if marked else Color("f4efe4"))
	queue_redraw()


func _ready() -> void:
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var bg := Color("243044") if is_hovered() else Color("1a2430")
	var edge := Color("f6d56a") if _marked else Color("3d5168")
	if _marked and is_hovered():
		bg = Color("3a3320")
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), edge, false, 4.0 if _marked else 2.0)
	_paint(_glyph_box())


func _glyph_box() -> Rect2:
	return Rect2(16, 14, maxf(8.0, size.x - 32.0), maxf(8.0, size.y - 70.0))


func _paint(box: Rect2) -> void:
	_grass(box)
	var radius := clampf(minf(box.size.x, box.size.y) * 0.055, 5.0, 14.0)
	var width := clampf(box.size.y * 0.04, 3.0, 8.0)
	match icon_id:
		"iform":
			_los(box, 0.64)
			_dots(box, radius, [
				[0.64, 0.34, "o"], [0.64, 0.42, "o"], [0.64, 0.50, "o"], [0.64, 0.58, "o"], [0.64, 0.66, "o"],
				[0.70, 0.26, "o"], [0.76, 0.10, "o"], [0.76, 0.90, "o"],
				[0.46, 0.50, "o"], [0.32, 0.50, "o"], [0.18, 0.50, "b"],
			])
		"shotgun":
			_los(box, 0.64)
			_dots(box, radius, [
				[0.64, 0.34, "o"], [0.64, 0.42, "o"], [0.64, 0.50, "o"], [0.64, 0.58, "o"], [0.64, 0.66, "o"],
				[0.70, 0.26, "o"], [0.78, 0.10, "o"], [0.78, 0.22, "o"], [0.78, 0.90, "o"],
				[0.34, 0.58, "b"], [0.34, 0.40, "o"],
			])
		"spread":
			_los(box, 0.58)
			_dots(box, radius, [
				[0.58, 0.40, "o"], [0.58, 0.46, "o"], [0.58, 0.52, "o"], [0.58, 0.58, "o"], [0.58, 0.64, "o"],
				[0.74, 0.08, "o"], [0.74, 0.20, "o"], [0.74, 0.80, "o"], [0.74, 0.92, "o"],
				[0.36, 0.44, "b"], [0.36, 0.62, "o"],
			])
		"base":
			_los(box, 0.28)
			_dots(box, radius, [
				[0.34, 0.32, "d"], [0.34, 0.44, "d"], [0.34, 0.56, "d"], [0.34, 0.68, "d"],
				[0.52, 0.26, "d"], [0.52, 0.50, "d"], [0.52, 0.74, "d"],
				[0.40, 0.10, "d"], [0.40, 0.90, "d"],
				[0.74, 0.34, "d"], [0.74, 0.66, "d"],
			])
		"nickel":
			_los(box, 0.28)
			_dots(box, radius, [
				[0.34, 0.34, "d"], [0.34, 0.46, "d"], [0.34, 0.58, "d"], [0.34, 0.70, "d"],
				[0.50, 0.40, "d"], [0.50, 0.62, "d"],
				[0.46, 0.16, "d"], [0.40, 0.08, "d"], [0.40, 0.92, "d"],
				[0.72, 0.32, "d"], [0.72, 0.68, "d"],
			])
		"goal":
			_los(box, 0.34)
			_dots(box, radius, [
				[0.40, 0.36, "d"], [0.40, 0.46, "d"], [0.40, 0.56, "d"], [0.40, 0.66, "d"],
				[0.52, 0.32, "d"], [0.52, 0.50, "d"], [0.52, 0.68, "d"],
				[0.46, 0.16, "d"], [0.46, 0.84, "d"],
				[0.64, 0.40, "d"], [0.64, 0.60, "d"],
			])
		"run_left":
			_los(box, 0.30)
			_arrow(_at(box, 0.40, 0.72), _at(box, 0.78, 0.18), Color("ffb21a"), width)
		"run_mid":
			_los(box, 0.30)
			_arrow(_at(box, 0.40, 0.50), _at(box, 0.84, 0.50), Color("ffb21a"), width)
		"run_right":
			_los(box, 0.30)
			_arrow(_at(box, 0.40, 0.28), _at(box, 0.78, 0.82), Color("ffb21a"), width)
		"short":
			_los(box, 0.28)
			_arc(_at(box, 0.36, 0.62), _at(box, 0.74, 0.28), box.size.y * 0.22, Color("f4efe4"), width)
		"deep":
			_los(box, 0.24)
			_arc(_at(box, 0.32, 0.70), _at(box, 0.88, 0.16), box.size.y * 0.36, Color("f4efe4"), width)
		"play_action":
			_los(box, 0.28)
			_arrow(_at(box, 0.36, 0.58), _at(box, 0.52, 0.58), Color("ffb21a"), width)
			_arc(_at(box, 0.40, 0.48), _at(box, 0.80, 0.20), box.size.y * 0.2, Color("f4efe4"), width)
		"fg":
			_posts(box)
			_arc(_at(box, 0.28, 0.70), _at(box, 0.74, 0.40), box.size.y * 0.28, Color("ffb21a"), width)
		"punt":
			_arc(_at(box, 0.16, 0.72), _at(box, 0.86, 0.28), box.size.y * 0.42, Color("ffb21a"), width)
		"man":
			for y in [0.22, 0.42, 0.62, 0.82]:
				var left := _at(box, 0.32, y)
				var right := _at(box, 0.68, y)
				draw_line(left, right, Color(1, 1, 1, 0.4), 2.0)
				_dot(left, Color("7eb6ff"), radius)
				_dot(right, Color("ff8d8d"), radius)
		"zone":
			for spot in [[0.32, 0.28], [0.32, 0.72], [0.66, 0.50]]:
				var center := _at(box, float(spot[0]), float(spot[1]))
				draw_arc(center, box.size.y * 0.16, 0, TAU, 24, Color("ff8d8d"), maxf(2.0, width * 0.55))
				_dot(center, Color("ff8d8d"), radius * 0.75)
		"blitz":
			_dot(_at(box, 0.22, 0.50), Color("ffb21a"), radius)
			_arrow(_at(box, 0.80, 0.20), _at(box, 0.36, 0.42), Color("ff8d8d"), width)
			_arrow(_at(box, 0.84, 0.50), _at(box, 0.38, 0.50), Color("ff8d8d"), width)
			_arrow(_at(box, 0.80, 0.80), _at(box, 0.36, 0.58), Color("ff8d8d"), width)
		_:
			_dot(_at(box, 0.5, 0.5), Color("f4efe4"), radius)


func _grass(box: Rect2) -> void:
	draw_rect(box, Color("166332"))
	draw_rect(box, Color(1, 1, 1, 0.35), false, 2.0)


func _los(box: Rect2, x: float) -> void:
	draw_line(_at(box, x, 0.06), _at(box, x, 0.94), Color("ffe14a"), 2.5)


func _dots(box: Rect2, radius: float, spots: Array) -> void:
	for spot in spots:
		var kind := str(spot[2])
		var color := Color("7eb6ff")
		if kind == "d":
			color = Color("ff8d8d")
		elif kind == "b":
			color = Color("ffb21a")
		_dot(_at(box, float(spot[0]), float(spot[1])), color, radius)


func _dot(p: Vector2, color: Color, radius: float) -> void:
	draw_circle(p, radius + 1.5, Color(0, 0, 0, 0.45))
	draw_circle(p, radius, color)


func _at(box: Rect2, x: float, y: float) -> Vector2:
	return box.position + Vector2(box.size.x * x, box.size.y * y)


func _arrow(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	draw_line(a, b, color, width)
	var dir := b - a
	if dir.length() < 1.0:
		return
	dir = dir.normalized()
	var side := Vector2(-dir.y, dir.x)
	var tip := width * 3.2
	draw_colored_polygon(PackedVector2Array([
		b,
		b - dir * tip + side * tip * 0.55,
		b - dir * tip - side * tip * 0.55,
	]), color)


func _arc(a: Vector2, b: Vector2, lift: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var t := float(i) / 13.0
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * lift
		pts.append(p)
	draw_polyline(pts, color, width, true)
	_arrow(pts[pts.size() - 2], pts[pts.size() - 1], color, width)


func _posts(box: Rect2) -> void:
	var color := Color("f4efe4")
	var left := _at(box, 0.70, 0.34)
	var right := _at(box, 0.90, 0.34)
	var foot := _at(box, 0.80, 0.78)
	var top := _at(box, 0.80, 0.34)
	draw_line(foot, top, color, 3.0)
	draw_line(left, right, color, 3.0)
	draw_line(left, left + Vector2(0, 18), color, 3.0)
	draw_line(right, right + Vector2(0, 18), color, 3.0)
