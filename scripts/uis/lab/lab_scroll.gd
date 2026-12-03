class_name LabScroll extends UiLabBase
## 标题页「长卷」：所有页面都在一张卷上（定下来的那一版，游戏一进来就是它；另外两版留着比，见 scripts/autoload/ui_lab.gd）。
## 卷首的题字就是标题页原来那个标志（stock_logo）：开场动画把它从暗里亮出来，收尾把菜单淡入，这一层其余的内容跟着那次淡入一起出来。
##   一张卷    难度、题签（标志、纪录、设置）、去处（巡夜、长夜、对战）、同伴，一段一段画在同一张绢上。河水、月亮是画在卷上的，
##             卷一滚它们跟着走（lab_water.gdshader 的 scroll、moon_at）
##   甩动着卷  拖一下、甩一下，卷轴自己接着走，走到最近的一段停稳（带一点回弹）；走动时有纸声，走得多快纸声多大。
##             键盘：A、D 按着匀速走，左右键一下一段。手柄：肩键（LB、RB）、十字键左右一下一段——
##             摇杆不拿来滚卷轴，它只管挪光标（PadAdapter 的那一套），不然想用摇杆指到一项上、卷轴就跟着跑了
##   灯下看画  正中间那一段最亮，往两头暗下去，边上压着卷起来的轴和它的影子
##   朱笔圈点  指针停在哪一项上，一支朱笔绕着它画一个圈（Ui_Brush）
##   印章确认  点一下是盖章：一方朱印"啪"地砸在那一项上（Ui_Stamp），再往下办事。挑了去处，卷轴自己滚到"同伴"那一段
##   卷帘换页  去"纪录""设置"是卷帘：一道边带着轴的影子扫过去（lab_cover.gdshader 的 mode 1），扫回来的时候新的一页已经在了
## 难度页也是停在某一档上月亮就先变过去（同第一版的"月相是难度"），盖章才定下来。
##
## 怎么让人一看就知道怎么用（触屏、电脑、掌机各一套，按手上正用着的设备自动换，见 UiLabBase.dev）：
##   底下一条操作提示   常驻：怎么做 → 做什么，带着小图标（手指、鼠标、键帽、摇杆），右头写着现在按哪种设备显示
##   卷首底下的示范     没翻过页的时侯，一个手指（鼠标）真的左右甩一下给你看；掌机是 RB 键一下一下地亮。翻过一次就收
##   两头的箭头         翻得到的那一头一明一暗，写着那一页叫什么
##   圈旁边的提示       朱笔圈到哪一项，圈旁边就写怎么确认：点一下（触屏、电脑）还是按 A（掌机）
## 键盘还能不用鼠标：上下键（Tab）一项一项挪，回车盖章；电脑上滚轮也能翻页
##
## 交互教程只教一次（每种设备各一回）：用现在这种设备翻过一回页、盖过一回章，就算会了，记进存档
##（Game.tutorial_seen，键是 title_touch / title_desktop / title_pad，同游戏里别的新手教程）。会了以后那一层整个淡出去：
## 卷首底下那句"怎么甩"和会动的示范、圈旁边的"怎么确认"、底下一条操作提示都不再出来；两头的箭头和朱笔的圈留着。
## 换了一种设备在用（触屏 → 手柄），那一种还没学过，就照旧教它的那一套。演示（demo）不算、也不记。

const BORDER := preload("res://assets/sprites/ui/nine-patch-border.png")
const S_BRUSH := preload("res://assets/audio/sfx/ui_lab/Ui_Brush.wav")
const S_STAMP := preload("res://assets/audio/sfx/ui_lab/Ui_Stamp.wav")
const S_UNROLL := preload("res://assets/audio/sfx/ui_lab/Ui_Unroll.wav")
const PAPER_LOOP := "res://assets/audio/sfx/ui_lab/Ui_Paper_Loop.wav"

const SW_FRAC := 0.78          # 一段多宽（画面宽的几分之几）：旁边那一段露出一截
const SEC_MOON := 0            # 卷上从左到右：难度、题签、去处、同伴。一开始停在题签
const SEC_TITLE := 1
const SEC_WAYS := 2
const SEC_FRIENDS := 3
const N := 4
const SEC_NAMES := ["难度", "卷首", "去处", "同伴"]     # 两头的箭头上写的
const TEACH_KEY := ["title_touch", "title_desktop", "title_pad"]     # 这种设备的交互教过了没有：记在存档的新手教程里（Game.tutorial_seen）

var pos := 1.0                 # 卷到了第几段（小数：1.0 是题签在画面正中）
var vel := 0.0                 # 每秒走几段
var _target := 1.0             # 要停在哪（和 pos 一个单位）；-1 是手正拖着、还没地方停
var _drag := false
var _last := Vector2.ZERO
var _press_item := ""
var _sw := 0.0                 # 一段多宽（像素）
var _items: Array[Dictionary] = []    # {id, text, size, cx（在卷上的哪儿，单位是"段"）, y, tall（竖排的两个字）}
var _focus := ""               # 指针停在哪一项上
var _ring := 0.0               # 朱笔的圈画了几分
var _stamp := {}               # 盖下去的印章：{at, char, t, do（盖实了以后要做的事）}
var _hint := 1.0               # 题签底下那句提示还剩几分（拖过一回就没了）
var _mode := -1                # 挑了哪条路：Game.GameMode 的值；-1 还没挑
var _note := ""                # 同伴那一段底下的一行说明
var _note_until := 0.0
var _scrolled := false                   # 翻过页了没有（没翻过就在卷首底下做示范）
var _gesture_t := 0.0                    # 示范的动画走到哪儿了
var _kfocus := -1                        # 键盘走着焦点：_kfocus_sec 那一段的第几项（-1 是没有）
var _kfocus_sec := -1
var _press_section := 1                 # 按下去的时侯卷停在第几段（松手以后换了一段，就算翻过页）
var _turned := false                    # 这一回用现在这种设备翻过页了
var _stamped := false                   # 这一回用现在这种设备盖过章了
var _dev_seen := -1                     # 上面两个数的是哪一种设备的（换了设备重新数）
var _teach := 1.0                       # 教程露着几分（0 到 1，慢慢淡）
var _teach_hold := -1                   # 调试：硬性规定教不教（-1 平时那样，0 不教，1 教）
var _moon := 1.0               # 月亮现在圆到几分
var _time := 0.0
var _saved: Ruleset
var _logo_left := 0.0                # 标题页原来那个标志的位置（记下来，摘下去、让给别的页的时侯放回去）
var _logo_right := 0.0
var _logo_seen := false
var _frames: Array[NinePatchRect] = []   # 同伴：一人一个框
var _heads: Array[TextureRect] = []      # 同伴：一人一颗头
var _seal_box: StyleBoxFlat
var _wood_box: StyleBoxFlat
var _paper: AudioStreamPlayer             # 卷轴走动的纸声（循环放，大小跟着速度走）


func _build() -> void:
	version = 2
	title = "长卷"
	_use_lab_water()
	_water("paper", 1.0)
	_water("moon_lit", 1.0)
	# 河上的灯是漂在画面上的，卷一滚就和画对不上了：这一版不摆灯
	river.get_node("Lamps").visible = false
	stock_logo = true                            # 卷首的题字用标题页原来那个标志
	for cr in Game.characters:
		var f := NinePatchRect.new()
		f.texture = BORDER
		f.patch_margin_left = 100
		f.patch_margin_top = 100
		f.patch_margin_right = 100
		f.patch_margin_bottom = 100
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frames.append(_decorate(f) as NinePatchRect)
		_heads.append(_decorate(make_sprite(cr.head_sprite, Vector2.ZERO, Color(1, 1, 1))) as TextureRect)
	_seal_box = StyleBoxFlat.new()
	_seal_box.set_corner_radius_all(9)
	_wood_box = StyleBoxFlat.new()
	_wood_box.bg_color = Color(0.22, 0.14, 0.08)
	_wood_box.set_corner_radius_all(10)
	if ResourceLoader.exists(PAPER_LOOP):
		var loop := load(PAPER_LOOP) as AudioStreamWAV
		if loop != null:
			loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop.loop_begin = 0
			loop.loop_end = int(loop.get_length() * loop.mix_rate)
			_paper = AudioStreamPlayer.new()
			_paper.bus = &"SFX"
			_paper.stream = loop
			add_child(_paper)


func _exit_tree() -> void:
	_place_logo(true)                            # 标志放回它原来的地方、原样的亮
	super()
	if is_instance_valid(river) and river.get_node_or_null("Lamps") != null:
		river.get_node("Lamps").visible = true


## 让给原来的页面（设置、纪录、选同伴、对战）：那些页上标志在原来的地方
func _leave() -> void:
	_place_logo(true)
	super()


## 标题页原来那个标志就是卷首的题字：跟着卷走（卷到第几段它就挪多远），离画面正中远了暗下去。
## reset 是放回原来的地方、原样的亮
func _place_logo(reset := false) -> void:
	var logo := scene.title
	if logo == null:
		return
	if not _logo_seen:
		_logo_seen = true
		_logo_left = logo.offset_left
		_logo_right = logo.offset_right
	var shift := 0.0 if reset else -(pos - float(SEC_TITLE)) * _sw
	logo.offset_left = _logo_left + shift
	logo.offset_right = _logo_right + shift
	var bright := 1.0 if reset else 0.5 + 0.5 * _light(SEC_TITLE + 0.5)
	logo.modulate = Color(bright, bright, bright, 1.0)


func _layout() -> void:
	var h := size.y
	_sw = size.x * SW_FRAC
	_items.clear()
	var n := Game.rulesets.size()
	for i in n:
		_add("tier:%d" % i, str(Game.rulesets[i].title), 34, float(SEC_MOON) + 0.14 + 0.72 * i / maxf(n - 1, 1), h * 0.56, false)
	_add("records", "纪录", 36, 1.33, h * 0.80, false)
	_add("settings", "设置", 36, 1.67, h * 0.80, false)
	_add("campaign", "巡夜", 78, 2.22, h * 0.47, true)
	_add("endless", "长夜", 78, 2.50, h * 0.47, true)
	_add("versus", "对战", 78, 2.78, h * 0.47, true)
	for i in Game.characters.size():
		_add("char:%d" % i, str(Game.characters[i].character_name), 24, 3.125 + 0.15 * i, h * 0.47, false)


func _add(id: String, s: String, font_size: int, cx: float, y: float, tall: bool) -> void:
	_items.append({"id": id, "text": s, "size": font_size, "cx": cx, "y": y, "tall": tall})


func _find(id: String) -> Dictionary:
	for it in _items:
		if it.id == id:
			return it
	return {}


## 卷上 cx（单位是"段"）这一点现在落在画面的什么位置
func _sx(cx: float) -> float:
	return size.x / 2.0 - _sw / 2.0 - pos * _sw + cx * _sw


## 灯下看画：离画面正中越远越暗（0 到 1）
func _light(cx: float) -> float:
	return smooth(clampf(1.0 - absf(_sx(cx) - size.x / 2.0) / (size.x * 0.60), 0.0, 1.0))


func _visible(sec: int) -> bool:
	return absf(_sx(sec + 0.5) - size.x / 2.0) < size.x * 0.9


func _half(it: Dictionary) -> Vector2:
	if it.tall:
		return Vector2(float(it.size) * 0.8, float(it.size) * 1.15)
	if str(it.id).begins_with("char:"):
		return Vector2(size.y * 0.085, size.y * 0.085)
	return Vector2(text_width(it.text, it.size) / 2.0 + 18.0, float(it.size) * 0.8)


func _hit(p: Vector2) -> String:
	for it in _items:
		if str(it.id).begins_with("char:") and _mode < 0:
			continue
		var half := _half(it)
		if absf(p.x - _sx(it.cx)) <= half.x and absf(p.y - float(it.y)) <= half.y:
			return it.id
	return ""


func _current_lit() -> float:
	for i in Game.rulesets.size():
		if Game.rulesets[i] == Game.ruleset:
			return float(i + 1) / Game.rulesets.size()
	return 1.0


func _tick(delta: float) -> void:
	_time += delta
	_gesture_t += delta
	_step_scroll(delta)
	if roundf(pos) != 1.0:
		_scrolled = true
	_place_logo()
	# 换了一种设备在用：翻过页、盖过章重新数（每一种设备的教程是分开教的）
	if dev != _dev_seen:
		_dev_seen = dev
		_turned = false
		_stamped = false
		_scrolled = false
	# 会了：用现在这种设备翻过一回页、盖过一回章，记进存档，这一种设备以后不再教
	if not _demo_on and _turned and _stamped and not _learned():
		Game.tutorial_mark(TEACH_KEY[clampi(dev, 0, TEACH_KEY.size() - 1)])
	_teach = move_toward(_teach, 0.0 if _learned() else 1.0, delta / 0.6)
	teaching = _teach
	# 画在卷上的东西跟着卷走：月亮画在难度那一段的上头
	_water("scroll", pos * _sw / size.y)
	_water("moon_at", Vector2((size.x / 2.0 - _sw / 2.0 - pos * _sw + _sw * 0.5) / size.x, 0.115))
	# 月亮：停在难度页哪一档上，就先变成哪一档
	var target := _current_lit()
	if _focus.begins_with("tier:"):
		target = float(_focus.substr(5).to_int() + 1) / maxf(Game.rulesets.size(), 1)
	_moon += (target - _moon) * (1.0 - exp(-delta * 5.0))
	_water("moon_lit", _moon)
	# 停在哪一项上：指针指着的那一项；指针没指着的时侯是键盘走着焦点的那一项（得是这一段的）。朱笔绕着它画圈
	var on := "" if (_drag or swapping) else _hit(pointer)
	if on == "" and not _drag and not swapping and _kfocus >= 0 and _kfocus_sec == _section():
		var list := _section_items(_section())
		if _kfocus < list.size():
			on = str(list[_kfocus].id)
	if on != _focus:
		_focus = on
		_ring = 0.0
		if on != "":
			_sfx(S_HOVER.pick_random(), -5.0)
	_ring = minf(_ring + delta / 0.26, 1.0)
	# 印章：砸下去 0.26 秒以后办它的事
	if not _stamp.is_empty():
		_stamp.t += delta
		if _stamp.has("do") and float(_stamp.t) >= 0.26:
			var go: Callable = _stamp.do
			_stamp.erase("do")
			go.call()
		if float(_stamp.t) > 1.2:
			_stamp = {}
	_place_heads()


func _step_scroll(delta: float) -> void:
	if _drag:
		var d := (pointer.x - _last.x) / _sw          # 这一帧卷被拖了几段
		pos -= d
		vel = lerpf(vel, -d / maxf(delta, 0.001), 1.0 - exp(-delta * 16.0))
		_last = pointer
		_rubber()
		_hint = maxf(_hint - delta * 1.5, 0.0)
	elif _target >= 0.0:
		# 停到要停的那一段：一根带一点回弹的弹簧。一帧长过 20 毫秒的（存截图、读盘卡了一下）切成小步算：
		# 整帧一步算的话弹簧会飞出去（2026-12-01 在服务器上截图时就这样甩过了头）
		var left := delta
		while left > 0.0001:
			var step := minf(left, 0.02)
			vel += ((_target - pos) * 90.0 - vel * 15.0) * step
			pos += vel * step
			left -= step
		if absf(_target - pos) < 0.0005 and absf(vel) < 0.01:
			pos = _target
			vel = 0.0
	else:
		# 键盘 A、D 按着匀速展卷；一松手就停到最近的一段
		var axis := 0.0
		if Input.is_key_pressed(KEY_D):
			axis += 1.0
		if Input.is_key_pressed(KEY_A):
			axis -= 1.0
		if absf(axis) > 0.25:
			vel = lerpf(vel, axis * 1.7, 1.0 - exp(-delta * 10.0))
			pos += vel * delta
			_hint = maxf(_hint - delta, 0.0)
			_rubber()
		else:
			_target = clampf(roundf(pos), 0.0, float(N - 1))
	# 纸声：走得多快多大
	if _paper != null:
		var loud := clampf(absf(vel) / 2.2, 0.0, 1.0)
		_paper.volume_db = lerpf(-36.0, -8.0, loud)
		if loud > 0.03 and not _paper.playing:
			_paper.play()
		elif loud <= 0.02 and _paper.playing:
			_paper.stop()


## 卷到头了：再拽也只多走小半段（像卷轴头上那点余量）
func _rubber() -> void:
	var lo := -0.3
	var hi := float(N - 1) + 0.3
	if pos < lo:
		pos = lo
		vel = 0.0
	elif pos > hi:
		pos = hi
		vel = 0.0


func _place_heads() -> void:
	var h := size.y
	for i in Game.characters.size():
		var cr := Game.characters[i]
		var cx := 3.125 + 0.15 * i
		var c := Vector2(_sx(cx), h * 0.47)
		var side := h * 0.17
		var lit := _light(cx)
		var open: bool = Game.unlocked_characters.has(cr)
		var shown := (1.0 if _mode >= 0 else 0.25) * showing
		_frames[i].size = Vector2(side, side)
		_frames[i].position = c - _frames[i].size / 2.0
		_frames[i].self_modulate = with_alpha(MINT if open else IDLE, (0.35 + 0.6 * lit) * shown)
		_heads[i].size = Vector2(side * 0.62, side * 0.62)
		_heads[i].position = c - _heads[i].size / 2.0
		tint(_heads[i], with_alpha(Color(1, 1, 1) if open else Color(0.45, 0.45, 0.45), (0.3 + 0.7 * lit) * shown))


# ================================================================ 画

func _lab_draw() -> void:
	var w := size.x
	var h := size.y
	# ---- 难度
	if _visible(SEC_MOON):
		_line(SEC_MOON, 0.5, 0.235, "难度", 46)
		_line(SEC_MOON, 0.5, 0.325, "月越圆，夜越难", 24)
		var n := Game.rulesets.size()
		for i in n:
			var cx := 0.14 + 0.72 * i / maxf(n - 1, 1)
			var c := Vector2(_sx(cx), h * 0.56)
			var lit := _light(cx)
			var glyph := c + Vector2(0.0, -h * 0.05)
			draw_moon(glyph, h * 0.030, float(i + 1) / n, Color(0.50, 0.52, 0.55).lerp(Color(0.95, 0.93, 0.85), lit))
			if Game.rulesets[i] == Game.ruleset:               # 现在选的那一档外头有一圈
				L.draw_arc(glyph, h * 0.030 + 8.0, 0.0, TAU, 40, with_alpha(WARM, 0.4 + 0.5 * lit), 2.0, true)
			text(c + Vector2(0.0, h * 0.046), str(Game.rulesets[i].title), 34, with_alpha(IDLE, 0.9).lerp(INK, lit))
		var r: Ruleset = Game.ruleset
		if _focus.begins_with("tier:"):
			r = Game.rulesets[clampi(_focus.substr(5).to_int(), 0, n - 1)]
		if r != null:
			var lines := wrap_text(r.summary.strip_edges(), 24, _sw * 0.78)
			for i in lines.size():
				_line(SEC_MOON, 0.5, 0.745 + 0.045 * i, lines[i], 24, 0.8)
	# ---- 题签
	if _visible(SEC_TITLE):
		_line(SEC_TITLE, 0.33, 0.80, "纪录", 36)
		_line(SEC_TITLE, 0.67, 0.80, "设置", 36)
	# ---- 去处：竖排的两个字
	if _visible(SEC_WAYS):
		for it in _items:
			if not it.tall:
				continue
			var cx := float(it.cx)
			var s := str(it.text)
			for i in s.length():
				text(Vector2(_sx(cx), float(it.y) + (i - (s.length() - 1) / 2.0) * float(it.size) * 1.1), s[i], it.size,
					with_alpha(IDLE, 0.9).lerp(INK, _light(cx)))
	# ---- 同伴
	if _visible(SEC_FRIENDS):
		if _mode < 0:
			_line(SEC_FRIENDS, 0.5, 0.47, "还没挑去处：往左翻回去，挑一条路", 28, 0.6)
		else:
			_line(SEC_FRIENDS, 0.5, 0.215, "挑一位同伴", 40)
			for i in Game.characters.size():
				_line(SEC_FRIENDS, 0.125 + 0.15 * i, 0.605, str(Game.characters[i].character_name), 28,
					1.0 if Game.unlocked_characters.has(Game.characters[i]) else 0.45)
			if _note != "" and _time < _note_until:
				_line(SEC_FRIENDS, 0.5, 0.80, _note, 24)
	# ---- 朱笔的圈
	if _focus != "":
		var it := _find(_focus)
		if not it.is_empty():
			var c := Vector2(_sx(it.cx), it.y)
			_draw_ring(c, _half(it) + Vector2(10.0, 8.0), _ring, float(str(it.id).hash() % 97))
	# ---- 印章
	if not _stamp.is_empty():
		var s := 1.0 + 0.55 * (1.0 - minf(float(_stamp.t) / 0.09, 1.0))      # 砸下去：从大到小
		var a := 0.95
		if float(_stamp.t) > 0.8:
			a = 0.95 * (1.0 - clampf((float(_stamp.t) - 0.8) / 0.4, 0.0, 1.0))
		L.draw_set_transform(_stamp.at, 0.11, Vector2(s, s))
		_seal_box.bg_color = with_alpha(SEAL, a * 0.88)
		L.draw_style_box(_seal_box, Rect2(-27.0, -27.0, 54.0, 54.0))
		text(Vector2.ZERO, str(_stamp.char), 38, with_alpha(Color(1.0, 0.96, 0.90), a))
		L.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# ---- 两头的轴：哪一头还有卷着的，哪一头的边上就压着一根
	if pos > 0.004:
		_draw_roller(true)
	if pos < float(N - 1) - 0.004:
		_draw_roller(false)
	# ---- 翻得到的那一头：一明一暗的箭头，写着那一页叫什么
	if not _drag:
		var here := _section()
		if here > 0:
			_draw_edge(false, SEC_NAMES[here - 1])
		if here < N - 1:
			_draw_edge(true, SEC_NAMES[here + 1])


## 教程那一层（T，会了以后整层淡出去）：卷首底下那句"怎么甩"和会动的示范、圈旁边的"怎么确认"、底下一条操作提示。
## 画它的时侯 L 指着 T（见 UiLabBase._draw_teach_layer），所以照旧写 L.draw_…、text(…)
func _lab_draw_teach() -> void:
	if absf(pos - 1.0) < 0.08:                         # 卷首在正中附近才说"怎么甩"（标志是标题页原来那个，跟着卷走）
		_line(SEC_TITLE, 0.5, 0.60, _how_to_scroll(), 24, 0.6 + 0.4 * _hint)
		if not _scrolled:
			_draw_gesture()                           # 还没翻过页：底下做个示范
	_draw_focus_pill()
	draw_hint_strip(_hints())


## 卷首底下那一句怎么说：触屏、电脑、掌机各一句
func _how_to_scroll() -> String:
	match dev:
		Dev.TOUCH: return "手指按住、左右一甩，卷轴自己接着走"
		Dev.PAD: return "LB、RB 或十字键左右，一段一段翻过去"
	return "鼠标按住、左右一甩，卷轴自己接着走"


## 底下那条操作提示：几样"怎么做 → 做什么"。图标和字都照手上正用着的设备说
func _hints() -> Array:
	match dev:
		Dev.TOUCH:
			return [
				{"icon": {"kind": "finger", "part": "drag"}, "text": "左右滑动：翻页"},
				{"icon": {"kind": "finger", "part": "tap"}, "text": "点一下项目：盖章选中"}]
		Dev.PAD:
			return [
				{"icon": {"kind": "keys", "labels": ["LB", "RB", "<", ">"]}, "text": "翻页"},
				{"icon": {"kind": "stick"}, "text": "左摇杆：移动光标"},
				{"icon": {"kind": "keys", "labels": ["A"]}, "text": "盖章选中"}]
	return [
		{"icon": {"kind": "mouse", "part": "drag"}, "text": "按住拖动、轻甩：翻页"},
		{"icon": {"kind": "keys", "labels": ["wheel", "<", ">"]}, "text": "也能翻页"},
		{"icon": {"kind": "mouse", "part": "click"}, "text": "停在项目上点一下：盖章"}]


## 还没翻过页：卷首底下做个示范。触屏、电脑是一个手指（鼠标）从右往左真的甩一下，隔一会儿再来一遍；
## 掌机是 RB 键一下一下地亮
func _draw_gesture() -> void:
	var w := size.x
	var y := size.y * 0.69
	if dev == Dev.PAD:
		var pulse := 0.5 + 0.5 * sin(_gesture_t * 4.0)
		var caption := "按一下，翻到右边一段"
		var x := w / 2.0 - text_width(caption, 23) / 2.0 - 8.0
		draw_icon(Vector2(x, y), {"kind": "keys", "labels": ["LB"]}, with_alpha(INK, 0.35))
		draw_icon(Vector2(x + 40.0, y), {"kind": "keys", "labels": ["RB"]}, INK.lerp(WARM, pulse))
		text(Vector2(x + 40.0 + 24.0 + 12.0 + text_width(caption, 23) / 2.0, y), caption, 23, with_alpha(INK, 0.72))
		return
	var reach := w * 0.13
	var t := fmod(_gesture_t, 2.4)
	var caption := "这样甩一下"
	var cx := w / 2.0 - text_width(caption, 23) / 2.0 - 24.0       # "图标走的路 + 说明"整体居中
	if t < 1.2:
		var k := smooth(t / 1.2)
		var a := smooth(t / 0.2) * smooth((1.2 - t) / 0.25)
		for i in 10:                                              # 走过的那一路：一道越来越淡的线
			var k1 := float(i + 1) / 10.0
			if k1 <= k:
				L.draw_line(Vector2(cx + reach - 2.0 * reach * float(i) / 10.0, y + 5.0), Vector2(cx + reach - 2.0 * reach * k1, y + 5.0),
					with_alpha(WARM, 0.55 * a * (1.0 - k1)), 3.0, true)
		var icon := {"kind": "finger", "part": "drag"} if dev == Dev.TOUCH else {"kind": "mouse", "part": "drag"}
		draw_icon(Vector2(cx + reach - 2.0 * reach * k, y - 2.0), icon, with_alpha(INK, a))
		L.draw_arc(Vector2(cx + reach, y + 5.0), 8.0 + 12.0 * k, 0.0, TAU, 24, with_alpha(WARM, 0.7 * a * (1.0 - k)), 2.0, true)    # 按下去的那一点
	text(Vector2(cx + reach + 30.0 + text_width(caption, 23) / 2.0, y), caption, 23, with_alpha(INK, 0.72))


## 翻得到的那一头：一个一明一暗的箭头，旁边写着那一页叫什么
func _draw_edge(right: bool, page_name: String) -> void:
	var w := size.x
	var y := size.y * 0.5
	var a := 0.55 + 0.3 * sin(_time * 3.2)
	var d := 1.0 if right else -1.0
	var bx := w - 70.0 if right else 70.0
	L.draw_circle(Vector2(bx, y), 24.0, Color(0.008, 0.022, 0.038, 0.62))
	_chevron(Vector2(bx - d * 5.0, y), d, with_alpha(WARM, a))
	_chevron(Vector2(bx + d * 5.0, y), d, with_alpha(WARM, a * 0.6))
	text(Vector2(bx - d * (32.0 + text_width(page_name, 21) / 2.0), y), page_name, 21, with_alpha(INK, 0.85))


## 朱笔圈到哪一项，圈旁边就写怎么确认：触屏、电脑是"点一下"，掌机是"按 A"；键盘走着焦点的时侯是"回车"
func _draw_focus_pill() -> void:
	if _focus == "" or _drag or swapping:
		return
	var it := _find(_focus)
	if it.is_empty():
		return
	var c := Vector2(_sx(it.cx), it.y)
	var half := _half(it) + Vector2(10.0, 8.0)
	var what := "出发" if _focus.begins_with("char:") else "盖章"
	var icon := {"kind": "mouse", "part": "click"}
	var said := "点一下，" + what
	if dev == Dev.PAD:
		icon = {"kind": "keys", "labels": ["A"]}
		said = "按 A，" + what
	elif dev == Dev.TOUCH:
		icon = {"kind": "finger", "part": "tap"}
	elif _kfocus >= 0 and _kfocus_sec == _section():
		icon = {"kind": "keys", "labels": ["回车"]}
		said = "回车，" + what
	var pw := icon_width(icon) + 8.0 + text_width(said, 22) + 20.0
	var x := c.x + half.x + 12.0
	if x + pw > size.x - 8.0:
		x = c.x - half.x - 12.0 - pw
	var y := clampf(c.y + half.y - 4.0, 30.0, size.y - 72.0)
	L.draw_style_box(_box(16, Color(0.008, 0.022, 0.038, 0.80), with_alpha(SEAL, 0.85), 1), Rect2(x, y - 16.0, pw, 32.0))
	draw_icon(Vector2(x + 10.0 + icon_width(icon) / 2.0, y), icon, INK)
	text(Vector2(x + 10.0 + icon_width(icon) + 8.0 + text_width(said, 22) / 2.0, y + 1.0), said, 22, INK)


## 第 sec 段里、离上边 frac_y 的一行字（在这一段里左右居中）。亮暗跟着"灯下看画"走
func _line(sec: int, frac_x: float, frac_y: float, s: String, font_size: int, how := 1.0) -> void:
	var cx := float(sec) + frac_x
	text(Vector2(_sx(cx), size.y * frac_y), s, font_size, with_alpha(INK, (0.3 + 0.7 * _light(cx)) * how))


## 朱笔的圈：从顶上起笔，绕一圈多一点收笔；圈不是处处一样圆，起笔收笔也不接上（手画的）
func _draw_ring(c: Vector2, r: Vector2, how_much: float, seed: float) -> void:
	var n := 44
	var pts := PackedVector2Array()
	for i in mini(int(ceil(how_much * n)), n) + 1:
		var k := float(i) / float(n)
		var a := -PI / 2.0 + k * TAU * 1.06
		var wob := 1.0 + 0.045 * sin(a * 3.0 + seed) + 0.025 * sin(a * 5.0 + seed * 2.3)
		pts.append(c + Vector2(cos(a) * r.x * wob, sin(a) * r.y * wob).rotated(-0.09) + Vector2(k * 5.0, -k * 3.0))
	if pts.size() >= 2:
		var ghost := PackedVector2Array()                    # 旁边再描一道淡的：笔毛带出来的
		for q in pts:
			ghost.append(q + Vector2(1.5, 1.0))
		L.draw_polyline(pts, with_alpha(SEAL, 0.9), 3.4, true)
		L.draw_polyline(ghost, with_alpha(SEAL, 0.28), 1.6, true)


## 画面左（right 是 false）或右那头的轴：贴着边一根木头，往里一道影子
func _draw_roller(left: bool) -> void:
	var w := size.x
	var h := size.y
	var e := 0.0 if left else w
	var d := 1.0 if left else -1.0
	var dark := Color(0.0, 0.01, 0.02, 0.80)
	var none := Color(0.0, 0.01, 0.02, 0.0)
	L.draw_polygon(PackedVector2Array([Vector2(e, 0.0), Vector2(e + d * 160.0, 0.0), Vector2(e + d * 160.0, h), Vector2(e, h)]),
		PackedColorArray([dark, none, none, dark]))
	L.draw_style_box(_wood_box, Rect2(Vector2(e - 13.0 if left else e - 21.0, -30.0), Vector2(34.0, h + 60.0)))
	L.draw_line(Vector2(e + d * 7.0, 0.0), Vector2(e + d * 7.0, h), Color(1.0, 0.84, 0.60, 0.22), 2.0, true)


# ================================================================ 按下、松开

func _lab_press() -> void:
	_press_section = _section()
	_drag = true
	_last = pointer
	_press_item = _hit(pointer)
	_target = -1.0
	vel = 0.0


func _lab_release() -> void:
	if not _drag:
		return
	_drag = false
	# 没怎么挪：是点了一下
	if pointer.distance_to(down_at) < 14.0 and _press_item != "" and _hit(pointer) == _press_item:
		_fire(_press_item)
		return
	# 甩出去：按松手那一下的速度估能走到哪儿，停到最近的一段
	var guess := pos + signf(vel) * 0.6 if absf(vel) > 0.55 else pos
	_target = clampf(roundf(guess), 0.0, float(N - 1))
	if _target != float(_press_section):
		_turned = true                                  # 松手以后换了一段：翻过页了


func _moved() -> void:
	_kfocus = -1                                   # 指针动了：焦点跟着指针走，键盘走的那个不要了


## 这一进来先把教程的透明度放对：会了的直接是收着的，别先闪一下再淡出去
func _ready() -> void:
	super()
	_dev_seen = dev
	_teach = 0.0 if _learned() else 1.0
	teaching = _teach


## 这种设备的交互教过了没有（存档里记着）。演示的时侯、调试遥控 debug_teach 规定了的时侯不算
func _learned() -> bool:
	if _demo_on or _teach_hold == 1:
		return false
	if _teach_hold == 0:
		return true
	return bool(Game.tutorial_seen.get(TEACH_KEY[clampi(dev, 0, TEACH_KEY.size() - 1)], false))


## 演示：教程从头教一遍（存档里记没记过都教），演示里做的事不算数
func demo() -> void:
	super()
	_turned = false
	_stamped = false
	_scrolled = false
	_teach = 1.0
	teaching = 1.0


## 给调试遥控用：call autoload/ui_lab.gd call_lab debug_teach 0（不教）/ 1（教）/ -1（看存档）
func debug_teach(on: int) -> String:
	_teach_hold = clampi(on, -1, 1)
	return "RESULT 教程：%s" % state()


## 卷现在停在第几段（四舍五入）
func _section() -> int:
	return clampi(int(roundf(pos)), 0, N - 1)


## 第 sec 段上的那些项，从左到右（还没挑去处的时侯同伴不算）
func _section_items(sec: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in _items:
		if int(floor(float(it.cx))) != sec:
			continue
		if str(it.id).begins_with("char:") and _mode < 0:
			continue
		out.append(it)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.cx) < float(b.cx))
	return out


func _input(event: InputEvent) -> void:
	super(event)
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		match (event as InputEventMouseButton).button_index:      # 鼠标滚轮：往下滚翻到右边一段，往上回左边一段
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: _step(1)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: _step(-1)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		match (event as InputEventJoypadButton).button_index:    # 手柄：肩键、十字键左右一下翻一段
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_LEFT: _step(-1)
			JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_RIGHT: _step(1)


func _key(code: Key) -> void:
	match code:
		KEY_LEFT: _step(-1, true)
		KEY_RIGHT: _step(1, true)
		KEY_UP: _focus_next(-1)
		KEY_DOWN, KEY_TAB: _focus_next(1)
		KEY_ENTER, KEY_SPACE, KEY_KP_ENTER:
			if _focus != "" and not swapping:
				_fire(_focus)


## 键盘上在这段的项里往上（-1）或往下（1）挪一个：朱笔圈过去，回车盖章
func _focus_next(d: int) -> void:
	var sec := _section()
	var list := _section_items(sec)
	if list.is_empty() or swapping or away:
		return
	var i := _kfocus if _kfocus_sec == sec else -1
	i = wrapi(i + d if i >= 0 else (0 if d > 0 else list.size() - 1), 0, list.size())
	_kfocus = i
	_kfocus_sec = sec
	_hint = maxf(_hint - 0.5, 0.0)
	_sfx(S_HOVER.pick_random(), -5.0)


## 往左（-1）或往右（1）翻一段
## 往左（-1）或往右（1）翻一段。by_keys 是键盘的方向键翻的：到了就把朱笔圈挪到那一段的头（尾）一项上，
## 接着按回车就能盖章——不用碰鼠标
func _step(d: int, by_keys := false) -> void:
	if _drag or swapping or away:
		return
	var from := _target if _target >= 0.0 else roundf(pos)
	_target = clampf(from + float(d), 0.0, float(N - 1))
	vel = 0.0
	_hint = maxf(_hint - 0.5, 0.0)
	# 肩键、十字键、滚轮翻到去处那一段：接着手柄的时侯虚拟光标落到"巡夜"上（见 _pad_cursor_to）
	if not by_keys and int(roundf(_target)) == SEC_WAYS:
		_pad_cursor_to(SEC_WAYS, "campaign")
	if not _demo_on and int(roundf(_target)) != _section():
		_turned = true                                  # 键盘、滚轮、手柄的按键翻过去一段：翻过页了
	if by_keys:
		var to := int(roundf(_target))
		var list := _section_items(to)
		_kfocus = (0 if d > 0 else list.size() - 1) if not list.is_empty() else -1
		_kfocus_sec = to



## 排查用：朱笔圈是不是圈在 want 这一项上——接着手柄翻页、盖章以后，虚拟光标落没落到它身上
##   call autoload/ui_lab.gd call_lab debug_focus campaign
func debug_focus(want: String) -> String:
	if _focus == want:
		return "RESULT 长卷的光标：通过（停在 %s 上）" % want
	return "RESULT 长卷的光标：没过，停在「%s」上，该是「%s」" % [_focus, want]


## 给调试遥控用：call autoload/ui_lab.gd call_lab debug_step 1
func debug_step(d: int) -> String:
	_step(d)
	return "RESULT 翻一段：%s" % state()


## 盖章，再办这一项的事
func _fire(id: String) -> void:
	var it := _find(id)
	if it.is_empty():
		return
	_sfx(S_STAMP, -1.0)
	if not _demo_on:
		_stamped = true
	_stamp = {"at": Vector2(_sx(it.cx), it.y), "char": str(it.text).substr(0, 1), "t": 0.0}
	match id:
		"campaign": _stamp.do = _pick_way.bind(Game.GameMode.CAMPAIGN)
		"endless": _stamp.do = _pick_way.bind(Game.GameMode.ENDLESS)
		"versus": _stamp.do = func() -> void: _swap(go_versus, 1, Vector2.ZERO)
		"records": _stamp.do = func() -> void: _swap(go_records, 1, Vector2.ZERO)
		"settings": _stamp.do = func() -> void: _swap(go_settings, 1, Vector2.ZERO)
		_:
			if id.begins_with("tier:"):
				Game.select_ruleset(Game.rulesets[clampi(id.substr(5).to_int(), 0, Game.rulesets.size() - 1)])
			elif id.begins_with("char:"):
				_stamp.do = _pick_friend.bind(clampi(id.substr(5).to_int(), 0, Game.characters.size() - 1))
	if id == "versus" or id == "records" or id == "settings":
		_sfx(S_UNROLL, -3.0)


## 挑了去处：卷轴自己滚到"同伴"那一段。去处同时记进 Game（同原版的 start_run，见 TitleControl.choose_run）：
## 进游戏的时侯 main.gd 读它才知道开的是巡夜还是长夜；算它刚玩过一局对战，也把对战清掉。
## 以前只记在这一层自己的 _mode 里，长夜开出来是巡夜，玩过对战再挑巡夜开出来还是对战（2026-12-02）
func _pick_way(mode: int) -> void:
	_mode = mode
	if is_instance_valid(scene):
		scene.choose_run(mode)
	_target = float(SEC_FRIENDS)
	_hint = 0.0
	_sfx(S_UNROLL, -3.0)
	# 卷轴滚到"同伴"：接着手柄的时侯虚拟光标落到头一位结识的同伴上
	for i in Game.characters.size():
		if Game.unlocked_characters.has(Game.characters[i]):
			_pad_cursor_to(SEC_FRIENDS, "char:%d" % i)
			break

## 接着手柄：把虚拟光标挪到第 sec 段停在正中时 id 这一项所在的地方。
## 虚拟光标平时停在原地，不动摇杆它就不动：翻到去处那一段，它在画面正中——那是"长夜"；盖完章卷轴滚到同伴那一段，
## 正中正好落在两位同伴中间的空当里（每位同伴的感应范围是 122 像素宽，中间隔 13 像素），直接按 A 没有反应。
## 掌机上按 RB、A、A 该能一路进游戏：巡夜、头一位结识的同伴（2026-12-03）。鼠标、触屏各点各的，不受影响
func _pad_cursor_to(sec: int, id: String) -> void:
	var pad := get_node_or_null("/root/PadAdapter")
	if pad == null or not pad.has_pad():
		return
	pad.place_cursor(_when(sec, id))


func _pick_friend(i: int) -> void:
	var cr := Game.characters[i]
	if not Game.unlocked_characters.has(cr):
		_note = "还没结识：%s" % cr.unlock_description
		_note_until = _time + 4.0
		return
	Game.selected_character = cr
	SceneManager.load_game()


func _return() -> void:
	_sfx(S_UNROLL, -4.0)
	_uncover(1, Vector2.ZERO)


func state() -> String:
	return super() + " 卷到第%.2f段 速度%.2f 要停在%.1f 拖着=%s 停在=%s 挑的路=%d 翻过页=%s 键盘焦点=%d 教程露=%.2f（这种设备会了=%s，翻过=%s 盖过=%s）" % [
		pos, vel, _target, _drag, _focus, _mode, _scrolled, _kfocus, _teach, _learned(), _turned, _stamped]


# ================================================================ 演示

## 第 sec 段停在正中的时侯，id 这一项会在画面的什么地方
func _when(sec: int, id: String) -> Vector2:
	var it := _find(id)
	if it.is_empty():
		return size / 2.0
	return Vector2(size.x / 2.0 - _sw / 2.0 + (float(it.cx) - float(sec)) * _sw, it.y)     # 同 _sx：第 sec 段的左边在"画面正中减半段"那儿


func _demo_start() -> Vector2:
	return Vector2(size.x * 0.30, size.y * 0.60)


## 只演"怎么用"的十来秒（录片子用，三样设备各录一段）：示范 → 翻到去处 → 圈、盖章 → 滚到同伴 → 出发。
## 掌机的那一段用按键翻页（demo_step），触屏、电脑的那两段是拖着甩
func _short_script() -> Array:
	var w := size.x
	var h := size.y
	var e: Array = []
	if dev == Dev.PAD:
		e.append({"t": 3.3, "do": "call", "fn": "demo_step", "arg": 1})
	else:
		e.append({"t": 2.9, "do": "move", "to": Vector2(w * 0.86, h * 0.60), "dur": 0.3})
		e.append({"t": 3.3, "do": "down"})
		e.append({"t": 3.4, "do": "move", "to": Vector2(w * 0.16, h * 0.60), "dur": 0.65})
		e.append({"t": 4.15, "do": "up"})
	e.append({"t": 5.4, "do": "move", "to": _when(SEC_WAYS, "campaign"), "dur": 0.8})
	e.append({"t": 6.4, "do": "down"})
	e.append({"t": 6.55, "do": "up"})                                                 # 盖章：巡夜 → 卷轴自己滚到同伴
	e.append({"t": 8.3, "do": "move", "to": _when(SEC_FRIENDS, "char:0"), "dur": 0.9})
	e.append({"t": 9.5, "do": "down"})
	e.append({"t": 9.65, "do": "up"})                                                # 守夜人 → 出发
	return e


func _demo_begin() -> void:
	_saved = Game.ruleset
	get_node("/root/PadAdapter").debug_unlock_all()      # 演示里同伴都亮着（存档是这台机器上的，动一下没关系）


func _demo_end() -> void:
	if _saved != null and Game.ruleset != _saved and is_instance_valid(scene):
		Game.select_ruleset(_saved)


## 给演示、调试用：往左（-1）或往右（1）翻一段（时间表里的"call"调它，掌机那一套是按 RB 翻页的，不是拖着走）
func demo_step(d: int) -> void:
	_step(d)


func _demo_script() -> Array:
	if OS.get_environment("SW_UI_DEMO") == "short":
		return _short_script()
	var w := size.x
	var h := size.y
	var low := Vector2(w * 0.86, h * 0.60)
	var high := Vector2(w * 0.16, h * 0.60)
	return [
		{"t": 0.7, "do": "move", "to": high, "dur": 0.05},
		{"t": 1.0, "do": "down"},
		{"t": 1.1, "do": "move", "to": low, "dur": 0.75},
		{"t": 1.9, "do": "up"},                                                    # 往右一拖一甩：露出左边的"难度"
		{"t": 3.2, "do": "move", "to": _when(SEC_MOON, "tier:0"), "dur": 0.8},     # 朱笔画圈；月亮先变成娥眉月
		{"t": 4.2, "do": "down"},
		{"t": 4.35, "do": "up"},                                                   # 盖章：简单
		{"t": 5.3, "do": "move", "to": _when(SEC_MOON, "tier:%d" % (Game.rulesets.size() - 1)), "dur": 0.9},
		{"t": 6.4, "do": "move", "to": _when(SEC_MOON, "tier:%d" % maxi(Game.rulesets.size() - 2, 0)), "dur": 0.6},
		{"t": 6.8, "do": "down"},
		{"t": 6.95, "do": "up"},                                                   # 盖章：倒数第二档
		{"t": 7.9, "do": "move", "to": low, "dur": 0.4},
		{"t": 8.4, "do": "down"},
		{"t": 8.5, "do": "move", "to": high, "dur": 0.65},
		{"t": 9.25, "do": "up"},                                                   # 往左一甩：回题签（卷是跟着手走的）
		{"t": 10.5, "do": "move", "to": low, "dur": 0.4},
		{"t": 11.0, "do": "down"},
		{"t": 11.1, "do": "move", "to": high, "dur": 0.65},
		{"t": 11.85, "do": "up"},                                                  # 再甩：去处
		{"t": 13.1, "do": "move", "to": _when(SEC_WAYS, "campaign"), "dur": 0.8},
		{"t": 14.2, "do": "down"},
		{"t": 14.35, "do": "up"},                                                  # 盖章：巡夜 → 卷轴自己滚到同伴
		{"t": 15.9, "do": "move", "to": _when(SEC_FRIENDS, "char:0"), "dur": 0.9},
		{"t": 17.1, "do": "down"},
		{"t": 17.25, "do": "up"},                                                  # 守夜人 → 进游戏
	]
