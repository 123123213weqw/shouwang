class_name LabLantern extends UiLabBase
## 第一版「提灯」：光是光标。
##   灯是提在手里的      指针到哪儿，灯甩到哪儿：它比指针慢半拍，动得快就往一边甩、火苗旺一点；它底下的河面被照亮
##   字要照着才看得见    菜单、标志平时是暗的灰字，灯提近了才亮起来、暖起来，每一项前头的小灯也跟着点着；
##                       照过的那一项不会马上暗回去（留一点火气），一眼看得出刚才在哪儿
##   按住是蓄火          按住不放，那一项前头的火一点一点长，收灯的梯子（Fish.LOOT_LADDER）一级一级往上走；
##                       蓄满了松手，火一晃，顶点上那一声锣。轻轻一点也认，和普通的按钮一样
##   光圈换页            松手的时侯整个画面沉进夜里，只剩灯底下那一圈；换好了再从灯底下亮开
##   月相就是难度        难度页上四个月亮。灯提到哪一档，河里的月影就先变成那一副样子（娥眉月、半月、凸月、满月），
##                       月光那道更亮、水流得更快——先"试戴"，蓄满了才定下来
## 鼠标、触摸、手柄的虚拟光标都一样使。

const SH_MIRROR := preload("res://shaders/lobby_reflection.gdshader")
const R := 0.36              # 灯照得到多远（画面高的几分之几）
const CHARGE := 0.55         # 按住多久火蓄满（秒）

var _items: Array[Dictionary] = []     # 主菜单的六项：{id, text, size, at}
var _opts: Array[Dictionary] = []      # 难度页的几档：{r: Ruleset, at, lit: 月亮亮着几分}
var _logo: TextureRect
var _lamp: Control                     # 提灯（跟着指针晃）
var _lamp_mirror: ColorRect            # 灯在水里的倒影
var _lamp_glow: ColorRect              # 一团大的暖光
var _lamp_core: ColorRect              # 灯芯那一小团
var _lamp_body: TextureRect          # 灯身（那张涂鸦）
var _glows: Array[ColorRect] = []      # 每一项前头那盏小灯的光
var _pos := Vector2.ZERO               # 灯现在的位置
var _vel := Vector2.ZERO
var _flare := 0.0                      # 火一晃（放灯的那一下）
var _hold := ""                        # 正按着蓄火的那一项
var _charge := 0.0                     # 蓄了几分
var _rung := 1                         # 梯子响到第几级了
var _ember := {}                       # 每一项被照过的火气：照到了是 1，之后慢慢暗下去
var _moon := 1.0                       # 月亮现在圆到几分（跟着要变的那一档慢慢变）
var _focus := ""                       # 灯正照着哪一项
var _time := 0.0
var _back_at := Vector2.ZERO           # 难度页的"返回"在哪儿
var _saved: Ruleset                    # 演示前选的是哪一档（演示完了还回去，不动存档）


func _build() -> void:
	version = 1
	title = "提灯"
	_use_lab_water()
	_logo = make_sprite(TEX_LOGO, Vector2.ZERO, Color(1, 1, 1))
	_decorate(_logo)
	for i in 12:                        # 每一项前头的小灯一团光（主菜单 6 个、难度页 4 个，够了）
		var g := make_glow(190.0, EMBER, 0.0)
		_glows.append(_under(g) as ColorRect)
	# 提灯：倒影、一团大的暖光、一小团灯芯、灯身
	_lamp = Control.new()
	_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_decorate(_lamp)
	_lamp_mirror = ColorRect.new()
	_lamp_mirror.size = Vector2(140.0, 310.0)
	_lamp_mirror.position = Vector2(-70.0, 20.0)
	_lamp_mirror.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mirror := ShaderMaterial.new()
	mirror.shader = SH_MIRROR
	mirror.set_shader_parameter("color", Color(1.0, 0.70, 0.36))
	mirror.set_shader_parameter("strength", 0.45)
	_lamp_mirror.material = mirror
	_lamp.add_child(_lamp_mirror)
	_lamp_glow = make_glow(620.0, EMBER, 0.40)
	_lamp.add_child(_lamp_glow)
	_lamp_core = make_glow(240.0, WARM, 0.50)
	_lamp.add_child(_lamp_core)
	_lamp_body = make_sprite(TEX_LAMP, Vector2(108.0, 108.0 * 136.0 / 156.0), Color(1.0, 0.91, 0.70))
	_lamp_body.position = -_lamp_body.size * Vector2(0.49, 0.743)     # 那张涂鸦里灯的正中在贴图的这个地方（同 RiverLamps.LAMP_CENTRE）
	_lamp.add_child(_lamp_body)


func _layout() -> void:
	var w := size.x
	var h := size.y
	var lw := h * 0.44
	_logo.size = Vector2(lw, lw * 579.0 / 1098.0)
	_logo.position = Vector2(w / 2.0 - lw / 2.0, h * 0.115)
	_items.clear()
	var y := h * 0.545
	_add("campaign", "巡夜", 50, Vector2(w / 2.0 - h * 0.20, y))
	_add("endless", "长夜", 50, Vector2(w / 2.0, y))
	_add("versus", "对战", 50, Vector2(w / 2.0 + h * 0.20, y))
	_add("ruleset", _ruleset_text(), 36, Vector2(w / 2.0, y + h * 0.093))
	_add("records", "纪录", 44, Vector2(w / 2.0, y + h * 0.168))
	_add("settings", "设置", 44, Vector2(w / 2.0, y + h * 0.243))
	_opts.clear()
	var n := Game.rulesets.size()
	var gap := minf(w * 0.19, h * 0.27)
	for i in n:
		_opts.append({"r": Game.rulesets[i], "at": Vector2(w / 2.0 + (i - (n - 1) / 2.0) * gap, h * 0.56), "lit": float(i + 1) / n})
	_back_at = Vector2(h * 0.17, h * 0.905)
	# 标志和菜单（难度页上是那四个月亮和说明）占着的那一块：河灯漂到它后面时淡下去（不然会盖在字上）
	if page == "moon":
		_avoid_rect(Rect2(Vector2(w / 2.0 - h * 0.40, h * 0.18), Vector2(h * 0.80, h * 0.66)))
	else:
		_avoid_rect(Rect2(Vector2(w / 2.0 - h * 0.30, h * 0.09), Vector2(h * 0.60, h * 0.77)))


func _add(id: String, s: String, font_size: int, at: Vector2) -> void:
	_items.append({"id": id, "text": s, "size": font_size, "at": at})


func _ruleset_text() -> String:
	var r: Ruleset = Game.ruleset
	return "难度 · %s" % (r.title if r != null and r.title != "" else "—")


func _tick(delta: float) -> void:
	_time += delta
	# 灯跟着指针晃：像提在手里。动得快就甩到一边，火也旺一点
	if pointer.x < -9000.0:             # 还不知道指针在哪儿：灯先搁在画面左下角
		_pos = Vector2(size.x * 0.12, size.y * 0.84)
		_vel = Vector2.ZERO
	else:
		var was := _pos
		_pos = _pos.lerp(pointer, 1.0 - exp(-delta * 11.0))
		_vel = _vel.lerp((_pos - was) / maxf(delta, 0.0001), 1.0 - exp(-delta * 10.0))
	_lamp.position = _pos
	var swing := clampf(_vel.x * 0.0011, -0.42, 0.42) + sin(_time * 2.1) * 0.035
	_lamp.rotation += (swing - _lamp.rotation) * (1.0 - exp(-delta * 9.0))
	_flare = maxf(_flare - delta * 2.2, 0.0)
	var speed := clampf(_vel.length() / 2000.0, 0.0, 0.45)
	set_glow(_lamp_glow, 0.40 + speed + _flare * 1.2)
	set_glow(_lamp_core, 0.50 + speed + _flare * 0.8)
	(_lamp_mirror.material as ShaderMaterial).set_shader_parameter("strength", 0.45 + speed * 0.6)
	_water_light(_pos, 0.9 + speed + _flare * 1.1)

	# 照过的火气慢慢暗下去
	for it in _items:
		_ember[it.id] = maxf(_lit(it.at), float(_ember.get(it.id, 0.0)) - delta / 2.4)
	# 标志也被灯照着
	var logo_c := _logo.position + _logo.size / 2.0
	tint(_logo, Color(0.46, 0.48, 0.51).lerp(Color(1.0, 0.98, 0.92), smooth(clampf(_lit(logo_c) * 1.5, 0.0, 1.0))))

	# 月亮：平时是现在选的那一档；难度页上灯照到哪一档，就往那一档变
	var target := _current_lit()
	if page == "moon":
		var on := _hit(_pos)
		if on.begins_with("tier:"):
			target = float(on.substr(5).to_int() + 1) / maxf(Game.rulesets.size(), 1)
	_moon += (target - _moon) * (1.0 - exp(-delta * 5.0))
	_water("moon_lit", _moon)

	# 灯照到了哪一项：换了一项响一下（鼠标停上去的那一声）
	var focus := "" if swapping else _hit(_pos)
	if focus != _focus:
		_focus = focus
		if focus != "":
			_sfx(S_HOVER.pick_random(), -5.0)

	# 按住蓄火：灯挪开了就作废
	if down and _hold != "":
		if _hit(pointer) != _hold or swapping:
			_hold = ""
		else:
			_charge = minf(_charge + delta / CHARGE, 1.0)
			var rung := clampi(int(_charge * 10.0) + 1, 1, 10)      # 火每长十分之一，梯子高一级；满的那一下是第十级（带锣）
			if rung > _rung:
				_rung = rung
				_sfx(Fish.LOOT_LADDER[rung - 1], -7.0 + rung * 0.35)


func _lab_draw() -> void:
	if page == "menu":
		_draw_menu()
	else:
		_draw_moon()
		for i in _glows.size():
			if i >= (6 if page == "menu" else _opts.size()):
				set_glow(_glows[i], 0.0)


func _draw_menu() -> void:
	var w := size.x
	var h := size.y
	for i in _items.size():
		var it: Dictionary = _items[i]
		var at: Vector2 = it.at
		var font: int = it.size
		var lit := smooth(_lit(at))
		var glow: float = maxf(lit, float(_ember.get(it.id, 0.0)) * 0.4)
		var tw := text_width(it.text, font)
		# 蓄火的那一项被灯"带"着，往灯那边让一点
		var push := Vector2.ZERO
		if it.id == _hold:
			push = (_pos - at).normalized() * 2.5 * _charge
		var col := with_alpha(IDLE, 0.80).lerp(INK, glow)
		col = col.lerp(Color(1.0, 0.95, 0.80), lit * 0.75)
		text(at + push, it.text, font, col)
		# 项前头的小灯：没照到是一团灰，照到了亮起来；蓄火的时侯火一点一点长
		var spot: Vector2 = Vector2(at.x - tw / 2.0 - font * 0.62, at.y + font * 0.06) + push
		var flame := glow
		if it.id == _hold:
			flame = maxf(flame, 0.2 + 0.8 * _charge)
		L.draw_texture_rect(TEX_LAMP, Rect2(spot - Vector2(15.0, 13.0), Vector2(30.0, 26.2)), false,
			Color(0.30, 0.32, 0.34, 0.9).lerp(Color(1.0, 0.88, 0.60), flame))
		var g := _glows[i]
		g.position = spot - g.size / 2.0
		set_glow(g, flame * (0.5 + (0.7 * _charge if it.id == _hold else 0.0)))
	var hint_at := Vector2(w / 2.0, h * 0.94)
	text(hint_at, "鼠标、触摸、摇杆：提着灯走　·　按住是蓄火，松手放灯", 24, with_alpha(INK, 0.30 + 0.45 * smooth(_lit(hint_at))))


func _draw_moon() -> void:
	var w := size.x
	var h := size.y
	var title_at := Vector2(w / 2.0, h * 0.245)
	text(title_at, "难度", 48, with_alpha(IDLE, 0.9).lerp(INK, smooth(_lit(title_at))))
	var tip_at := Vector2(w / 2.0, h * 0.345)
	text(tip_at, "月越圆，夜越难。把灯提过去，月亮先变给你看", 26, with_alpha(INK, 0.35 + 0.6 * smooth(_lit(tip_at))))
	for i in _opts.size():
		var o: Dictionary = _opts[i]
		var at: Vector2 = o.at
		var lit := smooth(_lit(at))
		var glyph := at + Vector2(0.0, -h * 0.05)
		var r := h * 0.030
		var col := Color(0.50, 0.52, 0.55).lerp(Color(0.95, 0.93, 0.85), lit)
		draw_moon(glyph, r, float(o.lit), col)
		if o.r == Game.ruleset:                           # 现在选的那一档外头有一圈
			L.draw_arc(glyph, r + 9.0, 0.0, TAU, 40, with_alpha(WARM, 0.45 + 0.5 * lit), 2.0, true)
		text(at + Vector2(0.0, h * 0.046), str(o.r.title), 38, with_alpha(IDLE, 0.8).lerp(INK, lit))
		var g := _glows[i]
		g.position = glyph - g.size / 2.0
		set_glow(g, lit * 0.6)
	# 说明：灯照到哪一档就写哪一档的；没照到就写现在选的
	var r: Ruleset = Game.ruleset
	var on := _hit(_pos)
	if on.begins_with("tier:"):
		r = Game.rulesets[clampi(on.substr(5).to_int(), 0, Game.rulesets.size() - 1)]
	if r != null:
		var lines := wrap_text(r.summary.strip_edges(), 26, w * 0.62)
		for i in lines.size():
			text(Vector2(w / 2.0, h * 0.745 + i * 33.0), lines[i], 26, with_alpha(INK, 0.72))
	text(_back_at, "返回", 34, with_alpha(IDLE, 0.8).lerp(INK, smooth(_lit(_back_at))))


# ================================================================ 照到哪儿了

## at 这一点被灯照到了几分（0 到 1）：离灯越近越亮
func _lit(at: Vector2) -> float:
	return clampf(1.0 - _pos.distance_to(at) / (size.y * R), 0.0, 1.0)


## 指针落在哪一项上（空是没有）。主菜单的项是 id，难度页的是 "tier:几"、"back"
func _hit(p: Vector2) -> String:
	if page == "menu":
		for it in _items:
			var at: Vector2 = it.at
			var font: int = it.size
			var tw := text_width(it.text, font)
			if Rect2(at.x - tw / 2.0 - font * 1.1, at.y - font * 0.75, tw + font * 1.4, font * 1.5).has_point(p):
				return it.id
	else:
		for i in _opts.size():
			var at: Vector2 = _opts[i].at
			if Rect2(at - Vector2(62.0, 62.0), Vector2(124.0, 150.0)).has_point(p):
				return "tier:%d" % i
		if Rect2(_back_at - Vector2(90.0, 30.0), Vector2(180.0, 60.0)).has_point(p):
			return "back"
	return ""


func _current_lit() -> float:
	for o in _opts:
		if o.r == Game.ruleset:
			return float(o.lit)
	return 1.0


# ================================================================ 按下、松开

func _lab_press() -> void:
	_hold = _hit(pointer)
	_charge = 0.0
	_rung = 1


func _lab_release() -> void:
	if _hold == "":
		return
	var id := _hold
	_hold = ""
	if _hit(pointer) == id:
		_fire(id, _charge >= 0.999)


func _key(code: Key) -> void:
	if code == KEY_ESCAPE and page == "moon":
		_swap(_to_menu, 0, _pos)


## 松手放灯：火一晃，河面荡开一圈，换页
func _fire(id: String, full: bool) -> void:
	_flare = 1.0 if full else 0.55
	if not full:
		_sfx(S_CLICK.pick_random())
	river.ripple(_pos, 1.0)
	match id:
		"campaign": _swap(go_campaign, 0, _pos)
		"endless": _swap(go_endless, 0, _pos)
		"versus": _swap(go_versus, 0, _pos)
		"records": _swap(go_records, 0, _pos)
		"settings": _swap(go_settings, 0, _pos)
		"ruleset": _swap(_to_moon, 0, _pos)
		"back": _swap(_to_menu, 0, _pos)
		_:
			if id.begins_with("tier:"):
				var r: Ruleset = Game.rulesets[clampi(id.substr(5).to_int(), 0, Game.rulesets.size() - 1)]
				_swap(_choose.bind(r), 0, _pos)


func _to_moon() -> void:
	page = "moon"


func _to_menu() -> void:
	page = "menu"
	_layout()


func _choose(r: Ruleset) -> void:
	Game.select_ruleset(r)
	scene.update_ruleset_button()
	_to_menu()


func _return() -> void:
	_to_menu()
	_uncover(0, _pos)


# ================================================================ 演示

func _at(id: String) -> Vector2:
	for it in _items:
		if it.id == id:
			return it.at
	return size / 2.0


func _opt_at(i: int) -> Vector2:
	return _opts[clampi(i, 0, _opts.size() - 1)].at


func _demo_start() -> Vector2:
	return Vector2(size.x * 0.10, size.y * 0.86)


func _demo_begin() -> void:
	_saved = Game.ruleset


func _demo_end() -> void:
	if _saved != null and Game.ruleset != _saved:
		Game.select_ruleset(_saved)
		scene.update_ruleset_button()
		_layout()


func _demo_script() -> Array:
	return [
		{"t": 0.6, "do": "move", "to": _at("records") + Vector2(-24.0, 6.0), "dur": 1.3, "bow": Vector2(-30.0, 0.0)},   # 灯从左下提上来，路过纪录、设置
		{"t": 2.0, "do": "move", "to": _at("campaign"), "dur": 1.1},
		{"t": 3.3, "do": "down"},                                                                                        # 按住蓄火
		{"t": 3.95, "do": "up"},                                                                                         # 蓄满了：锣 → 选同伴
		{"t": 6.0, "do": "call", "fn": "demo_back"},
		{"t": 7.4, "do": "move", "to": _at("ruleset"), "dur": 1.1},
		{"t": 8.7, "do": "down"},
		{"t": 8.9, "do": "up"},                                                                                          # 轻轻一点：难度页
		{"t": 10.0, "do": "move", "to": _opt_at(0), "dur": 1.0},
		{"t": 11.3, "do": "move", "to": _opt_at(_opts.size() - 1), "dur": 1.7},                                         # 月亮一路圆过去
		{"t": 13.4, "do": "move", "to": _opt_at(_opts.size() - 2), "dur": 0.9},
		{"t": 14.6, "do": "down"},
		{"t": 15.25, "do": "up"},                                                                                        # 定了
		{"t": 16.9, "do": "move", "to": _at("endless"), "dur": 1.0},
		{"t": 18.1, "do": "down"},
		{"t": 18.3, "do": "up"},                                                                                         # 长夜 → 选同伴
		{"t": 20.1, "do": "call", "fn": "demo_back"},
	]
