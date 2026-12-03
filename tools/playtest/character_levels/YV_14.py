import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 14 关「过桥」：担子里是水车。四面木桩上的灯围着一格桥头，水车得留到桥头中间
#   图：
#     y=1:                    T
#          x:                18
#     y=2:   S o o o o o  . . .  o  . . .  o  .  .  o  o      o  o  o  o  o  P
#          x: 0  1 … 5  6 … 8  9 10 …12 13 14 15 16 17 18 19 20 21 22 23 24
#          （x=18 那格是水；桥在 (18,3)）
#     y=3:                         T  .  T     ← x=16,18,20
#     y=5:                    T        ← x=18
#   灯道 5 盏（担子满）→ 灯荒一 (6..8) → 一盏 (9) → 灯荒二 (10..12) → 一盏 (13) → 灯荒三 (14,15) → 两盏 (16,17)。
#   (18,2) 是水；桥心 (18,3) 是一格空格，从 (17,2) 斜着够得着（过了灯荒三收两盏，连击 2，斜着刚好够）。桥心四面两格以内各有一根木桩：(18,1)(16,3)(20,3)(18,5)，
#   木桩上的灯落不了脚。把水车放在桥心（从 (17,2) 斜着放），跳下去拿：身边两格以内的灯全卷过来。
#   过了桥 (19..23,2) 五盏，路边 (21,3) 一格空格，进水车。
#   坑：三片灯荒上水车不能开——身边两格以内没有灯，白放；灯荒一以后到桥心只剩 3 盏灯，充不回来。
#   时机：开桥那一回只有站在 (17,2) 那一种；过了桥又收满 5 盏，第二回随你放不放（路边那格）。
#   风北风：往下跳到桥心是顺风。
g = Grid(25)
g.put(18, 1, "T")
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, "...")               # 6..8：灯荒一
g.text(9, 2, "o")                 # 9
g.text(10, 2, "...")              # 10..12：灯荒二
g.text(13, 2, "o")                # 13
g.text(14, 2, "..")               # 14,15：灯荒三
g.text(16, 2, "oo")               # 16,17
g.text(19, 2, "ooooo")            # 19..23
g.put(24, 2, "P")
g.put(16, 3, "T")
g.put(18, 3, ".")                 # 桥心：开担的格子
g.put(20, 3, "T")
g.put(18, 5, "T")
g.put(21, 3, ".")                 # 过了桥，路边一格（第二回开担用）
extra = {"moves": 10, "wind": "北风", "for": "YV", "pedlar_item": "W", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_14.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_14.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_14", "过桥", 4, g.w, g.spec(), extra, [
    "货郎·第 14 关「过桥」：这一关担子里是水车，卷走身边两格以内的灯。",
    "  翻过三片灯荒，桥心四面都是木桩上的灯。水车压到桥心再开",
]))
