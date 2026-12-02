import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 15 关「连甩」：两排长灯道，一满就甩，还得避开洲上的灯
#      0         1   
#      01234567890123
#    0  TT oo TT  TT
#    2 Sooooo..oooooP
#   和「满竿」一张图，灯道头顶多一对小洲：竿满的那两步，人先看见的是洲上的灯（够不着、又近）。
#   一下落在洲上，充能就少了，最后剩一座木桩收不走。步数只给一步：中间两格空格得靠甩竿后的连击跳过去。
g = Grid(14)
g.text(1, 0, "TT oo TT  TT")
g.text(0, 2, "Sooooo..oooooP")
extra = {'moves': 1, 'wind': '西风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_15.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_15.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_15", "连甩", 4, g.w, g.spec(), extra, [
    "钓叟·第 15 关「连甩」：两排长灯道，一满就甩，还得避开洲上的灯。",
    "  ",
]))
