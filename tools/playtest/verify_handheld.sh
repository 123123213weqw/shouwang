#!/bin/bash
# 在掌机上试跑：启动 → 标题页（一张长卷）→ 翻到去处、点"巡夜" → 卷轴滚到同伴、点"守夜人" → 进游戏 → 跳到棋盘最大的第 12 关
# 摆一棋盘的东西，每一步截一张全分辨率的图，最后把游戏关掉。截图写到掌机的 /tmp/hh_*.png。
# 进游戏走的和手柄的 A 键是同一段（遥控的 click：手柄适配层把它变成合成的鼠标）；服务器上同这条路的是 tools/playtest/steps_lab_enter.txt
#
# 会占住掌机的屏幕，还会重启、关掉正在跑的游戏：只能在确认没人在掌机上玩的时候用。
#   游戏正在跑的时候直接停下，不动它。
#   必须带上参数 yes（确认过没人在玩）才会启动，不然只报状态就退出。
# 用法（从本机把脚本送过去执行）: ssh -J WZU_V100 RWKV_Tail 'bash -s yes' < tools/playtest/verify_handheld.sh
# 调试遥控只监听掌机本机的 127.0.0.1:9878（游戏里 pad_adapter.gd）
rc() { exec 3<>/dev/tcp/127.0.0.1/9878 || return 1; printf "%s\n" "$1" >&3; sleep "${2:-0.6}"; timeout "${3:-8}" cat <&3 | grep -v '^$' | head -n "${4:-6}"; exec 3>&- 3<&-; }
snap() { rc "full" 1 >/dev/null 2>&1; cp /tmp/sw_snap.png "/tmp/hh_$1.png"; echo "截图 hh_$1.png"; }
LOG=~/apps/shouwang/game.log
if pgrep -x shouwang.x86_64 >/dev/null; then
	echo "掌机上的游戏正在运行，不做试跑（不动它）"; exit 2
fi
if [ "${1:-}" != yes ]; then
	echo "没有带参数 yes：没确认过掌机上没人在玩，不启动游戏"; exit 3
fi
bash ~/apps/shouwang/launch.sh
for i in $(seq 1 60); do (echo > /dev/tcp/127.0.0.1/9878) 2>/dev/null && break; sleep 1; done
sleep 12            # 第一次启动要编译着色器，读早了遥控会返回空
echo "画面: $(rc "size" 1 | head -n 1)   （调试端口在第 $i 秒起来）"
# 等长卷挂上（遥控偶尔读不到：多试几回）
state=""
for attempt in 1 2 3 4 5 6; do
	state=$(rc "call autoload/ui_lab.gd debug_state" 1 10 2 | sed 's/^OK called debug_state -> //' | head -n 1)
	case "$state" in 第2版「长卷」*) break ;; esac
	sleep 3
done
case "$state" in
	第2版「长卷」*) ;;
	*) echo "标题页上没等到长卷（$state），停在这里，不再往下做"; exit 4 ;;
esac
# 开场动画播完再动手（播着的时侯点它是跳过开场）：最多等 40 秒
for attempt in $(seq 1 20); do
	o=$(rc "call pad_adapter.gd debug_opening_state" 1 10 2 | head -n 1)
	case "$o" in *"播着"*) sleep 2 ;; *) break ;; esac
done
echo "开场: $o"
snap title
read -r W H < <(rc "size" 1 10 2 | sed -nE 's/^OK viewport ([0-9]+)x([0-9]+).*/\1 \2/p' | head -n 1)
[ -n "${W:-}" ] && [ -n "${H:-}" ] || { echo "读不到画面大小，停在这里，不再往下做"; exit 4; }
# 去处那一段停在正中的时侯，"巡夜"在画面宽的 (0.5 − 0.28 × 0.78) 处；同伴那一段停在正中的时侯，"守夜人"在 (0.5 − 0.375 × 0.78) 处；
# 高都是 0.47（同 lab_scroll.gd 的 _sx 和 _layout）
way=$(awk -v w="$W" -v h="$H" 'BEGIN{printf "%d %d", (0.5 - 0.28 * 0.78) * w, 0.47 * h}')
friend=$(awk -v w="$W" -v h="$H" 'BEGIN{printf "%d %d", (0.5 - 0.375 * 0.78) * w, 0.47 * h}')
echo "画面 ${W}×${H}：去处那一段的「巡夜」在 ($way)，同伴那一段的「守夜人」在 ($friend)"
rc "call pad_adapter.gd debug_unlock_all" 1 >/dev/null
# 翻到去处（手柄是 RB）：遥控直接调翻页那一个函数，再点"巡夜"
rc "call autoload/ui_lab.gd call_lab debug_step 1" 1 >/dev/null
sleep 3
rc "click $way" 1 >/dev/null
sleep 4
echo "挑了去处: $(rc "call autoload/ui_lab.gd debug_state" 1 10 2 | sed 's/^OK called call_lab -> //' | cut -c1-220)"
snap select
rc "click $friend" 1 >/dev/null
sleep 16
echo "进游戏: $(rc "call pad_adapter.gd debug_run_check campaign" 1 10 2 | sed 's/^OK called debug_run_check -> //')"
echo "第 1 关: $(rc "call pad_adapter.gd debug_state" 1 | sed 's/OK called debug_state -> //' | cut -c1-150)"
snap level1
rc "call pad_adapter.gd debug_goto_level 12" 1
sleep 16
rc "call pad_adapter.gd debug_spawn_all 0" 1 >/dev/null
rc "spawn res://resources/heart.tres 2" 1 >/dev/null
rc "spawn res://resources/upgrades/chest.tres 2" 1 >/dev/null
rc "spawn res://resources/upgrades/combooo.tres 8" 1 >/dev/null
sleep 6
echo "第 12 关: $(rc "call pad_adapter.gd debug_state" 1 | sed 's/OK called debug_state -> //' | cut -c1-150)"
snap level12
errs=$(grep -c 'SCRIPT ERROR' "$LOG" 2>/dev/null)
others=$(grep -c '^ERROR' "$LOG" 2>/dev/null)
echo "日志里的报错: SCRIPT ERROR=${errs:-0}   ERROR=${others:-0}"
sed 's/\x1b\[[0-9;]*m//g' "$LOG" 2>/dev/null | grep -A4 "SCRIPT ERROR\|^ERROR" | head -n 12 | cut -c1-200
for p in $(pgrep -x shouwang.x86_64); do kill "$p" 2>/dev/null; done
echo "试跑结束，游戏已关掉"
