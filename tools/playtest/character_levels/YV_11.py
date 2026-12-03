import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 11 关「挑灯」：担里是铜钱，场上有一盏灯挑在墙那头。回去的路上三片灯荒，铜钱得留到墙底下
#   图：
#     y=2:   S o o o o o  . . .  o  . . .  o  . . .  o  o  x x  o  o  o  o  o  o  P
#          x: 0  1 … 5  6 … 8  9 10 …12 13 14 …16 17 18 19 20 21 … … … … … 26 27
#     y=3:                                     .
#          x:                                19
#   灯道 5 盏（担子满）→ 灯荒一 (6..8) → 一盏 → 灯荒二 (10..12) → 一盏 → 灯荒三 (14..16) → 两盏 (17,18)，连击 2。
#   墙 (19,2)(20,2) 两格宽：从 (18,2) 到 (21,2) 是三格，谁也跳不过去。墙底下留一格空格 (19,3)。
#     开担把铜钱放在 (19,3)：跳下去拿，两块墙都在两格以内，一起让开，变成空格。踩过去（扣 2 步、连击清零），六盏灯，进水车。
#   坑：三片灯荒上铜钱不能开——开了只开到灯荒里的"墙"（根本没有），白放。灯荒一以后到墙跟前只有 4 盏灯，充不回来。
#   时机：开墙那一回只有站在 (18,2) 那一种；过了墙又收满 5 盏，第二回随你放不放、什么时候放（求解器按每一回里最多的那一次算）。
#   风北风：往下跳到墙底下是顺风。
g = Grid(28)
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, "...")               # 6..8：灯荒一
g.text(9, 2, "o")                 # 9
g.text(10, 2, "...")              # 10..12：灯荒二
g.text(13, 2, "o")                # 13
g.text(14, 2, "...")              # 14..16：灯荒三
g.text(17, 2, "oo")               # 17,18
g.text(19, 2, "xx")               # 19,20：墙
g.text(21, 2, "oooooo")           # 21..26
g.put(27, 2, "P")
g.put(19, 3, ".")                 # 开担的格子（墙底下）
extra = {"moves": 12, "wind": "北风", "for": "YV", "pedlar_item": "C", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_11.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_11.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_11", "挑灯", 3, g.w, g.spec(), extra, [
    "货郎·第 11 关「挑灯」：这一关担子里是铜钱。",
    "  回去的路上三片灯荒，最后巷口两块墙。铜钱压到最后，放在墙底下",
]))
