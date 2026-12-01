"""在本地把一条预设路线按 BoardSim 的规矩走一遍（不连服务器）。
   from check import check; check(spec, "西风", ["1,3", ...], moves=6)
   打印每一步：离多远、能跳多远（含风）、余量、连击、步数。走不通的那一步标 ✗"""
import math

WINDS = {"西风": (1, 0), "东风": (-1, 0), "北风": (0, 1), "南风": (0, -1)}
BONUS = PENALTY = 0.5
FLOOR = 1.0
MARGIN = 0.02
LAMPS = set("oOTb")
ITEMS = set("ULEHBCANW")


def reach(c):
    return 1.1 + 0.2 * min(c, 10.0)


def wreach(r, dx, dy, w):
    if w == (0, 0) or (dx == 0 and dy == 0):
        return r
    ln = math.hypot(dx, dy)
    along = (dx * w[0] + dy * w[1]) / (ln * math.hypot(*w))
    v = r + BONUS * along if along > 0 else r + PENALTY * along
    return max(v, FLOOR + MARGIN)


def check(spec, wind, route, moves=6, verbose=True):
    w = WINDS[wind]
    cells = {}
    for y, xs in spec.items():
        for x, ch in xs.items():
            cells[(x, y)] = ch
    lamps = {c for c, ch in cells.items() if ch in LAMPS}
    need = len(lamps)
    pos = next(c for c, ch in cells.items() if ch == "S")
    max_moves = moves
    combo, got, dash, shields, keep = 0.0, 0, 0.0, 0, False
    used_spring = set()
    ok = True
    for i, s in enumerate(route):
        x, y = (int(v) for v in s.split(","))
        t = (x, y)
        if t not in cells:
            print("第 %d 步 %s：这里没有格子" % (i + 1, s)); ok = False; break
        dx, dy = x - pos[0], y - pos[1]
        d = math.hypot(dx, dy)
        r = reach(combo) + dash
        rw = wreach(r, dx, dy, w)
        legal = d <= rw - MARGIN
        ch = cells[t]
        note = ""
        if ch in LAMPS: pass
        elif ch in ITEMS: pass
        elif ch == "s": pass
        elif ch == "P": pass
        elif ch in (".", "c", " ", "S"): pass
        if verbose:
            print("%2d 步 %-7s %s 离 %5.2f 能跳 %5.2f 连击 %4.1f 步 %2d%s%s" % (i + 1, s, ch, d, rw, combo, moves,
                "" if legal else "   ✗ 够不着（差 %.2f）" % (d - (rw - MARGIN)), note))
        if not legal:
            ok = False
            if verbose: print("   到此为止")
            break
        dash = 0.0
        pos = t
        if ch in LAMPS:
            got += 1; combo = min(combo + 1.0, 10.0)
        elif ch == "L":
            combo = min(combo + 3.0, 10.0)
        elif ch == "U":
            dash = 3.0
        elif ch == "H":
            shields += 1
        elif ch == "E":
            keep = True
        elif ch == "B":
            moves = min(moves + 3, max_moves + 3)
        elif ch == "s" and t not in used_spring:
            used_spring.add(t); moves += 2
        elif ch == "C":                      # 铜钱：身边两格以内的空障碍让开
            for c in list(cells):
                if cells[c] == "x" and math.hypot(c[0] - x, c[1] - y) <= 2.01:
                    cells[c] = "."
        elif ch == "A":
            far = sorted([c for c in lamps], key=lambda c: (-math.hypot(c[0] - x, c[1] - y), c[1], c[0]))[:2]
            for c in far:
                lamps.discard(c); got += 1; combo = min(combo + 1.0, 10.0)
            if verbose: print("      钓竿收走 %s" % ["%d,%d" % c for c in far])
        elif ch in (".", "c", " ", "S"):
            if shields > 0: shields -= 1
            else:
                moves -= 1
                if not keep: combo = 0.0
        if ch in LAMPS: lamps.discard(t)
        cells[t] = "."                      # 踩过的东西就没了
        if ch == "P" and got >= need:
            print("第 %d 步进水车：过关（收到 %d/%d 盏，步数 %d，连击 %.1f）" % (i + 1, got, need, moves, combo))
            return True
    print("没进水车：收到 %d/%d 盏，连击 %.1f，步数 %d%s" % (got, need, combo, moves, "" if ok else "（路线有跳不到的地方）"))
    return False


def check_skill(spec, wind, route, moves=5, per=0.2, skill_cost=99, verbose=True, need_charge=True):
    """和 check() 一样的规矩（道具也都认），多两样：每点连击加 per 格；route 里的 "skill:x,y" 是放技能（挑格子的技能，x,y 是目标格）。
       收一盏灯充一格，收满 skill_cost 格才能放。只认"挑格子的技能"（放一个东西到空格上）。
       小鼓手的莲蓬：放的那一刻连击清零，拿了 +3。need_charge=False 是守夜人那类不收灯充能的用法（预留）"""
    w = WINDS[wind]
    cells = {}
    for y, xs in spec.items():
        for x, ch in xs.items():
            cells[(x, y)] = ch
    lamps = {c for c, ch in cells.items() if ch in LAMPS}
    need = len(lamps)
    pos = next(c for c, ch in cells.items() if ch == "S")
    max_moves = moves
    combo, got, charges = 0.0, 0, 0
    dash, shields, keep = 0.0, 0, False
    used_spring = set()
    ok = True

    def reach():
        return 1.1 + per * min(combo, 10.0)

    def charge(n=1):
        nonlocal charges
        if got < need:                                   # 水车开了以后收灯不再充
            charges = min(charges + n, skill_cost)

    for i, s in enumerate(route):
        if s.startswith("skill:"):
            x, y = (int(v) for v in s[6:].split(","))
            t = (x, y)
            d = math.hypot(x - pos[0], y - pos[1])
            legal = charges >= skill_cost and t not in lamps and cells.get(t) in (".",) and d <= reach() - MARGIN
            if verbose:
                print("%2d 步 放技能→%-8s 离 %5.2f 能落 %5.2f 充能 %d/%d%s" % (i + 1, s[6:], d, reach(), charges, skill_cost, "" if legal else "   ✗ 放不了"))
            if not legal:
                return False
            cells[t] = "L"; charges = 0; combo = 0.0      # 小鼓手：连击先清零，再变出莲蓬（拿了 +3）
            continue
        x, y = (int(v) for v in s.split(","))
        t = (x, y)
        d = math.hypot(dx := x - pos[0], dy := y - pos[1])
        rw = wreach(reach() + dash, dx, dy, w)
        legal = d <= rw - MARGIN
        ch = cells.get(t)
        if verbose:
            print("%2d 步 %-8s %s 离 %5.2f 能跳 %5.2f 连击 %4.1f 充能 %d/%d 步 %2d 盾 %d%s" % (i + 1, s, ch, d, rw, combo, charges, skill_cost, moves, shields,
                                                                       "" if legal else "   ✗ 够不着（差 %.2f）" % (d - (rw - MARGIN))))
        if not legal or ch is None:
            return False
        pos = t
        dash = 0.0
        if ch in LAMPS:
            got += 1; combo = min(combo + 1.0, 10.0); lamps.discard(t); charge(2 if ch in "Ob" else 1)
        elif ch == "L":
            combo = min(combo + 3.0, 10.0)
        elif ch == "U":
            dash = 3.0
        elif ch == "H":
            shields += 1
        elif ch == "E":
            keep = True
        elif ch == "B":
            moves = min(moves + 3, max_moves + 3)
        elif ch == "s" and t not in used_spring:
            used_spring.add(t); moves += 2
        elif ch in (".", " ", "S"):
            if shields > 0:
                shields -= 1                                  # 斗笠：挡一下，步数、连击都不动
            else:
                moves -= 1
                if not keep: combo = 0.0
        cells[t] = "."
        if ch == "P" and got >= need:
            if verbose: print("第 %d 步进水车：过关（收到 %d/%d 盏，步数 %d）" % (i + 1, got, need, moves))
            return True
    if verbose: print("没进水车：收到 %d/%d 盏，连击 %.1f，步数 %d" % (got, need, combo, moves))
    return False
