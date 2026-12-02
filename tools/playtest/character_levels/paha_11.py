import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 11 关「洲水」：洲要趁甩竿后连击高的时候上去，过水前再甩一回
#      0         1         2
#      012345678901234567890
#    0     oo TTTT     TT
#    2 Soooo...ooo o..ooo oP
#   六座木桩。头顶那对小洲要连击 5 以上才跳得上去：只有头一回甩完竿那会儿够，得趁着这时候上去收，
#   等连击清零再回头就上不去了。后面两道水同「隔水」：竿留到水边再甩，过了第二道就是水车。
#   风朝着西边吹：带风的档横着的锁会松，可从洲上斜着跳回灯道（省一步的那条路）要顺风才跳得到。
g = Grid(21)
g.text(4, 0, "oo TTTT     TT")
g.text(0, 2, "Soooo...ooo o..ooo oP")
extra = {'moves': 4, 'wind': '西风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_11.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_11.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_11", "洲水", 3, g.w, g.spec(), extra, [
    "钓叟·第 11 关「洲水」：洲要趁甩竿后连击高的时候上去，下来过水前再甩一回。",
    "  ",
]))
