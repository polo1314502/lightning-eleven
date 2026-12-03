extends Node2D
## 俯視球場。草地與碼線畫在這裡，球員、球、特效是子節點。

const FIELD_LEFT := 36.0
const FIELD_TOP := 86.0
const FIELD_W := 1208.0
const FIELD_H := 458.0
const YARDS_X := 120.0
const YARDS_Y := 53.3
const ACTOR := preload("res://scenes/match/actor.tscn")
const FX := preload("res://scenes/match/fx_burst.tscn")

var ctrl = null
var _views: Dictionary = {}


func to_screen(yx: float, yy: float) -> Vector2:
	return Vector2(
		FIELD_LEFT + (yx / YARDS_X) * FIELD_W,
		FIELD_TOP + (yy / YARDS_Y) * FIELD_H
	)


func screen_to_yard(screen_pos: Vector2) -> Vector2:
	var world: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_pos
	var yx := (world.x - FIELD_LEFT) / FIELD_W * YARDS_X
	var yy := (world.y - FIELD_TOP) / FIELD_H * YARDS_Y
	return Vector2(yx, yy)


func sync() -> void:
	queue_redraw()
	if ctrl == null:
		return
	var alive := {}
	for actor in ctrl.actors:
		var id := int(actor["id"])
		alive[id] = true
		var view: Node2D = _views.get(id)
		if view == null:
			view = ACTOR.instantiate()
			$Actors.add_child(view)
			_views[id] = view
		view.show_actor(self, actor)
	var stale: Array = []
	for id in _views.keys():
		if not alive.has(id):
			stale.append(id)
	for id in stale:
		(_views[id] as Node).queue_free()
		_views.erase(id)
	$Ball.sync(self, ctrl.ball)


func spawn_fx(x: float, y: float, color: Color) -> void:
	var burst := FX.instantiate() as Node2D
	burst.position = to_screen(x, y)
	$Fx.add_child(burst)
	burst.play(color)


func set_fx_hold(on: bool) -> void:
	for child in $Fx.get_children():
		if child.has_method("set_hold"):
			child.set_hold(on)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	_draw_grass()
	_draw_lines(font)
	if ctrl == null:
		return
	_draw_chains(font)


func _draw_grass() -> void:
	var rect := Rect2(FIELD_LEFT, FIELD_TOP, FIELD_W, FIELD_H)
	draw_rect(rect, Color("124f28"))
	for yard in range(0, 120, 5):
		var a := to_screen(float(yard), 0.0)
		var b := to_screen(float(yard + 5), YARDS_Y)
		var stripe := Color("166332") if (yard / 5) % 2 == 0 else Color("145a2d")
		draw_rect(Rect2(a.x, FIELD_TOP, b.x - a.x, FIELD_H), stripe)
	draw_rect(Rect2(to_screen(0, 0).x, FIELD_TOP, to_screen(10, 0).x - to_screen(0, 0).x, FIELD_H), Color("6e2430"))
	draw_rect(Rect2(to_screen(110, 0).x, FIELD_TOP, to_screen(120, 0).x - to_screen(110, 0).x, FIELD_H), Color("1a3f86"))
	draw_rect(rect, Color("f4e7b0"), false, 3.0)


func _draw_lines(font: Font) -> void:
	for yard in range(10, 111, 5):
		var x := to_screen(float(yard), 0).x
		var thick := 2.0 if yard % 10 == 0 else 1.0
		var col := Color(1, 1, 1, 0.85) if yard % 10 == 0 else Color(1, 1, 1, 0.28)
		draw_line(Vector2(x, FIELD_TOP), Vector2(x, FIELD_TOP + FIELD_H), col, thick)
	if font == null:
		return
	for from_left in [10, 20, 30, 40, 50, 60, 70, 80, 90]:
		var abs_x := 10.0 + float(from_left)
		var num := int(mini(from_left, 100 - from_left))
		var p := to_screen(abs_x, 18.5)
		_text(font, p + Vector2(-12, 0), str(num), 20, Color(1, 1, 1, 0.9))
	_text(font, to_screen(5.0, 8.0) + Vector2(-8, 0), "野狼", 18, Color("ffd0d6"))
	_text(font, to_screen(5.0, 40.0) + Vector2(-20, 0), "達陣區", 14, Color("ffd0d6"))
	_text(font, to_screen(114.0, 8.0) + Vector2(-16, 0), "閃電", 18, Color("d5e4ff"))
	_text(font, to_screen(114.0, 40.0) + Vector2(-28, 0), "達陣區", 14, Color("d5e4ff"))
	_text(font, to_screen(60, 1.2) + Vector2(-18, -6), "上邊線", 12, Color(1, 1, 1, 0.7))
	_text(font, to_screen(60, 52.2) + Vector2(-18, 14), "下邊線", 12, Color(1, 1, 1, 0.75))


func _draw_chains(font: Font) -> void:
	var los: float = float(ctrl.chains.los)
	var marker: float = float(ctrl.chains.marker)
	var x1 := to_screen(los, 0).x
	var x2 := to_screen(marker, 0).x
	draw_line(Vector2(x1, FIELD_TOP - 2), Vector2(x1, FIELD_TOP + FIELD_H + 2), Color("ffe14a"), 4.0)
	draw_dashed(x2, Color("ff8a2a"))
	_pennant(los, Color("ffe14a"))
	_pennant(marker, Color("ff8a2a"))
	if font == null:
		return
	_text(font, Vector2(x1 - 28, FIELD_TOP - 8), "攻防線", 13, Color("ffe14a"))
	var chain_name := "首攻" if not ctrl.chains.is_goal_to_go() else "達陣線"
	_text(font, Vector2(x2 - 22, FIELD_TOP + FIELD_H + 18), chain_name, 13, Color("ffb067"))


func draw_dashed(x: float, color: Color) -> void:
	var y := FIELD_TOP
	while y < FIELD_TOP + FIELD_H:
		draw_line(Vector2(x, y), Vector2(x, minf(y + 10.0, FIELD_TOP + FIELD_H)), color, 3.0)
		y += 16.0


func _pennant(yard_x: float, color: Color) -> void:
	var p := to_screen(yard_x, 0.15)
	var pts := PackedVector2Array([
		p + Vector2(0, -2),
		p + Vector2(11, 7),
		p + Vector2(0, 16),
	])
	draw_colored_polygon(pts, color)


func _text(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	if text == "" or font == null:
		return
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(font, pos + Vector2(0, sz.y * 0.75), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
