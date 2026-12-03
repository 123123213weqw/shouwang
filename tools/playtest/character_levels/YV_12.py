import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 12 关「夜路」：规矩关——追影。担子里是纸伞，回去的路上三片灯荒，纸伞得留到岸边
#   图：
#     y=2:   S o o o o o  . . .  o  . . .  o  . . .  o  o           o  o  o  o  o  o  P
#          x: 0  1 … 5  6 … 8  9 10 …12 13 14 …16 17 18 19 20 21 22 23 … … … … 27 28
#     y=3:                                    .
#          x:                                18
#   灯道 5 盏（担子满）→ 灯荒一 (6..8) → 一盏 → 灯荒二 (10..12) → 一盏 → 灯荒三 (14..16) → 两盏 (17,18)，岸边。
#   三格宽的水面 (19..21,2)，对岸 (22,2)：连击 2 跳 1.5 格，怎么攒都过不去（要 10 才 3.1 格，后面没灯了）。
#     开担把纸伞放在岸边的空格 (18,3)：跳下去拿（不扣步），下一跳 +3 格，飞到对岸。再五盏，进水车。
#   坑：三片灯荒上纸伞不能开——拿了只管下一跳，踩进灯荒第二格就白拿了。灯荒一以后到岸边只有 4 盏灯，充不回来。
#   追影：出发 12 秒后影子动身，每 5 秒追上一个脚印。每步想 3 秒走得开；想 6 秒就被追上。
#     （开担那一下也算一步工夫）
#   风北风：往下跳到岸边是顺风。
g = Grid(29)
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, "...")               # 6..8：灯荒一
g.text(9, 2, "o")                 # 9
g.text(10, 2, "...")              # 10..12：灯荒二
g.text(13, 2, "o")                # 13
g.text(14, 2, "...")              # 14..16：灯荒三
g.text(17, 2, "oo")               # 17,18：岸边两盏
g.text(22, 2, "oooooo")           # 22..27
g.put(28, 2, "P")
g.put(18, 3, ".")                 # 开担的格子（岸边）
extra = {"moves": 10, "wind": "北风", "for": "YV", "pedlar_item": "U", "solution": [],
         "twists": [{"shadow": {"pace": 5.0, "delay": 12.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_12", "夜路", 3, g.w, g.spec(), extra, [
    "货郎·第 12 关「夜路」：影子追着，回去的路上三片灯荒。担子里是纸伞。",
    "  纸伞压到最后，放在岸边，拿了马上飞过水面。一步都别多想",
]))
