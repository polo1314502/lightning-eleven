extends PanelContainer

signal opened(card: PlayerCard, where: String)

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")

var _shown: PlayerCard
var _where := ""
var _clickable := false

@onready var portrait: TextureRect = $Row/Portrait
@onready var title: Label = $Row/Box/Title
@onready var stats: Label = $Row/Box/Stats
@onready var techs: Label = $Row/Box/Techs
@onready var action: Button = $Row/Box/Action


func show_roster(card: PlayerCard, where: String) -> void:
	_shown = card
	_where = where
	_clickable = true
	action.visible = false
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not gui_input.is_connected(_on_click):
		gui_input.connect(_on_click)
	_arm_clicks(self)
	_fill(card, 72)
	title.text = "%s   %s   %s   %s" % [card.pos, card.display_name, UI.stars(card.stars), where]
	techs.text = UI.tech_text(card)


func show_recruit(card: PlayerCard) -> void:
	_clickable = false
	action.visible = true
	action.text = "招募"
	action.theme_type_variation = &"AccentButton"
	_fill(card, 88)
	title.text = "%s   %s   %s   球探點 %d" % [card.display_name, card.pos, UI.stars(card.stars), card.cost]
	techs.text = "特殊技　" + UI.tech_text(card)
	action.disabled = GameState.ap < 1 or GameState.scout < card.cost


func _fill(card: PlayerCard, height: int) -> void:
	UI.apply_portrait(portrait, card.id, height)
	var keys: Array[String] = ["speed", "power", "passing", "catching", "intercept", "stamina"]
	var bits: PackedStringArray = []
	for key in keys:
		bits.append("%s %d" % [Rules.stat_name(card.pos, key), card.stat(key)])
	stats.text = "  ".join(bits)


## 標籤不吃滑鼠。點在列上的容器要自己收點擊。
func _arm_clicks(node: Node) -> void:
	if node == action:
		return
	if node is Control and node != self:
		var c := node as Control
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if not c.gui_input.is_connected(_on_click):
				c.gui_input.connect(_on_click)
	for child in node.get_children():
		_arm_clicks(child)


func _on_click(event: InputEvent) -> void:
	if not _clickable or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_emit_opened()
		accept_event()


func _emit_opened() -> void:
	if _shown != null:
		opened.emit(_shown, _where)
