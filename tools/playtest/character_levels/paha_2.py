import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 2 关「对岸」：隔水的两盏灯：人过不去，竿够得着
#   图：
#          x: 0  1  2  3  4  5
#     y=0:       o  o                       对岸的两盏（离灯道两格多，连击 3 跳不到）
#     y=2:    S  o  o  o  .  P
#   灯道 3 盏（到头网…竿满了）。对岸两盏离灯道两格、两格多，连击 3 跳不到；甩竿多远都够得着，两盏一起收走。
g = Grid(7)
g.text(2, 0, "oo")
g.text(0, 2, "Sooo.P")
extra = {"moves": 2, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_2.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_2.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_2", "对岸", 1, g.w, g.spec(), extra, [
    "钓叟·第 2 关「对岸」：隔水的灯，竿够得着。",
    "  ",
]))
