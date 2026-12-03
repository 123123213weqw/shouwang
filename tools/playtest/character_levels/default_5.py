import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 5 关「两处」：两道两格宽的坎，要点两回：头一回点出来的灯收回来，正好又充满
g = Grid(11)
g.text(4, 1, '..')
g.text(0, 2, 'Soooo..o.oP')
extra = {'moves': 2, 'for': 'default', 'solution': [], 'wind': '西风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_5.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_5.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_5", "两处", 2, g.w, g.spec(), extra, [
    "守夜人·第 5 关「两处」：两道两格宽的坎，要点两回：头一回点出来的灯收回来，正好又充满",
]))
