import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 6 关「隔水」：两道水：头一道靠点出来的灯凑连击跳过去，第二道前头两格空格
g = Grid(16)
g.text(1, 1, '.....  .....')
g.text(0, 2, 'Soooo oooo..o oP')
extra = {'moves': 2, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_6.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_6.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_6", "隔水", 2, g.w, g.spec(), extra, [
    "守夜人·第 6 关「隔水」：两道水：头一道靠点出来的灯凑连击跳过去，第二道前头两格空格",
]))
