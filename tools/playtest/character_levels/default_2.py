import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 2 关「补数」：木桩上的灯落不了脚：点两盏补上数
g = Grid(9)
g.text(3, 0, 'TT')
g.text(3, 1, '...')
g.text(0, 2, 'SoooooooP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_2.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_2.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_2", "补数", 1, g.w, g.spec(), extra, [
    "守夜人·第 2 关「补数」：木桩上的灯落不了脚：点两盏补上数",
]))
