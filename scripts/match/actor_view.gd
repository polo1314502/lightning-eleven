extends Node2D
## 一名場上球員。位置由比賽模擬決定，這個節點只負責畫。

const HEAD_D := 32.0

static var _heads: Dictionary = {}

var _tex: Texture2D
var _team := "player"
var _stun := false
var _has_ball := false
var _selected := false
var _boost := false
var _offer := false

@onready var role_label: Label = $Role
@onready var caption_label: Label = $Caption


func show_actor(field: Node2D, actor: Dictionary) -> void:
	var ctrl = field.ctrl
	var bob := 0.0
	if ctrl.is_presnap():
		bob = sin(ctrl.bob_t * 5.0 + float(actor["id"])) * 0.18
	position = field.to_screen(float(actor["x"]), float(actor["y"]) + bob)
	z_index = int(float(actor["y"]) * 10.0)
	_team = str(actor["team"])
	_stun = float(actor.get("stun", 0.0)) > 0.0
	_has_ball = bool(actor.get("has_ball", false))
	_selected = int(actor["id"]) == ctrl.selected_actor_id()
	_boost = float(actor.get("boost", 0.0)) > 0.0
	_tex = _head_texture(str(actor["uid"]))
	var drew := _tex != null
	role_label.text = str(actor["role"])
	role_label.position = Vector2(-10, 18 if drew else 16)
	var move := str(ctrl.presnap_move_label(int(actor["id"])))
	_offer = move != ""
	var cap := str(ctrl.selection_caption(int(actor["id"])))
	caption_label.text = cap
	caption_label.visible = cap != ""
	caption_label.offset_left = -40
	caption_label.offset_right = 40
	caption_label.offset_top = -16
	caption_label.offset_bottom = 2
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.clip_text = true
	caption_label.position = _caption_shift(str(actor["slot"]))
	queue_redraw()


func _draw() -> void:
	var p := Vector2.ZERO
	if _tex == null:
		var body := Color("2f6fed") if _team == "player" else Color("d23b3b")
		if _stun:
			body = body.darkened(0.35)
		draw_circle(p, 11.0, Color(0, 0, 0, 0.45))
		draw_circle(p, 10.0, body)
		draw_arc(p, 11.0, 0, TAU, 18, Color("081018"), 2.0)
		if _has_ball:
			draw_arc(p, 14.0, 0, TAU, 18, Color("ffb21a"), 2.5)
	else:
		var tint := Color(0.62, 0.66, 0.78) if _stun else Color.WHITE
		var ring := Color("7eb6ff") if _team == "player" else Color("ff8d8d")
		draw_circle(p, HEAD_D * 0.5 + 1.0, Color(0, 0, 0, 0.45))
		draw_texture_rect(_tex, Rect2(p.x - HEAD_D * 0.5, p.y - HEAD_D * 0.5, HEAD_D, HEAD_D), false, tint)
		draw_arc(p, HEAD_D * 0.5, 0, TAU, 28, Color("081018"), 2.0)
		draw_arc(p, HEAD_D * 0.5 + 2.0, 0, TAU, 28, ring, 2.0)
		if _has_ball:
			draw_arc(p, HEAD_D * 0.5 + 5.0, 0, TAU, 28, Color("ffb21a"), 2.5)
	if _offer:
		draw_arc(p, (HEAD_D * 0.5 + 7.0) if _tex != null else 18.0, 0, TAU, 24, Color("ffe27a"), 3.0)
	if _selected:
		draw_arc(p, 20.0 if _tex != null else 16.0, 0, TAU, 20, Color("fff1a8"), 2.0)
	if _boost:
		draw_arc(p, 23.0 if _tex != null else 18.0, 0, TAU, 16, Color("ffe27a"), 2.0)


func _caption_shift(slot: String) -> Vector2:
	match slot:
		"FB":
			return Vector2(0, 26)
		"RB":
			return Vector2(-48, 0)
		"WR1", "WR3":
			return Vector2(0, 24)
		"TE":
			return Vector2(36, 0)
		_:
			return Vector2(0, -36)


func _head_texture(uid: String) -> Texture2D:
	if _heads.has(uid):
		return _heads[uid] as Texture2D
	var path := "res://assets/characters/%s/head.png" % uid
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_heads[uid] = tex
	return tex
