import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 9 关「沙洲」：洲上的灯这会儿够不着，可等会儿连击上去了跳得到——拿竿收就白费一下
#      0         1        
#      0123456789012345678
#    0     oo TT T  oo  TT
#    1            T
#    2 Soooo.....ooo oP
#   六座木桩上的灯非得用竿收。灯道两头各有一对小洲：甩过一回连击够了，跳上去顺手就收了；
#   开头就拿竿去收洲上的灯，充能就少了，往后竿不够用、剩下一座木桩收不走。
#   中间五格灯荒全靠腿走要五步，只给四步：得借着甩竿后的连击从洲上跳回灯道。
g = Grid(19)
g.text(4, 0, "oo TT T  oo  TT")
g.text(11, 1, "T")
g.text(0, 2, "Soooo.....ooo oP")
extra = {'moves': 4, 'wind': '西风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_9.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_9.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_9", "沙洲", 3, g.w, g.spec(), extra, [
    "钓叟·第 9 关「沙洲」：洲上的灯先别拿竿收，甩过一回、连击上去了再跳上去收。",
    "  ",
]))
