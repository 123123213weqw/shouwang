import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 8 关「泊船」：规矩关——更鼓。限时里撑两回篙，谜题轻；江边两盏灯隔着空地，别拿篙省步
#   图（都在第 2 行）：
#          x: 0  1 … 5  6  7  8  9  10 11 12 … … 15 16 … … 20 21 … … 24 25 … … 29 30 31
#     y=2:    S  o  o  o  o  o  .  .  o  .  .  o          o  o  o  o  o           o  o  o  o  o  .  P
#   更鼓 104 秒（困难、非常困难两档按 0.85、0.7 缩；解法二十四步，按每步想 3 秒走要 72 秒）。
#   灯道 5 盏（篙满）→ 两格灯荒 (6,2)(7,2)：用腿走 → 一盏 (8,2) → 两格空地：踩过去 → 一盏 (11,2)，连击 1。
#   四格宽的江面 → 洲上五盏：撑到洲头 (16,2)，落在灯上 1，五盏收齐，篙又满了（连击 5）。
#   四格宽的江面 → 对岸五盏：撑到 (25,2)，落在灯上 3，五盏收齐，篙又满 → 对岸头上一格空格，进水车。
#   坑（手痒）：灯道末尾篙满了，直接撑到洲上——江边两盏灯 (8,2)(11,2) 都留在身后，隔着三格，回头收要两篙，只凑得出一篙。
#     站在第一盏 (8,2) 上撑到洲头倒来得及：对岸收满、站在那格空格上撑回去收第二盏，人再跳回刚离开的那格空格，进水车。
#   撑的时机两种：站在 (8,2) 撑，或者踩过空地站在 (11,2) 撑。
g = Grid(32)
g.text(0, 2, "Sooooo..o..o")        # 0..11
g.text(16, 2, "ooooo")             # 16..20 洲
g.text(25, 2, "ooooo")             # 25..29 对岸
g.put(30, 2, ".")                  # 对岸头上的空格
g.put(31, 2, "P")
extra = {"moves": 7, "wind": "南风", "for": "oye", "drum": 104, "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_8", "泊船", 2, g.w, g.spec(), extra, [
    "船家少年·第 8 关「泊船」：更鼓响了，船就得靠岸。",
    "  灯荒、空地都用腿走；洲上五盏、对岸五盏，两回篙",
]))
