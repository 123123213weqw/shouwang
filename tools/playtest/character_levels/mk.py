#!/usr/bin/env python3
"""按坐标拼字符画，省得手数格子。
   row(width, {x: 字母, ...}, fill=" ")         一行
   rows(width, {y: {x: 字母}})                 整张图（没有写的行是空的）
   entry(name, title, chapter, width, spec, extra, comments)   生成 tools/gen_campaign.py 里的一条（setlevel.py 从标准输入读）"""
import json


def row(width, cells, fill=" "):
    r = [fill] * width
    for x, ch in cells.items():
        assert 0 <= x < width, (x, width)
        assert len(ch) == 1
        r[x] = ch
    return "".join(r).rstrip()


def rows(width, spec, height=None):
    ys = sorted(spec)
    top = (height - 1) if height else max(ys)
    out = []
    for y in range(top + 1):
        out.append(row(width, spec.get(y, {})))
    while len(out) > 1 and out[-1].strip() == "" and (top + 1 - len(out)) > (height or 0):
        out.pop()
    return out


def span(x0, x1, ch):
    """x0 到 x1（两头都算）一排同样的字"""
    return {x: ch for x in range(x0, x1 + 1)}


def entry(name, title, chapter, width, spec, extra, comments, height=None):
    rs = rows(width, spec, height)
    lines = []
    for c in comments:
        lines.append("    # " + c if c else "    #")
    lines.append('    ("%s", "%s", %d, [' % (name, title, chapter))
    for r in rs:
        lines.append('        "%s",' % r)
    ex = json.dumps(extra, ensure_ascii=False)
    lines.append("    ], 0, 6, %s)," % ex)
    return "\n".join(lines)
