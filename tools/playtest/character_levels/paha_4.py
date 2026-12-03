import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 4 关「两处」：竿满了先别急：木桩上那盏什么时候收都行，眼前够得着的灯先拿
#   图：
#          x: 0  1  2  3  4  5  6
#     y=0:       T                           木桩
#     y=1:          o                        灯道旁边的一盏
#     y=2:    S  o  o  o  .  o  P
#   灯道 3 盏竿就满了。木桩上那盏跑不了：收了第 3 盏就甩、收了旁边那盏再甩、收了 4 盏再甩都行（三种时机）。
g = Grid(8)
g.put(2, 0, "T")
g.put(3, 1, "o")
g.text(0, 2, "Sooo.oP")
extra = {"moves": 1, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_4.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_4.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_4", "两处", 1, g.w, g.spec(), extra, [
    "钓叟·第 4 关「两处」：什么时候甩都行。",
    "  ",
]))
