extends VBoxContainer

signal upgrade(tech_id: String)

var tech_id := ""

@onready var title: Label = $Title
@onready var blurb: Label = $Blurb
@onready var up: Button = $Up


func _ready() -> void:
	up.pressed.connect(func() -> void: upgrade.emit(tech_id))


func bind(tech: TechLevel, defn: HissatsuDef, disabled: bool) -> void:
	tech_id = tech.id
	title.text = "%s  Lv.%d / 3　　TP %d" % [defn.display_name, tech.level, defn.cost]
	blurb.text = defn.blurb
	up.disabled = disabled
