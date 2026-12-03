extends HBoxContainer

signal train(stat: String)

@export var stat_key: String = ""

@onready var name_label: Label = $Name
@onready var plus: Button = $Plus


func _ready() -> void:
	plus.pressed.connect(func() -> void: train.emit(stat_key))


func bind(label_text: String, value: int, disabled: bool) -> void:
	name_label.text = "%s  %d" % [label_text, value]
	plus.disabled = disabled
