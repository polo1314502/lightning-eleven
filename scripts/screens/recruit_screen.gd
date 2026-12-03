extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const CARD := preload("res://scenes/ui/roster_card.tscn")

@onready var points: Label = $Margin/Column/Top/Points
@onready var msg: Label = $Margin/Column/Msg
@onready var list: VBoxContainer = $Margin/Column/Scroll/List


func _ready() -> void:
	theme = UI.ensure_theme()
	$Margin/Column/Top/Back.pressed.connect(func() -> void: get_parent().show_hub())
	_fill()


func _fill() -> void:
	points.text = "球探點 %d　　行動點 %d" % [GameState.scout, GameState.ap]
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if GameState.free_agents.is_empty():
		list.add_child(UI.label("自由市場已經空了。", 18))
		return
	var rows: Array = GameState.free_agents.duplicate()
	rows.sort_custom(func(a: PlayerCard, b: PlayerCard) -> bool:
		if a.pos == b.pos:
			return a.cost > b.cost
		return a.pos < b.pos
	)
	for entry in rows:
		var card := entry as PlayerCard
		var row := CARD.instantiate() as PanelContainer
		list.add_child(row)
		row.show_recruit(card)
		var pid := card.id
		row.action.pressed.connect(func() -> void: _recruit(pid))


func _recruit(pid: String) -> void:
	var result := GameState.recruit(pid)
	if result == "OK":
		msg.text = "已加入球隊。球探點 %d，行動點 %d" % [GameState.scout, GameState.ap]
		msg.add_theme_color_override("font_color", Color("b6f3c0"))
	else:
		msg.text = result
		msg.add_theme_color_override("font_color", Color("ffb4a8"))
	call_deferred("_fill")
