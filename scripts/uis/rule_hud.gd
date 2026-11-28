class_name RuleHud extends Control
## 游戏画面右上角的三个小东西，排在"灯火"（分数）下头、贴着右边的一行里。难度里打开了哪条规矩、这一关带了哪条规矩，哪个才露面
## （它们只读游戏里的状态，玩法不依赖它们）：
##   风向  一面小旗，飘向哪边风就往哪边吹；下头写着风的名字。名字照老说法记的是"从哪边来"：
##         北风从画面顶上往近处刮，西风从左边往右边刮。顺风跳得远、逆风跳得近。
##   夜巡  插在灯盏里的一支蜡烛。蜡从头上往下烧，烧完离你最远的那盏河灯就灭；每跳一下蜡长回一点。
##         蜡只剩三成的时候火苗变红、跳得急。
##   更鼓  关卡的规矩（不是难度里的）：一面架在鼓架上的更鼓，下头写着还剩几秒。只剩十秒的时候字变红、鼓每秒敲一下。
## 旗子、蜡烛、灯盏都是 tools/art/ 里的脚本画的白色剪影（wind_flag.py、candle.py），颜色在这里乘上去。
## 火苗太小，画不成剪影，是这里用代码画的（和难度选择页的小圆点一样）。
## 为什么在右边：左上角是连击的那一行（"x 几"和收到的小鱼），摆得下多少条鱼都不一定，挪不到一起；
## 左下角、右下角离棋盘近，大棋盘和镜头跟着主角左右挪的时侯会压到。右上角"灯火"下面这一块每一关都是水面。
## 旗子和更鼓是"图在上、字在下"的小方块，蜡烛高，排在最右边；从左到右：更鼓、旗子、蜡烛，一共 224 像素宽、下到 y 256。
## 这块地方的大小是量出来的（pad_adapter.gd 的 debug_hud_clearance，18 关、镜头挪到两头各量一遍）：镜头往左挪到头的时侯
## 棋盘最靠右，大棋盘远角架高的灰格在 x 887 就顶到 y 247（第 14 关）、x 945 以后要到 y 285 才有格子，所以方块要窄、要靠右、字不能太低。
## 量出来最挤的是第 14 关：三样都有、镜头挪到头的时侯离这一行的左边十来个像素；别的大都在 30 像素以上
## 改这一行的位置、大小以后把 tools/playtest/steps_hud_clear.txt 再跑一遍
## 蜡烛的图只露出下半截：烧掉的部分拿裁切藏起来，蜡的粗细不变；火苗跟在露出来的那一头上。

const FLAG := preload("res://assets/sprites/ui/rules/wind_flag.png")
const CANDLE := preload("res://assets/sprites/ui/rules/candle.png")
const HOLDER := preload("res://assets/sprites/ui/rules/candle_holder.png")
const DRUM := preload("res://assets/sprites/ui/rules/drum.png")

const EDGE := 28.0                     # 这一行离画面右边多远
const Y0 := 140.0                      # 这一行离画面顶上多远："灯火"的数字写到 y 125 左右，这一行从它下头开始
const FLAG_W := 84.0                   # 旗子那张图的框有多大。图是 311×316 的画布、旗子只占中间 141×155，
										##     所以框要开到 84 像素，旗子在画面上才有 35×41 像素（54 的时侯只有 25 像素高，太小）
const LABEL_W := 96.0                   # 风的名字的框多宽（比方块宽，字居中，两边多出来的是空的）
const CAPTION_SIZE := 26                # 方块下头那行字（风的名字、还剩几秒）的字号
const CAPTION_H := 30.0                 # 那行字的框有多高
const FLAG_BLOCK_W := 76.0             # 旗子这个小方块多宽（图在上、风的名字在下）
const FLAG_DY := -9.0                  # 旗子的框往上挪一点：图落在方块的 y 10 到 51
const FLAG_NAME_Y := 55.0              # 风的名字写在方块的哪儿
const GAP := 8.0                       # 方块和方块之间

const CANDLE_H := 66.0                 # 蜡烛没烧的时侯有多高
const CANDLE_W := 23.0                 # 蜡烛多粗（图里蜡烛宽 63、高 181，等比）
const HOLDER_W := 44.0                 # 灯盏多宽
const RIM_Y := 84.0                    # 灯盏的口离这一块的顶多远（蜡烛插在这儿，火苗、蜡烛都在它上面）
const SINK := 13.0                     # 蜡烛脚插进灯盏里多深（这一截被盏挡着，看不见）

# 两张图里图形各占哪一块（和 candle.py 里量出来的一致）
const CANDLE_TEX := 256.0
const CANDLE_BOX := Rect2(96.0, 40.0, 63.0, 181.0)
const HOLDER_SCALE := HOLDER_W / 95.0          # 灯盏的图 311×316，盏占 x 108..203、y 122..192

# 更鼓的图 311×316，鼓占 x 108..203（95 宽）。游戏里鼓宽 46 屏幕像素，所以整张图要开到 311×(46/95) 那么大
const DRUM_W := 46.0
const DRUM_SCALE := DRUM_W / 95.0
const DRUM_BLOCK_W := 88.0             # 更鼓这个小方块多宽（鼓在上、还剩几秒在下；简单档能到"125 秒"，要放得下）
const DRUM_BODY_Y := 12.0              # 鼓身的上边落在方块的哪儿（鼓在图里从 y 112 起）。鼓身连鼓架 45 像素高，到 y 57
const DRUM_LABEL_W := DRUM_BLOCK_W     # "60 秒"的位置：和方块一样宽，字居中
const DRUM_LABEL_Y := 60.0             # 字写在 y 60 到 90：x 887 附近的格子顶到 y 247，这一行的上端在 140，底下要留出余量
const DRUM_URGENT := 10                 # 只剩几秒以内算急

const WIND_NAMES := {
	Vector2i(0, 1): "北风",       # 从画面顶上往近处刮（风往哪边吹：格子坐标的 y 朝镜头这边）
	Vector2i(0, -1): "南风",
	Vector2i(-1, 0): "东风",      # 从画面右边往左边刮（往左边跳得远）
	Vector2i(1, 0): "西风",
}

const INK := Color(0.94, 0.96, 0.92)            # 旗子：和卡片上的正文一个颜色
const WAX := Color(0.98, 0.93, 0.80)            # 蜡：暖白
const MINT := Color(0.56, 0.86, 0.77)           # 灯盏：和卡片的边框一个颜色
const ALARM := Color(1.0, 0.42, 0.22)           # 更鼓只剩十秒的字：和蜡烛快烧完的火苗一个颜色

var main: Node
var _wind: Control
var _flag: TextureRect
var _label: Label
var _night: Control
var _clip: Control                             # 裁蜡烛的框：只露出框里那部分
var _candle: TextureRect
var _flame: Flame
var _frac := 1.0                               # 蜡还剩几成
var _holder: TextureRect
var _night_x := 0.0                            # 蜡烛和灯盏的正中在 x 多少
var _wind_dir := Vector2i.ZERO
var _drum: Control
var _drum_icon: TextureRect
var _drum_label: Label
var _drum_on := false                   # 这一关带没带更鼓（载入关卡的时侯 main 告诉它）
var _drum_frac := 1.0                   # 时间还剩几成
var _drum_secs := 0.0                   # 还剩几秒（显示用）
var _drum_beat := 0                     # 这一秒敲过了没有（只剩十秒的时侯每秒敲一下）

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: _layout()       # 窗口拉宽、拉窄了，还是贴着右边

## 按这一档搭出来：有风向才有旗子，有夜巡才有蜡烛
func setup(ruleset: Ruleset) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_wind = null
	_night = null
	_flame = null
	_clip = null
	_candle = null
	_holder = null
	_drum = null
	_drum_icon = null
	_drum_label = null
	if ruleset == null: return
	if ruleset.wind: _build_wind()
	if ruleset.night_watch: _build_night()
	# 更鼓：这一关带了才露面（换了难度重搭一遍的时侯它还在）
	if _drum_on: _build_drum()
	_layout()

## 旗子的小方块：图在上、风的名字在下（摆在哪儿由 _layout 定）
func _build_wind() -> void:
	_wind = Control.new()
	_wind.name = "Wind"
	_wind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wind)
	_flag = TextureRect.new()
	_flag.name = "Flag"
	_flag.texture = FLAG
	_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flag.size = Vector2(FLAG_W, FLAG_W)
	_flag.position = Vector2((FLAG_BLOCK_W - FLAG_W) / 2.0, FLAG_DY)
	_flag.pivot_offset = _flag.size / 2.0
	_flag.self_modulate = INK
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wind.add_child(_flag)
	_label = Tutorial.make_label(CAPTION_SIZE, INK)
	_label.name = "WindName"
	_label.position = Vector2((FLAG_BLOCK_W - LABEL_W) / 2.0, FLAG_NAME_Y)
	_label.size = Vector2(LABEL_W, CAPTION_H)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.label_settings.outline_size = 8
	_label.label_settings.outline_color = Color(0.0, 0.03, 0.03, 0.8)
	_wind.add_child(_label)

## 蜡烛和灯盏（摆在哪儿由 _layout 定）
func _build_night() -> void:
	_night_x = 0.0
	_night = Control.new()
	_night.name = "Night"
	_night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_night)
	# 裁蜡烛的框：底边钉在蜡烛脚底下，高度跟着蜡走。它在灯盏的前面加进来，所以画在灯盏后面：插进盏里的那一截被盏挡着
	_clip = Control.new()
	_clip.name = "CandleClip"
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.clip_contents = true
	_clip.size = Vector2(CANDLE_W + 16.0, CANDLE_H + SINK + 2.0)
	_night.add_child(_clip)
	_candle = TextureRect.new()
	_candle.name = "Candle"
	_candle.texture = CANDLE
	_candle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_candle.stretch_mode = TextureRect.STRETCH_SCALE
	_candle.self_modulate = WAX
	_candle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_candle)
	# 灯盏：整张图等比缩到 44 像素宽的盏，再按图里盏的位置把盏的口摆在 RIM_Y 那条线上
	_holder = TextureRect.new()
	_holder.name = "Holder"
	_holder.texture = HOLDER
	_holder.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_holder.stretch_mode = TextureRect.STRETCH_SCALE
	_holder.self_modulate = MINT
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.size = Vector2(311.0, 316.0) * HOLDER_SCALE
	_holder.position = Vector2(0.0, Y0 + RIM_Y - 122.0 * HOLDER_SCALE)      # 横向的位置由 _layout 定
	_night.add_child(_holder)
	_flame = Flame.new()
	_flame.name = "Flame"
	_flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_night.add_child(_flame)

## 这一关带没带更鼓（关卡的规矩，见 scripts/twists/twist_drum.gd）。带了就摆在旗子、蜡烛的左边；不带就收起来
func show_drum(on: bool) -> void:
	_drum_on = on
	if on and _drum == null:
		_build_drum()
		_layout()
	elif not on and _drum != null:
		remove_child(_drum)
		_drum.queue_free()
		_drum = null
		_drum_icon = null
		_drum_label = null
		_layout()

## 更鼓的小方块：鼓在上、还剩几秒在下（摆在哪儿由 _layout 定）
func _build_drum() -> void:
	_drum = Control.new()
	_drum.name = "Drum"
	_drum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drum)
	_drum_icon = TextureRect.new()
	_drum_icon.name = "DrumIcon"
	_drum_icon.texture = DRUM
	_drum_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drum_icon.stretch_mode = TextureRect.STRETCH_SCALE
	# 整张图等比缩到鼓宽 46 像素，再按图里鼓的位置把鼓身摆在方块的正中、上边离方块顶 DRUM_BODY_Y
	var size := Vector2(311.0, 316.0) * DRUM_SCALE
	_drum_icon.size = size
	_drum_icon.position = Vector2((DRUM_BLOCK_W - DRUM_W) / 2.0 - 108.0 * DRUM_SCALE, DRUM_BODY_Y - 112.0 * DRUM_SCALE)
	_drum_icon.pivot_offset = size / 2.0
	_drum_icon.self_modulate = INK
	_drum_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drum.add_child(_drum_icon)
	_drum_label = Tutorial.make_label(CAPTION_SIZE, INK)
	_drum_label.name = "DrumTime"
	_drum_label.position = Vector2((DRUM_BLOCK_W - DRUM_LABEL_W) / 2.0, DRUM_LABEL_Y)
	_drum_label.size = Vector2(DRUM_LABEL_W, CAPTION_H)
	_drum_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drum_label.label_settings.outline_size = 8
	_drum_label.label_settings.outline_color = Color(0.0, 0.03, 0.03, 0.8)
	_drum.add_child(_drum_label)
	set_drum(_drum_frac, _drum_secs)

## 把露面的几样从左到右排：更鼓、旗子、蜡烛。右端离画面右边 EDGE，上端在 Y0。
## 难度里的两样（旗子、蜡烛）不管这一关有没有更鼓都排在老地方，换了关不用重新找
func _layout() -> void:
	var has_drum := _drum != null
	var has_wind := _wind != null
	var has_night := _night != null
	var x := _row_left_for(has_drum, has_wind, has_night)
	if has_drum:
		_drum.position = Vector2(x, Y0)
		x += DRUM_BLOCK_W + (GAP if has_wind or has_night else 0.0)
	if has_wind:
		_wind.position = Vector2(x, Y0)
		x += FLAG_BLOCK_W + (GAP if has_night else 0.0)
	if has_night:
		_night_x = x + HOLDER_W / 2.0
		_holder.position.x = _night_x - HOLDER_W / 2.0 - 108.0 * HOLDER_SCALE
	set_night(_frac)

## 这几样都露面的时侯，这一行从 x 多少开始（右端是 size.x - EDGE）
func _row_left_for(drum: bool, wind: bool, night: bool) -> float:
	var x := size.x - EDGE
	if night: x -= HOLDER_W
	if wind:
		if night: x -= GAP
		x -= FLAG_BLOCK_W
	if drum:
		if night or wind: x -= GAP
		x -= DRUM_BLOCK_W
	return x

## 这一行在画面上占了哪一块（从蜡烛的火苗到灯盏的底；排查、测试里拿它和连击的那一行、提示条、棋盘比，看压没压着）。
## 三个参数说哪几样露面，不给就是现在露面的这几样。什么都没露面是空矩形
func row_rect(drum: bool = _drum != null, wind: bool = _wind != null, night: bool = _night != null) -> Rect2:
	var right := size.x - EDGE
	var left := _row_left_for(drum, wind, night)
	if left >= right: return Rect2()
	return Rect2(left, Y0 + 6.0, right - left, 110.0)

## 更鼓还剩几成（0 到 1）、还剩几秒。只剩十秒：字变红，鼓每秒敲一下（缩一下再弹回来）
func set_drum(frac: float, seconds: float) -> void:
	_drum_frac = clampf(frac, 0.0, 1.0)
	_drum_secs = maxf(seconds, 0.0)
	if _drum_label == null: return
	var left := int(ceil(_drum_secs - 0.0001))
	_drum_label.text = "%d 秒" % left
	var urgent := _drum_secs <= DRUM_URGENT
	_drum_label.label_settings.font_color = ALARM if urgent else INK
	if urgent and left != _drum_beat and _drum_icon != null:
		_drum_beat = left
		_drum_icon.scale = Vector2(1.18, 1.18)
		var tw := _drum_icon.create_tween()
		tw.tween_property(_drum_icon, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 这一关的风往哪边吹。没有风（dir 是零）旗子收起来
func show_wind(dir: Vector2i) -> void:
	_wind_dir = dir
	if _wind == null: return
	_wind.visible = dir != Vector2i.ZERO
	if dir == Vector2i.ZERO: return
	_flag.flip_h = false
	_flag.rotation_degrees = 0.0
	if dir.x < 0:
		_flag.flip_h = true               # 东风：旗子往左飘
	elif dir.y > 0:
		_flag.rotation_degrees = 90.0     # 北风：往近处飘，旗子转成朝下
	elif dir.y < 0:
		_flag.rotation_degrees = -90.0    # 南风：往远处飘
	_label.text = WIND_NAMES.get(dir, "风")

## 蜡还剩几成（0 到 1）：露出从脚往上这么长的一截，火苗跟在头上
func set_night(frac: float) -> void:
	_frac = clampf(frac, 0.0, 1.0)
	if _night == null: return
	var shown: float = maxf(_frac * CANDLE_H, 1.5)
	var foot: float = Y0 + RIM_Y + SINK            # 蜡烛脚（在灯盏里）
	_clip.size = Vector2(_clip.size.x, shown + SINK + 2.0)
	_clip.position = Vector2(_night_x - _clip.size.x / 2.0, foot + 2.0 - _clip.size.y)
	var s: float = CANDLE_H / CANDLE_BOX.size.y
	_candle.size = Vector2(CANDLE_TEX, CANDLE_TEX) * s
	_candle.position = Vector2(_clip.size.x / 2.0 - CANDLE_BOX.get_center().x * s, _clip.size.y - 2.0 - SINK - CANDLE_BOX.end.y * s)
	_flame.position = Vector2(_night_x - Flame.W / 2.0, foot - shown - Flame.H + 5.0)
	_flame.low = _frac < 0.3

func has_wind() -> bool:
	return _wind != null and _wind.visible

func has_night() -> bool:
	return _night != null and _night.visible

func has_drum() -> bool:
	return _drum != null

## 更鼓还剩几秒（没有鼓是 -1）
func drum_left() -> float:
	return _drum_secs if _drum != null else -1.0

## 旗子旁边写的风的名字（旗子没露面是空字符串）
func wind_name() -> String:
	return _label.text if _wind != null and _wind.visible else ""

## 排查用：现在显示着什么（测试里核对风向和蜡烛的位置用）
func debug_state() -> String:
	var wind_txt := "没有旗子"
	if _wind != null:
		wind_txt = "旗子收着" if not _wind.visible else "%s，旗子转了 %.0f 度%s" % [_label.text, _flag.rotation_degrees, "、左右翻过来" if _flag.flip_h else ""]
	var night_txt := "没有蜡烛"
	if _night != null:
		night_txt = "蜡还剩 %.0f%%，裁切框高 %.0f 像素，火苗在 (%.0f, %.0f)" % [_frac * 100.0, _clip.size.y, _flame.position.x, _flame.position.y]
	var drum_txt := "没有鼓"
	if _drum != null:
		drum_txt = "还剩 %.1f 秒（%s）" % [_drum_secs, _drum_label.text]
	var row: Rect2 = row_rect()
	return "风向 %s | %s | 夜巡：%s | 更鼓：%s | 这一行 x %.0f 到 %.0f、y %.0f 到 %.0f" % [str(_wind_dir), wind_txt, night_txt, drum_txt,
		row.position.x, row.end.x, row.position.y, row.end.y]

## 火苗：下头圆、上头尖的一小簇，自己会跳。蜡快烧完的时侯变红、跳得急
class Flame extends Control:
	const W := 22.0
	const H := 30.0
	var low := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta * (9.0 if low else 5.0)
		queue_redraw()

	func _draw() -> void:
		# 跳动：高矮和左右都有一点来回，几个快慢不一样的摆动叠在一起，看着才不像钟摆
		var sway: float = sin(_t * 0.7) * 1.6 + sin(_t * 1.9) * 0.7
		var h: float = H * (0.80 + 0.14 * sin(_t * 1.3) + 0.05 * sin(_t * 3.1))
		var cx: float = W / 2.0
		var base: float = H - 2.0
		var core := Color(1.0, 0.62, 0.36, 1.0) if low else Color(1.0, 0.86, 0.52, 1.0)
		var halo := Color(1.0, 0.42, 0.22, 0.20) if low else Color(1.0, 0.72, 0.30, 0.16)
		draw_circle(Vector2(cx, base - 7.0), 13.0 + 1.5 * sin(_t * 2.3), halo)      # 一团暖光
		var body := PackedVector2Array([
			Vector2(cx - 6.5, base), Vector2(cx - 7.0 + sway * 0.3, base - 10.0), Vector2(cx - 3.0 + sway, base - h * 0.72),
			Vector2(cx + sway * 1.4, base - h), Vector2(cx + 3.5 + sway, base - h * 0.70), Vector2(cx + 7.2 + sway * 0.3, base - 10.0),
			Vector2(cx + 6.5, base),
		])
		draw_colored_polygon(body, core)
		# 心里更亮的一小簇
		var inner := PackedVector2Array([
			Vector2(cx - 3.0, base), Vector2(cx - 2.6 + sway * 0.5, base - 5.0), Vector2(cx + sway * 0.6, base - h * 0.45),
			Vector2(cx + 2.8 + sway * 0.5, base - 5.0), Vector2(cx + 3.0, base),
		])
		draw_colored_polygon(inner, Color(1.0, 0.98, 0.90, 0.9))
