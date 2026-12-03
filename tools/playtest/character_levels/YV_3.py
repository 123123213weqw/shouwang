import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 3 关「换担」：担子里是食盒，加了三步。五格宽的灯荒，步数只给 3
#   图（都在第 2 行）：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14
#     y=2:    S  o  o  o  o  o  .  .  .  .  .  o  o  o  P
#   灯道 5 盏（担子满）→ 五格灯荒 (6..10,2) → 三盏 → 水车。步数给 3（困难、非常困难 2）。
#     全靠踩：五格扣 5 步，不够。
#     开担把食盒放在第二格 (7,2)（离 (5,2) 两格，连击 5 够得着）：踩第一格（扣 1），跳上食盒（不扣步，加 3 步），
#       再踩三格（扣 3）——一来一回，只净扣 1 步。放在第一格 (6,2) 也行。
#   食盒落下的那一格上面有东西，踩上去不算空：开担既能当落脚点，道具自己的本事也在这格上兑现。
g = Grid(15)
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, ".....")              # 6..10：五格灯荒
g.text(11, 2, "ooo")               # 11..13
g.put(14, 2, "P")
extra = {"moves": 3, "wind": "南风", "for": "YV", "pedlar_item": "B", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_3", "换担", 1, g.w, g.spec(), extra, [
    "货郎·第 3 关「换担」：这一关担子里是食盒，拿了加三步。",
    "  五格宽的灯荒，步数只给三步，全靠踩走不过去。把食盒放在灯荒里，跳上去拿",
]))
