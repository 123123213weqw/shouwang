#!/bin/bash
# 真游戏里验"不动脑必输、动脑才过得去"（谜题关，第 3 关起）。离线的把关（tools/puzzle_solver.gd）用同一套规矩算过一遍，
# 这儿是引擎里的真跳、真道具、真更鼓：每一关从头开始，让三台"不动脑"的机器人各打一遍，再让照解法走的机器人打一遍。
#   贪心的三台（BoardSim.next_move）：0 最近灯就跳、1 最近的东西就拿、2 灯够不着了才找道具。按章要求前几台必须输：
#   第一章（第 3、4 关）第一台，第二章（第 5 到 8 关）前两台，第三章（第 9 到 12 关）前两台，第四章（第 13 到 18 关）三台。简单档不要求（那一档本来就松），只报输赢
#   照解法走的（机器人 1）：每一关都要过。哪一跳引擎说跳不到，就是解法和引擎对不上（AUTOPLAY_BROKEN）
# 用法: puzzle_bots_v100.sh <工程目录> [from=3] [to=18]
#   别的角色自己的一套关（resources/campaign/<角色 id>/，16 张，在游戏里是第 3 到 18 关）：SW_CHAR 是选人界面上的第几张卡
#   （守夜人 0、小鼓手 5），SW_LEVEL_MAP 是四章各到第几关（逗号隔开；默认 4,8,12,18 是守夜人的，角色自己的 16 张是 6,10,14,18）。
#   各章要求前几台不动脑的机器人输：1、2、2、3。
#     SW_CHAR=5 SW_LEVEL_MAP=6,10,14,18 tools/playtest/agent.sh a7 pbots 3 18
# 环境变量同 launch_v100.sh（SW_AUTO_PACE 设机器人每走一步等几秒）。每打完一遍截一张图。
# 退出码：照解法走的有哪一关没过、该输的机器人赢了、出现过"跳不到"、或者日志里有报错，就是 1
PROJECT="$1"; FROM="${2:-3}"; TO="${3:-8}"
CHAR="${SW_CHAR:-0}"; MAP="${SW_LEVEL_MAP:-4,8,12,18}"
IFS=',' read -r -a ENDS <<< "$MAP"
P="pbots"
HERE="$(cd "$(dirname "$0")" && pwd)"
RUN="${SW_RUN:-/home/wzu/shouwang-run}"; SNAP="${SW_SNAP:-/tmp/sw_snap}"; LOG="${SW_LOG:-/tmp/shouwang_run.log}"
PORT="${SW_DEBUG_PORT:-9878}"
mkdir -p "$RUN/shots"; rm -f "$RUN/shots/${P}_"*
RC="bash $HERE/rc.sh"
bash "$HERE/launch_v100.sh" "$PROJECT" || exit 1
for i in $(seq 1 300); do (echo > /dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 1; done
sleep 8
rcc() { RC_WAIT="${RC_WAIT:-1}" RC_READ="${RC_READ:-4}" $RC "$@" 2>&1 | grep -v '^$'; }
btn() { RC_READ=8 $RC "ui" 2>/dev/null | grep -F "<$1>" | head -n1 | sed -E 's/^BTN \[([0-9.-]+),([0-9.-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1 + $3/2), int($2 + $4/2)}'; }
snap() {
	RC_WAIT=0.3 RC_READ=6 $RC snapshot >/dev/null 2>&1
	RC_WAIT=0.3 RC_READ=8 $RC full >/dev/null 2>&1
	cp "$SNAP.jpg" "$RUN/shots/${P}_$1.jpg" 2>/dev/null; cp "$SNAP.png" "$RUN/shots/${P}_$1.png" 2>/dev/null
}

target=$(btn PlayButton)
[ -n "$target" ] || { echo "标题页上找不到「开始」，停在这里"; bash "$HERE/stop_v100.sh" "$PROJECT"; exit 1; }
RC_WAIT=0.3 $RC "click $target" >/dev/null 2>&1
sleep 6
rcc "call pad_adapter.gd debug_unlock_all" >/dev/null
scene=""
for try in 1 2 3 4; do
	rcc "call pad_adapter.gd debug_pick_character $CHAR" >/dev/null
	sleep 10
	scene=$(rcc "scene" | grep "^OK scene" | cut -c1-100)
	case "$scene" in *main.tscn*) break ;; esac
done
echo "进游戏: $scene"
dismiss=$(btn TutorialCloseButton)      # 第一次进游戏会先弹"玩法"卡片（整局暂停）：有就点掉
[ -n "$dismiss" ] && { RC_WAIT=0.3 $RC "click $dismiss" >/dev/null 2>&1; sleep 1; echo "点掉了第一次的玩法卡片"; }
sleep 4
ruleset=$(rcc "call pad_adapter.gd debug_rules_state" | sed 's/^OK called debug_rules_state -> //' | cut -d'|' -f1 | sed -E 's/.*难度 *([a-z]+).*/\1/')
echo "难度: $ruleset"

# 一关打一遍。who 是几号贪心机器人（0、1、2），route 是照解法走的。打完往记录里写一行：PBOTS 关 谁 输赢
NAMES=("最近灯" "最近的东西" "卡住才找道具")
run_one() {
	local lv=$1 who=$2 before t0 line title name
	rcc "call pad_adapter.gd debug_puzzle_restart $lv" >/dev/null
	sleep 7
	# 关名等换关以后再取（换以前取到的是上一遍打到的那一关）
	name=$(rcc "call pad_adapter.gd debug_state" | grep -o "label='[^']*'" | head -n1)
	before=$(grep -a -c "AUTOPLAY_RESULT" "$LOG")
	if [ "$who" = route ]; then
		rcc "call pad_adapter.gd debug_autoplay 1 $lv" >/dev/null
	else
		rcc "call pad_adapter.gd debug_auto_bot $who" >/dev/null
		rcc "call pad_adapter.gd debug_autoplay 2 $lv" >/dev/null
	fi
	t0=$(date +%s)
	while :; do
		[ "$(grep -a -c 'AUTOPLAY_RESULT' "$LOG")" -gt "$before" ] && break
		[ $(( $(date +%s) - t0 )) -gt 240 ] && break
		sleep 2
	done
	line=$(grep -a "AUTOPLAY_RESULT" "$LOG" | tail -n 1 | sed 's/.*AUTOPLAY_RESULT //')
	title=$(rcc "call pad_adapter.gd debug_twist_state" | grep -o "标题「[^」]*」" | head -n1 | sed 's/标题「//; s/」//')
	local who_name="照解法走"; [ "$who" != route ] && who_name="贪心 ${NAMES[$who]}"
	local out
	out=$(printf '%s\n' "$line" | python3 -c '
import json, sys
try:
    r = json.loads(sys.stdin.read())
except Exception:
    r = {}
res = str(r.get("result", ""))
lv = int(sys.argv[1])
steps = r.get("levels", [])
# 过了这一关：要么机器人因为到了关卡上限停下来（"reached level limit N"），要么这一关是最后一关、
# 打完出来的是通关面板（"completed"，记录里最后一关就是它）
won = (res.startswith("reached level limit") and res.endswith(" " + str(lv))) or (res == "completed" and bool(steps) and steps[-1].get("level") == lv)
out = "赢" if won else "输"
if res == "": out = "没结果"
if won and res == "completed": res = "守到天明（通关）"
print("PBOTS %d %s %s" % (lv, sys.argv[2], out))
why = sys.argv[3] if sys.argv[3] else res
if steps:
    m = steps[-1].get("missteps", [])
    why += "，踩空 %d 下" % (m[-1] if m else 0)
print("   第 %2d 关 %s ｜ %-16s %s（%s）" % (lv, sys.argv[4], sys.argv[5], out, why))
' "$lv" "$who" "$title" "${name#label=}" "$who_name")
	echo "$out"
	echo "$out" | grep -a "^PBOTS " >> "$RES"
snap "L${lv}_$who"
}

RES="$RUN/shots/${P}_results.txt"; : > "$RES"
echo "== 每一关：三台不动脑的机器人，和照解法走的 =="
for lv in $(seq "$FROM" "$TO"); do
	for who in 0 1 2 route; do run_one "$lv" "$who"; done
done
cp "$LOG" "$RUN/shots/${P}_run.log"

echo "== 结论 =="
fail=0
for lv in $(seq "$FROM" "$TO"); do
	# 这一关在哪一章（各章到第几关见 SW_LEVEL_MAP），这一章要求前几台不动脑的机器人输
	if [ "$lv" -le "${ENDS[0]}" ]; then must=1; elif [ "$lv" -le "${ENDS[1]}" ]; then must=2; elif [ "$lv" -le "${ENDS[2]}" ]; then must=2; else must=3; fi
	said=""; bad=0
	for b in 0 1 2; do
		r=$(awk -v l="$lv" -v w="$b" '$1 == "PBOTS" && $2 == l && $3 == w {print $4}' "$RES")
		said="$said  ${NAMES[$b]} $r"
		if [ "$ruleset" != easy ] && [ "$b" -lt "$must" ] && [ "$r" != 输 ]; then bad=$((bad + 1)); fi
		[ "$r" = 没结果 ] && { echo "[没过] 第 $lv 关：${NAMES[$b]}没打出结果（超时）"; fail=1; }
	done
	route_res=$(awk -v l="$lv" '$1 == "PBOTS" && $2 == l && $3 == "route" {print $4}' "$RES")
	echo "   第 $lv 关  $said  ｜ 照解法走 $route_res"
	if [ "$route_res" != 赢 ]; then echo "[没过] 第 $lv 关：照解法走的机器人没过（$route_res），贴的解法在引擎里走不通"; fail=1; fi
	if [ "$bad" != 0 ]; then echo "[没过] 第 $lv 关：这一章要求前 $must 台不动脑的机器人输，有 $bad 台赢了"; fail=1; fi
done
broken=$(grep -a -c "AUTOPLAY_BROKEN" "$LOG")
[ "$broken" = 0 ] || { echo "[没过] 有 $broken 次照着路线走却跳不到"; grep -a "AUTOPLAY_BROKEN" "$LOG" | head -n 6 | cut -c1-220; fail=1; }
badboard=$(grep -a -c "AUTOPLAY_BOARD_BAD" "$LOG")
[ "$badboard" = 0 ] || { echo "[没过] 有 $badboard 次查出棋盘上的登记不对"; fail=1; }
echo "== 运行日志里的报错 =="
errs=$(grep -c 'SCRIPT ERROR' "$LOG"); others=$(grep -c '^ERROR' "$LOG")
echo "SCRIPT ERROR: $errs   ERROR: $others"
sed "s/\x1b\[[0-9;]*m//g" "$LOG" | grep -A4 "SCRIPT ERROR\|^ERROR" | head -n 20 | cut -c1-220
[ "$errs" = 0 ] && [ "$others" = 0 ] || { echo "[没过] 日志里有报错"; fail=1; }
bash "$HERE/stop_v100.sh" "$PROJECT"
[ "$fail" = 0 ] && echo "RESULT 不动脑必输（真游戏，$ruleset，第 $FROM 到 $TO 关）：通过" || echo "RESULT 不动脑必输（真游戏，$ruleset，第 $FROM 到 $TO 关）：没过"
exit $fail
