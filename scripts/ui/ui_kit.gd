extends RefCounted
## 共用深色運動 UI。繁中用微軟正黑體。

static var theme: Theme
static var font: Font


static func ensure_theme() -> Theme:
	if theme != null:
		return theme
	font = _make_font()
	ThemeDB.fallback_font = font
	theme = load("res://resources/ui/theme.tres") as Theme
	if theme == null:
		push_error("主題資源載入失敗")
		theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	return theme


static func _make_font() -> Font:
	var path := "C:/Windows/Fonts/msjh.ttc"
	if FileAccess.file_exists(path):
		var ff := FontFile.new()
		var err := ff.load_dynamic_font(path)
		if err == OK:
			ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			return ff
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray([
		"Microsoft JhengHei UI",
		"Microsoft JhengHei",
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"PMingLiU",
	])
	sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return sys


static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func accent(text: String) -> Button:
	var b := button(text)
	b.theme_type_variation = &"AccentButton"
	return b


static func label(text: String, size: int = 18, color: Color = Color("f4efe4")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func full_rect(node: Control) -> void:
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.offset_left = 0
	node.offset_top = 0
	node.offset_right = 0
	node.offset_bottom = 0


static func screen_root() -> Control:
	var root := Control.new()
	full_rect(root)
	root.theme = ensure_theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	full_rect(bg)
	bg.color = Color("10161c")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	return root


static func margin(parent: Node, left: int = 28, top: int = 20, right: int = 28, bottom: int = 20) -> MarginContainer:
	var m := MarginContainer.new()
	full_rect(m)
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(m)
	return m


static func stars(n: int) -> String:
	var s := ""
	for i in clampi(n, 0, 5):
		s += "★"
	return s


static func portrait_rect(uid: String, height: int) -> TextureRect:
	var path := "res://assets/characters/%s/portrait.png" % uid
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	if tex == null:
		return null
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := maxi(1, int(round(float(height) * float(tex.get_width()) / float(tex.get_height()))))
	rect.custom_minimum_size = Vector2(w, height)
	return rect


static func apply_portrait(rect: TextureRect, uid: String, height: int) -> bool:
	var path := "res://assets/characters/%s/portrait.png" % uid
	if uid == "" or not ResourceLoader.exists(path):
		rect.visible = false
		return false
	var tex: Texture2D = load(path)
	if tex == null:
		rect.visible = false
		return false
	rect.texture = tex
	rect.visible = true
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := maxi(1, int(round(float(height) * float(tex.get_width()) / float(tex.get_height()))))
	rect.custom_minimum_size = Vector2(w, height)
	return true


static func tech_text(p: PlayerCard) -> String:
	const H = preload("res://scripts/data/hissatsu_db.gd")
	var bits: PackedStringArray = []
	for entry in p.techs:
		var tech := entry as TechLevel
		if tech == null:
			continue
		var d := H.get_def(tech.id)
		bits.append("%s Lv.%d" % [d.display_name, tech.level])
	return "、".join(bits)
