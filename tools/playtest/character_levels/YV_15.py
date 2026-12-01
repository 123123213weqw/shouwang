import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 15 关「并担」：场上有一枚莲蓬，担里是一把纸伞。两副担子并着挑：莲蓬管前半段的两格跳，纸伞留到最后过水面
#   图：
#     y=2:   S o o  . .  o  L  o     o  o  o  o  . . .  o  . . .  o  . . .  o  o         o  P
#          x: 0  1  2  3  4  5  6  7     8  9 10 11 12 13 …15 16 17 …19 20 21 …23 24 25    26 …28 29 30
#          （x=8、26..28 是水；L 是场上的莲蓬）
#     y=3:                                               .
#          x:                                          25
#   前半段：两盏灯、两格灯荒（连击清零）、一盏、场上的莲蓬 L (6,2)：拿了连击 1 + 3 = 4，再一盏 5，两格跳过水面到 (9,2)。
#     没有这枚莲蓬，连击 2 跳不过去。
#   后半段：四盏（担子在第 5 盏就满了）→ 三片三格宽的灯荒 (13..15)(17..19)(21..23)，中间各一盏 → 两盏 (24,25)，岸边，连击 2。
#   三格宽的水面 (26..28,2)，对岸 (29,2)：连击 2 怎么攒都过不去。开担把纸伞放在岸边 (25,3)：跳下去拿，下一跳 +3 格，飞到对岸。进水车。
#   坑：三片灯荒上纸伞都不能开——拿了只管下一跳，踩进灯荒第二格就白拿了。灯荒一以后到岸边只有 4 盏灯，充不回来。
#   时机：只有站在 (25,2) 那一种是必需的。
#   风北风：往下跳到岸边是顺风。
g = Grid(31)
g.text(0, 2, "Soo..oLo")            # 0..7
g.text(9, 2, "oooo")               # 9..12
g.text(13, 2, "...")               # 13..15：灯荒一
g.text(16, 2, "o")                 # 16
g.text(17, 2, "...")               # 17..19：灯荒二
g.text(20, 2, "o")                 # 20
g.text(21, 2, "...")               # 21..23：灯荒三
g.text(24, 2, "oo")                # 24,25：岸边两盏
g.text(29, 2, "o")                 # 29：对岸
g.put(30, 2, "P")
g.put(25, 3, ".")                  # 开担的格子（岸边）
extra = {"moves": 12, "wind": "北风", "for": "YV", "pedlar_item": "U", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_15.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_15.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_15", "并担", 4, g.w, g.spec(), extra, [
    "货郎·第 15 关「并担」：场上一枚莲蓬，担里一把纸伞，两副担子并着挑。",
    "  莲蓬管前头的两格跳；纸伞压着，翻过三片灯荒，放在岸边飞过水面",
]))
