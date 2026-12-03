import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 14 关「两道水」：满充加两道水：头一回点在身边，第二回点成一座斜桥
g = Grid(12)
g.text(3, 0, 'TTTT')
g.text(2, 1, '.....')
g.text(0, 2, 'Soooooo o oP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_14.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_14.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_14", "两道水", 4, g.w, g.spec(), extra, [
    "守夜人·第 14 关「两道水」：满充加两道水：头一回点在身边，第二回点成一座斜桥",
]))
