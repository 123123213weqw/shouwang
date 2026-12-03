import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 货郎·第 13 关「翻山」：担子里是钓竿。翻过四片灯荒，木桩上的两盏灯在身后老远——钓竿得留到最后，站在头儿上往回甩
#   图：
#     y=0:    T T
#          x: 2 3
#     y=2:   S o o o o o  . . .  o  . . .  o  . . .  .  .  .  o  o
#          x: 0  1 … 5  6 … 8  9 10 …12 13 14 …16 17 …19 20 21
#     y=3:                                             .  .  P
#          x:                                        20 21 22
#   木桩 (2,0)(3,0) 上两盏灯，落不了脚，只有钓竿收得走。钓竿收的是"离主角最远的两盏"：
#     一路往前走，身后的木桩越来越远，可只要前头还有灯，站在灯荒上甩竿收的就是前头的灯（它们更远）——收走了也没用，木桩上的两盏还在。
#   四片灯荒 (6..8)(10..12)(14..16)(17..19)，头三片中间各一盏。翻过去收两盏 (20,21)，前头没有灯了，木桩上的两盏才是最远的。
#     开担把钓竿放在路边 (20,3) 或 (21,3)：跳下去拿（不扣步），两盏隔空收走。进水车。
#   坑：四片灯荒上钓竿都不能开——开了收的是前头 (21,2)(20,2) 两盏，木桩上的收不着；灯荒一以后只剩 4 盏灯，充不回来。
#   时机：站在 (20,2) 放 (20,3)（收 8 盏灯时，(21,2) 那盏回头再收），或者站在 (21,2) 放 (20,3)、(21,3)（收 9 盏灯时）。
#   风北风：往下跳到路边是顺风。
g = Grid(23)
g.text(2, 0, "TT")               # 木桩上的灯（在起点身后）
g.text(0, 2, "Sooooo")            # 0..5
g.text(6, 2, "...")               # 6..8：灯荒一
g.text(9, 2, "o")                 # 9
g.text(10, 2, "...")              # 10..12：灯荒二
g.text(13, 2, "o")                # 13
g.text(14, 2, "...")              # 14..16：灯荒三
g.text(17, 2, "...")              # 17..19：灯荒四
g.text(20, 2, "oo")               # 20,21
g.text(20, 3, "..")               # 20,21：开担的格子
g.put(22, 3, "P")
extra = {"moves": 13, "wind": "北风", "for": "YV", "pedlar_item": "A", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/YV_13.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/YV_13.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("YV_13", "翻山", 4, g.w, g.spec(), extra, [
    "货郎·第 13 关「翻山」：这一关担子里是钓竿。翻过三片灯荒，再回头收木桩上那两盏。",
    "  站得靠前甩竿，收的是前头的灯。走到头儿上再开担",
]))
