import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 小鼓手·第 1 关「起势」（教学）
#   被动：每点连击只加 0.14 格（别人 0.2）
#   技能：收满 5 盏灯充满，变出一枚莲蓬，落在玩家挑的、够得着的空格上
#   锁：灯道尽头的缺口到岛 2 格。连击 5 只跳 1.8 格，过不去；踩进缺口连击清零，更过不去。
#       莲蓬放在缺口上（1 格，够得着）→ 跳上去拿 → +3 → 连击 8 → 跳 2.22 格 → 到岛
#   教学关故意只留一种放法（收满 5 盏、站在灯道末尾、莲蓬放缺口）：先学会"收满了、站在够得着的地方、
#       把莲蓬放在有用的格子上"。什么时候放有多种选择，从第 2 关起（见 CHAPTER 里每章要求的 skill_ways）
g = Grid(13)
g.text(0, 2, "Sooooo")            # 起点 + 5 盏灯（收满 5 盏充满）
g.put(6, 2, ".")                  # 缺口：紧挨着灯道，到岛 2 格
g.text(8, 2, "oo")                # 岛
g.put(11, 2, "P")                 # 水车
extra = {"moves": 4, "wind": "西风", "for": "ikk", "solution": []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/ikk_1.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/ikk_1.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("ikk_1", "起势", 1, g.w, g.spec(), extra, [
    "======== 小鼓手·鼓点：连击涨得慢（每点 +0.14 格），鼓声里长出莲蓬。每关的锁都要放技能才解得开 ========",
    "ikk_1 起势（教学，只留一种放法）：收满 5 盏灯鼓就响了，变出一枚莲蓬。灯道尽头的缺口到岛 2 格，连击 5 只跳 1.8 格；",
    "  莲蓬放在缺口上（够得着）→ 拿了 +3 → 连击 8 → 跳两格到岛。什么时候放有多种选择，从第 2 关起",
]))
