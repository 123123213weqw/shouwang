import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 渔娘·第 1 关「撒网」（教学）：木桩上的灯落不了脚，撒一网把它挪下来——路要从它身上过
#   图：
#          x: 0  1  2  3  4  5  6  7
#     y=0:                T
#     y=1:                .
#     y=2:    S  o  o  o     o  o  P
#   技能「撒网」：收满 3 盏灯充满，场上所有的河灯朝你挪一格（横竖两个方向里差得少先挪那一头，一样多先挪横的；
#     挪到有格子、能落脚、上面没东西的那一格，挪到你脚下就算收了）。
#   灯道 3 盏，到 (3,2) 网满了。前头 (4,2) 是水，跳不过去（对岸两格远，要连击 5）；木桩 (4,0) 上的灯落不了脚。
#     站在 (3,2) 撒网：灯横着挪不到 (3,0)（没有格子），竖着挪到 (4,1)——斜着跳上去收（连击 3），再斜着跳回对岸 (5,2)（连击 4），两盏，进水车。
#   时机：网在第 3 盏灯才满，满了就得撒——退一步再撒，灯是落到 (4,1) 了，可退那一步连击清零，斜跳不上去了。
#   风南风：往上斜跳是顺风。
g = Grid(8)
g.put(4, 0, "T")                   # 木桩上的灯
g.put(4, 1, ".")                   # 灯落下来的格子
g.text(0, 2, "Sooo")               # 0..3
g.text(5, 2, "oo")                 # 5,6
g.put(7, 2, "P")
extra = {"moves": 2, "wind": "南风", "for": "nohz", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/nohz_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/nohz_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("nohz_1", "撒网", 1, g.w, g.spec(), extra, [
    "渔娘·收灯：撒一网，河灯都朝你挪一格。每关都有落不了脚的灯，非撒网不可",
    "nohz_1 撒网（教学）：收满 3 盏灯网就满了。木桩上的灯落不了脚——撒网把它挪下来，踩着它过水",
]))
