import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 13 关「三回」：六座木桩要点三回：十二格充能，一盏灯都白充不得
g = Grid(11)
g.text(0, 0, 'TTTTTT')
g.text(3, 1, '..')
g.text(0, 2, 'SoooooooooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_13.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_13.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_13", "三回", 4, g.w, g.spec(), extra, [
    "守夜人·第 13 关「三回」：六座木桩要点三回：十二格充能，一盏灯都白充不得",
]))
