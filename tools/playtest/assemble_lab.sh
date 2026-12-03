#!/bin/bash
# 把录回来的界面试验稿的帧和声音拼成视频。帧和声音在 builds/ui_lab/rec<第几版><后缀>/ 里（lab<第几版><后缀>_0000.jpg、.wav），
# 拼出来是 builds/ui_lab/lab<第几版><后缀>.mp4。后缀是按设备录的那几段用的（_touch、_desktop、_pad），平时不写。
# 帧率按实际录到的算（fps.txt：存了几张 ÷ 真实过了几秒，录的时侯记下的）——服务器上存图跟不上说的张数的时侯，
# 照说好的张数拼片子会放得偏快，和录下来的声音对不上
# 字幕在 tools/playtest/lab_captions_<第几版><后缀>.txt（起 止 文字；没有就不加）：本机的 ffmpeg 不能直接写汉字，
# 先用 Pillow 把每一句画成一张和画面一样大的透明图，再按时段叠上去
# 用法（在本机跑，要有 ffmpeg；字幕还要带 Pillow 的 python3）: tools/playtest/assemble_lab.sh <第几版> [每秒几张，默认按实际的] [后缀]
set -u
cd "$(dirname "$0")/../.." || exit 1
V="$1"; SUF="${3:-}"; D="builds/ui_lab/rec$V$SUF"; NAME="lab$V$SUF"
EXT="png"
ls "$D"/${NAME}_0000.jpg >/dev/null 2>&1 && EXT="jpg"
n=$(ls "$D"/${NAME}_*."$EXT" 2>/dev/null | wc -l | tr -d ' ')
[ "$n" -gt 0 ] || { echo "没有帧：先跑 tools/playtest/agent.sh <标签> lab $V [秒数] [每秒几张]${SUF#+}" ; exit 1; }
FPS="${2:-$(cat "$D/fps.txt" 2>/dev/null || awk -v n="$n" -v s="$(cat "$D/secs.txt" 2>/dev/null || echo 24)" 'BEGIN{printf "%.3f", n / s}')}"
CAPS="tools/playtest/lab_captions_$V$SUF.txt"
VF=""; PREV="0:v"; INS=""; AIDX=1
if [ -f "$CAPS" ] && python3 -c "import PIL" 2>/dev/null; then
	rm -f "$D"/cap_*.png "$D/caps.txt"
	python3 - "$CAPS" "$D" assets/fonts/ZCOOLKuaiLe-Regular.ttf <<'PY' || echo "字幕画不了：这一段不加字幕"
import os, sys
from PIL import Image, ImageDraw, ImageFont
caps, out, font_path = sys.argv[1], sys.argv[2], sys.argv[3]
font = ImageFont.truetype(font_path, 30)
rows = []
for line in open(caps, encoding="utf-8"):
    parts = line.strip().split(" ", 2)
    if len(parts) < 3 or line.strip().startswith("#"):
        continue
    a, b, text = float(parts[0]), float(parts[1]), parts[2]
    im = Image.new("RGBA", (1152, 720), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = d.textlength(text, font=font)
    top = int(os.environ.get("LAB_CAP_Y", "612"))          # 字幕框的上边：平时在底下；画面底下有操作提示的那几段挪到中间（LAB_CAP_Y=596）
    x0, y0, x1, y1 = 1152 / 2 - w / 2 - 22, top, 1152 / 2 + w / 2 + 22, top + 48
    d.rounded_rectangle([x0, y0, x1, y1], radius=14, fill=(4, 10, 18, 150), outline=(255, 255, 255, 60), width=2)
    d.text((1152 / 2 - w / 2, y0 + 9), text, font=font, fill=(255, 250, 235, 255))
    im.save(os.path.join(out, "cap_%d.png" % len(rows)))
    rows.append("%s %s %d" % (a, b, len(rows)))
open(os.path.join(out, "caps.txt"), "w").write("\n".join(rows) + "\n")
print("字幕 %d 句" % len(rows))
PY
	if [ -s "$D/caps.txt" ]; then
		k=0
		while read -r a b idx; do
			k=$((k + 1))
			INS="$INS -loop 1 -framerate $FPS -t $(awk -v n="$n" -v f="$FPS" 'BEGIN{printf "%.3f", n / f}') -i $D/cap_$idx.png"
			VF="$VF[$PREV][$k:v]overlay=0:0:enable='between(t,$a,$b)'[v$k];"
			PREV="v$k"
		done < "$D/caps.txt"
		VF="${VF%;}"
		AIDX=$((k + 1))
	fi
fi
if [ -n "$VF" ]; then FM="-filter_complex $VF -map [$PREV]"; else FM="-map 0:v"; fi
if [ -f "$D/$NAME.wav" ]; then
	# shellcheck disable=SC2086
	ffmpeg -loglevel error -y -framerate "$FPS" -i "$D/${NAME}_%04d.$EXT" $INS -i "$D/$NAME.wav" $FM -map $AIDX:a -shortest \
		-c:v libx264 -pix_fmt yuv420p -crf 16 -preset slow -c:a aac -b:a 192k "builds/ui_lab/$NAME.mp4" || { echo "拼视频失败"; exit 1; }
	how="带着录下来的声音"
else
	# shellcheck disable=SC2086
	ffmpeg -loglevel error -y -framerate "$FPS" -i "$D/${NAME}_%04d.$EXT" $INS $FM -shortest \
		-c:v libx264 -pix_fmt yuv420p -crf 16 -preset slow "builds/ui_lab/$NAME.mp4" || { echo "拼视频失败"; exit 1; }
	how="没有声音（没录到）"
fi
echo "${n} 帧、每秒 ${FPS} 张 → builds/ui_lab/$NAME.mp4（$(du -h builds/ui_lab/$NAME.mp4 | cut -f1)，${how}）"
