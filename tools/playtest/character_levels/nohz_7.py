import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 7 关「两程」：远处木桩上的灯挪一格还够不着，得挪两格——两网之间靠挪进网里那盏、近处木桩那盏和灯道挪过来的那盏充电
#   图：
#          x: 0  1  2  3  4  5  6
#     y=0:             T        T
#     y=1:             .  P  .  .
#     y=2:    S  o  o  o  o  o
#          x: 0  1  2  3  4  5  6
#   灯道 5 盏（第 3 盏网就满了）。两座木桩：近的 (3,0)、远的 (6,0)。
#     第一网（站在 (3,2)，连击 3）：灯道上的灯也挪——(4,2) 挪进网里，(5,2) 的挪到 (4,2)；近的木桩那盏落到 (3,1)；远的落到 (6,1)，
#     离灯道到头 (4,2) 两格多，够不着（斜着两格多要连击 6）。
#     斜跳 (3,1) 收近的那盏（连击 5），斜跳 (4,2)（连击 6）——三盏，网又满。可这时候连击 6 也够得着 (6,1) 了：直接跳过去收也行。
#     第二网（站在 (4,2)）：远的那盏从 (6,1) 往左挪到 (5,1)（竖着挪回木桩上不行，横着挪）——斜上方，跳上去收，进水车（就在 (4,1)）。
#   坑：在 (4,2)（连击 4）就撒第一网：灯道到头的 (5,2) 挪进网里、(3,1)(6,1) 落下来，可脚下没有灯道了——收了 (3,1) 就没处去，网只充了两格。
#   风南风：往上斜跳是顺风。
g = Grid(7)
g.put(3, 0, "T")                   # 近的木桩
g.put(6, 0, "T")                   # 远的木桩
g.text(3, 1, ".P..")               # 3：近的灯落下来的格子；4：水车；5：远的灯第二程；6：远的灯第一程
g.text(0, 2, "Sooooo")             # 0..5
extra = {"moves": 3, "wind": "南风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_7.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_7.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_7", "两程", 2, g.w, g.spec(), extra, [
    "渔娘·第 7 关「两程」：远处木桩上的灯挪一格还够不着，得挪两格——两网之间靠近处那座木桩的灯充电。",
    "  先收近的，网又满了再撒第二网",
]))
