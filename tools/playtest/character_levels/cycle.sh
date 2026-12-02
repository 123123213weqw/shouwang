#!/bin/bash
# 角色关的一轮：写进 tools/gen_campaign.py → 同步 → 求解器找解法 → 四档并行量 → 汇总。
# 用法（在工程根目录）：bash tools/playtest/character_levels/cycle.sh <关卡名如 ikk_3> [keep] [传给求解器的额外参数]
#   keep：不找解法，用 builds/character_levels/<关卡名>.sol / .sk 里已经贴好的（tiers.py paste 写的）。
#         求解器先搜出来的那条线多半把步数用光，困难、非常困难两档走不通；手画的线先用 tiers.py check 四档各走一遍，再 keep。
# 角色自己的第 N 张在游戏里是第 N+2 关（头两关是共用的生成关），这儿自己换算。
#   关卡画在同目录的 <关卡名>.py 里（它 print 出 gen_campaign.py 里的一条，setlevel.py 负责换进去）。
#   解法、技能下标、各档的输出都落在 builds/character_levels/（不进仓库）。
#   某一档贴的解法走不通时，自动换上那一档自己搜出来的解再量，最多三回。
#   四档都过退出码才是 0。
# 服务器：默认 WZU_4080（它有自己的显示和显卡，不用 Xvfb）；换别的设 SW_HOST（比如 SW_HOST=WZU_V100），按需再设 SW_RENDERER 等。
#   solver 不开窗口，哪台都行；下面的 drive / pbots 要开窗口
set -o pipefail                        # 关卡脚本 | setlevel.py：前头的脚本挂了也算失败，不然会拿旧关卡接着量
# 解法、技能下标、各档的输出都落在 builds/character_levels/（不进仓库）。
cd "$(dirname "$0")/../../.." || exit 1
HERE=tools/playtest/character_levels
OUT=builds/character_levels
mkdir -p "$OUT"
export SW_HOST="${SW_HOST:-WZU_4080}"
# WZU_4080 有自己的显示和显卡，不用 Xvfb，locale 只有 C.UTF-8 这几种。别的服务器（比如默认的 WZU_V100）用 agent.sh 自己的默认：
# Xvfb 虚拟显示、那台机器自己的显卡；显存被别的任务占满时设 SW_RENDERER=gl（软件渲染）
if [ "$SW_HOST" = WZU_4080 ]; then
	export SW_XVFB="${SW_XVFB:-none}" SW_DISPLAY="${SW_DISPLAY:-:0}" SW_RENDERER="${SW_RENDERER:-nvidia}" LC_ALL="${LC_ALL:-C.UTF-8}"
fi
export SW_AUDIO="${SW_AUDIO:-Dummy}"

n="$1"; shift
keep=0
if [ "$1" = "keep" ]; then keep=1; shift; fi
f="$HERE/$n.py"
[ -f "$f" ] || { echo "没有 $f"; exit 1; }
python3 "$HERE/checkjson.py" --syntax "$f" || { echo "Python 语法错（多半是注释里的引号）"; exit 1; }
num=$(( ${n##*_} + 2 ))                # 角色自己的第 N 张在游戏里是第 N+2 关：头两关（生成出来的）大家共用
# 三、四章（游戏里第 11 关起）要量试玩者（会放技能的那种，栽几回、玩多久）；一、二章量开头 6 步的活路，试玩者关掉省时间
if [ "$num" -ge 11 ]; then model=1; else model=0; fi
who="${n%%_*}"
rm -f "$OUT/$n".easy "$OUT/$n".normal "$OUT/$n".hard "$OUT/$n".extreme "$OUT/$n".find
[ "$keep" = 1 ] || rm -f "$OUT/$n".sol "$OUT/$n".sk

# 把关卡写进 gen_campaign.py，再生成 resources/campaign/<角色>/…。$1 是 final 就带上解法
regen() {
	python3 "$f" "$1" | python3 "$HERE/setlevel.py" "$n" >/dev/null || { echo "写关卡失败"; exit 1; }
	python3 tools/gen_campaign.py . >/dev/null 2>&1 || { echo "生成关卡文件失败"; exit 1; }
	chk=$(python3 "$HERE/checkjson.py" --all) || { echo "$chk" | head -6; echo "有的关卡脚本和生成器里的条目对不上（多半是改脚本时多删了一行）"; exit 1; }
}
regen ""
tools/playtest/agent.sh a7 sync >/dev/null 2>&1 || { echo "连不上服务器 $SW_HOST（先跑 a7 setup）"; exit 1; }

# 第一遍：让求解器找解法（中等档）。keep 的话跳过，用贴好的
if [ "$keep" = 1 ]; then
	[ -s "$OUT/$n.sol" ] && [ -s "$OUT/$n.sk" ] || { echo "keep：builds/character_levels/$n.sol / .sk 里没有解法（先 tiers.py paste）"; exit 1; }
else
	tools/playtest/agent.sh a7 puzzles "$num" "$num" "tiers=normal model=$model char=$who cap=3000000 opencap=400000 $*" > "$OUT/$n.find" 2>&1
	line=$(grep -a -o 'solution \[[^]]*\]' "$OUT/$n.find" | head -1 | sed 's/^solution //')
	skills=$(grep -a -o 'skill_steps \[[^]]*\]' "$OUT/$n.find" | head -1 | sed 's/^skill_steps //')
	[ -n "$line" ] || { echo "求解器没找到解法："; grep -a "FAIL\|解不出" "$OUT/$n.find" | cut -c1-220 | head -5; exit 1; }
	echo "$line" > "$OUT/$n.sol"
	echo "${skills:-[]}" > "$OUT/$n.sk"
fi
regen final
tools/playtest/agent.sh a7 sync >/dev/null 2>&1

# 四档并行量。哪一档贴的解法走不通，就换上那一档自己搜出来的解再量
ok=""
for round in 1 2 3; do
	for t in easy normal hard extreme; do
		( tools/playtest/agent.sh a7 puzzles "$num" "$num" "tiers=$t model=$model char=$who cap=3000000 opencap=400000 $*" > "$OUT/$n.$t" 2>&1 ) &
	done
	wait
	bad=""
	for t in easy normal hard extreme; do grep -q -a "RESULT 谜题把关：通过" "$OUT/$n.$t" || bad="$bad $t"; done
	[ -z "$bad" ] && { ok=1; break; }
	alt=$(grep -a -h '走法：solution' "$OUT/$n.hard" "$OUT/$n.extreme" 2>/dev/null | head -1)
	[ -n "$alt" ] || break
	echo "   第 $round 回：$bad 走不通，换一条那一档自己的解法"
	echo "$alt" | sed 's/^.*solution //' | sed 's/  skill_steps .*//' > "$OUT/$n.sol"
	echo "$alt" | sed 's/^.*skill_steps //' > "$OUT/$n.sk"
	python3 "$HERE/checkjson.py" "$OUT/$n.sol" "$OUT/$n.sk" || exit 1
	regen final
	tools/playtest/agent.sh a7 sync >/dev/null 2>&1
done

for t in easy normal hard extreme; do
	case "$t" in easy) name="简单";; normal) name="中等";; hard) name="困难";; extreme) name="非常困难";; esac
	if grep -q -a "RESULT 谜题把关：通过" "$OUT/$n.$t"; then r="通过"; else r="没过"; fi
	printf "%-10s %s  %s\n" "$name" "$r" "$(grep -a '时机：\|钥匙：\|试玩者：会省事的栽' "$OUT/$n.$t" | cut -c1-400 | tr '\n' ' ' | cut -c1-330)"
	[ "$r" = 没过 ] && grep -a "FAIL" "$OUT/$n.$t" | cut -c1-230 | sed 's/^/           /'
done
[ -n "$ok" ]
