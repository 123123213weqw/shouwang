import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 3 关「一盏」：只有一盏够不着的：第二下不挑也行，挑一盏就走开
#   图：
#          x: 0  1  2  3  4  5  6
#     y=0:       T                           木桩
#     y=2:    S  o  o  o  .  o  P            灯道 3 盏、一格空地、一盏、水车
#   竿满了，眼前只有木桩上一盏够不着的。点它。第二下眼前没有够不着的灯了：直接走开（跳到旁边那格），选目标收了，这一回就算用过了。
#     也可以第二下顺手把前头那盏也收了，省得一跳——都在第 3 盏、第 4 盏灯满了以后放，怎么都行。
g = Grid(8)
g.put(2, 0, "T")
g.text(0, 2, "Sooo.oP")
extra = {"moves": 2, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_3", "一盏", 1, g.w, g.spec(), extra, [
    "钓叟·第 3 关「一盏」：挑一盏就走，也算用过了。",
    "  ",
]))
