import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 12 关「双楼」：规矩关：追影。两座两格见方的灯楼，四座木桩要点两回；每挑一下都占一步的工夫
g = Grid(8)
g.text(4, 0, 'TTTT')
g.text(3, 1, '..o..')
g.text(3, 2, '.. ..')
g.text(0, 3, 'SooooooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '西风', 'twists': [{'shadow': {'pace': 4.5, 'delay': 18.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_12", "双楼", 3, g.w, g.spec(), extra, [
    "守夜人·第 12 关「双楼」：规矩关：追影。两座两格见方的灯楼，四座木桩要点两回；每挑一下都占一步的工夫",
]))
