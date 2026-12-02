import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 守夜人·第 9 关「满充」：充能封顶四格：一满就点，憋着走过一盏灯那一下就白充了，往后少一回
g = Grid(12)
g.text(4, 0, 'TTTT')
g.text(3, 1, '....o')
g.text(0, 2, 'Soooooo...oP')
extra = {'moves': 1, 'for': 'default', 'solution': [], 'wind': '南风'}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/default_9.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/default_9.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("default_9", "满充", 3, g.w, g.spec(), extra, [
    "守夜人·第 9 关「满充」：充能封顶四格：一满就点，憋着走过一盏灯那一下就白充了，往后少一回",
]))
