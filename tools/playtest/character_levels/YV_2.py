import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 2 关「开担」：担子里的东西自己有本事。这一关是莲蓬：拿了连击 +3、不清零
#   图：
#     y=2:   S o o o . . o o o o o    o  o
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13
#     y=3:                                 .     o  P
#          x:                            13     16 17
#   头上三盏灯、两格灯荒（把连击清掉：开头蹦错一步，过了灯荒照样从头攒，不至于一步走错全盘皆输）、五盏灯（担子满，连击 5）。
#   一格水面 → 小洲 (12,2)（两格跳，连击 5 刚好）→ (13,2) 连击 7。
#   前头 (16,3) 离 (13,2) 四格多，怎么都跳不到；离脚底下那格空格 (13,3) 是三格整——要连击 10。
#     开担把莲蓬放在 (13,3)：跳下去拿（不扣步），连击 7 + 3 = 10，三格整正好跳到 (16,3)。
#     不开担：连击 7 最多跳 2.7 格。
#   担子早在 (8,2) 就满了，可这一路没有一处该开：开早了，到 (13,2) 就没莲蓬了。莲蓬得拿在连击 7 的时候。
#   时机：只有收了 8 盏（站在 (13,2)）那一种（第一章教学关）。
g = Grid(18)
g.text(0, 2, "Sooo..")            # 0..5：三盏灯、两格灯荒
g.text(6, 2, "ooooo")             # 6..10：五盏，担子满
g.text(12, 2, "oo")               # 12,13：小洲两盏（一格水面隔开，两格跳）
g.put(13, 3, ".")                 # 开担的格子
g.text(16, 3, "o")                # 三格整的那头
g.put(17, 3, "P")
extra = {"moves": 4, "wind": "南风", "for": "YV", "pedlar_item": "L", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_2.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_2.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_2", "开担", 1, g.w, g.spec(), extra, [
    "货郎·第 2 关「开担」：这一关担子里是莲蓬，拿了连击 +3。",
    "  过了小洲连击 7，前头那盏灯在三格整以外——要连击 10。把莲蓬放在脚底下那格空格上，跳下去拿",
]))
