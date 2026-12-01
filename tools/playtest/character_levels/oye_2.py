import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 2 关「看落点」：撑到灯上，别撑到岸边的空格上
#   图（都在第 2 行）：
#          x: 0  1  2  3  4  5  6  7  8  9  10 11 12 13 14 15 16
#     y=2:    S  o  o  o  o  o           .  o  o  o     o  P
#   灯道 5 盏（篙满，连击 5）→ 四格宽的水面。对岸头一格 (10,2) 是空格，后面三盏灯，再跳两格过一道汊，进水车。
#     撑到灯 (11,2)：连击 5 减半是 2，落在灯上 3；再两盏 5，两格跳过去。
#     撑到空格 (10,2)：算踩空——扣一步、连击清零；三盏灯才 3，两格跳要 5，过不去。水车要收齐灯，回头也没有灯。
#   落点要看清楚：一篙落在灯上不亏步，落在空格上就是踩空。
#   时机：只有一种（第一章教学关）。
g = Grid(17)
g.text(0, 2, "Sooooo")             # 0..5
g.put(10, 2, ".")                  # 对岸的空格（撑错了算踩空）
g.text(11, 2, "ooo")               # 11..13
g.put(15, 2, "o")                  # 两格跳落在 15
g.put(16, 2, "P")
extra = {"moves": 2, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_2.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_2.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_2", "看落点", 1, g.w, g.spec(), extra, [
    "船家少年·第 2 关「看落点」：一篙落在灯上。",
    "  对岸头一格是空格：撑上去算踩空，连击没了，后面的两格跳就过不去。撑远一格，落在灯上",
]))
