#!/usr/bin/env python3
"""本地的穷举求解器和试玩者模型：照 tools/puzzle_solver.gd、scripts/board_sim.gd 翻译的，规矩一个样。
   画角色关的时侯先用它把一张图摸清楚——解不解得出、哪几步撒网能赢、试玩者栽几回——定稿还得拿到服务器上让
   真的求解器把关（两边要是对不上，以服务器为准）。
   用法（在工程根目录）：python3 tools/playtest/character_levels/model.py <关卡名> [选项…]
     tiers=normal            只量哪几档（默认四档；量的是「中等档搜出来的那条解法各档走不走得通」）
     model=0                 不量试玩者      extrace=1  把试玩者每一回怎么走的打出来      extail=40  每回路线打多长
     trace=1                 每个能赢的「第几次放、放时收了几盏」各打一条线        cap=3000000
     minmoves=0              不量最省几步
   打印的数字和服务器上 puzzles 的那几行一一对应（步数、钥匙、时机、对手、活路、试玩者）。"""
import ast
import math
import os
import subprocess
import sys
import textwrap
import time

HERE = os.path.dirname(os.path.abspath(__file__))
WINDS = {"西风": (1, 0), "东风": (-1, 0), "北风": (0, 1), "南风": (0, -1)}
NORMAL, CRUMBLE, BLOCKED, SPRING = 0, 1, 2, 3
LAMP, BIG, LOTUS, UMBRELLA, SHOE, HAT, BOX, WHEEL, COIN, CANE, NET = range(11)
MAP_THINGS = {"o": LAMP, "O": BIG, "U": UMBRELLA, "L": LOTUS, "E": SHOE, "H": HAT, "B": BOX, "A": CANE, "N": NET, "W": WHEEL, "C": COIN}
THING_NAMES = {LAMP: "灯", BIG: "大灯", LOTUS: "莲蓬", UMBRELLA: "纸伞", SHOE: "草鞋", HAT: "斗笠", BOX: "食盒", WHEEL: "水车", COIN: "铜钱", CANE: "钓竿", NET: "捞网"}
SKILL_NONE, SKILL_LIGHT, SKILL_LOTUS, SKILL_POLE, SKILL_NET, SKILL_CANE, SKILL_PEDLAR = range(7)
PICKS = {SKILL_LIGHT, SKILL_LOTUS, SKILL_POLE, SKILL_PEDLAR}
SKILL_NAMES = {SKILL_NONE: "无", SKILL_LIGHT: "点灯", SKILL_LOTUS: "变莲蓬", SKILL_POLE: "一篙到底", SKILL_NET: "撒网", SKILL_CANE: "收灯", SKILL_PEDLAR: "开担"}
CHARACTERS = {                           # 数值照 puzzle_solver.gd 的 CHARACTERS
    "": {"name": "守夜人", "per": 0.2, "skill": SKILL_NONE, "cost": 4},
    "default": {"name": "守夜人", "per": 0.2, "skill": SKILL_LIGHT, "cost": 4, "picks": 2},
    "ikk": {"name": "小鼓手", "per": 0.14, "skill": SKILL_LOTUS, "cost": 5},
    "oye": {"name": "船家少年", "per": 0.2, "skill": SKILL_POLE, "cost": 5},
    "nohz": {"name": "渔娘", "per": 0.2, "skill": SKILL_NET, "cost": 3, "pulls": 1},
    "paha": {"name": "钓叟", "per": 0.2, "skill": SKILL_CANE, "cost": 3, "picks": 2},
    "YV": {"name": "货郎", "per": 0.2, "skill": SKILL_PEDLAR, "cost": 5},
}
CHAPTER = {                              # 每一章的要求（puzzle_solver.gd 的 CHAPTER）
    1: {"alive_min": 0.15, "alive_max": 1.01, "bots": 0, "slack": 1, "skill_ways": 1},
    2: {"alive_min": 0.08, "alive_max": 0.80, "bots": 1, "slack": 2, "skill_ways": 2},
    3: {"alive_min": 0.0, "alive_max": 1.01, "bots": 1, "slack": 1, "fails_min": 3, "time_min": 240, "skill_ways": 2},
    4: {"alive_min": 0.0, "alive_max": 1.01, "bots": 2, "slack": 1, "fails_min": 3, "time_min": 300, "skill_ways": 2},
}
BOT_NAMES = ["最近灯", "最近的东西", "卡住才找道具"]
TIERS = [  # id, 名字, 跳得远多少, 步数加减, 带不带风, 水车开了以后踩空格扣不扣步
    ("easy", "简单", 0.7, 2, False, True), ("normal", "中等", 0.0, 0, False, True),
    ("hard", "困难", 0.0, -1, True, True), ("extreme", "非常困难", 0.0, -1, True, False),
]
# 试玩者的时间参数（秒），照 puzzle_solver.gd
EX_THINK, EX_JUMP, EX_KNOWN, EX_RETRY, EX_START, EX_LIMIT = 4.0, 1.0, 2.0, 8.0, 8.0, 400000
EX_SALIENT, EX_WALK_TRIES, EX_POLE_OPTIONS, EX_POLE_TRIES = 0.75, 2, 2, 6
EX_CANE_OPTIONS = 3                    # 钓叟：一个地方甩竿只挑跳不到的灯里最近的三盏（全试的话几十盏灯两两配对，几万种）
EX_CANE_EAGER = os.environ.get("EAGER", "1") == "1"   # 钓叟：竿满了、手边还有灯，先拿灯、再想甩竿（甩竿不占步，人会边走边甩）
EX_LIGHT_EAGER = os.environ.get("LEAGER", "1") == "1"  # 守夜人：充能满了、手边还有灯，也会想想先点一回（满了再收灯那一下白充）



MARGIN = 0.02
_LIMITS = {}                           # Sim.limit 的缓存


def sign(v):
    return (v > 0) - (v < 0)


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def wreach(r, dx, dy, wind, wb, wp, wf):
    """能跳多远，按风向算（顺风远、逆风近）。BoardGen.wind_reach"""
    if wind == (0, 0) or (dx, dy) == (0, 0):
        return r
    ln = math.hypot(dx, dy)
    along = (dx * wind[0] + dy * wind[1]) / ln
    v = r + wb * along if along > 0 else r + wp * along
    return max(v, wf + MARGIN) if wf > 0 else v


def ring(r):
    """离原点不超过 r（留了余量）的偏移（BoardSim._ring）"""
    out = []
    k = int(math.ceil(r))
    for x in range(-k, k + 1):
        for y in range(-k, k + 1):
            if (x or y) and math.hypot(x, y) <= r - MARGIN:
                out.append((x, y))
    return out


class Level:
    """关卡脚本（<角色>_<序号>.py）打印出来的那一条：字符画、步数、风、章节"""
    def __init__(self, name):
        f = os.path.join(HERE, name + ".py")
        out = subprocess.run([sys.executable, f], capture_output=True, text=True)
        if out.returncode != 0 or not out.stdout.strip():
            raise SystemExit("%s：脚本没打印出条目（%s）" % (name, out.stderr.strip().split("\n")[-1][:200]))
        t = ast.literal_eval(textwrap.dedent(out.stdout).strip().rstrip(","))
        while isinstance(t, tuple) and len(t) == 1:
            t = t[0]
        self.name, self.title, self.chapter, self.rows, self.extra = t[0], t[1], t[2], list(t[3]), t[6]
        self.cells, self.things, self.portal, self.start = {}, {}, None, None
        for y, row in enumerate(self.rows):
            for x, ch in enumerate(row):
                c = (x, y)
                if ch == ".":
                    self.cells[c] = NORMAL
                elif ch == "c":
                    self.cells[c] = CRUMBLE
                elif ch == "x":
                    self.cells[c] = BLOCKED
                elif ch == "s":
                    self.cells[c] = SPRING
                elif ch == "T":
                    self.cells[c] = BLOCKED
                    self.things[c] = LAMP
                elif ch == "b":
                    self.cells[c] = CRUMBLE
                    self.things[c] = LAMP
                elif ch == "P":
                    self.cells[c] = NORMAL
                    self.portal = c
                elif ch == "S":
                    self.cells[c] = NORMAL
                    self.start = c
                elif ch == " ":
                    pass
                elif ch in MAP_THINGS:
                    self.cells[c] = NORMAL
                    self.things[c] = MAP_THINGS[ch]
                else:
                    raise SystemExit("%s：字符画里有不认识的字 %r（第 %d 行）" % (name, ch, y + 1))
        self.need = sum(1 for k in self.things.values() if k in (LAMP, BIG))
        # 每一格周围 5 格以内的格子（按画出来的顺序）：available() 只查这些，不用把整张图扫一遍
        order = list(self.cells)
        self.near = {c: [(o, dist(c, o), o[0] - c[0], o[1] - c[1]) for o in order if o != c and dist(c, o) <= 5.0] for c in order}
        self.reach_lists = {}             # (档、连击、纸伞、站在哪一格) → 这时够得着的格子（Sim.reach_set 的缓存）
        self.who = name.split("_")[0]
        self.char = CHARACTERS.get(self.who, CHARACTERS[""])


class Sim:
    """一局的局面（board_sim.gd 的 BoardSim）。规矩一条条对着翻译；这里没有的（夜巡、更鼓、追影、手里的灯、脆格）画角色关用不着"""
    def __init__(self, level, tier, moves, wind, think=0.0):
        tid, _, add, _, windy, free = tier
        self.level = level
        self.cells = level.cells
        self.things = dict(level.things)
        self.pos = level.start
        self.back = (-99, -99)
        self.portal = level.portal
        self.need = level.need
        self.got = 0
        self.combo = 0.0
        self.dash = 0.0
        self.shields = 0
        self.keep = False
        self.moves = self.max_moves = moves
        self.base = 1.0 + 0.1 + add          # BoardGen.BASE_REACH 的 1.1 加上这一档多跳的
        self.per = float(level.char["per"])
        self.cap = 10.0
        self.skill = int(level.char["skill"])
        self.cost = int(level.char["cost"])
        self.charges = 0
        self.uses = 0
        self.pulls = int(level.char.get("pulls", 2))
        self.picks_total = int(level.char.get("picks", 1))   # 一回技能挑几下（钓叟收灯、守夜人点灯都是两下）
        self.picks_left = 0                                   # 正选到一半的时候还剩几下没挑；0 是没在选
        self.last_pick = None                                 # 这一回头一下挑的是哪一格（穷举时第二下只挑排在它后面的：两下不分先后）
        self.portal_free = free
        self.wind = WINDS.get(level.extra.get("wind", "西风"), (1, 0)) if windy else (0, 0)
        self.wb = self.wp = 0.5 if windy else 0.0
        self.wf = 1.0 if windy else 0.0
        self.springs = set()
        self.placed = set()
        self.finished = False
        self.won = False
        self.bot = 0
        self.steps = 0
        # 规矩「追影」（board_sim._tick_shadow）：每走一步算想了 think 秒，影子隔 shadow_pace 秒踩着一个脚印往前追，追上就是没过。
        # 只有带 think 的局面才有（试玩者、带规矩的重放）；找解法、量时机的局面 think 是 0，不算影子
        self.think = think
        self.shadow_pace = self.shadow_delay = 0.0
        self.shadow_path = []
        self.shadow_at = -1
        self.shadow_lost = False
        self._stood = level.start
        for tw in level.extra.get("twists", []):
            if "shadow" in tw and think > 0:
                self.shadow_pace = float(tw["shadow"]["pace"])
                self.shadow_delay = float(tw["shadow"]["delay"])

    def clone(self):
        c = Sim.__new__(Sim)
        c.__dict__ = self.__dict__.copy()   # cells、level 大家共用；灯和道具各人一份
        c.things = dict(self.things)
        c.springs = set(self.springs)
        c.placed = set(self.placed)
        c.shadow_path = list(self.shadow_path)
        return c

    def reach(self):
        return self.base + self.per * min(self.combo, self.cap) + self.dash

    def limit(self, dx, dy):
        """朝 (dx,dy) 这个方向最多能跳多远（留了余量）。一样的（档、连击、纸伞、方向）只算一回"""
        key = (self.base, self.per, self.wind, self.wb, self.wp, self.wf, self.combo, self.dash, dx, dy)
        lim = _LIMITS.get(key)
        if lim is None:
            lim = wreach(self.reach(), dx, dy, self.wind, self.wb, self.wp, self.wf) - MARGIN
            _LIMITS[key] = lim
        return lim

    def can_reach(self, a, b):
        return dist(a, b) <= self.limit(b[0] - a[0], b[1] - a[1])

    def portal_open(self):
        return self.got >= self.need

    def landable(self, t):
        return t in self.cells and self.cells[t] != BLOCKED

    def lamp_at(self, t):
        return self.things.get(t) in (LAMP, BIG)

    def spring_ready(self, t):
        return self.cells.get(t) == SPRING and t not in self.springs

    def step_free(self, t):
        if t in self.things or self.spring_ready(t):
            return True
        if t == self.portal and self.portal_open():
            return True
        return self.portal_free and self.portal_open()

    def reach_set(self):
        """现在够得着的格子（没留刚离开那一格的例外）"""
        key = (self.base, self.per, self.wind, self.wb, self.wp, self.wf, self.pos, self.combo, self.dash)
        rs = self.level.reach_lists.get(key)
        if rs is None:
            r = self.reach()
            rs = frozenset(o for o, d, dx, dy in self.level.near[self.pos]
                           if d <= wreach(r, dx, dy, self.wind, self.wb, self.wp, self.wf) - MARGIN)
            self.level.reach_lists[key] = rs
        return rs

    def available(self):
        out = []
        low = self.moves <= 0
        closed = self.portal if not self.portal_open() else None
        cells, back, rs = self.cells, self.back, self.reach_set()
        for c, _d, _dx, _dy in self.level.near[self.pos]:
            if cells[c] == BLOCKED or c == closed:
                continue
            if c != back and c not in rs:       # 刚离开的格子总能跳回去
                continue
            if low and not self.step_free(c):
                continue
            out.append(c)
        if self.shadow_pace > 0 and self.shadow_path:
            out = self._avoid_shadow(out)
        return out

    def _charge(self, kind=LAMP):
        if self.skill == SKILL_NONE or self.portal_open():
            return
        self.charges = min(self.charges + (2 if kind == BIG else 1), max(self.cost, 1))

    def _collect_lamp(self, u):
        if u not in self.things:
            return
        kind = self.things.pop(u)
        self.got += 1
        if u in self.placed:
            self.placed.discard(u)
        else:
            self.combo = min(self.combo + 1.0, self.cap)
            self._charge(kind)

    def _farthest(self):
        best, bd = (-99, -99), -1.0
        for u, k in self.things.items():
            if k not in (LAMP, BIG):
                continue
            d = dist(u, self.pos)
            if d > bd or (d == bd and (u[1] < best[1] or (u[1] == best[1] and u[0] < best[0]))):
                best, bd = u, d
        return best

    def _pull_step(self, u):
        d = (u[0] - self.pos[0], u[1] - self.pos[1])
        dx, dy = sign(d[0]), sign(d[1])
        order = [(dx, 0), (0, dy)] if not abs(d[0]) > abs(d[1]) else [(0, dy), (dx, 0)]   # 差得少先挪那一头，一样多先横着
        for sx, sy in order:
            if sx == 0 and sy == 0:
                continue
            t = (u[0] - sx, u[1] - sy)
            if t not in self.cells:
                continue
            if t != self.pos and (not self.landable(t) or t in self.things or t == self.portal):
                continue
            return t
        return (-99, -99)

    def pull(self):
        """撒网的一回：所有的灯朝主角挪一格，近的先挪；挪到主角脚下的马上算收了"""
        order = sorted((u for u, k in self.things.items() if k in (LAMP, BIG)),
                       key=lambda u: (dist(u, self.pos), u[1], u[0]))
        for u in order:
            if u not in self.things:
                continue
            to = self._pull_step(u)
            if to[0] < -90:
                continue
            kind = self.things.pop(u)
            mine = u in self.placed
            self.placed.discard(u)
            if to == self.pos:
                self.got += 1
                if not mine:
                    self.combo = min(self.combo + 1.0, self.cap)
                    self._charge(kind)
            else:
                self.things[to] = kind
                if mine:
                    self.placed.add(to)

    def _take(self, t):
        kind = self.things.pop(t)
        if t in self.placed:                # 自己放的灯：算收了一盏，不加连击、不充能
            self.placed.discard(t)
            self.got += 1
            return
        if kind in (LAMP, BIG):
            self.got += 1
            self.combo = min(self.combo + 1.0, self.cap)
        elif kind == LOTUS:
            self.combo = min(self.combo + 3.0, self.cap)
        elif kind == SHOE:
            self.keep = True
        elif kind == UMBRELLA:
            self.dash = 3.0
        elif kind == HAT:
            self.shields += 1
        elif kind == BOX:
            self.moves = min(self.moves + 3, self.max_moves + 3)
        elif kind == WHEEL:
            for u in [u for u, k in self.things.items() if k in (LAMP, BIG) and dist(u, t) <= 2.01]:
                self._collect_lamp(u)
        elif kind == CANE:
            for _ in range(2):
                far = self._farthest()
                if far[0] < -90:
                    break
                self._collect_lamp(far)
        elif kind == NET:
            for _ in range(2):
                self.pull()
        elif kind == COIN:                  # 铜钱：身边两格以内的空障碍让开
            self.cells = dict(self.cells)
            for c in self.cells:
                if self.cells[c] == BLOCKED and c not in self.things and dist(c, self.pos) <= 2.01:
                    self.cells[c] = NORMAL
        if kind in (LAMP, BIG):
            self._charge(kind)

    # ---- 技能。钓叟收灯、守夜人点灯一回挑两下（角色文件里 value = 2）：按一下进"选目标"，挑一下、两下都行，
    #      人一走开就算用过了（真游戏 aim_cancel）；选完了才清充能（_finish_aim）——挑进来的灯照常充一格，再一起清掉。
    #      别的技能一回一下：撒网按下就清充能再撒（挪进网里的灯照常充一格）；一篙确认那一下充能就没了，落地收到那盏灯再充一格
    def skill_ready(self):
        """充满了一回、还没开始放"""
        return self.skill != SKILL_NONE and self.cost > 0 and self.charges >= self.cost and self.picks_left == 0

    def skill_active(self):
        """这会儿能放技能：充满了，或者正选到一半（手里还剩一下没挑）"""
        return self.picks_left > 0 or self.skill_ready()

    def picks_tile(self):
        return self.skill in PICKS or self.skill == SKILL_CANE

    def skill_targets(self):
        """现在能对哪些格子放：钓叟是场上还亮着的灯（木桩上的也算）；点灯是够得着的空格"""
        out = []
        if not self.skill_active() or not self.picks_tile():
            return out
        if self.skill == SKILL_CANE:
            return [c for c, k in self.things.items() if k in (LAMP, BIG)]
        for c in self.cells:
            if c == self.pos or not self.landable(c):
                continue
            if c == self.portal and not self.portal_open():
                continue
            if c not in self.things and c != self.portal and dist(c, self.pos) <= self.reach() - MARGIN:
                out.append(c)
        return out

    def _finish_skill(self):
        self.picks_left = 0
        self.charges = 0

    def land(self, t):
        if self.picks_left > 0:
            self._finish_skill()            # 选到一半就走开了：选过的那几盏已经收了，充能照"用过了"算
        self.steps += 1
        self.back = self.pos
        self._stood = self.pos             # 想这一步的时侯站的地方（影子追到这一格、人还没起跳，就是被追上了）
        self.pos = t
        if self.shadow_pace > 0:
            self.shadow_path.append(t)
        self.dash = 0.0
        if t == self.portal and self.portal_open():
            self.finished = self.won = True
            return
        if t in self.things:
            self._take(t)
        elif self.spring_ready(t):
            self.springs.add(t)
            self.moves = min(self.moves + 2, self.max_moves + 2)
        elif not (self.portal_open() and self.portal_free):
            if self.shields > 0:
                self.shields -= 1
            else:
                self.moves = max(self.moves - 1, 0)
                self.combo = 0.0
        self._tick()
        if not self.finished and not self.available() and not self.skill_way_out():
            self.finished = True
            self.won = False

    def _tick(self):
        """走一步、放一回技能之后时间往前走了一截（board_sim._tick）：这儿只算了追影"""
        if self.finished or self.shadow_pace <= 0 or self.think <= 0 or not self.shadow_path:
            return
        now = self.steps * self.think
        was = self.shadow_at
        t = now - self.shadow_delay
        idx = -1 if now < self.shadow_delay + self.shadow_pace else min(int(math.floor(t / self.shadow_pace + 0.000001)) - 1, len(self.shadow_path) - 1)
        self.shadow_at = max(idx, was)
        for i in range(was + 1, self.shadow_at + 1):
            if self.shadow_path[i] == self._stood and self.shadow_delay + (i + 1) * self.shadow_pace < now:
                self.shadow_lost = self.finished = True
                self.won = False
                return
        if self.shadow_at >= 0 and self.shadow_path[self.shadow_at] == self.pos:
            self.shadow_lost = self.finished = True
            self.won = False

    def _avoid_shadow(self, av):
        """有影子的时侯不往它身上撞（board_sim._avoid_shadow）：落在这一格、站着想下一步的那段时间，只要和影子待在这一格有重叠，这一格就不去"""
        t_now = self.steps * self.think
        land_at, leave_at, out = t_now + self.think, t_now + 2.0 * self.think, []
        for c in av:
            for j in range(self.shadow_at, len(self.shadow_path)):
                if self.shadow_path[j] != c:
                    continue
                arrives = self.shadow_delay + (j + 1) * self.shadow_pace
                leaves = self.shadow_delay + (j + 2) * self.shadow_pace if j + 1 < len(self.shadow_path) else 1e18
                if arrives < leave_at and leaves >= land_at:
                    c = None
                break
            if c is not None:
                out.append(c)
        return out

    def skill_way_out(self):
        """技能充满了、放了马上就有路：不算走不动（board_sim._skill_way_out）"""
        if not self.skill_active():
            return False
        if self.skill == SKILL_NET:
            c = self.clone()
            c.pull()
            return (c.finished and c.won) or (not c.finished and bool(c.available()))
        if not self.picks_tile():
            return False
        if self.skill == SKILL_POLE:
            return True
        if self.skill == SKILL_CANE:
            # 收灯人不动，可一回能挑两下，连击多一点也许就够得着了：只要还有灯可挑就不算走不动
            return bool(self.skill_targets())
        return bool(self.skill_targets())

    def use_skill(self, to=None):
        if not self.skill_active():
            return False
        if self.picks_tile() and to not in self.skill_targets():
            return False
        if self.picks_left == 0:
            self.picks_left = self.picks_total          # 开始一回：头一下算"第几次放"
            self.uses += 1
            self.last_pick = to
        self.picks_left -= 1
        if self.skill == SKILL_POLE:
            self.charges = 0
            self.combo = float(math.floor(self.combo / 2.0))
            self.picks_left = 0
            self.last_pick = None
            self.land(to)
            return True
        if self.skill == SKILL_NET:
            self.charges = 0                            # 充能先清、再撒网：挪进网里的灯照常充一格
            for _ in range(self.pulls):
                self.pull()
        elif self.skill == SKILL_CANE:
            self._collect_lamp(to)                      # 隔空收走：和踩上去收一个样（加连击、充一格）
        elif self.skill == SKILL_LIGHT:
            self.things[to] = LAMP                      # 点出来的灯就是一盏普通的灯（真游戏不记成"自己放的"）
        elif self.skill == SKILL_LOTUS:
            self.things[to] = LOTUS
            self.combo = 0.0
        elif self.skill == SKILL_PEDLAR:
            self.things[to] = MAP_THINGS[self.level.extra.get("pedlar_item", "L")]
        if self.picks_left == 0 and self.skill != SKILL_NET:
            self.charges = 0                            # 选完了才清充能（撒网不是：它按下就清过了，挪进网里的灯充的那一格要留下）
        if self.picks_left == 0:
            self.last_pick = None
        self.steps += 1                 # 原地放的技能也占一步的工夫：影子照追（真游戏里影子是实时走的，选目标的时侯不停）
        self._tick()
        if not self.finished and not self.available() and not self.skill_way_out():
            self.finished = True
            self.won = False
        return True

    def key(self):
        """局面的指纹（puzzle_solver._key）：不含步数"""
        ks = sorted(self.things.items())
        return (int(self.combo), self.pos, self.shields, self.back, 1 if self.dash > 0 else 0, 1 if self.keep else 0,
                self.charges, self.uses, self.picks_left, self.last_pick, tuple(ks), tuple(sorted(self.placed)), tuple(sorted(self.springs)))

    def replay(self, line):
        """照一条解法走（"x,y" 跳格子；"skill" 原地放；"skill:x,y" 把技能放到那一格）。返回 (过了没, 卡在第几步)"""
        for i, st in enumerate(line):
            if self.finished:
                return False, i
            if st == "skill":
                if not self.use_skill():
                    return False, i
                continue
            if st.startswith("skill:"):
                if not self.use_skill(tuple(int(v) for v in st[6:].split(","))):
                    return False, i
                continue
            t = tuple(int(v) for v in st.split(","))
            if t not in self.available():
                return False, i
            self.land(t)
        return self.finished and self.won, len(line)

    # ---- 三台"不动脑"的机器人（board_sim.next_move）
    def next_move(self):
        av = self.available()
        if self.portal_open():
            if self.portal in av:
                return self.portal
            return self._step_toward([self.portal], av)
        lamps = [t for t in av if self.lamp_at(t)]
        items = [t for t in av if t in self.things and not self.lamp_at(t) or (t not in self.things and self.spring_ready(t) and self.moves * 2 <= self.max_moves)]
        if lamps:
            def key(t):
                return (dist(t, self.pos), dist(t, self.portal))
            best = min(lamps, key=key)
            bk = key(best)
            if self.bot == 1:
                for t in items:
                    d = dist(t, self.pos)
                    if d < bk[0]:
                        best, bk = t, (d, bk[1])
            return best
        if items:
            return min(items, key=lambda t: dist(t, self.pos))
        if self.bot == 2:
            targets = [t for t, k in self.things.items() if k not in (LAMP, BIG)]
        else:
            targets = []
        if not targets:
            targets = [t for t, k in self.things.items() if k in (LAMP, BIG)]
        if not targets:
            return self.pos
        return self._step_toward(targets, av)

    def _step_toward(self, targets, av):
        best_first, best_cost, best_len = self.pos, 99999, 99999
        far, near = ring(self.reach()), [(-1, 0), (1, 0), (0, -1), (0, 1)]
        keep_far = self.portal_open() and self.portal_free
        for attempt in range(2):
            found = False
            for first in av:
                queue = [(first, 0 if self.step_free(first) else 1, 1)]
                seen = {first}
                head = 0
                while head < len(queue):
                    t, cost, steps = queue[head]
                    head += 1
                    if t in targets:
                        if cost < best_cost or (cost == best_cost and steps < best_len):
                            best_cost, best_len, best_first = cost, steps, first
                        found = True
                        break
                    nbrs = far if (keep_far or (attempt == 1 and steps == 1)) else near
                    for d in nbrs:
                        n = (t[0] + d[0], t[1] + d[1])
                        if n == self.pos or n in seen or not self.landable(n):
                            continue
                        if n == self.portal and not self.portal_open():
                            continue
                        if not self.can_reach(t, n):
                            continue
                        seen.add(n)
                        queue.append((n, cost + (0 if self.step_free(n) else 1), steps + 1))
            if found:
                break
        return best_first

    def run(self, limit=500):
        while not self.finished and self.steps < limit:
            before = self.steps
            t = self.next_move()
            if t == self.pos:
                if self.steps != before:
                    continue
                self.finished = True
                break
            self.land(t)
        return self.won


# ---------------------------------------------------------------- 搜解法（puzzle_solver._search）
class Solver:
    def __init__(self, cap=3000000):
        self.cap = cap
        self.ring_cache = {}
        self.pruned = 0

    def solve(self, s, cap=None):
        """从 s 往下搜一条能赢的走法：["x,y", …,"skill", …]；搜不出返回 None"""
        self.memo = {}
        self.states = 0
        self.cap_now = cap or self.cap
        self.capped = False
        self.line = []
        self.skills_from_end = []
        won = s.won if s.finished else self._search(s)
        line = list(self.line)
        skills = sorted(len(line) - k for k in self.skills_from_end)
        return {"won": won, "line": line, "skills": skills, "states": self.states, "capped": self.capped}

    def _search(self, s):
        self.states += 1
        if self.states > self.cap_now:
            self.capped = True
            return False
        if s.finished:
            return s.won
        key = s.key()
        if key in self.memo and self.memo[key] >= s.moves:
            return False
        self.memo[key] = s.moves
        av = s.available()
        if not av and not s.skill_active():
            return False
        if self.dead(s):
            self.pruned += 1
            return False
        rank = {}
        for t in av:
            if s.portal_open():
                rank[t] = dist(t, s.portal)
            elif t in s.things:
                rank[t] = dist(t, s.pos)
            else:
                rank[t] = 1000.0 + min(dist(t, g) for g in s.things)
        av.sort(key=lambda t: rank[t])
        for t in av:
            c = s.clone()
            c.land(t)
            if self._search(c):
                self.line.insert(0, "%d,%d" % t)
                return True
        if s.skill_active():
            if s.picks_tile():
                for t in self.pick_options(s):
                    c = s.clone()
                    c.use_skill(t)
                    if self._search(c):
                        self.line.insert(0, "skill:%d,%d" % t)
                        self.skills_from_end.append(len(self.line))
                        return True
            elif s.skill_ready():
                c = s.clone()
                c.use_skill()
                if self._search(c):
                    self.line.insert(0, "skill:%d,%d" % s.pos)   # 不挑格子的技能记放的时候站的那一格（和服务器一个记法）
                    self.skills_from_end.append(len(self.line))
                    return True
        return False

    def min_moves(self, level, tier, budget):
        for m in range(budget + 1):
            res = self.solve(Sim(level, tier, m, None))
            if res["capped"]:
                return -2
            if res["won"]:
                return m
        return -1

    # ---- 试玩者和"死局面"公用的几段（puzzle_solver 里同名的函数）
    @staticmethod
    def substantive(s, t):
        return s.lamp_at(t) or t in s.things or s.spring_ready(t) or (t == s.portal and s.portal_open())

    @staticmethod
    def targets_of(s):
        if s.portal_open():
            return [s.portal]
        out = list(s.things.keys()) + [c for c in s.cells if s.spring_ready(c)]
        return out or [s.portal]

    def walk_static(self, s, targets, limit, use_back=True):
        """踩着空格走的找路：只在格子图上走。返回 {目标: [第一步, 踩几个空格]}"""
        want = set(targets)
        if not want:
            return {}
        starts = [t for t in s.available() if not self.substantive(s, t) and (use_back or dist(t, s.pos) <= 1.5)]
        b = s.back
        if use_back and b[0] > -90 and b in s.cells and s.cells[b] != BLOCKED and b != s.pos and b not in s.things \
                and not s.spring_ready(b) and b not in starts:
            starts.append(b)
        if not starts:
            return {}
        starts.sort(key=lambda t: dist(t, s.pos))
        step_reach = s.base
        if s.keep or s.shields > 0 or (s.portal_open() and s.portal_free):
            step_reach = max(step_reach, s.reach())
        step_reach += max(s.wb, s.wp)
        rk = int(round(step_reach * 100))
        if rk not in self.ring_cache:
            self.ring_cache[rk] = ring(step_reach)
        offsets = self.ring_cache[rk]
        out, queue, seen, head = {}, [], set(), 0
        for f in starts:
            seen.add(f)
            queue.append((f, f, 1))
        while head < len(queue):
            u, first, st = queue[head]
            head += 1
            for dx, dy in offsets:
                v = (u[0] + dx, u[1] + dy)
                if v == s.pos or v not in s.cells or s.cells[v] == BLOCKED:
                    continue
                if v in want:
                    out[v] = [first, st]
                    want.discard(v)
                    if not want:
                        return out
                    continue
                if self.substantive(s, v) or v == s.portal:
                    continue
                if st >= limit or v in seen:
                    continue
                seen.add(v)
                queue.append((v, first, st + 1))
        return out

    def dead(self, s):
        """死局面：眼前一样东西都够不着，踩着空格一路走也摸不到任何东西。技能充满了就不算"""
        av = s.available()
        for t in av:
            if self.substantive(s, t):
                return False
        if s.portal_open() and s.portal in av:
            return False
        if s.skill_active() and (not s.picks_tile() or s.skill_targets()):
            if not self.cane_short(s):
                return False
        return not self.walk_static(s, self.targets_of(s), 999) or self.cane_short(s)

    # ---- 试玩者（puzzle_solver._human_order 那一段）
    def skill_plans(self, s, seen):
        out = []
        if not s.skill_active():
            return out
        if not s.picks_tile():
            return [{"skill": s.pos}]
        if s.skill == SKILL_CANE:
            # 钓叟：人会想收跳不到的灯——木桩上的、洲上的、水那边的，近的先；够得着的灯走过去拿就是了
            # 木桩彼此没差别（竿多远都够得着），最近的算一座就够了；一个地方一共只挑最近的三盏（EX_CANE_OPTIONS），三盏里没有该挑的，人就想不到
            far = self.stuck_lamps(s)
            dk = lambda t: (dist(t, s.pos), t[1], t[0])          # 距离一样：上头的、左边的先（和服务器一个样）
            stumps = sorted((t for t in far if not s.landable(t)), key=dk)
            near = stumps[:1] + sorted((t for t in far if s.landable(t)), key=dk)[:EX_CANE_OPTIONS - 1]
            near.sort(key=(lambda t: (0 if not s.landable(t) else 1,) + dk(t)) if s.picks_left > 0 else dk)
            return [{"skill": t} for t in near]
        targets = s.skill_targets()
        if not targets:
            return out
        chosen = []
        for f in self.walk_plans(s, seen):
            if f in targets and f not in chosen:
                chosen.append(f)
        if not chosen:
            goals = self.targets_of(s)
            chosen = sorted(targets, key=lambda t: min(dist(t, g) for g in goals))
        return [{"skill": t} for t in chosen]

    def walk_plans(self, s, seen):
        targets = []
        for c, k in s.things.items():
            if k in (LAMP, BIG) or c not in seen:
                targets.append(c)
        targets += [c for c in s.cells if s.spring_ready(c)]
        if s.portal_open():
            targets.append(s.portal)
        limit = s.moves + (1 if s.shields > 0 else 0) + 2
        m = self.walk_static(s, targets, limit)
        best = {}
        for g, (first, st) in m.items():
            if first not in best or st < best[first][0]:
                best[first] = [st, dist(first, s.pos)]
        out = sorted(best.keys(), key=lambda f: (best[f][0], best[f][1]))
        return out[:3]

    def human_order(self, s, seen):
        out, here_items = [], []
        av = s.available()
        if s.portal_open() and s.portal in av:
            out.append(s.portal)
        aiming = self.skill_plans(s, seen) if s.picks_left > 0 else []   # 正选到一半：手里还握着一下没放，先想它（走开就算用过了）
        lamps = [t for t in av if t != s.portal and s.lamp_at(t)]
        items = [t for t in av if t != s.portal and not s.lamp_at(t) and self.substantive(s, t)]
        here_items = [t for t in items if not s.spring_ready(t)]
        if not lamps and not items:
            out += aiming
            if s.picks_left == 0:
                out += self.skill_plans(s, seen)
            out += self.walk_plans(s, seen)
            return out
        lamps.sort(key=lambda t: dist(t, s.pos))
        items.sort(key=lambda t: dist(t, s.pos))
        if lamps:
            d0 = dist(lamps[0], s.pos)
            out += [l for l in lamps if dist(l, s.pos) <= d0 + EX_SALIENT]
        if items:
            d1 = dist(items[0], s.pos)
            out += [t for t in items if dist(t, s.pos) <= d1 + EX_SALIENT]
        goals = self.targets_of(s)
        best_d = {t: min((dist(t, g) for g in goals if g != t), default=1e9) for t in out}
        out.sort(key=lambda t: (dist(t, s.pos), 0 if s.lamp_at(t) else 1, best_d[t]))
        out = aiming + out
        if EX_CANE_EAGER and s.picks_left == 0 and s.skill == SKILL_CANE and s.skill_ready() and out:
            out += self.skill_plans(s, seen)      # 钓叟：竿满了、场上有走不到的灯，手边的灯拿下就顺手甩一下（排在灯后头）
        if EX_LIGHT_EAGER and s.picks_left == 0 and s.skill == SKILL_LIGHT and s.skill_ready() and out:
            out += self.skill_plans(s, seen)      # 守夜人：充能满了、手边还有灯，也可能先点一回（排在灯后头）
        out.append("@seen")
        out += here_items
        return out

    def hopeless(self, s):
        if self.cane_short(s):                    # 钓叟：剩下的木桩比往后还能挑的几下还多，这盘输了，人看得出来
            return True
        return all(isinstance(o, str) for o in self.human_order(s, []))

    def ex_node(self, s, seen):
        raw = self.human_order(s, seen)
        opts, walking, solid = [], False, 0
        for o in raw:
            if isinstance(o, str):
                if o == "@walk":
                    walking = True
                continue
            opts.append(o)
            solid += 0 if walking else 1
        now_seen = list(seen)
        k = max((i for i, o in enumerate(raw) if isinstance(o, str)), default=-1)
        for o in raw[k + 1:]:
            if not isinstance(o, str) and o not in now_seen:
                now_seen.append(o)
        real = len(opts) >= 2 and solid >= 1
        return {"sim": s, "opts": opts, "next": 0, "real": real, "seen": now_seen}

    @staticmethod
    def has_more_moves(n):
        s = n["sim"]
        return any(not isinstance(o, dict) and (s.things.get(o) == BOX or s.spring_ready(o)) for o in n["opts"][n["next"]:])

    def explore(self, level, tier, budget, smart, trace=False, tail=6):
        """让试玩者打一关：不背解法、会记路。返回过没过、栽了几回、用了多少秒"""
        s = Sim(level, tier, budget, None, EX_THINK)
        nodes = [self.ex_node(s, [])]
        attempts, t, known, fresh, path, descend, guard = 0, EX_START, 0, 0, [], False, 0
        name = lambda o: "竿(%d,%d)" % o["skill"] if isinstance(o, dict) else "(%d,%d)" % o
        while True:
            guard += 1
            if guard > EX_LIMIT:
                return {"found": False, "attempts": attempts, "time": t, "why": "试了 %d 步还没过，当它放弃了" % guard}
            top = nodes[-1]
            if top["next"] >= len(top["opts"]):
                nodes.pop()
                descend = False
                if not nodes:
                    return {"found": False, "attempts": attempts, "time": t, "why": "它看得出的走法都试过了还没过"}
                continue
            if not descend:
                known, fresh = len(nodes) - 1, 0
            cell = top["opts"][top["next"]]
            top["next"] += 1
            fresh += 1
            c = top["sim"].clone()
            c.use_skill(cell["skill"]) if isinstance(cell, dict) else c.land(cell)
            path.append(cell)
            if trace:
                opts = " ".join(name(o) + ("*" if o == cell else "") for o in top["opts"][top["next"] - 1:top["next"] + 2])
                print("         (%d,%d)[连击 %.0f 步 %d] → %s  候选 %s" % (top["sim"].pos + (top["sim"].combo, top["sim"].moves, name(cell), opts)))
            if c.finished and c.won:
                attempts += 1
                t += known * EX_KNOWN + fresh * (EX_THINK + EX_JUMP)
                if trace:
                    print("      第 %d 回：过关，%d 步（走过 %d、新走 %d）" % (attempts, len(path), known, fresh))
                return {"found": True, "attempts": attempts, "time": t, "why": "", "line": path}
            if c.finished or self.hopeless(c):
                attempts += 1
                t += EX_RETRY + known * EX_KNOWN + fresh * (EX_THINK + EX_JUMP)
                if trace:
                    why = "被影子追上了" if c.shadow_lost else ("步数用完" if c.moves <= 0 else "没处可去" if not c.available() else "眼前的东西都够不着（连击 %.0f，步数 %d）" % (c.combo, c.moves))
                    print("      第 %d 回：栽了，%d 步（走过 %d、新走 %d），%s；在 (%d,%d)；路线 %s" % (
                        attempts, len(path), known, fresh, why, c.pos[0], c.pos[1], " ".join(name(v) for v in path[-tail:])))
                path.clear()
                if smart:
                    short = c.moves <= 0
                    if short:
                        k, found = len(nodes) - 1, False
                        while k >= 0:
                            n = nodes[k]
                            if n["real"] and n["next"] < len(n["opts"]) and self.has_more_moves(n):
                                found = True
                                break
                            k -= 1
                        short = found
                    while len(nodes) > 1:
                        n = nodes[-1]
                        if n["real"] and n["next"] < len(n["opts"]) and (not short or self.has_more_moves(n)):
                            break
                        nodes.pop()
                    if trace:
                        n = nodes[-1]
                        left = " ".join(name(o) for o in n["opts"][n["next"]:])
                        print("         ↩ 回到 (%d,%d)[连击 %.0f 步 %d]，还剩 %s" % (n["sim"].pos + (n["sim"].combo, n["sim"].moves, left)))
                descend = False
                continue
            nodes.append(self.ex_node(c, top["seen"]))
            descend = True

    def stuck_lamps(self, s):
        """钓叟会想拿竿收的灯：这会儿跳不到、踩着空格走也走不到的（木桩上的、洲上的、水那边的）。
        够得着的、走得到的灯，人走过去拿就是了，拿竿收不占便宜（灯落上去本来就不扣步）"""
        lamps = [c for c, k in s.things.items() if k in (LAMP, BIG)]
        av = s.available()
        walk = self.walk_static(s, lamps, 999)
        return [t for t in lamps if t not in av and t not in walk]

    def cane_short(self, s):
        """钓叟的竿不够用了：剩下的木桩上的灯（只有竿收得走），比往后还能挑的几下还多。这是往多了算的（往后的灯都当能收到手），
        说不够就真不够"""
        if s.skill != SKILL_CANE:
            return False
        lamps = [c for c, k in s.things.items() if k in (LAMP, BIG)]
        stumps = [t for t in lamps if not s.landable(t)]
        if not stumps:
            return False
        land = len(lamps) - len(stumps)
        now = s.picks_left if s.picks_left > 0 else (s.picks_total if s.skill_ready() else 0)
        later = s.picks_total * ((s.charges + land) // s.cost)
        return len(stumps) > now + later

    def pick_options(self, s, same=True):
        """穷举（找解法、量时机、量活路）的时侯挑格子的技能能对哪些格子放。两条限制，都是为了搜得完，而且不漏解：
        钓叟只挑走也走不到的灯（stuck_lamps）——够得着的灯走过去拿就是了，拿竿收不占便宜；
        一回挑两下的（钓叟、守夜人），第二下只挑排在头一下后面的格子——两下不分先后，反过来是同一个局面；
        木桩上的灯彼此没差别（竿多远都够得着，人反正跳不到）：穷举时只认排在最前的那一座（same=False 时全都算——
        量活路要数人真会走的每一条路，挑哪一座木桩在人眼里是两回事）"""
        ts = s.skill_targets()
        if s.skill == SKILL_CANE:
            # 走也走不到的灯里，木桩上的灯彼此没差别（竿多远都够得着，人反正跳不到）：只留排在最前的那一座，
            # 不然六座木桩两两配对，每撒一回局面就多出十几份
            far = self.stuck_lamps(s)
            stumps = sorted(t for t in far if not s.landable(t))
            ts = [t for t in far if s.landable(t)] + (stumps[:1] if same else stumps)
        if s.picks_left > 0 and s.last_pick is not None:
            ts = [t for t in ts if t > s.last_pick]
        return ts

    # ---- 活路（puzzle_solver._walk）：开头 depth 步的所有走法里，还能赢的占几成（鼓充满了放一下也算一种走法）
    def alive(self, level, tier, budget, depth, trace=False):
        acc = {"total": 0, "alive": 0}
        self._walk(Sim(level, tier, budget, None), depth, acc, [], trace)
        return acc

    def _walk(self, s, left, acc, path, trace):
        if left == 0 or s.finished:
            acc["total"] += 1
            verdict = "赢" if s.won else ("没处可去" if s.finished or not s.available() else "")
            if not s.finished and not s.won:
                res = self.solve(s, 400000)
                verdict = "赢" if res["won"] else "输"
            if verdict == "赢":
                acc["alive"] += 1
            if trace:
                print("      活路：%s → %s" % (" ".join(p if isinstance(p, str) else "(%d,%d)" % p for p in path), verdict))
            return
        for t in s.available():
            c = s.clone()
            c.land(t)
            self._walk(c, left - 1, acc, path + [t], trace)
        if s.skill_active() and not s.finished:
            if s.picks_tile():
                for t in self.pick_options(s, same=False):
                    c = s.clone()
                    c.use_skill(t)
                    self._walk(c, left - 1, acc, path + ["技能(%d,%d)" % t], trace)
            else:
                c = s.clone()
                c.use_skill()
                self._walk(c, left - 1, acc, path + ["技能"], trace)

    # ---- 时机（puzzle_solver._label）：整张图走一遍，记下能赢的走法里"第几次放、放时收了几盏灯"
    def label(self, s, path, acc, trace):
        if s.finished:
            if s.won and trace and any(isinstance(p, str) for p in path):
                print("      时机线：%s" % " ".join(path))
            return s.won
        if self.cane_short(s):
            return False                         # 钓叟的竿不够用了，往下怎么走都赢不了
        acc["states"] += 1
        if acc["states"] > acc["cap"]:
            acc["capped"] = True
            return False
        key = (s.key(), s.moves)
        if key in acc["win"]:
            return acc["win"][key]
        acc["win"][key] = False
        win, pairs = False, set()
        mine = s.uses * 1000 + s.got
        first = s.picks_left == 0                       # 一回挑两下的技能，头一下才算"第几次放"
        for t in s.available():
            if t in s.level.things and t not in s.things:
                continue                    # 不往"原来有东西、已经收走了"的格子上落
            c = s.clone()
            c.land(t)
            if self.label(c, path + ["(%d,%d)" % t] if trace else path, acc, trace):
                win = True
                pairs |= acc["pairs"].get((c.key(), c.moves), set())
        if s.skill_active():
            if s.picks_tile():
                ts = self.pick_options(s)
                for t in ts:
                    c = s.clone()
                    c.use_skill(t)
                    if self.label(c, path + ["技能→(%d,%d)@%d" % (t + (s.got,))] if trace else path, acc, trace):
                        win = True
                        if first:
                            pairs.add(mine)
                        pairs |= acc["pairs"].get((c.key(), c.moves), set())
            else:
                c = s.clone()
                c.use_skill()
                if self.label(c, path + ["技能@%d" % s.got] if trace else path, acc, trace):
                    win = True
                    pairs.add(mine)
                    pairs |= acc["pairs"].get((c.key(), c.moves), set())
        acc["win"][key] = win
        if win:
            acc["pairs"][key] = pairs
        return win


def plain(line):
    """解法写成服务器的记法：放技能的那一项也记格子（不挑格子的记站的那一格），哪几项是放技能另存 skill_steps"""
    return [st[6:] if st.startswith("skill:") else st for st in line]


def line_text(line):
    return "[" + ", ".join('"%s"' % s for s in plain(line)) + "]"


def walk_route(level, args):
    """route="1,2 2,2 skill …"：照一条路线走一遍，每一步打印一步。放技能写 skill（不挑格子）或者 skill:x,y"""
    tier = next(t for t in TIERS if t[0] == args.get("tier", "normal"))
    add = 2 if tier[0] == "easy" else (-1 if tier[0] in ("hard", "extreme") else 0)
    s = Sim(level, tier, max(level.extra.get("moves", 0) + add, 1), None)
    print("起点 (%d,%d) 连击 %.0f 步 %d 充能 %d/%d" % (s.pos + (s.combo, s.moves, s.charges, s.cost)))
    for step in args["route"].split():
        if step.startswith("skill"):
            if not s.use_skill(None if step == "skill" else tuple(int(v) for v in step[6:].split(","))):
                print("   ✗ 放不了（充能 %d/%d）" % (s.charges, s.cost)); break
            print("   放技能 → 连击 %.0f 充能 %d/%d" % (s.combo, s.charges, s.cost))
        else:
            t = tuple(int(v) for v in step.split(","))
            if t not in s.available():
                print("   ✗ (%d,%d) 跳不到（连击 %.0f，能跳 %.2f，离 %.2f）" % (t + (s.combo, s.reach(), dist(s.pos, t)))); break
            s.land(t)
            print("   → (%d,%d) 连击 %.0f 充能 %d/%d 步 %d%s" % (s.pos + (s.combo, s.charges, s.cost, s.moves,
                  "  过关" if s.won else ("  ✗ 走不动了" if s.finished else ""))))
        if s.finished:
            break


def main():
    args = dict(a.split("=", 1) for a in sys.argv[2:] if "=" in a)
    level = Level(sys.argv[1])
    if "route" in args:
        walk_route(level, args)
        return
    want = args.get("tiers", "easy,normal,hard,extreme").split(",")
    model = args.get("model", "1") != "0"
    trace = args.get("trace", "0") == "1"
    extrace = args.get("extrace", "0") == "1"
    tail = int(args.get("extail", "6"))
    cap = int(args.get("cap", "3000000"))
    ch = CHAPTER.get(level.chapter, {"alive_min": 0.0, "alive_max": 1.0, "bots": 0, "slack": 0})
    print("%s·%s（%s，第 %d 章）：灯 %d 盏，步数 %d，风 %s；%s（每点连击 %.2f 格，充能 %d 盏灯）" % (
        level.char["name"], level.title, level.name, level.chapter, level.need, level.extra.get("moves", 0),
        level.extra.get("wind", "无"), SKILL_NAMES[level.char["skill"]], level.char["per"], level.char["cost"]))
    solver = Solver(cap)
    fails = []
    normal = TIERS[1]
    budget = max(level.extra.get("moves", 0), 1)

    def tier_budget(tier):
        return max(level.extra.get("moves", 0) + tier[3], 1)

    # 先量中等：贴回关卡的那一条取中等档最省步数的，别的档照着走一遍（puzzle_solver.gd 也是这么做的）
    print("\n== 中等（normal）：步数 %d" % budget)
    t0 = time.time()
    res = solver.solve(Sim(level, normal, budget, None))
    print("   搜解法：%s（%d 步，%d 个局面，%.1f 秒）" % ("解得出" if res["won"] else ("没搜完" if res["capped"] else "解不出"),
                                                   len(res["line"]), res["states"], time.time() - t0))
    if not res["won"]:
        print("\n解法（贴回）：（没有解法）\n结论：中等：解不出")
        return
    solution, least = res["line"], -3
    if args.get("minmoves", "1") != "0":
        t0 = time.time()
        least = solver.min_moves(level, normal, budget)
        print("   最省的走法要带 %d 步（关卡给 %d，余 %d；这一章要 %d）%.1f 秒" % (
            least, budget, budget - least if least >= 0 else -99, ch["slack"], time.time() - t0))
        if least >= 0:
            tight = solver.solve(Sim(level, normal, least, None))
            if tight["won"]:
                solution = tight["line"]
        if least >= 0 and budget - least < ch["slack"]:
            fails.append("步数余 %d（这一章要 %d）" % (budget - least, ch["slack"]))
        if least >= 0 and budget - least > ch["slack"] + 1:
            print("   提醒：步数余 %d，比这一章要的 %d 多过 1 步，偏松" % (budget - least, ch["slack"]))
    for tier in TIERS:
        tid, tname = tier[0], tier[1]
        if tid not in want:
            continue
        b = tier_budget(tier)
        s = Sim(level, tier, b, None)
        ok, at = s.replay(solution)
        why = "" if ok else "，没走通：第 %d 步，在 (%d,%d)，连击 %.0f，步数 %d" % ((at,) + s.pos + (s.combo, s.moves))
        if tid == "normal" and "normal" in want:
            print("   这条解法 %d 步，走得通" % len(solution))
        else:
            print("\n== %s（%s）：步数 %d%s   这条解法%s" % (tname, tid, b, "，风 %s" % level.extra.get("wind") if tier[4] else "", "走得通" if ok else why))
        if not ok:
            fails.append("%s：解法走不通" % tname)
        if tid != "normal":
            continue
        # 对手、活路、时机、试玩者都只量中等
        for bt in range(3):
            sb = Sim(level, tier, b, None)
            sb.bot = bt
            won = sb.run()
            print("   对手 %s：%s" % (BOT_NAMES[bt], "赢了" if won else "输"))
            if bt <= ch["bots"] and won:
                fails.append("第 %d 台对手（%s）赢了" % (bt + 1, BOT_NAMES[bt]))
        if ch.get("fails_min", 0) == 0:
            depth = 6 if level.who in ("ikk", "oye", "nohz", "paha", "YV") else 3
            t0 = time.time()
            a = solver.alive(level, tier, b, depth, trace)
            frac = a["alive"] / max(a["total"], 1)
            print("   活路：开头 %d 步 %d 种走法，还能赢的 %d 种（%.0f%%；这一章要 %.0f%% 到 %.0f%%）%.1f 秒" % (
                depth, a["total"], a["alive"], frac * 100, ch["alive_min"] * 100, min(ch["alive_max"], 1.0) * 100, time.time() - t0))
            if frac < ch["alive_min"] - 0.001 or frac > ch["alive_max"] + 0.001:
                fails.append("活路 %.0f%%" % (frac * 100))
        if level.char["skill"] != SKILL_NONE:
            t0 = time.time()
            acc = {"states": 0, "cap": cap, "capped": False, "win": {}, "pairs": {}}
            s0 = Sim(level, tier, b, None)
            win0 = solver.label(s0, [], acc, trace)
            by_use = {}
            for p in acc["pairs"].get((s0.key(), b), set()):
                by_use.setdefault(p // 1000, set()).add(p % 1000)
            parts = ["第 %d 次放 %d 种（收 %s 盏灯时）" % (j + 1, len(g), "、".join(str(v) for v in sorted(g))) for j, g in sorted(by_use.items())]
            best = max((len(g) for g in by_use.values()), default=0)
            ways = ch.get("skill_ways", 2)
            print("   时机：%s（整张图 %d 个局面%s）%.1f 秒" % ("；".join(parts) or "一次技能都没放", acc["states"], "，没走完" if acc["capped"] else "", time.time() - t0))
            if best < ways:
                fails.append("时机只有 %d 种（要 %d）" % (best, ways))
        if model:
            sm = solver.explore(level, tier, b, True, extrace, tail)
            pl = solver.explore(level, tier, b, False, False, tail)
            why = "；" + (sm["why"] if not sm["found"] else pl["why"]) if not (sm["found"] and pl["found"]) else ""
            print("   试玩者：会省事的栽 %d 回、%d 分 %.0d 秒；老实的栽 %d 回、%d 分 %.0d 秒%s" % (
                sm["attempts"] - 1, sm["time"] // 60, sm["time"] % 60, pl["attempts"] - 1, pl["time"] // 60, pl["time"] % 60, why))
            if why:
                fails.append("试玩者打不过")
            elif ch.get("fails_min", 0) > 0:
                if sm["attempts"] - 1 < ch["fails_min"]:
                    fails.append("试玩者只栽 %d 回（要 %d）" % (sm["attempts"] - 1, ch["fails_min"]))
                if sm["time"] < ch.get("time_min", 0):
                    fails.append("试玩者 %.0f 秒就过了（要 %.0f）" % (sm["time"], ch["time_min"]))
    skills = [i for i, st in enumerate(solution) if st.startswith("skill")]
    print("\n解法（贴回）：solution %s%s" % (line_text(solution), "  skill_steps %s" % skills if skills else ""))
    print("结论：%s" % ("都过" if not fails else "；".join(fails)))


if __name__ == "__main__":
    main()
