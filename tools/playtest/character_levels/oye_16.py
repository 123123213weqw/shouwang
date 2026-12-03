import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 16 关「归帆」：终章。灯荒别拿篙省步，过江收五盏；对岸那段灯荒也别拿篙省步——还得撑回出发这一边的半岛
#   图：
#     y=0:    S  o  o  o  o  o  .  .  o  o  o          o  o  o  o  o  .  .  o  o
#          x:  0  1 … … … … … 6  7  8  9  10 11 … … 14 15 … … … … 19 20 21 22 23
#     y=4:                                      o  o  o  o  o  .  .  o  o  P
#          x:                                 17 18 … … … … 21 22 23 24 25 26
#   灯道 5 盏（篙满）→ 两格灯荒 (6,0)(7,0)：用腿走 → 三盏，连击 3。
#     撑到对岸 (15,0)：3 减半是 1，落在灯上 2；五盏收齐，连击 6，篙又满。
#   对岸两格灯荒 (20,0)(21,0)：用腿走 → 两盏 (22,0)(23,0)，连击 2，篙还是满的。
#   出发这一边的半岛 (17..21,4) 离灯道四格、离对岸四格，只有撑篙到得了：撑回去，落在 (17,4)，五盏收齐，篙又满；
#     最后两格灯荒 (22,4)(23,4)，撑过去省两步，用腿走也行。
#   先去半岛、后过江也行：半岛收满了，从半岛撑到对岸。
#   坑（手痒）：两处。灯道末尾撑过灯荒，到江边只剩三盏，充不回来；
#     对岸五盏收完篙正满（连击 6）：撑过对岸那段灯荒省两步，可篙就没了——半岛上的灯一个也收不着。
g = Grid(27)
g.text(0, 0, "Sooooo..ooo")        # 0..10
g.text(15, 0, "ooooo")             # 15..19 对岸
g.text(20, 0, "..")                # 20,21 对岸的灯荒
g.text(22, 0, "oo")                # 22,23
g.text(17, 4, "ooooo")             # 17..21 半岛
g.text(22, 4, "..")                # 22,23
g.text(24, 4, "oo")                # 24,25
g.put(26, 4, "P")
extra = {"moves": 8, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_16.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_16.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_16", "归帆", 4, g.w, g.spec(), extra, [
    "船家少年·第 16 关「归帆」：过江收齐五盏，再撑回出发这一边的半岛。",
    "  两段灯荒都是用腿走的；两边谁先谁后都行",
]))
