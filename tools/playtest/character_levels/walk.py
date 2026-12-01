#!/usr/bin/env python3
"""本地按规矩走一条路线，不开游戏、不连服务器。画角色关时第一道闸。
   用法: walk.py <关卡名> <路线…>     路线每一步 "x,y"；放技能写 "skill:x,y"
   例: walk.py ikk_1 1,2 2,2 3,2 4,2 5,2 skill:6,2 6,2 8,2 9,2 11,2
   角色（每点连击加几格、充能几盏）按关卡名前缀自动认：ikk 小鼓手，其余按守夜人"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from check import check_skill

CHAR = {                               # 文件名前缀 → (每点连击加几格, 充能几盏, 技能是哪一种)
    "ikk": (0.14, 5, "lotus"),          # 小鼓手：莲蓬，连击清零
    "YV": (0.2, 5, "pedlar"),           # 货郎：关卡定的那件道具（读关卡里的 pedlar_item）
    "oye": (0.2, 5, "pole"),            # 船家少年：一篙到底
    "nohz": (0.2, 3, "net"),            # 渔娘：撒网
    "paha": (0.2, 3, "cane"),           # 钓叟：甩竿
}
name, route = sys.argv[1], sys.argv[2:]
per, cost, kind = CHAR.get(name.split("_")[0], (0.2, 4, "light"))
ns = {"__file__": os.path.join(HERE, name + ".py")}
src = open(ns["__file__"], encoding="utf-8").read()
for flag in ("final", "show"):
    src = src.replace('if len(sys.argv) > 1 and sys.argv[1] == "%s":' % flag, "if False:")
exec(compile(src, name, "exec"), ns)
wind = ns["extra"].get("wind", "西风")
item = ns["extra"].get("pedlar_item", "L")
ok = check_skill(ns["g"].spec(), wind, route, moves=ns["extra"].get("moves", 5), per=per, skill_cost=cost, kind=kind, item=item)
print(("✓ 走得通" if ok else "✗ 走不通") + "   （%s，风 %s）" % (" → ".join(route), wind))
sys.exit(0 if ok else 0)
