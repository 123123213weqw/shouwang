class_name TwistShadow extends LevelTwist
## 规矩"追影"：主角身后跟着自己的影子。主角每跳一下，影子就多一个脚印；开局等一会儿，然后踩着这些脚印、
## 每隔 pace 秒追一格。主角停得太久、走得比它慢，它就追上了（它走到主角站着的那一格，或者主角跳回它那一格）。
## 它只走主角走过的格子：永远在主角身后，不会挡住主角还没去过的灯，所以收灯的先后是随意的，要紧的是别磨蹭。
## 和更鼓不一样的地方：影子在棋盘上看得见，离你几步一眼就知道；它也不会先到水车

## 影子几秒走一格（"中等"档的数）。主角平均每一步想得比这久，它就追上来了
@export var pace := 3.5

## 开局等几秒才出发：给人在棋盘前看一眼的功夫
@export var delay := 6.0

func _init() -> void:
	id = "shadow"

func line() -> String:
	return "追影：影子踩着你的脚印追过来，%.1f 秒一格" % pace

func hint() -> String:
	return "追影：有个影子踩着你的脚印追过来（每一步都别想太久），被它追上这一关就守不住了。"

## 这一档影子几秒走一格。再快也留半秒
func pace_for(r: Ruleset) -> float:
	return maxf(pace * (r.twist_chase_mul if r != null else 1.0), 0.5)

## 设进一局模拟里。脚印不用给：模拟里主角每落一回地自己记
func apply_sim(sim: BoardSim, r: Ruleset, think_sec: float, _route: Array, _portal: Vector2i) -> void:
	sim.shadow_pace = pace_for(r)
	sim.shadow_delay = delay
	sim.shadow_path = []
	sim.think = think_sec
