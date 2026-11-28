#!/bin/bash
# 把 recordpuzzle 取回来的两组帧拼成一段"不动脑卡住 → 动脑过关"的视频，左下角加字幕。
# 帧在 builds/variety/puzzle_frames/：puzzle_dumb_*.jpg（不动脑的机器人打的）、puzzle_smart_*.jpg（照解法走的打的），每秒 FPS 张。
# 字幕的句子和时间点（秒，各段从头数）写在下面 CAPTIONS 里，一句一行：段名 起 止 句子。
# 要本机有 ffmpeg；字幕另外要用带 Pillow 的 python3（没有就不加字幕）。
# 用法（在本机跑）: tools/playtest/assemble_puzzle.sh [帧目录] [每秒几张=20] [输出=builds/variety/不动脑和动脑.mp4]
set -u
cd "$(dirname "$0")/../.." || exit 1
D="${1:-builds/variety/puzzle_frames}"; FPS="${2:-20}"; OUT="${3:-builds/variety/不动脑和动脑.mp4}"
ls "$D"/puzzle_dumb_*.jpg >/dev/null 2>&1 || { echo "没有帧：先跑 tools/playtest/agent.sh a7 recordpuzzle"; exit 1; }
mkdir -p "$(dirname "$OUT")"
TMP="$(mktemp -d /tmp/sw_puzzle_clip.XXXXXX)"
CAPTIONS='
puzzle_dumb 0.5 8 不动脑：哪个灯近就跳哪个
puzzle_dumb 8 20 灯收完了，亭子进不去
puzzle_dumb 20 28 木桩落不了脚，更鼓响了
puzzle_smart 0.5 15 动脑：先收岸边下面那盏
puzzle_smart 15 21 连击 6，够得着亭子了：跳进去
puzzle_smart 21 24 水车卷走四盏木桩灯，过关
'
# 每段用到第几秒为止（后面的帧不要：动脑那段过关以后已经换到下一关了）
DUMB_END="${DUMB_END:-28}"; SMART_END="${SMART_END:-24}"
for part in puzzle_dumb puzzle_smart; do
	ls "$D"/${part}_*.jpg >/dev/null 2>&1 || { echo "缺 ${part}_*.jpg"; exit 1; }
	n=$(ls "$D"/${part}_*.jpg | wc -l | tr -d ' ')
	first=$(ls "$D"/${part}_*.jpg | head -n1 | sed -E 's/.*_([0-9]+)\.jpg/\1/'); first=$((10#$first))
	inputs=(); filt=""; last="[0:v]"; k=1; said=0
	while read -r p a b text; do
		[ "$p" = "$part" ] || continue
		python3 - "$TMP/cap_$k.png" "$text" <<'PY' || { echo "字幕做不了（要带 Pillow 的 python3）：${part} 这一段不加字幕"; filt=""; break; }
import sys
from PIL import Image, ImageDraw, ImageFont
out, text = sys.argv[1], sys.argv[2]
font = ImageFont.truetype("assets/fonts/ZCOOLKuaiLe-Regular.ttf", 26)
w = int(font.getlength(text)) + 36
img = Image.new("RGBA", (w, 48), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle([0, 0, w - 1, 47], radius=10, fill=(12, 12, 16, 205))
d.text((18, 8), text, font=font, fill=(255, 214, 120, 255))
img.save(out)
PY
		inputs+=(-i "$TMP/cap_$k.png")
		filt+="${last}[${k}:v]overlay=24:636:enable='between(t,${a},${b})'[v${k}];"
		last="[v${k}]"; k=$((k + 1)); said=$((said + 1))
	done <<< "$CAPTIONS"
	filt+="${last}null[vout]"
	[ "$said" -gt 0 ] && [ -n "$filt" ] || filt="[0:v]null[vout]"
	ffmpeg -loglevel error -y -framerate "$FPS" -start_number "$first" -i "$D/${part}_%04d.jpg" "${inputs[@]}" -filter_complex "$filt" -map "[vout]" \
		-t "$([ "$part" = puzzle_dumb ] && echo "$DUMB_END" || echo "$SMART_END")" \
		-c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$TMP/$part.mp4" || { echo "拼 ${part} 失败"; exit 1; }
	echo "${part}：$n 帧（从第 $first 张起），字幕 $said 句"
done
printf "file '%s'\n" "$TMP/puzzle_dumb.mp4" "$TMP/puzzle_smart.mp4" > "$TMP/list.txt"
ffmpeg -loglevel error -y -f concat -safe 0 -i "$TMP/list.txt" -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p "$OUT" || { echo "拼接失败"; exit 1; }
SMALL="${OUT%.mp4}"
SMALL="${SMALL}"_小.mp4          # 变量名后面紧跟着中文的地方都写成 ${变量}：自带的老 bash 会把紧跟的中文字当成变量名的一部分
ffmpeg -loglevel error -y -i "$OUT" -vf "fps=10,scale=640:-1:flags=lanczos" -c:v libx264 -crf 24 -pix_fmt yuv420p "$SMALL" || echo "小的一份没拼成"
echo "拼好了：${OUT}（$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" | cut -c1-5) 秒，$(du -h "$OUT" | cut -f1)）；小的一份 ${SMALL}（$(du -h "$SMALL" 2>/dev/null | cut -f1)）"
rm -rf "$TMP"
