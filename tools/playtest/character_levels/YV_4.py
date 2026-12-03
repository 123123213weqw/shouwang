import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 4 关「歇脚」：担子里是纸伞，拿了下一跳多跳三格。三格宽的水面
#   图：
#     y=2:   S o o o o o     o  P
#          x: 0  1  2  3  4  5  6  7  8  9 10
#     y=3:          .
#          x:        5
#   灯道 5 盏（担子满，连击 5）→ 岸边 (5,2)。三格水面 (6..8,2)，对岸 (9,2)：连击 5 只跳 2.1 格，怎么攒都到不了 3 格（要 10，后面没灯了）。
#     开担把纸伞放在岸边底下的空格 (5,3)：跳下去拿（不扣步），下一跳 +3 格——从 (5,3) 到 (9,2) 是四格出头，够了。
#     纸伞只管拿到以后的下一跳：拿了就得马上飞，先跳别的就白拿。这一关岸边没别的好跳，不会错。
g = Grid(12)
g.text(0, 2, "Sooooo")             # 0..5
g.text(9, 2, "o")                  # 9：对岸
g.put(10, 2, "P")
g.put(5, 3, ".")                   # 开担的格子
extra = {"moves": 2, "wind": "南风", "for": "YV", "pedlar_item": "U", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_4.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_4.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_4", "歇脚", 1, g.w, g.spec(), extra, [
    "货郎·第 4 关「歇脚」：这一关担子里是纸伞，拿了下一跳多跳三格。",
    "  三格宽的水面，对岸那盏灯怎么攒连击都跳不到。把纸伞放在岸边，跳下去拿，马上飞过去",
]))
