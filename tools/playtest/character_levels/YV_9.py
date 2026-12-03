import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 9 关「压担」：担子里是斗笠。三片三格宽的灯荒，担子只有一回——压着不开，留到最后那格缺口
#   图（都在第 2 行）：
#          x: 0  1 … 5  6 … 8  9 10 …12 13 14 …16 17 18 19 20 …22 23 24 25
#     y=2:    S  o  o  o  o  o  .  .  .  o  .  .  .  o  .  .  .  o  o  .  o  o  o     o  P
#   灯道 5 盏（担子满，连击 5）→ 灯荒一 (6..8) → 一盏 → 灯荒二 (10..12) → 一盏 → 灯荒三 (14..16) → 两盏 (17,18)
#   → 一格缺口 (19) → 三盏 (20..22) → 一格水面 → 一盏 (24) → 水车。
#   三格宽的灯荒，斗笠放在头一格没用：第二格斗笠挡一下，第三格连击照样清零。老老实实用腿走，扣 9 步、连击清零。
#   过了三片灯荒收两盏，连击 2，到缺口跟前：跳不过去（对岸两格外，要 5）。开担把斗笠放在缺口上，跳上去拿了走过去，连击 2 不掉；
#   再收三盏连击 5，两格跳过水面。
#   坑（压担）：担子早在灯道末尾就满了，眼前就是灯荒——手一痒在灯荒上开了担，斗笠就白放了：
#     过了三片灯荒、两盏灯，到缺口跟前充不回来（灯荒一以后到缺口只有 4 盏灯），缺口只能踩，连击归零，三盏才 3，两格跳不过去。
#     在哪片灯荒上开都一样。三片都得压着。
#   时机：过了灯荒三，站在 (17,2)、(18,2) 放都行（收 8、9 盏灯时）。
g = Grid(26)
g.text(0, 2, "Sooooo")             # 0..5
g.text(6, 2, "...")               # 6..8：灯荒一
g.text(9, 2, "o")                 # 9
g.text(10, 2, "...")              # 10..12：灯荒二
g.text(13, 2, "o")                # 13
g.text(14, 2, "...")              # 14..16：灯荒三
g.text(17, 2, "oo")               # 17,18
g.put(19, 2, ".")                 # 19：缺口（开担）
g.text(20, 2, "ooo")              # 20..22
g.text(24, 2, "o")                # 24：两格跳
g.put(25, 2, "P")
extra = {"moves": 10, "wind": "南风", "for": "YV", "pedlar_item": "H", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_9.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_9.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_9", "压担", 3, g.w, g.spec(), extra, [
    "货郎·第 9 关「压担」：这一关担子里是斗笠。三片灯荒，担子只有一回。",
    "  三格宽的灯荒斗笠帮不上忙，用腿走。压着不开，留给最后那格缺口",
]))
