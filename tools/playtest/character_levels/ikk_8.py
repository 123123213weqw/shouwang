import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 小鼓手·第 8 关「鼓亭」：规矩关——更鼓。限时里放一回鼓，谜题轻
#   图：
#     y=1:                                                    o o P        (x = 16, 17, 18)
#     y=2:   S o o o o o  . .  o o o o o  .  o o
#            x 0 1 2 3 4 5  6 7  8 …  12   13 14 15
#   灯道 5 盏（鼓响）→ 灯荒 (6,2)(7,2)：踩 2 步，或者莲蓬放头一格省 1 步（后面 5 盏灯充得回来，放不放随你）
#   → 5 盏 → 空地 (13,2) → 两盏 → 逆风斜跳 (15,2)→(16,1) → 一盏 → 水车。
#   斜跳锁：踩空地过去连击 0，收两盏才 2 点；莲蓬带 3 点过去，5 点，够。鼓必须是满的。
#   时机：灯荒放（收 5 盏时）或握到空地放（收 10 盏时）：第一次放 2 种。
#   更鼓：每一步按想 3 秒走，走完要 19 到 20 步（57 到 60 秒）。写的是中等档的秒数，别的档按规矩缩放：简单 ×1.6、
#     困难 ×0.85、非常困难 ×0.7。给 86 秒：非常困难也有 60.2 秒，不磨蹭四档都过；磨蹭（每步想 6 秒）就不够
g = Grid(19)
g.text(0, 2, "Sooooo")             # 0..5 灯道
g.text(6, 2, "..")                 # 灯荒两格
g.text(8, 2, "ooooo")              # 8..12
g.put(13, 2, ".")                  # 斜跳锁的空地
g.text(14, 2, "oo")                # 14,15
g.text(16, 1, "oo")                # 斜跳落在 (16,1)
g.put(18, 1, "P")
extra = {"moves": 3, "wind": "南风", "for": "ikk", "solution": [],
         "twists": [{"drum": {"seconds": 86.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/ikk_8.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/ikk_8.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("ikk_8", "鼓亭", 2, g.w, g.spec(), extra, [
    "小鼓手·第 8 关「鼓亭」：更鼓响了，亭子里限时。",
    "  谜题不重：灯荒过去，一格空地、两盏灯、一步逆风斜跳。鼓是满的，别磨蹭",
]))
