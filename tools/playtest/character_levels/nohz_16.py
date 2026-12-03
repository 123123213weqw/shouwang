import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 16 关「归帆」：终章。一条长堤（四片灯荒、一座木桩），过了水又是两段灯荒、两座木桩
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 …
#     y=0:                                                         T                                    T                     木桩
#     y=1:                                                         .  .  o  o                           T                     落点、对岸两盏
#     y=2:    S  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  .  .  .  o  o                                o  .  .  o  o     长堤
#     y=3:                                                                 A  .  .  .  .  o  o                A' . . . . . o o     A' 往下两格跳下来
#   规矩同「长堤」：长堤上撒在最后一片灯荒上（或者攥到道口）；过了水，灯荒上网是满的，撒了白撒，攥到木桩跟前再撒。
#   风西风：一路往右，不吃亏。
g = Grid(57)
g.text(0, 2, "Sooo")                    # 0..3
for x in (7, 11, 15):                   # 三片灯荒、荒前各一盏
    g.text(x - 3, 2, "...o")
g.text(16, 2, "...oo")                  # 最后一片灯荒、灯道两盏 (19,2)(20,2)
g.put(21, 0, "T")                       # 木桩：长堤尽头那盏的斜上方
g.text(21, 1, "..oo")                   # 落点、对岸两盏
for k in (1, 2):                        # 后两段（同「攥紧」）：A 在 (23,3)、(33,3)
    c = 13 + 10 * k
    g.put(c + 6, 1, "T")
    g.put(c + 6, 2, "o")
    g.text(c + 7, 2, "." * (1 + k))
    g.put(c + 8 + k, 2, "o")
    g.put(c + 9 + k, 2, "o")
    g.text(c, 3, "o" + "." * (3 + k) + "oo")
g.text(43, 3, "oP")
extra = {"moves": 18, "wind": "西风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_16.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_16.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_16", "归帆", 4, g.w, g.spec(), extra, [
    "渔娘·第 16 关「归帆」：最长的一条长堤，过了水还有两段。",
    "  网撒在三处，一处都别撒早",
]))
