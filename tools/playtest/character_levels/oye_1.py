import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 1 关「点篙」（教学）：收满 5 盏灯，一篙撑过四格宽的水面
#   图（都在第 2 行）：
#          x: 0  1  2  3  4  5  6  7  8  9  10 11 12
#     y=2:    S  o  o  o  o  o           o  o  P
#   技能「一篙到底」：收满 5 盏灯充满，想撑到哪一格都行，距离不限；落地以前连击减半。
#   灯道 5 盏（篙满了，连击 5）→ 四格宽的水面：怎么攒都跳不过去（三格就要连击 10）。
#     撑到对岸第一盏 (10,2)：连击 5 减半是 2，落在灯上 3。再一盏 4，进水车。
#     撑远一点直接落到 (11,2) 也行（连击 3，水车就在旁边）。
#   时机：篙在第 5 盏灯才满，下一格就是水——只有一种（第一章教学关）。
g = Grid(13)
g.text(0, 2, "Sooooo")             # 0..5 灯道
g.text(10, 2, "oo")                # 10,11 对岸
g.put(12, 2, "P")
extra = {"moves": 2, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_1", "点篙", 1, g.w, g.spec(), extra, [
    "船家少年·行船：一篙到底，想撑多远撑多远，落地以前连击减半。每关的江面都宽得跳不过去，非撑一篙不可",
    "oye_1 点篙（教学）：收满 5 盏灯篙就满了。撑到对岸的灯上——连击减半，落在灯上才接得上",
]))
