import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 6 关「赶集」：担子里是钓竿。收走的是离你最远的两盏——东西放在哪儿，决定你站在哪儿甩竿
#   图：
#     y=0:          T T
#          x:       8  9
#     y=2:   S o o o o o  .  o o o o o o o o o o o  P
#          x: 0  1  2  3  4  5  6  7 … … … … … … … 17 18
#     y=3:                                     .  .  .
#          x:                                13 14 15
#   木桩 (8,0)(9,0) 上两盏灯，落不了脚，只有钓竿收得走；水车要收齐全部的灯，钓竿非用不可。
#   钓竿收的是"离主角最远的两盏"。站得靠前（(12,2) 以前），前头 (16,2)(17,2) 那两盏比木桩远，收的是它们——木桩上的两盏还在，没法过关。
#   走到 (13,2) 以后，木桩上的两盏才是最远的。把钓竿放在路边的空格 (13,3)、(14,3) 或 (15,3)，跳下去拿（不扣步），两盏隔空收走。
#   时机：站在 (13,2)、(14,2)、(15,2) 放都行（收 13、14、15 盏灯时）。放早了（(12,2) 以前）就收错了灯。
#   前头那个缺口 (6,2) 连击 5 直接跳过去。
g = Grid(19)
g.text(8, 0, "TT")               # 木桩上的灯
g.text(0, 2, "Sooooo.")          # 0..6
g.text(7, 2, "ooooooooooo")      # 7..17
g.put(18, 2, "P")
g.text(13, 3, "...")             # 13..15：开担的格子
extra = {"moves": 2, "wind": "南风", "for": "YV", "pedlar_item": "A", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_6.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_6.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_6", "赶集", 2, g.w, g.spec(), extra, [
    "货郎·第 6 关「赶集」：这一关担子里是钓竿，收走离你最远的两盏灯。",
    "  木桩上的两盏灯只有钓竿收得走。站得太靠前，收的是前头的灯——走过头几步再开担",
]))
