class_name LevelTwist extends Resource
## 关卡的规矩：每一关可以带几条（LevelResource.twists），玩法因此不一样。难度档不添规矩，只管每条规矩的松紧
##（Ruleset 的 twist_time_mul、twist_chase_mul，乘在关卡写的数上）。
## 这是基类：一条规矩一个文件（scripts/twists/），都要写这几样：
##   id           关卡文件里认它用的名字（"drum"、"shadow"……），别重名
##   line()       一行字的说明
##   hint()       头一回遇到的时侯出的一行提示
##   apply_sim()  把这条规矩按某一档的松紧换算以后设进 BoardSim：离线量过关率的工具靠它，和游戏里是同一个道理、同一套数
## 游戏里怎么执行在 main.gd（_setup_twists、_tick_drum、_tick_shadow）

@export var id := ""

func line() -> String:
	return ""

func hint() -> String:
	return ""

## 设进一局模拟里。route 是摆好的那条路线（东西所在的格子，按走的先后），portal 是水车所在的格子
func apply_sim(sim: BoardSim, r: Ruleset, think_sec: float, route: Array, portal: Vector2i) -> void:
	pass
