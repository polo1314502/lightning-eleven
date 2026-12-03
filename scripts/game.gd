extends Node
## 畫面切換。各畫面是場景，比賽是場景。

const UI = preload("res://scripts/ui/ui_kit.gd")
const MENU := preload("res://scenes/screens/main_menu.tscn")
const HUB := preload("res://scenes/screens/hub.tscn")
const RECRUIT := preload("res://scenes/screens/recruit.tscn")
const TRAINING := preload("res://scenes/screens/training.tscn")
const LINEUP := preload("res://scenes/screens/lineup.tscn")
const ROSTER := preload("res://scenes/screens/roster.tscn")
const HELP := preload("res://scenes/screens/help.tscn")
const MATCH := preload("res://scenes/match/match.tscn")

var _current: Node = null


func _ready() -> void:
	UI.ensure_theme()
	get_window().title = "閃電十一人：美式足球"
	show_menu()


func _mount(node: Node) -> void:
	# 按鈕訊號裡直接砍掉目前畫面，Godot 有機會在回呼途中釋放節點。
	call_deferred("_mount_now", node)


func _mount_now(node: Node) -> void:
	if _current != null and is_instance_valid(_current):
		var old := _current
		_current = null
		old.queue_free()
	_current = node
	add_child(node)


func show_menu() -> void:
	_mount(MENU.instantiate())


func show_hub() -> void:
	_mount(HUB.instantiate())


func show_recruit() -> void:
	_mount(RECRUIT.instantiate())


func show_training() -> void:
	_mount(TRAINING.instantiate())


func show_lineup() -> void:
	_mount(LINEUP.instantiate())


func show_roster() -> void:
	_mount(ROSTER.instantiate())


func show_help() -> void:
	_mount(HELP.instantiate())


func show_match() -> void:
	var match_node := MATCH.instantiate()
	match_node.match_finished.connect(func() -> void: call_deferred("show_hub"))
	_mount(match_node)
