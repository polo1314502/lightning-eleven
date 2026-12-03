extends RefCounted
## 把球員卡轉成比賽中的演員字典。位置仍由模擬使用，畫面節點只負責畫。

const H = preload("res://scripts/data/hissatsu_db.gd")


static func make_actor(p: PlayerCard, team: String, slot: String, bonus: int, perf: float) -> Dictionary:
	var spd := mini(112, int(round((float(p.speed) + float(bonus)) * perf)))
	var pow := mini(112, int(round((float(p.power) + float(bonus)) * perf)))
	var pas := mini(112, int(round((float(p.passing) + float(bonus)) * perf)))
	var cat := mini(112, int(round((float(p.catching) + float(bonus)) * perf)))
	var inter := mini(112, int(round((float(p.intercept) + float(bonus)) * perf)))
	var stam := mini(112, int(round((float(p.stamina) + float(bonus)) * perf)))
	var role := p.pos
	var yps := 3.25 + float(spd) / 99.0 * 7.1
	if role == "OL":
		yps *= 0.7
	elif role == "DL":
		yps *= 0.86
	elif role == "K" or role == "P":
		yps *= 0.75
	var techs: Array = []
	for entry in p.techs:
		var tech := entry as TechLevel
		if tech == null:
			continue
		var d := H.get_def(tech.id)
		techs.append({
			"id": tech.id,
			"level": tech.level,
			"name": d.display_name,
			"kind": d.kind,
			"cost": d.cost,
		})
	var tp_max := 70 + int(stam / 3.2)
	return {
		"id": -1,
		"uid": p.id,
		"pname": p.display_name,
		"role": role,
		"slot": slot,
		"team": team,
		"x": 0.0,
		"y": 27.0,
		"home_x": 0.0,
		"home_y": 27.0,
		"yps": yps,
		"power": pow,
		"speed": spd,
		"passing": pas,
		"catching": cat,
		"intercept": inter,
		"stamina": stam,
		"techs": techs,
		"tp": tp_max,
		"tp_max": tp_max,
		"order": "hold",
		"route": [],
		"route_i": 0,
		"block_id": -1,
		"cover_id": -1,
		"stun": 0.0,
		"whiff": 0.0,
		"boost": 0.0,
		"boost_mul": 1.0,
		"break_next": false,
		"block_bonus": 0,
		"rush_bonus": 0,
		"engaged": false,
		"shed": false,
		"used": [],
		"has_ball": false,
		"zone_x": 0.0,
		"zone_y": 27.0,
		"dest_x": 0.0,
		"dest_y": 27.0,
	}
