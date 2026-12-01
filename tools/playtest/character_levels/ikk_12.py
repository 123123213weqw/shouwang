import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 小鼓手·第 12 关「夜巡」：规矩关——追影。影子 5 秒追上一个脚印，想得慢就被追上。谜题和第 10 关一个骨架，短一些
#   图：
#     y=2:   S o o o o o  .  o o o o     o  . .  o o o H o o o  .  o     o  . .  o o o o  .  o o
#            x 0 1 2 3 4 5  6  7 8 9 10    12 13 14 15 16 17 18 19 20 21   22 23    25 26 27 28 … 31   32 33 34
#     y=3:                                                                      o o o  . .  o o o o  .  o o o o     o  P
#     y=3 x:                                                                   35 36 37 38 39 40 … 43   44 45 … 48    49 50
#   一（两格锁）：灯道 5 盏 → 空地 (6,2) → 4 盏 → 两格跳 (10,2)→(12,2)。
#   灯荒一 (13,2)(14,2)：放不放随你。斗笠那格 (22,2)：闷着。灯荒二 (26,2)(27,2)：握住。
#   斜跳锁 (32,2)：两盏，逆风斜跳 (34,2)→(35,3)。5 盏重新充能。灯荒三 (38,3)(39,3)：握住。两格锁 (44,3)。
#   追影：出发 12 秒后影子动身，每 5 秒追上一个脚印。每步想 3 秒走得开（影子越落越远）；想 6 秒就被追上。
#     定 5 秒不定 4 秒（守夜人那关是 4.5）：这一关放技能要停一下（选格子），每次影子追近一步，四五回就追上了；
#     试玩者每步想 4 秒，4 秒的影子它永远追不开。
#   时机：灯荒一放（收 10 盏时）或握到斜跳锁放（收 23 盏时）：第二次放 2 种。
g = Grid(52)
g.text(0, 2, "Sooooo.")          # 0..5 灯道，6 空地
g.text(7, 2, "oooo")             # 7..10
g.text(12, 2, "o")               # 两格跳落在 12
g.text(13, 2, "..")              # 灯荒一：放不放随你
g.text(15, 2, "ooo")             # 15..17
g.put(18, 2, "H")                # 斗笠
g.text(19, 2, "ooo")             # 19..21：连击 6
g.put(22, 2, ".")                # 斗笠的活（坑）
g.text(23, 2, "o")               # 23
g.text(25, 2, "o")               # 两格跳落在 25
g.text(26, 2, "..")              # 灯荒二：握住
g.text(28, 2, "oooo")            # 28..31：4 盏
g.put(32, 2, ".")                # 斜跳锁的空地
g.text(33, 2, "oo")              # 33,34
g.text(35, 3, "ooo")             # 35..37：斜跳落在 35；一共 5 盏重新充能
g.text(38, 3, "..")              # 灯荒三：握住
g.text(40, 3, "oooo")            # 40..43：4 盏
g.put(44, 3, ".")                # 两格锁的空地
g.text(45, 3, "oooo")            # 45..48：4 盏正好 7
g.text(50, 3, "o")               # 两格跳落在 50
g.put(51, 3, "P")
extra = {"moves": 6, "wind": "南风", "for": "ikk", "solution": [],
         "twists": [{"shadow": {"pace": 5.0, "delay": 12.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/ikk_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/ikk_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("ikk_12", "夜巡", 3, g.w, g.spec(), extra, [
    "小鼓手·第 12 关「夜巡」：影子追着，一步都别多想。",
    "  谜题不重：斗笠那格闷着，两段灯荒握住。影子每 5 秒追上一个脚印",
]))
