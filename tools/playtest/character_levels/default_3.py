import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 3 关「借光」：两格空格后头隔着一格水：点出来的灯照常加连击
g = Grid(11)
g.text(0, 2, 'Soooo..o oP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_3", "借光", 1, g.w, g.spec(), extra, [
    "守夜人·第 3 关「借光」：两格空格后头隔着一格水：点出来的灯照常加连击",
]))
