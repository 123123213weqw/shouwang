import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 4 关「开闸」：木桩上的灯少两盏：点两盏、收回来水车就开了，后头的空格不占步
g = Grid(9)
g.text(2, 0, 'TT')
g.text(0, 2, 'Soooo...P')
extra = {'moves': 2, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_4.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_4.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_4", "开闸", 1, g.w, g.spec(), extra, [
    "守夜人·第 4 关「开闸」：木桩上的灯少两盏：点两盏、收回来水车就开了，后头的空格不占步",
]))
