import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 11 关「顺水」：一条灯道、四片灯荒、一座木桩。撒网的时侯前头的灯也朝你挪一格——撒在最后一片灯荒上，正好省两步
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23
#     y=0:                                                    T
#     y=1:                                                    .  .  o  o
#     y=2:    S  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  .  .  .  o  o     ~  ~  ~
#     y=3:                                                                o  P
#   灯道 3 盏，到 (3,2) 网满了，眼前是三格灯荒，往后每片灯荒前都只有一盏灯。
#   撒一网：木桩上的灯竖着落到 (20,1)（灯道末尾那盏的正上方），前头的灯全朝你挪一格——灯荒窄了一格，灯道也近了一格。
#     撒在最后一片灯荒上，人踩两步空地就接到灯道，一路连着收过去：省两步。撒得再早，一样是省两步，可前头的灯荒还长着，
#     网空了以后只剩一盏一盏的灯，充得回来才怪；到末了那段灯道再撒第二网就来不及了。网只有一回。
#   攥到末了：踩过灯荒，收灯道两盏（连击 2）——撒，木桩上的灯落到你脚下（连击 3）；对岸两盏挪到身边，收完（连击 5）往下两格跳过水。
#   站在灯道末尾撒也行：身边那盏收进网里，木桩上的灯落到道口，斜跳上去。
#   风西风：最后那一下是竖着跳的，不吃风。
g = Grid(24)
g.text(0, 2, "Sooo")                    # 0..3
for x in (7, 11, 15):                   # 三片灯荒、荒前各一盏
    g.text(x - 3, 2, "...o")
g.text(16, 2, "...oo")                  # 最后一片灯荒、灯道两盏 (19,2)(20,2)
g.put(20, 0, "T")                       # 木桩
g.put(20, 1, ".")                       # 灯落下来的格子（木桩正下方、灯道末尾那盏的正上方）
g.put(21, 1, ".")                       # 对岸两盏挪过来的格子
g.put(22, 1, "o")                       # 对岸两盏
g.put(23, 1, "o")
g.put(22, 3, "o")                       # 往下两格跳过水，收这一盏进水车
g.put(23, 3, "P")
extra = {"moves": 13, "wind": "西风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_11.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_11.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_11", "顺水", 3, g.w, g.spec(), extra, [
    "渔娘·第 11 关「顺水」：撒网的时侯，前头的灯也朝你挪一格。",
    "  撒在最后一片灯荒上，省两步",
]))
