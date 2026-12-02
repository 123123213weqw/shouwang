# 角色关怎么画

每个角色一套自己的官卡（第 3 到 18 关那 16 张谜题；头两关石步、环桥是共用的生成关，`LevelResource.load_campaign` 会把它们接在各角色自己的关前面）。
`<角色>_<序号>.py` 的序号是这套里的（`ikk_1` 在游戏里是第 3 关），`cycle.sh` 自己换算。文件都在这儿：

| 文件 | 干什么 |
|---|---|
| `<角色>_<序号>.py` | 一张图。`python3 ikk_1.py` 打印出 `tools/gen_campaign.py` 里那一条；`show` 打印带行列号的图；`final` 带上 `builds/character_levels/` 里找到的解法 |
| `grid.py` | 按坐标拼字符画。同一格写两次会报错（防止把一盏灯悄悄盖成空格） |
| `mk.py` | `entry(...)`：把图、步数、风向、给谁画的拼成一条 |
| `check.py` | 本地按规矩走一条路线用的规矩（`check`、`check_skill`） |
| `walk.py` | 本地走一条路线，不开游戏、不连服务器：`python3 walk.py ikk_1 1,2 2,2 … skill:6,2 …`（放技能写 `skill:x,y`）。走不通退出码是 1。正路、不放技能、放错地方各走一遍 |
| `model.py` | 本地的穷举求解器和试玩者模型，照 `tools/puzzle_solver.gd`、`scripts/board_sim.gd` 翻的：`python3 tools/playtest/character_levels/model.py nohz_9`，一秒到几秒出解法、最省步数、时机、对手、活路、试玩者栽几回（`tiers=normal model=0 minmoves=0` 省时间，`extrace=1` 看试玩者怎么栽的，`route="1,3 2,3 skill …"` 照一条路线走一遍）。纯 Python，不是编译。数字和服务器一一对应，可它**不是把关**：规矩是第二份拷贝，`board_sim.gd` 改了要跟着改；定稿还得走 `cycle.sh` |
| `setlevel.py` | 把一条换进 `tools/gen_campaign.py`（或按顺序插进去）。标准输入不是一条以这一关名字开头的完整条目就拒收，什么都不改 |
| `cycle.sh` | 一轮：写进生成器 → 同步 → 找解法（中等）→ 四档并行量 → 某档走不通自动换那一档的解。四档都过退出码才是 0。三、四章自动打开试玩者模型。`cycle.sh ikk_3 keep` 不找解法，用 `tiers.py paste` 贴好的那条 |
| `tiers.py` | 解法贴回去以前在本地核一遍：`check <关卡名> "<解法>"` 四档各走一遍（带风、少一步、非常困难档开门后踩空格也扣步；带规矩的再按想 3 秒、想 6 秒各走一遍）；`find` 找一条四档通用的线（求解器各档、各种步数搜出来的线都拿来，四种风各试；它报的风和关卡里的不一样，就先改关卡里的风）；`shadow` 扫影子的步频和出发时间；`paste` 把解法贴进 `builds/character_levels/` 和生成器 |
| `checkjson.py` | cycle.sh 用的两个小检查（图的语法、解法文件是否完整） |
| `<角色>_PLAN.md` | 这一套 16 关的骨架：每关考什么、锁在哪 |

一轮：

```bash
python3 tools/playtest/character_levels/ikk_3.py show                      # 看图画对了没
python3 tools/playtest/character_levels/walk.py ikk_3 1,2 2,2 … skill:6,2 …      # 本地走一遍正路（再走一遍不放技能的、放错地方的）
bash tools/playtest/character_levels/cycle.sh ikk_3                        # 四档把关（三、四章几分钟到十几分钟）
```

跑着的时候别改 `cycle.sh`：bash 是边读边执行的，文件一变它就从错位的地方接着读（出过一回莫名的语法错）。

整套画完以后，真游戏里照解法打一遍（机器人会自己按解法里的放技能）：

```bash
SW_HOST=WZU_4080 SW_XVFB=none SW_DISPLAY=:0 SW_RENDERER=nvidia SW_AUDIO=Dummy SW_CHAR=5 SW_LEVEL_MAP=6,10,14,18 \
  tools/playtest/agent.sh a7 pbots 3 18        # SW_CHAR 是选人界面上的第几张卡（守夜人 0、货郎 4、小鼓手 5）；SW_LEVEL_MAP 是四章各到第几关
SW_HOST=WZU_4080 SW_XVFB=none SW_DISPLAY=:0 SW_RENDERER=nvidia SW_AUDIO=Dummy SW_OPENING=off SW_BOOT_WAIT=2 \
  tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_ikk.txt skill_ikk   # 技能的真游戏流程（选目标、取消、步数 0）
SW_CHAR=4 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18          # 货郎的那一套
SW_OPENING=off SW_BOOT_WAIT=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_YV.txt skill_YV   # 货郎：担里的东西落在缺口上、放在脚底下
SW_CHAR=2 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18          # 船家少年的那一套
SW_OPENING=off SW_BOOT_WAIT=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_oye.txt skill_oye   # 船家少年：一篙落在灯上、落在空格上、步数是 0 篙是满的
```

小鼓手、货郎、船家少年、渔娘、钓叟、守夜人都这么验过（2026-12-01 到 12-03，都在 WZU_V100 上：那台机器的显存被别的任务占着，开窗口的用软件渲染 `SW_RENDERER=gl`）。
船家少年是选人界面上的第 3 张卡（`SW_CHAR=2`），渔娘是第 4 张（`SW_CHAR=3`），钓叟是第 2 张（`SW_CHAR=1`）。渔娘的那一套：

```bash
SW_CHAR=3 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18
SW_OPENING=off SW_BOOT_WAIT=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_nohz.txt skill_nohz
```
钓叟的那一套：

```bash
SW_CHAR=1 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18
SW_OPENING=off SW_BOOT_WAIT=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_paha.txt skill_paha
```
守夜人的那一套（守夜人是选人界面上的第 1 张卡，`SW_CHAR=0`）：

```bash
SW_CHAR=0 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18
SW_OPENING=off SW_BOOT_WAIT=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_skill_default.txt skill_default
```
`agent.sh` 同时只能跑一个长的（`pbots`、`drive`）：它每次都往服务器上传一遍脚本，另一个正在跑的会被截断。

小鼓手的技能（2026-12-01 定）：放莲蓬的那一刻连击清零，拿了回到 3——一笔交易。真游戏（`main.gd` 的 `_skill_at`）、
模拟器（`board_sim.gd` 的 `use_skill`）、本地检查器（`check.py` 的 `check_skill`）三处一个规矩，改一处要三处一起改。
锁怎么画见 `ikk_PLAN.md`。货郎的技能（开担）连击不掉，担子里是什么由关卡定（`pedlar_item`），锁和坑见 `YV_PLAN.md`；
`walk.py` 里 `YV` 是货郎（每点连击 0.2 格、5 盏灯充满、担里是关卡定的那一件）。
渔娘的技能（撒网）不用挑格子：所有灯朝人挪一格（横竖差得少先挪，一样多先横着），挪到脚下就算收了；一回只挪一回。锁、坑和草稿见 `nohz_PLAN.md`；
`walk.py` 里 `nohz` 是渔娘（路线里撒网写 `skill`）。真游戏流程 `steps_skill_nohz.txt`（`skill_nohz`）。
钓叟的技能（甩竿）和守夜人的（点灯）一回挑两下：挑一盏、再挑一盏（第二下不挑也行），选到一半就走开算用过了；挑进来的灯照常加连击、充一格，
选完了充能才一起清掉（真游戏 `_finish_aim`、`aim_cancel`）。锁、坑见 `paha_PLAN.md`；`walk.py` 里 `paha` 是钓叟（`skill:x,y` 是挑那一格的灯，连着两个就是一回挑两下）。
求解器给它四条：穷举时只挑走也走不到的灯（够得着的走过去拿就是了）；木桩彼此没差别，找解法、量时机只认排在最前的一座（量活路时每座都算，人真会一座一座挑）；
试玩者竿满了、手边还有灯也会想甩（`EX_CANE_EAGER`：甩竿不占步）；剩下的木桩比往后还能挑的几下还多，一眼看出输了（`_cane_short`）。
试玩者带规矩的关（追影）也算影子（每挑一下算一步）：本地 `model.py` 同样补了，不然和服务器对不上。真游戏流程 `steps_skill_paha.txt`（`skill_paha`）。
守夜人的技能（点灯）也是一回挑两下：挑一格、再挑一格，点出来的灯就是一盏普通的灯（踩上去不占步、连击 +1、充一格、数进水车要的数）；充能封顶 4，选完了才清。
锁、坑见 `default_PLAN.md`；`walk.py` 里 `default` 是守夜人（`skill:x,y` 是点在哪一格）。试玩者原先只在眼前没灯可拿的时侯才想点灯，
「满充」那种坑（充能已经满了、手边还有灯，憋着就白充）它想不到、也爬不出来，所以给它补了一条（`EX_LIGHT_EAGER`）：充能满了、手边还有灯，
也会想想先点一回，排在灯后头。真游戏流程 `steps_skill_default.txt`（`skill_default`）。
船家少年的技能（一篙到底）距离不限、落地以前连击减半、落在灯上那盏照常充一格，锁和坑见 `oye_PLAN.md`；`walk.py` 里 `oye` 是船家少年
（`skill:x,y` 是一篙落到那一格）。求解器给它多三条：穷举时一篙只认跳不到的灯（`BoardSim.pole_far`）、量活路只算最近的六盏、试玩者每处只撑最近的两盏。

服务器默认 WZU_4080（有自己的显示和显卡）。第一次用先 `tools/playtest/agent.sh a7 setup` 和 `import`。

把关（`tools/puzzle_solver.gd`，`a7 puzzles … char=<角色>`）在角色自己的关上多几条：
**技能必需**（一次都不放就无解）、**时机至少几种**（第一章教学关 1 种，后面 2 种以上：把"第几次放、放的那时已经收了几盏灯"
逐个限定各搜一遍，取得最多的那一次。技能是玩家主动放的，每次只有一个时机就是"走到这儿必须按 A"）、
活路量开头 6 步（鼓要收满 5 盏灯才响，头一道锁多在第 6 步前后；放技能也算一种走法）、试玩者会放技能
（眼前没东西可拿的时侯，先把莲蓬放在本来要踩的那一格上；放错了回头换一条）。

真游戏里对应的检查：`tools/playtest/steps_skill_ikk.txt`（`a7 drive … skill_ikk`）：按技能 → 选目标 → 确认 / 取消，
每一步离线先算、落地以后逐项比对；机器人照解法走时解法里的放技能那几项（`skill_steps`）它会自己按；
步数是 0、鼓是满的时侯不算走不动。货郎的是 `steps_skill_YV.txt`（`skill_YV`），船家少年的是 `steps_skill_oye.txt`（`skill_oye`）。
真按键放完技能以后没有「离线先算」的那份可比：下一步用 `debug_puzzle_hop` 跳解法里的下一格（它会让路线数跳过刚撑过的那一项），别直接 `debug_twist`。注意 `agent.sh` 不带 `SW_HOST` 默认连的是 WZU_V100。

画的时候别忘了：**水车开了以后，简单、中等、困难三档踩空格不扣步、不清连击**（只有非常困难照算）。灯荒、步数锁要放在最后一盏灯前面。
**贴回去的解法四档都得走得通**：求解器在中等档先搜出来的线多半把步数用光，困难、非常困难少一步就走不动；带风的档顺风还会让锁松掉
（水边连击 4 加顺风 0.5 就跳得过 2 格），那一档搜出来的是另一条线，`cycle.sh` 换上它以后中等档反倒走不通。所以横着的锁用南风或北风（横跳不受风），
水车紧挨着最后一盏灯（非常困难档开门以后踩空格也扣步），手画的线先 `tiers.py check` 四档各走一遍，再 `paste`、`cycle.sh keep`。
守夜人的关还有两条：没有木桩就点不起第二回（灯一收完水车就开，开了不再充能）；横跳要顺风才够得着的线才用西风，`tiers.py find` 多试几种风再定。

**落在空格上的东西是一块落脚点**：踩上去不扣步、连击不掉。货郎的担里随便哪一件放到灯荒里都能保住连击（连击 6 时放得到两格外，
三格宽的灯荒等于没有）；小鼓手的莲蓬放下去连击先清零，没有这个问题，可它回头在走过的格子上放一枚能借回 3 点——斜跳锁要 3，救得回来。

一条规矩改了要四处一起改：真游戏（`main.gd`）、模拟器（`board_sim.gd`）、本地检查器（`check.py`）、真游戏的镜像局面（`pad_adapter.gd` 的 `_live_sim`、`_skill_of`）。
真游戏里「放技能」的先后也在这条里：撒网先清充能再撒（挪进网里的灯照常充一格），一篙确认那一下充能就清了、落地那盏照常充；小鼓手、货郎是放完才清（放下去的是道具，不充电）。
真游戏里还有两条容易漏的规矩，模拟器都有、画关时要记着：**刚离开的格子总能跳回去**（撑过江还能跳回起脚的那格），**水车开了以后收灯不再充能**。

`cycle.sh <关卡名>` 跑完一关，`builds/character_levels/<关卡名>.normal` 里是中等档的完整输出（活路、时机、试玩者、对手）。
传给求解器的额外参数写在关卡名后面（`bash cycle.sh oye_9 trace=1`）；手工敲 `agent.sh a7 puzzles` 时这些参数要写成一串、放在引号里（它只认第 5 个参数）。
