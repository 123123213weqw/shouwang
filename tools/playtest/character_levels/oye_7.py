import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 7 关「顺水」：连击减半是实打实的亏——撑以前连击要够高，过了江才跳得过三格
#   图（都在第 2 行）：
#          x: 0  1 … … … … … … 8  9 … … 12 13 … … … … … 18 19 20 21 22 23 24 25 26 27
#     y=2:    S  o  o  o  o  o  o  o  o          o  o  o  o  o  o      o  o  .  .  o  o  P
#   灯道 8 盏。篙在第 5 盏就满了：这时候撑过去，连击 5 减半是 2、落在灯上 3，后头三盏灯回不去；
#     对岸六盏收满才 9，三格宽的汊口要连击 10，跳不过去。灯道走完连击 8 再撑：减半是 4、落在灯上 5，六盏正好 10。
#   过了汊口篙又满了（过了江收的灯够五盏）：最后两格灯荒，撑过去省两步，用腿走也行。
g = Grid(28)
g.text(0, 2, "S" + "o" * 8)        # 0..8 灯道 8 盏
g.text(13, 2, "o" * 6)             # 13..18 对岸 6 盏
g.text(21, 2, "oo")                # 21,22：三格跳落在 21
g.text(23, 2, "..")                # 23,24 最后的灯荒
g.text(25, 2, "oo")                # 25,26
g.put(27, 2, "P")
extra = {"moves": 4, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_7.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_7.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_7", "顺水", 2, g.w, g.spec(), extra, [
    "船家少年·第 7 关「顺水」：连击减半是实打实的亏。",
    "  灯道 8 盏走完再撑：减半落在灯上 5，对岸六盏正好 10，才跳得过三格宽的汊口",
]))
