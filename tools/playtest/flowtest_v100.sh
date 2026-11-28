#!/bin/bash
# 过关流程测试：不直接调 next_level，而是让主角一条一条地吃鱼，吃满了跳进传送门，看会不会进下一关。
#   主线：真实地走完第 1 关和最后一关（最后一关走完就是通关，拍下结算画面；一共几关问游戏，debug_state 的 levels）；
#         中间的关卡直接跳过去，只确认都能正常载入。
#   长夜：真实地走完第 1 更和第 8 更。
# 用法: flowtest_v100.sh <工程目录> <campaign|endless> <截图前缀>
# 环境变量同 launch_v100.sh（几个实例同时跑的时候各设各的）。截图写到 $SW_RUN/shots/，文件名以 <前缀>_ 开头。
PROJECT="$1"; MODE="$2"; P="$3"
HERE="$(cd "$(dirname "$0")" && pwd)"
RUN="${SW_RUN:-/home/wzu/shouwang-run}"; SNAP="${SW_SNAP:-/tmp/sw_snap}"; LOG="${SW_LOG:-/tmp/shouwang_run.log}"
PORT="${SW_DEBUG_PORT:-9878}"
mkdir -p "$RUN/shots"
RC="bash $HERE/rc.sh"
bash "$HERE/launch_v100.sh" "$PROJECT" || exit 1
for i in $(seq 1 300); do (echo > /dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 1; done
sleep 8
rcc() { RC_WAIT="${RC_WAIT:-1}" RC_READ="${RC_READ:-4}" $RC "$@" 2>&1 | grep -v '^$'; }
btn() { RC_READ=8 $RC "ui" 2>/dev/null | grep -F "<$1>" | head -n1 | sed -E 's/^BTN \[([0-9.-]+),([0-9.-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1 + $3/2), int($2 + $4/2)}'; }
state() { rcc "call pad_adapter.gd debug_state" | sed 's/OK called debug_state -> //'; }
snap() {
	RC_WAIT=0.3 RC_READ=6 $RC snapshot >/dev/null 2>&1
	RC_WAIT=0.3 RC_READ=8 $RC full >/dev/null 2>&1
	cp "$SNAP.jpg" "$RUN/shots/${P}_$1.jpg"; cp "$SNAP.png" "$RUN/shots/${P}_$1.png"
}
brief() { echo "$1" | grep -o "label='[^']*'\|index=[0-9]*\|tiles=[0-9]*\|fish=[0-9]*/[0-9]*\|moves=[0-9]*\|combo=[0-9]*\|score=[0-9]*\|twist='[^']*'" | sed "s/twist='' //" | tr '\n' ' '; }
fail=0

# 把当前这一关真实地走完：一条一条地吃鱼，吃完了跳进传送门。关卡序号变了就是进了下一关（返回 0）；
# 没鱼也没传送门了、序号却没变，是通关了（返回 2）；这一关没守住（更鼓响了、被影子追上了，debug_state 的 twist）是 3。
#   $1 每跳完一步等几秒（默认 3）；$2 是 route 就照着摆好的路线一口气跳完（带着更鼓、追影的关得这么走：一步一等太慢，
#   影子追得上，2026-11-27 就这样输过一回，调试用的跳法不看结算面板、接着收完了灯，差点当成通关），默认哪条鱼近跳哪条
play_level() {
	local idle=0 before idx_before r after idx_after
	local gap="${1:-3}" mover="${2:-fish}"
	for i in $(seq 1 40); do
		before=$(state)
		idx_before=$(echo "$before" | sed -E 's/.* index=([0-9]+) .*/\1/')
		if [ "$mover" = route ]; then r=$(rcc "call pad_adapter.gd debug_next_route" | sed 's/OK called debug_next_route -> //')
		else r=$(rcc "call pad_adapter.gd debug_next_fish" | sed 's/OK called debug_next_fish -> //'); fi
		case "$r" in
			*busy*) sleep 2 ;;
			*"no fish and no portal"*) idle=$((idle + 1)); sleep 3 ;;
			*) idle=0; sleep "$gap" ;;
		esac
		after=$(state)
		idx_after=$(echo "$after" | sed -E 's/.* index=([0-9]+) .*/\1/')
		echo "  第 $i 跳: $r   →   $(brief "$after")"
		# 没守住：更鼓响了、被影子追上了。调试用的跳法不看结算面板，不查的话它会接着收灯、走进水车，看着像通关
		if echo "$after" | grep -q "twist='..*'"; then
			echo "  >>> 这一关没守住：$(echo "$after" | sed -E "s/.*twist='([^']*)'.*/\1/")"
			return 3
		fi
		if [ "$idx_after" != "$idx_before" ]; then echo "  >>> 进了下一关"; return 0; fi
		[ "$idle" -ge 3 ] && { echo "  >>> 没鱼也没传送门了，序号没变"; return 2; }
	done
	return 1
}

target=$(btn PlayButton); [ "$MODE" = endless ] && target=$(btn EndlessButton)
set -- $target
[ -n "$1" ] || { echo "标题页上找不到模式的按钮（按节点名 PlayButton / EndlessButton），停在这里"; RC_READ=6 $RC "ui" 2>&1 | head -n 12; bash "$HERE/stop_v100.sh" "$PROJECT"; exit 1; }
RC_WAIT=0.3 $RC "click $1 $2" >/dev/null 2>&1
sleep 6
rcc "call pad_adapter.gd debug_unlock_all" >/dev/null
for try in 1 2 3 4; do
	rcc "call pad_adapter.gd debug_pick_character 0" >/dev/null
	sleep 10
	scene=$(rcc "scene" | grep "^OK scene" | cut -c1-100)
	case "$scene" in *main.tscn*) break ;; esac
done
echo "进游戏: $scene"
sleep 10
# 第一次进游戏会先弹"玩法"卡片（整局暂停）：有就点掉
dismiss=$(btn TutorialCloseButton)
[ -n "$dismiss" ] && { RC_WAIT=0.3 $RC "click $dismiss" >/dev/null 2>&1; sleep 1; echo "点掉了第一次的玩法卡片"; }
# 现在是哪一档难度（debug_rules_state 的头几个字；要在游戏里调才答）
tier() { rcc "call pad_adapter.gd debug_rules_state" | sed 's/^OK called debug_rules_state -> //' | cut -d'|' -f1 | tr -d '\n' | sed 's/ *$//'; }
echo "难度: $(tier)"
total=$(state | sed -E 's/.* levels=([0-9]+).*/\1/')
case "$total" in ''|*[!0-9]*) total=0 ;; esac
# 这套流程是按默认的「中等」写的（别的档有风向、蜡烛这些规矩，"一条一条吃鱼"未必走得通）。没临时指定难度的时侯，
# 共用的测试存档里记的不是中等就报清楚，别让人以为是过关流程坏了
if [ -z "${SW_RULESET:-}" ] && [ "$(tier)" != "难度 normal" ]; then
	echo "[没过] 共用的测试存档里记的难度不是中等（$(tier)）。先不带 SW_RULESET 跑一遍 tools/playtest/steps_ruleset.txt 把它拨回去"
	fail=1
fi
echo "开局: $(brief "$(state)")"
snap 01_start
echo "== 真实地走完第一关 =="
play_level
code=$?
case "$code" in
	0) ;;
	3) echo "[没过] 第一关没守住（见上面）"; fail=1 ;;
	*) echo "[没过] 第一关没有走进下一关"; fail=1 ;;
esac
sleep 8
snap 02_after_first
echo "下一关开局: $(brief "$(state)")"

if [ "$MODE" = endless ]; then
	echo "== 跳到第 8 更，真实地走完 =="
	rcc "call pad_adapter.gd debug_goto_level 8" >/dev/null; sleep 10
	snap 03_geng8
	play_level || { echo "[没过] 第 8 更没有走进下一更"; fail=1; }
	sleep 8
	snap 04_after_geng8
else
	last=$total
	[ "$last" -ge 3 ] || { echo "[没过] debug_state 没说游戏里一共有几关（levels=$total），这套流程至少要有 3 关"; fail=1; last=3; }
	if [ "$last" -gt 3 ]; then
		echo "== 第 3 到 $((last - 1)) 关：直接跳过去，确认都能载入（一共 $last 关）=="
		for lvl in $(seq 3 $((last - 1))); do
			rcc "call pad_adapter.gd debug_goto_level $lvl" >/dev/null
			sleep 6
			line="$(brief "$(state)")"
			echo "  $line"
			echo "$line" | grep -q "index=$((lvl - 1)) " || { echo "  [没过] 第 $lvl 关没有载入"; fail=1; }
		done
	fi
	# 最后一关照着路线跳、每步等得短一点：带着更鼓的关有时间的限制
	echo "== 第 $last 关：真实地走完（通关） =="
	rcc "call pad_adapter.gd debug_goto_level $last" >/dev/null; sleep 6
	snap "03_level$last"
	play_level 2 route
	code=$?
	sleep 8
	snap 04_finished
	echo "通关后: $(brief "$(state)")"
	case "$code" in
		2) ;;
		3) echo "[没过] 第 $last 关没守住（见上面）"; fail=1 ;;
		*) echo "[没过] 走完第 $last 关后没有停下来（应该停在结算画面）"; fail=1 ;;
	esac
fi

echo "== 运行日志里的报错 =="
errs=$(grep -c 'SCRIPT ERROR' "$LOG")
others=$(grep -c '^ERROR' "$LOG")
echo "SCRIPT ERROR: $errs   ERROR: $others"
sed "s/\x1b\[[0-9;]*m//g" "$LOG" | grep -A3 "SCRIPT ERROR\|^ERROR" | head -n 20 | cut -c1-220
[ "$errs" = 0 ] && [ "$others" = 0 ] || fail=1
cp "$LOG" "$RUN/shots/${P}_run.log"
bash "$HERE/stop_v100.sh" "$PROJECT"
[ "$fail" = 0 ] && echo "RESULT 过关流程（$MODE）：通过" || echo "RESULT 过关流程（$MODE）：没过"
exit $fail
