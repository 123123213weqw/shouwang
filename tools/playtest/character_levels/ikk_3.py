import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 小鼓手·第 3 关「点子」：带着 3 点过去，再收 4 盏正好 7，跳两格。先踩进空地就晚了
#   图（一路横着走）：
#          x: 0  1  2  3  4  5  6  7  8  9  10 11 12 13 14
#     y=2:    S  o  o  o  o  o  .  o  o  o  o     o  o  P
#   锁 B（两格锁）：灯道 5 盏（鼓响）→ 一格空地 (6,2) → 4 盏灯 → 从 (10,2) 横着跳两格到 (12,2)。
#     小鼓手跳两格要连击 7。踩进空地连击归零，收 4 盏才 4 点；莲蓬放在空地上，跳上去连击 3，收 4 盏正好 7。
#     (11,2) 不画：画了就能先踩一下空再跳一格过去，锁就漏了。
#   风（困难、非常困难才有）取南风，竖着吹：这一关全是横着跳，风一点忙帮不上，四档一个样。
#     不能取西风——那是整条路的顺风，连击 5 就能直接跳过空地（第一版就这么漏的）。
#   时机：鼓在收第 5 盏时响，下一格就是空地——只有一种（第一章教学关）。踩进空地再想放：对岸 4 盏收完连击 4，
#     把莲蓬放回走过的格子、跳上去也只回到 3，离 7 差 4 盏——只能重来。这就是"点子"：先放，再过
g = Grid(15)
g.text(0, 2, "Sooooo.")            # 0..5 灯道，6 空地
g.text(7, 2, "oooo")               # 7..10 对岸 4 盏
g.text(12, 2, "oo")                # 两格跳落在 (12,2)
g.put(14, 2, "P")
extra = {"moves": 2, "wind": "南风", "for": "ikk", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/ikk_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/ikk_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("ikk_3", "点子", 1, g.w, g.spec(), extra, [
    "小鼓手·第 3 关「点子」：莲蓬带过去的 3 点，是数着用的。",
    "  灯道尽头一格空地，过去 4 盏灯，再跳两格。跳两格要连击 7：踩空地过去，4 盏才攒到 4；",
    "  莲蓬放在空地上跳过去，3 点带过去，4 盏正好 7。鼓一响（收满 5 盏）就该放——先踩过去，回不了头",
]))
