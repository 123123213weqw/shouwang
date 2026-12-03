import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 8 关「更鼓」：规矩关：更鼓每 60 秒一响；两格空格、一格水，点一回灯两样都解决
g = Grid(11)
g.text(6, 0, 'TT')
g.text(4, 1, 'o')
g.text(0, 2, 'Soooo..o oP')
extra = {'moves': 2, 'for': 'default', 'solution': [], 'wind': '南风', 'twists': [{'drum': {'seconds': 60.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_8", "更鼓", 2, g.w, g.spec(), extra, [
    "守夜人·第 8 关「更鼓」：规矩关：更鼓每 60 秒一响；两格空格、一格水，点一回灯两样都解决",
]))
