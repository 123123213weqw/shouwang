#!/usr/bin/env python3
"""解法贴回关卡以前，先在本地核一遍（用 model.py 的模拟器，不连服务器）。用法（工程根目录）：
   python3 tools/playtest/character_levels/tiers.py check <关卡名> "<解法>"    这条解法四档各走不走得通（本关的风、各档的步数）；带规矩的关再按每步想 3 秒、想 6 秒各走一遍
   python3 tools/playtest/character_levels/tiers.py find  <关卡名>            让求解器找一条四档通用的线（从省步数的往多步数的搜，四种风各试），连贴回生成器的命令一起打出来
   python3 tools/playtest/character_levels/tiers.py shadow <关卡名> ["<解法>"] 追影的关：影子多快、多久出发，试玩者过不过、栽几回；解法想 3 秒过不过、想 6 秒过不过
   python3 tools/playtest/character_levels/tiers.py paste  <关卡名> "<解法>"    把解法写成 builds/character_levels/<关卡名>.sol / .sk，再带着解法写进 tools/gen_campaign.py
   解法每一步写 "x,y"，放技能写 "skill:x,y"，空格隔开。
   为什么要核：服务器把关时一条解法贴回去，四档都得照着走得通。困难、非常困难带风、少一步，非常困难档开门以后踩空格也扣步；
   求解器在中等档先搜出来的那条线多半把步数用光了，到那两档就走不动。cycle.sh 会换成那一档自己的线，可换过来的中等档又走不通。"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import model as M                                          # noqa: E402

WINDS = ["南风", "北风", "西风", "东风"]                      # 先试横着跳不受风的两种


def plain(line):
    """服务器的记法：放技能的那一项也记格子，哪几项是放技能另存 skill_steps"""
    return [st[6:] if st.startswith("skill:") else st for st in line], [i for i, st in enumerate(line) if st.startswith("skill:")]


def text(line):
    return "[" + ", ".join('"%s"' % s for s in plain(line)[0]) + "]  skill_steps " + str(plain(line)[1])


def run(level, tier, moves, line, think=0.0):
    """这条线在这一档走一遍。返回 (过没过, 卡在第几步, 局面)"""
    s = M.Sim(level, tier, moves, None, think)
    return s.replay(line) + (s,)


def check(name, line):
    level = M.Level(name)
    budget = level.extra["moves"]
    out = []
    for tier in M.TIERS:
        won, at, s = run(level, tier, max(budget + tier[3], 1), line)
        out.append("%s%s" % (tier[1], "✓" if won else "✗(第 %d 步 %s，连击 %.0f 步 %d)" % (at, s.pos, s.combo, s.moves) if not won else ""))
    won, at, s = run(level, M.TIERS[1], budget, line)
    least = M.Solver(3000000).min_moves(level, M.TIERS[1], budget)
    print("%s：关卡给 %d 步，最省 %d，余 %d；这条线 %d 步、踩 %d 下空格   %s" % (
        name, budget, least, budget - least, len(line), s.max_moves - s.moves if won else -1, "  ".join(out)))
    if level.extra.get("twists"):
        for think in (3.0, 6.0):
            won, at, s = run(level, M.TIERS[1], budget, line, think)
            print("   规矩：每步想 %.0f 秒 %s%s" % (think, "过" if won else "没过", "" if won else "（第 %d 步，在 %s，%s）" % (
                at, s.pos, "被影子追上了" if s.shadow_lost else "没过")))
    return all(run(level, tier, max(budget + tier[3], 1), line)[0] for tier in M.TIERS)


def find(name):
    """求解器在各档、各种步数下搜出来的线都拿来（头一条往往把步数用光、或者只在一档走得通），四种风各试一遍，头一条四档都通的才是能贴的。
    风和关卡里画的不一样时，得先把关卡里的风改成它（levels 脚本里的 wind）"""
    level = M.Level(name)
    budget = level.extra["moves"]
    solver = M.Solver(3000000)
    wind0 = level.extra.get("wind", "西风")
    lines = []
    for tier in (M.TIERS[1], M.TIERS[2], M.TIERS[3], M.TIERS[0]):
        for b in range(0, budget + tier[3] + 1):
            res = solver.solve(M.Sim(level, tier, max(b, 1), None))
            if res["won"] and res["line"] not in lines:
                lines.append(res["line"])
    for wind in [wind0] + [w for w in WINDS if w != wind0]:
        level.extra["wind"] = wind
        for line in lines:
            if all(run(level, tier, max(budget + tier[3], 1), line)[0] for tier in M.TIERS):
                won, at, s = run(level, M.TIERS[1], budget, line)
                level.extra["wind"] = wind0
                print("%s：风 %s，中等档这条线踩 %d 下空格，四档都通：" % (name, wind, s.max_moves - s.moves if won else -1))
                print('   python3 tools/playtest/character_levels/tiers.py paste %s "%s"' % (name, " ".join(line)))
                if wind != wind0:
                    print("   关卡里的风是 %s：贴以前先把关卡脚本里的 wind 改成 %s" % (wind0, wind))
                return True
    level.extra["wind"] = wind0
    print("%s：求解器搜出来的 %d 条线里没有四档通用的（关卡的风是 %s）。要么手画一条省步数的，要么照 paha_PLAN.md「画的时候踩过的坑」第一条改图" % (name, len(lines), wind0))
    return False


def shadow(name, line=None):
    level = M.Level(name)
    budget = level.extra["moves"]
    if line is None:
        line = M.Solver(3000000).solve(M.Sim(level, M.TIERS[1], budget, None))["line"]
    solver = M.Solver(3000000)
    for pace in (4.0, 4.5, 5.0):
        for delay in (12.0, 16.0, 20.0, 24.0):
            level.extra["twists"] = [{"shadow": {"pace": pace, "delay": delay}}]
            r = solver.explore(level, M.TIERS[1], budget, True, False, 6)
            print("影子 %.1f 秒一格、%2.0f 秒出发：试玩者 %s（栽 %d 回、%.0f 秒）   解法想 3 秒 %s，想 6 秒 %s" % (
                pace, delay, "过" if r["found"] else "没过", r["attempts"] - 1, r["time"],
                "过" if run(level, M.TIERS[1], budget, line, 3.0)[0] else "没过", "过" if run(level, M.TIERS[1], budget, line, 6.0)[0] else "没过"), flush=True)


def paste(name, line):
    sol, steps = plain(line)
    os.makedirs("builds/character_levels", exist_ok=True)
    for suffix, data in (("sol", sol), ("sk", steps)):
        with open("builds/character_levels/%s.%s" % (name, suffix), "w", encoding="utf-8") as f:
            json.dump(data, f)
    out = subprocess.run([sys.executable, os.path.join(HERE, name + ".py"), "final"], capture_output=True, text=True)
    if out.returncode != 0 or not out.stdout.strip():
        sys.exit("%s：关卡脚本没打印出条目（%s）" % (name, out.stderr.strip()[-300:]))
    subprocess.run([sys.executable, os.path.join(HERE, "setlevel.py"), name], input=out.stdout, text=True, check=True)
    print("%s：贴了 %d 步的解法，其中放技能 %d 下。接着 bash tools/playtest/character_levels/cycle.sh %s keep" % (name, len(sol), len(steps), name))


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("check", "find", "shadow", "paste"):
        print(__doc__)
        sys.exit(1)
    cmd, name = sys.argv[1], sys.argv[2]
    if cmd == "check":
        sys.exit(0 if check(name, sys.argv[3].split()) else 1)
    if cmd == "find":
        sys.exit(0 if find(name) else 1)
    if cmd == "shadow":
        shadow(name, sys.argv[3].split() if len(sys.argv) > 3 else None)
    else:
        paste(name, sys.argv[3].split())


if __name__ == "__main__":
    main()
