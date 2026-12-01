import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 5 关「串巷」：担子里是铜钱。两格宽的墙堵着巷子，铜钱得落在离两块墙都在两格以内的地方
#   图：
#     y=2:   S o o o o o  .  o o o  x x  o o o o o     o  P
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 … 16    17 18 19
#     y=3:                              .
#          x:                         10
#   灯道 5 盏（担子满，连击 5）→ 一格缺口 (6,2)：连击 5 直接两格跳过去（坑：在这儿开担把铜钱放缺口上，后面的墙就没救了）。
#   三盏 (7..9,2)，连击 8。墙 (10,2)(11,2) 两格宽：从 (9,2) 到 (12,2) 是三格，要连击 10，不够。
#     铜钱只开离它两格以内的墙。放在墙底下的那格空格 (10,3)：跳下去拿，两块墙一起让开，变成空格；
#     从 (10,3) 到 (12,2) 两格出头，连击 8 够得着。
#     放在别处（比如刚走过的格子）只开得到一块墙，另一块还堵着。
#     墙底下只留一格空格：多留一格 (11,3)，有风的档连击 0 也能借着顺风斜跳到 (12,2)，墙就白堵了。
#   五盏 → 连击 10，三格跳过水面 (17,2) 到 (18,2)，进水车。
#   时机：站在 (8,2)、(9,2) 放都行（收 7、8 盏灯时）。
g = Grid(20)
g.text(0, 2, "Sooooo.")          # 0..6
g.text(7, 2, "ooo")              # 7..9
g.text(10, 2, "xx")              # 10,11：墙
g.text(12, 2, "ooooo")           # 12..16
g.text(18, 2, "o")               # 18：三格跳
g.put(19, 2, "P")
g.put(10, 3, ".")                # 开担的格子（墙底下）
extra = {"moves": 3, "wind": "南风", "for": "YV", "pedlar_item": "C", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_5.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_5.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_5", "串巷", 2, g.w, g.spec(), extra, [
    "货郎·第 5 关「串巷」：这一关担子里是铜钱，开了身边两格以内的墙。",
    "  前头那个缺口用连击跳过去就行——铜钱得留给巷口那两块墙。放在墙底下，两块一起开",
]))
