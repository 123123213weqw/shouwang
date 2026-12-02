class_name RuleHud extends HBoxContainer
## 游戏画面右上角的一行小东西。难度里打开了哪条规矩、这一关带了哪条规矩，哪个才露面
## （它们只读游戏里的状态，玩法不依赖它们）：
##   更鼓  关卡的规矩（不是难度里的）：一面架在鼓架上的更鼓，下头写着还剩几秒。只剩十秒的时候字变红、鼓每秒敲一下。
##   风向  一面小旗，飘向哪边风就往哪边吹；下头写着风的名字。名字照老说法记的是"从哪边来"：
##         北风从画面顶上往近处刮，西风从左边往右边刮。顺风跳得远、逆风跳得近。
##   夜巡  插在灯盏里的一支蜡烛。蜡从头上往下烧，烧完离你最远的那盏河灯就灭；每跳一下蜡长回一点。
##         蜡只剩三成的时候火苗变红、跳得急。
## 旗子、蜡烛、灯盏都是 tools/art/ 里的脚本画的白色剪影（wind_flag.py、candle.py、watch_drum.py），颜色在这里乘上去。
## 火苗太小，画不成剪影，是这里用代码画的（和难度选择页的小圆点一样）。
##
## 怎么摆，分两层，各管各的：
##   这一排在画面上的哪儿（贴右上角、离边多远、在"灯火"下头多少）——不在这儿写，在 scenes/hud.tscn 的 TopBar 里；
##   块和块之间——这一行是个 HBoxContainer，从左到右是更鼓、旗子、蜡烛，谁露面谁占位，间隔是容器的 separation；
##   块里面——每一块是个普通 Control，宽高是自己的 custom_minimum_size，里面的图和字按"离这块的顶、左多远"摆，
##             和这一排排在画面哪儿无关。所以这个文件里没有一个画面坐标。
## 为什么在右上角：左上角是连击的那一行（"x 几"和收到的小鱼），摆得下多少条鱼都不一定，挪不到一起；
## 左下角、右下角离棋盘近，大棋盘和镜头跟着主角左右挪的时侯会压到。右上角"灯火"下面这一块每一关都是水面。
## 这块地方留多大是量出来的（pad_adapter.gd 的 debug_hud_clearance，18 关、镜头挪到两头各量一遍）：镜头往左挪到头的时侯
## 棋盘最靠右，大棋盘远角架高的灰格在 x 887 就顶到 y 247、x 945 以后要到 y 285 才有格子，所以方块要窄、要靠右、字不能太低。
## 改过块的大小或者 TopBar 的边距以后把 tools/playtest/steps_hud.txt 和 steps_hud_clear.txt 再跑一遍。
## 蜡烛的图只露出下半截：烧掉的部分拿裁切藏起来，蜡的粗细不变；火苗跟在露出来的那一头上。

const FLAG := preload("res://assets/sprites/ui/rules/wind_flag.png")
const CANDLE := preload("res://assets/sprites/ui/rules/candle.png")
const HOLDER := preload("res://assets/sprites/ui/rules/candle_holder.png")
const DRUM := preload("res://assets/sprites/ui/rules/drum.png")

const CAPTION_SIZE := 26                # 方块下头那行字（风的名字、还剩几秒）的字号
const CAPTION_H := 30.0                 # 那行字的框有多高
const CAPTION_TOP := 60.0               # 那行字离方块的顶多远：x 887 附近的格子顶到 y 247，字不能太低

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
var _drum: DrumBlock
var _wind: FlagBlock
var _night: CandleBlock
var _drum_on := false                   # 这一关带没带更鼓（载入关卡的时侯 main 告诉它）
var _drum_frac := 1.0                   # 时间还剩几成
var _drum_secs := 0.0                   # 还剩几秒（显示用）
var _wind_dir := Vector2i.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## 按这一档搭出来：有风向才有旗子，有夜巡才有蜡烛，这一关带了更鼓才有鼓。换了难度就整个重搭
func setup(ruleset: Ruleset) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_drum = null
	_wind = null
	_night = null
	if ruleset == null: return
	if _drum_on: _add_drum()
	if ruleset.wind:
		_wind = FlagBlock.new()
		_wind.name = "Wind"
		add_child(_wind)
		_wind.show_wind(_wind_dir)
	if ruleset.night_watch:
		_night = CandleBlock.new()
		_night.name = "Night"
		add_child(_night)
		_night.set_frac(1.0)

## 这一关带没带更鼓（关卡的规矩，见 scripts/twists/twist_drum.gd）。带了就排在最左边；不带就收起来
func show_drum(on: bool) -> void:
	_drum_on = on
	if on and _drum == null:
		_add_drum()
	elif not on and _drum != null:
		remove_child(_drum)
		_drum.queue_free()
		_drum = null

func _add_drum() -> void:
	_drum = DrumBlock.new()
	_drum.name = "Drum"
	add_child(_drum)
	move_child(_drum, 0)                         # 从左到右：更鼓、旗子、蜡烛
	_drum.set_time(_drum_secs)

## 更鼓还剩几成（0 到 1）、还剩几秒。只剩十秒：字变红，鼓每秒敲一下（缩一下再弹回来）
func set_drum(frac: float, seconds: float) -> void:
	_drum_frac = clampf(frac, 0.0, 1.0)
	_drum_secs = maxf(seconds, 0.0)
	if _drum != null: _drum.set_time(_drum_secs)

## 这一关的风往哪边吹。没有风（dir 是零）旗子收起来
func show_wind(dir: Vector2i) -> void:
	_wind_dir = dir
	if _wind != null: _wind.show_wind(dir)

## 蜡还剩几成（0 到 1）：露出从脚往上这么长的一截，火苗跟在头上
func set_night(frac: float) -> void:
	if _night != null: _night.set_frac(frac)

func has_wind() -> bool:
	return _wind != null and _wind.visible

func has_night() -> bool:
	return _night != null

func has_drum() -> bool:
	return _drum != null

## 更鼓还剩几秒（没有鼓是 -1）
func drum_left() -> float:
	return _drum_secs if _drum != null else -1.0

## 旗子旁边写的风的名字（旗子没露面是空字符串）
func wind_name() -> String:
	return _wind.wind_name() if has_wind() else ""

## 这一行在画面上占了哪一块，坐标相对这一行自己（排查、测试里拿它和连击的那一行、提示条、棋盘比，看压没压着）。
## 三个参数说按哪几样算（量具要量"三样都有"的时侯留多大，哪怕现在只露着一样）；不给就是现在露面的这几样。什么都没有是空矩形
func row_rect(drum: bool = _drum != null, wind: bool = _wind != null, night: bool = _night != null) -> Rect2:
	var left := size.x
	var right := 0.0
	var top := INF
	var bottom := -INF
	var x := 0.0
	var gap := get_theme_constant("separation")
	for block in [[drum, DrumBlock.W, DrumBlock.TOP, DrumBlock.BOTTOM], [wind, FlagBlock.W, FlagBlock.TOP, FlagBlock.BOTTOM],
			[night, CandleBlock.W, CandleBlock.TOP, CandleBlock.BOTTOM]]:
		if not block[0]:
			continue
		var w: float = block[1]
		left = minf(left, x)
		right = maxf(right, x + w)
		top = minf(top, block[2])
		bottom = maxf(bottom, block[3])
		x += w + gap
	if left >= right or top >= bottom: return Rect2()
	return Rect2(left, top, right - left, bottom - top)

## 排查用：现在显示着什么（测试里核对风向和蜡烛的位置用）
func debug_state() -> String:
	var wind_txt := "没有旗子"
	if _wind != null:
		wind_txt = "旗子收着" if not _wind.visible else "%s，旗子转了 %.0f 度%s" % [_wind.wind_name(), _wind.flag_rotation(), "、左右翻过来" if _wind.flag_flipped() else ""]
	var night_txt := "没有蜡烛"
	if _night != null:
		night_txt = "蜡还剩 %.0f%%，裁切框高 %.0f 像素，火苗在 (%.0f, %.0f)" % [_night.frac() * 100.0, _night.clip_height(), _night.flame_pos().x, _night.flame_pos().y]
	var drum_txt := "没有鼓"
	if _drum != null:
		drum_txt = "还剩 %.1f 秒（%s）" % [_drum_secs, _drum.time_text()]
	var row: Rect2 = row_rect()
	return "风向 %s | %s | 夜巡：%s | 更鼓：%s | 这一行 x %.0f 到 %.0f、y %.0f 到 %.0f" % [str(_wind_dir), wind_txt, night_txt, drum_txt,
		row.position.x, row.end.x, row.position.y, row.end.y]

## 方块下头那行字（风的名字、还剩几秒），每一块一份：横着撑满方块、字居中、描一圈边
static func _make_caption(block_w: float) -> Label:
	var l := Tutorial.make_label(CAPTION_SIZE, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(0.0, CAPTION_TOP)
	l.size = Vector2(block_w, CAPTION_H)
	l.label_settings.outline_size = 8
	l.label_settings.outline_color = Color(0.0, 0.03, 0.03, 0.8)
	return l

## ============ 旗子的小方块：图在上、风的名字在下 ============
class FlagBlock extends Control:
	const W := 76.0                    # 这一块多宽
	const FLAG_W := 84.0               # 旗子那张图的框有多大。图是 311×316 的画布、旗子只占中间 141×155，
										##     所以框要开到 84 像素，旗子在画面上才有 35×41 像素（54 的时侯只有 25 像素高，太小）
	const FLAG_X := (W - FLAG_W) / 2.0 # 图比方块宽，两边对称地探出去（探出去的地方是留白，看不见）
	const FLAG_Y := -9.0               # 图的框往上提一点：旗面落在 y 10 到 51
	const TOP := FLAG_Y + (316.0 - 155.0) / 2.0 * FLAG_W / 311.0 - 6.0      # 旗面的上边（图里旗面上方是留白），再留一点
	const BOTTOM := CAPTION_TOP + CAPTION_H

	var _flag: TextureRect
	var _label: Label

	func _init() -> void:
		name = "Wind"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(W, BOTTOM)
		_flag = TextureRect.new()
		_flag.name = "Flag"
		_flag.texture = FLAG
		_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_flag.position = Vector2(FLAG_X, FLAG_Y)
		_flag.size = Vector2(FLAG_W, FLAG_W)
		_flag.pivot_offset = _flag.size / 2.0
		_flag.self_modulate = INK
		_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_flag)
		_label = RuleHud._make_caption(W)
		_label.name = "WindName"
		add_child(_label)

	func show_wind(dir: Vector2i) -> void:
		visible = dir != Vector2i.ZERO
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

	func wind_name() -> String:
		return _label.text

	func flag_rotation() -> float:
		return _flag.rotation_degrees

	func flag_flipped() -> bool:
		return _flag.flip_h

## ============ 更鼓的小方块：鼓在上、还剩几秒在下 ============
class DrumBlock extends Control:
	const W := 88.0                    # 这一块多宽（简单档能到"125 秒"，字要放得下）
	const DRUM_W := 46.0               # 鼓身多宽。图是 311×316 的画布、鼓占 x 108..203（95 宽）
	const SCALE := DRUM_W / 95.0       # 整张图等比缩这么多
	const BODY_Y := 12.0               # 鼓身的上边离这一块的顶多远。鼓身连鼓架 45 像素高，到 y 57
	const URGENT := 10                 # 只剩几秒以内算急
	const TOP := BODY_Y
	const BOTTOM := CAPTION_TOP + CAPTION_H

	var _icon: TextureRect
	var _label: Label
	var _beat := 0                     # 这一秒敲过了没有（只剩十秒的时侯每秒敲一下）

	func _init() -> void:
		name = "Drum"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(W, BOTTOM)
		# 整张图等比缩到鼓宽 46 像素；图里鼓身在 x 108..203、y 112..257。把图的鼓身横着摆在方块正中、上边离方块顶 BODY_Y
		_icon = TextureRect.new()
		_icon.name = "DrumIcon"
		_icon.texture = DRUM
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_SCALE
		_icon.size = Vector2(311.0, 316.0) * SCALE
		_icon.position = Vector2((W - DRUM_W) / 2.0 - 108.0 * SCALE, BODY_Y - 112.0 * SCALE)
		_icon.pivot_offset = Vector2(108.0 + 95.0 / 2.0, 112.0 + 145.0 / 2.0) * SCALE      # 缩的时候绕鼓身的中心
		_icon.self_modulate = INK
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icon)
		_label = RuleHud._make_caption(W)
		_label.name = "DrumTime"
		add_child(_label)

	## 还剩几秒。只剩十秒：字变红，鼓每秒敲一下（缩一下再弹回来）
	func set_time(secs: float) -> void:
		var left := int(ceil(secs - 0.0001))
		_label.text = "%d 秒" % left
		var urgent: bool = secs <= URGENT
		_label.label_settings.font_color = ALARM if urgent else INK
		if urgent and left != _beat:
			_beat = left
			_icon.scale = Vector2(1.18, 1.18)
			var tw := _icon.create_tween()
			tw.tween_property(_icon, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func time_text() -> String:
		return _label.text

## ============ 蜡烛和灯盏：蜡从上往下烧，灯盏在方块靠下的位置 ============
class CandleBlock extends Control:
	const W := 44.0                    # 这一块多宽，就是灯盏那么宽
	const CANDLE_H := 66.0             # 蜡烛没烧的时侯有多高
	const CANDLE_W := 23.0             # 蜡烛多粗（图里蜡烛宽 63、高 181，等比）
	const RIM_Y := 84.0                # 灯盏的口离这一块的顶多远（蜡烛插在这儿，火苗、蜡烛都在它上面）
	const SINK := 13.0                 # 蜡烛脚插进灯盏里多深（这一截被盏挡着，看不见）
	const BOTTOM := RIM_Y + (316.0 - 192.0) * (W / 95.0)     # 灯盏的底
	const TOP := RIM_Y + SINK - CANDLE_H - Flame.H + 5.0 - 6.0   # 火苗尖再往上留一点

	# 两张图里图形各占哪一块（和 candle.py 里量出来的一致）
	const CANDLE_TEX := 256.0
	const CANDLE_BOX := Rect2(96.0, 40.0, 63.0, 181.0)
	const HOLDER_SCALE := W / 95.0            # 灯盏的图 311×316，盏占 x 108..203、y 122..192

	var _clip: Control                             # 裁蜡烛的框：只露出框里那部分
	var _candle: TextureRect
	var _flame: Flame
	var _frac := 1.0                               # 蜡还剩几成

	func _init() -> void:
		name = "Night"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(W, BOTTOM)
		# 裁蜡烛的框：底边钉在蜡烛脚底下，高度跟着蜡走。它在灯盏的前面加进来，所以画在灯盏后面：插进盏里的那一截被盏挡着
		_clip = Control.new()
		_clip.name = "CandleClip"
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.clip_contents = true
		_clip.size = Vector2(CANDLE_W + 16.0, CANDLE_H + SINK + 2.0)
		add_child(_clip)
		_candle = TextureRect.new()
		_candle.name = "Candle"
		_candle.texture = CANDLE
		_candle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_candle.stretch_mode = TextureRect.STRETCH_SCALE
		_candle.self_modulate = WAX
		_candle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.add_child(_candle)
		# 灯盏：整张图等比缩到 44 像素宽的盏，横着摆在方块正中，盏的口在 RIM_Y 那条线上
		var holder := TextureRect.new()
		holder.name = "Holder"
		holder.texture = HOLDER
		holder.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		holder.stretch_mode = TextureRect.STRETCH_SCALE
		holder.self_modulate = MINT
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.size = Vector2(311.0, 316.0) * HOLDER_SCALE
		holder.position = Vector2(W / 2.0 - 108.0 * HOLDER_SCALE - 95.0 * HOLDER_SCALE / 2.0, RIM_Y - 122.0 * HOLDER_SCALE)
		add_child(holder)
		_flame = Flame.new()
		_flame.name = "Flame"
		_flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_flame)
		set_frac(_frac)

	## 蜡还剩几成（0 到 1）：露出从脚往上这么长的一截，火苗跟在头上
	func set_frac(frac: float) -> void:
		_frac = clampf(frac, 0.0, 1.0)
		var shown: float = maxf(_frac * CANDLE_H, 1.5)
		var foot: float = RIM_Y + SINK                      # 蜡烛脚（在灯盏里），离这一块的顶多远
		_clip.size = Vector2(_clip.size.x, shown + SINK + 2.0)
		_clip.position = Vector2(W / 2.0 - _clip.size.x / 2.0, foot + 2.0 - _clip.size.y)
		var s: float = CANDLE_H / CANDLE_BOX.size.y
		_candle.size = Vector2(CANDLE_TEX, CANDLE_TEX) * s
		_candle.position = Vector2(_clip.size.x / 2.0 - CANDLE_BOX.get_center().x * s, _clip.size.y - 2.0 - SINK - CANDLE_BOX.end.y * s)
		_flame.position = Vector2(W / 2.0 - Flame.W / 2.0, foot - shown - Flame.H + 5.0)
		_flame.low = _frac < 0.3

	func frac() -> float:
		return _frac

	func clip_height() -> float:
		return _clip.size.y

	func flame_pos() -> Vector2:
		return _flame.position

## 火苗：下头圆、上头尖的一小簇，自己会跳。蜡快烧完的时侯变红、跳得急
class Flame extends Control:
	const W := 22.0
	const H := 30.0
	var low := false
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(W, H)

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
