extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

@onready var week_label: Label = $Margin/Column/Week
@onready var points_label: Label = $Margin/Column/Points
@onready var low_condition: Label = $Margin/Column/LowCondition
@onready var match_button: Button = $Margin/Column/Match
@onready var last_label: Label = $Margin/Column/Last
@onready var missing_label: Label = $Margin/Column/Missing


func _ready() -> void:
	theme = UI.ensure_theme()
	var opp: Dictionary = GameState.opponent()
	week_label.text = "第 %d 週　對上 %s　｜　戰績 %d 勝 %d 敗 %d 和" % [GameState.week, opp["name"], GameState.wins, GameState.losses, GameState.ties]
	points_label.text = "行動點 %d / 3　　球探點 %d　　隊伍體能 %d　　對方強度 +%d" % [GameState.ap, GameState.scout, GameState.average_condition(), GameState.week_bonus()]
	low_condition.visible = GameState.average_condition() < 55
	match_button.text = "開始比賽　vs %s" % str(opp["short"])
	last_label.text = GameState.last_result
	var missing: Array = GameState.missing_slots()
	missing_label.visible = not missing.is_empty()
	if missing_label.visible:
		missing_label.text = "先發不完整：" + ", ".join(PackedStringArray(missing))
	$Margin/Column/Grid/Roster.pressed.connect(func() -> void: get_parent().show_roster())
	$Margin/Column/Grid/Lineup.pressed.connect(func() -> void: get_parent().show_lineup())
	$Margin/Column/Grid/Recruit.pressed.connect(func() -> void: get_parent().show_recruit())
	$Margin/Column/Grid/Training.pressed.connect(func() -> void: get_parent().show_training())
	match_button.pressed.connect(_on_match)
	$Margin/Column/Row/Help.pressed.connect(func() -> void: get_parent().show_help())
	$Margin/Column/Row/Menu.pressed.connect(func() -> void: get_parent().show_menu())


func _on_match() -> void:
	get_parent().show_match()
