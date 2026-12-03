import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 8 关「凉亭」：规矩关——更鼓。限时里开一回担，谜题轻
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14
#     y=2:    S  o  o  .  .  o  o  o  o  .  o  o     o  P
#     y=3:                             .
#          x:                       8
#   两盏灯、两格灯荒、四盏灯（担子在第 5 盏 (7,2) 就满了，连击才 2；到 (8,2) 连击 3）。
#   一格缺口 (9,2)，对岸 (10,2) 在两格外：连击不够，跳不过去。开担把斗笠放在缺口上（担子里是斗笠），跳上去拿了走过去，连击不掉。
#     两种时机：从 (8,2) 把斗笠直接放在缺口上；或者早一步，站在 (7,2) 把它放在路边的空格 (8,3)，跳下去拿了揣在手里，
#     再收 (8,2) 那盏，踩进缺口时斗笠替你挡掉这一下，连击不掉。
#   两盏 → 连击 5，两格跳过水面到 (13,2)，进水车。
#   更鼓：走完 15 步（放担那一下也算），每步想 3 秒要 45 秒。给 65 秒：非常困难档 ×0.7 是 45.5 秒，刚好够；想 6 秒一步就不够。
g = Grid(15)
g.text(0, 2, "Soo..oooo.")      # 0..9
g.text(10, 2, "oo")             # 10,11
g.text(13, 2, "o")              # 13：两格跳
g.put(14, 2, "P")
g.put(8, 3, ".")                # 路边的空格：早一步开担的落点
extra = {"moves": 4, "wind": "南风", "for": "YV", "pedlar_item": "H", "solution": [],
         "twists": [{"drum": {"seconds": 65.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_8", "凉亭", 2, g.w, g.spec(), extra, [
    "货郎·第 8 关「凉亭」：更鼓响了，亭子里限时。",
    "  谜题不重：过了灯荒，一格缺口跳不过去，把担子里的斗笠放上去走过去。别磨蹭",
]))
