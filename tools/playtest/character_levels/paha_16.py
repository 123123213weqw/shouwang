import sys, json, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mk import *
from grid import Grid

# 钓叟·第 16 关「归舟」：留竿开头，三道水，木桩都在起点这一头，一回都不能甩错
#      0         1         2    
#      0123456789012345678901234
#    0 TTTT     TT
#    1        o
#    2 Sooo..o oo..ooo o..ooo oP
#   头三盏灯竿就满了，得留到坎前再甩（同「等口」）；坎上下来是两盏灯、两格空格、三盏灯，又到水边，
#   再来两道水，过了第三道就是水车。六座木桩全在起点头顶上：竿一回都不能空着甩、也不能甩早了。
#   风朝着南边吹（横着跳不受风）。
g = Grid(25)
g.text(0, 0, "TTTT     TT")
g.text(7, 1, "o")
g.text(0, 2, "Sooo..o oo..ooo o..ooo oP")
extra = {'moves': 5, 'wind': '南风', 'for': 'paha', 'solution': []}
if len(sys.argv) > 1 and sys.argv[1] == "final":
    extra["solution"] = json.load(open("builds/character_levels/paha_16.sol"))
    extra["skill_steps"] = json.load(open("builds/character_levels/paha_16.sk"))
if len(sys.argv) > 1 and sys.argv[1] == "show":
    print(g.show()); sys.exit()
print(entry("paha_16", "归舟", 4, g.w, g.spec(), extra, [
    "钓叟·第 16 关「归舟」：留竿、三道水，木桩都在起点这一头，一回都不能甩错。",
    "  ",
]))
