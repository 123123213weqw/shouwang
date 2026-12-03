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


def sign(v):
    return (v > 0) - (v < 0)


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


## 六个角色的技能在本地怎么走（和 BoardSim.use_skill 一个规矩）：
##   lotus  小鼓手：把一枚莲蓬放在够得着的空格上，连击清零（拿了 +3）
##   pedlar 货郎：把关卡定的那件道具（item）放在够得着的空格上，连击不动
##   light  守夜人：放两盏灯（两次 skill:x,y 是一回充能），自己放的灯踩上去算收了一盏、不加连击、不充能
##   pole   船家少年：一篙撑到任意一格（距离不限），落地以前连击减半
##   net    渔娘：场上所有的灯朝主角挪一格（route 里写 "skill"）
##   cane   钓叟：收走两盏灯，哪两盏由玩家挑（两次 skill:x,y 是一回充能，x,y 是灯所在的格；木桩上的也收得走）
def check_skill(spec, wind, route, moves=5, per=0.2, skill_cost=99, kind="lotus", item="L", verbose=True):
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
    picks = 0                      # 这一回充能还剩几下没点（守夜人两盏、钓叟两盏）
    used_spring = set()
    pulls = 1                      # 渔娘：一回撒网挪几回（角色文件里 value = 1；真游戏 main.trigger_active_effect 里挪 int(value) 回）。捞网道具写死两回

    def reach():
        return 1.1 + per * min(combo, 10.0)

    def charge(n=1):
        nonlocal charges, picks
        if got < need:                                   # 水车开了以后收灯不再充
            charges = min(charges + n, skill_cost)
            if charges >= skill_cost:
                picks = 2 if kind in ("light", "cane") else 0

    def spend():                                        # 用掉这一回充能
        nonlocal charges, picks
        charges = 0
        picks = 0

    def collect(c):                                     # 隔空收走 c 上的灯
        nonlocal got, combo
        lamps.discard(c)
        cells[c] = "." if cells[c] != "T" else "x"       # 木桩上的灯收走了，木桩还在
        got += 1
        combo = min(combo + 1.0, 10.0)
        charge(2 if c in big else 1)

    big = {c for c, ch in cells.items() if ch in "Ob"}

    def pull_all():
        # 一回：离主角近的先挪；横竖两个方向里差得少先挪那一头（一样多先挪横的）。挪到主角脚下就算收了。
        # 这个方向的前一格是水面、木桩、或者已经有东西，就挪不动（换另一头试）
        for c in sorted(lamps, key=lambda c: (math.hypot(c[0] - pos[0], c[1] - pos[1]), c[1], c[0])):
            if c not in lamps:
                continue
            dx, dy = pos[0] - c[0], pos[1] - c[1]
            order = [(0, sign(dy)), (sign(dx), 0)] if abs(dx) > abs(dy) else [(sign(dx), 0), (0, sign(dy))]
            for sx, sy in order:
                if sx == 0 and sy == 0:
                    continue
                t = (c[0] + sx, c[1] + sy)
                if t == pos:
                    collect(c)
                    break
                if t not in cells or cells[t] in ("x", "T") or cells[t] != ".":
                    continue
                cells[t] = "O" if c in big else "o"           # 挪到普通格上就是一盏普通的灯（不再是木桩上的）
                cells[c] = "x" if cells[c] == "T" else "."     # 木桩上的灯挪走了，木桩还在
                lamps.discard(c)
                lamps.add(t)
                if c in big:
                    big.discard(c)
                    big.add(t)
                break

    def do_pull(times):
        for _ in range(times):
            pull_all()
        if verbose:
            print("      灯挪到了 %s" % " ".join("%d,%d" % c for c in sorted(lamps, key=lambda c: (c[1], c[0]))))

    by_pole = False
    for i, s in enumerate(route):
        if s.startswith("skill"):
            ready = charges >= skill_cost
            if kind == "net":
                legal = ready and s == "skill"
                if verbose:
                    print("%2d 步 撒网%s 充能 %d/%d%s" % (i + 1, "" if legal else "（没写对）", charges, skill_cost, "" if legal else "   ✗ 放不了"))
                if not legal:
                    return False
                spend()                               # 先清充能再撒网（真游戏 trigger_active_effect 的顺序）：挪进网里的灯照常充一格
                do_pull(pulls)
                continue
            if kind == "cane":
                if not s.startswith("skill:"):
                    if verbose: print("%2d 步 甩竿：得写 skill:x,y" % (i + 1))
                    return False
                x, y = (int(v) for v in s[6:].split(","))
                t = (x, y)
                legal = (charges >= skill_cost or picks > 0) and t in lamps
                if verbose:
                    print("%2d 步 甩竿→%-8s 充能 %d/%d 剩 %d 下%s" % (i + 1, s[6:], charges, skill_cost, picks, "" if legal else "   ✗ 收不了"))
                if not legal:
                    return False
                collect(t)
                picks -= 1
                if picks <= 0:
                    spend()
                continue
            if not s.startswith("skill:"):
                if verbose: print("%2d 步 放技能：得写 skill:x,y" % (i + 1))
                return False
            x, y = (int(v) for v in s[6:].split(","))
            t = (x, y)
            d = math.hypot(x - pos[0], y - pos[1])
            if kind == "pole":
                legal = charges >= skill_cost and t in cells and cells[t] not in ("x", "T") and not (cells[t] == "P" and got < need)
            else:
                legal = (charges >= skill_cost or picks > 0) and t not in lamps and cells.get(t) == "." and d <= reach() - MARGIN
            if verbose:
                print("%2d 步 放技能→%-8s 离 %5.2f 能落 %5.2f 充能 %d/%d%s" % (i + 1, s[6:], d, reach(), charges, skill_cost,
                                                                    "" if legal else "   ✗ 放不了"))
            if not legal:
                return False
            if kind == "lotus":
                cells[t] = "L"; spend(); combo = 0.0      # 小鼓手：连击先清零，再变出莲蓬（拿了 +3）
                continue
            if kind == "pedlar":
                cells[t] = item; spend()
                continue
            if kind == "light":
                cells[t] = "p"                            # 自己放的灯
                picks -= 1
                if picks <= 0: spend()
                continue
            # 船家少年：落地以前连击减半，然后和普通一跳一样落地（下面按普通一跳走一遍）
            combo = float(math.floor(combo / 2.0))
            spend()
            s = "%d,%d" % (x, y)
            by_pole = True                         # 这一跳是撑过去的，多远都行
        x, y = (int(v) for v in s.split(","))
        t = (x, y)
        d = math.hypot(dx := x - pos[0], dy := y - pos[1])
        rw = wreach(reach() + dash, dx, dy, w)
        legal = True if by_pole else d <= rw - MARGIN
        by_pole = False
        ch = cells.get(t)
        if verbose:
            print("%2d 步 %-8s %s 离 %5.2f 能跳 %5.2f 连击 %4.1f 充能 %d/%d 步 %2d 盾 %d%s" % (i + 1, s, ch, d, rw, combo, charges, skill_cost, moves, shields,
                                                                       "" if legal else "   ✗ 够不着（差 %.2f）" % (d - (rw - MARGIN))))
        if not legal or ch is None:
            return False
        if ch == "x":
            if verbose: print("   ✗ 这是墙，落不了脚")
            return False
        # 水车开了以后（收齐了灯），简单、中等、困难三档踩空格不算步、也不清连击（只有非常困难照算）。
        # 本检查器按中等档算：所以灯荒必须放在最后一盏灯前面，放在后面就不是锁了
        free_after = got >= need and ch == "P"
        costs = ch in (".", " ", "S") and shields == 0 and not free_after
        if costs and moves <= 0:
            if verbose: print("   ✗ 步数是 0，踩不了空格")
            return False
        pos = t
        dash = 0.0
        if ch in LAMPS and ch != "T":
            got += 1; combo = min(combo + 1.0, 10.0); lamps.discard(t); charge(2 if ch in "Ob" else 1)
        elif ch == "T":
            if verbose: print("   ✗ 木桩落不了脚")
            return False
        elif ch == "p":                                 # 自己放的灯：算收了一盏，不加连击、不充能
            got += 1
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
        elif ch == "A":                                 # 钓竿：收走离主角最远的两盏（一样远先上后下、先左后右）
            far = sorted(lamps, key=lambda c: (-math.hypot(c[0] - x, c[1] - y), c[1], c[0]))[:2]
            for c in far:
                collect(c)
            if verbose: print("      钓竿收走 %s" % ["%d,%d" % c for c in far])
        elif ch == "N":                                 # 捞网：所有的灯朝主角挪两回，一回一格
            do_pull(2)
        elif ch == "W":                                 # 水车：卷走身边两格以内的灯（木桩上的也算），一盏一盏都算收了
            near = sorted([c for c in lamps if math.hypot(c[0] - x, c[1] - y) <= 2.01], key=lambda c: (math.hypot(c[0] - x, c[1] - y), c[1], c[0]))
            for c in near:
                collect(c)
            if verbose: print("      水车卷走 %s" % ["%d,%d" % c for c in near])
        elif ch == "C":                                 # 铜钱：身边两格以内的空障碍让开
            for c in list(cells):
                if cells[c] == "x" and math.hypot(c[0] - x, c[1] - y) <= 2.01:
                    cells[c] = "."
        elif ch in (".", " ", "S"):
            if got >= need:
                pass                                    # 水车开了：踩空格不算步、不清连击
            elif shields > 0:
                shields -= 1                            # 斗笠：挡一下，步数、连击都不动
            else:
                moves -= 1
                if not keep: combo = 0.0
        cells[t] = "."
        if ch == "P" and got >= need:
            if verbose: print("第 %d 步进水车：过关（收到 %d/%d 盏，步数 %d）" % (i + 1, got, need, moves))
            return True
        if ch == "P":
            if verbose: print("   ✗ 水车还没开（收到 %d/%d 盏）" % (got, need))
            return False
    if verbose: print("没进水车：收到 %d/%d 盏，连击 %.1f，步数 %d" % (got, need, combo, moves))
    return False
