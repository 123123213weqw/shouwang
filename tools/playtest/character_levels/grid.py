"""按坐标拼一张字符画，带行号列号打出来核对。
   g = Grid(width); g.put(x, y, "o"); g.text(x, y, "ooo.xx"); g.spec() → {y: {x: 字母}}"""
import sys


class Grid:
    def __init__(self, width):
        self.w = width
        self.s = {}

    def put(self, x, y, ch):
        assert len(ch) == 1 and 0 <= x < self.w, (x, ch)
        cell = self.s.setdefault(y, {})
        # 同一格写两次多半是画错了（比如把一盏灯盖成了空格）：报出来，别悄悄覆盖。
        # 真要改某一格，用 erase(x, y)
        assert x not in cell, "第 (%d,%d) 格已经画了 %r，又要画 %r——是不是把什么东西盖掉了？要改先 erase" % (x, y, cell[x], ch)
        cell[x] = ch

    def erase(self, x, y):
        self.s.setdefault(y, {}).pop(x, None)

    def text(self, x, y, s):
        for i, ch in enumerate(s):
            if ch != " ":
                self.put(x + i, y, ch)

    def spec(self):
        return self.s

    def show(self):
        out = []
        for y in sorted(self.s):
            xs = self.s[y]
            row = [" "] * (max(xs) + 1)
            for x, ch in xs.items():
                row[x] = ch
            out.append("%2d %s" % (y, "".join(row)))
        top = max(len(r) for r in out)
        tens = "".join(str((i // 10) % 10) if i % 10 == 0 else " " for i in range(top - 3))
        ones = "".join(str(i % 10) for i in range(top - 3))
        return "   " + tens + "\n   " + ones + "\n" + "\n".join(out)
