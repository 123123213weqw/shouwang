#!/usr/bin/env python3
"""cycle.sh 用的两个小检查。
   checkjson.py --syntax <关卡.py>          这张图的 Python 写得对不对（语法）
   checkjson.py <解法文件> <技能下标文件>   这两个文件是不是完整的 JSON（抓半截的解法贴回去会把关卡文件弄坏）"""
import ast, json, sys

if sys.argv[1] == "--syntax":
    try:
        ast.parse(open(sys.argv[2], encoding="utf-8").read())
    except SyntaxError as e:
        print("第 %d 行：%s" % (e.lineno, e.msg))
        sys.exit(1)
    sys.exit(0)

for path in sys.argv[1:]:
    try:
        json.load(open(path, encoding="utf-8"))
    except Exception as e:
        print("%s 不是完整的 JSON：%s" % (path, e))
        sys.exit(1)
