#!/bin/bash
# 在 V100（没有显示器的编译服务器）上测试工程的入口。在工程根目录下用：
#   tools/playtest/agent.sh <标签> <命令>
# 每个标签在服务器上有一套自己的环境（家目录下的 shouwang-agents/<标签>/）：工程目录、调试端口、虚拟显示各用各的，
# 互不影响，所以几个任务可以同时跑。标签是 base 或者 a1 到 a9；base 是带着音频的底版，别的标签建环境时从它复制音频，
# 所以第一次用要先跑一次 tools/playtest/agent.sh base setup。平时只用一个标签的话用 a7。
# 命令：
#   setup                   在 V100 上建这个标签的目录，上传测试脚本
#   sync                    把当前工程同步到 V100 上这个标签的工程目录（音频不传，从 base 复制）
#   rates [局数=200] [每步想几秒=1.0] [档的id，逗号隔开] ['set=名字=值 …']   难度四档的过关率：机器人（随手玩的打法）每一档打多少局、
#                             每关过了多少（tools/tier_rates.gd）。最后的参数临时改 .tres 里的数再量，例如 'set=moves_cap_add=0 set=moves_bonus=2'
#   check                   只检查脚本解析不解析得过，报出哪一行有错（比导入快；写代码的时侯先过这一道）
#   import                  在 V100 上导入两遍，打印报错（不是 0 就是有问题）
#   boards                  棋盘的自动测试（不开窗口，直接跑脚本）
#   puzzles [从第几关=3] [到第几关=18] ['only=5,6 depth=3 …']
#   recordpuzzle [关=8] [动脑那段几秒=34] [每秒几张=20]   录一段"不动脑卡住 → 动脑过关"的素材（两段帧，取回到 builds/variety/puzzle_frames/），
#                             再用 tools/playtest/assemble_puzzle.sh 拼视频、加字幕
#   vbots [每种几局=10]            对战的平衡数：五种玩法各让两个机器人打几局，数主角赢了几局（README「对战」里的数就是这儿量的；不在 all 里）
#   pbots [从第几关=3] [到第几关=8]   谜题关在真游戏里：三台不动脑的机器人逐关都输、照解法走的逐关都过（tools/playtest/puzzle_bots_v100.sh）
#                           谜题关的把关（tools/puzzle_solver.gd，不开窗口）：字符画上画了灯和道具的关，四档各量一遍——
#                             解得出、最省几步、每把钥匙都必须、三台不动脑的对手输不输、活路有多窄、贴的解法走得通
#   flow [campaign|endless] [前缀]     过关流程：真实地走完第一关和最后一关（一共几关问游戏），中间的关卡确认都能载入
#   aspect [分辨率] [前缀]   主线各关各载入一遍，量棋盘是不是整个在画面里（默认 1152x720，掌机的比例）
#   mechanics [前缀]         长夜模式的格子机制：补给格加步数、脆格碎掉后长回来、结算面板和本机成绩
#   auto [campaign|endless] [1|2] [最多打到第几关] [前缀]
#                             机器人真机玩一局。1 = 照着摆好的路线走（必须一步不错、关关都过）；2 = 贪心打法（随手玩的玩家的下限）
#   opening [A|B|D] [秒数] [每秒几张]   录一段开场动画（真正的开机画面），帧取回到 builds/opening/<方案>/
#   lobby [秒数=20] [每秒几张=20]   录一段大厅（标题页）的背景：那条夜里的河、河上的灯、指针划过和挪焦点时荡开的涟漪，
#                             帧取回到 builds/lobby/rec/，再拼视频：tools/playtest/assemble_lobby.sh
#   stage <布局 1|2|3> [秒数=18] [每秒几张=20]   录一段游戏里的背景：进游戏、在棋盘上跳几下（河灯在漂、落地荡开的那圈），
#                             帧取回到 builds/stage/<布局>/，再拼视频：tools/playtest/assemble_stage.sh <布局>
#   versus <1..5> [秒数=24] [每秒几张=20]   录一局对战（1 抢灯、2 追影、3 夺岸、4 轮战、5 对弈），主角交给机器人打，
#                             帧取回到 builds/versus/<编号>/，再拼视频：tools/playtest/assemble_versus.sh <编号>
#   transition <样式> [秒数=12] [每秒几张=30] [存成什么=jpg|png]   录一段换关的过渡（第 1 关踩上水车到进第 2 关，机器人打的），几种样式录的是同一段，
#                             要给人看的片子用 png（无损；暗色的画面存 JPG 会偏色），帧会稀一点，拼的时侯按实际的帧数算帧率
#                             帧取回到 builds/transition/<样式>/，再拼视频：tools/playtest/assemble_transition.sh <样式>；几种并排：… compare <样式> …
#   drive <步骤文件> [前缀]  按步骤文件操作游戏并截图（步骤怎么写见 drive_v100.sh 的开头）
#   export                  在 V100 上把工程导出成 Linux 可执行文件（给掌机用），放在 V100 的 shouwang-agents/<标签>/shouwang.x86_64
#   fetch                   把导出的可执行文件取回到本地 builds/linux/shouwang.x86_64
#   smoke <步骤文件> [前缀]  试跑导出来的可执行文件（先 export）：启动 → 按步骤操作 → 截图取回，同 drive
#   pull <前缀>             把 V100 上这个标签的截图取回来（文件名以 <前缀>_ 开头的）
#   stop                    只停掉这个标签在 V100 上的游戏
#   clean                   停掉并删掉 V100 上这个标签的目录（做完以后一定要执行，base 不用删）
#   all                     一轮完整回归：import → boards → flow campaign → flow endless → aspect → mechanics → auto campaign 1 →
#                             标题页（长卷：真正进游戏、认设备、存档读不出来、教一次、提示） → 四档的规矩自检 →
#                             四档的右上角那一行 → 换难度 → 结算面板（两种画面比例） → 存档隔离 → 河灯的层级 → 对战入口 → 五种对战 → 对战重来 →
#                             技能选目标 → 钓叟收灯 → 关卡里的返回 → 技能只在游戏里放 → 换关的过渡（每一种）→ 走不动了 → 关卡的规矩 →
#                             谜题把关 → 谜题关的道具（真游戏）→ 不动脑必输（真游戏） → 试玩入口，
#                             哪一步没过就停在那一步
#   part <head|rules|mid|tail> 整轮回归的一段（all 就是这四段按顺序跑）。四个标签各跑一段、同时开，25 分钟左右就跑完：
#                             SW_OWN_SAVE=1 tools/playtest/agent.sh a1 part head（别的标签跑 rules、mid、tail，见 reg_head 前面的说明）
# 截图取回到 $SW_OUT（默认 builds/shots/<标签>/）。开了游戏的命令哪一步没过，退出码就不是 0。
# 换一台服务器跑（比如和别的任务错开）：SW_HOST 设成 ~/.ssh/config 里的别名就行，别的不用动。默认是 WZU_V100。
#   SW_HOST=V100_222_TS tools/playtest/agent.sh a7 all
#   （外部那台把 Xvfb 和 Vulkan 的加载库解在 ~/apps/xvfb/root/ 里：有这个目录就自动用，不用再指定）
# 那台服务器上要有 Godot 4.7.2（默认在 ~/apps/godot/ 下，不在就用 SW_GODOT 指定）、Xvfb（默认从 PATH 里找，
#   不在 PATH 里就用 SW_XVFB 指定）。各标签的根目录默认在家目录下的 shouwang-agents/，想放别处用 SW_ROOTS。
#   Godot 缺动态库（比如 Vulkan 的加载库装在自己的目录里）就用 SW_LD_LIBRARY_PATH 加搜索路径。
# 第一次在一台新服务器上用：先跑 SW_FULL=1 <标签> setup，把工程连同音频整份传过去当底版
# 几个标签同时跑（比如把整轮回归切成几段，在 a1 到 a4 上同时跑）：每个标签都带上 SW_OWN_SAVE=1，存档各用各的；
#   软件渲染每个实例只占五六个核，同一台机器上开四五个不互相拖慢
# 临时指定难度：SW_RULESET=hard tools/playtest/agent.sh a7 auto campaign 2（四档的 id 见 resources/rulesets/）
# 让机器人按真人每走一步想多久来走（默认 0.4 秒；夜巡是真的计时，机器人想都不想就量不出蜡烛的影响）：SW_AUTO_PACE=5 tools/playtest/agent.sh a7 auto campaign 2
# 机器人每一步都打进日志（查它为什么跳不到的时侯用）：SW_AUTO_TRACE=1 tools/playtest/agent.sh a7 auto campaign 1
# 游戏里背景的三种布局（1 长河、2 远岸、3 月下；平时是月下）：SW_STAGE=2 tools/playtest/agent.sh a7 drive tools/playtest/steps_stage.txt 远岸
#   practice                试玩入口的检查：SW_START_LEVEL=13 直接从第 13 关打起、不记成绩（tools/playtest/steps_practice.txt）
#   stage <布局 1|2|3> [秒数=18] [每秒几张=20]   录一段游戏里的背景：进游戏、在棋盘上跳几下（河灯在漂、落地荡开的那圈），
#                             帧取回到 builds/stage/<布局>/，再拼视频：tools/playtest/assemble_stage.sh <布局>
# 让机器人换关后只等 0.2 秒（平时 1.5 秒），试它在灯还没摆完的时侯会不会乱动：SW_AUTO_EAGER=1 tools/playtest/agent.sh a7 auto campaign 1
# 换关的过渡换成别的（平时固定是墨迹晕开 ink；random 是随机；tiles 是原来的石砖墙；别的见 scripts/uis/transitions/）：SW_TRANSITION=lanterns tools/playtest/agent.sh a7 drive tools/playtest/steps_transition.txt trans_lanterns
# 渲染方式默认是游戏真正用的 Forward+（跑在服务器自带的显卡上，一个实例占 264 MB 显存）；SW_RENDERER=gl 是软件 OpenGL，不碰显卡
TAG="$1"; CMD="$2"
case "$TAG" in
	base) IDX=0 ;;
	a[1-9]) IDX="${TAG#a}" ;;
	*) echo "标签只能是 base 或者 a1 到 a9"; exit 1 ;;
esac
set -o pipefail
SSH="ssh -o ConnectTimeout=30 -o BatchMode=yes -o ServerAliveInterval=15"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOST="${SW_HOST:-WZU_V100}"           # ssh 配置里的别名。换一台服务器就设 SW_HOST
# 各标签的根目录：默认在那台服务器自己的家目录下（问它一声 $HOME，多一次连接而已）。SW_ROOTS 可以改
RHOME="${SW_REMOTE_HOME:-$($SSH "$HOST" 'echo $HOME' 2>/dev/null | tail -n 1)}"      # 那台服务器的家目录（问它一声，只问这一次）
ROOTS="${SW_ROOTS:-$RHOME/shouwang-agents}"
# 家目录那一问要是返回了空的（连接时好时坏的时侯会有），根目录就成了 /shouwang-agents：后面的同步、导入都会对着一个不存在的目录空跑，还不报错。
# 所以家目录本身必须是非空的
[ -n "${ROOTS%/shouwang-agents}" ] || { echo "连不上 ${HOST}，或者读不到它的家目录（可以用 SW_ROOTS、SW_REMOTE_HOME 直接指定）"; exit 1; }
REMOTE="$ROOTS/$TAG"
OUT="${SW_OUT:-$ROOT/builds/shots/$TAG}"
# 每个标签一套：端口 9910+编号，最多 5 个渲染线程，虚拟显示从 200+编号 试起
export SW_RUN="$REMOTE" SW_LOG="$REMOTE/run.log" SW_DEBUG_PORT="$((9910 + IDX))" SW_SNAP="/tmp/sw_snap_$TAG"
export SW_THREADS=5 SW_DISPLAYS="$((200 + IDX)) $((210 + IDX)) $((220 + IDX)) $((230 + IDX)) $((240 + IDX)) $((250 + IDX))"
# 默认用游戏真正的渲染方式（Forward+，跑在服务器自带的 NVIDIA 显卡上）。不要去设 SW_GPU：这台机器上编号 1 是软件渲染、
# 编号 2 起不来，只有默认的第 0 块卡可靠。不想碰显卡就设 SW_RENDERER=gl（软件 OpenGL，画面略有差别）
export SW_RES="${SW_RES:-1152x720}" SW_RENDERER="${SW_RENDERER:-nvidia}"
export SW_AUTO_TRACE="${SW_AUTO_TRACE:-}"    # 设了（任何值）就把自动试玩的机器人每一步都打进游戏日志
export SW_AUTO_EAGER="${SW_AUTO_EAGER:-}"    # 设了（任何值）机器人换关后只等 0.2 秒就动手（平时 1.5 秒）
export SW_OPENING="${SW_OPENING:-}"          # 临时指定开场动画（A / B / C / D），不写存档
export SW_BOOT_WAIT="${SW_BOOT_WAIT:-}"      # 游戏起来以后第一步之前等几秒才动手（平时 6 秒；查开场的时侯设 1）
export SW_OPENING_TRACE="${SW_OPENING_TRACE:-}"   # 设了就把开场每一处创建的时刻打进日志（查卡顿用）
export SW_GODOT="${SW_GODOT:-}"              # 服务器上 Godot 可执行文件的位置（空 = 那台服务器家目录下的 apps/godot/）
export SW_XVFB="${SW_XVFB:-}"                # 服务器上 Xvfb 的位置（空 = PATH 里的 Xvfb）
export SW_LD_LIBRARY_PATH="${SW_LD_LIBRARY_PATH:-}"   # 服务器上 Godot 要多找的动态库目录（空 = 不加）
export SW_AUDIO="${SW_AUDIO:-}"              # 音频驱动（Dummy / ALSA）。不写：没有声卡也不声音频服务在跑的机器上自动用 Dummy
# 那台服务器上自己装了 Xvfb（没装系统包、解在家目录的 apps/xvfb/root/ 里，V100_222 就是这样）：默认就用它，
# 顺带把它那一目录里可能有的 Vulkan 加载库也带上。SW_XVFB、SW_LD_LIBRARY_PATH 给了就以给的为准
if [ -z "${SW_XVFB:-}" ] && [ -n "$RHOME" ] && $SSH "$HOST" "test -d $RHOME/apps/xvfb/root" 2>/dev/null; then
	SW_XVFB="$RHOME/apps/xvfb/root/usr/bin/Xvfb"
	SW_LD_LIBRARY_PATH="${SW_LD_LIBRARY_PATH:-$RHOME/apps/xvfb/root/usr/lib/x86_64-linux-gnu}"
fi
export SW_RULESET="${SW_RULESET:-}"          # 临时指定难度（简单 easy / 中等 normal / 困难 hard / 非常困难 extreme），不写存档
export SW_AUTO_PACE="${SW_AUTO_PACE:-}"      # 自动试玩的机器人每走一步等多久（秒），平时 0.4
export SW_STAGE="${SW_STAGE:-}"              # 游戏里背景的布局：1 长河、2 远岸、3 月下；不写是平时用的「月下」，给 0 是原来那块网纹的水
export SW_START_LEVEL="${SW_START_LEVEL:-}"  # 试玩：直接从第几关打起（SW_START_LEVEL=13）。这种局不记成绩、不解锁角色
export SW_CHAR="${SW_CHAR:-0}"              # a7 pbots：选人界面上的第几张卡（守夜人 0、钓叟 1、船家少年 2、渔娘 3、货郎 4、小鼓手 5）。角色自己的关用它
export SW_LEVEL_MAP="${SW_LEVEL_MAP:-4,8,12,18}"   # a7 pbots：四章各到第几关（头一套是 4,8,12,18；角色自己的 16 关是 6,10,14,18）
export SW_BASE_CAMPAIGN="${SW_BASE_CAMPAIGN:-}"    # =1：游戏里不管选的是谁，都摆头一套（道具是钥匙）那 16 张。六位角色都有自己的关了，验头一套的时侯才用
export SW_OWN_SAVE="${SW_OWN_SAVE:-}"    # =1：这个标签的游戏各用各的存档目录（XDG_DATA_HOME 指到标签目录下）。几个标签同时跑才用：
                                         # 存档默认几个标签共用一份，一边换难度、一边读，互相搅
export SW_TRANSITION="${SW_TRANSITION:-}"    # 换关过渡的样式：不写是平时用的墨迹晕开（ink）；random 是随机（河灯、石阶、水车、墨迹里每次抽一种）；
                                             # tiles 是原来的石砖墙；别的见 scripts/uis/transitions/。不写存档
# 标题页平时是一张长卷，可是老的这一批测试都是从原来那一列按钮进的（click_btn PlayButton）：测试启动默认看原来那个标题页
#（SW_UI_LAB=0，见 launch_v100.sh）。步骤文件是长卷自己的（tools/playtest/steps_lab_*.txt）才看长卷（SW_UI_LAB=2）。
# 自己给了 SW_UI_LAB 的以给的为准
export SW_UI_LAB="${SW_UI_LAB:-}"
case "$2" in drive|smoke) case "${3:-}" in *steps_lab_*.txt) export SW_UI_LAB="${SW_UI_LAB:-2}" ;; esac ;; esac
pull() {
	mkdir -p "$OUT"
	rsync -a -e "$SSH" --include "${1}_*" --exclude '*' "$HOST:$REMOTE/shots/" "$OUT/" && echo "截图已取回到 ${OUT}（文件名以 ${1}_ 开头）"
}
ENVS="SW_RUN=$SW_RUN SW_LOG=$SW_LOG SW_DEBUG_PORT=$SW_DEBUG_PORT SW_SNAP=$SW_SNAP SW_THREADS=$SW_THREADS SW_DISPLAYS='$SW_DISPLAYS' SW_RES=$SW_RES SW_RENDERER=$SW_RENDERER SW_RULESET=$SW_RULESET SW_AUTO_TRACE=$SW_AUTO_TRACE SW_AUTO_EAGER=$SW_AUTO_EAGER SW_OPENING=$SW_OPENING SW_BOOT_WAIT=$SW_BOOT_WAIT SW_OPENING_TRACE=$SW_OPENING_TRACE SW_STAGE=$SW_STAGE SW_GODOT=$SW_GODOT SW_XVFB=$SW_XVFB SW_LD_LIBRARY_PATH=$SW_LD_LIBRARY_PATH SW_AUDIO=$SW_AUDIO SW_AUTO_PACE=$SW_AUTO_PACE SW_TRANSITION=$SW_TRANSITION SW_START_LEVEL=$SW_START_LEVEL SW_CHAR=$SW_CHAR SW_LEVEL_MAP=$SW_LEVEL_MAP SW_BASE_CAMPAIGN=$SW_BASE_CAMPAIGN SW_OWN_SAVE=$SW_OWN_SAVE SW_UI_LAB=$SW_UI_LAB"
BIN="$REMOTE/shouwang.x86_64"
# 服务器上跑测试的脚本（tools/playtest/*_v100.sh、rc.sh）。以前只在 setup 的时侯传一回，本地改了要再跑一遍 setup 才生效，
# 忘了的话跑的还是旧的（2026-11-27 改过关流程的脚本就这样跑过一回旧的）。所以现在每回要用之前都先传一遍
BIN_SCRIPTS="rc launch_v100 stop_v100 drive_v100 snap_levels_v100 flowtest_v100 aspect_v100 mechanics_v100 autoplay_v100 record_versus_v100 record_transition_v100 versus_bots_v100 puzzle_bots_v100 record_puzzle_v100 record_opening_v100 record_lobby_v100 record_stage_v100 record_lab_v100"
push_bin() {
	files=(); for name in $BIN_SCRIPTS; do files+=("$ROOT/tools/playtest/$name.sh"); done
	scp -q -o ConnectTimeout=30 -o BatchMode=yes "${files[@]}" "$HOST:$REMOTE/bin/" || { echo "传不了 tools/playtest/ 里的测试脚本到 $REMOTE/bin/"; exit 1; }
}
# 整轮回归分四段：all 按这个顺序全跑；part <段> 只跑一段（head / rules / mid / tail）。分段的用处是并发——
# 四个标签各跑一段、同时开，软件渲染下 25 分钟左右跑完，串行要 2 小时（2026-12-03）：
#   for p in a1:head a2:rules a3:mid a4:tail; do SW_OWN_SAVE=1 tools/playtest/agent.sh "${p%%:*}" part "${p#*:}" > "builds/part_${p%%:*}.log" 2>&1 & sleep 30; done; wait
# 同时跑都带上 SW_OWN_SAVE=1（存档各用各的）；开头错开半分钟，别几个一起连服务器（四个同时同步，rsync 卡了 14 分钟一起断过）。
# 四段的长短：head 十来分钟，rules、mid、tail 各二十来分钟。all 里加了步骤，记着归到某一段里
reg_head() {
	for step in import boards "flow campaign" "flow endless" aspect mechanics "auto campaign 1"; do
		echo "========== $step =========="
		"$0" "$TAG" $step || { echo "RESULT 完整回归：没过，停在「$step」"; return 1; }
	done
	# 标题页是一张长卷（steps_lab_*：agent.sh 认得文件名，带着 SW_UI_LAB=2 跑；别的测试看原来那一列按钮）：真正进游戏——
	# 巡夜、长夜、玩过一局对战以后——认设备、存档读不出来、纪录 / 设置 / 对战的交接；教一次；三样设备的提示和键盘那一路
	for f in lab_enter lab_teach lab_hints; do
		echo "========== 标题页（长卷）：$f =========="
		env SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive "tools/playtest/steps_$f.txt" "$f" || { echo "RESULT 完整回归：没过，停在「标题页（长卷）：$f」"; return 1; }
	done
}

reg_rules() {
	# 四档的规矩在游戏里的样子（旗子、蜡烛、放灯、灯灭、重来按钮），每一档各跑一遍
	for t in easy normal hard extreme; do
		echo "========== 规矩自检 $t =========="
		SW_RULESET=$t "$0" "$TAG" drive tools/playtest/steps_rules.txt "rules_$t" || { echo "RESULT 完整回归：没过，停在「规矩自检 $t」"; return 1; }
	done
	# 右上角那一行（更鼓、旗子、蜡烛）没压着别的，每一档各跑一遍：连击那一行在左上角，以前旗子、蜡烛压在它底下
	for t in easy normal hard extreme; do
		echo "========== 右上角那一行 $t =========="
		SW_RULESET=$t "$0" "$TAG" drive tools/playtest/steps_hud.txt "hud_$t" || { echo "RESULT 完整回归：没过，停在「右上角那一行 $t」"; return 1; }
	done
	# 玩到一半换难度：暂停菜单里的加减器、结算面板上的加减器
	echo "========== 换难度 =========="
	"$0" "$TAG" drive tools/playtest/steps_difficulty.txt difficulty || { echo "RESULT 完整回归：没过，停在「换难度」"; return 1; }
	# 没过的结算面板是一张卡片：巡夜（能重来、不能重来、一条成绩都没有）、长夜、守到天明、对战的三种说法，各量一遍版面；
	# 掌机的比例和 16:9 各跑一遍（卡片一样大，16:9 的画面上下只各剩三十来像素）
	for r in 1152x720 1280x720; do
		echo "========== 结算面板 $r =========="
		env SW_OPENING=off SW_BOOT_WAIT=2 SW_RES=$r "$0" "$TAG" drive tools/playtest/steps_over_panel.txt "over_$r" || { echo "RESULT 完整回归：没过，停在「结算面板 $r」"; return 1; }
	done
	# 调试遥控那个口：连上却不发命令的连接过两秒要被请走（掌机上攒过 73 个，每一帧挨个问一遍）；只发一个回车的答一声就挂断
	echo "========== 调试口 =========="
	env SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive tools/playtest/steps_port.txt port || { echo "RESULT 完整回归：没过，停在「调试口」"; return 1; }
	# 临时指定的难度、开场不写进共用的测试存档
	echo "========== 存档隔离 =========="
	SW_RULESET=hard SW_OPENING=off "$0" "$TAG" drive tools/playtest/steps_save.txt save_isolation || { echo "RESULT 完整回归：没过，停在「存档隔离」"; return 1; }
	# 标题页那条河上的灯画在界面底下（难度页的字被河灯盖住过）：河上凑满灯，开着难度页、设置页各量一遍
	echo "========== 河灯的层级 =========="
	SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive tools/playtest/steps_river_layers.txt riverlayers || { echo "RESULT 完整回归：没过，停在「河灯的层级」"; return 1; }
}

reg_mid() {
	# 对战（scripts/versus/）：标题页的入口和选择面板；五种玩法各打一局（主角交给机器人），顺便查对战的局没套标题页上选的难度
	#（所以那一步故意带着 SW_RULESET=extreme）；"重来"刷新一局；要在棋盘上选目标的技能；关卡左上角的"返回"先叫出暂停菜单；
	# 技能只在游戏里放（菜单开着、光标停在按钮上都不放）
	for v in versus:对战入口 versus_play:五种对战 restart:对战重来 aim:技能选目标 aim2:钓叟收灯 hud_back:关卡里的返回 skill:技能只在游戏里放; do
		f="${v%%:*}"; name="${v#*:}"
		echo "========== ${name} =========="
		extra=""
		[ "$f" = versus_play ] && extra="SW_RULESET=extreme"
		env SW_OPENING=off SW_BOOT_WAIT=2 ${extra:+"$extra"} "$0" "$TAG" drive "tools/playtest/steps_${f}.txt" "$f" || { echo "RESULT 完整回归：没过，停在「${name}」"; return 1; }
	done
	# 换关的过渡：scripts/uis/transitions/ 里有的每一种各量两趟——盖住、掀开的时侯卡没卡、长短对不对（涟漪开合不进随机，文件在，也量）
	echo "========== 换关的过渡 =========="
	for f in "$ROOT"/scripts/uis/transitions/transition_*.gd; do
		[ -e "$f" ] || continue
		# 只量样式：目录里还有不是样式的文件（墨迹那一层用来排查的节点 transition_ink_layer.gd，继承的是贴图控件），
		# 当成样式开起来会报类型不对
		grep -q "^extends TransitionStyle" "$f" || continue
		name="$(basename "$f" .gd)"; name="${name#transition_}"
		echo "---------- 过渡 $name ----------"
		SW_TRANSITION="$name" SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive tools/playtest/steps_transition.txt "trans_$name" || { echo "RESULT 完整回归：没过，停在「换关的过渡 $name」"; return 1; }
	done
	# 上面按文件扫的时候涟漪开合也量过了（它的文件在）；原来的石砖墙没有文件，单独量一遍。两种都不进随机，但还留着、能单独指定
	echo "---------- 过渡 tiles（原来的，不进随机的）----------"
	SW_TRANSITION=tiles SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive tools/playtest/steps_transition.txt trans_tiles || { echo "RESULT 完整回归：没过，停在「换关的过渡 tiles」"; return 1; }
	echo "---------- 过渡 随机（备选，SW_TRANSITION=random）----------"
	SW_TRANSITION=random SW_OPENING=off SW_BOOT_WAIT=2 "$0" "$TAG" drive tools/playtest/steps_transition_random.txt trans_random || { echo "RESULT 完整回归：没过，停在「换关的过渡 随机」"; return 1; }
	# 走不动了：步数用完、刚离开的脆格还在长，要出结算；脆格长回来以后又要能跳（掌机上卡住过）
	echo "========== 走不动了 =========="
	"$0" "$TAG" drive tools/playtest/steps_stuck.txt stuck || { echo "RESULT 完整回归：没过，停在「走不动了」"; return 1; }
}

reg_tail() {
	# 关卡的规矩（更鼓、追影）在游戏里的样子，顺带第四章六张图各载入一遍。规矩、道具、不动脑必输这三步验的是头一套（道具是钥匙）那 16 张：
	# 六位角色都有自己的关了，叫游戏摆头一套（SW_BASE_CAMPAIGN=1）
	echo "========== 关卡的规矩 =========="
	SW_BASE_CAMPAIGN=1 "$0" "$TAG" drive tools/playtest/steps_twists.txt twists || { echo "RESULT 完整回归：没过，停在「关卡的规矩」"; return 1; }
	# 谜题关：解得出、钥匙必需、不动脑的过不了、活路宽度
	echo "========== 谜题把关 =========="
	"$0" "$TAG" puzzles || { echo "RESULT 完整回归：没过，停在「谜题把关」"; return 1; }
	# 谜题关在真游戏里逐件验道具：每一跳跳以前离线先算，落地以后逐格比对（斗笠、食盒、纸伞、断桥、草鞋、水车、铜钱、钓竿、捞网）
	echo "========== 谜题关的道具（真游戏） =========="
	SW_BASE_CAMPAIGN=1 "$0" "$TAG" drive tools/playtest/steps_puzzles.txt puzzles || { echo "RESULT 完整回归：没过，停在「谜题关的道具」"; return 1; }
	# 谜题关在真游戏里：三台不动脑的机器人逐关都输，照解法走的逐关都过
	echo "========== 不动脑必输（真游戏） =========="
	SW_BASE_CAMPAIGN=1 "$0" "$TAG" pbots || { echo "RESULT 完整回归：没过，停在「不动脑必输」"; return 1; }
	# 试玩入口：直接从第 13 关打起，不记成绩
	echo "========== 试玩入口 =========="
	"$0" "$TAG" practice || { echo "RESULT 完整回归：没过，停在「试玩入口」"; return 1; }
}

EXCLUDE="--exclude .git --exclude .godot --exclude builds --exclude .DS_Store --exclude *.tmp --exclude __pycache__ --exclude tools/playtest"
# 原作的两首曲子和音效很大，建环境的时侯从 base 复制过来，平时同步不传；开场动画的声音是我们自己的、很小，照常同步
# 界面试验稿自己那几个小声音（tools/audio/ui_lab_sfx.py 生成的）很小，也照常同步
[ "$TAG" != base ] && EXCLUDE="$EXCLUDE --include assets/audio/opening --include 'assets/audio/opening/***' --include assets/audio/sfx/ui_lab --include 'assets/audio/sfx/ui_lab/***' --exclude 'assets/audio/*'"
case "$CMD" in
	# 用得到服务器上那几个脚本的命令，先把脚本传上去
	setup|sync|check|boards|rates|export|fetch|pull|clean|all|part) ;;
	*) push_bin ;;
esac
case "$CMD" in
	setup)
		$SSH "$HOST" "mkdir -p $REMOTE/project $REMOTE/bin $REMOTE/shots; if [ '$TAG' != base ] && [ ! -e $REMOTE/project/project.godot ] && [ -d $ROOTS/base/project ]; then cp -a $ROOTS/base/project/. $REMOTE/project/; fi" \
			&& scp -q -o ConnectTimeout=30 -o BatchMode=yes "$ROOT"/tools/playtest/{rc,launch_v100,stop_v100,drive_v100,snap_levels_v100,flowtest_v100,aspect_v100,mechanics_v100,autoplay_v100,record_opening_v100,record_lobby_v100,record_stage_v100,record_versus_v100,record_transition_v100,versus_bots_v100,puzzle_bots_v100,record_puzzle_v100,check_scripts}.sh "$HOST:$REMOTE/bin/" \
			&& echo "V100 上的环境已建好：${REMOTE}（端口 ${SW_DEBUG_PORT}，渲染线程 ${SW_THREADS}）" ;;
	sync)
		[ "${SW_FULL:-}" = 1 ] && EXCLUDE="--exclude .git --exclude .godot --exclude builds --exclude .DS_Store --exclude *.tmp --exclude __pycache__ --exclude tools/playtest"   # 整份传（连音频），当底版
		rsync -a --delete $EXCLUDE -e "$SSH" "$ROOT/" "$HOST:$REMOTE/project/" \
			&& echo "已同步到 ${REMOTE}/project" ;;
	# 只检查脚本能不能解析（比导入快，写代码的时侯先过这一道）。导入日志里只报"依赖它的脚本编译不过"，
	# 出错的那一行不一定打出来，所以这里把脚本逐个解析一遍
	check)
		scp -q -o ConnectTimeout=30 -o BatchMode=yes "$ROOT/tools/playtest/check_scripts.sh" "$HOST:$REMOTE/bin/" || exit 1
		$SSH "$HOST" "bash $REMOTE/bin/check_scripts.sh $REMOTE" | cut -c1-230
		exit ${PIPESTATUS[0]} ;;
	# 同步过去再导入，Godot 会改写一部分 .import 文件（导入缓存的路径），也会给新脚本生成 .uid 文件：都取回来，仓库里存的才是对的
	import)
		$SSH "$HOST" bash -s "$REMOTE" <<'REMOTE_SH'
G=~/apps/godot/Godot_v4.7.2-stable_linux.x86_64
R="$1"; cd "$R/project" || exit 1
$G --headless --path . --import > "$R/import1.log" 2>&1
$G --headless --path . --import > "$R/import2.log" 2>&1
e=$(grep -c 'SCRIPT ERROR' "$R/import2.log"); o=$(grep -c '^ERROR' "$R/import2.log")
echo "导入: SCRIPT ERROR=$e ERROR=$o（都应为 0）"
sed 's/\x1b\[[0-9;]*m//g' "$R/import2.log" | grep -A4 'SCRIPT ERROR\|^ERROR' | head -n 20 | cut -c1-220
# 再不开窗口启动一回（跑三帧就退）：自动加载的脚本和主场景都会被编译一遍。
# 导入那一遍只处理资源，脚本里有编译错误它不一定报（2026-11-25 就这样导出过一个脚本跑不起来的包）
timeout 90 $G --headless --path . --quit-after 3 > "$R/boot.log" 2>&1
p=$(grep -c 'SCRIPT ERROR\|is not compiling\|Failed to create an autoload\|SHADER ERROR\|Shader compilation failed' "$R/boot.log")
echo "启动检查: 脚本和着色器的报错 $p 条（应为 0）"
sed 's/\x1b\[[0-9;]*m//g' "$R/boot.log" | grep -A4 'SCRIPT ERROR\|is not compiling\|Failed to create an autoload\|SHADER ERROR\|Shader compilation failed' | head -n 24 | cut -c1-220
[ "$e" = 0 ] && [ "$o" = 0 ] && [ "$p" = 0 ]
REMOTE_SH
		code=$?
		# 原作音频的 .import 本来就在仓库里，不用取；开场声音的 .import 是新导入出来的，要取回来
		rsync -a -e "$SSH" --exclude '.godot/' --include 'assets/audio/opening/' --include 'assets/audio/opening/*.import' \
			--include 'assets/audio/sfx/' --include 'assets/audio/sfx/ui_lab/' --include 'assets/audio/sfx/ui_lab/*.import' --exclude 'assets/audio/*' --include '*/' --include '*.import' --include '*.uid' --exclude '*' "$HOST:$REMOTE/project/" "$ROOT/"
		exit $code ;;
	boards)
		$SSH "$HOST" bash -s "$REMOTE" <<'REMOTE_SH'
G=~/apps/godot/Godot_v4.7.2-stable_linux.x86_64
cd "$1/project" || exit 1
$G --headless --path . --script res://tools/test_boards.gd > "$1/boards.log" 2>&1
code=$?
errs=$(grep -a -c 'SCRIPT ERROR\|^ERROR: Failed to load' "$1/boards.log")
grep -a 'RESULT\|^FAIL\|SCRIPT ERROR' "$1/boards.log" | head -n 30 | cut -c1-220
grep -a '共检查' "$1/boards.log"
# 测试脚本中途崩掉的时候 Godot 照样可能以 0 退出，所以日志里有没有脚本报错也要看
if [ "$code" = 0 ] && [ "$errs" = 0 ] && grep -a -q 'RESULT failures=0' "$1/boards.log"; then
	echo "RESULT 棋盘自动测试：通过"
else
	echo "RESULT 棋盘自动测试：没过（退出码 $code，脚本报错 $errs 条，完整日志在 $1/boards.log）"
	exit 1
fi
REMOTE_SH
		;;
	rates)
		# 难度四档的过关率：每一档打 RUNS 局（巡夜 + 游戏里摆好的 12 局 + 长夜）。THINK 是机器人每走一步想几秒（只对夜巡有用）。
		# EXTRA 是临时改数的参数，例如 'set=moves_cap_add=0 set=moves_bonus=2'（可以写好几回）。
		# 给 godot 的参数在这儿就拼成一串，放在远端的环境变量里带过去：ssh 不保留引号，当普通参数传的话带空格的会被拆开
		RUNS="${3:-200}"; THINK="${4:-1.0}"; TIERS="${5:-}"; EXTRA="${6:-}"
		USER_ARGS="runs=$RUNS think=$THINK"
		[ -n "$TIERS" ] && USER_ARGS="$USER_ARGS tiers=$TIERS"
		[ -n "$EXTRA" ] && USER_ARGS="$USER_ARGS $EXTRA"
		$SSH "$HOST" "SW_RATES_ARGS='$USER_ARGS' bash -s '$REMOTE'" <<'REMOTE_SH' | cut -c1-260
G=~/apps/godot/Godot_v4.7.2-stable_linux.x86_64
R="$1"; cd "$R/project" || exit 1
$G --headless --path . --script res://tools/tier_rates.gd -- $SW_RATES_ARGS ascii=1 > "$1/rates.log" 2>&1
code=$?
errs=$(grep -a -c 'SCRIPT ERROR' "$1/rates.log")
# 字符画（游戏里摆好的那 12 局长什么样）每一行都以"    | "开头，看总表的时侯滤掉；要看就到服务器上读 rates.log
grep -a -v '^    | ' "$1/rates.log" | head -n 190
[ "$errs" = 0 ] || { grep -a -A6 'SCRIPT ERROR' "$1/rates.log" | head -n 24; }
if [ "$code" = 0 ] && [ "$errs" = 0 ] && grep -a -q 'RESULT failures=0' "$1/rates.log"; then
	echo "RESULT 难度过关率：通过（完整日志在 $1/rates.log，字符画也在里面）"
else
	echo "RESULT 难度过关率：没过（退出码 $code，脚本报错 $errs 条，完整日志在 $1/rates.log）"
	exit 1
fi
REMOTE_SH
		exit ${PIPESTATUS[0]} ;;
	lab)
		# lab <1|2|3> [秒数=24] [每秒几张=24]：录一段界面试验稿（scripts/uis/lab/）的演示，画面和声音一起录，
		# 帧和声音取回到 builds/ui_lab/rec<第几版>/，再拼成视频：tools/playtest/assemble_lab.sh <第几版>
		#   第 6 个参数带上设备（touch / desktop / pad）是录"操作提示"的那一段：tools/playtest/assemble_lab.sh 2 30 _touch
		VER="${3:-1}"; SECS="${4:-24}"; FPS="${5:-24}"; DEV="${6:-}"
		SUF=""; [ -n "$DEV" ] && SUF="_$DEV"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_lab_v100.sh $REMOTE/project $VER $SECS $FPS $DEV" | cut -c1-300
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/ui_lab/rec$VER$SUF"
		rsync -a --delete -e "$SSH" "$HOST:/tmp/sw_lab${VER}${SUF}_$TAG/" "$ROOT/builds/ui_lab/rec$VER$SUF/" && echo "帧和声音已取回到 builds/ui_lab/rec$VER$SUF/"
		exit $code ;;
	drive)
		STEPS="$3"; PREFIX="${4:-run}"
		scp -q -o ConnectTimeout=30 -o BatchMode=yes "$STEPS" "$HOST:$REMOTE/steps.txt" || exit 1
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/drive_v100.sh $REMOTE/project $REMOTE/steps.txt $PREFIX" | cut -c1-600
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	flow)
		MODE="${3:-campaign}"; PREFIX="${4:-flow_$MODE}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/flowtest_v100.sh $REMOTE/project $MODE $PREFIX" | cut -c1-400
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	recordpuzzle)
		LV="${3:-8}"; SECS="${4:-34}"; FPS="${5:-20}"
		$SSH "$HOST" "$ENVS SW_AUTO_PACE=${SW_AUTO_PACE:-2.0} bash $REMOTE/bin/record_puzzle_v100.sh $REMOTE/project $LV $SECS $FPS" | cut -c1-300
		code=${PIPESTATUS[0]}
		rm -rf "$ROOT/builds/variety/puzzle_frames"
		[ "$code" = 0 ] && { mkdir -p "$ROOT/builds/variety/puzzle_frames" && rsync -a -e "$SSH" "$HOST:/tmp/sw_rec/" "$ROOT/builds/variety/puzzle_frames/" && echo "帧已取回到 builds/variety/puzzle_frames/（$(ls "$ROOT/builds/variety/puzzle_frames" | wc -l | tr -d ' ') 张）；拼视频加字幕：tools/playtest/assemble_puzzle.sh"; }
		exit $code ;;
	vbots)
		GAMES="${3:-10}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/versus_bots_v100.sh $REMOTE/project $GAMES" | cut -c1-400
		code=${PIPESTATUS[0]}
		pull vbots
		exit $code ;;
	pbots)
		FROM="${3:-3}"; TO="${4:-8}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/puzzle_bots_v100.sh $REMOTE/project $FROM $TO" | cut -c1-400
		code=${PIPESTATUS[0]}
		pull pbots
		exit $code ;;
	aspect)
		RES="${3:-1152x720}"; PREFIX="${4:-aspect}"
		$SSH "$HOST" "SW_RES=$RES $ENVS bash $REMOTE/bin/aspect_v100.sh $REMOTE/project $PREFIX $RES" | cut -c1-400
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	auto)
		MODE="${3:-campaign}"; BOT="${4:-1}"; MAXL="${5:-999}"; PREFIX="${6:-auto_${MODE}_$BOT}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/autoplay_v100.sh $REMOTE/project $MODE $BOT $MAXL $PREFIX" | cut -c1-400
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	opening)
		WHICH="${3:-A}"; SECS="${4:-4.8}"; FPS="${5:-20}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_opening_v100.sh $REMOTE/project $WHICH $SECS $FPS" | cut -c1-300
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/opening/$WHICH" && rm -f "$ROOT/builds/opening/$WHICH/"*.jpg
		rsync -a -e "$SSH" "$HOST:/tmp/sw_opening_$(basename "${SW_RUN:-x}")_$WHICH/" "$ROOT/builds/opening/$WHICH/" && echo "帧已取回到 builds/opening/$WHICH/（$(ls "$ROOT/builds/opening/$WHICH" | wc -l | tr -d ' ') 张）；拼视频：tools/playtest/assemble_opening.sh $WHICH"
		exit $code ;;
	lobby)
		SECS="${3:-20}"; FPS="${4:-20}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_lobby_v100.sh $REMOTE/project $SECS $FPS" | cut -c1-300
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/lobby/rec" && rm -f "$ROOT/builds/lobby/rec/"*.jpg
		rsync -a -e "$SSH" "$HOST:/tmp/sw_lobby_$(basename "${SW_RUN:-x}")/" "$ROOT/builds/lobby/rec/" && echo "帧已取回到 builds/lobby/rec/（$(ls "$ROOT/builds/lobby/rec" | wc -l | tr -d ' ') 张）；拼视频：tools/playtest/assemble_lobby.sh $FPS"
		exit $code ;;
	stage)
		N="${3:-1}"; SECS="${4:-18}"; FPS="${5:-20}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_stage_v100.sh $REMOTE/project $N $SECS $FPS" | cut -c1-300
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/stage/$N" && rm -f "$ROOT/builds/stage/$N/"*.jpg
		rsync -a -e "$SSH" "$HOST:/tmp/sw_stage_$(basename "${SW_RUN:-x}")_$N/" "$ROOT/builds/stage/$N/" && echo "帧已取回到 builds/stage/$N/（$(ls "$ROOT/builds/stage/$N" | wc -l | tr -d ' ') 张）；拼视频：tools/playtest/assemble_stage.sh $N $FPS"
		exit $code ;;
	versus)
		N="${3:-1}"; SECS="${4:-24}"; FPS="${5:-20}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_versus_v100.sh $REMOTE/project $N $SECS $FPS" | cut -c1-300
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/versus/$N" && rm -f "$ROOT/builds/versus/$N/"*.jpg
		rsync -a -e "$SSH" "$HOST:/tmp/sw_versus_$(basename "${SW_RUN:-x}")_$N/" "$ROOT/builds/versus/$N/" && echo "帧已取回到 builds/versus/$N/（$(ls "$ROOT/builds/versus/$N" | wc -l | tr -d ' ') 张）；拼视频：tools/playtest/assemble_versus.sh $N"
		exit $code ;;
# 录一段换关的过渡。样式放进 SW_TRANSITION 带过去（ENVS 里那一个是空的，会把先给的冲掉，所以先 export 再用）
	transition)
		STYLE="${3:-tiles}"; SECS="${4:-12}"; FPS="${5:-30}"; FMT="${6:-jpg}"
		scp -q -o ConnectTimeout=30 -o BatchMode=yes "$ROOT/tools/playtest/record_transition_v100.sh" "$HOST:$REMOTE/bin/" || exit 1
		export SW_TRANSITION="$STYLE"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/record_transition_v100.sh $REMOTE/project $STYLE $SECS $FPS $FMT" | LC_ALL=C cut -c1-400
		code=${PIPESTATUS[0]}
		mkdir -p "$ROOT/builds/transition/$STYLE" && rm -f "$ROOT/builds/transition/$STYLE/"*
		# 取帧：网络慢的时侯会断。断了就接着传，最多试五回；取回来数一数，不够就不算成功（帧还在服务器上，再跑一遍这个命令就接着传）
		for try in 1 2 3 4 5; do
			rsync -a --partial --timeout=60 -e "$SSH" "$HOST:/tmp/sw_transition_$(basename "$REMOTE")_$STYLE/" "$ROOT/builds/transition/$STYLE/" && break
			sleep 3
		done
		remote_n=$($SSH "$HOST" "ls /tmp/sw_transition_$(basename "$REMOTE")_$STYLE/ 2>/dev/null | grep -c '^transition_'" 2>/dev/null | tail -n 1)
		local_n=$(ls "$ROOT/builds/transition/$STYLE/" | grep -c '^transition_')
		[ "${local_n:-0}" -ge "${remote_n:-1}" ] || { echo "帧没取全：服务器上有 ${remote_n} 个，本机只有 ${local_n} 个。再跑一遍这个命令就接着传"; [ "$code" = 0 ] && code=6; }
		echo "帧已取回到 builds/transition/$STYLE/（$(ls "$ROOT/builds/transition/$STYLE" | grep 'transition_' | sed 's/.*\.//' | sort | uniq -c | awk '{printf "%s 格式 %s 帧 ", $NF, $1}')）；拼视频：tools/playtest/assemble_transition.sh $STYLE"
		exit $code ;;
	mechanics)
		PREFIX="${3:-mechanics}"
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/mechanics_v100.sh $REMOTE/project $PREFIX" | cut -c1-900
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	practice)
		SW_START_LEVEL=13 "$0" "$TAG" drive tools/playtest/steps_practice.txt practice || { echo "RESULT 试玩入口：没过"; exit 1; }
		;;
	puzzles)
	# 谜题关的把关（tools/puzzle_solver.gd，不开窗口）。参数在这儿拼成一串，放在远端的环境变量里带过去（ssh 不保留引号）
	FROM="${3:-3}"; TO="${4:-18}"; EXTRA="${5:-}"
	USER_ARGS="from=$FROM to=$TO"
	[ -n "$EXTRA" ] && USER_ARGS="$USER_ARGS $EXTRA"
	# 日志文件名：只量一档的时侯带上档名（四档可以四个进程并行，各写各的），量全了的叫 puzzles.log
	PTAG="$(printf '%s\n' $EXTRA | sed -n 's/^tiers=//p')"
	$SSH "$HOST" "SW_PUZZLE_ARGS='$USER_ARGS' SW_PUZZLE_TAG='${PTAG:-main}' bash -s '$REMOTE'" <<'REMOTE_SH' | LC_ALL=en_US.UTF-8 awk '{ if ($0 ~ /solution \[/ || length($0) <= 260) print; else print substr($0, 1, 260) }'
G=~/apps/godot/Godot_v4.7.2-stable_linux.x86_64
R="$1"; cd "$R/project" || exit 1
LOG="$1/puzzles.log"
[ "$SW_PUZZLE_TAG" = main ] || LOG="$1/puzzles.$SW_PUZZLE_TAG.log"
$G --headless --path . --script res://tools/puzzle_solver.gd -- $SW_PUZZLE_ARGS > "$LOG" 2>&1
code=$?
errs=$(grep -a -c 'SCRIPT ERROR\|^ERROR:' "$LOG")
grep -a -v 'RESULT failures' "$LOG" | head -n 600
[ "$errs" = 0 ] || { grep -a -A6 'SCRIPT ERROR\|^ERROR:' "$LOG" | head -n 30; }
if [ "$code" = 0 ] && [ "$errs" = 0 ] && grep -a -q 'RESULT failures=0' "$LOG"; then
	echo "RESULT 谜题把关：通过（完整日志在 $LOG）"
else
	echo "RESULT 谜题把关：没过（退出码 $code，脚本报错 $errs 条，完整日志在 $LOG）"
	exit 1
fi
REMOTE_SH
		exit ${PIPESTATUS[0]} ;;
	export)
		scp -q -o ConnectTimeout=30 -o BatchMode=yes "$ROOT/tools/playtest/export_linux_v100.sh" "$HOST:$REMOTE/bin/" || exit 1
		$SSH "$HOST" "bash $REMOTE/bin/export_linux_v100.sh $REMOTE/project $BIN" | cut -c1-400 ;;
	fetch)
		mkdir -p "$ROOT/builds/linux"
		rsync -a --partial -e "$SSH" "$HOST:$BIN" "$ROOT/builds/linux/shouwang.x86_64" && ls -la "$ROOT/builds/linux/shouwang.x86_64" | awk '{print "已取回到 builds/linux/shouwang.x86_64，" $5 " 字节"}' ;;
	smoke)
		STEPS="$3"; PREFIX="${4:-smoke}"
		$SSH "$HOST" "test -x $BIN" || { echo "V100 上还没有导出的可执行文件，先跑 export"; exit 1; }
		scp -q -o ConnectTimeout=30 -o BatchMode=yes "$STEPS" "$HOST:$REMOTE/steps.txt" || exit 1
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/drive_v100.sh $BIN $REMOTE/steps.txt $PREFIX" | cut -c1-600
		code=${PIPESTATUS[0]}
		pull "$PREFIX"
		exit $code ;;
	pull)
		[ -n "${3:-}" ] || { echo "用法: agent.sh $TAG pull <截图前缀>"; exit 1; }
		pull "$3" ;;
	stop)
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/stop_v100.sh $REMOTE/project" ;;
	clean)
		$SSH "$HOST" "$ENVS bash $REMOTE/bin/stop_v100.sh $REMOTE/project; rm -rf $REMOTE /tmp/sw_snap_$TAG.jpg /tmp/sw_snap_$TAG.png /tmp/sw_snap_${TAG}_P*.png; echo \"已删除 V100 上的 $REMOTE\"" ;;
	all)
		for part in head rules mid tail; do
			"reg_$part" || exit 1
		done
		echo "RESULT 完整回归：通过" ;;
	part)
		# 整轮回归的一段（head / rules / mid / tail，见上面 reg_* 前面的说明）：四个标签各跑一段、同时开
		case "${3:-}" in
			head|rules|mid|tail) "reg_$3" || exit 1 ;;
			*) echo "用法: agent.sh $TAG part <head|rules|mid|tail>"; exit 1 ;;
		esac
		echo "RESULT 这一段（$3）：通过" ;;
	*) echo "不认识的命令: ${CMD}"; exit 1 ;;
esac
