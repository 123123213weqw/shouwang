import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 10 关「隔水」：水那边的灯要连击 5 才跳得到——竿留到水边再甩
#      0         1         2       
#      0123456789012345678901234567
#    0                       TTTTTT
#    2 Soooo o..ooo o..ooo oP
#   三道一格宽的水。水边连击 3、4，甩一回竿才跳得过 2 格；水那边落地一盏灯，后面留两格空格把连击清掉，
#   再三盏灯正好又充满。六座木桩都在远处对岸（竿多远都够得着）：拿竿收的每一盏都得是木桩，
#   拿水那边的灯凑数，往后就少一座。每片空格跳过去只踩一下，水车紧挨着最后一盏灯。
#   风朝着南边吹（横着跳不受风），困难、非常困难两档的锁才和中等档一个样。
g = Grid(28)
g.text(22, 0, "TTTTTT")
g.text(0, 2, "Soooo o..ooo o..ooo oP")
extra = {'moves': 3, 'wind': '南风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_10.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_10.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_10", "隔水", 3, g.w, g.spec(), extra, [
    "钓叟·第 10 关「隔水」：水那边的灯要连击 5 才跳得到，竿留到水边再甩。",
    "  ",
]))
