import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 11 关「两回」：四座木桩要点两回：点在哪一格都得收得回来
g = Grid(9)
g.text(3, 0, 'TTTT')
g.text(5, 1, '...')
g.text(0, 2, 'SoooooooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_11.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_11.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_11", "两回", 3, g.w, g.spec(), extra, [
    "守夜人·第 11 关「两回」：四座木桩要点两回：点在哪一格都得收得回来",
]))
