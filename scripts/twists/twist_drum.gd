class_name TwistDrum extends LevelTwist
## 规矩"更鼓"：这一关有时间限制。右上角挂着一面更鼓，鼓停以前要走进水车。想得久，鼓不等人。
## 游戏里时间只在人能玩的时侯才走（暂停菜单、提示条开着都不算，和夜巡的蜡烛一样）

## 这一关有多长时间（秒）。写的是"中等"档的数，别的档按 Ruleset.twist_time_mul 放长、缩短
@export var seconds := 45.0

func _init() -> void:
	id = "drum"

func line() -> String:
	return "更鼓：%d 秒内要进水车" % roundi(seconds)

func hint() -> String:
	return "更鼓：这一关有时间限制（看右上角的鼓），鼓停之前要走进水车。"

## 这一档给多长时间。再紧也留 5 秒
func seconds_for(r: Ruleset) -> float:
	return maxf(seconds * (r.twist_time_mul if r != null else 1.0), 5.0)

func apply_sim(sim: BoardSim, r: Ruleset, think_sec: float, route: Array, portal: Vector2i) -> void:
	sim.drum = seconds_for(r)
	sim.drum_left = sim.drum
	sim.think = think_sec
