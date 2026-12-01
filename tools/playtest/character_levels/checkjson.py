#!/usr/bin/env python3
"""cycle.sh 用的三个小检查。
   checkjson.py --syntax <关卡.py>          这张图的 Python 写得对不对（语法）
   checkjson.py --all                       这个目录里每一张 <角色>_<序号>.py 打印出来的条目（图、步数、风向、extra；不看解法）
                                            是不是和 tools/gen_campaign.py 里那一条一样（在工程根目录下跑）
   checkjson.py <解法文件> <技能下标文件>   这两个文件是不是完整的 JSON（抓半截的解法贴回去会把关卡文件弄坏）"""
import ast, json, sys

if sys.argv[1] == "--syntax":
    try:
        ast.parse(open(sys.argv[2], encoding="utf-8").read())
    except SyntaxError as e:
        print("第 %d 行：%s" % (e.lineno, e.msg))
        sys.exit(1)
    sys.exit(0)

if sys.argv[1] == "--all":
    import glob, os, re, subprocess, textwrap
    here = os.path.dirname(os.path.abspath(__file__))

    def same(t):                         # 只比图、步数、风向和 extra 里除解法以外的项
        ex = [e for e in t if isinstance(e, dict)]
        d = dict(ex[-1]) if ex else {}
        d["solution"] = []
        d.pop("skill_steps", None)
        return (tuple(t[:4]) if ex else tuple(t[:-1]), d) if ex else (tuple(t), d)

    tree = ast.parse(open("tools/gen_campaign.py", encoding="utf-8").read())
    gen = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.Tuple) and node.elts and isinstance(node.elts[0], ast.Constant) and isinstance(node.elts[0].value, str):
            gen[node.elts[0].value] = node
    bad = 0
    files = [f for f in sorted(glob.glob(os.path.join(here, "*.py"))) if re.match(r"[A-Za-z]+_\d+$", os.path.basename(f)[:-3])]
    for f in files:
        name = os.path.basename(f)[:-3]
        out = subprocess.run([sys.executable, f], capture_output=True, text=True)
        if out.returncode != 0 or not out.stdout.strip():
            print("%s：脚本没打印出条目（%s）" % (name, out.stderr.strip().split("\n")[-1][:120])); bad += 1; continue
        mine = ast.literal_eval(textwrap.dedent(out.stdout).strip().rstrip(","))
        while isinstance(mine, tuple) and len(mine) == 1: mine = mine[0]
        if name not in gen:
            # 还没 cycle 过的（builds/ 里没有它的解法）不算错：cycle.sh 一开头的 setlevel.py 会把它写进去
            if os.path.exists(os.path.join("builds/character_levels", name + ".sol")):
                print("%s：cycle 过了，gen_campaign.py 里却没有这一条" % name); bad += 1
            continue
        if same(mine) != same(ast.literal_eval(gen[name])):
            print("%s：和 gen_campaign.py 里的那一条不一样（图、步数、风向或者 extra）" % name); bad += 1
    print("这个目录里 %d 张，%d 张和生成器对不上" % (len(files), bad) if bad else "这个目录里 %d 张，写进生成器的都和脚本对得上" % len(files))
    sys.exit(1 if bad else 0)

for path in sys.argv[1:]:
    try:
        json.load(open(path, encoding="utf-8"))
    except Exception as e:
        print("%s 不是完整的 JSON：%s" % (path, e))
        sys.exit(1)
