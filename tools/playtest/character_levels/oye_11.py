import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 11 关「双桥」：两座洲，第一座洲的洲尾上有一段灯荒。灯荒上篙是满的，也别拿篙省步
#   图（都在第 2 行）：
#          x: 0  1 … 5  6  7  8  9 … … 12 13 … … 17 18 19 20 21 22 … … 25 26 … … 30 31 … … 34 35 … … 39 40 41 42 43 44
#     y=2:    S  o  o  o  o  o  .  .  o          o  o  o  o  o  .  .  o  o           o  o  o  o  o           o  o  o  o  o  .  .  o  o  P
#   灯道 5 盏（篙满）→ 两格灯荒 (6,2)(7,2)：用腿走 → 一盏 (8,2)，连击 1。
#     撑到洲一头 (13,2)：1 减半是 0，落在灯上 1。洲一五盏收齐，篙又满了（连击 5）。
#   洲一尾上两格灯荒 (18,2)(19,2)、再两盏 (20,2)(21,2)：灯荒用腿走（连击清零）。
#     撑到洲二 (26,2)：2 减半是 1，落在灯上 2。五盏收齐，篙又满了（连击 7）。
#     撑到对岸 (35,2)：3 减半是 1，落在灯上 2。五盏，篙又满了；最后两格灯荒，撑过去省两步，用腿走也行。
#   坑（手痒）：两处。灯道末尾：撑过灯荒省两步，到江边只剩一盏，充不回来；
#     洲一尾上：五盏收完篙正满（连击 5），撑过灯荒省两步，可洲尾只剩两盏，第二道江就没篙了。
g = Grid(45)
g.text(0, 2, "Sooooo..o")          # 0..8
g.text(13, 2, "ooooo")             # 13..17 洲一
g.text(18, 2, "..")                # 18,19 洲一尾上的灯荒
g.text(20, 2, "oo")                # 20,21
g.text(26, 2, "ooooo")             # 26..30 洲二
g.text(35, 2, "ooooo")             # 35..39 对岸
g.text(40, 2, "..")                # 40,41
g.text(42, 2, "oo")                # 42,43
g.put(44, 2, "P")
extra = {"moves": 8, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_11.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_11.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_11", "双桥", 3, g.w, g.spec(), extra, [
    "船家少年·第 11 关「双桥」：两座洲，两口气；每座洲前头都有一段灯荒。",
    "  灯荒都是用腿走的：撑过去省两步，洲上剩下的灯就充不满下一口气了",
]))
