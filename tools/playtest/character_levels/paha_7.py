import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 7 关「三回」：三对够不着的灯（木桩、洲上各一对），三回甩竿，每回靠三盏灯再充满
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17
#     y=0:    T  T         o  o            T  T
#     y=2:    S  o  o  o  o  .  .  o  o  o  .  .  o  o  o  P
#   三段灯道，每段末了竿是满的，头顶上或洲上有一对够不着的灯：一回收一对。中间两片灯荒各两格，用腿走。
#     六下正好收六盏，一下都不能拿够得着的灯凑数。
g = Grid(18)
g.text(1, 0, "TT")
g.text(7, 0, "oo")
g.text(13, 0, "TT")
g.text(0, 2, "Soooo..ooo..oooP")
extra = {"moves": 4, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_7.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_7.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_7", "三回", 2, g.w, g.spec(), extra, [
    "钓叟·第 7 关「三回」：三对灯，三回竿。",
    "  ",
]))
