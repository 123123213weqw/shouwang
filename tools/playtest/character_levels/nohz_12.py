import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 12 关「夜收」：规矩关——追影。影子在后头追，两段灯荒照走、两座木桩各撒一网
#   图（两段，和「攥紧」一样，每段往右挪 10 格）：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 …
#     y=1:                                 T                     木桩
#     y=2:                                 E  .  o  o             E 斜上那一盏（木桩正下方）、对岸两盏挪过来的格子、对岸两盏
#     y=3:    S  o  o  A  .  .  .  o  o     ~        A'            A 灯荒前的最后一盏；o o 灯道；~ 水；A' 下一段
#   影子隔 4.5 秒踩一格你的脚印，出发前等 12 秒。撒网要停下来想，影子照走：别磨蹭，也别回头。
#   灯荒上网是满的，撒了白撒（和「攥紧」一个道理）；攥到木桩跟前再撒。撒一网算一步的工夫。
g = Grid(25)
for k in range(2):
    c = 3 + 10 * k                   # 这一段 A 的列
    g.put(c + 6, 1, "T")             # 木桩
    g.put(c + 6, 2, "o")             # E：木桩正下方、灯道末尾那盏的斜上方
    g.text(c + 7, 2, "." * (1 + k))  # 对岸两盏挪过来的格子
    g.put(c + 8 + k, 2, "o")         # 对岸两盏
    g.put(c + 9 + k, 2, "o")
    if k == 0:
        g.text(0, 3, "Sooo...oo")    # 0..8
    else:
        g.text(c, 3, "o" + "." * (3 + k) + "oo")   # A、灯荒、灯道两盏
g.text(23, 3, "oP")                  # 对岸两盏收完，两格半跳下来
extra = {"moves": 7, "wind": "西风", "for": "nohz", "twists": [{"shadow": {"pace": 4.5, "delay": 12.0}}], "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_12", "夜收", 3, g.w, g.spec(), extra, [
    "渔娘·第 12 关「夜收」：影子在后头追，网要撒得干脆。",
    "  两段灯荒，两座木桩",
]))
