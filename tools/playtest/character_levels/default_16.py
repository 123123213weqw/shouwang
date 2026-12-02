import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 16 关「灯楼」：终章：一座两格见方的灯楼、六座木桩、三回灯，一满就得点
g = Grid(10)
g.text(1, 0, 'TTTTTT')
g.text(2, 1, '.o')
g.text(2, 2, '..')
g.text(0, 3, 'SooooooooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_16.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_16.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_16", "灯楼", 4, g.w, g.spec(), extra, [
    "守夜人·第 16 关「灯楼」：终章：一座两格见方的灯楼、六座木桩、三回灯，一满就得点",
]))
