extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")
const H = preload("res://scripts/data/hissatsu_db.gd")
const FIELD := preload("res://scripts/ui/roster_field.gd")

const STAT_KEYS: Array[String] = ["speed", "power", "passing", "catching", "intercept", "stamina"]
const MUTED := Color("cbbfa6")
const GOLD := Color("f0c14d")
const PIN := Vector2(140, 52)

@onready var title: Label = $Margin/Column/Top/Title

var _layer: Control
var _field = null
var _tab_group: ButtonGroup
var _tabs := {}
var _picker: VBoxContainer
var _unit := "off"
var _selected := ""


func _ready() -> void:
	theme = UI.ensure_theme()
	title.text = "球隊陣容  %d 人" % GameState.owned.size()
	$Margin/Column/Top/Back.pressed.connect(func() -> void: get_parent().show_hub())
	$Margin/Column/Scroll.visible = false
	var hint := UI.label("點位置換人，再點一次看能力。進攻、防守、踢球分開排。", 16, MUTED)
	$Margin/Column.add_child(hint)
	$Margin/Column.move_child(hint, 1)
	var auto := UI.button("自動編排")
	auto.name = "Auto"
	auto.custom_minimum_size = Vector2(120, 40)
	auto.pressed.connect(_on_auto)
	$Margin/Column/Top.add_child(auto)
	_field = FIELD.new()
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field.mouse_filter = Control.MOUSE_FILTER_STOP
	_field.gui_input.connect(_on_field_input)
	$Margin/Column.add_child(_field)
	_picker = VBoxContainer.new()
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.add_theme_constant_override("separation", 4)
	$Margin/Column.add_child(_picker)
	_build_tabs()


func _on_auto() -> void:
	GameState.auto_lineup()
	_refresh()


func _on_field_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _selected != "":
		_selected = ""
		_refresh()


func _refresh() -> void:
	_show_unit(_unit)
	_rebuild_picker()


func _build_tabs() -> void:
	var top: HBoxContainer = $Margin/Column/Top
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	_tab_group = ButtonGroup.new()
	_tab_group.allow_unpress = false
	var specs: Array = [
		["off", "進攻", "ViewOff"],
		["def", "防守", "ViewDef"],
		["kick", "踢球", "ViewKick"],
	]
	for spec in specs:
		var key := str(spec[0])
		var button := UI.button(str(spec[1]))
		button.name = str(spec[2])
		button.toggle_mode = true
		button.button_group = _tab_group
		button.custom_minimum_size = Vector2(96, 40)
		button.toggled.connect(_on_tab.bind(key))
		top.add_child(button)
		_tabs[key] = button
	(_tabs["off"] as Button).button_pressed = true


func _on_tab(on: bool, key: String) -> void:
	if not on:
		return
	for id in _tabs.keys():
		var button := _tabs[id] as Button
		button.theme_type_variation = &"AccentButton" if id == key else &""
	_show_unit(key)
	_rebuild_picker()


func _show_unit(key: String) -> void:
	_clear_pins()
	_field.set_unit(key)
	_unit = key
	if _selected != "" and not _spots_have(_selected):
		_selected = ""
	var built: Array = []
	for spec in _field.unit_spots():
		var slot := str(spec["slot"])
		var card := GameState.get_player(str(GameState.lineup.get(slot, "")))
		var where := "先發 " + Rules.slot_label(slot)
		var pin := _make_pin(slot, card, where, slot == _selected)
		_field.add_child(pin)
		built.append({"node": pin, "nx": float(spec["nx"]), "ny": float(spec["ny"])})
	_field.set_pins(built)


func _spots_have(slot: String) -> bool:
	for spec in _field.unit_spots():
		if str(spec["slot"]) == slot:
			return true
	return false


func _clear_pins() -> void:
	if _field == null:
		return
	var old: Array = []
	for child in _field.get_children():
		old.append(child)
	for child in old:
		_field.remove_child(child)
		child.queue_free()
	_field.set_pins([])


func _rebuild_picker() -> void:
	if _picker == null:
		return
	var old: Array = []
	for child in _picker.get_children():
		old.append(child)
	for child in old:
		_picker.remove_child(child)
		child.queue_free()
	if _selected == "":
		_fill_bench()
		return
	_picker.add_child(UI.label("換成 " + Rules.slot_label(_selected) + "    點下面的人換上", 16, GOLD))
	var people: Array = GameState.eligible_owned(_selected)
	if people.is_empty():
		_picker.add_child(UI.label("沒有合格的球員。", 16, MUTED))
		return
	var current := str(GameState.lineup.get(_selected, ""))
	var row := _chip_row()
	for entry in people:
		var card := entry as PlayerCard
		var here := card.id == current
		var elsewhere := "" if here else _other_slot(card.id)
		var subtitle := "目前" if here else ("先發 " + elsewhere if elsewhere != "" else "板凳")
		row.add_child(_choice_chip(card, subtitle, here))


func _fill_bench() -> void:
	var people := _bench_people()
	var text := "板凳    點球場上的位置來換人" if not people.is_empty() else "點球場上的位置來換人"
	_picker.add_child(UI.label(text, 16, MUTED))
	if people.is_empty():
		return
	var row := _chip_row()
	for entry in people:
		var card := entry as PlayerCard
		var pin := _make_pin(card.pos, card, "板凳", false)
		pin.set_meta("bench", true)
		row.add_child(pin)


func _bench_people() -> Array:
	var starters := {}
	for slot in GameState.lineup.keys():
		starters[str(GameState.lineup[slot])] = true
	var people: Array = []
	for entry in GameState.owned:
		var card := entry as PlayerCard
		if card == null or starters.has(card.id):
			continue
		people.append(card)
	people.sort_custom(func(a: PlayerCard, b: PlayerCard) -> bool:
		if a.pos == b.pos:
			return a.display_name < b.display_name
		return a.pos < b.pos
	)
	return people


func _chip_row() -> HBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 62)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)
	return row


func _other_slot(pid: String) -> String:
	for slot in GameState.lineup.keys():
		if str(slot) != _selected and str(GameState.lineup[slot]) == pid:
			return str(slot)
	return ""


func _choice_chip(card: PlayerCard, subtitle: String, current: bool) -> PanelContainer:
	var pin := PanelContainer.new()
	pin.mouse_filter = Control.MOUSE_FILTER_STOP
	pin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pin.custom_minimum_size = PIN
	pin.add_theme_stylebox_override("panel", _pin_style(true, current))
	pin.gui_input.connect(_on_choice.bind(pin, card, current))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	pin.add_child(row)
	var portrait := TextureRect.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.apply_portrait(portrait, card.id, 44)
	row.add_child(portrait)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	text.add_child(UI.label(card.display_name, 15))
	text.add_child(UI.label(subtitle, 13, GOLD if current else MUTED))
	return pin


func _on_choice(event: InputEvent, pin: Control, card: PlayerCard, current: bool) -> void:
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	pin.accept_event()
	if current:
		_open_detail(card, "先發 " + Rules.slot_label(_selected))
	else:
		GameState.set_lineup_slot(_selected, card.id)
		_refresh()


func _make_pin(slot: String, card: PlayerCard, where: String, selected: bool) -> PanelContainer:
	var pin := PanelContainer.new()
	pin.mouse_filter = Control.MOUSE_FILTER_STOP
	pin.custom_minimum_size = PIN
	pin.add_theme_stylebox_override("panel", _pin_style(card != null, selected))
	pin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pin.gui_input.connect(_on_pin_input.bind(pin, slot, card, where))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	pin.add_child(row)
	if card != null:
		var portrait := TextureRect.new()
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.apply_portrait(portrait, card.id, 44)
		row.add_child(portrait)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	var role_color := GOLD if card != null else MUTED
	var name_color := Color("f4efe4") if card != null else MUTED
	text.add_child(UI.label(_role(slot), 13, role_color))
	text.add_child(UI.label(card.display_name if card != null else "空缺", 15, name_color))
	return pin


func _on_pin_input(event: InputEvent, pin: Control, slot: String, card: PlayerCard, where: String) -> void:
	if not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	pin.accept_event()
	if bool(pin.get_meta("bench", false)):
		if card != null:
			_open_detail(card, where)
	elif _selected == slot and card != null:
		_open_detail(card, where)
	else:
		_selected = slot
		_refresh()


func _role(slot: String) -> String:
	match slot:
		"QB":
			return "四分衛"
		"RB":
			return "跑鋒"
		"FB":
			return "全衛"
		"TE":
			return "近端"
		"K":
			return "射門"
		"P":
			return "棄踢"
		"WR":
			return "外接"
		"OL":
			return "線鋒"
		"DL":
			return "防線"
		"LB":
			return "線衛"
		"CB":
			return "角衛"
		"S":
			return "安全衛"
		_:
			if slot.begins_with("WR"):
				return "外接 " + slot.substr(2)
			if slot.begins_with("OL"):
				return "線鋒 " + slot.substr(2)
			if slot.begins_with("DL"):
				return "防線 " + slot.substr(2)
			if slot.begins_with("LB"):
				return "線衛 " + slot.substr(2)
			if slot.begins_with("CB"):
				return "角衛 " + slot.substr(2)
			if slot.begins_with("S"):
				return "安全 " + slot.substr(1)
			return slot


func _pin_style(filled: bool, selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.1, 0.9) if filled else Color(0.05, 0.08, 0.1, 0.55)
	style.border_color = GOLD if selected else (Color("c6a25a") if filled else Color("5c5648"))
	style.set_border_width_all(3 if selected else 1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 5
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style


func _unhandled_input(event: InputEvent) -> void:
	if _layer == null or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		_close_detail()
		get_viewport().set_input_as_handled()


func _open_detail(card: PlayerCard, where: String) -> void:
	_close_detail()
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.theme = theme
	add_child(layer)
	UI.full_rect(layer)
	_layer = layer

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	UI.full_rect(dim)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var click := event as InputEventMouseButton
			if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				_close_detail()
	)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _solid_panel())
	layer.add_child(panel)
	UI.full_rect(panel)
	panel.offset_left = 24
	panel.offset_top = 20
	panel.offset_right = -24
	panel.offset_bottom = -20

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 20)
	margin.add_child(split)

	var frame := Control.new()
	frame.clip_contents = true
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 1.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(frame)

	var window := Control.new()
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(window)

	var portrait := TextureRect.new()
	window.add_child(portrait)
	UI.apply_portrait(portrait, card.id, 120)
	portrait.custom_minimum_size = Vector2.ZERO
	if portrait.texture != null:
		portrait.set_meta("crop", _portrait_crop(portrait.texture))
	frame.resized.connect(func() -> void: _place_detail_portrait(portrait, frame))

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.size_flags_stretch_ratio = 1.0
	text.add_theme_constant_override("separation", 8)
	split.add_child(text)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	text.add_child(head)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	head.add_child(info)
	var name := UI.label("%s    %s    %s" % [card.display_name, card.pos, UI.stars(card.stars)], 22)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name)
	info.add_child(UI.label(where, 18, GOLD))

	var close := UI.button("關閉")
	close.custom_minimum_size = Vector2(96, 40)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(_close_detail)
	head.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text.add_child(scroll)

	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	scroll.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	left.add_child(UI.label("能力", 20, GOLD))
	for key in STAT_KEYS:
		left.add_child(_pair(
			"%s    %d" % [Rules.stat_name(card.pos, key), card.stat(key)],
			Rules.stat_help(card.pos, key)
		))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	right.add_child(UI.label("必殺技", 20, GOLD))
	var any := false
	for entry in card.techs:
		var tech := entry as TechLevel
		if tech == null:
			continue
		any = true
		var defn := H.get_def(tech.id)
		right.add_child(_pair(
			"%s    消耗 TP %d" % [defn.display_name, defn.cost],
			defn.blurb
		))
	if not any:
		right.add_child(_wrap("這名球員沒有必殺技。", 16, MUTED, 250))


func _portrait_crop(tex: Texture2D) -> Rect2:
	var image := tex.get_image()
	if image == null:
		image = Image.new()
		if image.load(tex.resource_path) != OK:
			return Rect2(0, 0, tex.get_width(), tex.get_height() * 2.0 / 3.0)
	var width := image.get_width()
	var height := image.get_height()
	var min_x := width
	var min_y := height
	var max_x := 0
	var max_y := 0
	var step := 2
	for y in range(0, height, step):
		var x := 0
		while x < width:
			if image.get_pixel(x, y).a > 0.04:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
			x += step
	if max_x < min_x:
		return Rect2(0, 0, width, height * 2.0 / 3.0)
	var body_w := float(max_x - min_x + step)
	var body_h := float(max_y - min_y + step)
	var crop_w := body_w
	var crop_h := body_w * 1.5
	if crop_h > body_h:
		crop_h = body_h
		crop_w = crop_h * 2.0 / 3.0
	var center_x := float(min_x + max_x) * 0.5
	var crop_x := clampf(center_x - crop_w * 0.5, 0.0, maxf(0.0, float(width) - crop_w))
	return Rect2(crop_x, float(min_y), crop_w, crop_h)


func _place_detail_portrait(rect: TextureRect, frame: Control) -> void:
	var tex := rect.texture
	if tex == null or frame.size.x < 2.0 or frame.size.y < 2.0:
		return
	# 左半區裡放一個 2:3 的框，從頭髮開始畫到身體上方約三分之二。
	var box_h := frame.size.y
	var box_w := box_h * 2.0 / 3.0
	if box_w > frame.size.x:
		box_w = frame.size.x
		box_h = box_w * 3.0 / 2.0
	var crop: Rect2 = rect.get_meta("crop", Rect2(0, 0, tex.get_width(), tex.get_height() * 2.0 / 3.0))
	var scale := box_w / crop.size.x
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.custom_minimum_size = Vector2.ZERO
	rect.position = Vector2(-crop.position.x * scale, -crop.position.y * scale)
	rect.size = Vector2(float(tex.get_width()) * scale, float(tex.get_height()) * scale)
	var window := rect.get_parent() as Control
	window.position = Vector2((frame.size.x - box_w) * 0.5, (frame.size.y - box_h) * 0.5)
	window.size = Vector2(box_w, box_h)


func _solid_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10161c")
	style.border_color = Color("c6a25a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	return style


func _pair(heading: String, detail: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(UI.label(heading, 18))
	if detail != "":
		box.add_child(_wrap(detail, 15, MUTED, 250))
	return box


func _wrap(text: String, size: int, color: Color, width: int) -> Label:
	var line := UI.label(text, size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(width, 0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


func _close_detail() -> void:
	if _layer == null:
		return
	_layer.queue_free()
	_layer = null
