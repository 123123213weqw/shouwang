import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 1 关「点灯」：教学：收满四盏灯充满，点两盏灯在够得着的空格上，踩上去不占步
g = Grid(9)
g.text(0, 2, 'Soooo..oP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_1", "点灯", 1, g.w, g.spec(), extra, [
    "守夜人·第 1 关「点灯」：教学：收满四盏灯充满，点两盏灯在够得着的空格上，踩上去不占步",
]))
