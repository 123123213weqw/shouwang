#!/usr/bin/env python3
"""六位角色的技能图标，两个版本共用的画法。六个图标各有一个自己的脚本（lotus_lamp.py、fishing_rod.py……），
都从这里取图：游戏里用的那一版（ACTIVE）写在原来的地方（角色资源指的就是它），另一版放在 actions/<a 或 b>/ 里。
每张图在游戏里是 HUD 技能按钮上的一块 102×102（画布 311×316，一个纹理像素 ≈ 0.32 个屏幕像素）。

两版的分别：
  甲「器物」  技能用的那样东西，画大、画实，留一两个大的挖空。只认东西，看它就知道是谁的技能。
            河灯（一朵挖着火心的火苗浮在一片莲叶上）、钓竿（竿、线、浮子、钩）、乌篷船（船身、篷、两道竹骨、篙）、
            旋网（五个网眼、三个网坠）、货担（扁担、两根绳、两只筐）、更鼓（鼓身、两道箍、两条腿）和交叉的两根鼓槌。
  乙「示效」  东西缩小一点，添上技能的效果：点灯是两盏点着的河灯，一大一小；甩竿是钓线甩到远处、线头吊着一盏灯；
            撒网是网底下拢着两盏灯；开担是担子上蹦出一颗星；鼓点是鼓边上三道鼓点；一篙到底的船底下带着两道水。

画布 311×316（和原版一样），但图形不再挤在原版那张图的框里：原版六张大小不一（原版的伞 152×154、漩涡球只有 110×113），
照着它画出来的技能图标在游戏里从 34 到 54 屏幕像素不等。现在六个图标统一撑满 BOXES 里定的范围（约 200×200，
doodle.check 的 box 参数），在游戏里都是 64 屏幕像素上下。还是纯白实心的剪影，不描边、不加底，颜色由游戏乘上去。

自检比别的图多两条（见 write()）：乙版的细碎程度另有一个底；每一块最窄要有 4 个屏幕像素。
自检里 [要看一眼] 的缝和小洞（不到 6 个屏幕像素的）要到游戏的连拍里确认。

用法: python3 -I skill_icons.py                    把十二张图都写出来，各过一遍自检（有一张不合格就返回 1）
      python3 -I skill_icons.py <预览图的路径>      出对比图：<路径>_icons.png（现在的、甲、乙，放大）、
                                                  <路径>_ingame.png（游戏里那么大的样子，充满和没充满）。「现在的」一排取 origin/main 上的图
"""

import importlib.util
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
_spec = importlib.util.spec_from_file_location("doodle", os.path.join(HERE, "doodle.py"))
doodle = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(doodle)

CANVAS = (311, 316)
ZOOM = 102.0 / 316                 # 技能按钮里的图：102×102 屏幕像素
SIDE = 200                         # 统一的大小：每个图标撑满一个 200×200 的范围
ACTIVE = "b"                       # 游戏里用的是哪一版："a" 甲「器物」，"b" 乙「示效」（2026-12-04 定的是乙）

# 键、文件名（沿用原版的名字，角色资源指的是它）、是谁的什么技能
ICONS = [
    ("lamp", "umbrella", "守夜人", "点灯"),
    ("rod", "eat-fish", "钓叟", "甩竿"),
    ("boat", "portal", "船家少年", "一篙到底"),
    ("net", "magnet", "渔娘", "撒网"),
    ("load", "dollar", "货郎", "开担"),
    ("drum", "combooo", "小鼓手", "鼓点"),
]
# 每个图标在画布里占多大（宽, 高，画布像素）。按 200×200 来，宽的或高的留一点余量；两版的构图不一样，各定各的
BOXES = {
    "a": {"lamp": (164, 196), "rod": (196, 196), "boat": (206, 170), "net": (196, 196), "load": (214, 146), "drum": (200, 196)},
    "b": {"lamp": (196, 196), "rod": (196, 196), "boat": (206, 170), "net": (196, 196), "load": (196, 196), "drum": (200, 196)},
}
# 上下挪一点，让六个图标在按钮里看着是一样高的（看着重的东西往下沉一点）
LIFT = {"lamp": 6, "rod": 0, "boat": -6, "net": 2, "load": 0, "drum": 0}


def path_of(key, version=None):
    """这个图标的工程里的相对路径。不给版本就是游戏里用的那一版"""
    name = dict((k, n) for k, n, _, _ in ICONS)[key]
    version = version or ACTIVE
    sub = "" if version == ACTIVE else version + "/"
    return "assets/sprites/ui/actions/" + sub + name + ".png"


def S(pts, s=1.0, dx=0.0, dy=0.0, sy=None):
    """把一串锚点缩放、平移（竖方向缺省缩放一样多）；第三个数是尖角的标记，原样带着"""
    sy = s if sy is None else sy
    return [(p[0] * s + dx, p[1] * sy + dy, 1) if len(p) > 2 and p[2] else (p[0] * s + dx, p[1] * sy + dy) for p in pts]


def blank(d):
    """一张和 d 一样大的空白 Mask（用来挖洞）"""
    return doodle.Mask(d.size[0] / doodle.K, d.size[1] / doodle.K)


# ---------------------------------------------------------------- 零件：两版共用

# ---------------------------------------------------------------- 零件：两版共用

# 火苗：底下圆、上头一个歪向右边的尖的大水滴。76×152
FLAME = [
    (66, 148), (58, 122), (62, 92), (74, 62), (90, 36), (112, 14, 1), (126, 38), (134, 68), (134, 102),
    (128, 130), (116, 154), (94, 166), (76, 160),
]
# 火心：火苗里头挖空的同样形状的小水滴，靠下。32×52
CORE = [(82, 150), (80, 134), (86, 120), (96, 106, 1), (106, 120), (112, 134), (110, 150), (98, 158)]
# 灯座：一片浮在水上的莲叶，宽宽的椭圆，左头厚、右头薄（斜着放在水上）。186×46
PAD = [(6, 36, 1), (26, 12), (64, 2), (112, 0), (158, 8), (182, 18, 1), (150, 36), (100, 46), (50, 46), (18, 42)]
# 莲叶上那道缺口：从右边边上开进去，越里头越窄
PAD_SLIT = [(190, 18), (136, 25), (190, 34)]


def lamp(d, s=1.0, dx=0.0, dy=0.0, gap=12.0, core=True, fat=1.0, slit=None, off=0.0):
    """一盏河灯：一朵火苗（里头挖着火心）悬在一片莲叶上头（中间留一道缝）。整盏灯 186×(152 + gap + 46)，
    (dx, dy) 是火苗尖上头、莲叶左边的那一点。小灯不挖火心就写 core=False；莲叶按比例太薄的话用 fat 加厚
    （fat=1.5 就是原来的一倍半）；莲叶上那道缺口缺省跟着火心走，不要就写 slit=False；
    off 把火苗在莲叶上左右挪几个设计像素（负的往左）"""
    slit = core if slit is None else slit
    f = blank(d)
    f.shape(S(FLAME, s, dx - 2 * s + off * s, dy - 14 * s))
    if core:
        hole = blank(d)
        hole.shape(S(CORE, s, dx - 2 * s + off * s, dy - 14 * s))
        f.cut(hole)
    d.union(f)
    pad_y = dy + 152 * s + gap
    d.shape(S(PAD, s, dx, pad_y, sy=s * fat))
    if slit:
        hole = blank(d)
        hole.polygon([(x * s + dx, y * s * fat + pad_y) for x, y in PAD_SLIT])
        hole.soften(2.0)
        d.cut(hole)


# 船身和篷。船身 192×56（左尖翘得高），篷在船的后半截上，96×66，底边埋进船身里；整条船 192×98
HULL = [
    (4, 142, 1), (18, 174), (48, 192), (96, 198), (144, 188), (176, 166), (196, 138, 1),
    (170, 152), (120, 160), (70, 158), (30, 152),
]


def dome(w, h):
    """乌篷：一个半椭圆（宽 w、高 h，切口朝下）。doodle.Mask.half_ellipse 的切口是画在它自己的 hole 上的，
    而 Mask.add() 并进去的只有 fill（一整个椭圆），所以这里先把切口落实了再交出去"""
    m = doodle.Mask.half_ellipse(w, h, "top")
    m.fill, m.hole = m.alpha(), m.hole.point(lambda v: 0)
    return m


def boat(d, s=1.0, dx=0.0, dy=0.0, rib=13.0):
    """乌篷船，连着篷和篷下半截的两道竹骨（rib 是竹骨多宽，0 就不画）。s 是缩放，(dx, dy) 是船身左上角在图里的位置。
    画完以后 d 要 soften 一下"""
    d.shape(S(HULL, s, dx, dy))
    d.add(dx + 14 * s, dy + 100 * s, dome(96 * s, 132 * s))       # 篷从 y=100 到船身里头的 y=166（dome 的高是参数的一半）
    if rib:
        hole = blank(d)
        for x in (38, 68):
            hole.capsule((x * s + dx, 136 * s + dy), (x * s + dx, 166 * s + dy), rib * s)
        d.cut(hole)


# 鼓：上下两面鼓皮绷得往外鼓的枕形桶，架在两条往外撇的腿上。鼓身连腿 160×140
DRUM = [
    (34, 72), (62, 60), (100, 56), (138, 60), (166, 72), (180, 110), (168, 150), (138, 162), (100, 166), (62, 162), (32, 150), (20, 110),
]
LEGS = [((60, 160), (42, 194)), ((140, 160), (158, 194))]
LEG_W = 15.0


def drum(d, s=1.0, dx=0.0, dy=0.0, hoop=15.0, hoop_y=(85, 143)):
    """一面鼓（不带鼓槌）：鼓身、两道箍（hoop 是箍多宽，hoop_y 是两道箍的中心各在哪一行）、两条腿。s 是缩放，(dx, dy) 是鼓身左上角在图里的位置。画完以后 d 要 soften 一下"""
    d.shape(S(DRUM, s, dx, dy))
    for p0, p1 in LEGS:
        d.path([(p0[0] * s + dx, p0[1] * s + dy), (p1[0] * s + dx, p1[1] * s + dy)], LEG_W * s)
    hole = blank(d)
    # 两道箍：把鼓皮和鼓身分开，两头留着不挖断
    hole.capsule((46 * s + dx, (hoop_y[0] + 1) * s + dy), (156 * s + dx, (hoop_y[0] - 1) * s + dy), hoop * s)
    hole.capsule((44 * s + dx, (hoop_y[1] - 1) * s + dy), (154 * s + dx, (hoop_y[1] + 1) * s + dy), hoop * s)
    d.cut(hole)


# 货担：扁担（中间坠下去一点，坠点偏左）、两根绳、两只筐（左边的大而圆，右边的小一点、吊得高一点）。188×124
POLE = [(6, 6), (88, 22), (186, 0)]
BASKET_L = [(4, 44), (68, 42), (64, 112), (52, 126), (20, 126), (8, 110)]
BASKET_R = [(128, 40), (186, 42), (182, 104), (172, 116), (144, 114), (134, 102)]


def load(d, s=1.0, dx=0.0, dy=0.0):
    """一副货担。(dx, dy) 是扁担左上角在图里的位置。画完以后 d 要 soften 一下"""
    d.path(S(POLE, s, dx, dy), 16 * s)
    d.capsule((36 * s + dx, 12 * s + dy), (36 * s + dx, 46 * s + dy), 9 * s)
    d.capsule((156 * s + dx, 8 * s + dy), (156 * s + dx, 44 * s + dy), 9 * s)
    d.shape(S(BASKET_L, s, dx, dy))
    d.shape(S(BASKET_R, s, dx, dy))


# 旋网的轮廓：顶上收口，往两边撑圆，底边三个尖角是网坠（高低不一）。196×174（不含网绳）
NET = [
    (98, 0), (160, 20), (190, 66), (198, 122, 1), (160, 140), (134, 174, 1), (98, 148), (60, 164, 1),
    (36, 140), (2, 124, 1), (6, 66), (36, 20),
]
# 网眼的中心、半宽、半高。五个的大小和位置都不一样；网画得小的时候（乙版）换成三个大网眼，不然缩图以后看不出是网
NET_HOLES = ((74, 56, 15, 20), (128, 50, 13, 22), (50, 106, 17, 18), (100, 108, 13, 21), (152, 100, 15, 20))
BIG_HOLES = ((72, 66, 21, 26), (126, 64, 20, 27), (99, 116, 22, 26))


def net(d, s=1.0, dx=0.0, dy=0.0, holes=NET_HOLES):
    """撒开的旋网：菱形的网眼（holes，缺省五个）、三个网坠，顶上一截网绳。196×200（连网绳），
    (dx, dy) 是网绳尖上头、网的左边的那一点"""
    d.shape(S(NET, s, dx, dy + 30 * s))
    d.capsule((96 * s + dx, 46 * s + dy), (108 * s + dx, 8 * s + dy), 13 * s)      # 网绳，下头埋在网口里
    d.soften(1.5 * s)
    hole = blank(d)
    for cx, cy, hw, hh in holes:
        hole.polygon([((cx - hw) * s + dx, cy * s + dy + 30 * s), (cx * s + dx, (cy - hh) * s + dy + 30 * s),
                      ((cx + hw) * s + dx, cy * s + dy + 30 * s), (cx * s + dx, (cy + hh) * s + dy + 30 * s)])
    hole.soften(3.0 * s)
    d.cut(hole)


# ---------------------------------------------------------------- 甲「器物」

def a_lamp():
    d = doodle.Mask(SIDE, SIDE)
    lamp(d, 0.90, 16, 0, gap=20, off=-18)            # 火苗偏在莲叶的左边，像有风吹着
    d.soften(1.6)
    return d


def a_rod():
    d = doodle.Mask(SIDE, SIDE)
    d.capsule((22, 180), (96, 106), 25)                 # 竿的粗头
    d.capsule((96, 106), (178, 20), 15)                 # 竿的细头
    d.soften(1.4)
    d.path([(178, 22), (182, 68), (174, 106)], 10)      # 钓线
    d.ellipse((160, 96, 188, 124))                      # 浮子
    d.arc((150, 108, 194, 152), 330, 170, 10)           # 钩子：一个 J 形，挂在浮子底下
    d.soften(1.0)
    return d


def a_boat():
    d = doodle.Mask(SIDE, SIDE)
    boat(d, rib=16)
    d.soften(2.0)
    d.capsule((184, 22), (178, 170), 15)                # 竹篙，插在船尾
    d.soften(1.0)
    return d


def a_net():
    d = doodle.Mask(SIDE, SIDE)
    net(d, 1.0, 2, 0)
    return d


def a_load():
    d = doodle.Mask(SIDE, SIDE)
    load(d, 1.12, 0, 34)
    d.soften(1.6)
    return d


def a_drum():
    d = doodle.Mask(SIDE, SIDE)
    drum(d, 1.0, 0, 8)
    d.soften(2.0)
    # 两根鼓槌交叉成叉：下面那两头搭在鼓面上，上面那两头翘起来，一长一短、一高一低
    for tail, head in (((66, 66), (142, 14)), ((136, 64), (64, 8))):
        d.capsule(tail, head, 14)
        for c in (tail, head):
            d.ellipse((c[0] - 11, c[1] - 11, c[0] + 11, c[1] + 11))
    d.soften(1.2)
    return d


# ---------------------------------------------------------------- 乙「示效」

def b_lamp():
    d = doodle.Mask(SIDE, SIDE)
    lamp(d, 0.52, 4, 18, gap=12, fat=1.15)              # 左边一盏大灯
    lamp(d, 0.46, 110, 94, gap=11, fat=1.15)            # 右边一盏小一点的：新点出来的
    d.soften(1.2)
    return d


def b_rod():
    d = doodle.Mask(SIDE, SIDE)
    d.capsule((190, 186), (112, 106), 24)               # 竿的粗头
    d.capsule((112, 106), (36, 20), 14)                 # 竿的细头
    d.soften(1.4)
    d.path([(36, 22), (26, 68), (38, 108), (60, 128)], 9)   # 钓线甩出去，够到远处
    lamp(d, 0.42, 14, 95, gap=16, fat=1.3)              # 线头吊着一盏灯，线头没进火苗尖里
    d.soften(1.0)
    return d


def b_boat():
    d = doodle.Mask(SIDE, SIDE)
    boat(d, 0.78, 2, 10, rib=16)
    d.soften(1.6)
    d.capsule((146, 4), (186, 140), 16)                 # 竹篙撑到底
    d.soften(1.2)
    for p0, p1 in (((36, 188), (104, 184)), ((120, 188), (186, 184))):
        d.capsule(p0, p1, 15)                           # 船底下两道水：船窜出去了
    d.soften(1.0)
    return d


def b_net():
    d = doodle.Mask(SIDE, SIDE)
    net(d, 0.44, 55, 0, holes=BIG_HOLES)
    lamp(d, 0.40, 14, 100, gap=14, fat=1.3)             # 网底下两盏灯，都被揽过来了
    lamp(d, 0.40, 112, 100, gap=14, fat=1.3)
    d.soften(1.2)
    return d


def b_load():
    d = doodle.Mask(SIDE, SIDE)
    # 蹦出来的一件东西：一颗四角的星，在右边的筐上头
    d.shape([(156, 0, 1), (165, 28), (194, 38, 1), (165, 48), (156, 72, 1), (147, 48), (118, 38, 1), (147, 28)])
    load(d, 0.82, 2, 94)
    d.soften(1.4)
    return d


def b_drum():
    d = doodle.Mask(SIDE, SIDE)
    drum(d, 0.66, 0, 68, hoop=19, hoop_y=(92, 136))
    d.soften(1.6)
    # 三道鼓点，从鼓的右上角放射出去：一道朝左上，一道朝右上，一道朝右
    for p0, p1 in (((146, 84), (128, 46)), ((168, 62), (196, 48)), ((160, 118), (194, 112))):
        d.capsule(p0, p1, 20)
    d.soften(1.0)
    return d


A = {"lamp": a_lamp, "rod": a_rod, "boat": a_boat, "net": a_net, "load": a_load, "drum": a_drum}
B_ = {"lamp": b_lamp, "rod": b_rod, "boat": b_boat, "net": b_net, "load": b_load, "drum": b_drum}


def box(key, version=None):
    """这个图标在画布里的范围：居中，宽高按 BOXES，再按 LIFT 上下挪"""
    w, h = BOXES[version or ACTIVE][key]
    return ((CANVAS[0] - w) / 2.0, (CANVAS[1] - h) / 2.0 + LIFT[key], w, h)


def hand(key, version=None):
    """手绘化的力度（交给 doodle.place）。河灯、网、货担的形本来就近乎左右对称，多歪一点、多抖一点"""
    h = dict(wobble=0.02, thick=0.014, tilt=3, squash=0.03)
    if key in ("lamp", "net", "load"):
        h.update(wobble=0.024, thick=0.024, tilt=4, squash=0.045)
    if version == "b":
        # 乙版是好几块拼的，笔画的边缘一收一放，块和块之间的缝就没了：少放一点
        h["thick"] = 0.012
    return h


# 乙版是多件小东西拼的构图（几盏灯、鼓点、水花），细碎程度天生比一整块的原版高：原版那一套规矩
# （不能超过原版的一倍半）对河灯、鼓这两张太紧，所以给它抬一个底。真正怕的是哪一块太细，那一项照旧卡着（MIN_WIDTH）
THIN_MAX = {"a": 0.0, "b": 0.70}
MIN_WIDTH = 4.0                     # 每一块最窄也要有这么多屏幕像素（原来的鼓槌的柄是 4.2 个），再细游戏里就抖散了


def thickness(mask):
    """一块图形里能塞下的最大的圆有多粗（像素）。doodle._width 量的是能塞下的正方形，斜着的细条会量小，
    这里量离轮廓最远的那个点到轮廓的距离的两倍"""
    inner = doodle._erode(mask, 3)                   # 去掉一圈轮廓上的点以后剩下的
    if not inner.any():
        return 1.0
    outline = mask & ~inner
    oy, ox = np.where(outline)
    iy, ix = np.where(inner)
    best = 0.0
    for k in range(0, len(iy), 512):                 # 一块一块地算，免得占内存
        dy = iy[k:k + 512, None] - oy[None, :]
        dx = ix[k:k + 512, None] - ox[None, :]
        best = max(best, float(np.sqrt(dy * dy + dx * dx).min(axis=1).max()))
    return 2 * best + 1


def build(key, version=None):
    """画成一个 311×316 的 RGBA 图（纯白、透明底）"""
    version = version or ACTIVE
    d = (A if version == "a" else B_)[key]()
    return doodle.place(d.alpha(), CANVAS, box(key, version), hand=hand(key, version))


def thin_limit(version):
    """细碎程度的上限至少这么大（不给就是只按原版的规矩）"""
    return THIN_MAX[version] or None


def write(key, out_dir=None):
    """游戏里用的那一版写在原处，另一版放在 actions/<a 或 b>/ 里，然后各过一遍自检。返回自检过的没有"""
    out_dir = out_dir or ROOT
    name = dict((k, n) for k, n, _, _ in ICONS)[key]
    ok = True
    for version in ("a", "b"):
        rel = path_of(key, version)
        path = os.path.join(out_dir, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        build(key, version).save(path)
        print("已写出", path)
        ok = doodle.check(path, rel, zoom=ZOOM, kind="2d", ref="assets/sprites/ui/actions/" + name + ".png", box=box(key, version),
                          name="%s（%s）" % (name, "甲 器物" if version == "a" else "乙 示效"), thin_max=thin_limit(version)) and ok
        comps = doodle._components(np.asarray(Image.open(path).convert("RGBA"))[..., 3] > 127)
        for c in comps:
            if c.sum() < 40:
                continue
            narrow = thickness(c) * ZOOM
            if narrow < MIN_WIDTH:
                print("    [不合格] 有一块最窄只有 %.1f 屏幕像素宽（要 %.0f 个）" % (narrow, MIN_WIDTH)); ok = False
    return ok


# ---------------------------------------------------------------- 预览图

def _font(size):
    from PIL import ImageFont
    try:
        return ImageFont.truetype("/System/Library/Fonts/STHeiti Medium.ttc", size)
    except OSError:
        return ImageFont.load_default()


def _current(name):
    """main 上现在游戏里的那张图（从 git 里取，因为工程里的那张已经被新图盖掉了）。取不到返回 None"""
    import io
    import subprocess
    for ref in ("origin/main", "main"):
        try:
            data = subprocess.run(["git", "-C", ROOT, "show", ref + ":assets/sprites/ui/actions/" + name + ".png"],
                                  capture_output=True, check=True, timeout=20).stdout
            return Image.open(io.BytesIO(data)).convert("RGBA")
        except Exception:
            continue
    return None


def preview(out_prefix):
    """出两张对比图：<前缀>_icons.png 是现在的、甲、乙三排（放大）；<前缀>_ingame.png 是游戏里那么大的样子
    （画布缩到 100×102 屏幕像素再放大三倍，框照技能按钮画；每一版一排充满时的绿、一排没充满时的深灰）"""
    from PIL import Image, ImageDraw
    cols = len(ICONS)
    big, font, small = 372, _font(22), _font(16)
    rows = (("现在的", None), ("甲 · 器物", "a"), ("乙 · 示效", "b"))

    def on_bg(img, k, bg_rgb, icon_rgb):
        img = img.resize((round(311 * k), round(316 * k)), Image.LANCZOS)
        tile = Image.new("RGB", img.size, bg_rgb)
        tile.paste(Image.new("RGB", img.size, icon_rgb), (0, 0), img)
        return tile

    def picture(key, name, ver):
        return build(key, ver) if ver else (_current(name) or Image.new("RGBA", CANVAS, (0, 0, 0, 0)))

    sheet = Image.new("RGB", (cols * (big + 12) + 12, 3 * (big + 56) + 16), (16, 22, 28))
    draw = ImageDraw.Draw(sheet)
    for r, (title, ver) in enumerate(rows):
        y0 = 12 + r * (big + 56)
        for c, (key, name, who, skill) in enumerate(ICONS):
            x0 = 12 + c * (big + 12)
            sheet.paste(on_bg(picture(key, name, ver), big / 311.0, (30, 36, 38), (236, 232, 220)), (x0, y0 + 34))
            draw.text((x0 + 2, y0 + 6), "%s · %s%s" % (who, skill, "（现在游戏里的）" if ver is None else ""), fill=(225, 222, 212), font=small)
    sheet.save(out_prefix + "_icons.png")

    z = 3                                  # 放大三倍
    tile_w, tile_h = 116 * z + 24, 116 * z + 44
    frame = Image.new("L", (116 * z, 116 * z), 0)
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, 116 * z - 1, 116 * z - 1), radius=26 * z, fill=255)
    ImageDraw.Draw(frame).rounded_rectangle((9 * z, 9 * z, 107 * z, 107 * z), radius=18 * z, fill=0)
    states = tuple((ver, charged) for charged in (True, False) for ver in (None, "a", "b"))
    game = Image.new("RGB", (cols * tile_w + 12, len(states) * tile_h + 16), (10, 14, 16))
    draw = ImageDraw.Draw(game)
    for r, (ver, charged) in enumerate(states):
        for c, (key, name, who, skill) in enumerate(ICONS):
            x0, y0 = 12 + c * tile_w, 12 + r * tile_h
            a = picture(key, name, ver).split()[3].resize((100, 102), Image.LANCZOS).resize((100 * z, 102 * z), Image.NEAREST)
            color = (152, 255, 115) if charged else (52, 52, 52)
            tile = Image.new("RGB", (116 * z, 116 * z), (12, 17, 18))
            tile.paste(Image.new("RGB", a.size, color), (8 * z, 7 * z), a)
            tile.paste(Image.new("RGB", tile.size, color), (0, 0), frame)
            game.paste(tile, (x0 + 12, y0 + 30))
            draw.text((x0 + 12, y0 + 4), "%s · %s" % (who, skill), fill=(150, 150, 150), font=small)
        label = "现在的" if ver is None else ("甲 器物" if ver == "a" else "乙 示效")
        draw.text((12 + cols * tile_w - 300, 12 + r * tile_h + 6), "%s · %s" % (label, "充满" if charged else "没充满"), fill=(240, 236, 220), font=font)
    game.save(out_prefix + "_ingame.png")
    return sheet.size, game.size


if __name__ == "__main__":
    if len(sys.argv) > 1:
        print(preview(sys.argv[1]))
    else:
        good = True
        for key, name, who, skill in ICONS:
            good = write(key) and good
        sys.exit(0 if good else 1)
