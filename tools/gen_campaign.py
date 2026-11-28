#!/usr/bin/env python3
"""主线关卡的唯一定义处：18 张棋盘（前三章各 4 关，第四章 6 关），还有各关自己带的规矩、岔路、谜题。

两种关：
  生成的关（第 1、2 关）：只写棋盘，灯和道具由生成器摆（scripts/board_gen.gd），保证有一条一步不错就能收齐的路线。
  谜题关（第 3 关起）：灯和道具直接画在字符画上，一格一件，不经过生成器。灯链断成几座灯岛，岛之间是只有某件道具
    才解得开的锁——难在哪里、要动哪根脑子，画的时候就定好了。tools/puzzle_solver.gd 逐关核对：解得出、每把钥匙都必须、
    不动脑的打法过不了、活路有多窄。字符画里只要有下面任何一个"东西"，这一关就是谜题关：
    o 灯        O 大灯        T 木桩上的灯（格子是障碍，落不了脚）        b 脆格上的灯（桥面）
    U 纸伞      L 莲蓬        E 草鞋        H 斗笠        B 食盒
    A 钓竿      N 捞网        W 水车        C 铜钱
  谜题关元组的第 7 个元素里写：
    moves          这一步数预算（进来就是这么多；难度档再加减）。不给就是 5
    solution       求解器算出来的一条解法 ["x,y", …]（字符画坐标）。tools/playtest/agent.sh a7 puzzles 会把它打出来，
                   贴回这里；真机机器人和测试照着它走
    brittle_regrows 为真脆格碎了会长回来。不给是假的：谜题关里过去就断，才是真的单向门
    wind           这一关刮什么风（有风向的档才用）："北风" "南风" "东风" "西风"。名字照老说法记的是从哪边来：
                   北风从画面顶上往近处刮，西风从左往右刮。谜题关自己定，不让种子抽：逆风少跳半格，会把刚好够得着的
                   一跳变得够不着。相邻两关别定成同一种

棋盘用字符画表示，一行一个字符串，x 向右、z 向下：
    .   普通格          空格 水（没有格子）
    S   起点（整张图只能有一个）       P   终点传送门（只能有一个）
    c   脆格：离开后碎掉，过一会儿重新长出来（谜题关里不长回来）
    x   障碍：不能落上去
    s   补给格：踩上去不扣步数，反而加步数，每格每关一次

生成的关，起点旁边至少要有两个能走的格子：开局只有一条路可走的话，第一步就是被逼的。

第四章起，一关可以带自己的规矩（一条规矩一个字典，写在元组第 7 个元素里）和岔路：
    {"twists": [{"drum": {"seconds": 60.0}}]}                 更鼓：这一关限时 60 秒
    {"twists": [{"shadow": {"pace": 4.0, "delay": 12.0}}]}    追影：影子隔 4 秒踩一格你的脚印，开头等 12 秒
    {"lanes": [(0, 1), (3, 4)]}                               岔路：地图分成几条道（头一行、末一行，两头都算），每条道各摆一条路线
    {"forced_start": True}                                    明知道起点旁边只有一条道（九曲的入口），别按"开局只有一条路"报错
规矩的实现是 scripts/twists/ 里一个文件一条（LevelTwist）；难度档不添规矩，只管松紧（Ruleset 的 twist_time_mul、twist_chase_mul）。

运行这个脚本会先校验所有棋盘，再把它们写成 Godot 的资源文件 resources/campaign/*.tres。
只用到标准库。用法: python3 gen_campaign.py <工程根目录>
"""
import os
import sys

# (文件名, 关卡名, 章, 棋盘, 吃几条鱼开传送门, 起始资源数)
LEVELS = [
    # 第一章：只看形状，学会"连击越大跳得越远"
    ("c1_1", "石步", 1, [
        "S....",
        ".....",
        "....P",
    ], 6, 5),
    ("c1_2", "环桥", 1, [
        " ..... ",
        " .   . ",
        ".S....P",
        " .   . ",
        " ..... ",
    ], 7, 5),
    # 第一章后半、第二章：谜题关。灯和道具画在字符画上，岛之间是只有某件道具才解得开的锁（文件开头的说明）。
    # 步数是中等档的预算；每关一条解法由 tools/puzzle_solver.gd 算出来贴在 solution 里
    # 第 3 关 荷塘：第一次拿道具。斗笠挡一次踩空：踩完那一格空格连击还在，才跳得到小洲上的远灯。
    #   斗笠在岔路口（不顺路）：最近灯就跳的打法会跳过它
    ("c1_3", "荷塘", 1, [
        "   H",
        "Soooo",
        "     o",
        "     .",
        " ",
        "     o",
        "     P",
    ], 0, 6, {"moves": 2, "wind": "北风", "solution": ["1,1", "2,1", "3,1", "3,0", "4,1", "5,2", "5,3", "5,5", "5,6"]}),
    # 第 4 关 十字河：食盒补三步。四格空地直接走过去要 4 步，只给 3 步；食盒在起点背后，得先回头拿
    #   （拿完踩回起点那一格还花一步）。最近灯就跳的打法一路往右，走到半路没步数
    ("c1_4", "十字河", 1, [
        " BSoo....oP",
    ], 0, 6, {"moves": 3, "wind": "南风", "solution": ["1,0", "2,0", "3,0", "4,0", "5,0", "6,0", "7,0", "8,0", "9,0", "10,0"]}),
    # 第 5 关 断桥：纸伞跨过四格水面（跳 5 格）。到伞那儿连击得有 5：桥面两盏灯算上，灯块五盏里至少收四盏——
    #   一路往右收（最近灯的走法）只收得到三盏，跳不过去；桥面的脆格过去了就断，回头补灯要踩空格
    ("c2_1", "断桥", 2, [
        "SooobbU    oP",
        " oo",
    ], 0, 6, {"moves": 2, "wind": "北风", "solution": ["1,0", "2,0", "1,1", "2,1", "3,0", "4,0", "5,0", "6,0", "11,0", "12,0"]}),
    # 第 6 关 回廊：莲蓬只在头两盏灯旁边够得着，收完三盏灯再回头就回不去了（回来要踩空格，连击清零）。
    #   过对岸要连击 5：三盏灯不够，得带着莲蓬的 3 点。一路顺着灯收过去的走法到岸边才发现已晚了
    ("c2_2", "回廊", 2, [
        ".",
        "Sooo oP",
        " L",
    ], 0, 6, {"moves": 2, "wind": "南风", "solution": ["1,1", "1,2", "2,1", "3,1", "5,1", "6,1"]}),
    # 第 7 关 碑林：草鞋踩空不清连击。连击 5 时跳过一格、再踩一格空格（两次踩空），然后要跳 2 格才够得着下一盏灯：
    #   斗笠只挡一下，不够；草鞋在灯链前半的岔路口，错过就回不去
    ("c2_3", "碑林", 2, [
        "  E",
        "Sooooo..",
        "       .",
        " ",
        "       o",
        "       P",
    ], 0, 6, {"moves": 4, "wind": "北风", "solution": ["1,1", "2,1", "2,0", "3,1", "4,1", "5,1", "7,1", "7,2", "7,4", "7,5"]}),
    # 第 8 关 鼓亭：水车摆在亭子正中，四周是木桩上的灯（落不了脚，只有它收得走）。亭子离岸正好 2 格，连击攒到 5 才跳得进去。
    #   顺着灯走到岸边那格（连击 5）时水车亮了：这时候跳进去，四盏全收；先去拿岸边下面那盏灯，就连击够了也够不着亭子了
    #   （得回头踩空格，连击清零）。规矩关，带更鼓；解法 9 步，每步想 3 秒要过得去
    ("c2_4", "鼓亭", 2, [
        "     T",
        "    TWT",
        "     T",
        "SoooooP",
        "    o",
    ], 0, 6, {"moves": 2, "wind": "南风", "twists": [{"drum": {"seconds": 40.0}}],
                   # 四盏灯、岸边下面那盏、岸边 (5,3)（连击 6）、亭子、(5,3)、水车口：一步空格都不用踩
                   "solution": ["1,3", "2,3", "3,3", "4,3", "4,4", "5,3", "5,1", "5,3", "6,3"]}),
    # 第四章：换了样子的棋盘，每一关带一条自己的规矩（前两关先不带、只带更鼓，让人换个玩法缓一缓）
    #   鹭洲是一串小岛，岛和岛之间垫了一格垫脚石（岛链靠连击 5 才跳得过去，随手玩只有四成过得去）；
    #   歧渡两条道各摆一条路线，走哪边自己挑，还带着更鼓；回澜是一个环，影子沿着环追；
    #   盘香从外往里绕；对岸中间一道脆格桥，影子从桥那头追过来；九曲是折来折去的九条道，更鼓和影子一起
    ("c4_1", "鹭洲", 4, [
        "S...    ",
        "....c...",
        "     ....c...",
        "          ...P",
    ], 14, 6),
    ("c4_2", "歧渡", 4, [
        ".c.c.c.c.c",
        "cccccccccc",
        "S.xxxxxx.P",
        "..........",
        "....c....c",
    ], 10, 6, {"twists": [{"drum": {"seconds": 60.0}}], "lanes": [(0, 1), (3, 4)]}),
    ("c4_3", "回澜", 4, [
        ".........",
        ".       .",
        "S       P",
        ".       .",
        ".........",
    ], 10, 6, {"twists": [{"shadow": {"pace": 4.0, "delay": 12.0}}]}),
    ("c4_4", "盘香", 4, [
        "S........",
        ".xxxxxxx.",
        ".....c.x.",
        ".xxxxx.x.",
        ".xccPx.x.",
        ".xxxxx.x.",
        ".x.cc..x.",
        ".xxxxxxx.",
        ".........",
    ], 10, 6),
    ("c4_5", "对岸", 4, [
        "S....     .....",
        ".....ccc.....",
        ".....     ...P",
    ], 12, 6, {"twists": [{"shadow": {"pace": 4.3, "delay": 10.0}}]}),
    ("c4_6", "九曲", 4, [
        "S........",
        "xxxxxxxx.",
        ".........",
        ".xxxxxxxx",
        ".........",
        "xxxxxxxx.",
        ".........",
        ".xxxxxxxx",
        "........P",
    ], 14, 6, {"twists": [{"drum": {"seconds": 78.0}}, {"shadow": {"pace": 3.8, "delay": 14.0}}],
               # 入口只有一条道：第一步只能往右跳到头一盏灯上（摆棋的会把它摆在紧挨起点的那一格）
               "forced_start": True}),
]

# 规矩的名字 → 实现它的脚本、要写进文件的参数（按这个顺序）
TWISTS = {
    "drum": ("res://scripts/twists/twist_drum.gd", ("seconds",)),
    "shadow": ("res://scripts/twists/twist_shadow.gd", ("pace", "delay")),
}

# 每章一个主色，取的是传统颜料色，也是这一章的景色（水面、够得着的格子都跟着这个颜色走）：
#   第 1 章 水乡生活：石绿（青绿的河水）   第 2 章 家族传承：赭石（灯火映着的暖色）
#   第 3 章 节庆巡游：朱砂（一片红）   第 4 章 更鼓与影子：靛青（后半夜的天）
WINDS = {"北风": (0, 1), "南风": (0, -1), "东风": (-1, 0), "西风": (1, 0)}

CHAPTER_COLORS = {
    1: "Color(0.13, 0.52, 0.44, 1)",
    2: "Color(0.70, 0.45, 0.16, 1)",
    3: "Color(0.80, 0.20, 0.13, 1)",
    4: "Color(0.24, 0.32, 0.6, 1)",
}
WALKABLE = set(".SPcs")
# 谜题关画在字符画上的东西（和 scripts/board_gen.gd 的 MAP_THINGS 一致）
DRAWN = set("oObTULEHBANWC")
LAMPS = set("oObT")
# 跳跃范围：1.0 + 0.1 的余量，再加满连击的 2.0，即最远约 3.1 格；这里按 3.1 的平方算
MAX_JUMP2 = 3.1 * 3.1


def drawn(rows):
    """这张字符画里画了几盏灯（谜题关水车要的盏数就是它）"""
    return sum(ch in LAMPS for row in rows for ch in row)


def validate(name, rows, lanes, forced_start=False, puzzle=False):
    """检查一张棋盘：恰好一个起点和一个传送门，且所有能走的格子四方向连通；岔路的每一道都要落在图的行数里。
    forced_start 为真时，起点旁边只有一个能走的格子也不报错。
    puzzle 为真（谜题关）：不查"满连击也跳得到每一格"和"起点旁边有两个格子"——灯岛之间本来就隔着跳不过去的锁，
    能不能过由求解器核对"""
    starts = [(x, z) for z, row in enumerate(rows) for x, ch in enumerate(row) if ch == "S"]
    portals = [(x, z) for z, row in enumerate(rows) for x, ch in enumerate(row) if ch == "P"]
    if len(starts) != 1:
        raise SystemExit("%s: 起点应有 1 个，实际 %d 个" % (name, len(starts)))
    if len(portals) != 1:
        raise SystemExit("%s: 传送门应有 1 个，实际 %d 个" % (name, len(portals)))
    bad = sorted({ch for row in rows for ch in row} - WALKABLE - set("x ") - DRAWN)
    if bad:
        raise SystemExit("%s: 有不认识的字符 %s" % (name, bad))
    cells = {(x, z) for z, row in enumerate(rows) for x, ch in enumerate(row) if ch in WALKABLE or ch in DRAWN}
    # 开局要有得选：起点旁边至少有两个能走的格子，否则第一步就是被逼的
    sx, sz = starts[0]
    around = sum(((sx + dx, sz + dz) in cells) for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)))
    if around < 2 and not forced_start and not puzzle:
        raise SystemExit("%s: 起点旁边只有 %d 个能走的格子，开局只有一条路可走" % (name, around))
    # 按"满连击时最大能跳约 3 格"来判连通：只要求相邻一步能走到的格子必须四方向相连，
    # 隔着沟的岛允许存在，但沟的宽度不能超过一跳
    seen, queue = {starts[0]}, [starts[0]]
    while queue:
        x, z = queue.pop()
        for nx, nz in cells:
            if (nx, nz) not in seen and (nx - x) ** 2 + (nz - z) ** 2 <= MAX_JUMP2:
                seen.add((nx, nz))
                queue.append((nx, nz))
    if seen != cells and not puzzle:
        lost = sorted(cells - seen)
        raise SystemExit("%s: 有 %d 个能走的格子连满连击也跳不到，例如 %s" % (name, len(lost), lost[:4]))
    for first, last in lanes:
        if not (0 <= first <= last < len(rows)):
            raise SystemExit("%s: 岔路的一道是第 %d 到 %d 行，这张图只有 %d 行" % (name, first + 1, last + 1, len(rows)))
    kinds = {ch: sum(row.count(ch) for row in rows) for ch in ".SPcsx"}
    kinds["灯"] = drawn(rows)
    return kinds


def num(value):
    """数写成 Godot 资源文件里的样子：整数还是整数，小数点后至少留一位"""
    return "%d" % value if isinstance(value, int) else repr(float(value))


def tres(title, chapter, rows, fish, credits, extra):
    twists = extra.get("twists", [])
    ext = ['[ext_resource type="Script" path="res://scripts/level_resource.gd" id="1_lr"]']
    subs = []
    if twists:
        ext.append('[ext_resource type="Script" path="res://scripts/twists/level_twist.gd" id="2_tw"]')
        for i, twist in enumerate(twists):
            (kind, params), = twist.items()
            script, order = TWISTS[kind]
            sid = "%d_t" % (3 + i)
            ext.append('[ext_resource type="Script" path="%s" id="%s"]' % (script, sid))
            sub = ['[sub_resource type="Resource" id="Twist%d"]' % i, 'script = ExtResource("%s")' % sid]
            sub += ["%s = %s" % (key, num(params[key])) for key in order]
            subs.append("\n".join(sub))
    lines = ['[gd_resource type="Resource" script_class="LevelResource" load_steps=%d format=3]' % (1 + len(ext) + len(subs)),
             ""] + ext + [""]
    for sub in subs:
        lines += [sub, ""]
    lines += ["[resource]",
              "script = ExtResource(\"1_lr\")",
              "level_name = \"%s\"" % title,
              "chapter = %d" % chapter,
              "map = Array[String](%s)" % json_strings(rows),
              "base_color = %s" % CHAPTER_COLORS[chapter],
              "fish_before_end_portal = %d" % fish,
              "starting_credits = %d" % credits]
    lanes = extra.get("lanes", [])
    if lanes:
        lines.append("lanes = Array[Vector2i](%s)" % ("[" + ", ".join("Vector2i(%d, %d)" % lane for lane in lanes) + "]"))
    if extra.get("forced_start"):
        lines.append("forced_start = true")
    is_puzzle = any(ch in DRAWN for row in rows for ch in row)
    if is_puzzle:
        lines.append("puzzle = true")
        lines.append("max_moves_left = %d" % int(extra.get("moves", 5)))
        lines.append("brittle_regrows = %s" % ("true" if extra.get("brittle_regrows") else "false"))
        if extra.get("solution"):
            pts = ["Vector2i(%d, %d)" % (int(c.split(",")[0]), int(c.split(",")[1])) for c in extra["solution"]]
            lines.append("solution = Array[Vector2i](%s)" % ("[" + ", ".join(pts) + "]"))
        if extra.get("wind"):
            if extra["wind"] not in WINDS:
                raise SystemExit("%s: 不认识的风向 %s（只有 %s）" % (name, extra["wind"], "、".join(WINDS)))
            lines.append("wind = Vector2i(%d, %d)" % WINDS[extra["wind"]])
    if twists:
        lines.append('twists = Array[ExtResource("2_tw")](%s)' % ("[" + ", ".join('SubResource("Twist%d")' % i for i in range(len(twists))) + "]"))
    lines.append("")
    return "\n".join(lines)


def json_strings(rows):
    # Godot 的字符串字面量与 JSON 一致：双引号包裹，反斜杠和双引号要转义
    def q(s):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'
    return "[" + ", ".join(q(r) for r in rows) + "]"


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    out_dir = os.path.join(root, "resources", "campaign")
    os.makedirs(out_dir, exist_ok=True)
    total = 0
    for level in LEVELS:
        name, title, chapter, rows, fish, credits = level[:6]
        extra = level[6] if len(level) > 6 else {}
        kinds = validate(name, rows, extra.get("lanes", []), extra.get("forced_start", False), any(ch in DRAWN for r in rows for ch in r))
        total += 1
        with open(os.path.join(out_dir, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
            f.write(tres(title, chapter, rows, fish, credits, extra))
        rules = "".join(sorted(twist for twist_dict in extra.get("twists", []) for twist in twist_dict))
        more = ""
        if extra.get("twists"):
            more += "；规矩 " + "、".join(
                kind + " " + "/".join("%s %s" % (key, num(params[key])) for key in TWISTS[kind][1])
                for twist_dict in extra["twists"] for kind, params in twist_dict.items())
        if extra.get("lanes"):
            more += "；岔路 %d 条道" % len(extra["lanes"])
        puzzle = kinds["灯"] > 0
        if puzzle:
            more += "；谜题关：画了 %d 盏灯，步数 %d%s%s" % (kinds["灯"], int(extra.get("moves", 5)),
                                                 "，解法 %d 步" % len(extra["solution"]) if extra.get("solution") else "，还没贴解法",
                                                 "，" + extra["wind"] if extra.get("wind") else "")
        print("%-5s %-9s 第%d章  %2d 行 × 宽 %-2d  能走 %2d 格（脆格 %d 补给 %d）障碍 %2d  鱼 %2d  资源 %d%s" % (
            name, title, chapter, len(rows), max(len(r) for r in rows),
            kinds["."] + kinds["S"] + kinds["P"] + kinds["c"] + kinds["s"], kinds["c"], kinds["s"], kinds["x"],
            kinds["灯"] if puzzle else fish, credits, more))
    print("校验通过并写出 %d 个关卡文件到 %s" % (total, os.path.relpath(out_dir, root)))


if __name__ == "__main__":
    main()
