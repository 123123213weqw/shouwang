import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 8 关「夜钓」：规矩关——更鼓。两对木桩，两回甩竿
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11
#     y=0:    T  T                 T  T
#     y=2:    S  o  o  o  o  .  .  o  o  o  P
#   鼓响了，选目标别磨蹭：每挑一盏都占一步的工夫。更鼓 60 秒（解法 13 步，按每步想 3 秒走要 39 秒）。
g = Grid(12)
g.text(1, 0, "TT")
g.text(9, 0, "TT")
g.text(0, 2, "Soooo..oooP")
extra = {"moves": 3, "wind": "西风", "for": "paha", "twists": [{"drum": {"seconds": 60.0}}], "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_8", "夜钓", 2, g.w, g.spec(), extra, [
    "钓叟·第 8 关「夜钓」：鼓响了，竿要甩得干脆。",
    "  ",
]))
