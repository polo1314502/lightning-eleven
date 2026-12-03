extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")
const SLOT := preload("res://scenes/ui/lineup_slot.tscn")


func _ready() -> void:
	theme = UI.ensure_theme()
	$Margin/Column/Top/Back.pressed.connect(func() -> void: get_parent().show_hub())
	$Margin/Column/Top/Auto.pressed.connect(func() -> void:
		GameState.auto_lineup()
		_rebuild()
	)
	_rebuild()


func _rebuild() -> void:
	_fill($Margin/Column/Scroll/Columns/Offense, Rules.OFF_SLOTS)
	_fill($Margin/Column/Scroll/Columns/Defense, Rules.DEF_SLOTS)
	_fill($Margin/Column/Scroll/Columns/Special, Rules.ST_SLOTS)


func _fill(box: VBoxContainer, slots: Array) -> void:
	var old: Array = []
	for child in box.get_children():
		if child.name != "Title":
			old.append(child)
	for child in old:
		box.remove_child(child)
		child.queue_free()
	for slot in slots:
		var row := SLOT.instantiate()
		box.add_child(row)
		row.bind(str(slot))
		row.changed.connect(_on_slot)


func _on_slot(slot_name: String, pid: String) -> void:
	GameState.set_lineup_slot(slot_name, pid)
	call_deferred("_rebuild")
