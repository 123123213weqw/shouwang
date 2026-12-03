import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 12 关「夜渡」：规矩关——追影。影子一步一格跟在后头，撑一篙它也追近一步；两段灯荒都别拿篙省步
#   图（都在第 2 行）：
#          x: 0  1 … 5  6  7  8  9 … … 12 13 … … 17 18 19 20 21 22 … … 25 26 … … 30 31 32 33 34 35
#     y=2:    S  o  o  o  o  o  .  .  o          o  o  o  o  o  .  .  o  o           o  o  o  o  o  .  .  o  o  P
#   灯道 5 盏（篙满）→ 两格灯荒 (6,2)(7,2)：用腿走 → 一盏 (8,2)，连击 1。
#     撑到洲头 (13,2)：1 减半是 0，落在灯上 1。洲上五盏收齐，篙又满了（连击 5）；洲尾两格灯荒 (18,2)(19,2) 用腿走，再两盏，连击 2。
#     撑到对岸 (26,2)：2 减半是 1，落在灯上 2。五盏收齐，篙又满了（连击 6）；最后两格灯荒，撑过去省两步，用腿走也行。
#   撑一篙要停下来选落点，影子追近一步：选落点别犹豫。灯荒照走。
g = Grid(36)
g.text(0, 2, "Sooooo..o")          # 0..8
g.text(13, 2, "ooooo")             # 13..17 洲
g.text(18, 2, "..")                # 18,19 洲尾上的灯荒
g.text(20, 2, "oo")                # 20,21
g.text(26, 2, "ooooo")             # 26..30 对岸
g.text(31, 2, "..")                # 31,32
g.text(33, 2, "oo")                # 33,34
g.put(35, 2, "P")
extra = {"moves": 8, "wind": "南风", "for": "oye", "shadow": {"pace": 5.0, "delay": 12.0}, "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_12", "夜渡", 3, g.w, g.spec(), extra, [
    "船家少年·第 12 关「夜渡」：影子在后头追，撑一篙它也追近一步。",
    "  两段灯荒照走，两道江面各撑一回",
]))
