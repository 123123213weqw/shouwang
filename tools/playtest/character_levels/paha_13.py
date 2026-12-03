import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 13 关「四水」：四道水，八座木桩，哪一回甩、甩在哪，得一路算到底
#      0         1         2         
#      012345678901234567890123456789
#    0  T T       T   T   T   T   T T
#    2 Soooo o..ooo o..ooo o..ooo oP
#   前三道水那边各是一盏灯、两格空格、三盏灯；第四道水过去就是水车。四片空格各踩一下。
#   每道水前竿要是满的、连击要是够的，差一样就过不去：要么竿留到水边甩，要么一满就甩、靠连击直接跳过水。
#   风朝着南边吹（横着跳不受风），困难、非常困难两档的锁才和中等档一个样。
g = Grid(30)
g.text(1, 0, "T T       T   T   T   T   T T")
g.text(0, 2, "Soooo o..ooo o..ooo o..ooo oP")
extra = {'moves': 4, 'wind': '南风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_13.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_13.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_13", "四水", 4, g.w, g.spec(), extra, [
    "钓叟·第 13 关「四水」：四道水，四回竿，步数只多一步。",
    "  ",
]))
