#!/usr/bin/env python3
"""更鼓：关卡规矩"更鼓"（限时）的小图标，挂在游戏画面右上角、旗子和蜡烛的左边，下头写着还剩几秒。
新加的图，原版里没有。照着小鼓手的技能图标（tools/art/drum_icon.py）那面鼓画的：一面横着放的更鼓，架在两条往外撇的
鼓架腿上；不带鼓槌（两根交叉的鼓槌是技能按钮的样子，计时用的鼓要和它分得开）。

311×316 的画布（和界面里别的图标一样），图形落在锁头图标那块范围里（x 108..203，y 107..208，95×101），纯白、实心，
不描边、不画明暗，颜色在游戏里乘上去。鼓身两头是圆的竖边，上下两面鼓皮绷得往外鼓一点。
游戏里这面鼓宽 46 屏幕像素（zoom 46/95 ≈ 0.48）：鼓身 54 个纹理像素高（约 26 个屏幕像素），鼓架腿 13 个纹理像素粗（约 6 个屏幕像素），
缩小了也看得出是一面鼓。

用法: python3 -I watch_drum.py
  把 drum.png 写到工程的 assets/sprites/ui/rules/ 里并自检。
  想看它在游戏里的大小：python3 -I review.py mini 预览.png 0.48 assets/sprites/ui/rules/drum.png
只依赖 Pillow 和 numpy。
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))            # 工程的根目录
REL = "assets/sprites/ui/rules/drum.png"
REF = "assets/sprites/ui/lock.png"                       # 当参照的原版图（锁头）：画布和图形的范围都照它来
ZOOM = 46.0 / 95.0                                       # 游戏里一个纹理像素等于几个屏幕像素（鼓 46 像素宽）
HAND = dict(seed=514, wobble=0.016, thick=0.02, tilt=1.0)   # 手绘化的力度（默认的）

W, H = 95, 101                   # 设计范围就是参照图形的范围。坐标原点在它的左上角，单位是设计像素
# 鼓身：从左边的竖边出发，沿上鼓皮往右（两头保持角，中间鼓一点），过右边的竖边，再沿下鼓皮回来
DRUM = [(6.0, 14.0, 1), (28.0, 10.0), (47.0, 9.0), (66.0, 10.0), (89.0, 14.0, 1), (93.0, 36.0), (89.0, 58.0, 1),
        (66.0, 62.0), (47.0, 63.0), (28.0, 62.0), (6.0, 58.0, 1), (2.0, 36.0)]
# 鼓架：两条往外撇的腿（两头的圆心）
LEGS = [((22.0, 58.0), (9.0, 95.0)), ((72.0, 58.0), (86.0, 95.0))]
LEG_W = 13.0                     # 腿的粗细（约 6 屏幕像素）


def _load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def build(doodle):
    """返回高分辨率的透明度图（W×H 的设计范围，已经按 8 倍画好）"""
    d = doodle.Mask(W, H)
    d.shape(DRUM)
    d.soften(3.0)
    for p0, p1 in LEGS:
        d.path([p0, p1], LEG_W)                          # 鼓架
    d.soften(1.0)
    return d.alpha()


def main():
    doodle = _load("doodle")
    img = doodle.place(build(doodle), doodle.orig_size(REF), doodle.orig_box(REF), hand=HAND)
    out = os.path.join(ROOT, REL)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out)
    ok = doodle.check(out, REL, zoom=ZOOM, kind="2d", ref=REF, name=REL)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
