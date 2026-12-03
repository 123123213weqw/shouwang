import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 10 关「斜桥」：四座木桩要点两回，中间还隔着一道水：头一回点在哪几格，决定后面过不过得去
g = Grid(12)
g.text(3, 0, 'TTTT')
g.text(2, 1, '....')
g.text(0, 2, 'Sooooo o.ooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_10.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_10.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_10", "斜桥", 3, g.w, g.spec(), extra, [
    "守夜人·第 10 关「斜桥」：四座木桩要点两回，中间还隔着一道水：头一回点在哪几格，决定后面过不过得去",
]))
