extends Control
## 陣容俯視草皮。nx 往右是進攻／踢球方向，ny 往下是球場右側。
## 球員牌是子節點，位置由這裡的站位表決定。

const OFF_LOS := 0.70
const DEF_LOS := 0.26

const OFF_SPOTS: Array = [
	{"slot": "RB", "nx": 0.12, "ny": 0.50},
	{"slot": "FB", "nx": 0.28, "ny": 0.50},
	{"slot": "QB", "nx": 0.44, "ny": 0.50},
	{"slot": "OL1", "nx": 0.56, "ny": 0.22},
	{"slot": "OL2", "nx": 0.56, "ny": 0.36},
	{"slot": "OL3", "nx": 0.56, "ny": 0.50},
	{"slot": "OL4", "nx": 0.56, "ny": 0.64},
	{"slot": "OL5", "nx": 0.56, "ny": 0.78},
	{"slot": "TE", "nx": 0.64, "ny": 0.90},
	{"slot": "WR1", "nx": 0.84, "ny": 0.10},
	{"slot": "WR3", "nx": 0.80, "ny": 0.22},
	{"slot": "WR2", "nx": 0.84, "ny": 0.90},
]
const DEF_SPOTS: Array = [
	{"slot": "CB1", "nx": 0.34, "ny": 0.10},
	{"slot": "DL1", "nx": 0.34, "ny": 0.26},
	{"slot": "DL2", "nx": 0.34, "ny": 0.42},
	{"slot": "DL3", "nx": 0.34, "ny": 0.58},
	{"slot": "DL4", "nx": 0.34, "ny": 0.74},
	{"slot": "CB2", "nx": 0.34, "ny": 0.90},
	{"slot": "LB1", "nx": 0.54, "ny": 0.30},
	{"slot": "LB2", "nx": 0.54, "ny": 0.50},
	{"slot": "LB3", "nx": 0.54, "ny": 0.74},
	{"slot": "S1", "nx": 0.76, "ny": 0.36},
	{"slot": "S2", "nx": 0.76, "ny": 0.66},
]
const KICK_SPOTS: Array = [
	{"slot": "K", "nx": 0.28, "ny": 0.36},
	{"slot": "P", "nx": 0.16, "ny": 0.72},
]

var unit := "off"
var _pins: Array = []


func set_unit(next: String) -> void:
	unit = next
	queue_redraw()


func unit_spots() -> Array:
	match unit:
		"def":
			return DEF_SPOTS
		"kick":
			return KICK_SPOTS
		_:
			return OFF_SPOTS


func set_pins(pins: Array) -> void:
	_pins = pins
	call_deferred("_layout")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _layout() -> void:
	var inner := _inner()
	if inner.size.x < 40.0 or inner.size.y < 40.0:
		return
	for spot in _pins:
		var node := spot["node"] as Control
		if node == null or not is_instance_valid(node):
			continue
		var box := node.get_combined_minimum_size()
		box.x = maxf(box.x, node.custom_minimum_size.x)
		box.y = maxf(box.y, node.custom_minimum_size.y)
		node.size = box
		var pos := inner.position + Vector2(float(spot["nx"]) * inner.size.x, float(spot["ny"]) * inner.size.y) - box * 0.5
		pos.x = clampf(pos.x, inner.position.x + 2.0, inner.end.x - box.x - 2.0)
		pos.y = clampf(pos.y, inner.position.y + 2.0, inner.end.y - box.y - 2.0)
		node.position = pos


func _draw() -> void:
	var inner := _inner()
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b1a10"))
	if inner.size.x < 20.0:
		return
	_grass(inner)
	_yard_lines(inner)
	match unit:
		"def":
			_los(inner, DEF_LOS)
		"kick":
			_end_zone(inner, 0.72)
			_goal_posts(_at(inner, 0.86, 0.50))
			_kick_marks(inner)
		_:
			_los(inner, OFF_LOS)
			_ball(_at(inner, OFF_LOS, 0.50))
	draw_rect(inner, Color("f4e7b0"), false, 2.0)
	_caption()


func _inner() -> Rect2:
	return Rect2(14.0, 30.0, maxf(0.0, size.x - 28.0), maxf(0.0, size.y - 44.0))


func _at(inner: Rect2, nx: float, ny: float) -> Vector2:
	return inner.position + Vector2(nx * inner.size.x, ny * inner.size.y)


func _grass(inner: Rect2) -> void:
	var bands := 10
	var w := inner.size.x / float(bands)
	for i in bands:
		var color := Color("166332") if i % 2 == 0 else Color("145a2d")
		draw_rect(Rect2(inner.position.x + w * float(i), inner.position.y, w + 0.6, inner.size.y), color)


func _yard_lines(inner: Rect2) -> void:
	for i in range(1, 10):
		var x := inner.position.x + inner.size.x * float(i) / 10.0
		var col := Color(1, 1, 1, 0.62) if i % 2 == 0 else Color(1, 1, 1, 0.22)
		var thick := 2.0 if i % 2 == 0 else 1.0
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), col, thick)


func _los(inner: Rect2, nx: float) -> void:
	var x := inner.position.x + inner.size.x * nx
	draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color("ffe14a"), 3.0)
	_text(_at(inner, nx, 0.0) + Vector2(-22, 14), "攻防線", 13, Color("ffe14a"))


func _end_zone(inner: Rect2, nx: float) -> void:
	var x := inner.position.x + inner.size.x * nx
	draw_rect(Rect2(x, inner.position.y, inner.end.x - x, inner.size.y), Color("1a3f86"))
	draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(1, 1, 1, 0.92), 3.0)
	_text(_at(inner, 0.78, 0.08), "達陣區", 16, Color("d5e4ff"))


func _goal_posts(at: Vector2) -> void:
	var color := Color("f4e7b0")
	var post_h := 58.0
	var half := 26.0
	draw_line(at + Vector2(-half, 0), at + Vector2(half, 0), color, 4.0)
	draw_line(at + Vector2(-half, 0), at + Vector2(-half, -post_h), color, 3.0)
	draw_line(at + Vector2(half, 0), at + Vector2(half, -post_h), color, 3.0)
	draw_line(at, at + Vector2(0, 18), color, 3.0)


func _kick_marks(inner: Rect2) -> void:
	var fg := _at(inner, 0.50, 0.42)
	var punt := _at(inner, 0.36, 0.72)
	draw_line(_at(inner, 0.28, 0.36), fg, Color(1, 1, 1, 0.35), 1.5)
	draw_line(_at(inner, 0.16, 0.72), punt, Color(1, 1, 1, 0.35), 1.5)
	_ball(fg)
	_ball(punt)
	_text(fg + Vector2(14, -16), "射門", 15, Color("f4e7b0"))
	_text(punt + Vector2(14, -16), "棄踢", 15, Color("f4e7b0"))


func _ball(at: Vector2) -> void:
	draw_circle(at, 7.0, Color("f7f1e4"))
	draw_arc(at, 7.0, 0.0, TAU, 20, Color("6b4a2a"), 1.6)
	draw_line(at + Vector2(-4, 0), at + Vector2(4, 0), Color("6b4a2a"), 1.4)


func _caption() -> void:
	var text := "進攻角色    往右"
	match unit:
		"def":
			text = "防守角色    4-3    對方從左進攻"
		"kick":
			text = "踢球角色    往右    藍區是達陣區"
	_text(Vector2(16, 4), text, 16, Color("f4e7b0"))


func _text(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font == null or text == "":
		return
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, pos + Vector2(0, sz.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
