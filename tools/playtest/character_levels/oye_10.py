import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 10 关「芦荡」：三片灯荒，篙压着；灯道到头，先去对岸的村子送灯，再过第二道江
#   图：
#     y=0:                                          o  o  o  o  o
#          x:                                      14 15 … … … … 18
#     y=4:    S  o  o  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  o           o  o  o  o  o  .  .  o  o  P
#          x:  0  1 … … … … … 6 … 8  9  10 … 12 13 14 … 16 17 18 19 … … 22 23 … … … … 27 28 29 30 31 32
#   灯道 5 盏（篙满，连击 5）→ 三片灯荒（用腿走，扣 9 步、连击清零），中间各一盏，到头两盏 (17,18)，连击 2。
#   村子 (14..18,0) 就在灯道到头的头顶上，离灯道四格，只有撑篙到得了：五盏灯非收不可。撑到村头 (14,0)，一路收过去，篙又满。
#   再撑一篙过第二道江到对岸 (23,4)：五盏，篙又满；最后两格灯荒，撑过去省两步，用腿走也行。
#   坑（手痒）：三片灯荒上撑一篙都能省 3 步——可篙只有一回，灯荒一以后到江边只剩 4 盏灯，充不回来。灯荒用腿走，篙留着。
#     先过第二道江、后去村子也过不去：对岸到头剩下村子的灯，撑过去收完了，水车开了就不充能，人困在村子里。
#     灯道一开头就撑到村子（落点在村子中间）也来不及：回来落在灯荒里，一路收到江边只有四盏。
g = Grid(33)
g.text(14, 0, "ooooo")             # 14..18 村子
g.text(0, 4, "Sooooo")             # 0..5
g.text(6, 4, "...")                # 6..8 灯荒一
g.put(9, 4, "o")                   # 9
g.text(10, 4, "...")               # 10..12 灯荒二
g.put(13, 4, "o")                  # 13
g.text(14, 4, "...")               # 14..16 灯荒三
g.text(17, 4, "oo")                # 17,18
g.text(23, 4, "ooooo")             # 23..27 对岸
g.text(28, 4, "..")                # 28,29
g.text(30, 4, "oo")                # 30,31
g.put(32, 4, "P")
extra = {"moves": 12, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_10.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_10.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_10", "芦荡", 3, g.w, g.spec(), extra, [
    "船家少年·第 10 关「芦荡」：三片灯荒手痒，篙压着；灯道到头先给对岸的村子送灯，再过第二道江。",
    "  村子里的五盏灯撑过去收齐，篙会再满，再撑到对岸",
]))
