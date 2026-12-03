import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 14 关「顺流」：第四章。「顺水」那一种的长堤（四片灯荒），过了水又是两段灯荒、两座木桩
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 …
#     y=0:                                                         T                                木桩（长堤尽头那盏的正上方）
#     y=1:                                                         .  .  o  o                       落点、对岸两盏挪过来的格子、对岸两盏
#     y=2:    S  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  .  .  .  o  o                       长堤：灯道 3 盏、四片灯荒、灯道两盏
#     y=3:                                                                 A  .  .  .  .  o  o  …        A 往下两格跳下来；后两段同「攥紧」
#   长堤上：撒在最后一片灯荒上，前头的灯朝你挪一格，省两步；攥到灯道末尾再撒也行。撒了两回，后头的灯荒还长着，网就充不回来了。
#   过了水：「攥紧」的规矩——灯荒上网是满的，撒了白撒；攥到木桩跟前再撒。
#   风西风：一路往右，不吃亏。
g = Grid(45)
g.text(0, 2, "Sooo")                    # 0..3
for x in (7, 11, 15):                   # 三片灯荒、荒前各一盏
    g.text(x - 3, 2, "...o")
g.text(16, 2, "...oo")                  # 最后一片灯荒、灯道两盏 (19,2)(20,2)
g.put(20, 0, "T")                       # 木桩：灯道末尾那盏的正上方
g.text(20, 1, "..oo")                   # 落点、对岸两盏挪过来的格子、对岸两盏
for k in (1, 2):                        # 后两段（同「攥紧」）：A 在 (22,3)、(32,3)
    c = 12 + 10 * k
    g.put(c + 6, 1, "T")
    g.put(c + 6, 2, "o")
    g.text(c + 7, 2, "." * (1 + k))
    g.put(c + 8 + k, 2, "o")
    g.put(c + 9 + k, 2, "o")
    g.text(c, 3, "o" + "." * (3 + k) + "oo")
g.text(42, 3, "oP")
extra = {"moves": 17, "wind": "西风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_14.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_14.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_14", "顺流", 4, g.w, g.spec(), extra, [
    "渔娘·第 14 关「顺流」：长堤四片灯荒，过了水还有两段。",
    "  网撒在三处，一处都别撒早",
]))
