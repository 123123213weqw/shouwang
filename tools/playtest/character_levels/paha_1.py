import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 1 关「甩竿」：教学：收满 3 盏灯，甩竿把两座木桩上的灯一回收走
#   图：
#          x: 0  1  2  3  4  5
#     y=0:                T  T                  两座木桩上的灯，落不了脚
#     y=2:    S  o  o  o  .  P                 灯道 3 盏；到头一格空地，水车
#   木桩上的灯人够不着，只有甩竿收得走：收满 3 盏，按技能进"选目标"，点一盏、再点一盏，两座木桩上的灯一回收走。
#     甩完踩着空地进水车。
g = Grid(7)
g.put(4, 0, "T")
g.put(5, 0, "T")
g.text(0, 2, "Sooo.P")
extra = {"moves": 2, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_1", "甩竿", 1, g.w, g.spec(), extra, [
    "钓叟·第 1 关「甩竿」：两座木桩上的灯，一竿两盏。",
    "  ",
]))
