extends Node
## 跨場景存檔：陣容、球探點、行動點、週數。比賽中的即時狀態不放在這裡。

const PlayerDB = preload("res://scripts/data/player_db.gd")
const Rules = preload("res://scripts/data/roster_rules.gd")

const SAVE_PATH := "user://lightning_eleven_save.json"
const OPPONENTS := [
	{"name": "影之野狼", "short": "野狼"},
	{"name": "鐵騎軍團", "short": "鐵騎"},
	{"name": "暴風艦", "short": "暴風"},
	{"name": "王者皇冠", "short": "皇冠"},
	{"name": "深淵獵手", "short": "深淵"},
	{"name": "雷鳴重裝", "short": "雷鳴"},
]

var owned: Array = []
var free_agents: Array = []
var lineup: Dictionary = {}
var week: int = 1
var wins: int = 0
var losses: int = 0
var ties: int = 0
var scout: int = 6
var ap: int = 3
var last_result: String = ""
var started: bool = false


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func new_game() -> void:
	owned.clear()
	free_agents.clear()
	lineup.clear()
	for raw in PlayerDB.all_templates():
		var template := raw as PlayerCard
		var inst := template.duplicate(true) as PlayerCard
		inst.condition = 100
		if template.starter:
			owned.append(inst)
		else:
			free_agents.append(inst)
	week = 1
	wins = 0
	losses = 0
	ties = 0
	scout = 6
	ap = 3
	last_result = "新賽季開始。先發已自動編好，可以先招募或訓練再比賽。"
	started = true
	auto_lineup()
	save_game()


func save_game() -> void:
	var data := {
		"version": 1,
		"owned": _save_list(owned),
		"free": _save_list(free_agents),
		"lineup": lineup,
		"week": week,
		"wins": wins,
		"losses": losses,
		"ties": ties,
		"scout": scout,
		"ap": ap,
		"last": last_result,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("無法寫入存檔")
		return
	f.store_string(JSON.stringify(data))
	f.close()


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	owned = _norm_list(parsed.get("owned", []))
	free_agents = _norm_list(parsed.get("free", []))
	lineup = {}
	var raw_line = parsed.get("lineup", {})
	if typeof(raw_line) == TYPE_DICTIONARY:
		for k in raw_line.keys():
			lineup[str(k)] = str(raw_line[k])
	week = int(parsed.get("week", 1))
	wins = int(parsed.get("wins", 0))
	losses = int(parsed.get("losses", 0))
	ties = int(parsed.get("ties", 0))
	scout = int(parsed.get("scout", 0))
	ap = int(parsed.get("ap", 0))
	last_result = str(parsed.get("last", ""))
	started = true
	fill_empty_slots()
	return lineup_complete() or not owned.is_empty()


func _save_list(list: Array) -> Array:
	var out: Array = []
	for entry in list:
		var card := entry as PlayerCard
		if card != null:
			out.append(card.to_save())
	return out


func _norm_list(value) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in value:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		out.append(PlayerCard.from_save(item))
	return out


func get_player(pid: String) -> PlayerCard:
	for entry in owned:
		var card := entry as PlayerCard
		if card != null and card.id == pid:
			return card
	for entry in free_agents:
		var card := entry as PlayerCard
		if card != null and card.id == pid:
			return card
	return null


func opponent() -> Dictionary:
	return OPPONENTS[(maxi(1, week) - 1) % OPPONENTS.size()]


func week_bonus() -> int:
	return mini(18, (maxi(1, week) - 1) * 2)


func lineup_complete() -> bool:
	for slot in Rules.all_slots():
		if not lineup.has(slot) or str(lineup[slot]) == "":
			return false
		if get_player(str(lineup[slot])) == null:
			return false
	return true


func missing_slots() -> Array:
	var miss: Array = []
	for slot in Rules.all_slots():
		if not lineup.has(slot) or get_player(str(lineup.get(slot, ""))) == null:
			miss.append(slot)
	return miss


func auto_lineup() -> void:
	lineup.clear()
	var used := {}
	for slot in Rules.all_slots():
		var best: PlayerCard = null
		var best_score := -1
		for entry in owned:
			var p := entry as PlayerCard
			if used.has(p.id):
				continue
			if not Rules.eligible(slot, p.pos):
				continue
			var sc := Rules.rate(p, slot)
			if sc > best_score:
				best_score = sc
				best = p
		if best != null:
			lineup[slot] = best.id
			used[best.id] = true
	save_game()


func fill_empty_slots() -> void:
	var used := {}
	for slot in lineup.keys():
		used[str(lineup[slot])] = true
	var changed := false
	for slot in Rules.all_slots():
		if lineup.has(slot) and get_player(str(lineup[slot])) != null:
			continue
		var best: PlayerCard = null
		var best_score := -1
		for entry in owned:
			var p := entry as PlayerCard
			if used.has(p.id):
				continue
			if not Rules.eligible(slot, p.pos):
				continue
			var sc := Rules.rate(p, slot)
			if sc > best_score:
				best_score = sc
				best = p
		if best != null:
			lineup[slot] = best.id
			used[best.id] = true
			changed = true
	if changed:
		save_game()


func set_lineup_slot(slot: String, pid: String) -> void:
	var previous := str(lineup.get(slot, ""))
	for other in lineup.keys():
		if str(other) == slot:
			continue
		if str(lineup[other]) == pid:
			lineup[other] = previous
	lineup[slot] = pid
	save_game()


func eligible_owned(slot: String) -> Array:
	var list: Array = []
	for entry in owned:
		var p := entry as PlayerCard
		if Rules.eligible(slot, p.pos):
			list.append(p)
	list.sort_custom(func(a, b): return Rules.rate(a, slot) > Rules.rate(b, slot))
	return list


func recruit(pid: String) -> String:
	if ap < 1:
		return "沒有行動點。"
	var idx := -1
	for i in free_agents.size():
		if (free_agents[i] as PlayerCard).id == pid:
			idx = i
			break
	if idx < 0:
		return "找不到這名球員。"
	var p := free_agents[idx] as PlayerCard
	if scout < p.cost:
		return "球探點不足。"
	scout -= p.cost
	ap -= 1
	free_agents.remove_at(idx)
	owned.append(p)
	fill_empty_slots()
	last_result = "招募了 %s。" % p.display_name
	save_game()
	return "OK"


func train_stat(pid: String, stat: String) -> String:
	if ap < 1:
		return "沒有行動點。"
	var p := get_player(pid)
	if p == null or not _is_owned(pid):
		return "只能訓練自己的球員。"
	var cur := p.stat(stat)
	if cur < 0:
		return "沒有這項能力。"
	if p.condition < 12:
		return "體能不足，先休息。"
	if cur >= 99:
		return "這項能力已到 99。"
	p.set_stat(stat, mini(99, cur + 3))
	p.condition = maxi(0, p.condition - 12)
	ap -= 1
	last_result = "%s 的%s +3。" % [p.display_name, Rules.stat_name(p.pos, stat)]
	save_game()
	return "OK"


func train_tech(pid: String, tech_id: String) -> String:
	if ap < 1:
		return "沒有行動點。"
	var p := get_player(pid)
	if p == null:
		return "找不到球員。"
	if p.condition < 15:
		return "體能不足，先休息。"
	for entry in p.techs:
		var tech := entry as TechLevel
		if tech == null or tech.id != tech_id:
			continue
		if tech.level >= 3:
			return "特殊技已是最高等級。"
		tech.level += 1
		p.condition = maxi(0, p.condition - 15)
		ap -= 1
		last_result = "%s 的特殊技提升到 Lv.%d。" % [p.display_name, tech.level]
		save_game()
		return "OK"
	return "這名球員沒有該特殊技。"


func rest_one(pid: String) -> String:
	if ap < 1:
		return "沒有行動點。"
	var p := get_player(pid)
	if p == null:
		return "找不到球員。"
	p.condition = mini(100, p.condition + 40)
	ap -= 1
	last_result = "%s 休息，體能恢復。" % p.display_name
	save_game()
	return "OK"


func rest_all() -> String:
	if ap < 2:
		return "全員休息需要 2 點行動點。"
	for entry in owned:
		var p := entry as PlayerCard
		p.condition = mini(100, p.condition + 25)
	ap -= 2
	last_result = "全員輕休，體能上升。"
	save_game()
	return "OK"


func finish_match(player_score: int, cpu_score: int, summary: String) -> void:
	var reward := 2
	var headline := "平手"
	if player_score > cpu_score:
		wins += 1
		reward = 3
		headline = "勝利"
	elif player_score < cpu_score:
		losses += 1
		reward = 1
		headline = "落敗"
	else:
		ties += 1
		reward = 2
	scout += reward
	var starters := {}
	for slot in lineup.keys():
		starters[str(lineup[slot])] = true
	for entry in owned:
		var p := entry as PlayerCard
		var loss := 6
		if starters.has(p.id):
			var cut := int(p.stamina / 30)
			loss = maxi(8, 16 - cut)
		p.condition = maxi(0, p.condition - loss)
	week += 1
	ap = 3
	last_result = "%s  %d - %d。球探點 +%d。\n%s" % [headline, player_score, cpu_score, reward, summary]
	save_game()


func average_condition() -> int:
	if owned.is_empty():
		return 100
	var sum := 0
	for entry in owned:
		sum += (entry as PlayerCard).condition
	return int(round(float(sum) / float(owned.size())))


func _is_owned(pid: String) -> bool:
	for entry in owned:
		if (entry as PlayerCard).id == pid:
			return true
	return false
