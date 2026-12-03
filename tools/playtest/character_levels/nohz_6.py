import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 6 关「稳住」：网一满那格正是站不得的——木桩左边是口袋，从灯道前头撒，灯先横着挪进去。走到木桩底下再撒
#   图：
#          x: 0  1 … … … … 4  5  6  7  8
#     y=0:                .  T
#     y=1:                   .
#     y=2:    S  o  o  o  o  o  o  o  P
#   灯道 7 盏。木桩 (5,0) 上的灯落不了脚；它左边 (4,0) 是个口袋（旁边只有木桩），正下方 (5,1) 是一格空地。
#     站在 (3,2)（网正好满）、(4,2)：离木桩两格、一格，横竖差得一样多或者横着差得少——灯先横着挪进口袋 (4,0)，再也收不回来。
#     站在 (5,2)（木桩底下）、(6,2)、(7,2)：灯竖着落到 (5,1)，从 (5,2) 跳上去收，斜跳回 (6,2)，进水车。
#   网满了先别撒：这是和「落点」反着的坑——那一关头一格能撒，这一关头一格不能。
#   撒网的时侯旁边的灯也挪：(5,2) 撒，(6,2) 挪进网里，(7,2) 跟到 (6,2)。
#   风南风：往下斜跳逆风，口袋 (4,0) 更进不去。
g = Grid(9)
g.text(4, 0, ".T")                # 4：口袋；5：木桩
g.put(5, 1, ".")                   # 灯落下来的格子
g.text(0, 2, "S" + "o" * 7)        # 0..7
g.put(8, 2, "P")
extra = {"moves": 3, "wind": "南风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_6.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_6.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_6", "稳住", 2, g.w, g.spec(), extra, [
    "渔娘·第 6 关「稳住」：网一满那格正站不得——从灯道前头撒，灯挪进口袋。走到木桩底下再撒。",
    "  憋住，走到木桩底下",
]))
