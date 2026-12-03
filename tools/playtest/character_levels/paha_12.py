import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 12 关「等口」：规矩关——追影（影子 20 秒后出发、4.5 秒踩一个脚印）。竿满了别急着甩，等连击清了、到坎前再甩
#      0         1       
#      012345678901234567
#    0  T T        T T
#    1        o
#    2 Sooo..o oo..ooo oP
#   头三盏灯竿就满了，可眼前是两格空格：这时候甩，加的连击踩空格就清掉了，到坎前（斜跳上那盏灯要连击 2）
#   竿是空的，过不去。把竿留住，走完空格、到坎前再甩。影子在后面追，等着也不能磨蹭：一回竿挑两下就占两步的工夫。
#   风朝着南边吹（横着跳不受风）。
g = Grid(18)
g.text(1, 0, "T T        T T")
g.text(7, 1, "o")
g.text(0, 2, "Sooo..o oo..ooo oP")
extra = {'moves': 4, 'wind': '南风', 'for': 'paha', 'solution': [], 'twists': [{'shadow': {'pace': 4.5, 'delay': 20.0}}]}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_12.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_12.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_12", "等口", 3, g.w, g.spec(), extra, [
    "钓叟·第 12 关「等口」：竿满了别急着甩，等连击清了、到坎前再甩；影子在后面追。",
    "  ",
]))
