import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 15 关「急流」：洲尾一段灯荒手痒；洲尾到头先给对岸的村子送灯，再过第二道江
#   图：
#     y=0:                                          o  o  o  o  o
#          x:                                      17 18 … … … … 21
#     y=4:    S  o  o  o  o  o  .  .  o          o  o  o  o  o  .  .  o  o           o  o  o  o  o  .  .  o  o  P
#          x:  0  1 … … … … … 6  7  8  9 … … 12 13 … … … … 17 18 19 20 21 22 … … 25 26 … … … … 30 31 32 33 34 35
#   灯道 5 盏（篙满）→ 两格灯荒 (6,4)(7,4)：用腿走 → 一盏 (8,4)，连击 1。
#     撑到洲头 (13,4)：落在灯上 1。洲上五盏收齐，篙又满了（连击 5）；洲尾两格灯荒 (18,4)(19,4) 用腿走，再两盏，连击 2。
#   村子 (17..21,0) 就在洲尾到头的头顶上，离灯道四格，只有撑篙到得了：五盏灯非收不可。撑到村头 (17,0)，一路收过去，篙又满。
#     再撑一篙过第二道江到对岸 (26,4)：五盏，篙又满；最后两格灯荒，撑过去省两步，用腿走也行。
#   坑（手痒）：灯道末尾、洲尾，两段灯荒上撑一篙都省两步——可充不回来，下一道江就没篙了。
#     先过第二道江、后去村子也过不去：对岸到头剩下村子的灯，撑过去收完了，水车开了就不充能，人困在村子里。
g = Grid(36)
g.text(17, 0, "ooooo")             # 17..21 村子
g.text(0, 4, "Sooooo..o")          # 0..8
g.text(13, 4, "ooooo")             # 13..17 洲
g.text(18, 4, "..")                # 18,19 洲尾上的灯荒
g.text(20, 4, "oo")                # 20,21
g.text(26, 4, "ooooo")             # 26..30 对岸
g.text(31, 4, "..")                # 31,32
g.text(33, 4, "oo")                # 33,34
g.put(35, 4, "P")
extra = {"moves": 8, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_15.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_15.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_15", "急流", 4, g.w, g.spec(), extra, [
    "船家少年·第 15 关「急流」：两段灯荒手痒；洲尾到头先给对岸的村子送灯，再过第二道江。",
    "  村子里的五盏撑过去收齐，篙会再满，再撑到对岸",
]))
