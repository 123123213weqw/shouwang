import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 5 关「送灯」：对岸的村子五盏灯，撑过去送了，还得撑回来赶路。什么时候去都行；江心那座沙洲撑过去就回不来
#   图：
#     y=0:     o  o  o  o  o
#          x:  2  3  4  5  6
#     y=2:                   o  o
#          x:                 8  9
#     y=4:    S  o  o  o  o  o  o  o  o  o  o              o  o  P
#          x:  0  1 … … … … … … … … … 10 11 … … 14 15 16 17
#   灯道十盏。篙在第 5 盏 (5,4) 就满了。
#   江心的村子 (2..6,0) 离岸四格，只有撑篙到得了：撑过去，五盏收齐，篙又满了，再撑回灯道上接着走。
#     灯道还剩几盏没拿，回来就得落在其中一盏上（落在空格上算踩空）；剩下的灯道要够五盏才充得回下一篙。
#     所以第 5 盏满了就去（回来落在 (6,4)，后面还有五盏），或者把灯道走完再去（回来直接撑到对岸）。收了六盏去也来得及，七盏就不够了。
#   沙洲 (8,2)(9,2) 两盏：从 (5,4) 看它比村子近，可撑过去连击 3、4，哪都跳不回去——灯道走到 (8,4) 旁边，一跳就够着了。
#   对岸 (15,4)(16,4)：灯没收齐就撑过去，两盏灯充不满，回不来。
g = Grid(18)
g.text(2, 0, "ooooo")              # 2..6 村子
g.text(8, 2, "oo")                 # 8,9 沙洲
g.text(0, 4, "S" + "o" * 10)       # 0..10 灯道
g.text(15, 4, "oo")                # 15,16 对岸
g.put(17, 4, "P")
extra = {"moves": 2, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_5.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_5.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_5", "送灯", 2, g.w, g.spec(), extra, [
    "船家少年·第 5 关「送灯」：对岸村子里的五盏灯，撑过去收了，篙会再满。",
    "  灯道上第 5 盏满了就能去，走完了再去也行。江心那座沙洲撑过去就回不来了，走到它旁边再拿",
]))
