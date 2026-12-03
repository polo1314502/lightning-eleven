extends RefCounted
## 進攻陣型站位。dx 為「進攻方向」碼數：負值在後場，正值越過攻防線。
## y 是球場寬度 0–53.3，刻意拉開口距，讓 11 人在俯視圖裡讀得清楚。

static func offense_align(form: String) -> Array:
	match form:
		"iform":
			return [
				["OL1", 0.0, 17.0],
				["OL2", 0.0, 22.0],
				["OL3", 0.0, 26.6],
				["OL4", 0.0, 31.2],
				["OL5", 0.0, 36.2],
				["TE", 0.4, 41.2],
				["WR1", 1.0, 3.2],
				["WR2", 1.0, 50.0],
				["QB", -4.4, 26.6],
				["FB", -6.8, 26.6],
				["RB", -9.2, 26.6],
			]
		"spread":
			return [
				["OL1", 0.0, 19.0],
				["OL2", 0.0, 23.4],
				["OL3", 0.0, 27.2],
				["OL4", 0.0, 31.0],
				["OL5", 0.0, 35.4],
				["WR1", 1.0, 2.4],
				["WR3", 1.0, 8.6],
				["TE", 1.0, 44.6],
				["WR2", 1.0, 50.8],
				["QB", -5.2, 27.0],
				["RB", -5.2, 33.2],
			]
		_:
			# shotgun
			return [
				["OL1", 0.0, 17.0],
				["OL2", 0.0, 22.0],
				["OL3", 0.0, 26.6],
				["OL4", 0.0, 31.2],
				["OL5", 0.0, 36.2],
				["TE", 0.5, 41.0],
				["WR1", 1.0, 3.2],
				["WR3", 1.0, 11.0],
				["WR2", 1.0, 50.0],
				["RB", -5.0, 21.6],
				["QB", -5.2, 29.4],
			]


static func form_name(form: String) -> String:
	match form:
		"iform":
			return "強襲 I-Form"
		"shotgun":
			return "霰彈 Shotgun"
		"spread":
			return "分散 Spread"
		"base":
			return "4-3 基本"
		"nickel":
			return "鎳牌 Nickel"
		"goal":
			return "近端 Goal"
	return form


static func play_name(play: String) -> String:
	match play:
		"run_left":
			return "左跑"
		"run_mid":
			return "中跑"
		"run_right":
			return "右跑"
		"short":
			return "短傳"
		"deep":
			return "深傳"
		"play_action":
			return "假跑傳球"
		"punt":
			return "棄踢"
		"fg":
			return "射門"
		"man":
			return "人釘人"
		"zone":
			return "區域"
		"blitz":
			return "突襲"
	return play


static func cpu_offense(down: int, ytg: float, dist_goal: float) -> Dictionary:
	if down >= 4:
		var fg_dist := dist_goal + 17.0
		if fg_dist <= 50.0 and ytg >= 3.0:
			return {"form": "shotgun", "play": "fg"}
		if ytg <= 1.6 and dist_goal < 58.0:
			return {"form": "iform", "play": "run_mid"}
		return {"form": "shotgun", "play": "punt"}
	if ytg >= 8.0 and down >= 2:
		return {
			"form": "spread" if randf() > 0.45 else "shotgun",
			"play": "deep" if ytg >= 12.0 and randf() > 0.4 else "short",
		}
	if ytg <= 2.2:
		return {"form": "iform", "play": "run_mid" if randf() > 0.35 else "run_left"}
	var roll := randf()
	var form := "shotgun" if roll > 0.42 else "iform"
	var play := "run_mid"
	if roll < 0.22:
		play = "run_left"
	elif roll < 0.4:
		play = "run_right"
	elif roll < 0.62:
		play = "short"
	elif roll < 0.8:
		play = "play_action"
	else:
		play = "run_mid"
		form = "iform"
	return {"form": form, "play": play}


static func cpu_defense(down: int, ytg: float, dist_goal: float) -> Dictionary:
	if dist_goal < 8.0:
		return {"form": "goal", "call": "man" if ytg < 3.0 else "blitz"}
	if down >= 3 and ytg >= 7.0:
		return {"form": "nickel", "call": "zone" if randf() > 0.45 else "man"}
	if down >= 3 and ytg <= 2.0:
		return {"form": "base", "call": "blitz"}
	if randf() > 0.55:
		return {"form": "base", "call": "zone"}
	return {"form": "base", "call": "man"}


## 開球前與每檔結束的一句話。只描述模擬裡真的會發生的事：
## 假跑 0.72 秒內，沒有衝鋒的線衛會追跑鋒；突襲的 LB1／LB3 繼續衝，而且假跑出球最慢。
## 短傳 1.25 秒、深傳 1.65 秒出手。區域落點大約線衛 5、角衛 7、安全衛 13 碼，深傳直線約 18 碼，球出手後區域才回追。
## 突襲讓線上衝鋒 +6，跑陣時全員仍會追，差別在這 6 點。


static func down_words(down: int, ytg: float, goal: bool) -> String:
	if goal:
		return "第 %d 檔、達陣" % down
	if ytg < 1.0:
		return "第 %d 檔還差不足 1 碼" % down
	return "第 %d 檔還差 %d 碼" % [down, maxi(1, int(ceil(ytg)))]


static func _form_short(form: String) -> String:
	match form:
		"nickel":
			return "鎳牌"
		"goal":
			return "近端"
		_:
			return ""


## 對方防守為什麼這樣叫。call 用已經決定的那一個，所以區域／人釘人的隨機結果會對得上。
static func defense_read(down: int, ytg: float, dist_goal: float, form: String, call: String) -> String:
	if dist_goal < 8.0:
		if ytg < 3.0:
			return "近端還差很短，對方釘人，防你偷一碼。"
		return "近端，對方用突襲壓上來。"
	if down >= 3 and ytg >= 7.0:
		var how := "區域" if call == "zone" else "人釘人"
		var shape := _form_short(form)
		var named := how if shape == "" else "%s、%s" % [shape, how]
		return "%s，對方用%s等傳球。" % [down_words(down, ytg, false), named]
	if down >= 3 and ytg <= 2.0:
		return "%s，對方突襲，要擋住短碼。" % down_words(down, ytg, false)
	if call == "blitz":
		return "對方這檔選擇突襲。"
	if call == "zone":
		return "一般檔數，對方守區域。"
	return "一般檔數，對方用人釘人。"


## 對方進攻的傾向。不揭曉隨機的那一叫，只講 cpu_offense 這條分支一定會做的事。
static func offense_read(down: int, ytg: float, dist_goal: float) -> String:
	if down >= 4:
		var fg_dist := dist_goal + 17.0
		if fg_dist <= 50.0 and ytg >= 3.0:
			return "%s，對方選擇射門。" % down_words(down, ytg, false)
		if ytg <= 1.6 and dist_goal < 58.0:
			return "%s，對方會強攻。" % down_words(down, ytg, false)
		return "%s，對方選擇棄踢。" % down_words(down, ytg, false)
	if ytg >= 8.0 and down >= 2:
		if ytg >= 12.0:
			return "%s，對方會傳球，深傳比較多。" % down_words(down, ytg, false)
		return "%s，對方改走傳球。" % down_words(down, ytg, false)
	if ytg <= 2.2:
		return "第 %d 檔還差很短，對方傾向強襲推進。" % down
	if down >= 3:
		return "%s，對方跑傳都有可能。" % down_words(down, ytg, false)
	return "檔數還早，對方跑傳都有可能。"


## 你已選的進攻，對上對方這檔的防守。
static func matchup_line(play: String, call: String) -> String:
	if play == "play_action" and call == "blitz":
		return "他們在突襲，假跑出球最慢，衝鋒的線衛繼續追四分衛。"
	if play == "play_action":
		return "假跑會把留在覆蓋的線衛吸去追跑鋒，邊鋒比較空。"
	if play == "deep" and call == "zone":
		return "深傳落在區域外面，球一出手他們會回追。"
	if play == "deep" and call == "man":
		return "人釘人跟著深傳，比的是邊鋒速度。"
	if play == "deep" and call == "blitz":
		return "深傳出手偏慢，突襲容易先抓到四分衛。"
	if play == "short" and call == "blitz":
		return "短傳出手最快，突襲離開後中路會空。"
	if play == "short" and call == "zone":
		return "短傳會丟進區域站好的位置。"
	if play == "short" and call == "man":
		return "人釘人跟著短傳，要先跑出一步。"
	if play.begins_with("run") and call == "blitz":
		return "突襲讓線上衝鋒更強，跑陣容易被擋下。"
	if play.begins_with("run"):
		return "跑陣面對一般追擊。"
	return ""


## 你已選的防守。不揭曉對方這檔的進攻。
static func defense_plan(call: String) -> String:
	match call:
		"zone":
			return "區域守住球路。短傳丟進站位，深傳要等安全衛回追。"
		"man":
			return "人釘人跟著接球者，比的是速度和攔截。"
		"blitz":
			return "突襲讓兩邊線衛衝鋒。假跑和深傳出球慢，短傳比較快。"
	return ""


## 這一檔結束的一句為什麼。snap 是開球當下，fact 是模擬寫下來的結果。
static func why_line(snap: Dictionary, fact: Dictionary) -> String:
	if snap.is_empty():
		return ""
	var line := _why_specific(snap, fact)
	if line != "":
		return line
	return _why_plain(snap, fact)


static func _why_specific(snap: Dictionary, fact: Dictionary) -> String:
	var play := str(snap.get("play", ""))
	var call := str(snap.get("call", ""))
	var user_off := bool(snap.get("user_off", true))
	var kind := str(fact.get("kind", ""))
	var sit := down_words(int(snap.get("down", 1)), float(snap.get("ytg", 10.0)), bool(snap.get("goal", false)))
	var sep := float(fact.get("sep", 0.0))
	var order := str(fact.get("order", ""))
	var open := sep >= 3.0
	var tight := sep < 2.2
	var gain := float(fact.get("gain", 0.0))
	var result := str(fact.get("result", ""))
	var covered := ""
	if order == "zone" or order == "cover":
		covered = order
	elif order == "" or order == "pursue":
		if call == "zone":
			covered = "zone"
		elif call == "man":
			covered = "cover"
	if kind == "sack" and play == "play_action" and call == "blitz":
		return "他們在突襲，假跑出球太慢，四分衛被擒殺。" if user_off else "你在突襲，他們的假跑出球太慢，四分衛被擒殺。"
	if kind == "sack" and play == "deep" and call == "blitz":
		return "%s，深傳還沒出手，突襲已經到了。" % sit if user_off else "%s，你的突襲在深傳出手前到了。" % sit
	if kind == "sack" and call == "blitz":
		return "他們在突襲，四分衛在傳球前被抓到。" if user_off else "你在突襲，四分衛在傳球前被抓到。"
	if kind == "sack":
		var sack_gap := _athlete_gap(fact, false)
		if sack_gap != "":
			return sack_gap
	if kind == "air" and play == "deep":
		return "%s，深傳落點離接球者太遠。" % sit
	if kind == "air":
		return "傳球落點離接球者太遠。"
	if kind in ["inc", "int"] and play == "deep" and covered == "zone" and not open:
		return _covered(sit, "深傳被區域蓋掉", fact, user_off, false)
	if kind in ["inc", "int"] and play == "deep" and covered == "cover" and not open:
		return _covered(sit, "深傳被人釘住", fact, user_off, true)
	if kind in ["inc", "int"] and play == "play_action" and covered == "zone" and not open:
		return "%s，假跑之後，球還是被區域蓋掉。" % sit if user_off else "%s，假跑之後，球被你的區域蓋掉。" % sit
	if kind == "catch" and play == "play_action" and bool(fact.get("pa_bit", false)) and open:
		return _play_action_freed(call, user_off, str(fact.get("role", "")), str(fact.get("off_name", "")))
	if kind == "catch" and play == "short" and call == "blitz":
		return "他們在突襲，短傳在人潮離開後傳出來了。" if user_off else "你在突襲，他們的短傳在人潮離開後傳出來了。"
	if kind == "catch" and play == "deep" and call == "zone" and open:
		return "%s，區域退得不夠深，深傳過去了。" % sit if user_off else "%s，你的區域退得不夠深，深傳過去了。" % sit
	if kind == "catch" and call == "man" and open:
		var who := str(fact.get("off_name", "接球者"))
		return "%s甩開人釘人。" % who if user_off else "%s甩開你的人釘人。" % who
	if kind in ["inc", "int"] and play == "short" and covered == "zone" and tight:
		return _covered(sit, "短傳被區域蓋掉", fact, user_off, false)
	if kind in ["catch", "inc", "int"] and tight:
		var gap := _catch_gap(fact, kind == "catch")
		if gap != "":
			return gap
	if kind == "run" and call == "blitz" and gain < 2.0 and result != "td":
		return "%s，他們突襲，跑陣被擋在線上。" % sit if user_off else "%s，你的突襲把跑陣擋在線上。" % sit
	if kind == "run" and call == "blitz" and (result == "td" or gain >= 4.0):
		if result == "td":
			return "他們雖然突襲，跑者還是跑進端區。" if user_off else "你雖然突襲，跑者還是跑進端區。"
		var pushed := _athlete_gap(fact, true)
		if pushed != "":
			return "他們雖然突襲，%s" % pushed if user_off else "你雖然突襲，%s" % pushed
		return "他們雖然突襲，跑者還是擠過去了。" if user_off else "你雖然突襲，跑者還是擠過去了。"
	if kind == "run":
		var body := _athlete_gap(fact, gain >= 3.0 or result == "td")
		if body != "":
			return body
	if kind == "fg":
		var dist := float(fact.get("dist", float(snap.get("dist", 0.0)) + 17.0))
		var made := "踢進了" if bool(fact.get("good", false)) else "沒有踢進"
		return "%s，射門 %.0f 碼，%s。" % [sit, dist, made]
	if kind == "punt":
		return "%s，這檔棄踢。" % sit
	return ""


static func _covered(sit: String, core: String, fact: Dictionary, user_off: bool, man: bool) -> String:
	var tail := core
	if not user_off:
		tail = "深傳被你的人釘住" if man and core.begins_with("深傳") else core
		if not man and core.find("區域") >= 0:
			tail = core.replace("被區域", "被你的區域")
		elif man and core.begins_with("短傳"):
			tail = "短傳被你釘住"
	if str(fact.get("kind", "")) == "int" and str(fact.get("def_name", "")) != "":
		return "%s，%s，%s攔截。" % [sit, tail, str(fact["def_name"])]
	return "%s，%s。" % [sit, tail]


static func _play_action_freed(call: String, user_off: bool, role: String, off_name: String) -> String:
	var who := "邊鋒" if role == "WR" or off_name == "" else off_name
	if call == "blitz":
		if user_off:
			return "他們在突襲，你的假跑把%s放出來了。" % who
		return "你在突襲，他們的假跑把%s放出來了。" % who
	var cover := "他們守區域" if call == "zone" else "他們用人釘人"
	if not user_off:
		cover = "你守區域" if call == "zone" else "你用人釘人"
	var yours := "你的" if user_off else "他們的"
	return "%s，%s假跑把%s放出來了。" % [cover, yours, who]


static func _catch_gap(fact: Dictionary, caught: bool) -> String:
	var off_name := str(fact.get("off_name", ""))
	var def_name := str(fact.get("def_name", ""))
	if off_name == "" or def_name == "":
		return ""
	var cat := int(fact.get("off_stat", 0))
	var inter := int(fact.get("def_stat", 0))
	if caught and cat - inter >= 15:
		return "%s的接球比%s高 %d，貼身把球抱住。" % [off_name, def_name, cat - inter]
	if not caught and inter - cat >= 15:
		if str(fact.get("kind", "")) == "int":
			return "%s的攔截比%s高 %d，跳起來摘球。" % [def_name, off_name, inter - cat]
		return "%s的攔截比%s高 %d，球被打掉。" % [def_name, off_name, inter - cat]
	return ""


static func _athlete_gap(fact: Dictionary, offense_won: bool) -> String:
	var off_name := str(fact.get("off_name", ""))
	var def_name := str(fact.get("def_name", ""))
	if off_name == "" or def_name == "":
		return ""
	var pg := int(fact.get("off_pow", 0)) - int(fact.get("def_pow", 0))
	var sg := int(fact.get("off_spd", 0)) - int(fact.get("def_spd", 0))
	if not offense_won:
		pg = -pg
		sg = -sg
	var winner := off_name if offense_won else def_name
	var loser := def_name if offense_won else off_name
	if pg >= 15 and pg >= sg:
		if offense_won:
			return "%s的力量比%s高 %d，接觸時推開了。" % [winner, loser, pg]
		var fell := "四分衛被擒殺。" if str(fact.get("kind", "")) == "sack" else "跑者被放倒。"
		return "%s的力量比%s高 %d，%s" % [winner, loser, pg, fell]
	if sg >= 18:
		if offense_won:
			return "%s的速度比%s高 %d，甩開了擒抱。" % [winner, loser, sg]
		return "%s的速度比%s高 %d，追到了跑者。" % [winner, loser, sg]
	return ""


static func _why_plain(snap: Dictionary, fact: Dictionary) -> String:
	var play := play_name(str(snap.get("play", "")))
	var call := play_name(str(snap.get("call", "")))
	var sit := down_words(int(snap.get("down", 1)), float(snap.get("ytg", 10.0)), bool(snap.get("goal", false)))
	var kind := str(fact.get("kind", ""))
	var gain := float(fact.get("gain", 0.0))
	var name := str(fact.get("off_name", ""))
	if kind == "catch":
		return "%s，%s對上%s，%s接住。" % [sit, play, call, name if name != "" else "接球者"]
	if kind in ["inc", "air"]:
		return "%s，%s對上%s，沒有傳成。" % [sit, play, call]
	if kind == "int":
		return "%s，%s對上%s，被攔截。" % [sit, play, call]
	if kind == "sack":
		return "%s，四分衛被擒殺。" % sit
	if kind == "run":
		# 跑陣時人釘人／區域都會追擊，只有突襲多了線上衝鋒。
		if str(snap.get("call", "")) == "blitz":
			return "%s，%s對上突襲，%s。" % [sit, play, _yards(gain)]
		return "%s，%s%s。" % [sit, play, _yards(gain)]
	if play != "" and call != "":
		return "%s，%s對上%s。" % [sit, play, call]
	return ""


static func _yards(g: float) -> String:
	var n := int(round(g))
	if n > 0:
		return "推進 %d 碼" % n
	if n < 0:
		return "損失 %d 碼" % -n
	return "沒有推進"
