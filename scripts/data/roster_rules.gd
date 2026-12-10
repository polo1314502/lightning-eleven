extends RefCounted
## 先發格子與位置資格。11 人進攻 + 11 人防守 + K/P。

const OFF_SLOTS: Array[String] = ["QB", "RB", "FB", "WR1", "WR2", "WR3", "TE", "OL1", "OL2", "OL3", "OL4", "OL5"]
const DEF_SLOTS: Array[String] = ["DL1", "DL2", "DL3", "DL4", "LB1", "LB2", "LB3", "CB1", "CB2", "S1", "S2"]
const ST_SLOTS: Array[String] = ["K", "P"]


static func all_slots() -> Array:
	var s: Array = []
	s.append_array(OFF_SLOTS)
	s.append_array(DEF_SLOTS)
	s.append_array(ST_SLOTS)
	return s


static func group_of(slot: String) -> String:
	if slot == "QB":
		return "QB"
	if slot == "RB":
		return "RB"
	if slot == "FB":
		return "FB"
	if slot.begins_with("WR"):
		return "WR"
	if slot == "TE":
		return "TE"
	if slot.begins_with("OL"):
		return "OL"
	if slot.begins_with("DL"):
		return "DL"
	if slot.begins_with("LB"):
		return "LB"
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("S"):
		return "S"
	if slot == "K":
		return "K"
	if slot == "P":
		return "P"
	return slot


static func eligible(slot: String, pos: String) -> bool:
	match group_of(slot):
		"QB":
			return pos == "QB"
		"RB":
			return pos == "RB"
		"FB":
			return pos == "RB" or pos == "TE"
		"WR":
			return pos == "WR"
		"TE":
			return pos == "TE" or pos == "WR"
		"OL":
			return pos == "OL"
		"DL":
			return pos == "DL"
		"LB":
			return pos == "LB"
		"CB":
			return pos == "CB"
		"S":
			return pos == "S" or pos == "CB"
		"K":
			return pos == "K" or pos == "P"
		"P":
			return pos == "P" or pos == "K"
	return false


static func primary(slot: String, pos: String) -> bool:
	match group_of(slot):
		"FB":
			return pos == "RB"
		"TE":
			return pos == "TE"
		"S":
			return pos == "S"
		"K":
			return pos == "K"
		"P":
			return pos == "P"
		_:
			return eligible(slot, pos)


static func rate(p: PlayerCard, slot: String) -> int:
	var bonus := 40 if primary(slot, p.pos) else 0
	var spd := p.speed
	var pow := p.power
	var pas := p.passing
	var cat := p.catching
	var inter := p.intercept
	var stam := p.stamina
	match group_of(slot):
		"QB":
			return pas * 2 + spd + bonus
		"RB":
			return spd * 2 + pow + bonus
		"FB":
			return pow * 2 + spd + bonus
		"WR":
			return cat * 2 + spd + bonus
		"TE":
			return cat + pow + spd + bonus
		"OL":
			return pow * 2 + stam + bonus
		"DL":
			return pow * 2 + spd + bonus
		"LB":
			return inter * 2 + pow + spd + bonus
		"CB", "S":
			return inter * 2 + spd + bonus
		"K", "P":
			return pas * 2 + bonus
	return bonus


static func stat_name(pos: String, key: String) -> String:
	if key == "passing" and pos == "K":
		return "射門"
	if key == "passing" and pos == "P":
		return "棄踢"
	match key:
		"speed":
			return "速度"
		"power":
			return "力量"
		"passing":
			return "傳球"
		"catching":
			return "接球"
		"intercept":
			return "攔截"
		"stamina":
			return "體力"
	return key


static func stat_help(pos: String, key: String) -> String:
	if key == "passing" and pos == "K":
		return "射門與附加分的命中率。"
	if key == "passing" and pos == "P":
		return "棄踢能踢多遠。"
	match key:
		"speed":
			return "場上跑多快。持球被撞時，也用來甩開擒抱。"
		"power":
			return "擋人時和對方比力氣。持球被撞時用來推開防守。"
		"passing":
			return "傳球飛得更快，防守比較來不及貼到落點。"
		"catching":
			return "和貼身防守的攔截比，決定接不接得住。"
		"intercept":
			return "球在空中時用來搶截。擒抱時也算一份。"
		"stamina":
			return "必殺技的 TP 上限、每檔之間回多少 TP，以及開球一段時間後還剩多少速度。"
	return ""


static func slot_label(slot: String) -> String:
	match slot:
		"QB":
			return "四分衛 QB"
		"RB":
			return "跑鋒 RB"
		"FB":
			return "全衛 FB"
		"WR1":
			return "外接收員 WR1"
		"WR2":
			return "外接收員 WR2"
		"WR3":
			return "外接收員 WR3"
		"TE":
			return "近端 TE"
		"K":
			return "射門 K"
		"P":
			return "棄踢 P"
		_:
			if slot.begins_with("OL"):
				return "線鋒 " + slot
			if slot.begins_with("DL"):
				return "防線 " + slot
			if slot.begins_with("LB"):
				return "線衛 " + slot
			if slot.begins_with("CB"):
				return "角衛 " + slot
			if slot.begins_with("S"):
				return "安全衛 " + slot
			return slot
