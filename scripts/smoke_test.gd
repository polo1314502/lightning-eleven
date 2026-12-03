extends SceneTree
## 無畫面檢查：規則、名冊、存檔、腳本可編譯，以及一場快轉比賽能打完。

const SCRIPT_PATHS: Array[String] = [
	"res://scripts/game.gd",
	"res://scripts/autoload/game_state.gd",
	"res://scripts/resources/player_card.gd",
	"res://scripts/resources/tech_level.gd",
	"res://scripts/resources/hissatsu_def.gd",
	"res://scripts/data/hissatsu_db.gd",
	"res://scripts/data/player_db.gd",
	"res://scripts/data/roster_rules.gd",
	"res://scripts/match/chains.gd",
	"res://scripts/match/playbook.gd",
	"res://scripts/match/roster_runtime.gd",
	"res://scripts/match/field_view.gd",
	"res://scripts/match/actor_view.gd",
	"res://scripts/match/ball_view.gd",
	"res://scripts/match/fx_burst.gd",
	"res://scripts/match/match_controller.gd",
	"res://scripts/ui/ui_kit.gd",
	"res://scripts/ui/roster_card.gd",
	"res://scripts/ui/stat_row.gd",
	"res://scripts/ui/tech_block.gd",
	"res://scripts/ui/lineup_slot.gd",
	"res://scripts/screens/menu_stripes.gd",
	"res://scripts/screens/main_menu.gd",
	"res://scripts/screens/hub.gd",
	"res://scripts/screens/recruit_screen.gd",
	"res://scripts/screens/training_screen.gd",
	"res://scripts/screens/lineup_screen.gd",
	"res://scripts/screens/roster_screen.gd",
	"res://scripts/screens/help_screen.gd",
]


func _initialize() -> void:
	var fails: PackedStringArray = []
	_check_scripts(fails)
	_check_chains(fails)
	_check_playbook(fails)
	_check_roster(fails)
	_check_font(fails)
	_check_save(fails)
	var match_line := ""
	if fails.is_empty():
		match_line = _check_match(fails)
	if fails.is_empty():
		print("SMOKE_OK")
		if match_line != "":
			print(match_line)
		quit(0)
		return
	print("SMOKE_FAIL")
	for line in fails:
		print("FAIL " + line)
	if match_line != "":
		print(match_line)
	quit(1)


func _check_scripts(fails: PackedStringArray) -> void:
	for path in SCRIPT_PATHS:
		var res = load(path)
		if not (res is GDScript) or not (res as GDScript).can_instantiate():
			fails.append("compile failed " + path)


func _check_chains(fails: PackedStringArray) -> void:
	var Chains = load("res://scripts/match/chains.gd")
	var c = Chains.new()
	c.reset_drive(Chains.own_yard(1, 25.0), 1)
	if absf(c.los - 35.0) > 0.01 or absf(c.yards_to_go() - 10.0) > 0.01 or c.down != 1:
		fails.append("own-25 chain los=%s ytg=%s down=%s" % [c.los, c.yards_to_go(), c.down])
	var second = c.apply_spot(39.0)
	if str(second["type"]) != "down" or c.down != 2 or absf(c.yards_to_go() - 6.0) > 0.05:
		fails.append("2nd down %s down=%s ytg=%s" % [second, c.down, c.yards_to_go()])
	c.reset_drive(35.0, 1)
	var first = c.apply_spot(45.2)
	if str(first["type"]) != "first" or c.down != 1 or absf(c.yards_to_go() - 10.0) > 0.05:
		fails.append("first down %s down=%s ytg=%s marker=%s" % [first, c.down, c.yards_to_go(), c.marker])
	c.reset_drive(35.0, 1)
	c.down = 4
	var turn = c.apply_spot(40.0)
	if str(turn["type"]) != "turnover":
		fails.append("4th turnover %s" % turn)
	c.reset_drive(35.0, 1)
	var inc = c.apply_incomplete()
	if str(inc["type"]) != "down" or c.down != 2 or absf(c.los - 35.0) > 0.01:
		fails.append("incomplete moved the ball %s los=%s" % [inc, c.los])
	if not Chains.crossed_goal(110.0, 1) or Chains.crossed_goal(109.9, 1):
		fails.append("right TD line")
	if not Chains.crossed_goal(10.0, -1) or Chains.crossed_goal(10.1, -1):
		fails.append("left TD line")
	if Chains.in_own_endzone(10.0, 1) or not Chains.in_own_endzone(9.9, 1):
		fails.append("safety is not the goal line (right attack)")
	if Chains.in_own_endzone(110.0, -1) or not Chains.in_own_endzone(110.1, -1):
		fails.append("safety is not the goal line (left attack)")
	if absf(Chains.own_yard(-1, 25.0) - 85.0) > 0.01 or absf(Chains.own_yard(-1, 20.0) - 90.0) > 0.01:
		fails.append("cpu own yard")


func _check_playbook(fails: PackedStringArray) -> void:
	var Playbook = load("res://scripts/match/playbook.gd")
	var long: Dictionary = Playbook.cpu_defense(3, 9.0, 40.0)
	if str(long["form"]) != "nickel" or not (str(long["call"]) in ["zone", "man"]):
		fails.append("3rd-and-9 defense %s" % long)
	var long_read: String = Playbook.defense_read(3, 9.0, 40.0, str(long["form"]), str(long["call"]))
	if long_read.find("第 3 檔還差 9 碼") < 0 or long_read.find("等傳球") < 0:
		fails.append("3rd-and-9 read " + long_read)
	if str(long["call"]) == "zone" and long_read.find("區域") < 0:
		fails.append("3rd-and-9 zone read " + long_read)
	if str(long["call"]) == "man" and long_read.find("人釘人") < 0:
		fails.append("3rd-and-9 man read " + long_read)
	var stuff: Dictionary = Playbook.cpu_defense(3, 1.5, 40.0)
	if str(stuff["call"]) != "blitz":
		fails.append("3rd-and-short should blitz %s" % stuff)
	var stuff_read: String = Playbook.defense_read(3, 1.5, 40.0, str(stuff["form"]), str(stuff["call"]))
	if stuff_read.find("突襲") < 0 or stuff_read.find("短碼") < 0:
		fails.append("3rd-and-short read " + stuff_read)
	var goal: Dictionary = Playbook.cpu_defense(1, 5.0, 6.0)
	if str(goal["form"]) != "goal" or str(goal["call"]) != "blitz":
		fails.append("goal blitz %s" % goal)
	if str(Playbook.defense_read(1, 5.0, 6.0, "goal", "blitz")).find("近端") < 0:
		fails.append("goal read")
	var sneak: Dictionary = Playbook.cpu_offense(4, 1.0, 40.0)
	if str(sneak["play"]) != "run_mid":
		fails.append("4th sneak %s" % sneak)
	if str(Playbook.offense_read(4, 1.0, 40.0)).find("強攻") < 0:
		fails.append("4th sneak read")
	var punt: Dictionary = Playbook.cpu_offense(4, 8.0, 40.0)
	if str(punt["play"]) != "punt":
		fails.append("4th punt %s" % punt)
	if str(Playbook.offense_read(4, 8.0, 40.0)).find("棄踢") < 0:
		fails.append("4th punt read")
	var fg: Dictionary = Playbook.cpu_offense(4, 8.0, 30.0)
	if str(fg["play"]) != "fg":
		fails.append("4th fg %s" % fg)
	if str(Playbook.offense_read(4, 8.0, 30.0)).find("射門") < 0:
		fails.append("4th fg read")
	var throw_call: Dictionary = Playbook.cpu_offense(2, 9.0, 50.0)
	if str(throw_call["play"]) != "short":
		fails.append("2nd-and-9 should pass short %s" % throw_call)
	var pass_read: String = Playbook.offense_read(2, 9.0, 50.0)
	if pass_read.find("傳") < 0 or pass_read.find("深傳") >= 0:
		fails.append("2nd-and-9 read " + pass_read)
	if str(Playbook.offense_read(2, 14.0, 50.0)).find("深傳") < 0:
		fails.append("2nd-and-14 read")
	var pa := str(Playbook.matchup_line("play_action", "blitz"))
	if pa.find("突襲") < 0 or pa.find("假跑") < 0 or pa.find("放出來") >= 0:
		fails.append("presnap pa blitz " + pa)
	var deep := str(Playbook.matchup_line("deep", "zone"))
	if deep.find("深傳") < 0 or deep.find("區域") < 0:
		fails.append("presnap deep zone " + deep)
	if str(Playbook.matchup_line("short", "blitz")).find("短傳") < 0:
		fails.append("presnap short blitz")
	if str(Playbook.defense_plan("blitz")).find("假跑") < 0:
		fails.append("defense plan blitz")
	var snap := {"down": 3, "ytg": 9.0, "dist": 40.0, "goal": false, "play": "deep", "call": "zone", "user_off": true}
	var covered := {"kind": "inc", "sep": 1.4, "order": "zone", "off_name": "翔", "def_name": "守", "off_stat": 70, "def_stat": 70, "role": "WR", "gain": 0.0}
	var why: String = Playbook.why_line(snap, covered)
	if why != "第 3 檔還差 9 碼，深傳被區域蓋掉。":
		fails.append("why deep zone: " + why)
	snap["play"] = "play_action"
	snap["call"] = "blitz"
	var freed := {"kind": "catch", "sep": 4.2, "order": "zone", "off_name": "翔", "def_name": "守", "off_stat": 70, "def_stat": 70, "role": "WR", "pa_bit": true, "gain": 18.0}
	why = Playbook.why_line(snap, freed)
	if why != "他們在突襲，你的假跑把邊鋒放出來了。":
		fails.append("why pa free: " + why)
	var sack := {"kind": "sack", "off_name": "翔", "def_name": "守", "off_pow": 70, "def_pow": 70, "off_spd": 70, "def_spd": 70}
	why = Playbook.why_line(snap, sack)
	if why.find("擒殺") < 0 or why.find("放出來") >= 0:
		fails.append("why pa sack: " + why)
	snap["play"] = "run_mid"
	snap["call"] = "blitz"
	snap["ytg"] = 2.0
	snap["down"] = 3
	var stuffed := {"kind": "run", "gain": 0.4, "result": "down", "off_name": "跑", "def_name": "衛", "off_pow": 60, "def_pow": 60, "off_spd": 70, "def_spd": 70}
	why = Playbook.why_line(snap, stuffed)
	if why.find("突襲") < 0 or why.find("擋") < 0:
		fails.append("why blitz stuff: " + why)
	snap["call"] = "zone"
	var gap := {"kind": "run", "gain": 1.0, "result": "down", "off_name": "跑", "def_name": "衛", "off_pow": 55, "def_pow": 78, "off_spd": 70, "def_spd": 70}
	why = Playbook.why_line(snap, gap)
	if why.find("力量") < 0 or why.find("23") < 0:
		fails.append("why power gap: " + why)
	snap["play"] = "short"
	snap["call"] = "man"
	var catch_gap := {"kind": "catch", "sep": 1.2, "order": "cover", "off_name": "翔", "def_name": "守", "off_stat": 88, "def_stat": 60, "role": "WR", "gain": 6.0}
	why = Playbook.why_line(snap, catch_gap)
	if why.find("接球") < 0 or why.find("28") < 0:
		fails.append("why catch gap: " + why)


func _check_roster(fails: PackedStringArray) -> void:
	var DB = load("res://scripts/data/player_db.gd")
	var Rules = load("res://scripts/data/roster_rules.gd")
	var recruits := 0
	var starters := 0
	var positions := {}
	for raw in DB.all_templates():
		var card := raw as PlayerCard
		positions[card.pos] = true
		if card.starter:
			starters += 1
		else:
			recruits += 1
	if recruits != 18:
		fails.append("recruit count %d" % recruits)
	if starters < 22:
		fails.append("starter count %d" % starters)
	for pos in ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "S", "K", "P"]:
		if not positions.has(pos):
			fails.append("missing position " + pos)
	var cpu: Dictionary = DB.cpu_roster()
	for slot in Rules.all_slots():
		if not cpu.has(slot):
			fails.append("cpu missing " + str(slot))


func _check_font(fails: PackedStringArray) -> void:
	var UI = load("res://scripts/ui/ui_kit.gd")
	var font: Font = UI._make_font()
	var size := font.get_string_size("閃電")
	if size.x < 8.0:
		fails.append("font cannot draw 閃電 size=%s" % size)


func _check_save(fails: PackedStringArray) -> void:
	if not root.has_node("GameState"):
		fails.append("GameState autoload missing")
		return
	var gs = root.get_node("GameState")
	gs.new_game()
	if not gs.lineup_complete():
		fails.append("new game lineup incomplete " + str(gs.missing_slots()))
	if gs.owned.size() != 25 or gs.free_agents.size() != 18:
		fails.append("owned %d free %d" % [gs.owned.size(), gs.free_agents.size()])
	gs.scout = 4
	gs.ap = 2
	gs.week = 3
	gs.save_game()
	gs.scout = 0
	gs.owned.clear()
	if not gs.load_game():
		fails.append("load_game failed")
		return
	if int(gs.scout) != 4 or int(gs.ap) != 2 or int(gs.week) != 3:
		fails.append("save roundtrip scout=%s ap=%s week=%s" % [gs.scout, gs.ap, gs.week])
	if gs.owned.is_empty() or typeof((gs.owned[0] as PlayerCard).speed) != TYPE_INT:
		fails.append("loaded speed is not int")
	if not gs.lineup_complete():
		fails.append("loaded lineup incomplete")
	var msg: String = gs.recruit("qb_kai")
	if msg == "" or int(gs.scout) >= 4:
		fails.append("recruit did not spend scout: " + msg)
	gs.new_game()


func _check_screens(fails: PackedStringArray) -> void:
	var paths: Array[String] = [
		"res://scenes/screens/main_menu.tscn",
		"res://scenes/screens/hub.tscn",
		"res://scenes/screens/help.tscn",
		"res://scenes/screens/recruit.tscn",
		"res://scenes/screens/roster.tscn",
		"res://scenes/screens/training.tscn",
		"res://scenes/screens/lineup.tscn",
	]
	for path in paths:
		var packed = load(path)
		if packed == null:
			fails.append("scene missing " + path)
			continue
		var node: Node = packed.instantiate()
		root.add_child(node)
		node.queue_free()


func _check_match(fails: PackedStringArray) -> String:
	_check_screens(fails)
	if not fails.is_empty():
		return ""
	var packed = load("res://scenes/match/match.tscn")
	if packed == null:
		fails.append("match scene missing")
		return ""
	var match_node = packed.instantiate()
	root.add_child(match_node)
	match_node.boot()
	var clash: String = match_node.debug_clash()
	if clash != "ok":
		fails.append("clash " + clash)
		return ""
	var commanded: String = match_node.debug_command_round()
	if commanded != "ok":
		fails.append("command round " + commanded)
	var result: String = match_node.debug_fast_game()
	if not result.begins_with("DONE"):
		fails.append("match did not finish")
	elif result.find("還差") < 0:
		fails.append("match log has no down explanation")
	match_node.chains.reset_drive(35.0, 1)
	match_node.chains.down = 3
	match_node.chains.marker = 44.0
	match_node.offense_team = "player"
	match_node._enter_presnap()
	var hint: String = str(match_node.hint_label.text)
	if hint.find("第 3 檔還差 9 碼") < 0 or hint.find("等傳球") < 0:
		fails.append("presnap hint: " + hint)
	match_node.tactic_id = "deep"
	match_node._layout_presnap()
	hint = str(match_node.hint_label.text)
	if hint.find("深傳") < 0:
		fails.append("deep hint: " + hint)
	match_node.queue_free()
	return result
