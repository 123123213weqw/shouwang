import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 6 关「换气」：江边两盏灯隔着两格空地——从灯荒那头撑过去省步，可这两盏就回不去了；江心的洲五盏灯，又是一口气
#   图（都在第 2 行）：
#          x: 0  1 … 5  6  7  8  9  10 11 12 … … 15 16 … … 20 21 22 … … 25 26 27 28 29 30
#     y=2:    S  o  o  o  o  o  .  .  o  .  .  o          o  o  o  o  o     o  o  o  o  .  .  o  o  P
#   灯道 5 盏（篙满）→ 两格灯荒 (6,2)(7,2)：用腿走 → 一盏 (8,2)，连击 1 → 两格空地 (9,2)(10,2)：踩过去 → 一盏 (11,2)，连击 1。
#   四格宽的江面：撑到洲头 (16,2)，落在灯上 1。洲上五盏收齐，篙又满了（连击 5）；洲尾一格宽的汊口，两格跳过去。
#   对岸四盏（充不满）、两格灯荒、两盏，进水车。
#   坑（手痒）：灯道末尾篙满了，江边那两盏灯 (8,2)(11,2) 隔着空地——撑过去省步，可撑过第一盏，它就留在身后了：
#     第一盏撑过去落在灯上，到江边只剩一盏、充不回来；直接撑到洲上，两盏都回不去（它们隔着三格，回头收要两篙，对岸只有四盏灯，凑不出第二篙）。
#     站在第一盏上撑到洲头倒是来得及：第二盏最后回头收（篙握着，水车跟前收完再撑回去）。
#   撑的时机两种：站在 (8,2) 撑（第二盏留到最后收），或者踩过空地站在 (11,2) 撑。
g = Grid(31)
g.text(0, 2, "Sooooo..o..o")        # 0..11
g.text(16, 2, "ooooo")             # 16..20 洲
g.text(22, 2, "oooo")              # 22..25 对岸
g.text(26, 2, "..")                # 26,27 最后的灯荒
g.text(28, 2, "oo")                # 28,29
g.put(30, 2, "P")
extra = {"moves": 8, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_6.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_6.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_6", "换气", 2, g.w, g.spec(), extra, [
    "船家少年·第 6 关「换气」：江心的洲上五盏灯，收齐了篙又满了。",
    "  灯道末尾的灯荒用腿走；江边两盏灯隔着两格空地，撑过去省步，可它们就留在身后了",
]))
