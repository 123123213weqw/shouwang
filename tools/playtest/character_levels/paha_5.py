import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 5 关「两尾」：两对木桩：一回两盏，中间靠三盏灯再充满
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11
#     y=0:    T  T                 T  T
#     y=2:    S  o  o  o  o  .  .  o  o  o  P
#   头一对在灯道 4 盏的头顶上，收满 3 盏竿就满了：两座一起收。往后还有第二对——中间只有三盏灯，正好再充满一回；
#     一回只能收两盏，四座木桩得两回，哪一回都不能拿够得着的灯凑数。
g = Grid(12)
g.text(1, 0, "TT")
g.text(9, 0, "TT")
g.text(0, 2, "Soooo..oooP")
extra = {"moves": 3, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_5.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_5.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_5", "两尾", 2, g.w, g.spec(), extra, [
    "钓叟·第 5 关「两尾」：一回两盏，两回四座。",
    "  ",
]))
