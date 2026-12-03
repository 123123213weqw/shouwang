import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 13 关「暗礁」：江心那块礁石离你最近，撑上去就困在上头；绕到对岸，收到底再回头收它
#   图：
#     y=0:    P  o  o  .  .  o  o  o  o  o           o  o  o  .
#          x:  0  1  2  3  4  5  6  7  8  9  … … 13 14 15 16 17
#     y=1:                                                 .
#     y=2:                                                 .
#     y=3:    S  o  o  o  o  o  .  .  o           o  o  o  o  o
#          x:  0  1 … … … … … 6  7  8  9 … … 12 13 … … … … 17
#   灯道 5 盏（篙满）→ 两格灯荒 (6,3)(7,3)：用腿走 → 一盏 (8,3)，连击 1。
#   撑到对岸 (13,3)：落在灯上 1。对岸是条回头路：(13,3)(14,3)(15,3)(16,3)(17,3)，五盏收齐，篙又满；
#     对岸头上一格灯荒三格 (17,2)(17,1)(17,0)，用腿走 → 两盏 (16,0)(15,0) → 礁石 (14,0)：篙还满着。
#   礁石四下跳不出去（离哪都两格多、三格），只能再撑一篙到出发这一边的 (9,0)：五盏 (9..5,0) 收齐，篙又满；
#     最后两格灯荒 (3,0)(4,0)，撑过去省两步，用腿走也行。
#   坑：礁石 (14,0) 从灯道末尾看比对岸近（两格多）：撑上去连击 1，困死。
#     灯道末尾的灯荒照旧别拿篙省步；对岸收满五盏篙又有了，撑过对岸头上那段灯荒是省三步，可顶上只剩三盏，礁石那儿就没篙了。
g = Grid(18)
g.text(0, 0, "Poo..ooooo")           # 0..9
g.text(14, 0, "ooo.")                # 14..17：礁石、顶上两盏、灯荒
g.put(17, 1, ".")                    # 对岸头上的灯荒
g.put(17, 2, ".")
g.text(0, 3, "Sooooo..o")            # 0..8
g.text(13, 3, "ooooo")               # 13..17 对岸
extra = {"moves": 8, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_13.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_13.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_13", "暗礁", 4, g.w, g.spec(), extra, [
    "船家少年·第 13 关「暗礁」：江心那块礁石离你最近，撑上去就困住了。",
    "  先撑到对岸，沿着对岸收到底，连击够了再两格跳上礁石",
]))
