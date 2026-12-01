#!/usr/bin/env python3
"""把 tools/gen_campaign.py 里某一关的条目换掉（或在没有的时候加进去）。
用法（在工程根目录下）: python3 tools/playtest/character_levels/setlevel.py <文件名如 c3_1> ，关卡内容从标准输入读（一段完整的 Python 条目，含前面的注释）"""
import os, re, sys
assert os.path.exists("tools/gen_campaign.py"), "在工程根目录下跑"
name = sys.argv[1]
entry = sys.stdin.read().rstrip("\n")
p = "tools/gen_campaign.py"
s = open(p, encoding="utf-8").read()
lines = s.split("\n")
# 找到这一关的条目：从它上面紧挨着的注释行（以 4 个空格 + # 开头）起，到下一个条目的注释/条目或列表结尾为止
starts = [i for i, l in enumerate(lines) if re.match(r'^    \("%s", ' % re.escape(name), l)]
if starts:
    a = starts[0]
    while a > 0 and lines[a - 1].startswith("    #"):
        a -= 1
    b = starts[0] + 1
    while b < len(lines) and not lines[b].startswith("    (") and lines[b].strip() != "]":
        b += 1
    # 条目和下一条目之间的空行留给下一条目
    while b > starts[0] + 1 and lines[b - 1].strip() == "":
        b -= 1
    lines[a:b] = entry.split("\n")
    print("换掉了 %s" % name)
else:
    # 新加：按文件名顺序插到合适的位置（c3_1 排在 c2_4 后面、c4_1 前面）
    def key(n):
        # 两种名字：c3_1（谁都能玩的：章_序）和 ikk_1（角色自己的：角色_序）。前者排在前面，角色关按角色名、序号排
        m = re.match(r"c(\d)_(\d)", n)
        if m: return (0, 0, "", int(m.group(1)), int(m.group(2)))
        m = re.match(r"([A-Za-z]+)_(\d+)", n)
        assert m, "看不懂的关卡文件名：%s" % n
        return (1, 0, m.group(1), 0, int(m.group(2)))
    tgt = key(name)
    idx = None
    for i, l in enumerate(lines):
        m = re.match(r'^    \("(c\d_\d)", ', l)
        if m and key(m.group(1)) > tgt:
            idx = i
            break
    if idx is None:
        idx = next(i for i, l in enumerate(lines) if l.strip() == "]")
        lines[idx:idx] = entry.split("\n")
    else:
        # 插在这一条目上面的注释之前
        while idx > 0 and lines[idx - 1].startswith("    #"):
            idx -= 1
        lines[idx:idx] = entry.split("\n") + [""]
    print("加上了 %s" % name)
open(p, "w", encoding="utf-8").write("\n".join(lines))
