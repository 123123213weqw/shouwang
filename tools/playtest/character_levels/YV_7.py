import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 7 关「摇鼓」：担子里是捞网。所有的灯朝你挪两回，一回一格——东西放在哪儿，决定你站在哪儿撒网
#   图：
#     y=0:          T  .  T
#          x:       8  9 10
#     y=1:        .  .  .  .
#          x:     7  8  9 10
#     y=2:   S o o o o o o o  .     o  o  o  P
#          x: 0  1  2  3  4  5  6  7  8     10 11 12 13
#   木桩 (8,0)(10,0) 上两盏灯，落不了脚。捞网拿了以后灯朝主角挪：横竖两个方向里差得少先挪那一头（一样多先挪横的）。
#     站在 (9,1)（把捞网放在那儿，跳下去拿）：左边的灯 (8,0) 先横着挪到 (9,0)，再竖着挪到你脚下；右边的灯 (10,0) 先竖着挪到 (10,1)，
#       再横着挪到你脚下。两盏都到了你手里，一步都不用再跳。
#     站在 (8,2)：左边的灯竖着下来两格到你脚下；右边的灯横着挪到 (9,0)、再挪到 (9,1)——从 (8,2) 斜着够得着 (9,1)，得再跳一步。
#     站在 (7,1)：左边的灯挪到 (8,1)、再挪到你脚下；右边的灯挪到 (10,1)、再挪到 (9,1)，离 (7,1) 两格，连击够就跳得过去。
#     早一步站在 (6,2) 就能放到 (7,1)、(8,2)；走到 (7,2) 才够得着 (9,1)。时机有好几种，落点也有好几种。
#   过了灯道，(9,1)、(10,1) 是两格空格，踩过去（扣 2 步、连击清零）到 (10,2)，三盏，进水车。
g = Grid(14)
g.put(8, 0, "T")
g.put(9, 0, ".")
g.put(10, 0, "T")
g.text(7, 1, "....")            # 7..10：木桩前面一排空格，灯从木桩上挪下来要经过它们
g.text(0, 2, "Sooooooo")         # 0..7
g.put(8, 2, ".")                 # 8
g.text(10, 2, "ooo")             # 10..12
g.put(13, 2, "P")
extra = {"moves": 3, "wind": "南风", "for": "YV", "pedlar_item": "N", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_7.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_7.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_7", "摇鼓", 2, g.w, g.spec(), extra, [
    "货郎·第 7 关「摇鼓」：这一关担子里是捞网，所有的灯朝你挪两回。",
    "  木桩上的两盏灯落不了脚。把捞网放在哪一格、你站在哪儿，灯就落到哪儿",
]))
