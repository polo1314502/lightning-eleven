extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")
const H = preload("res://scripts/data/hissatsu_db.gd")
const TECH_BLOCK := preload("res://scenes/ui/tech_block.tscn")

var selected := ""

@onready var points: Label = $Margin/Column/Top/Points
@onready var msg: Label = $Margin/Column/Msg
@onready var left_box: VBoxContainer = $Margin/Column/Split/LeftScroll/LeftBox
@onready var empty: Label = $Margin/Column/Split/RightScroll/RightBox/Empty
@onready var portrait: TextureRect = $Margin/Column/Split/RightScroll/RightBox/Portrait
@onready var name_label: Label = $Margin/Column/Split/RightScroll/RightBox/NameLabel
@onready var stat_list: VBoxContainer = $Margin/Column/Split/RightScroll/RightBox/StatList
@onready var tech_title: Label = $Margin/Column/Split/RightScroll/RightBox/TechTitle
@onready var tech_list: VBoxContainer = $Margin/Column/Split/RightScroll/RightBox/TechList


func _ready() -> void:
	theme = UI.ensure_theme()
	$Margin/Column/Top/Back.pressed.connect(func() -> void: get_parent().show_hub())
	for row in stat_list.get_children():
		row.train.connect(_train_stat)
	if not GameState.owned.is_empty():
		selected = (GameState.owned[0] as PlayerCard).id
	_rebuild()


func _rebuild() -> void:
	points.text = "行動點 %d　　球探點 %d" % [GameState.ap, GameState.scout]
	for child in left_box.get_children():
		left_box.remove_child(child)
		child.queue_free()
	var people: Array = GameState.owned.duplicate()
	people.sort_custom(func(a: PlayerCard, b: PlayerCard) -> bool: return a.pos < b.pos)
	for entry in people:
		var card := entry as PlayerCard
		var mark := "▶ " if card.id == selected else ""
		var button := UI.button("%s%s  %s" % [mark, card.pos, card.display_name])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var pid := card.id
		button.pressed.connect(func() -> void:
			selected = pid
			_rebuild()
		)
		left_box.add_child(button)
	_show_detail()


func _show_detail() -> void:
	for child in tech_list.get_children():
		tech_list.remove_child(child)
		child.queue_free()
	var card := GameState.get_player(selected)
	var has := card != null
	empty.visible = not has
	portrait.visible = has
	name_label.visible = has
	stat_list.visible = has
	tech_title.visible = has
	tech_list.visible = has
	if not has:
		empty.text = "沒有選擇球員。"
		return
	UI.apply_portrait(portrait, card.id, 168)
	name_label.text = "%s   %s   %s" % [card.display_name, card.pos, UI.stars(card.stars)]
	var keys: Array[String] = ["speed", "power", "passing", "catching", "intercept", "stamina"]
	var rows := stat_list.get_children()
	for i in keys.size():
		var key := keys[i]
		rows[i].bind(Rules.stat_name(card.pos, key), card.stat(key), GameState.ap < 1 or card.stat(key) >= 99)
	for entry in card.techs:
		var tech := entry as TechLevel
		if tech == null:
			continue
		var block := TECH_BLOCK.instantiate()
		tech_list.add_child(block)
		block.bind(tech, H.get_def(tech.id), GameState.ap < 1 or tech.level >= 3)
		block.upgrade.connect(_train_tech)


func _train_stat(stat: String) -> void:
	_toast(GameState.train_stat(selected, stat))
	call_deferred("_rebuild")


func _train_tech(tech_id: String) -> void:
	_toast(GameState.train_tech(selected, tech_id))
	call_deferred("_rebuild")


func _toast(result: String) -> void:
	if result == "OK":
		msg.text = GameState.last_result + "    剩餘行動點 %d" % GameState.ap
		msg.add_theme_color_override("font_color", Color("b6f3c0"))
	else:
		msg.text = result
		msg.add_theme_color_override("font_color", Color("ffb4a8"))
