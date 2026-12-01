import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 9 关「夜潮」：三片灯荒，篙压到最后那道江
#   图（都在第 2 行）：
#          x: 0  1 … 5  6 … 8  9  10 … 12 13 14 … 16 17 18 19 … … 22 23 … … 27 28 29 30 31 32
#     y=2:    S  o  o  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  o           o  o  o  o  o  .  .  o  o  P
#   灯道 5 盏（篙满，连击 5）→ 灯荒一 (6..8) → 一盏 → 灯荒二 (10..12) → 一盏 → 灯荒三 (14..16) → 两盏 (17,18)，连击 2。
#   五格宽的江面 (19..22)：撑到 (23,2)：2 减半是 1，落在灯上 2。对岸五盏，篙又满了；最后两格灯荒，撑过去省两步，用腿走也行。
#   坑（手痒）：三片灯荒上撑一篙都能省 3 步——可篙只有一回，灯荒一以后到江边只剩 4 盏灯，充不回来。灯荒用腿走，篙留给江面。
g = Grid(33)
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, "...")                # 6..8 灯荒一
g.put(9, 2, "o")                   # 9
g.text(10, 2, "...")               # 10..12 灯荒二
g.put(13, 2, "o")                  # 13
g.text(14, 2, "...")               # 14..16 灯荒三
g.text(17, 2, "oo")                # 17,18
g.text(23, 2, "ooooo")             # 23..27 对岸
g.text(28, 2, "..")                # 28,29
g.text(30, 2, "oo")                # 30,31
g.put(32, 2, "P")
extra = {"moves": 12, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_9.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_9.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_9", "夜潮", 3, g.w, g.spec(), extra, [
    "船家少年·第 9 关「夜潮」：篙压到最后那道江。",
    "  三片灯荒都是用腿走的：撑一篙是省三步，到了江边就没篙了",
]))
