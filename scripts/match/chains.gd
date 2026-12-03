extends RefCounted
## 檔數、10 碼鏈與達陣／安全得分判斷。
## 球場絕對座標：0–10 與 110–120 是達陣區，10 與 110 是端線，60 是中場。
## dir > 0 表示往右（x 增加）進攻。

var dir: int = 1
var los: float = 35.0
var down: int = 1
var marker: float = 45.0


func reset_drive(new_los: float, new_dir: int) -> void:
	dir = new_dir
	los = clampf(new_los, 10.0, 110.0)
	down = 1
	_reset_marker()


func _reset_marker() -> void:
	var goal := attack_goal()
	var raw := los + 10.0 * float(dir)
	if dir > 0:
		marker = minf(raw, goal)
	else:
		marker = maxf(raw, goal)


func attack_goal() -> float:
	return 110.0 if dir > 0 else 10.0


func yards_to_go() -> float:
	return absf(marker - los)


func is_goal_to_go() -> bool:
	return absf(marker - attack_goal()) < 0.2


func dist_to_goal(from_x: float = -999.0) -> float:
	var x := los if from_x < -100.0 else from_x
	return absf(attack_goal() - x)


func is_touchdown(x: float) -> bool:
	return crossed_goal(x, dir)


func is_safety_spot(x: float) -> bool:
	return in_own_endzone(x, dir)


static func crossed_goal(x: float, attack_dir: int) -> bool:
	if attack_dir > 0:
		return x >= 110.0
	return x <= 10.0


static func in_own_endzone(x: float, attack_dir: int) -> bool:
	if attack_dir > 0:
		return x < 10.0
	return x > 110.0


static func own_yard(attack_dir: int, yards_from_own_goal: float) -> float:
	# 本方 25 碼：往右進攻是 x=35，往左進攻是 x=85。
	if attack_dir > 0:
		return 10.0 + yards_from_own_goal
	return 110.0 - yards_from_own_goal


func apply_spot(spot: float) -> Dictionary:
	var clamped := clampf(spot, 10.0, 110.0)
	var gain := (clamped - los) * float(dir)
	var need := yards_to_go()
	var made := gain >= need - 0.05
	los = clamped
	if made:
		down = 1
		_reset_marker()
		return {"type": "first", "gain": gain}
	down += 1
	if down > 4:
		return {"type": "turnover", "gain": gain}
	return {"type": "down", "gain": gain}


func apply_incomplete() -> Dictionary:
	down += 1
	if down > 4:
		return {"type": "turnover", "gain": 0.0}
	return {"type": "down", "gain": 0.0}


func flip_possession(at_x: float) -> void:
	reset_drive(clampf(at_x, 10.0, 110.0), -dir)
