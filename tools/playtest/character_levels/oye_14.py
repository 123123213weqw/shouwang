import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 船家少年·第 14 关「回流」：撑到对岸收了灯，还得撑回出发的这一边——出发那儿的半岛离灯道四格，跳不过去，只能从对岸撑回来
#   图：
#     y=0:    S  o  o  o  o  o          o  o  o  o  o  .  .  .  o  o
#          x:  0  1 … … … … … 5  6 … … 9 10 … … … … 14 15 16 17 18 19 20
#     y=2:             o  P
#          x:          4  5
#     y=4:       o  o  o  o  o
#          x:     1  2 … … … … 5
#   灯道 5 盏（篙满）→ 四格宽的江面 → 对岸五盏（篙又满）→ 三格灯荒 → 两盏，岸边。
#   出发这一边的半岛 (1..5,4)：离灯道四格，从灯道跳不过去；对岸离它老远。只能从对岸撑回来：落在半岛上，
#     一路收到半岛头 (1,4)（五盏收齐，篙也满了），再撑一篙收江心沙洲 (4,2) 上那最后一盏——水车（出发的码头）就在沙洲旁边。
#   先去半岛、后去对岸也行（半岛连沙洲收满了，篙又满，从半岛撑到对岸）：两边谁先谁后，看顺路。
#   坑：沙洲 (4,2) 从灯道看就在脚边（两格多）：这时候撑上去连击 3，哪都跳不回去。
#     对岸收满五盏篙又有了：拿它撑过对岸那三格灯荒是省三步，可篙就没了——半岛上的灯一个也收不着。
#     从对岸别撑到半岛尾就往回走：半岛头那盏落在身后，回头收不回来。落在半岛哪一格都行，一路往半岛头收到底再撑沙洲。
g = Grid(21)
g.text(0, 0, "Sooooo")             # 0..5 灯道
g.text(9, 0, "ooooo")              # 9..13 对岸
g.text(14, 0, "...")               # 14..16 对岸的灯荒
g.text(17, 0, "oo")                # 17,18
g.put(4, 2, "o")                   # 沙洲
g.put(5, 2, "P")                   # 出发的码头（就在沙洲旁边）
g.text(1, 4, "ooooo")              # 1..5 半岛
extra = {"moves": 5, "wind": "南风", "for": "oye", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/oye_14.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/oye_14.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("oye_14", "回流", 4, g.w, g.spec(), extra, [
    "船家少年·第 14 关「回流」：出发这一边的半岛，只能从对岸撑回来。",
    "  撑回出发这一边，半岛上一路收到头，再撑一篙收江心沙洲；对岸那段灯荒别拿篙省步",
]))
