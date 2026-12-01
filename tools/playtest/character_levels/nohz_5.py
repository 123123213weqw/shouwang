import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 5 关「别挡道」：木桩上的灯只有一条下来的道，道口那盏灯不先收走，它挪不下来；后头还有第二座
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10
#     y=0:                T        T
#     y=1:                o        .
#     y=2:    S  o  o  o  o        o  o  o  o  P
#   灯道 4 盏（第 3 盏网就满了）。木桩 (5,0) 上的灯要落到 (5,1)，可 (5,1) 上还有一盏灯：挪不过去（上面有东西）。
#     先斜跳 (4,2) → (5,1) 把道口那盏收了，再撒网：木桩上的灯竖着挪进网里（你就站在 (5,1)）。斜跳 (6,2)，一路三盏，网又满。
#   第二座木桩 (8,0)：走到它底下 (8,2) 撒，灯落到你头顶 (8,1)；或者走到 (9,2) 撒，灯落到 (8,1)（斜上方），跳上去收，进水车。
#   坑（手痒）：网一满（站在 (3,2)）就撒：木桩上的灯挪不下来，网白撒了。剩下两盏灯（(4,2)、(5,1)）充不满，木桩那盏就永远收不着。
#   风南风：往上斜跳是顺风。
g = Grid(11)
g.put(5, 0, "T")                   # 木桩一
g.put(5, 1, "o")                   # 道口那盏灯
g.put(8, 0, "T")                   # 木桩二
g.put(8, 1, ".")                   # 木桩二上的灯落下来的格子
g.text(0, 2, "Soooo")              # 0..4
g.text(6, 2, "oooo")               # 6..9
g.put(10, 2, "P")
extra = {"moves": 3, "wind": "南风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_5.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_5.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_5", "别挡道", 2, g.w, g.spec(), extra, [
    "渔娘·第 5 关「别挡道」：木桩上的灯只有一条下来的道，道口那盏灯不先收走，它挪不下来。",
    "  网满了先别撒：把道口那盏收了再说",
]))
