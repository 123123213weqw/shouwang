import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 4 关「回篙」：江心一座洲，洲上五盏灯。撑过去送灯，洲上又收满一篙，再撑到对岸
#   图：
#     y=0:          o  o  o  o  o
#          x:       3  4  5  6  7
#     y=3:    S  o  o  o  o              o  o  P
#          x: 0  1  2  3  4  5  6 … 8  9 10 11
#   灯道 5 盏（篙满，连击 5）。江心的洲离岸 3 格：连击 10 才跳得到三格，这时候连击 5，跳不过去。
#     撑到洲上 (5,0)：连击 5 减半是 2，落在灯上 3。洲上五盏，收满，篙又满了（连击 7）。
#     对岸 (9,3) 离洲老远，再撑一篙：7 减半是 3，落在灯上 4，再一盏 5，进水车。
#   两回篙，中间靠洲上的灯充回来。洲上的灯少一盏就充不满，撑不到对岸。
#   时机：两回都只有一种（第一章教学关）。
g = Grid(12)
g.text(3, 0, "ooooo")              # 洲上五盏
g.text(0, 3, "Sooooo")             # 0..5 灯道
g.text(9, 3, "oo")                 # 9,10 对岸
g.put(11, 3, "P")
extra = {"moves": 2, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_4.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_4.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_4", "回篙", 1, g.w, g.spec(), extra, [
    "船家少年·第 4 关「回篙」：江心的洲上五盏灯，收满了篙又有了。",
    "  撑到洲上，五盏收齐，再撑一篙到对岸",
]))
