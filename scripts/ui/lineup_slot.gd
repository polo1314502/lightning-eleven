extends HBoxContainer

signal changed(slot_name: String, pid: String)

const UI = preload("res://scripts/ui/ui_kit.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")

@onready var tag: Label = $Tag
@onready var portrait: TextureRect = $Portrait
@onready var pick: OptionButton = $Pick

var slot_name := ""


func _ready() -> void:
	pick.item_selected.connect(_on_selected)


func bind(slot: String) -> void:
	slot_name = slot
	tag.text = Rules.slot_label(slot)
	var current := str(GameState.lineup.get(slot, ""))
	UI.apply_portrait(portrait, current, 40)
	pick.clear()
	var people: Array = GameState.eligible_owned(slot)
	var select_idx := 0
	for i in people.size():
		var card := people[i] as PlayerCard
		var mark := "（先發）" if _used_elsewhere(card.id, slot) else ""
		pick.add_item("%s  %s  %s" % [card.display_name, card.pos, mark])
		pick.set_item_metadata(i, card.id)
		if card.id == current:
			select_idx = i
	pick.set_block_signals(true)
	if people.size() > 0:
		pick.select(select_idx)
	pick.set_block_signals(false)


func _on_selected(idx: int) -> void:
	changed.emit(slot_name, str(pick.get_item_metadata(idx)))


func _used_elsewhere(pid: String, slot: String) -> bool:
	for other in GameState.lineup.keys():
		if str(other) != slot and str(GameState.lineup[other]) == pid:
			return true
	return false
