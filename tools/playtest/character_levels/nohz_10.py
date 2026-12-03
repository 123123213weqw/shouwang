import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 10 关「口袋」：还是三段灯荒、三座木桩，可头一座木桩旁边多了个口袋——站在灯道末尾撒，灯横着挪进口袋
#   图（三段和「攥紧」一样，每段往右挪 10 格；头一段木桩左边多一格口袋）：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 …
#     y=1:                              q  T                     q 口袋、T 木桩（只有头一段有口袋）
#     y=2:                                 E  .  o  o             E 斜上那一盏（木桩正下方）、对岸两盏挪过来的格子、对岸两盏
#     y=3:    S  o  o  A  .  .  .  o  o     ~        A'            A 灯荒前的最后一盏；o o 灯道；~ 水；A' 下一段
#   「攥紧」里站在灯道末尾撒也行（身边那盏收进网里，木桩上的灯落到它原来那一格）。这一关头一段不行了：
#     木桩左边是口袋，站得偏，灯先横着挪——进口袋就再也拉不回来。得踩过灯道末尾那盏，斜跳上 E，站在木桩正下方撒。
#   灯荒上的规矩不变：网满了别急着撒。后两段木桩旁边没有口袋，站在哪儿撒都行。
#   风西风：两格半跳是往右下的，不吃亏。
g = Grid(35)
for k in range(3):
    c = 3 + 10 * k                   # 这一段 A 的列
    g.put(c + 6, 1, "T")             # 木桩
    if k == 0:
        g.put(c + 5, 1, ".")         # 口袋：木桩左边。底下 (8,2) 是水，右边是木桩，灯掉进去就出不来
    g.put(c + 6, 2, "o")             # E：木桩正下方、灯道末尾那盏的斜上方
    g.text(c + 7, 2, "." * (1 + k))  # 对岸两盏挪过来的格子（前面撒过 k 网，各挪了 k 格：多留 k 格给它们挪）
    g.put(c + 8 + k, 2, "o")         # 对岸两盏
    g.put(c + 9 + k, 2, "o")
    if k == 0:
        g.text(0, 3, "Sooo...oo")    # 0..8
    else:
        g.text(c, 3, "o" + "." * (3 + k) + "oo")   # A、灯荒（3+k 格）、灯道两盏
g.text(33, 3, "oP")                  # 最后一段对岸两盏收完，两格半跳下来
extra = {"moves": 9, "wind": "西风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_10.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_10.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_10", "口袋", 3, g.w, g.spec(), extra, [
    "渔娘·第 10 关「口袋」：头一座木桩旁边有个口袋，站在灯道末尾撒不得。",
    "  跳到木桩正下方再撒",
]))
