import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 4 关「一网两盏」：木桩上的灯和它底下的灯，站对一格，一网收两盏
#   图：
#          x: 0  1  2  3  4  5  6
#     y=0:                   T
#     y=1:                   .  P
#     y=2:    S  o  o  o  .  o  o
#   灯道 3 盏，到 (3,2) 网满了。木桩 (5,0) 上的灯落不了脚，底下 (5,1) 是一格空地。
#     站在 (3,2) 撒网：木桩上的灯竖着挪到 (5,1)（横着挪不到 (4,0)，没有格子）；(5,2) 挪到 (4,2)，(6,2) 跟着挪到 (5,2)。
#     跳 (4,2)、(5,2)，连击 2，斜跳到 (5,1) 收木桩那盏，进水车（就在旁边）。
#   也可以先踩一格空地到 (4,2) 再撒：(5,2) 紧挨着，直接挪进网里；木桩上的灯落到 (5,1)——斜跳要连击 2，得先收了 (5,2)（(6,2) 跟着挪过来的那盏）才够。
g = Grid(7)
g.put(5, 0, "T")                   # 木桩上的灯
g.text(5, 1, ".P")                 # 5：灯落下来的格子；6：水车
g.text(0, 2, "Sooo.oo")            # 0..6
extra = {"moves": 3, "wind": "北风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_4.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_4.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_4", "一网两盏", 1, g.w, g.spec(), extra, [
    "渔娘·第 4 关「一网两盏」：木桩上的灯和它底下的灯，站对一格，一网收两盏。",
    "  灯挪下来那格是个斜角，连击不够就先收旁边那盏",
]))
