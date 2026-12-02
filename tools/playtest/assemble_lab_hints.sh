#!/bin/bash
# 把第二版按三样设备各录的"怎么用"三段（builds/ui_lab/rec2_touch、rec2_desktop、rec2_pad：各十几秒的帧和声音）
# 接成一条 builds/ui_lab/lab2_hints.mp4：触屏 → 电脑 → 掌机，字幕叠在最上头（底下有操作提示，不能挡）。
# 不先各段拼成 mp4 再接：那样接（帧率各是按实际的算的，差一点点）画面的时间戳会乱。这里直接拿帧和声音接，只编一遍
# 用法（在本机跑，要有 ffmpeg；字幕还要带 Pillow 的 python3）: tools/playtest/assemble_lab_hints.sh
set -u
cd "$(dirname "$0")/../.." || exit 1
OUT=builds/ui_lab/lab2_hints.mp4
W=builds/ui_lab/hints_work
mkdir -p "$W"
rm -f "$W"/cap_*.png "$W/caps.txt" "$W/list.txt"
# 每段的帧数、帧率、起点（秒）
> "$W/list.txt"
for d in touch desktop pad; do
	D="builds/ui_lab/rec2_$d"
	n=$(ls "$D"/lab2_${d}_*.jpg 2>/dev/null | wc -l | tr -d ' ')
	[ "$n" -gt 0 ] || { echo "少了 $D 的帧：先跑 tools/playtest/agent.sh <标签> lab 2 13 30 $d"; exit 1; }
	echo "$d $n $(cat "$D/fps.txt")" >> "$W/list.txt"
done
python3 - "$W" tools/playtest <<'PY' || { echo "字幕画不了：不加字幕"; rm -f "$W/caps.txt"; }
import os, sys
from PIL import Image, ImageDraw, ImageFont
work, tools = sys.argv[1], sys.argv[2]
top = int(os.environ.get("LAB_CAP_Y", "44"))            # 字幕框的上边：放在最上头（左上角的换版、标志之间的空当里），不挡底下的提示和卷上的东西
font = ImageFont.truetype("assets/fonts/ZCOOLKuaiLe-Regular.ttf", 30)
start = 0.0
rows = []
for line in open(os.path.join(work, "list.txt")):
    d, n, fps = line.split()
    caps = os.path.join(tools, "lab_captions_2_%s.txt" % d)
    if not os.path.exists(caps):
        continue
    for c in open(caps, encoding="utf-8"):
        parts = c.strip().split(" ", 2)
        if len(parts) < 3 or c.strip().startswith("#"):
            continue
        a, b, text = float(parts[0]) + start, float(parts[1]) + start, parts[2]
        im = Image.new("RGBA", (1152, 720), (0, 0, 0, 0))
        dr = ImageDraw.Draw(im)
        w = dr.textlength(text, font=font)
        x0, y0, x1, y1 = 1152 / 2 - w / 2 - 22, top, 1152 / 2 + w / 2 + 22, top + 48
        dr.rounded_rectangle([x0, y0, x1, y1], radius=14, fill=(4, 10, 18, 150), outline=(255, 255, 255, 60), width=2)
        dr.text((1152 / 2 - w / 2, y0 + 7), text, font=font, fill=(255, 250, 235, 255))
        im.save(os.path.join(work, "cap_%d.png" % len(rows)))
        rows.append("%s %s %d" % (a, b, len(rows)))
    start += int(n) / float(fps)
open(os.path.join(work, "caps.txt"), "w").write("\n".join(rows) + "\n")
print("字幕 %d 句，三段共 %.1f 秒" % (len(rows), start))
PY
# 输入：0–2 三段的帧，3–5 三段的声音，6 起每一句字幕一张（循环成和全片一样长）
INS=""
i=0
while read -r d n fps; do
	INS="$INS -framerate $fps -i builds/ui_lab/rec2_$d/lab2_${d}_%04d.jpg"
	i=$((i + 1))
done < "$W/list.txt"
for d in touch desktop pad; do INS="$INS -i builds/ui_lab/rec2_$d/lab2_$d.wav"; done
TOTAL=$(awk '{ s += $2 / $3 } END { printf "%.3f", s }' "$W/list.txt")
VF="[0:v][1:v][2:v]concat=n=3:v=1:a=0[base];[3:a][4:a][5:a]concat=n=3:v=0:a=1[a0];"
PREV="base"
k=6
if [ -s "$W/caps.txt" ]; then
	while read -r a b idx; do
		INS="$INS -loop 1 -framerate 30 -t $TOTAL -i $W/cap_$idx.png"
		VF="$VF[$PREV][$k:v]overlay=0:0:enable='between(t,$a,$b)'[v$k];"
		PREV="v$k"
		k=$((k + 1))
	done < "$W/caps.txt"
fi
VF="${VF%;}"
# shellcheck disable=SC2086
ffmpeg -loglevel error -y $INS -filter_complex "$VF" -map "[$PREV]" -map "[a0]" -shortest \
	-c:v libx264 -pix_fmt yuv420p -crf 16 -preset slow -c:a aac -b:a 192k "$OUT" || { echo "接不起来"; exit 1; }
echo "三段接成一条 → ${OUT}（$(du -h "$OUT" | cut -f1)，${TOTAL} 秒：触屏 → 电脑 → 掌机）"
