import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 13 关「长堤」：第四章。一条长堤（两片灯荒、一座木桩），过了水又是两段灯荒、两座木桩——网一共撒三回，每一回都攥到木桩跟前
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 …
#     y=0:                                     T                                 T                     木桩（长堤尽头）、后两段的木桩
#     y=1:                                     .  .  o  o                          T                     落点、对岸两盏挪过来的格子、对岸两盏
#     y=2:    S  o  o  o  .  .  .  o  .  .  .  o  o                             o  .  .  o  o              长堤：灯道 3 盏、两片灯荒、灯道两盏
#     y=3:                                           A  .  .  .  .  o  o              A' . . . . . o o      A' 往下两格跳下来；后两段同「攥紧」
#   长堤上：「顺水」的规矩——撒在最后一片灯荒上，前头的灯朝你挪一格，省两步；撒在道口那盏 (12,2) 上也行（木桩上的灯落到斜上方）。
#     对岸两盏收完（连击 5）往下两格跳，落到后头那一段的灯荒前。
#   后两段：「攥紧」的规矩——灯荒上网是满的，撒了白撒；踩过灯荒，收两盏，斜上就是木桩正下方那一盏，站上去撒。
#     撒过几网，后头的灯道和对岸两盏就朝你挪了几格（画的时候各往右多摆了几格）。
#   风西风：一路往右，不吃亏。
g = Grid(37)
g.text(0, 2, "Sooo...o...oo")           # 0..12：长堤
g.put(13, 0, "T")                       # 木桩：长堤尽头那盏的斜上方
g.text(13, 1, "..oo")                   # 落点、对岸两盏挪过来的格子、对岸两盏
for k in (1, 2):                        # 后两段（同「攥紧」）：A 在 (15,3)、(25,3)
    c = 5 + 10 * k
    g.put(c + 6, 1, "T")
    g.put(c + 6, 2, "o")
    g.text(c + 7, 2, "." * (1 + k))
    g.put(c + 8 + k, 2, "o")
    g.put(c + 9 + k, 2, "o")
    g.text(c, 3, "o" + "." * (3 + k) + "oo")
g.text(35, 3, "oP")
extra = {"moves": 12, "wind": "西风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_13.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_13.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_13", "长堤", 4, g.w, g.spec(), extra, [
    "渔娘·第 13 关「长堤」：一条长堤接到头，过了水还有两段。",
    "  三座木桩，网一回一回地撒",
]))
