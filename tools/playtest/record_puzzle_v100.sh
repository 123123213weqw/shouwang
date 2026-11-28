#!/bin/bash
# 录一段"不动脑卡住 → 动脑过关"的素材（谜题关，默认第 8 关 鼓亭）。两段，各录成一组帧，放在 SW_REC 目录里：
#   puzzle_dumb   让"最近灯就跳"的机器人打（真时间、真更鼓）：顺着灯走到头，亭子进不去；再把更鼓拨到只剩几秒，鼓响、出结算
#   puzzle_smart  重来，照解法走的机器人打：先收岸边那盏灯，连击够了再跳进亭子，四盏木桩灯一起卷走，过关
# 帧留在服务器的 SW_REC（默认 /tmp/sw_rec）里，由 agent.sh 的 recordpuzzle 取回本机 builds/variety/puzzle_frames/，
# 再用 tools/playtest/assemble_puzzle.sh 拼成视频、加字幕。
# 用法: record_puzzle_v100.sh <工程目录> [关=8] [动脑那段录几秒=34] [每秒几张=20]
#   不动脑那段比动脑那段短 6 秒：它走到头就停了，等更鼓响了、出结算就够
# 环境变量同 launch_v100.sh。SW_AUTO_PACE 设机器人每步等几秒（录像是给人看的，agent.sh 默认给 2.0；平时 0.4）
PROJECT="$1"; LV="${2:-8}"; SMART_SECS="${3:-34}"; FPS="${4:-20}"; DUMB_SECS=$((SMART_SECS - 6))
HERE="$(cd "$(dirname "$0")" && pwd)"
LOG="${SW_LOG:-/tmp/shouwang_run.log}"
PORT="${SW_DEBUG_PORT:-9878}"
DIR="${SW_REC:-/tmp/sw_rec}"
rm -rf "$DIR"; mkdir -p "$DIR"
export SW_REC="$DIR" SW_OPENING="${SW_OPENING:-off}" SW_BOOT_WAIT="${SW_BOOT_WAIT:-2}"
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
btn() { RC_READ=8 $RC "ui" 2>/dev/null | grep -F "<$1>" | head -n1 | sed -E 's/^BTN \[([0-9.-]+),([0-9.-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1 + $3/2), int($2 + $4/2)}'; }
target=$(btn PlayButton)
[ -n "$target" ] || { echo "标题页上找不到「开始」，停在这里"; bash "$HERE/stop_v100.sh" "$PROJECT"; exit 1; }
RC_WAIT=0.3 $RC "click $target" >/dev/null 2>&1
sleep 5
rcc "call pad_adapter.gd debug_unlock_all" >/dev/null
for try in 1 2 3; do
	rcc "call pad_adapter.gd debug_pick_character 0" >/dev/null
	sleep 8
	scene=$(rcc "scene" | grep "^OK scene" | cut -c1-60)
	case "$scene" in *main.tscn*) break ;; esac
done
dismiss=$(btn TutorialCloseButton)
[ -n "$dismiss" ] && { RC_WAIT=0.3 $RC "click $dismiss" >/dev/null 2>&1; sleep 1; }
sleep 3
echo "难度: $(rcc "call pad_adapter.gd debug_rules_state" | cut -d'|' -f1 | sed 's/^OK called debug_rules_state -> //')，每步等 ${SW_AUTO_PACE:-0.4} 秒"

# 从某一关从头开始录。who 是 route（照解法走）或者几号贪心机器人。开录以前先把更鼓按停，开录了再放
part() {
	local name=$1 who=$2 secs=$3
	rcc "call pad_adapter.gd debug_twist 1 1" >/dev/null
	rcc "call pad_adapter.gd debug_puzzle_restart $LV" >/dev/null
	sleep 11
	rcc "call pad_adapter.gd debug_record $secs $FPS $name"
	rcc "call pad_adapter.gd debug_twist 1 0" >/dev/null
	if [ "$who" = route ]; then
		rcc "call pad_adapter.gd debug_autoplay 1 $LV" >/dev/null
	else
		rcc "call pad_adapter.gd debug_auto_bot $who" >/dev/null
		rcc "call pad_adapter.gd debug_autoplay 2 $LV" >/dev/null
	fi
}
wait_done() {
	local t0=$(date +%s)
	while ! grep -a -q "RECORD_DONE $1 " "$LOG"; do
		[ $(( $(date +%s) - t0 )) -gt 90 ] && { echo "等不到 $1 录完"; break; }
		sleep 2
	done
	echo "$1：$(grep -a "RECORD_DONE $1 " "$LOG" | tail -n1 | cut -c1-80)；$(grep -a 'AUTOPLAY_RESULT' "$LOG" | tail -n1 | sed 's/.*AUTOPLAY_RESULT //' | cut -c1-120)"
}

part puzzle_dumb 0 $DUMB_SECS
# 它走完以后干等着（人还能在空格上跳到步数用完）。不干等：录像的第 20 秒把更鼓拨到只剩 3 秒，鼓一响就出结算。
# part 发完几条遥控就返回了，那时录像已经开了 4 秒上下，所以这儿只等 16 秒
sleep 16
rcc "call pad_adapter.gd debug_twist 2 3" >/dev/null
wait_done puzzle_dumb
part puzzle_smart route $SMART_SECS
wait_done puzzle_smart
sleep 2
bash "$HERE/stop_v100.sh" "$PROJECT"
# 帧是游戏退出时才一并落盘的：等到文件数不再变
for i in 1 2 3 4 5 6; do
	n1=$(ls "$DIR" | wc -l); sleep 3; n2=$(ls "$DIR" | wc -l)
	[ "$n1" = "$n2" ] && break
done
echo "帧数：$(ls "$DIR"/puzzle_dumb_*.jpg 2>/dev/null | wc -l) + $(ls "$DIR"/puzzle_smart_*.jpg 2>/dev/null | wc -l)，共 $(du -sh "$DIR" | cut -f1)，在 $DIR"
