import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 3 关「减半」：一篙下去连击减半，落在灯上才接得上；眼前那段灯荒别拿篙省步
#   图（都在第 2 行）：
#          x: 0  1  2  3  4  5  6  7  8  9  10 11 12 13 14 15 16 17 18 19 20 21
#     y=2:    S  o  o  o  o  o  .  .  o  o  o             o  o  o  o     o  P
#   灯道 5 盏（篙满，连击 5）→ 两格灯荒 (6,2)(7,2)：踩过去（扣 2 步、连击清零）→ 三盏 (8..10)，连击 3。
#   四格宽的水面 (11..14)：撑到 (15,2)：连击 3 减半是 1，落在灯上 2；再三盏 5，两格跳过汊口 (19,2)，进水车。
#   坑（手痒）：灯道末尾篙就满了，眼前是灯荒——撑到灯荒那头的 (8,2) 能省两步，可篙只有一回：
#     落在 (8,2) 连击 3，再两盏 5，到江边篙没了，过不去。灯荒用腿走，篙留给江面。
#   时机：只有一种（第一章教学关）。
g = Grid(22)
g.text(0, 2, "Sooooo..ooo")        # 0..10：灯道、两格灯荒、三盏
g.text(15, 2, "oooo")              # 15..18
g.put(20, 2, "o")                  # 两格跳落在 20
g.put(21, 2, "P")
extra = {"moves": 4, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_3.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_3.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_3", "减半", 1, g.w, g.spec(), extra, [
    "船家少年·第 3 关「减半」：连击减半以后落在灯上，才接得上。",
    "  眼前的灯荒用腿走：篙只有一回，撑到灯荒那头是省了两步，到了江边就没篙了",
]))
