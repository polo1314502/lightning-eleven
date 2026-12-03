extends Control

const UI = preload("res://scripts/ui/ui_kit.gd")

@onready var continue_button: Button = $Box/Continue


func _ready() -> void:
	theme = UI.ensure_theme()
	continue_button.disabled = not GameState.has_save()
	$Box/NewGame.pressed.connect(_on_new)
	continue_button.pressed.connect(_on_continue)
	$Box/Help.pressed.connect(func() -> void: get_parent().show_help())
	$Box/Quit.pressed.connect(func() -> void: get_tree().quit())


func _on_new() -> void:
	GameState.new_game()
	get_parent().show_hub()


func _on_continue() -> void:
	if GameState.load_game():
		get_parent().show_hub()
