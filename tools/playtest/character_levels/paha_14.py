import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 14 关「满竿」：竿满了就甩，憋着走过一盏灯，那一下就白充了
#      0         1   
#      01234567890123
#    0   TT  TT   TT
#    2 Sooooo..oooooP
#   十盏灯、六座木桩：三回竿要九下充能，只多一下。充能满了再踩灯不涨，所以头一排五盏灯里第三或第四盏后就得甩
#   （拖到第五盏就白充两下，往后少一回竿，剩一对木桩收不走）。往后一样：一满就甩。
g = Grid(14)
g.text(2, 0, "TT  TT   TT")
g.text(0, 2, "Sooooo..oooooP")
extra = {'moves': 2, 'wind': '西风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_14.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_14.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_14", "满竿", 4, g.w, g.spec(), extra, [
    "钓叟·第 14 关「满竿」：竿满了就甩，憋着走过一盏灯，那一下就白充了。",
    "  ",
]))
