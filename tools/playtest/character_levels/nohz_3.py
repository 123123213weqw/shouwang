import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 3 关「斜灯」：灯在斜角上，踩完空地连击是 0、斜跳要 2——撒网让它挪到身边
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12
#     y=1:                   o           o
#     y=2:    S  o  o  o  o  .  .  o  o  .  .  o  P
#   灯道 4 盏（第 3 盏网就满了）。踩一格空地到 (5,2)，连击清零：斜角 (6,1) 上那盏灯跳不到（斜跳要连击 2）。
#     站在 (5,2) 撒网：灯横着挪不到 (5,1)（没有格子），竖着挪到 (6,2)——紧挨着，跳过去收（连击 1）。
#   不撒网就得踩到 (6,2)（扣一步）再跳上去收，收完连击 1，斜跳不回 (7,2)，还得踩回 (6,2)：一来一回两步。
#   再两盏 (7,2)(8,2)，网又满了；第二处一样的斜灯 (10,1)：踩 (9,2)，撒网，收 (10,2)，一盏，进水车。
#   坑（手痒）：站在 (4,2)（连击 4）就撒：斜灯离你两格多，横竖都挪不动，网白撒了——第二处就没网了，只能用腿走（步数还够，就是费步）。
#   步数给 4：两处都用腿走要 6 步，走不到。
g = Grid(13)
g.text(6, 1, "o")                 # 斜灯一
g.text(10, 1, "o")                # 斜灯二
g.text(0, 2, "Soooo..oo..o")      # 0..11
g.put(12, 2, "P")
extra = {"moves": 4, "wind": "北风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_3", "斜灯", 1, g.w, g.spec(), extra, [
    "渔娘·第 3 关「斜灯」：斜角上的灯连击不够跳不到，撒网让它挪到身边。",
    "  踩完空地连击是 0 的时侯，网正好派上用场",
]))
