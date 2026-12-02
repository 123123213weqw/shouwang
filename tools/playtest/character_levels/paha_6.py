import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 6 关「浮子」：洲上两盏灯收进来，连击才够跳过水
#   图：
#          x: 0  1  2  3  4  5  6  7  8  9 10
#     y=0:       o  o                       洲上的两盏（离灯道末尾两格、两格多，跳不到）
#     y=2:    S  o  o  o  o     o  .  o  o  P      (5,2) 是水
#   灯道 4 盏（竿在第 3 盏就满了）。前头一格水，对岸那盏离灯道末尾两格，连击 5 才跳得过去；洲上两盏离灯道末尾两格、两格多，跳不到。
#   甩竿把洲上两盏收进来，连击 6，一步跳过水；过去还有两盏要收，水车那会儿还没开。
#   别拿竿去收对岸那盏：收是收得着，收了就没处落脚——人还在灯道末尾，连击 5 跳不到对岸的空格上（两格），回去又把连击丢了。
g = Grid(11)
g.text(3, 0, "oo")                 # 洲上的两盏
g.text(0, 2, "Soooo")              # 灯道 4 盏；(5,2) 是水
g.text(6, 2, "o.oo")               # 对岸那一盏、一格空地、两盏
g.put(10, 2, "P")
extra = {"moves": 2, "wind": "西风", "for": "paha", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_6.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_6.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_6", "浮子", 2, g.w, g.spec(), extra, [
    "钓叟·第 6 关「浮子」：隔空收两盏，连击不断。",
    "  过去以后还有灯要收，竿别拿去收对岸那一盏",
]))
