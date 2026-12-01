import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 8 关「夜网」：规矩关——更鼓。限时里过两道水，每道水都得先撒一网
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10
#     y=0:                T        T
#     y=1:                .        .
#     y=2:    S  o  o  o     o  o     o  o  P
#   灯道 3 盏，到 (3,2) 网满了。前头 (4,2) 是水，跳不过去（对岸两格远，要连击 5）；木桩 (4,0) 上的灯落不了脚。
#     站在 (3,2) 撒：灯落到 (4,1)——斜着跳上去收（连击 4），再斜跳回对岸 (5,2)（连击 5）。两盏，网又满。
#   第二道水 (7,2)：站在 (6,2) 撒，木桩 (7,0) 上的灯落到 (7,1)，斜跳上去、斜跳回 (8,2)，两盏，进水车。
#   撒网要停下来想，鼓照走：别磨蹭。
#   更鼓 70 秒（困难、非常困难两档按 0.85、0.7 缩；解法 13 步，按每步想 3 秒走要 39 秒）。
#   风南风：往上斜跳是顺风。
g = Grid(11)
g.put(4, 0, "T")                   # 木桩一
g.put(4, 1, ".")                   # 灯落下来的格子
g.put(7, 0, "T")                   # 木桩二
g.put(7, 1, ".")                   # 同上
g.text(0, 2, "Sooo")               # 0..3
g.text(5, 2, "oo")                 # 5,6
g.text(8, 2, "oo")                 # 8,9
g.put(10, 2, "P")
extra = {"moves": 2, "wind": "南风", "for": "nohz", "drum": 70, "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_8", "夜网", 2, g.w, g.spec(), extra, [
    "渔娘·第 8 关「夜网」：更鼓响了，网要撒得干脆。",
    "  两道水，各撒一网",
]))
