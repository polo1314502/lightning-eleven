extends Node2D
## 回合制比賽。進攻每檔指定一名球員的必殺，防守由對上的人出手，之後只看這一檔自己跑完。

signal match_finished

const ChainsScript = preload("res://scripts/match/chains.gd")
const Playbook = preload("res://scripts/match/playbook.gd")
const Runtime = preload("res://scripts/match/roster_runtime.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const PlayerDB = preload("res://scripts/data/player_db.gd")
const Hissatsu = preload("res://scripts/data/hissatsu_db.gd")
const CommandIcon = preload("res://scripts/match/command_card.gd")
const CONTEST_LANDING := 1.75
const CONTEST_SEP := 2.5
const CAM_ZOOM_IN := 2.05
const CAM_ZOOM_OUT := 1.12
const CAM_ZOOM_YARDS := 46.0

enum Phase { INTRO, PRE_SNAP, LIVE, RESOLVE, PRE_KICK, KICK_ANIM, GAME_OVER }

var phase: int = Phase.INTRO
var chains = ChainsScript.new()
var actors: Array = []
var ball: Dictionary = {}
var logs: Array = []
var full_log: Array = []

var offense_team := "player"
var off_form := "shotgun"
var off_play := "short"
var def_form := "base"
var def_call := "zone"

var user_slot: Dictionary = {}
var cpu_slot: Dictionary = {}
var tp_memory: Dictionary = {}
var regen_pending := false

var quarter := 1
var clock := 180.0
var quarter_len := 180.0
var score_p := 0
var score_c := 0
var period_note := ""

var play_time := 0.0
var started_pass := false
var handed := false
var carrier_dir := 1
var grace := 0.0
var breaks := 0
var return_live := false
var return_until := 0.0
var resolving := false
var next_action := ""
var end_team := "player"
var pat_team := "player"

var pass_acc_bonus := 0
var pass_flight_mul := 1.0
var selected_target := 0
var target_ids: Array = []
var pending_tackle: Dictionary = {}
var hissatsu_slow := 0.0
var cpu_tech_used := false
var user_blitz_done := false
var user_int_done := false
var user_tackle_done := false
var cpu_air_checked := false
var fast := false
var bob_t := 0.0
var tactic_id := ""
var cmd_uid := ""
var cmd_slot := ""
var cmd_id := ""
var script_uid := ""
var script_tech := ""
var script_target_slot := ""
var script_carrier_slot := ""
var script_done := true
var script_label := ""
var script_caption := ""
var kick_script_tech := ""
var autoplay := false
var suppress_save := false
var recorded := false

var kick_kind := ""
var kick_boost := 0
var live_hissatsu: Array = []
var clash_hold := 0.0
var clash_line := ""
var banner_left := 0.0
var answering := false
var kick_actor: Dictionary = {}
var kick_t := 0.0
var kick_dur := 1.1
var kick_from := Vector2.ZERO
var kick_to := Vector2.ZERO
var kick_good := false
var kick_meta: Dictionary = {}
var kick_think := -1.0

var rush_yards := 0
var pass_yards := 0
var tech_count := 0
var player_int := 0
var cpu_int := 0

var field: Node2D
var ui: Control
var score_label: Label
var info_label: Label
var form_box: HBoxContainer
var play_box: HBoxContainer
var action_box: HBoxContainer
var hint_label: Label
var tech_e: Button
var tech_r: Button
var throw_btn: Button
var log_label: Label
var center_label: Label
var banner: Label
var flash: ColorRect
var end_panel: PanelContainer
var end_label: Label
var pause_panel: PanelContainer
var paused := false
var _banner_tween: Tween
var _flash_tween: Tween
var resolve_left := 0.0
var current_actions: Array = []
var snap_read: Dictionary = {}
var play_fact: Dictionary = {}
var cmd_step := "form"
var deck: Control
var deck_grid: GridContainer
var deck_title: Label
var deck_hint: Label
var deck_back: Button
var play_scroll: ScrollContainer
var cmd_scroll: ScrollContainer
var camera: Camera2D
var cam_origin_x := 0.0
var cam_cut := true


var booted := false


func _ready() -> void:
	boot()


func boot() -> void:
	# -s 冒煙測試在場景樹 ready 之前就會 add_child，這時 _ready 還沒跑。
	if booted:
		return
	booted = true
	UI.ensure_theme()
	randomize()
	_cache_teams()
	chains.reset_drive(ChainsScript.own_yard(1, 25.0), 1)
	clock = quarter_len
	_bind_scene()
	_show_intro()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if paused:
		return
	var real := delta / maxf(Engine.time_scale, 0.05)
	bob_t += real
	_tick_banner(real)
	if clash_hold > 0.0:
		clash_hold -= real
		if clash_hold <= 0.0:
			_hide_clash_card()
			hissatsu_slow = 0.0
			if pending_tackle.is_empty():
				Engine.time_scale = 1.0
		_update_labels()
		_aim_camera(real)
		if field:
			field.sync()
		return
	if hissatsu_slow > 0.0:
		hissatsu_slow -= real
		if hissatsu_slow <= 0.0 and pending_tackle.is_empty():
			Engine.time_scale = 1.0
	if phase == Phase.LIVE:
		_tick_live(delta * (2.2 if fast else 1.0), real)
	elif phase == Phase.PRE_KICK and kick_think > 0.0:
		kick_think -= real
		if kick_think <= 0.0:
			_start_kick_anim()
	elif phase == Phase.KICK_ANIM:
		_tick_kick(delta)
	elif phase == Phase.RESOLVE:
		resolve_left -= real
		if resolve_left <= 0.0:
			_do_next()
	if phase == Phase.LIVE or phase == Phase.PRE_KICK:
		_refresh_tech_buttons()
	_update_labels()
	_aim_camera(real)
	if field:
		field.sync()


func _tick_live(sim_delta: float, real_delta: float) -> void:
	if not pending_tackle.is_empty():
		pending_tackle["age"] = float(pending_tackle["age"]) + real_delta
		if float(pending_tackle["age"]) >= float(pending_tackle["limit"]):
			_finish_pending()
		return
	_sim(sim_delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			_toggle_pause()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_TAB:
			fast = not fast
			hint_label.text = ("加速開" if fast else "加速關") + "　" + hint_label.text
			get_viewport().set_input_as_handled()
			return
		if paused:
			return
		if clash_hold > 0.0 and (key == KEY_ENTER or key == KEY_SPACE):
			clash_hold = 0.0
			_hide_clash_card()
			hissatsu_slow = 0.0
			if pending_tackle.is_empty():
				Engine.time_scale = 1.0
			get_viewport().set_input_as_handled()
			return
		if phase == Phase.PRE_SNAP and (key == KEY_ENTER or key == KEY_SPACE):
			_on_snap_pressed()
		elif phase == Phase.PRE_KICK and (key == KEY_ENTER or key == KEY_SPACE):
			_start_kick_anim()
		elif phase == Phase.RESOLVE and (key == KEY_ENTER or key == KEY_SPACE):
			resolve_left = 0.0
		get_viewport().set_input_as_handled()
		return
	if paused:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if phase == Phase.PRE_SNAP and field:
			_click_presnap(event.position)


# --- 開場、球權、時間 -------------------------------------------------------

func _cache_teams() -> void:
	user_slot.clear()
	for slot in GameState.lineup.keys():
		var p := GameState.get_player(str(GameState.lineup[slot]))
		if p != null:
			user_slot[str(slot)] = p.duplicate(true)
	cpu_slot = PlayerDB.cpu_roster()


func _show_intro() -> void:
	phase = Phase.INTRO
	var opp: Dictionary = GameState.opponent()
	center_label.visible = true
	center_label.text = "第 %d 週\n閃電十一人  vs  %s\n對方能力 +%d" % [GameState.week, opp["name"], GameState.week_bonus()]
	_clear_box(form_box)
	_clear_box(play_box)
	_clear_box(action_box)
	var start := UI.accent("開始比賽")
	start.pressed.connect(func(): call_deferred("_begin_from_intro"))
	action_box.add_child(start)
	_set_deck_open(false)
	_set_watch_bar(false)
	if cmd_scroll:
		cmd_scroll.visible = true
	if play_scroll:
		play_scroll.visible = false
	hint_label.text = "進攻先點陣型，再點戰術，然後在拉近的球場上點一名發亮的球員就開始。防守點完戰術就直接開球。"
	_update_labels()


func _begin_from_intro() -> void:
	center_label.visible = false
	_new_drive("player")


func _new_drive(team: String, spot: float = -1.0) -> void:
	offense_team = team
	var d := 1 if team == "player" else -1
	if spot < 0.0:
		spot = ChainsScript.own_yard(d, 25.0)
	chains.reset_drive(spot, d)
	carrier_dir = d
	return_live = false
	regen_pending = true
	_log("開球，%s 從 %s 進攻" % [_team_name(team), _spot_words(chains.los)])
	_enter_presnap()


func _continue_drive() -> void:
	return_live = false
	regen_pending = true
	_enter_presnap()


func _enter_presnap() -> void:
	resolving = false
	return_live = false
	tactic_id = ""
	cmd_uid = ""
	cmd_slot = ""
	cmd_id = ""
	script_uid = ""
	script_tech = ""
	script_target_slot = ""
	script_carrier_slot = ""
	script_done = true
	script_label = ""
	script_caption = ""
	kick_script_tech = ""
	if offense_team == "player":
		var call: Dictionary = Playbook.cpu_defense(chains.down, chains.yards_to_go(), chains.dist_to_goal())
		def_form = str(call["form"])
		def_call = str(call["call"])
	else:
		var call2: Dictionary = Playbook.cpu_offense(chains.down, chains.yards_to_go(), chains.dist_to_goal())
		off_form = str(call2["form"])
		off_play = str(call2["play"])
	_rebuild_actors()
	cmd_step = "form"
	cam_cut = true
	phase = Phase.PRE_SNAP
	_layout_presnap()
	_update_labels()
	_aim_camera(1.0)


func _team_name(team: String) -> String:
	if team == "player":
		return "閃電"
	return str(GameState.opponent()["short"])


func _spot_words(x: float) -> String:
	var from_left := clampf(x, 10.0, 110.0) - 10.0
	if absf(from_left - 50.0) < 0.75:
		return "中場"
	if from_left < 50.0:
		return "本方 %d 碼" % int(round(from_left))
	return "對方 %d 碼" % int(round(100.0 - from_left))


func _situation_short() -> String:
	var ytg := chains.yards_to_go()
	var dist := "達陣" if chains.is_goal_to_go() else "%d 碼" % maxi(1, int(ceil(ytg)))
	if ytg < 1.0 and not chains.is_goal_to_go():
		dist = "不足 1 碼"
	var arrow := "→" if chains.dir > 0 else "←"
	return "第%d檔 & %s   %s   %s %s" % [chains.down, dist, _spot_words(chains.los), _team_name(offense_team), arrow]


func _fmt_gain(g: float) -> String:
	var n := int(round(g))
	if n > 0:
		return "+%d 碼" % n
	return "%d 碼" % n


func _fmt_clock(t: float) -> String:
	var s := maxi(0, int(floor(t)))
	return "%d:%02d" % [int(s / 60.0), s % 60]


func _burn(sec: float) -> void:
	clock = maxf(0.0, clock - sec)


func _consume_period() -> String:
	period_note = ""
	if clock > 0.05:
		return "none"
	clock = 0.0
	if quarter == 1 or quarter == 3:
		quarter += 1
		clock = quarter_len
		period_note = "第 %d 節開始" % quarter
		return "quarter"
	if quarter == 2:
		quarter = 3
		clock = quarter_len
		period_note = "中場。下半場由對方接球"
		return "half"
	if quarter == 4 and score_p == score_c:
		quarter = 5
		clock = quarter_len
		period_note = "延長賽，先得分者勝"
		return "ot"
	period_note = "比賽結束"
	return "final"


func _note() -> String:
	if period_note == "":
		return ""
	return "\n" + period_note


func _period_action(per: String, if_none: String) -> String:
	if per == "half":
		return "kick_cpu"
	if per == "ot":
		return "kick_player"
	if per == "final":
		return "final"
	return if_none


func _other(team: String) -> String:
	return "cpu" if team == "player" else "player"


# --- 站位 -------------------------------------------------------------------

func _player_for(team: String, slot: String) -> PlayerCard:
	var table: Dictionary = user_slot if team == "player" else cpu_slot
	return table.get(slot) as PlayerCard


func _rebuild_actors() -> void:
	for a in actors:
		tp_memory[str(a["uid"])] = int(a["tp"])
	var do_regen := regen_pending
	regen_pending = false
	actors.clear()
	target_ids.clear()
	for row in Playbook.offense_align(off_form):
		_spawn(offense_team, str(row[0]), float(row[1]), float(row[2]))
	_spawn_defense()
	if do_regen:
		for a in actors:
			var regen := 10 + int(int(a["stamina"]) / 20)
			a["tp"] = mini(int(a["tp_max"]), int(a["tp"]) + regen)


func _spawn(team: String, slot: String, dx: float, y: float) -> void:
	var p := _player_for(team, slot)
	if p == null:
		return
	var perf := 1.0
	var bonus := 0 if team == "player" else GameState.week_bonus()
	var a := Runtime.make_actor(p, team, slot, bonus, perf)
	if tp_memory.has(str(a["uid"])):
		a["tp"] = mini(int(a["tp_max"]), int(tp_memory[str(a["uid"])]))
	a["x"] = float(chains.los) + dx * float(chains.dir)
	a["y"] = y
	a["home_x"] = a["x"]
	a["home_y"] = y
	a["id"] = actors.size()
	actors.append(a)


func _spawn_defense() -> void:
	var ys := [19.0, 24.5, 30.0, 35.5]
	var dx := 1.25
	if def_form == "goal":
		ys = [22.0, 25.8, 29.6, 33.2]
		dx = 0.8
	var dls := ["DL1", "DL2", "DL3", "DL4"]
	for i in 4:
		_spawn_def(dls[i], dx, ys[i])
	var lb_dx := 4.8 if def_form != "goal" else 2.6
	_spawn_def("LB1", lb_dx, 14.5)
	_spawn_def("LB2", lb_dx, 27.0)
	if def_form == "nickel":
		_spawn_def("LB3", 1.6, 11.2)
	else:
		_spawn_def("LB3", lb_dx, 40.5)
	_spawn_def("CB1", 1.15, 4.2)
	_spawn_def("CB2", 1.15, 49.2)
	var sdx := 5.6 if def_form == "goal" else 12.0
	_spawn_def("S1", sdx, 18.0)
	_spawn_def("S2", sdx, 36.0)


func _spawn_def(slot: String, dx: float, y: float) -> void:
	var team := "cpu" if offense_team == "player" else "player"
	_spawn(team, slot, dx, y)


# --- 開球與指令 -------------------------------------------------------------

func _on_snap_pressed() -> void:
	if phase != Phase.PRE_SNAP:
		return
	if cmd_step != "actor" or _tactic_by_id(tactic_id).is_empty():
		hint_label.text = "先點陣型，再點戰術。進攻再點發亮的球員。"
		if deck_hint and deck != null and deck.visible:
			deck_hint.text = hint_label.text
		return
	if offense_team == "player":
		cmd_uid = ""
		cmd_slot = ""
		cmd_id = ""
	_commit_command()


func _snap() -> void:
	if phase != Phase.PRE_SNAP:
		return
	phase = Phase.LIVE
	_set_deck_open(false)
	play_time = 0.0
	handed = false
	started_pass = not off_play.begins_with("run")
	return_live = false
	carrier_dir = chains.dir
	grace = 0.18
	breaks = 0
	pass_acc_bonus = 0
	pass_flight_mul = 1.0
	cpu_tech_used = false
	user_blitz_done = false
	user_int_done = false
	user_tackle_done = false
	cpu_air_checked = false
	pending_tackle = {}
	live_hissatsu.clear()
	clash_hold = 0.0
	clash_line = ""
	selected_target = 0
	_assign_orders()
	var qb := _qb()
	if qb.is_empty():
		snap_read["pending"] = false
		_present("沒有四分衛，這檔作廢", "presnap", 1.0)
		return
	_remember_down()
	ball = {"mode": "held", "x": qb["x"], "y": qb["y"], "z": 0.0, "holder": int(qb["id"])}
	_give(qb)
	cam_origin_x = float(ball["x"])
	cam_cut = true
	_aim_camera(1.0)
	_arm_live_script()
	_user_defense_blitz()
	var line := "%s  %s / %s" % [_team_name(offense_team), Playbook.form_name(off_form), Playbook.play_name(off_play)]
	if script_label != "":
		line += "　指令 " + script_label
	_log(line)
	_layout_live()
	if offense_team != "player":
		_cpu_auto_open()
	if get_viewport():
		get_viewport().gui_release_focus()


func _assign_orders() -> void:
	target_ids.clear()
	for a in actors:
		a["order"] = "hold"
		a["route"] = []
		a["route_i"] = 0
		a["block_id"] = -1
		a["cover_id"] = -1
		a["engaged"] = false
		a["shed"] = false
		a["break_next"] = false
		a["block_bonus"] = 0
		a["rush_bonus"] = 0
		a["used"] = []
		a["stun"] = 0.0
		a["whiff"] = 0.0
		a["boost"] = 0.0
		a["boost_mul"] = 1.0
		a["tackle_bonus"] = 0
		a["contest"] = 0.0
		a["has_ball"] = false
	if def_call == "blitz":
		for a in actors:
			if str(a["team"]) != offense_team and (str(a["role"]) == "DL" or str(a["role"]) == "LB"):
				a["rush_bonus"] = int(a["rush_bonus"]) + 6
	var qb := _qb()
	if started_pass:
		if not qb.is_empty():
			qb["order"] = "drop"
			var depth := -7.2 if off_form != "iform" else -6.2
			qb["dest_x"] = float(chains.los) + float(chains.dir) * depth
			qb["dest_y"] = float(qb["home_y"])
		for a in actors:
			if str(a["team"]) != offense_team:
				continue
			var slot := str(a["slot"])
			var is_target := slot.begins_with("WR") or slot == "TE" or slot == "RB" or (script_target_slot != "" and slot == script_target_slot)
			if is_target:
				if slot == "RB" and off_play == "play_action" and slot != script_target_slot:
					a["order"] = "fake"
				else:
					a["order"] = "route"
				a["route"] = _make_route(a)
				target_ids.append(int(a["id"]))
			elif str(a["role"]) == "OL" or slot == "FB":
				a["order"] = "block"
	else:
		var back := _ball_back()
		if not qb.is_empty():
			qb["order"] = "handoff"
		if not back.is_empty():
			back["order"] = "to_qb"
		for a in actors:
			if str(a["team"]) != offense_team:
				continue
			if not back.is_empty() and int(a["id"]) == int(back["id"]):
				continue
			if str(a["role"]) == "OL" or str(a["slot"]) == "FB" or str(a["role"]) == "TE" or str(a["role"]) == "RB":
				a["order"] = "block"
			elif str(a["role"]) == "WR":
				a["order"] = "stalk"
				a["dest_x"] = float(a["x"]) + float(chains.dir) * 7.0
				a["dest_y"] = float(a["y"])
	for a in actors:
		if str(a["team"]) == offense_team:
			continue
		if str(a["role"]) == "DL":
			a["order"] = "rush" if started_pass else "pursue"
		elif def_call == "blitz" and (str(a["slot"]) == "LB1" or str(a["slot"]) == "LB3"):
			a["order"] = "rush"
		elif not started_pass:
			a["order"] = "pursue"
		else:
			a["order"] = "zone"
			_set_zone(a)
	_pair_blocks()
	if def_call == "man" and started_pass:
		_pair_man()


func _set_zone(a: Dictionary) -> void:
	var slot := str(a["slot"])
	var depth := 6.0
	var y := float(a["home_y"])
	if slot.begins_with("S"):
		depth = 13.0
		y = 18.0 if slot == "S1" else 36.0
	elif slot.begins_with("CB"):
		depth = 7.0
		y = 6.0 if slot == "CB1" else 47.0
	elif slot.begins_with("LB"):
		depth = 5.0
	if def_form == "goal":
		depth = maxf(2.2, depth * 0.55)
	a["zone_x"] = float(chains.los) + float(chains.dir) * depth
	a["zone_y"] = y


func _pair_blocks() -> void:
	var blockers: Array = []
	for a in actors:
		if str(a["order"]) == "block":
			blockers.append(a)
	var defs: Array = []
	for a in actors:
		if str(a["team"]) != offense_team and (str(a["role"]) == "DL" or str(a["role"]) == "LB"):
			defs.append(a)
	var used := {}
	for b in blockers:
		var best: Dictionary = {}
		var best_d := 999.0
		for d in defs:
			if used.has(d["id"]):
				continue
			var dist := _dist(b, d)
			if dist < best_d:
				best_d = dist
				best = d
		if not best.is_empty():
			b["block_id"] = int(best["id"])
			used[best["id"]] = true
			if best_d < 2.8:
				b["engaged"] = true
				best["engaged"] = true


func _pair_man() -> void:
	var runners: Array = []
	for id in target_ids:
		runners.append(actors[int(id)])
	runners.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
	var dbs: Array = []
	for a in actors:
		if str(a["team"]) == offense_team:
			continue
		if str(a["order"]) == "rush":
			continue
		if str(a["role"]) in ["CB", "S", "LB"]:
			dbs.append(a)
	var used := {}
	for rec in runners:
		var best: Dictionary = {}
		var best_d := 999.0
		for db in dbs:
			if used.has(db["id"]):
				continue
			var dist := absf(float(db["y"]) - float(rec["y"]))
			if dist < best_d:
				best_d = dist
				best = db
		if not best.is_empty():
			best["order"] = "cover"
			best["cover_id"] = int(rec["id"])
			used[best["id"]] = true


func _make_route(a: Dictionary) -> Array:
	var style := "slant"
	var slot := str(a["slot"])
	if off_play == "deep" or off_play == "play_action":
		if slot == "WR1" or slot == "WR2":
			style = "go"
		elif slot == "WR3" or slot == "TE":
			style = "seam"
		else:
			style = "check"
	else:
		if slot == "RB":
			style = "flat"
		elif slot == "TE":
			style = "seam"
		else:
			style = "slant"
	var y := float(a["home_y"])
	var dx := 7.0
	var y1 := y
	match style:
		"go":
			dx = 18.0
		"seam":
			dx = 12.0
			y1 = clampf(y + (-4.0 if y > 27.0 else 4.0), 8.0, 46.0)
		"flat":
			dx = 3.5
			y1 = clampf(y + (-8.0 if y > 27.0 else 8.0), 3.0, 50.0)
		"check":
			dx = 4.5
			y1 = clampf(y, 4.0, 49.0)
		_:
			dx = 8.0
			y1 = y + (6.0 if y < 27.0 else -6.0)
	return [Vector2(float(chains.los) + float(chains.dir) * dx, clampf(y1, 1.6, 51.6))]


func _hole_y() -> float:
	if off_play == "run_left":
		return 12.0
	if off_play == "run_right":
		return 42.0
	return 27.0


# --- 模擬 -------------------------------------------------------------------

func _sim(delta: float) -> void:
	if phase != Phase.LIVE or resolving:
		return
	delta = minf(delta, 0.05)
	play_time += delta
	grace = maxf(0.0, grace - delta)
	for a in actors:
		a["stun"] = maxf(0.0, float(a["stun"]) - delta)
		a["whiff"] = maxf(0.0, float(a["whiff"]) - delta)
		if float(a["boost"]) > 0.0:
			a["boost"] = maxf(0.0, float(a["boost"]) - delta)
			if float(a["boost"]) <= 0.0:
				a["boost_mul"] = 1.0
		_tick_actor(a, delta)
		if str(a["order"]) != "carrier":
			a["y"] = clampf(float(a["y"]), 0.8, 52.4)
			a["x"] = clampf(float(a["x"]), 0.4, 119.6)
	if phase != Phase.LIVE:
		return
	if str(ball.get("mode", "")) == "held" and int(ball.get("holder", -1)) >= 0:
		var holder: Dictionary = actors[int(ball["holder"])]
		ball["x"] = holder["x"]
		ball["y"] = holder["y"]
	elif str(ball.get("mode", "")) == "air":
		_tick_air(delta)
		if phase != Phase.LIVE:
			return
	_check_handoff()
	if phase != Phase.LIVE:
		return
	_check_sack()
	if phase != Phase.LIVE:
		return
	_maybe_throw()
	if phase != Phase.LIVE:
		return
	_check_carrier_events()


func _tick_actor(a: Dictionary, delta: float) -> void:
	if bool(a["engaged"]) and str(a["order"]) != "block":
		return
	if off_play == "play_action" and play_time < 0.72 and str(a["role"]) == "LB" and str(a["team"]) != offense_team and str(a["order"]) != "rush":
		play_fact["pa_bit"] = true
		var rb := _rb()
		if not rb.is_empty():
			_move_toward(a, float(rb["x"]), float(rb["y"]), delta, 1.0)
			return
	var order := str(a["order"])
	if order == "block":
		_tick_block(a, delta)
	elif order == "rush":
		_tick_rush(a, delta)
	elif order == "pursue":
		_tick_pursue(a, delta)
	elif order == "route":
		_tick_route(a, delta)
	elif order == "cover":
		_tick_cover(a, delta)
	elif order == "zone":
		_tick_zone(a, delta)
	elif order == "drop":
		if _move_toward(a, float(a["dest_x"]), float(a["dest_y"]), delta, 0.9):
			a["order"] = "hold"
	elif order == "to_qb":
		var qb := _qb()
		if not qb.is_empty():
			_move_toward(a, float(qb["x"]), float(qb["y"]), delta, 1.05)
	elif order == "fake":
		if play_time < 0.7:
			_move_toward(a, float(chains.los) + float(chains.dir) * 2.4, _hole_y(), delta, 1.0)
		else:
			a["order"] = "route"
			if (a["route"] as Array).is_empty():
				a["route"] = _make_route(a)
	elif order == "stalk":
		_move_toward(a, float(a["dest_x"]), float(a["dest_y"]), delta, 0.55)
	elif order == "carrier":
		_tick_carrier(a, delta)
	elif order == "handoff":
		_move_toward(a, float(a["home_x"]), float(a["home_y"]), delta, 0.35)


func _move_toward(a: Dictionary, tx: float, ty: float, delta: float, mul: float) -> bool:
	var dx := tx - float(a["x"])
	var dy := ty - float(a["y"])
	var dist := sqrt(dx * dx + dy * dy)
	var sp := float(a["yps"]) * mul
	if float(a["boost"]) > 0.0:
		sp *= float(a["boost_mul"])
	if float(a["stun"]) > 0.0:
		sp *= 0.22
	if play_time > 4.2:
		sp *= lerpf(0.82, 1.0, clampf(float(a["stamina"]) / 110.0, 0.0, 1.0))
	var step := sp * delta
	if dist <= step or dist < 0.05:
		a["x"] = tx
		a["y"] = ty
		return true
	a["x"] = float(a["x"]) + dx / dist * step
	a["y"] = float(a["y"]) + dy / dist * step
	return false


func _tick_block(a: Dictionary, delta: float) -> void:
	var bid := int(a["block_id"])
	if bid < 0 or bid >= actors.size():
		_move_toward(a, float(chains.los) + float(chains.dir) * 0.8, float(a["y"]), delta, 0.7)
		return
	var d: Dictionary = actors[bid]
	if bool(d["shed"]):
		a["engaged"] = false
		_move_toward(a, float(d["x"]), float(d["y"]), delta, 0.65)
		return
	_move_toward(a, float(d["x"]) - float(chains.dir) * 0.7, float(d["y"]), delta, 0.85)
	if _dist(a, d) < 1.7:
		a["engaged"] = true
		d["engaged"] = true
		d["x"] = float(d["x"]) + float(chains.dir) * delta * 0.4
		a["x"] = float(a["x"]) + float(chains.dir) * delta * 0.25
		a["contest"] = float(a["contest"]) + delta
		if float(a["contest"]) >= 0.48:
			a["contest"] = 0.0
			var os := float(a["power"]) + float(a["block_bonus"]) + randf() * 15.0
			var ds := float(d["power"]) + float(d["rush_bonus"]) + randf() * 15.0
			if ds > os + 2.0:
				d["shed"] = true
				d["engaged"] = false
				a["engaged"] = false
				a["stun"] = 0.6


func _blocker_for(def_id: int) -> Dictionary:
	for a in actors:
		if str(a["order"]) == "block" and int(a.get("block_id", -1)) == def_id:
			return a
	return {}


func _contained_by_block(a: Dictionary, delta: float) -> bool:
	if bool(a["shed"]):
		return false
	var blocker := _blocker_for(int(a["id"]))
	if blocker.is_empty() or bool(blocker["shed"]):
		return false
	if _dist(a, blocker) < 2.5:
		a["engaged"] = true
		blocker["engaged"] = true
		return true
	_move_toward(a, float(blocker["x"]) + float(chains.dir) * 0.35, float(blocker["y"]), delta, 0.75)
	return true


func _tick_rush(a: Dictionary, delta: float) -> void:
	var qb := _qb()
	if qb.is_empty():
		return
	if _contained_by_block(a, delta):
		return
	var mul := 1.0 + float(a["rush_bonus"]) / 70.0
	_move_toward(a, float(qb["x"]), float(qb["y"]), delta, mul)


func _tick_pursue(a: Dictionary, delta: float) -> void:
	if str(ball.get("mode", "")) == "air":
		_move_toward(a, float(ball.get("tx", a["x"])), float(ball.get("ty", a["y"])), delta, 1.02)
		return
	if str(ball.get("mode", "")) != "held":
		return
	var c: Dictionary = actors[int(ball["holder"])]
	if not started_pass and not return_live:
		var progress := (float(c["x"]) - float(chains.los)) * float(chains.dir)
		if progress < 1.0:
			if _contained_by_block(a, delta):
				return
			var lane_y := float(a["home_y"])
			if str(a["role"]) == "LB" or str(a["role"]) == "S":
				lane_y = lerpf(float(a["home_y"]), float(c["y"]), 0.45)
			_move_toward(a, float(chains.los) + float(chains.dir) * 0.85, lane_y, delta, 0.95)
			return
	if _contained_by_block(a, delta):
		return
	_move_toward(a, float(c["x"]) + float(carrier_dir) * 0.7, float(c["y"]), delta, 1.0)


func _tick_route(a: Dictionary, delta: float) -> void:
	if str(ball.get("mode", "")) == "air" and int(a["id"]) == int(ball.get("intended", -2)):
		_move_toward(a, float(ball["tx"]), float(ball["ty"]), delta, 1.15)
		return
	var route: Array = a["route"]
	if int(a["route_i"]) >= route.size():
		_move_toward(a, float(a["x"]) + float(chains.dir) * 8.0, float(a["y"]), delta, 0.8)
		return
	var wp: Vector2 = route[int(a["route_i"])]
	if _move_toward(a, wp.x, wp.y, delta, 1.0):
		a["route_i"] = int(a["route_i"]) + 1


func _tick_cover(a: Dictionary, delta: float) -> void:
	if str(ball.get("mode", "")) == "air":
		_move_toward(a, float(ball["tx"]), float(ball["ty"]), delta, 1.06)
		return
	var cid := int(a["cover_id"])
	if cid < 0 or cid >= actors.size():
		_tick_zone(a, delta)
		return
	var t: Dictionary = actors[cid]
	_move_toward(a, float(t["x"]) + float(chains.dir) * 1.25, float(t["y"]), delta, 0.98)


func _tick_zone(a: Dictionary, delta: float) -> void:
	if str(ball.get("mode", "")) == "air":
		_move_toward(a, float(ball["tx"]), float(ball["ty"]), delta, 1.04)
	else:
		_move_toward(a, float(a["zone_x"]), float(a["zone_y"]), delta, 1.0)


func _tick_carrier(a: Dictionary, delta: float) -> void:
	var steer := sin(play_time * 1.3) * 2.4
	if return_live:
		var ty := clampf(float(a["y"]) + steer * 0.15, 2.0, 51.0)
		_move_toward(a, float(a["x"]) + float(carrier_dir) * 24.0, ty, delta, 1.0)
		return
	var progress := (float(a["x"]) - float(chains.los)) * float(chains.dir)
	var hy := _hole_y()
	var tx: float
	var ty2: float
	if progress < 1.35:
		tx = float(chains.los) + float(chains.dir) * 1.8
		ty2 = hy
	else:
		tx = float(a["x"]) + float(chains.dir) * 36.0
		ty2 = clampf(hy + steer, 2.0, 51.0)
	_move_toward(a, tx, ty2, delta, 1.0)


func _check_handoff() -> void:
	if started_pass or handed or str(ball.get("mode", "")) != "held":
		return
	var qb := _qb()
	var back := _ball_back()
	if qb.is_empty() or back.is_empty():
		return
	var limit := 0.24 if off_form != "iform" else 0.4
	if play_time >= limit or _dist(qb, back) < 1.75:
		_give(back)
		handed = true
		back["order"] = "carrier"
		qb["order"] = "hold"
		grace = 0.1
		_try_script_actor(back, ["run"])


func _check_sack() -> void:
	if not started_pass or str(ball.get("mode", "")) != "held" or play_time < 0.38:
		return
	var qb := _qb()
	if qb.is_empty() or int(ball.get("holder", -1)) != int(qb["id"]):
		return
	for a in actors:
		if str(a["team"]) == offense_team or bool(a["engaged"]) or float(a["stun"]) > 0.0:
			continue
		if str(a["order"]) != "rush" and str(a["order"]) != "pursue":
			continue
		if _dist(a, qb) < 1.16:
			_offer_or_resolve(a, qb)
			return


func _maybe_throw() -> void:
	if not started_pass or str(ball.get("mode", "")) != "held":
		return
	var qb := _qb()
	if qb.is_empty() or int(ball.get("holder", -1)) != int(qb["id"]):
		return
	var when := 1.25
	if off_play == "deep":
		when = 1.65
	elif off_play == "play_action":
		when = 1.85
	if play_time > when:
		_try_script_actor(qb, ["pass"])
		_throw_scripted()


func _throw_scripted() -> void:
	if script_target_slot != "":
		var rec := _slot_actor(offense_team, script_target_slot)
		if not rec.is_empty() and int(rec["id"]) in target_ids:
			_throw_to_id(int(rec["id"]))
			return
	_throw_to_best()


func _throw_to_best() -> void:
	if target_ids.is_empty():
		return
	var best_id := int(target_ids[0])
	var best := -999.0
	for id in target_ids:
		var rec: Dictionary = actors[int(id)]
		var near := _nearest_opponent(rec)
		var sep := 8.0 if near.is_empty() else _dist(rec, near)
		if sep > best:
			best = sep
			best_id = int(id)
	selected_target = target_ids.find(best_id)
	_throw_to_id(best_id)


func _throw_to_id(actor_id: int) -> void:
	if phase != Phase.LIVE or not started_pass or str(ball.get("mode", "")) != "held":
		return
	var qb := _qb()
	if qb.is_empty() or int(ball.get("holder", -1)) != int(qb["id"]):
		return
	if actor_id < 0 or actor_id >= actors.size():
		return
	var rec: Dictionary = actors[actor_id]
	var dest := _predict_point(rec)
	var dist := Vector2(float(qb["x"]), float(qb["y"])).distance_to(dest)
	var speed := (15.5 + float(qb["passing"]) / 11.0) * maxf(0.4, pass_flight_mul)
	ball = {
		"mode": "air",
		"x": float(qb["x"]),
		"y": float(qb["y"]),
		"z": 0.0,
		"fx": float(qb["x"]),
		"fy": float(qb["y"]),
		"tx": dest.x,
		"ty": dest.y,
		"t": 0.0,
		"dur": clampf(dist / speed, 0.34, 1.65),
		"intended": actor_id,
		"holder": -1,
		"acc_bonus": pass_acc_bonus,
		"catch_bonus": 0.0,
		"sky": false,
		"int_bonus": 0.0,
		"int_actor": -1,
	}
	qb["has_ball"] = false
	_log("傳向 %s" % str(rec["pname"]))
	_try_script_actor(rec, ["catch", "route"])
	_maybe_cpu_on_throw(rec)


func _predict_point(rec: Dictionary) -> Vector2:
	var route: Array = rec["route"]
	if int(rec["route_i"]) < route.size():
		return route[int(rec["route_i"])]
	return Vector2(float(rec["x"]) + float(chains.dir) * 5.5, clampf(float(rec["y"]), 2.0, 51.0))


func _tick_air(delta: float) -> void:
	if not cpu_air_checked:
		cpu_air_checked = true
		_maybe_cpu_air()
	ball["t"] = float(ball["t"]) + delta
	var u := clampf(float(ball["t"]) / maxf(0.05, float(ball["dur"])), 0.0, 1.0)
	ball["x"] = lerpf(float(ball["fx"]), float(ball["tx"]), u)
	ball["y"] = lerpf(float(ball["fy"]), float(ball["ty"]), u)
	ball["z"] = sin(u * PI)
	if u >= 1.0:
		_resolve_catch()


func _resolve_catch() -> void:
	if phase != Phase.LIVE:
		return
	var rec: Dictionary = actors[int(ball["intended"])]
	var landing := Vector2(float(ball["tx"]), float(ball["ty"]))
	var rec_dist := _dist_xy(rec, landing.x, landing.y)
	var nearest := _nearest_opponent(rec)
	var sep := 8.0 if nearest.is_empty() else _dist(rec, nearest)
	var sky := bool(ball.get("sky", false))
	if rec_dist > (4.3 if sky else 3.15):
		_note_pass("air", rec, nearest, sep)
		_end_incomplete("傳球落空")
		return
	_try_user_intercept_window()
	var off_score := float(rec["catching"]) + sep * 8.0 + float(ball.get("catch_bonus", 0.0)) + float(ball.get("acc_bonus", 0.0)) + randf() * 16.0
	var def_score := 0.0
	var near_landing := 99.0
	if not nearest.is_empty():
		near_landing = _dist_xy(nearest, landing.x, landing.y)
		def_score = float(nearest["intercept"]) + (12.0 if sep < 2.15 else 0.0) + randf() * 16.0
		if int(ball.get("int_actor", -1)) == int(nearest["id"]):
			def_score += float(ball.get("int_bonus", 0.0))
	if not nearest.is_empty() and near_landing < CONTEST_LANDING and sep < CONTEST_SEP and def_score > off_score + 6.0:
		_note_pass("int", rec, nearest, sep)
		_begin_interception(nearest)
	elif off_score + (8.0 if sky else 0.0) >= def_score:
		_note_pass("catch", rec, nearest, sep)
		_begin_catch(rec)
	else:
		_note_pass("inc", rec, nearest, sep)
		_end_incomplete("傳球不成功")


func _begin_catch(rec: Dictionary) -> void:
	for a in actors:
		a["engaged"] = false
		if str(a["team"]) != str(rec["team"]):
			a["order"] = "pursue"
			a["shed"] = true
	_give(rec)
	rec["order"] = "carrier"
	carrier_dir = chains.dir
	grace = 0.22
	_log("%s 接球" % str(rec["pname"]))


func _begin_interception(defn: Dictionary) -> void:
	if defn["team"] == "player":
		player_int += 1
	else:
		cpu_int += 1
	_banner("攔截", str(defn["team"]))
	_fx(float(defn["x"]), float(defn["y"]), Color("9ad0ff"))
	if ChainsScript.crossed_goal(float(ball["tx"]), chains.dir):
		_give_touchback(str(defn["team"]), "%s 在端區攔截，觸地" % str(defn["pname"]))
		return
	return_live = true
	return_until = play_time + 2.35
	grace = 0.42
	carrier_dir = -chains.dir
	for a in actors:
		a["engaged"] = false
		a["shed"] = true
		if int(a["id"]) == int(defn["id"]):
			a["order"] = "carrier"
		elif str(a["team"]) == str(defn["team"]):
			a["order"] = "hold"
		else:
			a["order"] = "pursue"
	_give(defn)
	_log("攔截！%s" % str(defn["pname"]))


func _check_carrier_events() -> void:
	if str(ball.get("mode", "")) != "held":
		return
	var hid := int(ball.get("holder", -1))
	if hid < 0 or hid >= actors.size():
		return
	var c: Dictionary = actors[hid]
	var running := str(c["order"]) == "carrier" or return_live
	if running and not return_live and chains.dist_to_goal(float(c["x"])) <= 14.0:
		_try_script_actor(c, ["dive"])
	if not running:
		if play_time > 8.6:
			_end_regulated("拖延吹停", float(c["x"]), "down")
		return
	if ChainsScript.crossed_goal(float(c["x"]), carrier_dir):
		end_team = str(c["team"])
		_end_td()
		return
	if float(c["y"]) < 0.55 or float(c["y"]) > 52.75:
		if return_live:
			_end_return(float(c["x"]), "回攻出界")
		else:
			_end_regulated("出界", float(c["x"]), "oob")
		return
	if ChainsScript.in_own_endzone(float(c["x"]), carrier_dir):
		_end_safety()
		return
	if return_live and play_time > return_until:
		_end_return(float(c["x"]), "攔截回攻")
		return
	if play_time > 8.4:
		if return_live:
			_end_return(float(c["x"]), "回攻倒地")
		else:
			_end_regulated("吹哨", float(c["x"]), "down")
		return
	if grace <= 0.0:
		_check_tackle(c)


func _check_tackle(carrier: Dictionary) -> void:
	if not pending_tackle.is_empty():
		return
	for a in actors:
		if str(a["team"]) == str(carrier["team"]):
			continue
		if bool(a["engaged"]) and not bool(a["shed"]):
			continue
		if float(a["stun"]) > 0.0 or float(a["whiff"]) > 0.0:
			continue
		if _dist(a, carrier) < 1.18:
			_offer_or_resolve(a, carrier)
			return


func _offer_or_resolve(defn: Dictionary, carrier: Dictionary) -> void:
	_try_script_actor(carrier, ["stiff", "run", "dive"])
	_try_script_actor(defn, ["tackle"])
	_fire_user_tackle(defn)
	_cpu_try_contact(defn, carrier)
	_resolve_contact(defn, carrier)


func _finish_pending() -> void:
	if pending_tackle.is_empty() or phase != Phase.LIVE:
		pending_tackle = {}
		return
	var defn: Dictionary = actors[int(pending_tackle["def"])]
	var car: Dictionary = actors[int(pending_tackle["car"])]
	pending_tackle = {}
	if hissatsu_slow <= 0.0:
		Engine.time_scale = 1.0
	if ChainsScript.crossed_goal(float(car["x"]), carrier_dir):
		end_team = str(car["team"])
		_end_td()
		return
	_resolve_contact(defn, car)


func _resolve_contact(defn: Dictionary, carrier: Dictionary) -> void:
	if phase != Phase.LIVE or resolving:
		return
	if bool(carrier.get("break_next", false)):
		carrier["break_next"] = false
		_whiff(defn, carrier, "特殊技甩開")
		return
	if breaks >= 3:
		_down_carrier(defn, carrier)
		return
	var off_score := float(carrier["power"]) * 0.48 + float(carrier["yps"]) * 3.1 + randf() * 18.0
	var def_score := float(defn["power"]) * 0.5 + float(defn["intercept"]) * 0.38 + float(defn["rush_bonus"]) + float(defn.get("tackle_bonus", 0)) + randf() * 18.0
	if def_score >= off_score:
		_down_carrier(defn, carrier)
	else:
		breaks += 1
		_whiff(defn, carrier, "掙脫擒抱")


func _whiff(defn: Dictionary, carrier: Dictionary, word: String) -> void:
	defn["whiff"] = 0.85
	defn["stun"] = 0.32
	carrier["x"] = float(carrier["x"]) + float(carrier_dir) * 1.2
	_log("%s %s" % [word, str(carrier["pname"])])
	if ChainsScript.crossed_goal(float(carrier["x"]), carrier_dir):
		end_team = str(carrier["team"])
		_end_td()


func _down_carrier(defn: Dictionary, carrier: Dictionary) -> void:
	var x := float(carrier["x"])
	if return_live:
		_end_return(x, "%s 擒抱" % str(defn["pname"]))
		return
	var behind := (x - float(chains.los)) * float(chains.dir) < -0.4
	var sack := behind and started_pass and str(carrier["slot"]) == "QB"
	var existing := str(play_fact.get("kind", ""))
	if existing not in ["catch", "inc", "int", "air"]:
		_note_contact("sack" if sack else "run", defn, carrier)
	var prefix := "%s 擒殺" % str(defn["pname"]) if sack else "%s 擒抱" % str(defn["pname"])
	_end_regulated(prefix, x, "down")


# --- 死球與分數 -------------------------------------------------------------

func _end_td() -> void:
	if resolving or phase != Phase.LIVE:
		return
	var team := end_team
	_add_score(team, 6)
	if team == "player" and offense_team == "player" and not return_live:
		_add_yards(chains.dist_to_goal())
	_burn(18.0)
	play_fact["result"] = "td"
	if float(play_fact.get("gain", -1.0)) < 0.0:
		play_fact["gain"] = float(snap_read.get("dist", 0.0))
	var text := "達陣！%s +6" % _team_name(team)
	if quarter >= 5:
		_present(text + "\n延長賽結束", "final", 1.4)
		return
	pat_team = team
	_present(text + "\n準備附加分", "pat", 1.05)


func _end_safety() -> void:
	if resolving or phase != Phase.LIVE:
		return
	var carrier: Dictionary = actors[int(ball["holder"])]
	var team := _other(str(carrier["team"]))
	_add_score(team, 2)
	_burn(26.0)
	play_fact["result"] = "safety"
	var per := _consume_period()
	_present("安全得分！%s +2%s" % [_team_name(team), _note()], _period_action(per, "mid_" + team), 1.3)


func _end_regulated(prefix: String, spot: float, clock_key: String) -> void:
	if resolving or phase != Phase.LIVE:
		return
	if ChainsScript.crossed_goal(spot, chains.dir):
		end_team = offense_team
		_end_td()
		return
	if ChainsScript.in_own_endzone(spot, chains.dir):
		_end_safety()
		return
	var los0 := float(chains.los)
	var dir0 := int(chains.dir)
	var result: Dictionary = chains.apply_spot(spot)
	var gain := (clampf(spot, 10.0, 110.0) - los0) * float(dir0)
	_add_yards(gain)
	_burn(22.0 if clock_key == "oob" else randf_range(28.0, 36.0))
	play_fact["gain"] = gain
	play_fact["result"] = str(result["type"])
	var text := "%s  %s" % [prefix, _fmt_gain(gain)]
	if str(result["type"]) == "first":
		text += "\n首攻！"
	elif str(result["type"]) == "turnover":
		_flip_ball_to(_other(offense_team), float(chains.los))
		text += "\n四檔未過，攻守交換"
	text += "\n" + _situation_short()
	var per := _consume_period()
	_present(text + _note(), _period_action(per, "presnap"), 1.15)


func _end_incomplete(prefix: String) -> void:
	if resolving or phase != Phase.LIVE:
		return
	_burn(6.0)
	var result: Dictionary = chains.apply_incomplete()
	play_fact["gain"] = 0.0
	play_fact["result"] = str(result["type"])
	var text := prefix
	if str(result["type"]) == "turnover":
		_flip_ball_to(_other(offense_team), float(chains.los))
		text += "\n四檔未過，攻守交換"
	text += "\n" + _situation_short()
	var per := _consume_period()
	_present(text + _note(), _period_action(per, "presnap"), 1.05)


func _end_return(x: float, prefix: String) -> void:
	if resolving or phase != Phase.LIVE:
		return
	var team := str(actors[int(ball["holder"])]["team"])
	if ChainsScript.in_own_endzone(x, carrier_dir):
		_give_touchback(team, prefix + "，在端區倒地")
		return
	var spot := clampf(x, 10.0, 110.0)
	offense_team = team
	chains.reset_drive(spot, carrier_dir)
	return_live = false
	_burn(24.0)
	var per := _consume_period()
	var text := "%s\n%s 在 %s 進攻" % [prefix, _team_name(team), _spot_words(spot)]
	_present(text + _note(), _period_action(per, "presnap"), 1.15)


func _give_touchback(team: String, text: String) -> void:
	if resolving and phase != Phase.LIVE:
		return
	var d := 1 if team == "player" else -1
	offense_team = team
	chains.reset_drive(ChainsScript.own_yard(d, 20.0), d)
	return_live = false
	_burn(8.0)
	var per := _consume_period()
	_present(text + "\n%s 從 20 碼線進攻%s" % [_team_name(team), _note()], _period_action(per, "presnap"), 1.15)


func _flip_ball_to(team: String, at_x: float) -> void:
	var new_dir := -int(chains.dir)
	offense_team = team
	chains.reset_drive(at_x, new_dir)


func _add_score(team: String, pts: int) -> void:
	if team == "player":
		score_p += pts
	else:
		score_c += pts


func _add_yards(gain: float) -> void:
	if return_live or offense_team != "player":
		return
	var n := int(round(gain))
	if started_pass:
		pass_yards += n
	else:
		rush_yards += n


func _remember_down(play_override: String = "") -> void:
	snap_read = {
		"down": chains.down,
		"ytg": chains.yards_to_go(),
		"dist": chains.dist_to_goal(),
		"goal": chains.is_goal_to_go(),
		"play": play_override if play_override != "" else off_play,
		"call": def_call,
		"user_off": offense_team == "player",
		"pending": true,
	}
	play_fact = {}


func _note_fact(kind: String, fields: Dictionary) -> void:
	var pa := bool(play_fact.get("pa_bit", false))
	play_fact = fields.duplicate()
	play_fact["kind"] = kind
	if pa:
		play_fact["pa_bit"] = true


func _note_pass(kind: String, rec: Dictionary, nearest: Dictionary, sep: float) -> void:
	_note_fact(kind, {
		"sep": sep,
		"order": "" if nearest.is_empty() else str(nearest.get("order", "")),
		"off_name": str(rec.get("pname", "")),
		"def_name": "" if nearest.is_empty() else str(nearest.get("pname", "")),
		"off_stat": int(rec.get("catching", 0)),
		"def_stat": 0 if nearest.is_empty() else int(nearest.get("intercept", 0)),
		"role": str(rec.get("role", "")),
	})


func _note_contact(kind: String, defn: Dictionary, carrier: Dictionary) -> void:
	_note_fact(kind, {
		"off_name": str(carrier.get("pname", "")),
		"def_name": str(defn.get("pname", "")),
		"off_pow": int(carrier.get("power", 0)),
		"def_pow": int(defn.get("power", 0)),
		"off_spd": int(carrier.get("speed", 0)),
		"def_spd": int(defn.get("speed", 0)),
	})


func _down_why() -> String:
	if not bool(snap_read.get("pending", false)):
		return ""
	snap_read["pending"] = false
	if str(play_fact.get("kind", "")) == "":
		var play := str(snap_read.get("play", ""))
		if play.begins_with("run"):
			play_fact["kind"] = "run"
		elif play in ["short", "deep", "play_action"]:
			play_fact["kind"] = "inc"
		elif play in ["fg", "punt"]:
			play_fact["kind"] = play
	return str(Playbook.why_line(snap_read, play_fact))


func _present(text: String, action: String, hold: float = 1.15) -> void:
	if phase == Phase.GAME_OVER:
		return
	if resolving and phase == Phase.RESOLVE:
		return
	resolving = true
	pending_tackle = {}
	Engine.time_scale = 1.0
	hissatsu_slow = 0.0
	var why := _down_why()
	if why != "":
		text += "\n" + why
		hold = minf(1.75, hold + 0.4)
	var shown := text
	if clash_line != "":
		shown = clash_line + "\n" + text
		hold = maxf(hold, 1.8)
		clash_line = ""
		clash_hold = 0.0
	next_action = action
	resolve_left = hold
	phase = Phase.RESOLVE
	center_label.visible = true
	center_label.add_theme_font_size_override("font_size", 26 if why != "" else 30)
	center_label.text = shown
	_log(text.replace("\n", " · "))
	_layout_between()


func _do_next() -> void:
	center_label.visible = false
	resolving = false
	var action := next_action
	next_action = ""
	if action == "presnap":
		_continue_drive()
	elif action == "pat":
		_start_pre_kick("pat")
	elif action == "kick_player":
		_new_drive("player")
	elif action == "kick_cpu":
		_new_drive("cpu")
	elif action == "mid_player":
		_new_drive("player", 60.0)
	elif action == "mid_cpu":
		_new_drive("cpu", 60.0)
	elif action == "final":
		_finish_game()
	else:
		push_error("未知的比賽流程：" + action)
		_continue_drive()


func _finish_game() -> void:
	phase = Phase.GAME_OVER
	Engine.time_scale = 1.0
	center_label.visible = false
	var headline := "平手"
	if score_p > score_c:
		headline = "勝利"
	elif score_p < score_c:
		headline = "落敗"
	var summary := "跑陣 %d 碼　傳球 %d 碼\n我方攔截 %d　失球 %d　特殊技 %d 次" % [rush_yards, pass_yards, player_int, cpu_int, tech_count]
	if not recorded and not suppress_save and not autoplay:
		GameState.finish_match(score_p, score_c, summary)
		recorded = true
	else:
		recorded = true
	end_label.text = "%s\n閃電 %d  -  %d %s\n\n%s\n\n球探點已結算，回到總部進入下一週。" % [headline, score_p, score_c, _team_name("cpu"), summary]
	if suppress_save or autoplay:
		end_label.text = "%s\n%d - %d\n%s" % [headline, score_p, score_c, summary]
	end_panel.visible = true
	_clear_box(action_box)


# --- 踢球 -------------------------------------------------------------------

func _start_pre_kick(kind: String) -> void:
	kick_kind = kind
	kick_boost = 0
	kick_good = false
	live_hissatsu.clear()
	cpu_tech_used = false
	clash_hold = 0.0
	clash_line = ""
	phase = Phase.PRE_KICK
	var team := offense_team
	if kind == "pat":
		team = pat_team
	var slot := "P" if kind == "punt" else "K"
	var p := _player_for(team, slot)
	if p == null:
		p = _player_for(team, "K" if slot == "P" else "P")
	if p == null:
		snap_read["pending"] = false
		_present("沒有踢球員", "presnap", 0.8)
		return
	if kind == "pat":
		snap_read["pending"] = false
	else:
		_remember_down(kind)
	var perf := 1.0
	var bonus := 0 if team == "player" else GameState.week_bonus()
	kick_actor = Runtime.make_actor(p, team, slot, bonus, perf)
	if tp_memory.has(str(kick_actor["uid"])):
		kick_actor["tp"] = mini(int(kick_actor["tp_max"]), int(tp_memory[str(kick_actor["uid"])]))
	kick_actor["id"] = -5
	_layout_kick()
	cam_origin_x = float(chains.los)
	cam_cut = true
	if team != "player":
		var act := _first_action_on(kick_actor, ["kick", "punt"])
		if not act.is_empty() and randf() > 0.42:
			act["kick"] = true
			_activate(act)
		kick_think = 0.55
	elif autoplay:
		kick_think = 0.05
		var act2 := _first_action_on(kick_actor, ["kick", "punt"])
		if not act2.is_empty() and randf() > 0.7:
			act2["kick"] = true
			_activate(act2)
	else:
		_apply_player_kick_tech()
		kick_think = 0.35


func _start_kick_anim() -> void:
	if phase != Phase.PRE_KICK:
		return
	phase = Phase.KICK_ANIM
	kick_t = 0.0
	kick_dur = 1.05
	tp_memory[str(kick_actor["uid"])] = int(kick_actor["tp"])
	var d := int(chains.dir)
	if kick_kind == "pat":
		d = 1 if pat_team == "player" else -1
	var from_x := float(chains.los) - float(d) * 7.0
	var goal := 110.0 if d > 0 else 10.0
	if kick_kind == "punt":
		var dist := 31.0 + float(kick_actor["passing"]) * 0.17 + randf_range(-3.0, 5.0) + float(kick_boost) * 0.45
		var landing := float(chains.los) + float(d) * dist
		kick_from = Vector2(from_x, 27.0)
		kick_to = Vector2(landing, clampf(27.0 + randf_range(-6, 6), 6, 47))
		kick_meta = {"landing": landing, "dist": dist, "dir": d}
		_log("棄踢約 %d 碼" % int(round(dist)))
	elif kick_kind == "pat":
		var skill := float(kick_actor["passing"]) + float(kick_boost)
		var chance := clampf(78.0 + (skill - 60.0) * 0.55, 60.0, 98.0)
		kick_good = randf() * 100.0 < chance
		kick_from = Vector2(goal - float(d) * 15.0, 27.0)
		kick_to = Vector2(goal + float(d) * 5.0, 27.0 if kick_good else 14.0)
	else:
		var dist_yd := chains.dist_to_goal() + 17.0
		var skill2 := float(kick_actor["passing"]) + float(kick_boost)
		var chance2 := 108.0 - dist_yd * 1.35 + (skill2 - 60.0) * 0.85
		chance2 = clampf(chance2, 6.0, 96.0)
		kick_good = randf() * 100.0 < chance2
		kick_from = Vector2(from_x, 27.0)
		kick_to = Vector2(goal + float(d) * 3.0, 26.5 if kick_good else 12.0)
		kick_meta = {"dist": dist_yd, "chance": chance2}
		_log("射門 %.0f 碼，機率 %.0f%%" % [dist_yd, chance2])
	ball = {"mode": "air", "x": kick_from.x, "y": kick_from.y, "z": 0.0, "fx": kick_from.x, "fy": kick_from.y, "tx": kick_to.x, "ty": kick_to.y, "t": 0.0, "dur": kick_dur, "holder": -1}
	cam_origin_x = float(ball["x"])
	cam_cut = true
	_layout_between()
	_aim_camera(1.0)


func _tick_kick(delta: float) -> void:
	kick_t += delta
	var u := clampf(kick_t / kick_dur, 0.0, 1.0)
	ball["x"] = lerpf(kick_from.x, kick_to.x, u)
	ball["y"] = lerpf(kick_from.y, kick_to.y, u)
	ball["z"] = sin(u * PI)
	ball["mode"] = "air"
	if u < 1.0:
		return
	if kick_kind == "pat":
		_finish_pat()
	elif kick_kind == "fg":
		_finish_fg()
	else:
		_finish_punt()


func _finish_pat() -> void:
	if kick_good:
		_add_score(pat_team, 1)
	if quarter >= 5 and score_p != score_c:
		_present(("附加分成功" if kick_good else "附加分失敗") + "\n比賽結束", "final", 1.2)
		return
	var per := _consume_period()
	var other := _other(pat_team)
	var text := "附加分成功 +1" if kick_good else "附加分失敗"
	_present(text + _note(), _period_action(per, "kick_" + other), 1.05)


func _finish_fg() -> void:
	play_fact["kind"] = "fg"
	play_fact["good"] = kick_good
	play_fact["dist"] = float(kick_meta.get("dist", chains.dist_to_goal() + 17.0))
	if kick_good:
		_add_score(offense_team, 3)
		if quarter >= 5 and score_p != score_c:
			_present("射門成功 +3\n比賽結束", "final", 1.2)
			return
		var per := _consume_period()
		_present("射門成功 +3" + _note(), _period_action(per, "kick_" + _other(offense_team)), 1.1)
		return
	var ytg := chains.dist_to_goal()
	var spot := float(chains.los)
	var old_dir := int(chains.dir)
	if ytg < 20.0:
		spot = chains.attack_goal() - float(old_dir) * 20.0
	offense_team = _other(offense_team)
	chains.reset_drive(spot, -old_dir)
	_burn(6.0)
	var per2 := _consume_period()
	_present("射門失敗\n%s 在 %s 進攻%s" % [_team_name(offense_team), _spot_words(chains.los), _note()], _period_action(per2, "presnap"), 1.15)


func _finish_punt() -> void:
	play_fact["kind"] = "punt"
	var d := int(kick_meta["dir"])
	var landing := float(kick_meta["landing"])
	var recv := _other(offense_team)
	if ChainsScript.crossed_goal(landing, d):
		var nd := 1 if recv == "player" else -1
		offense_team = recv
		chains.reset_drive(ChainsScript.own_yard(nd, 20.0), nd)
		_burn(8.0)
		var per := _consume_period()
		_present("棄踢進端區，觸地\n%s 從 20 碼線進攻%s" % [_team_name(recv), _note()], _period_action(per, "presnap"), 1.1)
		return
	var ret := randf_range(3.0, 10.0)
	var spot := landing - float(d) * ret
	if ChainsScript.crossed_goal(spot, -d):
		_add_score(recv, 6)
		_burn(16.0)
		pat_team = recv
		if quarter >= 5:
			_present("棄踢回攻達陣！", "final", 1.2)
		else:
			_present("棄踢回攻達陣！", "pat", 1.05)
		return
	spot = clampf(spot, 10.0, 110.0)
	offense_team = recv
	chains.reset_drive(spot, -d)
	_burn(10.0)
	var per2 := _consume_period()
	_present("棄踢 %.0f 碼，回攻 %.0f 碼\n%s%s" % [float(kick_meta["dist"]), ret, _situation_short(), _note()], _period_action(per2, "presnap"), 1.15)


# --- 回合指令 ---------------------------------------------------------------

func _commit_command() -> void:
	var tactic := _tactic_by_id(tactic_id)
	if tactic.is_empty():
		return
	var play := str(tactic["play"])
	if play != "":
		off_play = play
	if str(tactic["def"]) != "":
		def_call = str(tactic["def"])
	script_uid = ""
	script_tech = ""
	script_done = true
	script_target_slot = ""
	script_carrier_slot = ""
	script_caption = ""
	script_label = str(tactic["label"])
	if str(tactic["def"]) != "":
		script_label = "全員" + script_label
		cmd_uid = ""
		cmd_slot = ""
		cmd_id = ""
	elif cmd_id != "":
		var subject := _command_subject()
		var tech := _tech_on(subject, cmd_id)
		if not subject.is_empty() and not tech.is_empty():
			script_uid = str(subject["uid"])
			script_tech = cmd_id
			script_done = false
			script_caption = str(tech["name"])
			script_label = "%s・%s・%s" % [str(tactic["label"]), _short_name(str(subject["pname"])), script_caption]
			var kind := str(tech["kind"])
			var role := str(subject["role"])
			if play.begins_with("run") and kind in ["run", "stiff", "dive"] and (role == "RB" or cmd_slot == "FB"):
				script_carrier_slot = cmd_slot
			if kind in ["catch", "route"]:
				script_target_slot = cmd_slot
	var kick := str(tactic["kick"])
	if kick != "":
		kick_script_tech = script_tech
		_start_pre_kick(kick)
		return
	_snap()


func _arm_live_script() -> void:
	var a := _actor_by_uid(script_uid)
	if a.is_empty():
		return
	a["boost"] = 3.4
	a["boost_mul"] = 1.12
	if script_tech == "" or script_done:
		return
	var tech := _tech_on(a, script_tech)
	if tech.is_empty():
		script_done = true
		return
	var kind := str(tech["kind"])
	if kind == "block" or kind == "blitz":
		_try_script_actor(a, [kind])
	elif kind == "tackle":
		a["order"] = "pursue"
		a["shed"] = true
		a["engaged"] = false


func _user_on_defense() -> bool:
	return offense_team != "player"


func _defense_hissatsu_kinds() -> Array:
	match def_call:
		"man", "zone":
			return ["intercept", "tackle"]
		"blitz":
			return ["blitz", "tackle"]
	return []


func _ready_tech(actor: Dictionary, kinds: Array) -> Dictionary:
	if actor.is_empty():
		return {}
	for tech in actor.get("techs", []):
		var kind := str(tech.get("kind", ""))
		if not kinds.has(kind) or not _tech_allowed(actor, kind):
			continue
		if _tech_used(actor, str(tech.get("id", ""))) or int(actor.get("tp", 0)) < int(tech.get("cost", 0)):
			continue
		return tech
	return {}


func _nearest_user_defender(landing: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := 999.0
	for a in actors:
		if str(a.get("team", "")) != "player":
			continue
		var d := _dist_xy(a, landing.x, landing.y)
		if d < bd:
			bd = d
			best = a
	return best


func _user_intercept_action(landing: Vector2, receiver: Dictionary) -> Dictionary:
	if user_int_done or not _user_on_defense():
		return {}
	if not _defense_hissatsu_kinds().has("intercept"):
		return {}
	var nearest := _nearest_user_defender(landing)
	if nearest.is_empty():
		return {}
	if _dist_xy(nearest, landing.x, landing.y) >= CONTEST_LANDING:
		return {}
	if not receiver.is_empty() and _dist(nearest, receiver) >= CONTEST_SEP:
		return {}
	if not receiver.is_empty():
		var opp := _nearest_opponent(receiver)
		if opp.is_empty() or int(opp.get("id", -1)) != int(nearest.get("id", -2)):
			return {}
	var tech := _ready_tech(nearest, ["intercept"])
	if tech.is_empty():
		return {}
	return {"actor": int(nearest["id"]), "tech": tech, "kick": false}


func _try_user_intercept_window() -> void:
	if str(ball.get("mode", "")) != "air":
		return
	var id := int(ball.get("intended", -1))
	if id < 0 or id >= actors.size():
		return
	var rec: Dictionary = actors[id]
	var landing := Vector2(float(ball.get("tx", 0.0)), float(ball.get("ty", 0.0)))
	var action := _user_intercept_action(landing, rec)
	if action.is_empty():
		return
	user_int_done = true
	_activate(action)


func _user_blitz_action() -> Dictionary:
	if user_blitz_done or not _user_on_defense() or def_call != "blitz":
		return {}
	var best: Dictionary = {}
	var best_power := -1
	for a in actors:
		if str(a.get("team", "")) != "player":
			continue
		var tech := _ready_tech(a, ["blitz"])
		if tech.is_empty():
			continue
		var power := int(a.get("power", 0))
		if power > best_power:
			best_power = power
			best = {"actor": int(a["id"]), "tech": tech, "kick": false}
	return best


func _user_defense_blitz() -> void:
	var action := _user_blitz_action()
	if action.is_empty():
		return
	user_blitz_done = true
	_activate(action)


func _user_tackle_action(defn: Dictionary) -> Dictionary:
	if user_tackle_done or not _user_on_defense():
		return {}
	if str(defn.get("team", "")) != "player":
		return {}
	if not _defense_hissatsu_kinds().has("tackle"):
		return {}
	var tech := _ready_tech(defn, ["tackle"])
	if tech.is_empty():
		return {}
	return {"actor": int(defn["id"]), "tech": tech, "kick": false}


func _fire_user_tackle(defn: Dictionary) -> void:
	var action := _user_tackle_action(defn)
	if action.is_empty():
		return
	user_tackle_done = true
	_activate(action)


func _try_script_actor(actor: Dictionary, kinds: Array) -> void:
	if script_done or actor.is_empty() or script_tech == "":
		return
	if str(actor["uid"]) != script_uid:
		return
	var tech := _tech_on(actor, script_tech)
	if tech.is_empty():
		script_done = true
		return
	if not kinds.has(str(tech["kind"])):
		return
	if int(actor["tp"]) < int(tech["cost"]) or _tech_used(actor, script_tech):
		script_done = true
		return
	_activate({"actor": int(actor["id"]), "tech": tech, "kick": false})
	script_done = true


func _apply_player_kick_tech() -> void:
	if str(kick_actor.get("team", "")) != "player":
		return
	var want := kick_script_tech
	kick_script_tech = ""
	if want == "" and kick_kind == "pat":
		var act := _first_action_on(kick_actor, ["kick"])
		if act.is_empty():
			return
		act["kick"] = true
		_activate(act)
		return
	if want == "":
		return
	var tech := _tech_on(kick_actor, want)
	if tech.is_empty() or int(kick_actor["tp"]) < int(tech["cost"]):
		return
	_activate({"actor": int(kick_actor["id"]), "tech": tech, "kick": true})


func _command_subject() -> Dictionary:
	if cmd_slot == "K" or cmd_slot == "P":
		if offense_team != "player":
			return {}
		if cmd_slot == "K" and tactic_id != "fg":
			return {}
		if cmd_slot == "P" and tactic_id != "punt":
			return {}
		return _bench_sheet(cmd_slot)
	if cmd_uid == "":
		return {}
	var a := _actor_by_uid(cmd_uid)
	if a.is_empty() or str(a["team"]) != "player" or str(a["slot"]) != cmd_slot:
		return {}
	return a


func _bench_sheet(slot: String) -> Dictionary:
	var p := _player_for("player", slot)
	if p == null:
		return {}
	var a := Runtime.make_actor(p, "player", slot, 0, 1.0)
	if tp_memory.has(str(a["uid"])):
		a["tp"] = mini(int(a["tp_max"]), int(tp_memory[str(a["uid"])]))
	return a


func _actor_by_uid(uid: String) -> Dictionary:
	if uid == "":
		return {}
	for a in actors:
		if str(a["uid"]) == uid:
			return a
	return {}


func _tech_on(actor: Dictionary, id: String) -> Dictionary:
	if actor.is_empty() or id == "":
		return {}
	for tech in actor.get("techs", []):
		if str(tech["id"]) == id:
			return tech
	return {}


func _tactic_by_id(id: String) -> Dictionary:
	if id == "":
		return {}
	for tactic in _team_tactics():
		if str(tactic["id"]) == id:
			return tactic
	return {}


func _team_tactics() -> Array:
	var out: Array = []
	if offense_team == "player":
		out.append({"id": "run_left", "label": "左跑（上）", "play": "run_left", "def": "", "kick": "", "blurb": "全員往畫面上方帶球。"})
		out.append({"id": "run_mid", "label": "中跑", "play": "run_mid", "def": "", "kick": "", "blurb": "全員從中路帶球。"})
		out.append({"id": "run_right", "label": "右跑（下）", "play": "run_right", "def": "", "kick": "", "blurb": "全員往畫面下方帶球。"})
		out.append({"id": "short", "label": "短傳", "play": "short", "def": "", "kick": "", "blurb": "傳給跑開的人。"})
		out.append({"id": "deep", "label": "深傳", "play": "deep", "def": "", "kick": "", "blurb": "往深處傳。"})
		out.append({"id": "play_action", "label": "假跑傳球", "play": "play_action", "def": "", "kick": "", "blurb": "先假跑再傳。"})
		if chains.down >= 4:
			var dist := chains.dist_to_goal() + 17.0
			if dist <= 68.0:
				out.append({"id": "fg", "label": "射門 %.0f碼" % dist, "play": "", "def": "", "kick": "fg", "blurb": "踢球員射門。"})
			out.append({"id": "punt", "label": "棄踢", "play": "", "def": "", "kick": "punt", "blurb": "踢球員把球踢給對方。"})
	else:
		out.append({"id": "man", "label": "人釘人", "play": "", "def": "man", "kick": "", "blurb": "全部防守球員各自釘住對位。"})
		out.append({"id": "zone", "label": "區域", "play": "", "def": "zone", "kick": "", "blurb": "全部防守球員一起守區域。"})
		out.append({"id": "blitz", "label": "突襲", "play": "", "def": "blitz", "kick": "", "blurb": "全部防守球員一起衝鋒。"})
	return out


func _kinds_for_tactic(id: String) -> Array:
	match id:
		"run_left", "run_mid", "run_right":
			return ["run", "stiff", "dive", "block"]
		"short", "deep", "play_action":
			return ["pass", "catch", "route", "block"]
		"fg":
			return ["kick"]
		"punt":
			return ["punt"]
		"man", "zone":
			return ["intercept", "tackle"]
		"blitz":
			return ["blitz", "tackle"]
	return []


func _tech_allowed(actor: Dictionary, kind: String) -> bool:
	var role := str(actor["role"])
	var slot := str(actor["slot"])
	match kind:
		"pass":
			return role == "QB"
		"catch", "route":
			return role in ["WR", "TE", "RB"] or slot == "FB"
		"block":
			return role in ["OL", "TE"]
		"run", "stiff", "dive":
			return role == "RB" or slot == "FB"
		"kick":
			return slot == "K"
		"punt":
			return slot == "P"
		"intercept":
			return role in ["CB", "S", "LB"]
		"tackle":
			return role in ["DL", "LB", "S"]
		"blitz":
			return role in ["DL", "LB"]
	return false


func _techs_for(actor: Dictionary) -> Array:
	var out: Array = []
	if actor.is_empty():
		return out
	var kinds: Array = _kinds_for_tactic(tactic_id)
	for tech in actor.get("techs", []):
		var kind := str(tech["kind"])
		if kinds.has(kind) and _tech_allowed(actor, kind):
			out.append(tech)
	return out


func _hissatsu_roster() -> Array:
	var roster: Array = []
	if tactic_id == "fg":
		var kicker := _bench_sheet("K")
		if not kicker.is_empty() and not _techs_for(kicker).is_empty():
			roster.append(kicker)
		return roster
	if tactic_id == "punt":
		var punter := _bench_sheet("P")
		if not punter.is_empty() and not _techs_for(punter).is_empty():
			roster.append(punter)
		return roster
	for a in actors:
		if str(a["team"]) != "player":
			continue
		if _techs_for(a).is_empty():
			continue
		roster.append(a)
	roster.sort_custom(func(a, b): return _slot_rank(str(a["slot"])) < _slot_rank(str(b["slot"])))
	return roster


func _pick_form(fid: String, user_off: bool) -> void:
	if user_off:
		off_form = fid
	else:
		def_form = fid
	_rebuild_actors()
	cmd_step = "play"
	call_deferred("_layout_presnap")


func _pick_tactic(id: String) -> void:
	if id != tactic_id:
		tactic_id = id
		if cmd_id != "" or cmd_uid != "":
			var keep := false
			var subject := _command_subject()
			if not subject.is_empty():
				for tech in _techs_for(subject):
					if str(tech["id"]) == cmd_id:
						keep = true
			if not keep:
				cmd_uid = ""
				cmd_slot = ""
				cmd_id = ""
	if offense_team != "player":
		cmd_uid = ""
		cmd_slot = ""
		cmd_id = ""
		call_deferred("_commit_command")
		return
	cmd_step = "actor"
	cam_cut = true
	call_deferred("_layout_presnap")


func _pick_hissatsu(uid: String, slot: String, tech_id: String) -> void:
	cmd_uid = uid
	cmd_slot = slot
	cmd_id = tech_id
	call_deferred("_commit_command")


func _pick_no_hissatsu() -> void:
	cmd_uid = ""
	cmd_slot = ""
	cmd_id = ""
	call_deferred("_on_snap_pressed")


func _select_command_player(uid: String, slot: String) -> void:
	if uid != cmd_uid or slot != cmd_slot:
		cmd_id = ""
	cmd_uid = uid
	cmd_slot = slot


func _click_presnap(screen_pos: Vector2) -> void:
	if cmd_step != "actor" or field == null or offense_team != "player":
		return
	if tactic_id == "fg" or tactic_id == "punt":
		return
	var yard: Vector2 = field.screen_to_yard(screen_pos)
	var best: Dictionary = {}
	var bd := 999.0
	for a in actors:
		if str(a["team"]) != "player":
			continue
		var d := Vector2(float(a["x"]), float(a["y"])).distance_to(yard)
		if d < bd:
			bd = d
			best = a
	if bd >= 4.8 or best.is_empty():
		return
	if _tactic_by_id(tactic_id).is_empty():
		hint_label.text = "先選戰術，再點球員放必殺技。"
		return
	var techs: Array = _techs_for(best)
	var ready: Array = []
	for tech in techs:
		if int(best["tp"]) >= int(tech["cost"]):
			ready.append(tech)
	if ready.is_empty():
		if techs.is_empty():
			hint_label.text = "%s 沒有這個戰術能用的必殺技。" % str(best["pname"])
		else:
			hint_label.text = "%s 的 TP 不夠。" % str(best["pname"])
		return
	cmd_uid = str(best["uid"])
	cmd_slot = str(best["slot"])
	if ready.size() == 1:
		cmd_id = str(ready[0]["id"])
		call_deferred("_commit_command")
		return
	cmd_id = ""
	_layout_presnap()


func _short_name(pname: String) -> String:
	var parts := pname.split(" ", false)
	if parts.is_empty():
		return pname
	return str(parts[parts.size() - 1])


func _slot_rank(slot: String) -> int:
	match slot:
		"QB":
			return 0
		"RB":
			return 1
		"FB":
			return 2
		"TE":
			return 3
		"WR1":
			return 4
		"WR2":
			return 5
		"WR3":
			return 6
		"OL1", "OL2", "OL3", "OL4", "OL5":
			return 10 + int(slot.substr(2, 1))
		"DL1", "DL2", "DL3", "DL4":
			return 20 + int(slot.substr(2, 1))
		"LB1", "LB2", "LB3":
			return 30 + int(slot.substr(2, 1))
		"CB1", "CB2":
			return 40 + int(slot.substr(2, 1))
		"S1", "S2":
			return 50 + int(slot.substr(1, 1))
		"K":
			return 60
		"P":
			return 61
	return 80


func _ball_back() -> Dictionary:
	if script_carrier_slot != "":
		var chosen := _slot_actor(offense_team, script_carrier_slot)
		if not chosen.is_empty():
			return chosen
	return _rb()


# --- 特殊技 -----------------------------------------------------------------

func _available_actions() -> Array:
	var out: Array = []
	if phase == Phase.PRE_KICK:
		if str(kick_actor.get("team", "")) == "player":
			_push_kind(out, kick_actor, ["kick" if kick_kind != "punt" else "punt"])
			if not out.is_empty():
				out[0]["kick"] = true
		return out
	if phase != Phase.LIVE:
		return out
	if not pending_tackle.is_empty():
		var defn: Dictionary = actors[int(pending_tackle["def"])]
		var car: Dictionary = actors[int(pending_tackle["car"])]
		if str(car["team"]) == "player":
			_push_kind(out, car, ["stiff", "dive", "run"])
		elif str(defn["team"]) == "player":
			_push_kind(out, defn, ["tackle"])
		return out
	if str(ball.get("mode", "")) == "air":
		if offense_team == "player" and int(ball.get("intended", -1)) >= 0:
			_push_kind(out, actors[int(ball["intended"])], ["catch", "route"])
		elif offense_team != "player":
			var hunter := _best_user_near_ball()
			if not hunter.is_empty():
				_push_kind(out, hunter, ["intercept"])
		return out
	if str(ball.get("mode", "")) == "held" and int(ball.get("holder", -1)) >= 0:
		var holder: Dictionary = actors[int(ball["holder"])]
		if offense_team == "player" and str(holder["team"]) == "player":
			if started_pass and str(holder["slot"]) == "QB":
				_push_kind(out, holder, ["pass"])
				if selected_target >= 0 and selected_target < target_ids.size():
					_push_kind(out, actors[int(target_ids[selected_target])], ["route"])
			else:
				var near_goal := chains.dist_to_goal(float(holder["x"])) <= 12.0
				if near_goal:
					_push_kind(out, holder, ["dive", "run", "stiff"])
				else:
					_push_kind(out, holder, ["run", "stiff", "dive"])
			if out.size() < 2:
				var ol := _first_with_kind(offense_team, "block")
				if not ol.is_empty():
					_push_kind(out, ol, ["block"])
		elif offense_team != "player":
			var blitzer := _first_with_kind("player", "blitz")
			if not blitzer.is_empty():
				_push_kind(out, blitzer, ["blitz"])
	return out.slice(0, 2)


func _push_kind(out: Array, actor: Dictionary, kinds: Array) -> void:
	if actor.is_empty() or out.size() >= 2:
		return
	for tech in actor["techs"]:
		if not kinds.has(str(tech["kind"])):
			continue
		if _tech_used(actor, str(tech["id"])):
			continue
		if int(actor["tp"]) < int(tech["cost"]):
			continue
		out.append({"actor": int(actor["id"]), "tech": tech, "kick": false})
		return


func _tech_used(actor: Dictionary, id: String) -> bool:
	return id in actor.get("used", [])


func _first_action_on(actor: Dictionary, kinds: Array) -> Dictionary:
	if actor.is_empty():
		return {}
	var out: Array = []
	_push_kind(out, actor, kinds)
	if out.is_empty():
		return {}
	return out[0]


func _first_with_kind(team: String, kind: String) -> Dictionary:
	for a in actors:
		if str(a["team"]) != team:
			continue
		if not _first_action_on(a, [kind]).is_empty():
			return a
	return {}


func _press_action(index: int) -> void:
	if index < 0 or index >= current_actions.size():
		return
	_activate(current_actions[index])


func _activate(action: Dictionary) -> void:
	if action.is_empty():
		return
	var actor: Dictionary = kick_actor if bool(action.get("kick", false)) else actors[int(action["actor"])]
	var tech: Dictionary = action["tech"]
	if int(actor["tp"]) < int(tech["cost"]) or _tech_used(actor, str(tech["id"])):
		return
	actor["tp"] = int(actor["tp"]) - int(tech["cost"])
	if not actor.has("used"):
		actor["used"] = []
	(actor["used"] as Array).append(str(tech["id"]))
	if str(actor["team"]) == "player":
		tech_count += 1
	var lv := 1
	var kind := str(tech["kind"])
	var undos: Array = []
	match kind:
		"pass":
			pass_acc_bonus += 12 * lv
			pass_flight_mul += 0.16 * float(lv)
			undos.append({"op": "pass", "lv": lv})
		"run":
			undos.append({"op": "boost", "actor": actor, "boost": float(actor["boost"]), "mul": float(actor["boost_mul"]), "break": bool(actor.get("break_next", false))})
			actor["boost"] = 1.3
			actor["boost_mul"] = 1.26 + 0.08 * float(lv)
			actor["break_next"] = true
		"stiff":
			undos.append({"op": "break", "actor": actor, "was": bool(actor.get("break_next", false))})
			actor["break_next"] = true
		"dive":
			var dir_push: int = carrier_dir if str(ball.get("mode", "")) == "held" else int(chains.dir)
			undos.append({"op": "dive", "actor": actor, "x": float(actor["x"])})
			actor["x"] = float(actor["x"]) + float(dir_push) * (3.1 + float(lv))
		"catch":
			undos.append({"op": "boost", "actor": actor, "boost": float(actor["boost"]), "mul": float(actor["boost_mul"]), "break": bool(actor.get("break_next", false))})
			if str(ball.get("mode", "")) == "air":
				ball["catch_bonus"] = float(ball.get("catch_bonus", 0.0)) + 16.0 * float(lv)
				ball["sky"] = true
				undos.append({"op": "catch", "lv": lv})
			actor["boost"] = 0.85
			actor["boost_mul"] = 1.28
		"route":
			undos.append({"op": "boost", "actor": actor, "boost": float(actor["boost"]), "mul": float(actor["boost_mul"]), "break": bool(actor.get("break_next", false))})
			actor["boost"] = 0.9
			actor["boost_mul"] = 1.34
			var near := _nearest_opponent(actor)
			if not near.is_empty():
				undos.append({"op": "stun", "actor": near, "was": float(near["stun"])})
				near["stun"] = 0.48
		"block":
			var blocked: Array = []
			for a in actors:
				if str(a["team"]) == str(actor["team"]) and (str(a["role"]) == "OL" or str(a["role"]) == "TE"):
					blocked.append({"actor": a, "bonus": int(a["block_bonus"])})
					a["block_bonus"] = int(a["block_bonus"]) + 16 * lv
			undos.append({"op": "block", "rows": blocked})
		"intercept":
			if str(ball.get("mode", "")) == "air":
				ball["int_bonus"] = 16.0 * float(lv)
				ball["int_actor"] = int(actor["id"])
				undos.append({"op": "int", "id": int(actor["id"])})
			undos.append({"op": "pose", "rows": [_pose_row(actor)]})
			actor["boost"] = 0.9
			actor["boost_mul"] = 1.32
			actor["order"] = "pursue"
			actor["engaged"] = false
			actor["shed"] = true
		"tackle":
			var tackled: Array = []
			tackled.append({"actor": actor, "bonus": int(actor.get("tackle_bonus", 0))})
			actor["tackle_bonus"] = int(actor.get("tackle_bonus", 0)) + 18 * lv
			if not pending_tackle.is_empty():
				var tackler: Dictionary = actors[int(pending_tackle["def"])]
				tackled.append({"actor": tackler, "bonus": int(tackler.get("tackle_bonus", 0))})
				tackler["tackle_bonus"] = int(tackler.get("tackle_bonus", 0)) + 18 * lv
			undos.append({"op": "tackle", "rows": tackled})
		"blitz":
			var rushed: Array = []
			for a in actors:
				if str(a["team"]) != str(actor["team"]):
					continue
				if str(a["role"]) == "DL" or str(a["role"]) == "LB":
					rushed.append(_pose_row(a))
					a["rush_bonus"] = int(a["rush_bonus"]) + 10 * lv
					a["boost"] = 1.3
					a["boost_mul"] = 1.18 + 0.05 * float(lv)
					a["order"] = "rush"
					a["engaged"] = false
					a["shed"] = true
			undos.append({"op": "pose", "rows": rushed})
		"kick", "punt":
			kick_boost += 12 * lv
			undos.append({"op": "kick", "lv": lv})
	var card := {
		"team": str(actor["team"]),
		"kind": kind,
		"name": str(tech["name"]),
		"level": lv,
		"who": _short_name(str(actor.get("pname", ""))),
		"stat": _clash_stat(actor, kind),
		"undo": undos,
	}
	_fx(float(actor["x"]), float(actor["y"]), Color("ffe27a") if str(actor["team"]) == "player" else Color("ff7d7d"))
	if _try_clash(card):
		pass
	else:
		live_hissatsu.append(card)
		_banner(str(tech["name"]), str(actor["team"]))
		_slowmo(0.4)
		if str(actor["team"]) == "player":
			_cpu_maybe_answer(_immediate_answer_kinds(kind), 0.78)
	if not pending_tackle.is_empty():
		pending_tackle["limit"] = float(pending_tackle["age"]) + 0.16


func _pose_row(a: Dictionary) -> Dictionary:
	return {
		"actor": a,
		"order": str(a.get("order", "hold")),
		"engaged": bool(a.get("engaged", false)),
		"shed": bool(a.get("shed", false)),
		"boost": float(a.get("boost", 0.0)),
		"mul": float(a.get("boost_mul", 1.0)),
		"rush": int(a.get("rush_bonus", 0)),
	}


func _clash_stat(actor: Dictionary, kind: String) -> float:
	match kind:
		"pass", "kick", "punt":
			return float(actor.get("passing", 50))
		"catch", "route":
			return float(actor.get("catching", 50))
		"intercept":
			return float(actor.get("intercept", 50))
		"run", "dive":
			return float(actor.get("speed", 50))
		_:
			return float(actor.get("power", 50))


func _clash_score(card: Dictionary) -> float:
	return float(card["stat"]) + randf() * 18.0


func _rival_kinds(kind: String) -> Array:
	match kind:
		"pass", "catch", "route":
			return ["intercept"]
		"intercept":
			return ["pass", "catch", "route"]
		"run", "stiff", "dive":
			return ["tackle"]
		"tackle":
			return ["run", "stiff", "dive"]
		"block":
			return ["blitz"]
		"blitz":
			return ["block", "kick", "punt"]
		"kick", "punt":
			return ["blitz"]
	return []


func _immediate_answer_kinds(kind: String) -> Array:
	match kind:
		"catch", "route":
			return ["intercept"]
		"block", "kick", "punt":
			return ["blitz"]
		"blitz":
			return ["block"]
	return []


func _clash_hint(kind: String) -> String:
	match kind:
		"pass", "catch", "route":
			return "對方可用攔截對決。"
		"intercept":
			return "可跟傳球或接球對決。"
		"run", "stiff", "dive":
			return "對方可用擒抱對決。"
		"tackle":
			return "可跟跑陣對決。"
		"block":
			return "對方可用突襲對決。"
		"blitz":
			return "可跟鐵壁或射門對決。"
		"kick", "punt":
			return "對方可用突襲封踢。"
	return ""


func _live_rival_open(answer_kinds: Array) -> bool:
	for card in live_hissatsu:
		if str(card["team"]) != "player":
			continue
		for rival in _rival_kinds(str(card["kind"])):
			if answer_kinds.has(rival):
				return true
	return false


func _best_cpu_action(kinds: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_stat := -1.0
	for a in actors:
		if str(a["team"]) != "cpu":
			continue
		var act := _first_action_on(a, kinds)
		if act.is_empty():
			continue
		var tech: Dictionary = act["tech"]
		var stat := _clash_stat(a, str(tech["kind"]))
		if stat > best_stat:
			best_stat = stat
			best = act
	return best


func _cpu_maybe_answer(kinds: Array, chance: float) -> void:
	if answering or cpu_tech_used or kinds.is_empty():
		return
	if not _live_rival_open(kinds):
		return
	if randf() > chance:
		return
	var act: Dictionary = {}
	if kinds.has("intercept"):
		act = _first_action_on(_best_cpu_near_ball(), kinds)
	if act.is_empty():
		act = _best_cpu_action(kinds)
	if act.is_empty():
		return
	answering = true
	cpu_tech_used = true
	_activate(act)
	answering = false


func _try_clash(card: Dictionary) -> bool:
	for i in live_hissatsu.size():
		var other: Dictionary = live_hissatsu[i]
		if str(other["team"]) == str(card["team"]):
			continue
		if not _rival_kinds(str(other["kind"])).has(str(card["kind"])):
			continue
		live_hissatsu.remove_at(i)
		_finish_clash(other, card)
		return true
	return false


func _finish_clash(first: Dictionary, second: Dictionary) -> void:
	var winner := first
	var loser := second
	if _clash_score(second) > _clash_score(first):
		winner = second
		loser = first
	_undo_hissatsu(loser["undo"])
	var card_text := "必殺對決\n%s  勝\n%s" % [str(winner["name"]), str(loser["name"])]
	clash_line = card_text
	clash_hold = 1.7
	_show_clash_card(card_text)
	_banner("%s  勝\n%s" % [str(winner["name"]), str(loser["name"])], str(winner["team"]), 1.7, 36)
	_log("必殺對決：%s（%s）勝 %s（%s）" % [str(winner["name"]), str(winner["who"]), str(loser["name"]), str(loser["who"])])


func _undo_hissatsu(undos: Array) -> void:
	for i in range(undos.size() - 1, -1, -1):
		var step: Dictionary = undos[i]
		match str(step["op"]):
			"pass":
				var lv := int(step["lv"])
				var old_mul := pass_flight_mul
				pass_acc_bonus = maxi(0, pass_acc_bonus - 12 * lv)
				pass_flight_mul = maxf(0.4, pass_flight_mul - 0.16 * float(lv))
				if str(ball.get("mode", "")) == "air":
					ball["acc_bonus"] = maxf(0.0, float(ball.get("acc_bonus", 0.0)) - 12.0 * float(lv))
					if float(ball.get("t", 1.0)) <= 0.001 and old_mul > 0.05:
						ball["dur"] = float(ball.get("dur", 1.0)) * (old_mul / pass_flight_mul)
			"boost":
				var boosted: Dictionary = step["actor"]
				boosted["boost"] = float(step["boost"])
				boosted["boost_mul"] = float(step["mul"])
				boosted["break_next"] = bool(step["break"])
			"break":
				(step["actor"] as Dictionary)["break_next"] = bool(step["was"])
			"dive":
				(step["actor"] as Dictionary)["x"] = float(step["x"])
			"catch":
				if str(ball.get("mode", "")) == "air":
					ball["catch_bonus"] = maxf(0.0, float(ball.get("catch_bonus", 0.0)) - 16.0 * float(step["lv"]))
					ball["sky"] = false
			"stun":
				(step["actor"] as Dictionary)["stun"] = float(step["was"])
			"block":
				_restore_rows(step["rows"], "block_bonus")
			"tackle":
				_restore_rows(step["rows"], "tackle_bonus")
			"pose":
				var rows: Array = step["rows"]
				for j in range(rows.size() - 1, -1, -1):
					var row: Dictionary = rows[j]
					var who: Dictionary = row["actor"]
					who["order"] = row["order"]
					who["engaged"] = row["engaged"]
					who["shed"] = row["shed"]
					who["boost"] = row["boost"]
					who["boost_mul"] = row["mul"]
					who["rush_bonus"] = int(row["rush"])
			"int":
				if str(ball.get("mode", "")) == "air" and int(ball.get("int_actor", -2)) == int(step["id"]):
					ball["int_bonus"] = 0.0
					ball["int_actor"] = -1
			"kick":
				kick_boost = maxi(0, kick_boost - 12 * int(step["lv"]))


func _restore_rows(rows: Array, key: String) -> void:
	for j in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[j]
		var who: Dictionary = row["actor"]
		who[key] = int(row["bonus"])


func _cpu_auto_open() -> void:
	if cpu_tech_used or randf() > 0.62:
		return
	var pool: Array = []
	for a in actors:
		if str(a["team"]) == "player":
			continue
		var kinds: Array = []
		if started_pass and str(a["slot"]) == "QB":
			kinds = ["pass"]
		elif not started_pass and str(a["slot"]) == "RB":
			kinds = ["run", "stiff"]
		elif str(a["role"]) == "OL" and randf() > 0.55:
			kinds = ["block"]
		elif str(a["team"]) != offense_team and def_call == "blitz":
			kinds = ["blitz"]
		if kinds.is_empty():
			continue
		var act := _first_action_on(a, kinds)
		if not act.is_empty():
			pool.append(act)
	if pool.is_empty():
		return
	cpu_tech_used = true
	_activate(pool[randi() % pool.size()])


func _maybe_cpu_on_throw(rec: Dictionary) -> void:
	if cpu_tech_used:
		return
	if str(rec["team"]) == "player":
		return
	if randf() > 0.55:
		return
	var act := _first_action_on(rec, ["catch", "route"])
	if act.is_empty():
		return
	cpu_tech_used = true
	_activate(act)


func _maybe_cpu_air() -> void:
	_try_script_actor(_actor_by_uid(script_uid), ["intercept"])
	if offense_team == "player":
		if cpu_tech_used:
			return
		var gate := 0.8 if _live_rival_open(["intercept"]) else 0.5
		if randf() > gate:
			return
		var hunter := _best_cpu_near_ball()
		var act := _first_action_on(hunter, ["intercept"])
		if not act.is_empty():
			cpu_tech_used = true
			_activate(act)
	# 進攻方的接球技在出手當下已經判斷過。


func _cpu_try_contact(defn: Dictionary, carrier: Dictionary) -> void:
	if str(carrier["team"]) != "player":
		var act := _first_action_on(carrier, ["stiff", "dive", "run"])
		var run_gate := 0.2 if _live_rival_open(["run", "stiff", "dive"]) else 0.38
		if not act.is_empty() and randf() > run_gate:
			_activate(act)
			return
	if str(defn["team"]) != "player":
		var act2 := _first_action_on(defn, ["tackle"])
		var tack_gate := 0.18 if _live_rival_open(["tackle"]) else 0.4
		if not act2.is_empty() and randf() > tack_gate:
			_activate(act2)


func _best_user_near_ball() -> Dictionary:
	return _best_near_ball("player")


func _best_cpu_near_ball() -> Dictionary:
	return _best_near_ball("cpu")


func _best_near_ball(team: String) -> Dictionary:
	var best: Dictionary = {}
	var bd := 999.0
	var x := float(ball.get("tx", ball.get("x", 0)))
	var y := float(ball.get("ty", ball.get("y", 0)))
	for a in actors:
		if str(a["team"]) != team:
			continue
		var d := _dist_xy(a, x, y)
		if d < bd:
			bd = d
			best = a
	return best


func _slowmo(sec: float) -> void:
	Engine.time_scale = 0.32
	hissatsu_slow = maxf(hissatsu_slow, sec)


func _show_clash_card(text: String) -> void:
	if center_label == null:
		return
	center_label.text = text
	center_label.visible = true
	center_label.add_theme_font_size_override("font_size", 34)


func _hide_clash_card() -> void:
	clash_line = ""
	if center_label == null:
		return
	if phase == Phase.RESOLVE or phase == Phase.INTRO or phase == Phase.GAME_OVER:
		return
	center_label.visible = false
	center_label.remove_theme_font_size_override("font_size")


func _tick_banner(real: float) -> void:
	if banner == null or banner_left <= 0.0:
		return
	banner_left -= real
	if banner_left < 0.25:
		banner.modulate.a = clampf(banner_left / 0.25, 0.0, 1.0)
	if banner_left <= 0.0:
		banner.visible = false


func _banner(text: String, team: String, hold: float = 0.8, size: int = 42) -> void:
	if banner == null:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
		_banner_tween = null
	banner.text = text
	banner.visible = true
	banner.modulate.a = 1.0
	banner.add_theme_font_size_override("font_size", size)
	banner.add_theme_color_override("font_color", Color("ffe27a") if team == "player" else Color("ff9a9a"))
	banner_left = hold
	if flash:
		var flash_color := Color("fff1c2") if team == "player" else Color("ffd0d0")
		flash_color.a = 0.38
		flash.color = flash_color
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = create_tween()
		_flash_tween.set_ignore_time_scale(true)
		_flash_tween.tween_property(flash, "color:a", 0.0, 0.625)


func _fx(x: float, y: float, color: Color) -> void:
	if field != null and field.has_method("spawn_fx"):
		field.spawn_fx(x, y, color)


# --- 查詢 -------------------------------------------------------------------

func _qb() -> Dictionary:
	return _slot_actor(offense_team, "QB")


func _rb() -> Dictionary:
	return _slot_actor(offense_team, "RB")


func _slot_actor(team: String, slot: String) -> Dictionary:
	for a in actors:
		if str(a["team"]) == team and str(a["slot"]) == slot:
			return a
	return {}


func _dist(a: Dictionary, b: Dictionary) -> float:
	return _dist_xy(a, float(b["x"]), float(b["y"]))


func _dist_xy(a: Dictionary, x: float, y: float) -> float:
	var dx := float(a["x"]) - x
	var dy := float(a["y"]) - y
	return sqrt(dx * dx + dy * dy)


func _nearest_opponent(actor: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var bd := 999.0
	for a in actors:
		if str(a["team"]) == str(actor["team"]):
			continue
		var d := _dist(actor, a)
		if d < bd:
			bd = d
			best = a
	return best


func _give(a: Dictionary) -> void:
	for o in actors:
		o["has_ball"] = false
	a["has_ball"] = true
	ball["holder"] = int(a["id"])
	ball["mode"] = "held"
	ball["x"] = a["x"]
	ball["y"] = a["y"]


func is_presnap() -> bool:
	return phase == Phase.PRE_SNAP or phase == Phase.INTRO


func selected_actor_id() -> int:
	var uid := ""
	if phase == Phase.PRE_SNAP:
		uid = cmd_uid
	elif phase == Phase.LIVE:
		uid = script_uid
	if uid == "":
		return -1
	for a in actors:
		if str(a["uid"]) != uid:
			continue
		if phase == Phase.PRE_SNAP and str(a["slot"]) != cmd_slot:
			continue
		return int(a["id"])
	return -1


func selection_caption(actor_id: int) -> String:
	if actor_id < 0 or actor_id >= actors.size():
		return ""
	var a: Dictionary = actors[actor_id]
	if phase == Phase.PRE_SNAP and cmd_id != "" and str(a["uid"]) == cmd_uid and str(a["slot"]) == cmd_slot:
		var tech := _tech_on(a, cmd_id)
		return str(tech.get("name", ""))
	if phase == Phase.LIVE and script_caption != "" and str(a["uid"]) == script_uid:
		return script_caption
	return ""


func presnap_move_label(actor_id: int) -> String:
	if phase != Phase.PRE_SNAP or cmd_step != "actor" or offense_team != "player":
		return ""
	if tactic_id == "fg" or tactic_id == "punt":
		return ""
	if actor_id < 0 or actor_id >= actors.size():
		return ""
	var a: Dictionary = actors[actor_id]
	if str(a["team"]) != "player":
		return ""
	var names: PackedStringArray = []
	for tech in _techs_for(a):
		if int(a["tp"]) < int(tech["cost"]):
			continue
		names.append(str(tech["name"]))
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	return "兩招"


func target_number(_id: int) -> int:
	return 0


func _log(s: String) -> void:
	var line := s.replace("\n", " · ")
	full_log.append(line)
	logs.push_front(line)
	while logs.size() > 6:
		logs.pop_back()
	if log_label == null:
		return
	var body := ""
	for row in logs:
		body += str(row) + "\n"
	log_label.text = body


# --- UI ---------------------------------------------------------------------

func _bind_scene() -> void:
	field = $Field
	field.ctrl = self
	ui = $HUD/Ui
	ui.theme = UI.ensure_theme()
	flash = %Flash
	score_label = $HUD/Ui/Top/Score
	info_label = $HUD/Ui/Top/Info
	banner = %Banner
	center_label = %CenterLabel
	form_box = $HUD/Ui/Bottom/Margin/Row/Left/FormBox
	play_box = $HUD/Ui/Bottom/Margin/Row/Left/PlayerScroll/PlayBox
	action_box = $HUD/Ui/Bottom/Margin/Row/Left/CmdScroll/ActionBox
	tech_e = $HUD/Ui/Bottom/Margin/Row/Left/TechRow/TechE
	tech_r = $HUD/Ui/Bottom/Margin/Row/Left/TechRow/TechR
	throw_btn = $HUD/Ui/Bottom/Margin/Row/Left/TechRow/Throw
	hint_label = $HUD/Ui/Bottom/Margin/Row/Left/Hint
	log_label = $HUD/Ui/Bottom/Margin/Row/Right/Log
	end_panel = $HUD/Ui/EndPanel
	end_label = $HUD/Ui/EndPanel/EndMargin/EndBox/EndLabel
	pause_panel = $HUD/Ui/PausePanel
	tech_e.pressed.connect(func() -> void: _press_action(0))
	tech_r.pressed.connect(func() -> void: _press_action(1))
	($HUD/Ui/EndPanel/EndMargin/EndBox/Back as Button).pressed.connect(_leave)
	($HUD/Ui/PausePanel/PauseBox/Resume as Button).pressed.connect(_toggle_pause)
	($HUD/Ui/PausePanel/PauseBox/GiveUp as Button).pressed.connect(_leave)
	_bind_deck()
	_bind_camera()


func _chip(text: String, accented: bool = false) -> Button:
	var b := UI.accent(text) if accented else UI.button(text)
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 40)
	return b


func _clear_box(box: Node) -> void:
	if box == null:
		return
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _bind_deck() -> void:
	play_scroll = $HUD/Ui/Bottom/Margin/Row/Left/PlayerScroll
	cmd_scroll = $HUD/Ui/Bottom/Margin/Row/Left/CmdScroll
	deck = Control.new()
	deck.name = "CommandDeck"
	deck.set_anchors_preset(Control.PRESET_FULL_RECT)
	deck.offset_top = 78.0
	deck.mouse_filter = Control.MOUSE_FILTER_STOP
	deck.visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color("10161c")
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	deck.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)
	deck_title = Label.new()
	deck_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deck_title.add_theme_font_size_override("font_size", 28)
	deck_title.add_theme_color_override("font_color", Color("f6d56a"))
	deck_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(deck_title)
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(center)
	deck_grid = GridContainer.new()
	deck_grid.columns = 3
	deck_grid.add_theme_constant_override("h_separation", 22)
	deck_grid.add_theme_constant_override("v_separation", 16)
	deck_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(deck_grid)
	deck_hint = Label.new()
	deck_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deck_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_hint.add_theme_font_size_override("font_size", 16)
	deck_hint.add_theme_color_override("font_color", Color("d5dbe6"))
	deck_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(deck_hint)
	var back_row := CenterContainer.new()
	back_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_back = Button.new()
	deck_back.text = "返回陣型"
	deck_back.focus_mode = Control.FOCUS_NONE
	deck_back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	deck_back.custom_minimum_size = Vector2(180, 44)
	deck_back.pressed.connect(_back_command)
	back_row.add_child(deck_back)
	col.add_child(back_row)
	ui.add_child(deck)
	ui.move_child(deck, $HUD/Ui/Bottom.get_index() + 1)


func _bind_camera() -> void:
	camera = Camera2D.new()
	camera.name = "MatchCamera"
	camera.enabled = true
	camera.position_smoothing_enabled = false
	camera.position = _wide_focus()
	camera.zoom = Vector2.ONE
	add_child(camera)


func _set_deck_open(open: bool) -> void:
	if deck == null:
		return
	deck.visible = open
	deck.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE


func _hide_command_chrome() -> void:
	_set_deck_open(false)
	if play_scroll:
		play_scroll.visible = false
	if cmd_scroll:
		cmd_scroll.visible = false


func _wide_focus() -> Vector2:
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return Vector2(640, 360)
	return vp * 0.5


func _clamp_focus(focus: Vector2, zoom: float) -> Vector2:
	var vp := get_viewport_rect().size
	if vp.x < 32.0 or vp.y < 32.0:
		return focus
	var half := (vp / maxf(zoom, 0.2)) * 0.5
	var left := 20.0
	var top := 70.0
	var right := 1260.0
	var bottom := 560.0
	var min_x := left + half.x
	var max_x := right - half.x
	var min_y := top + half.y
	var max_y := bottom - half.y
	if min_x > max_x:
		focus.x = vp.x * 0.5
	else:
		focus.x = clampf(focus.x, min_x, max_x)
	if min_y > max_y:
		focus.y = vp.y * 0.5
	else:
		focus.y = clampf(focus.y, min_y, max_y)
	return focus


func _frame_focus(focus: Vector2, zoom: float) -> Vector2:
	var vp := get_viewport_rect().size
	if vp.y < 32.0:
		return _clamp_focus(focus, zoom)
	var bar := 188.0
	var bottom := $HUD/Ui/Bottom as Control
	if bottom != null:
		bar = maxf(56.0, -bottom.offset_top)
	var safe_y := (78.0 + maxf(78.0, vp.y - bar)) * 0.5
	var shift := (vp.y * 0.5 - safe_y) / maxf(zoom, 0.2)
	return _clamp_focus(focus + Vector2(0.0, shift), zoom)


func _set_watch_bar(short: bool) -> void:
	var bottom := $HUD/Ui/Bottom as Control
	var right := $HUD/Ui/Bottom/Margin/Row/Right as Control
	if short:
		bottom.offset_top = -56.0
		right.visible = false
	else:
		bottom.offset_top = -188.0
		right.visible = true


func _set_pick_bar(with_row: bool) -> void:
	var bottom := $HUD/Ui/Bottom as Control
	var right := $HUD/Ui/Bottom/Margin/Row/Right as Control
	if bottom == null:
		return
	bottom.offset_top = -148.0 if with_row else -96.0
	if right:
		right.visible = false


func _aim_camera(real: float) -> void:
	if camera == null:
		return
	var focus := _wide_focus()
	var want := 1.0
	var live := phase == Phase.LIVE or phase == Phase.KICK_ANIM
	if phase == Phase.PRE_KICK and field != null:
		focus = field.to_screen(float(chains.los), 27.0)
		want = CAM_ZOOM_IN
		focus = _frame_focus(focus, want)
	elif live and field != null and not ball.is_empty():
		var bx := float(ball.get("x", cam_origin_x))
		var by := float(ball.get("y", 27.0))
		focus = field.to_screen(bx, by)
		var delta_x := bx - cam_origin_x
		var travel := absf(delta_x) if phase == Phase.KICK_ANIM else maxf(0.0, delta_x * float(chains.dir))
		var t := clampf(travel / CAM_ZOOM_YARDS, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		want = lerpf(CAM_ZOOM_IN, CAM_ZOOM_OUT, t)
		focus = _frame_focus(focus, want)
	elif phase == Phase.PRE_SNAP and cmd_step == "actor" and offense_team == "player" and field != null:
		focus = field.to_screen(float(chains.los), 27.0)
		want = CAM_ZOOM_IN
		focus = _frame_focus(focus, want)
	if cam_cut:
		camera.position = focus
		camera.zoom = Vector2(want, want)
		cam_cut = false
		return
	var k := 1.0 - exp(-9.0 * real)
	camera.position = camera.position.lerp(focus, k)
	camera.zoom = camera.zoom.lerp(Vector2(want, want), k)


func _back_command() -> void:
	if phase != Phase.PRE_SNAP:
		return
	if cmd_step == "actor":
		cmd_step = "play"
	elif cmd_step == "play":
		cmd_step = "form"
	else:
		return
	cam_cut = true
	call_deferred("_layout_presnap")


func _card_size(count: int) -> Vector2:
	if count <= 3:
		return Vector2(300, 360)
	return Vector2(250, 210)


func _layout_deck(user_off: bool) -> void:
	if deck_grid == null or deck_title == null or deck_back == null:
		return
	_clear_box(deck_grid)
	if play_scroll:
		play_scroll.visible = false
	if cmd_scroll:
		cmd_scroll.visible = false
	var ids: Array[String] = []
	var titles: Array[String] = []
	var marked := ""
	if cmd_step == "form":
		deck_title.text = "選陣型"
		deck_back.visible = false
		if user_off:
			ids = ["iform", "shotgun", "spread"]
		else:
			ids = ["base", "nickel", "goal"]
		marked = off_form if user_off else def_form
		for id in ids:
			titles.append(Playbook.form_name(id))
	else:
		var form_id := off_form if user_off else def_form
		deck_title.text = "選戰術  ·  %s" % Playbook.form_name(form_id)
		deck_back.visible = true
		deck_back.text = "返回陣型"
		for tactic in _team_tactics():
			ids.append(str(tactic["id"]))
			titles.append(str(tactic["label"]))
		marked = tactic_id
	deck_grid.columns = 4 if ids.size() >= 7 else 3
	var card_size := _card_size(ids.size())
	for i in ids.size():
		var pick_id := ids[i]
		var card = CommandIcon.new()
		card.configure(pick_id, titles[i], pick_id == marked and marked != "", card_size)
		if cmd_step == "form":
			card.pressed.connect(_pick_form.bind(pick_id, user_off))
		else:
			card.pressed.connect(_pick_tactic.bind(pick_id))
		deck_grid.add_child(card)


func _layout_actor_bar(user_off: bool) -> void:
	if play_scroll:
		play_scroll.visible = false
	var back := _chip("返回戰術")
	back.pressed.connect(_back_command)
	form_box.add_child(back)
	var go := _chip("不用必殺，開始")
	go.disabled = _tactic_by_id(tactic_id).is_empty()
	go.pressed.connect(_pick_no_hissatsu)
	form_box.add_child(go)
	if cmd_scroll:
		cmd_scroll.visible = false
	if not user_off or _tactic_by_id(tactic_id).is_empty():
		return
	var picks: Array = []
	if tactic_id == "fg" or tactic_id == "punt":
		picks = _hissatsu_roster()
	elif cmd_uid != "":
		var subject := _command_subject()
		if not subject.is_empty() and _techs_for(subject).size() > 1:
			picks = [subject]
	if picks.is_empty():
		_set_pick_bar(false)
		return
	if cmd_scroll:
		cmd_scroll.visible = true
		cmd_scroll.custom_minimum_size = Vector2(0, 48)
	for a in picks:
		var uid := str(a["uid"])
		var slot := str(a["slot"])
		for tech in _techs_for(a):
			var tech_id := str(tech["id"])
			var text := "%s %s -%d，開始" % [_short_name(str(a["pname"])), str(tech["name"]), int(tech["cost"])]
			var tech_btn := _chip(text, true)
			tech_btn.disabled = int(a["tp"]) < int(tech["cost"])
			tech_btn.pressed.connect(_pick_hissatsu.bind(uid, slot, tech_id))
			action_box.add_child(tech_btn)
	_set_pick_bar(true)


func _layout_presnap() -> void:
	if phase != Phase.PRE_SNAP:
		return
	_set_watch_bar(false)
	_clear_box(form_box)
	_clear_box(play_box)
	_clear_box(action_box)
	throw_btn.visible = false
	tech_e.visible = false
	tech_r.visible = false
	if tactic_id != "" and _tactic_by_id(tactic_id).is_empty():
		tactic_id = ""
		cmd_uid = ""
		cmd_slot = ""
		cmd_id = ""
	var subject := _command_subject()
	if subject.is_empty() and cmd_slot != "":
		cmd_uid = ""
		cmd_slot = ""
		cmd_id = ""
		subject = {}
	elif cmd_id != "":
		var still := false
		for tech in _techs_for(subject):
			if str(tech["id"]) == cmd_id:
				still = true
		if not still:
			cmd_id = ""
	var user_off := offense_team == "player"
	var hint := ""
	if user_off:
		hint = Playbook.defense_read(chains.down, chains.yards_to_go(), chains.dist_to_goal(), def_form, def_call)
		if chains.down >= 4:
			hint += "可改射門或棄踢。"
	else:
		hint = Playbook.offense_read(chains.down, chains.yards_to_go(), chains.dist_to_goal())
		hint += "陣型%s。" % Playbook.form_name(off_form)
	if tactic_id == "":
		hint += ("先點陣型。" if cmd_step == "form" else "先點戰術。")
	else:
		var chosen := _tactic_by_id(tactic_id)
		var matchup := ""
		if user_off and str(chosen.get("play", "")) != "":
			matchup = Playbook.matchup_line(str(chosen.get("play", "")), def_call)
		elif not user_off and str(chosen.get("def", "")) != "":
			matchup = Playbook.defense_plan(str(chosen.get("def", "")))
		hint += matchup if matchup != "" else str(chosen.get("blurb", ""))
		if user_off:
			if cmd_id != "" and not subject.is_empty():
				var picked := _tech_on(subject, cmd_id)
				var defn := Hissatsu.get_def(cmd_id)
				hint += "必殺：%s・%s。%s%s" % [str(subject["pname"]), str(picked.get("name", "")), defn.blurb, _clash_hint(str(picked.get("kind", "")))]
			elif cmd_uid != "" and not subject.is_empty():
				hint += "已點 %s，再選他的必殺。" % str(subject["pname"])
		elif str(chosen.get("def", "")) == "blitz":
			hint += "必殺不用指定人。開球時力量最高、而且會這招的鋒線或線衛突襲；碰到持球的人擒抱。沒對上不扣 TP。"
		else:
			hint += "必殺不用指定人。球在空中、有人貼著落點才攔截；碰到持球的人擒抱。沒對上不扣 TP。"
	if cmd_step == "actor" and user_off:
		if tactic_id == "fg" or tactic_id == "punt":
			hint = "點下面的踢球員，用必殺並開始。不放必殺就按「不用必殺，開始」。"
		elif cmd_uid != "" and cmd_id == "":
			hint = "這個人有多招。點下面的招式就開始。"
		else:
			hint = "點發亮的球員，用他的必殺並開始。不放就按「不用必殺，開始」。"
	hint_label.text = hint
	if cmd_step == "actor":
		_set_deck_open(false)
		_layout_actor_bar(user_off)
		cam_cut = true
		_aim_camera(1.0)
		if field:
			field.sync()
		return
	_set_deck_open(true)
	_layout_deck(user_off)
	if deck_hint:
		deck_hint.text = hint
	cam_cut = true
	_aim_camera(1.0)


func _layout_live() -> void:
	_hide_command_chrome()
	_set_watch_bar(true)
	_clear_box(form_box)
	_clear_box(play_box)
	_clear_box(action_box)
	throw_btn.visible = false
	tech_e.visible = false
	tech_r.visible = false
	var who := script_label if script_label != "" else "自動執行"
	hint_label.text = "觀看回合：%s。Tab 加速，Esc 暫停。" % who


func _layout_kick() -> void:
	_hide_command_chrome()
	_set_watch_bar(true)
	_clear_box(form_box)
	_clear_box(play_box)
	_clear_box(action_box)
	throw_btn.visible = false
	tech_e.visible = false
	tech_r.visible = false
	var title := "踢球"
	if kick_kind == "fg":
		title = "射門"
	elif kick_kind == "punt":
		title = "棄踢"
	elif kick_kind == "pat":
		title = "附加分"
	hint_label.text = "觀看%s：%s。Tab 加速。" % [title, str(kick_actor.get("pname", ""))]


func _layout_between() -> void:
	_hide_command_chrome()
	_set_watch_bar(false)
	_clear_box(form_box)
	_clear_box(play_box)
	tech_e.visible = false
	tech_r.visible = false
	throw_btn.visible = false
	hint_label.text = "Enter 略過等待。"


func _refresh_tech_buttons() -> void:
	current_actions = []
	if tech_e:
		tech_e.visible = false
	if tech_r:
		tech_r.visible = false
	if throw_btn:
		throw_btn.visible = false


func _style_tech_button(btn: Button, index: int) -> void:
	if btn == null:
		return
	if index >= current_actions.size():
		btn.visible = false
		return
	var action: Dictionary = current_actions[index]
	var tech: Dictionary = action["tech"]
	var who: Dictionary = kick_actor if bool(action.get("kick", false)) else actors[int(action["actor"])]
	btn.visible = true
	btn.text = "%s  %s  -%dTP  [%s]" % [tech["name"], who["pname"], int(tech["cost"]), "E" if index == 0 else "R"]


func _update_labels() -> void:
	if score_label == null or chains == null:
		return
	var mark_p := "● " if offense_team == "player" and phase != Phase.INTRO else ""
	var mark_c := "● " if offense_team != "player" and phase != Phase.INTRO else ""
	score_label.text = "%s閃電 %d      第%d節  %s      %d %s%s" % [mark_p, score_p, quarter, _fmt_clock(clock), score_c, _team_name("cpu"), mark_c]
	var extra := ""
	if phase == Phase.LIVE and str(ball.get("mode", "")) == "held" and int(ball.get("holder", -1)) >= 0:
		var h: Dictionary = actors[int(ball["holder"])]
		extra = "    持球 %s  TP %d" % [h["pname"], int(h["tp"])]
	if phase == Phase.LIVE and script_label != "":
		extra += "    指令 " + script_label
	elif phase == Phase.PRE_SNAP and tactic_id != "":
		var tactic := _tactic_by_id(tactic_id)
		extra = "    戰術 %s" % str(tactic.get("label", ""))
		if cmd_id != "":
			var subject := _command_subject()
			if not subject.is_empty():
				extra += "  必殺 %s" % str(subject["pname"])
	info_label.text = _situation_short() + extra


func _toggle_pause() -> void:
	if phase == Phase.GAME_OVER or phase == Phase.INTRO:
		return
	paused = not paused
	pause_panel.visible = paused
	_hold_presentation(paused)
	if not paused and pending_tackle.is_empty() and hissatsu_slow <= 0.0:
		Engine.time_scale = 1.0


func _hold_presentation(on: bool) -> void:
	for tween in [_banner_tween, _flash_tween]:
		if tween != null and tween.is_valid():
			if on:
				tween.pause()
			else:
				tween.play()
	if field != null and field.has_method("set_fx_hold"):
		field.set_fx_hold(on)


func _leave() -> void:
	Engine.time_scale = 1.0
	match_finished.emit()


func debug_clash() -> String:
	var saved_actors := actors.duplicate()
	var saved_kick := kick_actor.duplicate()
	var saved_ball := ball.duplicate()
	var saved_tech := tech_count
	var saved_logs := full_log.size()
	var fail := _debug_clash_cases()
	actors = saved_actors
	kick_actor = saved_kick
	ball = saved_ball
	tech_count = saved_tech
	while full_log.size() > saved_logs:
		full_log.pop_back()
	logs.clear()
	live_hissatsu.clear()
	cpu_tech_used = false
	user_blitz_done = false
	user_int_done = false
	user_tackle_done = false
	answering = false
	pass_acc_bonus = 0
	pass_flight_mul = 1.0
	kick_boost = 0
	clash_hold = 0.0
	clash_line = ""
	banner_left = 0.0
	if center_label:
		center_label.visible = false
	if banner:
		banner.visible = false
	Engine.time_scale = 1.0
	hissatsu_slow = 0.0
	return fail


func _debug_clash_cases() -> String:
	var saw := _debug_clash_pass_wins()
	if saw != "ok":
		return saw
	saw = _debug_clash_pick_wins()
	if saw != "ok":
		return saw
	saw = _debug_clash_tackle_wins()
	if saw != "ok":
		return saw
	saw = _debug_clash_kick_wins()
	if saw != "ok":
		return saw
	saw = _debug_clash_same_team()
	if saw != "ok":
		return saw
	return _debug_user_defense()


func _debug_clash_begin() -> void:
	live_hissatsu.clear()
	cpu_tech_used = true
	user_blitz_done = false
	user_int_done = false
	user_tackle_done = false
	answering = false
	pass_acc_bonus = 0
	pass_flight_mul = 1.0
	kick_boost = 0
	clash_hold = 0.0
	clash_line = ""
	ball = {"mode": "held", "acc_bonus": 0.0, "catch_bonus": 0.0, "int_bonus": 0.0, "int_actor": -1, "sky": false, "t": 0.0, "dur": 1.0}


func _debug_actor(team: String, role: String, stats: Dictionary) -> Dictionary:
	return {
		"id": 0,
		"uid": team + role,
		"pname": team + " " + role,
		"role": role,
		"slot": role,
		"team": team,
		"x": 30.0,
		"y": 27.0,
		"power": int(stats.get("power", 50)),
		"passing": int(stats.get("passing", 50)),
		"catching": int(stats.get("catching", 50)),
		"intercept": int(stats.get("intercept", 50)),
		"speed": int(stats.get("speed", 50)),
		"tp": 100,
		"used": [],
		"order": "hold",
		"engaged": false,
		"shed": false,
		"boost": 0.0,
		"boost_mul": 1.0,
		"break_next": false,
		"block_bonus": 0,
		"rush_bonus": 0,
		"tackle_bonus": 0,
		"stun": 0.0,
	}


func _debug_tech(kind: String, level: int) -> Dictionary:
	return {"id": kind + str(level), "level": level, "name": kind, "kind": kind, "cost": 10}


func _debug_clash_pass_wins() -> String:
	_debug_clash_begin()
	var qb := _debug_actor("player", "QB", {"passing": 120})
	var db := _debug_actor("cpu", "CB", {"intercept": 8})
	qb["id"] = 0
	db["id"] = 1
	actors = [qb, db]
	_activate({"actor": 0, "tech": _debug_tech("pass", 3), "kick": false})
	_activate({"actor": 1, "tech": _debug_tech("intercept", 1), "kick": false})
	if pass_acc_bonus != 12:
		return "pass-kept:%d" % pass_acc_bonus
	if not live_hissatsu.is_empty():
		return "pass-still-live"
	for line in full_log:
		if str(line).begins_with("必殺對決"):
			if not center_label.visible or not str(center_label.text).begins_with("必殺對決"):
				return "no-center-card"
			return "ok"
	return "no-clash-log"


func _debug_clash_pick_wins() -> String:
	_debug_clash_begin()
	var qb := _debug_actor("player", "QB", {"passing": 8})
	var db := _debug_actor("cpu", "CB", {"intercept": 120})
	qb["id"] = 0
	db["id"] = 1
	actors = [qb, db]
	_activate({"actor": 0, "tech": _debug_tech("pass", 1), "kick": false})
	ball["mode"] = "air"
	ball["acc_bonus"] = pass_acc_bonus
	ball["t"] = 0.0
	ball["dur"] = 1.0
	_activate({"actor": 1, "tech": _debug_tech("intercept", 3), "kick": false})
	if pass_acc_bonus != 0:
		return "acc-kept:%d" % pass_acc_bonus
	if float(ball.get("acc_bonus", -1)) != 0.0:
		return "ball-acc"
	if float(ball.get("int_bonus", 0.0)) != 16.0:
		return "int-lost"
	return "ok"


func _debug_clash_tackle_wins() -> String:
	_debug_clash_begin()
	var back := _debug_actor("player", "RB", {"speed": 8, "power": 8})
	var lb := _debug_actor("cpu", "LB", {"power": 120})
	back["id"] = 0
	lb["id"] = 1
	actors = [back, lb]
	_activate({"actor": 0, "tech": _debug_tech("run", 1), "kick": false})
	if not bool(back["break_next"]):
		return "no-break"
	_activate({"actor": 1, "tech": _debug_tech("tackle", 3), "kick": false})
	if bool(back["break_next"]):
		return "break-kept"
	if int(lb["tackle_bonus"]) != 18:
		return "tackle-bonus:%d" % int(lb["tackle_bonus"])
	return "ok"


func _debug_clash_kick_wins() -> String:
	_debug_clash_begin()
	kick_actor = _debug_actor("player", "K", {"passing": 120})
	var rusher := _debug_actor("cpu", "DL", {"power": 8})
	rusher["id"] = 0
	actors = [rusher]
	_activate({"actor": -1, "tech": _debug_tech("kick", 3), "kick": true})
	_activate({"actor": 0, "tech": _debug_tech("blitz", 1), "kick": false})
	if kick_boost != 12:
		return "kick-boost:%d" % kick_boost
	if int(rusher["rush_bonus"]) != 0:
		return "rush-kept:%d" % int(rusher["rush_bonus"])
	return "ok"


func _debug_clash_same_team() -> String:
	_debug_clash_begin()
	var qb := _debug_actor("player", "QB", {"passing": 80})
	var wr := _debug_actor("player", "WR", {"catching": 80})
	qb["id"] = 0
	wr["id"] = 1
	actors = [qb, wr]
	_activate({"actor": 0, "tech": _debug_tech("pass", 1), "kick": false})
	_activate({"actor": 1, "tech": _debug_tech("catch", 1), "kick": false})
	if pass_acc_bonus != 12:
		return "same-pass"
	if live_hissatsu.size() != 2:
		return "same-live:%d" % live_hissatsu.size()
	return "ok"


func _debug_user_defense() -> String:
	var saved_off := offense_team
	var saved_call := def_call
	var saved_tactic := tactic_id
	var fail := _debug_user_defense_body()
	offense_team = saved_off
	def_call = saved_call
	tactic_id = saved_tactic
	user_blitz_done = false
	user_int_done = false
	user_tackle_done = false
	return fail


func _debug_user_defense_body() -> String:
	_debug_clash_begin()
	offense_team = "cpu"
	def_call = "zone"
	tactic_id = "zone"
	var rec := _debug_actor("cpu", "WR", {})
	var far := _debug_actor("player", "CB", {"intercept": 80})
	rec["id"] = 0
	far["id"] = 1
	rec["x"] = 60.0
	rec["y"] = 10.0
	far["x"] = 60.0
	far["y"] = 40.0
	far["techs"] = [_debug_tech("intercept", 2)]
	rec["techs"] = []
	actors = [rec, far]
	if not _user_intercept_action(Vector2(60, 10), rec).is_empty():
		return "far-intercept"
	far["x"] = 60.2
	far["y"] = 10.3
	var near_action := _user_intercept_action(Vector2(60, 10), rec)
	if near_action.is_empty() or int(near_action["actor"]) != 1:
		return "no-intercept"
	ball["mode"] = "air"
	_activate(near_action)
	if int(far["tp"]) != 90:
		return "intercept-tp:%d" % int(far["tp"])
	if float(ball.get("int_bonus", 0.0)) != 16.0:
		return "intercept-bonus"
	if int(ball.get("int_actor", -1)) != 1:
		return "intercept-actor"
	def_call = "blitz"
	if not _user_intercept_action(Vector2(60, 10), rec).is_empty():
		return "blitz-intercept"
	_debug_clash_begin()
	offense_team = "cpu"
	def_call = "zone"
	var dl := _debug_actor("player", "DL", {})
	var cb := _debug_actor("player", "CB", {})
	var wr := _debug_actor("cpu", "WR", {})
	dl["id"] = 0
	cb["id"] = 1
	wr["id"] = 2
	dl["techs"] = []
	cb["techs"] = [_debug_tech("intercept", 3)]
	wr["techs"] = []
	wr["x"] = 40.0
	wr["y"] = 20.0
	dl["x"] = 40.1
	dl["y"] = 20.1
	cb["x"] = 42.0
	cb["y"] = 20.0
	actors = [dl, cb, wr]
	if not _user_intercept_action(Vector2(40, 20), wr).is_empty():
		return "skipped-nearest"
	_debug_clash_begin()
	offense_team = "cpu"
	def_call = "blitz"
	var low := _debug_actor("player", "DL", {"power": 90})
	var high := _debug_actor("player", "LB", {"power": 40})
	low["id"] = 0
	high["id"] = 1
	low["techs"] = [_debug_tech("blitz", 1)]
	high["techs"] = [_debug_tech("blitz", 3)]
	actors = [low, high]
	var picked := _user_blitz_action()
	if picked.is_empty() or int(picked["actor"]) != 0:
		return "blitz-level"
	low["techs"] = [_debug_tech("blitz", 1)]
	high["techs"] = [_debug_tech("blitz", 1)]
	picked = _user_blitz_action()
	if picked.is_empty() or int(picked["actor"]) != 0:
		return "blitz-power"
	_activate(picked)
	if int(low["tp"]) != 90:
		return "blitz-tp:%d" % int(low["tp"])
	if int(low["rush_bonus"]) != 10 or int(high["rush_bonus"]) != 10:
		return "blitz-rush"
	offense_team = "player"
	if not _user_blitz_action().is_empty():
		return "off-blitz"
	_debug_clash_begin()
	offense_team = "cpu"
	def_call = "man"
	var back := _debug_actor("cpu", "RB", {})
	var lb := _debug_actor("player", "LB", {"power": 70})
	var bare := _debug_actor("player", "DL", {})
	back["id"] = 0
	lb["id"] = 1
	bare["id"] = 2
	back["techs"] = []
	lb["techs"] = [_debug_tech("tackle", 2)]
	bare["techs"] = []
	actors = [back, lb]
	_fire_user_tackle(bare)
	if user_tackle_done:
		return "empty-tackle"
	_fire_user_tackle(lb)
	if int(lb["tackle_bonus"]) != 18:
		return "tackle-bonus:%d" % int(lb["tackle_bonus"])
	var tp_after := int(lb["tp"])
	_fire_user_tackle(lb)
	if int(lb["tp"]) != tp_after:
		return "tackle-twice"
	offense_team = "player"
	user_tackle_done = false
	if not _user_tackle_action(lb).is_empty():
		return "off-tackle"
	return "ok"


func _deck_icon_count() -> int:
	if deck_grid == null:
		return 0
	var n := 0
	for child in deck_grid.get_children():
		if child is Button:
			n += 1
	return n


func _debug_camera_zoom() -> String:
	if camera == null or ball.is_empty():
		return "no-camera"
	var saved_x := float(ball.get("x", 0.0))
	cam_cut = true
	_aim_camera(1.0)
	if camera.zoom.x < 1.7:
		ball["x"] = saved_x
		return "zoom-in:%.2f" % camera.zoom.x
	ball["x"] = saved_x + CAM_ZOOM_YARDS * float(chains.dir)
	_aim_camera(1.0)
	var far_zoom := camera.zoom.x
	ball["x"] = saved_x
	cam_cut = true
	_aim_camera(1.0)
	if far_zoom > 1.4:
		return "zoom-out:%.2f" % far_zoom
	return "ok"


func debug_command_round() -> String:
	autoplay = true
	suppress_save = true
	seed(3)
	_new_drive("player")
	if _team_tactics().size() < 6:
		return "tactics:%d" % _team_tactics().size()
	if _deck_icon_count() < 3:
		return "form-icons:%d" % _deck_icon_count()
	cmd_step = "play"
	_layout_presnap()
	if _deck_icon_count() < 6:
		return "tactic-buttons:%d" % _deck_icon_count()
	var qb := _qb()
	var rb := _rb()
	if qb.is_empty() or rb.is_empty():
		return "no-skill"
	tactic_id = "run_left"
	_commit_command()
	if phase != Phase.LIVE or off_play != "run_left":
		return "run-not-armed"
	var zoom_fail := _debug_camera_zoom()
	if zoom_fail != "ok":
		return zoom_fail
	var handed_to_rb := false
	var guard := 0
	while phase == Phase.LIVE and guard < 40:
		guard += 1
		_tick_live(0.05, 0.05)
		if handed and int(ball.get("holder", -1)) == int(rb["id"]):
			handed_to_rb = true
			break
	if not handed_to_rb:
		return "handoff"
	guard = 0
	while phase == Phase.LIVE and guard < 220:
		guard += 1
		_tick_live(0.05, 0.05)
	if phase == Phase.LIVE:
		return "stuck-run"
	_new_drive("player")
	qb = _qb()
	tactic_id = "short"
	cmd_uid = str(qb["uid"])
	cmd_slot = "QB"
	cmd_id = "lightning_bullet"
	var bullet_ok := false
	for tech in _techs_for(qb):
		if str(tech["id"]) == "lightning_bullet":
			bullet_ok = true
	if not bullet_ok:
		return "no-bullet"
	var techs_before := tech_count
	_commit_command()
	if phase != Phase.LIVE or script_tech != "lightning_bullet":
		return "pass-not-armed"
	guard = 0
	while phase == Phase.LIVE and guard < 240:
		guard += 1
		_tick_live(0.05, 0.05)
	if phase == Phase.LIVE:
		return "stuck-pass"
	if tech_count <= techs_before:
		return "bullet-not-fired"
	_new_drive("cpu")
	var def_ids: PackedStringArray = []
	for tactic in _team_tactics():
		def_ids.append(str(tactic["id"]))
	if not def_ids.has("man") or not def_ids.has("zone") or not def_ids.has("blitz"):
		return "def-tactics"
	tactic_id = "zone"
	_commit_command()
	if phase != Phase.LIVE or def_call != "zone":
		return "def-call"
	var idle := 0
	for a in actors:
		if str(a["team"]) == "player" and str(a["order"]) == "hold":
			idle += 1
	if idle > 0:
		return "def-idle:%d" % idle
	_new_drive("player")
	chains.down = 4
	cmd_step = "play"
	_layout_presnap()
	var punt_ok := false
	for tactic2 in _team_tactics():
		if str(tactic2["id"]) == "punt":
			punt_ok = true
	if not punt_ok:
		return "no-punt"
	tactic_id = "punt"
	cmd_step = "actor"
	var punter := _bench_sheet("P")
	var thunder := false
	for tech2 in _techs_for(punter):
		if str(tech2["id"]) == "thunder_punt":
			thunder = true
	if not thunder:
		return "no-thunder"
	_layout_presnap()
	if action_box.get_child_count() < 1:
		return "punt-techs:%d" % action_box.get_child_count()
	score_p = 0
	score_c = 0
	quarter = 1
	phase = Phase.INTRO
	return "ok"


func debug_fast_game() -> String:
	set_process(false)
	autoplay = true
	suppress_save = true
	quarter_len = 30.0
	clock = quarter_len
	seed(1)
	var guard := 0
	while guard < 8000 and phase != Phase.GAME_OVER:
		guard += 1
		if phase == Phase.INTRO or phase == Phase.PRE_SNAP:
			if phase == Phase.INTRO:
				_new_drive("player")
			if chains.down >= 4 and (off_play == "fg" or off_play == "punt" or offense_team == "player"):
				var kind := "fg" if chains.dist_to_goal() + 17.0 < 52.0 else "punt"
				if offense_team != "player" and (off_play == "fg" or off_play == "punt"):
					kind = off_play
				_start_pre_kick(kind)
			else:
				if offense_team == "player":
					var menu := ["run_mid", "run_left", "short", "deep", "play_action", "run_right"]
					off_play = menu[guard % menu.size()]
					off_form = "iform" if str(off_play).begins_with("run") else "shotgun"
					_rebuild_actors()
				_snap()
		elif phase == Phase.LIVE:
			_tick_live(0.12, 0.12)
		elif phase == Phase.PRE_KICK:
			_start_kick_anim()
		elif phase == Phase.KICK_ANIM:
			_tick_kick(0.2)
		elif phase == Phase.RESOLVE:
			_do_next()
		else:
			break
	var state := "DONE" if phase == Phase.GAME_OVER else "STUCK"
	return "%s guard=%d phase=%d Q%d clock=%.0f score=%d-%d plays=%d\n%s" % [state, guard, phase, quarter, clock, score_p, score_c, full_log.size(), "\n".join(full_log)]


func _debug_log() -> String:
	var body := ""
	for line in logs:
		body += str(line) + " | "
	return body
