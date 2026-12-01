import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 2 关「落点」：站在哪一格撒网，灯就落到哪一格。站错了，木桩上的灯挪进一个够不着的口袋，就收不回来了
#   图：
#          x: 0  1  2  3  4  5  6  7  8
#     y=0:                .  T
#     y=1:                   .
#     y=2:    S  o  o  o  .  o  o  o  P
#   灯道 3 盏，到 (3,2) 网满了。木桩 (6,0) 上的灯落不了脚。
#     站在 (3,2)、(7,2) 撒网：灯竖着挪到 (6,1)，从 (6,2) 跳上去收；站在 (6,2) 撒网：灯直接挪进网里。
#     站在 (4,2)、(5,2) 撒网（横竖差得一样多、或者横着差得少）：灯先横着挪到 (5,0)——那是够不着的口袋（旁边只有木桩），再也收不回来。
#   (4,2) 是灯道中间一格空地，(5,2) 紧挨着：走过这两格的时侯网正满着，手一痒就撒错了。
g = Grid(9)
g.put(5, 0, ".")                   # 口袋：撒错了灯落到这儿
g.put(6, 0, "T")                   # 木桩上的灯
g.put(6, 1, ".")                   # 灯该落到的那一格
g.text(0, 2, "Sooo.ooo")           # 0..7
g.put(8, 2, "P")
extra = {"moves": 3, "wind": "南风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_2.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_2.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_2", "落点", 1, g.w, g.spec(), extra, [
    "渔娘·第 2 关「落点」：站在哪一格撒网，灯就落到哪一格。",
    "  走到木桩底下再撒；在灯荒上就撒，灯会挪进一个够不着的口袋",
]))
