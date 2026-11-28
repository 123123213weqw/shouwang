#!/bin/bash
# 对战的平衡数：五种玩法各让两个机器人打几局（主角和对手都是"随手玩"的贪心打法），数主角赢了几局。
# README「对战」那一节里的数就是这儿量的。离线模拟（BoardSim）的规矩改过以后重跑一遍，别照抄旧的。
# 轮战例外：它只有「香烧完」一个结局，过一张棋盘香接长 15 秒，机器人六七秒就过一张，香越接越长、打不完。
# 所以轮战每局只打 60 秒，记这时过了几张。
# 用法: versus_bots_v100.sh <工程目录> [每种打几局=10]
# 环境变量同 launch_v100.sh。每局从标题页开（debug_versus n 1），打完回标题页再开下一局。
# 退出码：日志里有报错、或者有哪一局没打出结果，就是 1。输赢本身只报数
PROJECT="$1"; GAMES="${2:-10}"
P="vbots"
HERE="$(cd "$(dirname "$0")" && pwd)"
RUN="${SW_RUN:-$HOME/shouwang-run}"; LOG="${SW_LOG:-/tmp/shouwang_run.log}"
PORT="${SW_DEBUG_PORT:-9878}"
mkdir -p "$RUN/shots"
export SW_OPENING=off SW_BOOT_WAIT=2
bash "$HERE/launch_v100.sh" "$PROJECT" || exit 1
up=0
for i in $(seq 1 300); do
	(echo > /dev/tcp/127.0.0.1/$PORT) 2>/dev/null && { up=1; break; }
	sleep 1
done
[ "$up" = 1 ] || { echo "调试端口没起来"; bash "$HERE/stop_v100.sh" "$PROJECT"; exit 1; }
sleep 8
rcc() { RC_WAIT="${RC_WAIT:-1}" RC_READ="${RC_READ:-4}" $RC "$@" 2>&1 | grep -v '^$'; }
RC="bash $HERE/rc.sh"
rcc "call pad_adapter.gd debug_unlock_all" >/dev/null
RES="$RUN/shots/${P}_results.txt"; : > "$RES"
NAMES=("" 抢灯 追影 夺岸 轮战 对弈)
# 离开这一局以前：先让替主角打的机器人停手，等这一跳落地、灯摆完再切场景。
# 不然轮战里它几秒就换一张棋盘，正好赶上灯摆到一半把场景切走，会报「place_deal 等完以后发现实例已经没了」
leave_game() {
	rcc "call pad_adapter.gd debug_versus_auto 0" >/dev/null
	sleep 2
	wait_ready
	rcc "call scene_manager.gd load_title" >/dev/null
	sleep 5
}
wait_ready() {
	for try in $(seq 1 20); do
		case "$(rcc "call pad_adapter.gd debug_state")" in *" ready=true "*) return ;; esac
		sleep 1
	done
}
echo "== 对战：两个机器人对打，每种 ${GAMES} 局 =="
fail=0
for n in 1 2 3 4 5; do
	won=0; lost=0; none=0; boards_sum=0
	for g in $(seq 1 "$GAMES"); do
		# 不在标题页上就先回去（上一局打完、或者上一局没打完）
		if [ "$(rcc "scene" | grep -c 'title.tscn')" != 1 ]; then rcc "call scene_manager.gd load_title" >/dev/null; sleep 6; fi
		rcc "call pad_adapter.gd debug_versus $n 1" >/dev/null
		t0=$(date +%s); out=""
		if [ "$n" = 4 ]; then
			# 轮战：打 60 秒，记过了几张
			sleep 60
			out=$(rcc "call pad_adapter.gd debug_versus 0" | grep "RESULT")
			got=$(echo "$out" | sed -n 's/.*｜过了 \([0-9]*\) 张.*/\1/p')
			if [ -n "$got" ]; then boards_sum=$((boards_sum + got)); r="过了 $got 张"; echo "VBOTS $n $got" >> "$RES"; else none=$((none + 1)); r="没读到"; fi
			echo "   ${NAMES[$n]} 第 $g 局：$r"
			leave_game
			continue
		fi
		while :; do
			out=$(rcc "call pad_adapter.gd debug_versus 0" | grep "RESULT")
			case "$out" in *：赢*|*：输*) break ;; esac
			[ $(( $(date +%s) - t0 )) -gt 170 ] && break
			sleep 3
		done
		case "$out" in
			*：赢*) won=$((won + 1)); r="赢" ;;
			*：输*) lost=$((lost + 1)); r="输" ;;
			*) none=$((none + 1)); r="没结果" ;;
		esac
		echo "VBOTS $n $r" >> "$RES"
		echo "   ${NAMES[$n]} 第 $g 局：$r（$(( $(date +%s) - t0 )) 秒）$(echo "$out" | sed 's/.*｜/｜/' | cut -c1-110)"
		leave_game
done
	if [ "$n" = 4 ]; then
		said="每局打 60 秒，平均过了 $((boards_sum / GAMES)) 张棋盘"
		[ "$none" = 0 ] || said="$said、$none 局没读到"
	else
		said="主角赢 $won 局、输 $lost 局"
		[ "$none" = 0 ] || said="$said、$none 局没打出结果"
	fi
		echo "   → ${NAMES[$n]}：$said（共 $GAMES 局）"
	[ "$none" = 0 ] || fail=1
done
cp "$LOG" "$RUN/shots/${P}_run.log"
echo "== 运行日志里的报错 =="
errs=$(grep -c 'SCRIPT ERROR' "$LOG"); others=$(grep -c '^ERROR' "$LOG")
echo "SCRIPT ERROR: $errs   ERROR: $others"
sed "s/\x1b\[[0-9;]*m//g" "$LOG" | grep -A4 "SCRIPT ERROR\|^ERROR" | head -n 20 | cut -c1-220
[ "$errs" = 0 ] && [ "$others" = 0 ] || { echo "[没过] 日志里有报错"; fail=1; }
bash "$HERE/stop_v100.sh" "$PROJECT"
[ "$fail" = 0 ] && echo "RESULT 对战的平衡数：量完了（$GAMES 局一种，见上）" || echo "RESULT 对战的平衡数：没量完（有没打出结果的局，或者日志里有报错）"
exit $fail
