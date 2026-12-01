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
                   一跳变得够不着。想换换口味可以让相邻两关别定成同一种；不过竖着跳的距离是按没风摆的，
                   定成往上助力、往下吃力的风（北风、南风）以前，先让求解器把有风的两档重量一遍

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
    # ======== 第三章 节庆巡游：关变大了，每一关三四段，一段一个坑 ========
    # 设计上的三条规矩（都为了让长关里的锁不被高连击绕开）：每段锁前面先强制踩一下空格把连击清零；钥匙那一格除了正解的落脚点，
    # 别的格子都离它 3 格以外（有风的档里连击 10 顺风能跳到 3.5 格，所以灯道的最后一步和岸边隔满 4 格）；一关串起三四个"会栽的坑"，
    # 试玩者栽了就得从头再来（tools/puzzle_solver.gd 的试玩者模型量这个要多久）。
    # 风向定成竖着的（南风）：这一关全靠横着跳，顺风也绕不开锁；岸边那盏灯在灯道的下风头，想先收它逆风跳不过去
    # 第 9 关 巷陌（钓竿）：钓竿收走离你最远的两盏灯。四段：
    #   ① 食盒在起点左边：不先回头拿，走到后面就缺一步
    #   ② 学用钓竿：灯道走到头，钓竿就在道上，最远的两盏是右边两根木桩上的灯（够不着，只有钓竿收得走）；道下面两盏灯顺路收
    #   ③ 断桥（脆格上的灯，过去就断）过去是一段灯荒：踩一下空格连击清零
    #   ④ 岸边的莲蓬顺路跳上去拿（连击 1 → 4）才够得着两格外的小洲（连击 6）；亭子里的第二根钓竿离岸两格，先收岸边那盏就进不去了
    #      （最远的两盏是左边两根木桩上的灯）
    ("c3_1", "巷陌", 3, [
        "T                   T",
        "                  A",
        "",
        "BSoooAoo.bbo...oo o",
        "       oo      L  oP",
        "T                   T",
    ], 0, 6, {"moves": 1, "wind": "南风", "solution": ["0,3", "1,3", "2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "7,4", "8,4", "9,3", "10,3", "11,3", "14,3", "15,3", "15,4", "16,3", "18,3", "18,1", "18,3", "18,4", "19,4"]}),

    # 第 10 关 堡墙（铜钱、水车）：铜钱只开得起身边两格以内的墙。四段：
    #   ① 食盒在起点背后：两道墙开出来是四格空地，不先回头拿就缺步
    #   ② 第一枚铜钱开左边两格墙，断桥（脆格上的灯）过去是一格灯荒
    #   ③ 第二枚铜钱开右边两格墙；岸边的莲蓬顺路跳下去拿（连击 2 → 5）才够得着两格外的小洲（连击 6）
    #   ④ 亭子里的水车离岸两格：亭子边上三根木桩上的灯只有它收得走。亭子正下方那盏灯先收了，回头就得踩空
    ("c3_2", "堡墙", 3, [
        "                 TWT",
        "                 T",
        "SoCxxooobbo.Cxxoo o",
        "B            xxL  oP",
        "",
    ], 0, 6, {"moves": 3, "wind": "西风", "solution": ["0,3", "0,2", "1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "14,2", "15,2", "15,3", "16,2", "18,2", "18,0", "18,2", "18,3", "19,3"]}),

    # 第 11 关 城垛（捞网）：捞网把全盘的河灯朝你挪一格、挪两回，木桩上的灯也会被捞下来。捞网一动全盘的灯都变，所以放在最后一手。四段：
    #   ① 食盒在起点背后：不先回头拿，断口那两步就走不过去
    #   ② 斗笠在第二盏灯上面（不顺路）：灯道往前走，踩一下空格连击还在，才跳得到两格外那盏；走过了就回不去拿斗笠
    #   ③ 断口两格空地过去连击清零；岸边的莲蓬顺路跳下去拿（连击 1 → 4）才够得着两格外的小洲（连击 6）
    #   ④ 亭子里的捞网离岸两格：亭子正上方、左边两根木桩上的灯飞进手里，岸边那盏被挪到岸上；先收岸边那盏就进不去了
    ("c3_3", "城垛", 3, [
        "               T",
        "             T.N",
        "  H",
        "Sooooo. o ..oo o",
        "B           L  oP",
    ], 0, 6, {"moves": 1, "wind": "西风", "solution": ["0,4", "0,3", "1,3", "2,3", "2,2", "3,3", "4,3", "5,3", "6,3", "8,3", "10,3", "11,3", "12,3", "12,4", "13,3", "15,3", "15,1", "15,3", "16,4"]}),

    # 第 12 关 远巡（追影）：影子隔 4.5 秒踩一格你的脚印，开头等 12 秒。一条不回头的长路。三个坑都是"先后顺序"：
    #   ① 断桥过去：桥尾正上方两格那盏灯不用伞就够得着，要先把这边的灯收干净再拿纸伞——伞只管下一跳，
    #      拿完顺手去够那盏灯就浪费了（灯和伞哪个近先拿哪个，就栽在这儿）；拿着它飞过五格宽的水面到对岸（桥已经断了，回不去）
    #   ② 对岸一根柱子往上，顶上一条道往右；尽头一条三格长的"烟囱"下去（连击 10 可以直接跳到最深那格，省两步），下去要踩空、连击清零。
    #      烟囱底下的灯道分两步：先跳下去拿莲蓬（连击 1 → 4）再收右边那盏（连击 5）才够得着岸边（连击 6）；先收右边那盏，
    #      回头就得踩空，莲蓬白拿
    #   ③ 岸边的小洲连着亭子里的钓竿（离岸两格）和岸边那盏灯：先收岸边那盏，连击清零，就进不去亭子了。最远的两盏是左上角两根木桩上的灯
    ("c3_4", "远巡", 3, [
        "T",
        "T",
        "            ooooo",
        "            o   .",
        "      o     o   .  A",
        "            o   .",
        "SoooobbU    o   oo o",
        "                L  oP",
    ], 0, 6, {"moves": 4, "wind": "西风", "twists": [{"shadow": {"pace": 4.5, "delay": 12.0}}], "solution": ["1,6", "2,6", "3,6", "4,6", "5,6", "6,6", "6,4", "7,6", "12,6", "12,5", "12,4", "12,3", "12,2", "13,2", "14,2", "15,2", "16,2", "16,5", "16,6", "16,7", "17,6", "19,6", "19,4", "19,6", "19,7", "20,7"]}),




    # ======== 第四章 夜深：一关里四五样道具、四五个坑，三台不动脑的对手全得输；步数只多给一步 ========
    # 第 13 关 渡口（斗笠、纸伞、莲蓬、钓竿）：过不回头的水面以前，这一边的事得先做完。
    #   ① 灯道第七格是一格宽的缺口，过后隔一格水才是下一盏灯：先踩缺口，连击清零，就再也够不着它了（回不去，只能重来）；
    #      先绕到缺口前一盏灯正上方拿斗笠，从斗笠上跳到缺口上，斗笠挡一下，连击保得住
    #   ② 断桥两格过去是纸伞：纸伞正上方两格那盏灯够得着，纸伞离得更近——先拿伞再回头够它，伞就浪费了，
    #      四格宽的水面飞不过去（断桥已经断了，回不去）
    #   ③ 对岸三格灯荒把连击清零：两盏灯夹着莲蓬，后面那盏跟莲蓬一样近——先收灯，斜着那一跳就够不着了，只能重来
    #   ④ 灯道尽头是亭子里的钓竿（离岸两格）和岸边那盏灯（正下方）：先收岸边那盏，连击清零，进不了亭子；
    #      最远的两盏是左上角两根木桩上的灯，钓竿必须在全盘只剩它们的时候拿
    ("c4_1", "渡口", 4, [
        "TT",
        "            o",
        "       H                          A",
        " Soooooo. obbU    oo...ooo",
        "                        L  o..ooooo",
        "                                  oP",
    ], 0, 6, {"moves": 4, "wind": "西风", "solution": ["2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "7,2", "8,3", "10,3", "11,3", "12,3", "12,1", "13,3", "18,3", "19,3", "22,3", "23,3", "24,3", "24,4", "25,3", "27,4", "29,4", "30,4", "31,4", "32,4", "33,4", "34,4", "34,2", "34,4", "34,5", "35,5"]}),
    # 第 14 关 钓矶（斗笠、纸伞、莲蓬、钓竿）：一关四段，段段要算先后。
    #   ① 断桥两格过去是纸伞，纸伞上方两格那盏灯够得着——先拿伞，伞就浪费在它身上，四格水飞不过去
    #   ② 对岸三格灯荒把连击清零，再接一排灯；灯道尽头是一格缺口（过后隔一格水）：从缺口前一盏灯正上方拿斗笠，
    #      从斗笠上跳到缺口上才保得住连击，两格外的下一盏才够得着
    #   ③ 两格灯荒之后：两盏灯夹着莲蓬，后面那盏跟莲蓬一样近——先收灯，斜着那一跳就够不着了
    #   ④ 灯道尽头是亭子里的钓竿（离岸两格）和岸边那盏灯（正下方）：先收岸边那盏，连击清零，进不了亭子；
    #      最远的两盏是左上角两根木桩上的灯
    ("c4_2", "钓矶", 4, [
        "TT",
        "         o",
        "                        H                A",
        " SoooooobbU    o...oooooo. o..ooo",
        "                               L  o..ooooo",
        "                                         oP",
    ], 0, 6, {"moves": 5, "wind": "西风", "solution": ["2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "8,3", "9,3", "9,1", "10,3", "15,3", "18,3", "19,3", "20,3", "21,3", "22,3", "23,3", "24,3", "24,2", "25,3", "27,3", "29,3", "30,3", "31,3", "31,4", "32,3", "34,4", "36,4", "37,4", "38,4", "39,4", "40,4", "41,4", "41,2", "41,4", "41,5", "42,5"]}),
    # 第 15 关 捞月（纸伞、莲蓬、钓竿、捞网）：一关四段，最后靠捞网把木桩上的灯捞回来。
    #   ① 断桥两格过去是纸伞，纸伞上方两格那盏灯够得着——先拿伞，伞就浪费在它身上，四格水飞不过去
    #   ② 对岸两格灯荒之后：两盏灯夹着莲蓬，后面那盏跟莲蓬一样近——先收灯，斜着那一跳就够不着了
    #   ③ 灯道尽头是亭子里的钓竿（离岸两格）和岸边那盏灯（正下方）：先收岸边那盏，连击清零，进不了亭子
    #   ④ 最后一手是捞网：左上方两根木桩上的灯落不了脚，得靠它朝你挪两回才收得回来
    ("c4_3", "捞月", 4, [
        "TT",
        "       o",
        "                             A      T",
        " SoooobbU    o....ooo             T.N",
        "                   L  o..ooooo",
        "                             oooooo o",
        "                                     P",
    ], 0, 6, {"moves": 7, "wind": "西风", "solution": ["2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "7,1", "8,3", "13,3", "15,3", "16,3", "17,3", "18,3", "19,3", "19,4", "20,3", "22,4", "24,4", "25,4", "26,4", "27,4", "28,4", "29,4", "29,2", "29,4", "29,5", "30,5", "31,5", "32,5", "33,5", "34,5", "36,5", "36,3", "36,5", "37,6"]}),
    ("c4_4", "旱埠", 4, [
        "",
        "                    o",
        "       E",
        " Soooooo... oobbbbobbU    oobbbbo P",
        "              o             o",
    ], 0, 6, {"moves": 3, "wind": "西风", "solution": ["2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "7,2", "9,3", "10,3", "12,3", "13,3", "14,3", "15,3", "14,4", "16,3", "17,3", "18,3", "19,3", "20,3", "20,1", "21,3", "26,3", "27,3", "28,3", "29,3", "28,4", "30,3", "31,3", "32,3", "34,3"]}),
    # 第 17 关 石巷（纸伞、铜钱、莲蓬、钓竿）：巷子堵死的地方，得花钱买路。
    #   ① 断桥两格过去是纸伞，纸伞上方两格那盏灯够得着——先拿伞，四格水就飞不过去
    #   ② 对岸两格灯荒之后是一道堵死的石巷：铜钱就摆在墙跟前，两格石墙让开才走得过去（铜钱只开得起身边的墙）
    #   ③ 石墙后头连击重新攒：两盏灯夹着莲蓬，后面那盏跟莲蓬一样近——先收灯，斜着那一跳就够不着了
    #   ④ 灯道尽头是亭子里的钓竿（离岸两格）和岸边那盏灯（正下方）：先收岸边那盏，连击清零，进不了亭子；
    #      最远的两盏是左上角两根木桩上的灯
    ("c4_5", "石巷", 4, [
        "TT",
        "         o",
        "                                 A",
        " SoooooobbU    o...Cxxooo",
        "                       L  o..ooooo",
        "                                 oP",
    ], 0, 6, {"moves": 6, "wind": "西风", "solution": ["2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "8,3", "9,3", "9,1", "10,3", "15,3", "18,3", "19,3", "20,3", "21,3", "22,3", "23,3", "23,4", "24,3", "26,4", "28,4", "29,4", "30,4", "31,4", "32,4", "33,4", "33,2", "33,4", "33,5", "34,5"]}),
    ("c4_6", "九曲", 4, [
        "TT",
        "            o",
        "       H                                  AP",
        "BSoooooo. obbU    o...Cxxooooo..ooo",
        "                                 L  ooooooo",
        "                                          o",
    ], 0, 6, {"moves": 3, "wind": "西风", "solution": ["0,3", "1,3", "2,3", "3,3", "4,3", "5,3", "6,3", "7,3", "7,2", "8,3", "10,3", "11,3", "12,3", "12,1", "13,3", "18,3", "21,3", "22,3", "23,3", "24,3", "25,3", "26,3", "27,3", "28,3", "29,3", "31,3", "32,3", "33,3", "33,4", "34,3", "36,4", "37,4", "38,4", "39,4", "40,4", "41,4", "42,4", "42,5", "42,2", "43,2"]}),
    # ======== 小鼓手·鼓点：连击涨得慢（每点 +0.14 格），鼓声里长出莲蓬。每关的锁都要放技能才解得开 ========
    # ikk_1 起势（教学，只留一种时机）：收满 5 盏灯鼓就响了，变出一枚莲蓬，放在身边一格空地上——放的那一下连击清零，
    #   跳上去拿了回到 3。灯道尽头的空地过去是两盏灯、一步斜跳；小鼓手斜跳要连击 3，踩空地过去只有 2 点，莲蓬带过去才够
    ("ikk_1", "起势", 1, [
        "",
        "         oooP",
        "Sooooo.oo",
    ], 0, 6, {"moves": 3, "wind": "北风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,1", "10,1", "11,1", "12,1"], "skill_steps": [5]}),
    ("ikk_2", "慢板", 1, [
        "",
        "",
        "Sooooo..ooooo..ooooo..ooP",
    ], 0, 6, {"moves": 5, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "7,2", "8,2", "9,2", "10,2", "11,2", "12,2", "13,2", "14,2", "14,2", "15,2", "16,2", "17,2", "18,2", "19,2", "21,2", "22,2", "23,2", "24,2"], "skill_steps": [13]}),
    # 小鼓手·第 3 关「点子」：莲蓬带过去的 3 点，是数着用的。
    #   灯道尽头一格空地，过去 4 盏灯，再跳两格。跳两格要连击 7：踩空地过去，4 盏才攒到 4；
    #   莲蓬放在空地上跳过去，3 点带过去，4 盏正好 7。鼓一响（收满 5 盏）就该放——先踩过去，回不了头
    ("ikk_3", "点子", 1, [
        "",
        "",
        "Sooooo.oooo ooP",
    ], 0, 6, {"moves": 2, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "13,2", "14,2"], "skill_steps": [5]}),
    # 小鼓手·第 4 关「催拍」：鼓催得紧，第二回先握住。
    #   过了第一道锁，鼓又响了——眼前是两格灯荒，莲蓬放头一格能省一步。可后面只有 4 盏灯，充不回来；
    #   握到第二格空地前再放：带着 3 点过去，收两盏灯，逆风也斜跳得过去
    ("ikk_4", "催拍", 1, [
        "",
        "",
        "Sooooo.oooo o..oooo.oo",
        "                      ooP",
    ], 0, 6, {"moves": 4, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "14,2", "15,2", "16,2", "17,2", "18,2", "19,2", "19,2", "20,2", "21,2", "22,3", "23,3", "24,3"], "skill_steps": [7, 19]}),
    ("ikk_5", "快板", 2, [
        "",
        "",
        "Sooooo.oooo o.o o..ooooo.oo",
        "                           ooP",
    ], 0, 6, {"moves": 4, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "14,2", "16,2", "18,2", "19,2", "20,2", "21,2", "22,2", "23,2", "24,2", "24,2", "25,2", "26,2", "27,3", "28,3", "29,3"], "skill_steps": [7, 22]}),
    # 小鼓手·第 6 关「换鼓」：两枚莲蓬，两种规矩。
    #   场上的莲蓬拿了连击 +3，不清零；鼓里的莲蓬放下去连击先清零，拿了才回到 3。
    #   灯荒过后收 4 盏灯，场上的莲蓬正好把你送到 7，跳两格——这时候鼓也响着，可鼓里的替不了它
    ("ikk_6", "换鼓", 2, [
        "",
        "",
        "Sooooo.oooo o..ooooL o..ooooo.oo",
        "                                ooP",
    ], 0, 6, {"moves": 4, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "14,2", "15,2", "16,2", "17,2", "18,2", "19,2", "21,2", "23,2", "24,2", "25,2", "26,2", "27,2", "28,2", "29,2", "29,2", "30,2", "31,2", "32,3", "33,3", "34,3"], "skill_steps": [5, 25]}),
    ("ikk_7", "闷鼓", 2, [
        "",
        "",
        "Sooooo.oooo o..oooHooo.o o..oooo.oooo oP",
    ], 0, 6, {"moves": 5, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "5,2", "6,2", "6,2", "7,2", "8,2", "9,2", "10,2", "12,2", "14,2", "15,2", "16,2", "17,2", "18,2", "19,2", "20,2", "21,2", "22,2", "23,2", "25,2", "27,2", "28,2", "29,2", "30,2", "31,2", "32,2", "32,2", "33,2", "34,2", "35,2", "36,2", "38,2", "39,2"], "skill_steps": [7, 30]}),
    # 小鼓手·第 8 关「鼓亭」：更鼓响了，亭子里限时。
    #   谜题不重：灯荒过去，一格空地、两盏灯、一步逆风斜跳。鼓是满的，别磨蹭
    ("ikk_8", "鼓亭", 2, [
        "",
        "                ooP",
        "Sooooo..ooooo.oo",
    ], 0, 6, {"moves": 3, "wind": "南风", "for": "ikk", "solution": ["1,2", "2,2", "3,2", "4,2", "5,2", "6,2", "7,2", "8,2", "9,2", "10,2", "11,2", "12,2", "13,2", "13,2", "14,2", "15,2", "16,1", "17,1", "18,1"], "twists": [{"drum": {"seconds": 86.0}}], "skill_steps": [12]}),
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
        # 角色关：解法里哪几步是放技能（不是跳）；这一关最多放几次；货郎担子里是什么（字符画里的一个字母）
        if extra.get("skill_steps"):
            lines.append("skill_steps = Array[int](%s)" % ("[" + ", ".join(str(int(i)) for i in extra["skill_steps"]) + "]"))
        if "skill_limit" in extra:
            lines.append("skill_limit = %d" % int(extra["skill_limit"]))
        if extra.get("pedlar_item"):
            lines.append('pedlar_item = "%s"' % extra["pedlar_item"])
        if extra.get("for"):
            lines.append('for_character = "%s"' % extra["for"])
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
    base_dir = os.path.join(root, "resources", "campaign")
    os.makedirs(base_dir, exist_ok=True)
    total = 0
    written = {}                     # 目录 → 写了几个
    for level in LEVELS:
        name, title, chapter, rows, fish, credits = level[:6]
        extra = level[6] if len(level) > 6 else {}
        # "for"：这一关是给哪个角色画的（角色资源的文件名）。写进 resources/campaign/<角色>/；
        # 不写就是谁都能玩的，写进 resources/campaign/ 本身
        who = extra.get("for", "")
        out_dir = os.path.join(base_dir, who) if who else base_dir
        os.makedirs(out_dir, exist_ok=True)
        kinds = validate(name, rows, extra.get("lanes", []), extra.get("forced_start", False), any(ch in DRAWN for r in rows for ch in r))
        total += 1
        with open(os.path.join(out_dir, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
            f.write(tres(title, chapter, rows, fish, credits, extra))
        written[os.path.relpath(out_dir, root)] = written.get(os.path.relpath(out_dir, root), 0) + 1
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
    print("校验通过并写出 %d 个关卡文件：%s" % (total, "，".join("%s %d 个" % (d, n) for d, n in sorted(written.items()))))


if __name__ == "__main__":
    main()
