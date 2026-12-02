import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 15 关「双坎」：六座木桩、两道两格宽的坎：三回灯，哪一回都省不得
g = Grid(14)
g.text(2, 0, 'TTTTTT')
g.text(2, 1, '.o..')
g.text(0, 2, 'Soooooo..o..oP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_15.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_15.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_15", "双坎", 4, g.w, g.spec(), extra, [
    "守夜人·第 15 关「双坎」：六座木桩、两道两格宽的坎：三回灯，哪一回都省不得",
]))
