import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 1 关「进货」（教学）：收满 5 盏灯，把担子里的东西放在缺口上，走过去
#   图（都在第 2 行）：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14
#     y=2:    S  o  o  .  .  o  o  o  .  o  o     o  o  P
#   技能「开担」：收满 5 盏灯充满，担子里的一件东西落在你挑的、够得着的空格上。这一关担子里是斗笠。
#   头上两盏灯、两格灯荒（踩过去连击归零、扣 2 步）、三盏灯：到 (7,2) 连击 3、担子满了。
#   一格缺口 (8,2)，对岸 (9,2) 在两格外：连击 3 跳不到（要 5）。
#     开担把斗笠放在缺口上：跳上去拿了——上面有东西，不算踩空，连击 3 一点不掉，步数不扣。再收两盏到连击 5，跳两格到 (12,2)。
#     不开担：踩进缺口连击归零，收两盏才 2，两格跳不过去。
#   落在缺口上的是什么道具都行——先把"东西放在缺口上就是落脚点"学会。道具自己的本事，后面几关一样一样来。
#   时机：担子在第 5 盏灯（(7,2)）才满，下一格就是缺口——只有一种（第一章教学关）。
g = Grid(15)
g.text(0, 2, "Soo..ooo.oo")         # 0..10
g.text(12, 2, "oo")                 # 12,13：两格跳落在 12
g.put(14, 2, "P")
extra = {"moves": 5, "wind": "南风", "for": "YV", "pedlar_item": "H", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_1", "进货", 1, g.w, g.spec(), extra, [
    "货郎·挑担：担子里的一件东西落在你挑的格子上，跳上去拿了才管用。每关的锁都要开担才解得开",
    "YV_1 进货（教学）：收满 5 盏灯担子就满了。前面的缺口跳不过去——把担子里的斗笠放在缺口上，踩着它过去",
]))
