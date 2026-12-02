#!/bin/bash
# 录一段界面试验稿（scripts/uis/lab/）的演示：游戏一起来就打开第几版，稳一会儿以后它按时间表自己演一遍，画面和声音一起录。
# 试验稿自己录（scripts/autoload/ui_lab.gd 的 start_capture）：帧走 PadAdapter 那一套（SW_REC 目录，名字是 lab<第几版>_0000.png），
# 声音挂在主总线上录成同目录的 lab<第几版>.wav，两个是同一帧里开始的，拼的时侯不用对齐。
# 帧留在服务器的 /tmp/sw_lab<第几版>_<标签>/：取回到本机 builds/ui_lab/rec<第几版>/，再拼成视频 tools/playtest/assemble_lab.sh <第几版>
# 用法: record_lab_v100.sh <工程目录> <第几版 1|2|3> [录几秒] [每秒几张=30] [哪种设备 touch|desktop|pad]
# 带上最后那个，是录"操作提示"的那一段：提示照那一种设备显示，只演十来秒（SW_UI_DEMO=short），
# 帧和声音的名字后面跟着设备（lab2_touch_0000.jpg、lab2_touch.wav）
# 存 JPG：画面很暗，存 PNG 不偏色，可是存一张要三百毫秒上下，游戏就被拖成慢动作，录下来的声音（按真实时间走）和画面对不上。
# 环境变量 SW_REC_FMT=png 可以改回去。实际的帧率（存了几张 ÷ 真实过了几秒）记在 fps.txt 里，拼片子按它算
# 环境变量同 launch_v100.sh。
PROJECT="$1"; VER="${2:-1}"; SECS="${3:-24}"; FPS="${4:-30}"; DEV="${5:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
LOG="${SW_LOG:-/tmp/shouwang_run.log}"
PORT="${SW_DEBUG_PORT:-9878}"
NAME="lab${VER}"
DEMO=1
[ -n "$DEV" ] && NAME="lab${VER}_${DEV}" && DEMO=short
DIR="/tmp/sw_${NAME}_$(basename "${SW_RUN:-x}")"        # 带上标签：几个标签同时录的时侯别写进同一个目录
rm -rf "$DIR"
# 不播开场动画（游戏一来就在标题页上）
export SW_OPENING=off SW_BOOT_WAIT=3 SW_REC="$DIR" SW_REC_FMT="${SW_REC_FMT:-jpg}" SW_UI_LAB="$VER" SW_UI_DEMO="$DEMO" SW_UI_SECS="$SECS" SW_UI_FPS="$FPS" SW_UI_WAIT=2.5 SW_UI_DEV="$DEV"
bash "$HERE/launch_v100.sh" "$PROJECT" || exit 1
echo "$SECS" > "$DIR/secs.txt"                       # 说好录几秒
up=0
for i in $(seq 1 500); do
	(echo > /dev/tcp/127.0.0.1/$PORT) 2>/dev/null && { up=1; break; }
	# 脚本有编译错误的话端口永远起不来，不用干等
	grep -a -q "is not compiling\|Failed to create an autoload" "$LOG" 2>/dev/null && break
	sleep 1
done
if [ "$up" != 1 ]; then
	echo "调试端口没起来。日志末尾："; tail -n 12 "$LOG" | cut -c1-200
	bash "$HERE/stop_v100.sh" "$PROJECT"; exit 1
fi
printf '渲染方式：%s\n' "$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -a -m1 'Using Device' | sed 's/.*- Using/Using/' | cut -c1-70)"
for i in $(seq 1 $((SECS + 60))); do grep -a -q "LAB_CAPTURE_DONE" "$LOG" 2>/dev/null && break; sleep 1; done
sleep 2
sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -a "LAB_CAPTURE\|RECORD_DONE" | cut -c1-200
# 实际的帧率：存了几张 ÷ 真实过了几秒（RECORD_START、RECORD_DONE 两行里记着开录、录完的时刻）。游戏被存图拖慢了的时侯，
# 这个数比说好的小，拼片子得按它来，声音才对得上
t0=$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -a "RECORD_START" | tail -n 1 | awk '{print $2}')
t1=$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -a "RECORD_DONE" | tail -n 1 | awk '{print $4}')
n=$(ls "$DIR"/${NAME}_*.jpg "$DIR"/${NAME}_*.png 2>/dev/null | wc -l | tr -d ' ')
echo "$NAME" > "$DIR/name.txt"                          # 帧和声音的名字（拼片子的按它找）
if [ -n "$t0" ] && [ -n "$t1" ] && [ "$t1" -gt "$t0" ]; then
	awk -v n="$n" -v a="$t0" -v b="$t1" 'BEGIN{printf "%.3f\n", n / ((b - a) / 1000000.0)}' > "$DIR/fps.txt"
	echo "实际的帧率：每秒 $(cat "$DIR/fps.txt") 张（真实过了 $(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", (b - a) / 1000000.0}') 秒，说好 $SECS 秒、每秒 $FPS 张）"
fi
echo "录了：$n 帧，声音 $(ls -la "$DIR"/*.wav 2>/dev/null | awk '{print $5}' | head -n 1) 字节，在 $DIR"
# 存帧的速率要和说好的一致：说好每秒 $FPS 张、录 $SECS 秒，就该有 $SECS × $FPS 张。存少了说明这台机器存不过来
want=$(awk -v s="$SECS" -v f="$FPS" 'BEGIN{printf "%d", s*f*0.9}')
[ "$n" -ge "$want" ] || echo "存帧跟不上：要 $SECS 秒 × 每秒 $FPS 张，只存到 $n 张"
sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -a "LAB_DEMO" | cut -c1-160 | tail -n 4
errs=$(grep -c 'SCRIPT ERROR' "$LOG"); others=$(grep -c '^ERROR' "$LOG"); shaders=$(grep -c 'SHADER ERROR' "$LOG")
echo "日志里的报错: SCRIPT ERROR=$errs   ERROR=$others   SHADER ERROR=$shaders"
sed "s/\x1b\[[0-9;]*m//g" "$LOG" | grep -A6 "SCRIPT ERROR\|^ERROR\|SHADER ERROR" | head -n 30 | cut -c1-260
bash "$HERE/stop_v100.sh" "$PROJECT"
[ "$errs" = 0 ] && [ "$others" = 0 ] && [ "$shaders" = 0 ] && [ "$n" -ge "$want" ]
