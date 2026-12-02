import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 9 关「攥紧」：三段灯荒、三座木桩。灯荒上网是满的，撒了白撒还闯祸；攥到木桩跟前再撒
#   图（三段一样，每段往右挪 10 格；后两段的灯道和对岸两盏，画的时候往右多摆几格——前面每撒一网它们就朝人挪一格）：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 …
#     y=1:                                 T                     木桩
#     y=2:                                 E  .  o  o             E 斜上那一盏（木桩正下方）、对岸两盏挪过来的格子、对岸两盏
#     y=3:    S  o  o  A  .  .  .  o  o     ~        A'            A 灯荒前的最后一盏；o o 灯道；~ 水；A' 下一段
#   灯道 3 盏，到 A 网满了，眼前是三格灯荒。站在这儿撒（或者踩在灯荒头一格撒）：灯道上的两盏朝你挪一格，
#     木桩跟前那一盏 E 就隔了两格，人踩着空地走过去连击是 0，斜跳不上它；网也空了。三段的灯荒都是这个道理。
#   攥住：踩过灯荒，收两盏（连击 2），斜上就是 E（连击 3）——撒，木桩上的灯落到你脚下；对岸两盏挪到身边，收完（连击 6）两格半跳下一段。
#   站在灯道末尾撒也行：E 收进网里，木桩上的灯落到 E 那一格，斜跳上去。
#   风西风：两格半跳是往右下的，不吃亏。
g = Grid(35)
for k in range(3):
    c = 3 + 10 * k                   # 这一段 A 的列
    g.put(c + 6, 1, "T")             # 木桩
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
    extra["solution"] = json.load(open("builds/character_levels/nohz_9.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_9.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_9", "攥紧", 3, g.w, g.spec(), extra, [
    "渔娘·第 9 关「攥紧」：网满了别急着撒。",
    "  攥到木桩跟前再撒",
]))
