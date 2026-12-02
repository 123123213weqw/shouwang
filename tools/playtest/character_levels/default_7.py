import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 7 关「回充」：两道两格宽的坎、两座木桩：点出来的灯既是垫脚石，也补上木桩那两盏的数
g = Grid(13)
g.text(2, 0, 'TT')
g.text(0, 2, 'Soooo..oo..oP')
extra = {'moves': 2, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_7.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_7.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_7", "回充", 2, g.w, g.spec(), extra, [
    "守夜人·第 7 关「回充」：两道两格宽的坎、两座木桩：点出来的灯既是垫脚石，也补上木桩那两盏的数",
]))
