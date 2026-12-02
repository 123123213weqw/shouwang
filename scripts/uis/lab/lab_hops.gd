class_name LabHops extends UiLabBase
## 第三版「跳格子」：菜单就是棋盘，主角跳过去选。
##   石头是菜单        六项各是一块河上的石头（和棋盘上的格子一张图），两排错开着；主角就站在上面
##   跳过去选          点一块石头，或者 WASD、方向键、十字键：主角照棋盘的规矩一格一格跳过去（近的那排只连得上斜对着的
##                     那块）。起跳是 Jump_Launch，落地那一块荡开一圈涟漪、亮起来，主角压扁一下
##   连击梯子当导航音  一口气连着跳，落地的声音就是收灯的梯子（Fish.LOOT_LADDER）一级一级高；停下两秒多从头来
##   踩一下确认        在站着的那块石头上再按一下（空格、回车、手柄 A、再点它一下）：主角跺一脚，第十级那一声锣，
##                     一团墨从石头上化开把画面盖住（lab_cover.gdshader 的 mode 2），换页
##   难度也是跳        四块石头一排。跳到哪一档，月亮就先变成哪一档的样子（同前两版的"月相是难度"），踩下去才定
## 手柄：摇杆驱动的虚拟光标点哪儿跳哪儿（PadAdapter 的那一套），十字键直接跳。

const HOP_TIME := 0.3           # 跳一步多久（秒）
const STOMP_TIME := 0.22        # 跺一脚多久
const COMBO_KEEP := 2.4         # 停下多久连击就断了

var _stones: Array[Dictionary] = []    # {id, text, at, s（边长）, lit（被踩亮了，慢慢暗下去）}
var _on := "campaign"                  # 主角站在哪一块上
var _hop := {}                         # 正跳着的一步：{from, to, id（落在哪一块）, goal（要去哪一块）, t}
var _stomp := -1.0                     # 跺脚：-1 是没在跺，否则是跺到第几秒
var _squash := 0.0                     # 落地那一下压扁了多少（1 到 0）
var _combo := 1                        # 连击到第几级
var _last_land := -10.0
var _press_on := false                 # 是在主角站着的那块石头上按下去的
var _time := 0.0
var _moon := 1.0                       # 月亮现在圆到几分
var _body: Texture2D
var _head: Texture2D
var _logo: TextureRect
var _glows: Array[ColorRect] = []
var _saved: Ruleset


func _build() -> void:
	version = 3
	title = "跳格子"
	_use_lab_water()
	var cr := _character()
	_body = cr.body_sprite
	_head = cr.head_sprite
	_logo = make_sprite(TEX_LOGO, Vector2.ZERO, Color(1, 1, 1))
	_decorate(_logo)
	for i in 12:
		_glows.append(_under(make_glow(560.0, EMBER, 0.0)) as ColorRect)     # 光在字、石头底下：石头亮了字还清楚


func _character() -> CharacterResource:
	if Game.selected_character != null:
		return Game.selected_character
	return Game.characters[0]


func _layout() -> void:
	var w := size.x
	var h := size.y
	_avoid_rect(Rect2(Vector2(w * 0.12, h * 0.36), Vector2(w * 0.76, h * 0.56)))     # 石头占着的那一块：河灯别盖上来
	_logo.size = Vector2(h * 0.46, h * 0.46 * 579.0 / 1098.0)
	_logo.position = Vector2(w / 2.0 - _logo.size.x / 2.0, h * 0.05)
	_stones.clear()
	if page == "menu":
		var far := h * 0.205
		var near := h * 0.245
		_stone("campaign", "巡夜", Vector2(0.245, 0.500), far)
		_stone("endless", "长夜", Vector2(0.500, 0.488), far)
		_stone("versus", "对战", Vector2(0.755, 0.505), far)
		_stone("ruleset", "难度", Vector2(0.262, 0.775), near)
		_stone("records", "纪录", Vector2(0.500, 0.792), near)
		_stone("settings", "设置", Vector2(0.738, 0.772), near)
	else:
		var n := Game.rulesets.size()
		for i in n:
			_stone("tier:%d" % i, str(Game.rulesets[i].title), _tier_frac(i, n), h * 0.235)


## 难度页第 i 档那块石头在画面的什么地方（宽、高各是几分之几）
func _tier_frac(i: int, n: int) -> Vector2:
	return Vector2(0.5 + (i - (n - 1) / 2.0) * (0.6 / maxf(n - 1, 1)), 0.64)


func _stone(id: String, s: String, frac: Vector2, side: float) -> void:
	_stones.append({"id": id, "text": s, "at": Vector2(frac.x * size.x, frac.y * size.y), "s": side, "lit": 0.0})


func _find(id: String) -> Dictionary:
	for s in _stones:
		if s.id == id:
			return s
	return {}


func _at(id: String) -> Vector2:
	var s := _find(id)
	return s.at if not s.is_empty() else size / 2.0


func _current_tier() -> String:
	for i in Game.rulesets.size():
		if Game.rulesets[i] == Game.ruleset:
			return "tier:%d" % i
	return "tier:0"


func _lit_of(id: String) -> float:
	if id.begins_with("tier:"):
		return float(id.substr(5).to_int() + 1) / maxf(Game.rulesets.size(), 1)
	return _lit_of(_current_tier())


# ================================================================ 哪块挨着哪块

## 两块石头挨着（一步跳得到）：同一排里是左右紧挨着的；另一排里只连得上差不多正对着的那块
func _near(a: Dictionary, b: Dictionary) -> bool:
	if a.id == b.id:
		return false
	var dx := absf(a.at.x - b.at.x)
	if absf(a.at.y - b.at.y) < size.y * 0.05:
		return dx <= size.x * 0.30
	return dx <= size.x * 0.16


## 从 from 出发，挨着的里面离 goal 最近的那一块
func _next_towards(from: Dictionary, goal: Dictionary) -> String:
	var best := ""
	var best_d := INF
	for s in _stones:
		if _near(from, s):
			var d: float = s.at.distance_to(goal.at)
			if d < best_d:
				best_d = d
				best = s.id
	return best


# ================================================================ 每一帧

func _tick(delta: float) -> void:
	_time += delta
	_squash = maxf(_squash - delta * 5.0, 0.0)
	for s in _stones:
		s.lit = maxf(s.lit - delta / 3.0, 0.0) if s.id != _on else 1.0
	# 正跳着的一步
	if not _hop.is_empty():
		_hop.t += delta / HOP_TIME
		if _hop.t >= 1.0:
			_land()
	# 跺脚：跳起来、落下去的那一下办事情
	if _stomp >= 0.0:
		_stomp += delta
		if _stomp >= STOMP_TIME:
			_stomp = -1.0
			_sfx(Fish.LOOT_LADDER[Fish.LOOT_LADDER.size() - 1], -1.0)
			river.ripple(_at(_on), 1.0)
			_fire(_on)
	# 键盘、十字键、摇杆的方向：跳一步
	if _hop.is_empty() and _stomp < 0.0 and not swapping:
		if Input.is_action_just_pressed("MoveLeft"):
			_hop_dir(Vector2.LEFT)
		elif Input.is_action_just_pressed("MoveRight"):
			_hop_dir(Vector2.RIGHT)
		elif Input.is_action_just_pressed("MoveForward"):
			_hop_dir(Vector2.UP)
		elif Input.is_action_just_pressed("MoveBack"):
			_hop_dir(Vector2.DOWN)
	# 接着手柄的时侯把虚拟光标拴在主角脚下：摇杆一拨它就跑，A 就点不准站着的那块石头了。
	# 摇杆在这儿的用处是拨一下跳一步（上面的 Move…），光标只管让 A 点得中
	if Input.get_connected_joypads().size() > 0 and not _demo_on and _hop.is_empty() and pointer.distance_to(_at(_on)) > 2.0:
		get_node("/root/PadAdapter").set("_cursor_pos", _at(_on))
		var ev := InputEventMouseMotion.new()
		ev.position = _at(_on)
		ev.global_position = ev.position
		get_viewport().push_input(ev, true)
	# 月亮：站在哪一档上就是哪一档
	var target := _lit_of(_on)
	_moon += (target - _moon) * (1.0 - exp(-delta * 5.0))
	_water("moon_lit", _moon)
	# 石头底下的光：站着的那块最亮，踩过的慢慢暗下去
	for i in _stones.size():
		var g := _glows[i]
		g.size = Vector2(size.y * 0.62, size.y * 0.62)
		g.position = _stones[i].at - g.size / 2.0
		var flash := 1.0 - _stomp / STOMP_TIME if _stomp >= 0.0 else 0.0
		set_glow(g, (1.5 if _stones[i].id == _on else 0.0) + float(_stones[i].lit) * 0.5 + flash * 1.2)
	for i in range(_stones.size(), _glows.size()):
		set_glow(_glows[i], 0.0)


func _land() -> void:
	_on = str(_hop.id)
	var goal := str(_hop.goal)
	_hop = {}
	_squash = 1.0
	# 连着跳：梯子往上走；停了一会儿了，从头来
	_combo = mini(_combo + 1, Fish.LOOT_LADDER.size()) if _time - _last_land < COMBO_KEEP else 1
	_last_land = _time
	_sfx(Fish.LOOT_LADDER[_combo - 1], -8.0 + _combo * 0.3)
	river.ripple(_at(_on), 0.7)
	if goal != _on:
		_hop_to(goal)


## 跳向 id 那块石头：一次只跳一格，落了地接着跳（见 _land）
func _hop_to(id: String) -> bool:
	var goal := _find(id)
	if goal.is_empty() or not _hop.is_empty() or _stomp >= 0.0 or swapping:
		return false
	var next_id := _next_towards(_find(_on), goal)
	if next_id == "":
		return false
	_hop = {"from": _at(_on), "to": _at(next_id), "id": next_id, "goal": id, "t": 0.0}
	_sfx(S_JUMP.pick_random(), -5.0)
	return true


## 往 direction 那边跳一步：挨着的里面方向最对的那块
func _hop_dir(direction: Vector2) -> void:
	if _hop.is_empty() and _stomp < 0.0 and not swapping:
		var from := _find(_on)
		var best := ""
		var best_score := 0.45
		for s in _stones:
			if not _near(from, s):
				continue
			var off: Vector2 = (s.at - from.at) / size           # 按画面的宽高归一，斜着才比得准
			var score := off.normalized().dot(direction)
			if score > best_score:
				best_score = score
				best = s.id
		if best != "":
			_hop_to(best)


## 跺一脚：踩下去就办这块石头的事
func _confirm() -> void:
	if _hop.is_empty() and _stomp < 0.0 and not swapping:
		_stomp = 0.0
		_sfx(S_JUMP.pick_random(), -9.0)


func _fire(id: String) -> void:
	var at := _at(_on)
	match id:
		"campaign": _swap(go_campaign, 2, at)
		"endless": _swap(go_endless, 2, at)
		"versus": _swap(go_versus, 2, at)
		"records": _swap(go_records, 2, at)
		"settings": _swap(go_settings, 2, at)
		"ruleset": _swap(_to_tiers, 2, at)
		_:
			if id.begins_with("tier:"):
				_swap(_choose.bind(Game.rulesets[clampi(id.substr(5).to_int(), 0, Game.rulesets.size() - 1)]), 2, at)


func _to_tiers() -> void:
	page = "tiers"
	_on = _current_tier()
	_layout()


func _choose(r: Ruleset) -> void:
	Game.select_ruleset(r)
	scene.update_ruleset_button()
	page = "menu"
	_on = "ruleset"
	_layout()


func _return() -> void:
	_uncover(2, _at(_on))


# ================================================================ 按下、松开、按键

## 指针落在哪块石头上（空是没有）。石头之外一圈一点也算：手好点
func _stone_at(p: Vector2) -> String:
	for s in _stones:
		var half: float = s.s * 0.62
		if Rect2(s.at - Vector2(half, half), Vector2(half, half) * 2.0).has_point(p):
			return s.id
	return ""


func _lab_press() -> void:
	var id := _stone_at(pointer)
	if id == "":
		return
	if id == _on:
		_press_on = true
	else:
		_hop_to(id)


func _lab_release() -> void:
	if not _press_on:
		return
	_press_on = false
	if _stone_at(pointer) == _on:
		_confirm()


func _key(code: Key) -> void:
	match code:
		KEY_LEFT: _hop_dir(Vector2.LEFT)
		KEY_RIGHT: _hop_dir(Vector2.RIGHT)
		KEY_UP: _hop_dir(Vector2.UP)
		KEY_DOWN: _hop_dir(Vector2.DOWN)
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER: _confirm()
		KEY_ESCAPE:
			if page == "tiers":
				_swap(_back_to_board, 2, _at(_on))


func _back_to_board() -> void:
	page = "menu"
	_on = "ruleset"
	_layout()


# ================================================================ 画

func _lab_draw() -> void:
	var h := size.y
	# 倒影先画（在石头底下）
	for s in _stones:
		var at: Vector2 = s.at
		L.draw_texture_rect(TEX_TILE, Rect2(at + Vector2(-s.s / 2.0, s.s * 0.44), Vector2(s.s, s.s * 0.9)), false,
			Color(0.45, 0.60, 0.60, 0.08 + 0.14 * s.lit))
	# 石头
	for s in _stones:
		var at: Vector2 = s.at
		var sink := 4.0 if s.id == _on else 0.0           # 被主角踩着的那块往下沉一点
		var edge := Color(0.38, 0.46, 0.47).lerp(Color(0.86, 0.80, 0.62), float(s.lit))
		L.draw_texture_rect(TEX_TILE, Rect2(at + Vector2(-s.s / 2.0, -s.s / 2.0 + sink), Vector2(s.s, s.s)), false, edge)
	_draw_character()
	# 字和月亮
	if page == "menu":
		for s in _stones:
			var at: Vector2 = s.at
			var sink := 4.0 if s.id == _on else 0.0
			var font := int(s.s * 0.27)
			text(at + Vector2(0.0, sink + 2.0), str(s.text), font, with_alpha(INK, 0.62 + 0.38 * float(s.lit)))
		text(Vector2(size.x / 2.0, h * 0.952), "点一块石头、WASD、十字键：跳过去　·　站着的那块再按一下（空格、A）：踩下去", 24, with_alpha(INK, 0.42))
	else:
		text(Vector2(size.x / 2.0, h * 0.335), "难度：跳到哪一档，月亮就变成哪一档", 40, INK)
		for i in _stones.size():
			var s := _stones[i]
			var at: Vector2 = s.at
			var id := str(s.id)
			draw_moon(at + Vector2(0.0, -h * 0.004), h * 0.036, _lit_of(id), Color(0.60, 0.62, 0.64).lerp(Color(0.95, 0.93, 0.85), 0.35 + 0.65 * float(s.lit)))
			if id == _current_tier():                     # 现在选的那一档外头有一圈
				L.draw_arc(at + Vector2(0.0, -h * 0.004), h * 0.036 + 8.0, 0.0, TAU, 40, with_alpha(WARM, 0.5 + 0.5 * float(s.lit)), 2.0, true)
			text(at + Vector2(0.0, s.s * 0.60), str(s.text), 30, with_alpha(INK, 0.6 + 0.4 * float(s.lit)))


## 主角：站在 _on 那块石头上；跳着的时侯沿抛物线走，起跳拉长、落地压扁
func _draw_character() -> void:
	var at := _at(_on)
	var k := 0.0
	var rise := 0.0
	if not _hop.is_empty():
		k = clampf(_hop.t, 0.0, 1.0)
		at = _hop.from.lerp(_hop.to, k)
		rise = sin(k * PI) * size.y * 0.10
	elif _stomp >= 0.0:
		rise = sin(clampf(_stomp / STOMP_TIME, 0.0, 1.0) * PI) * size.y * 0.035
	var stretch := 1.0 + 0.10 * sin(k * PI)
	var sy := stretch * (1.0 - 0.26 * _squash)
	var unit := size.y
	L.draw_set_transform(at + Vector2(0.0, 4.0 - rise), 0.0, Vector2(1.0 / sy, sy))
	L.draw_texture_rect(_body, Rect2(-0.060 * unit, -0.126 * unit, 0.120 * unit, 0.126 * unit), false, Color(0.93, 0.95, 0.90))
	L.draw_texture_rect(_head, Rect2(-0.072 * unit, -0.223 * unit, 0.144 * unit, 0.151 * unit), false, Color(1, 1, 1))
	L.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================ 演示

func _demo_start() -> Vector2:
	return Vector2(size.x * 0.50, size.y * 0.90)


## 第 i 档那块石头在画面的什么地方
func _tier_spot(i: int) -> Vector2:
	var f := _tier_frac(i, Game.rulesets.size())
	return Vector2(f.x * size.x, f.y * size.y)


## 时间表里加三步：指针挪到 at、按下、松开（挪过去要 travel 秒）
func _click(e: Array, t: float, at: Vector2, travel := 0.3) -> void:
	e.append({"t": t, "do": "move", "to": at, "dur": travel})
	e.append({"t": t + travel + 0.08, "do": "down"})
	e.append({"t": t + travel + 0.23, "do": "up"})


func _demo_begin() -> void:
	_saved = Game.ruleset
	if Game.rulesets.size() > 1 and scene != null:      # 存档里选的是哪一档不一定；演示的路线是按"现在选的是中等"排的
		Game.select_ruleset(Game.rulesets[1])
		scene.update_ruleset_button()
		_layout()


func _demo_end() -> void:
	if _saved == null:
		return
	if Game.ruleset != _saved and is_instance_valid(scene):
		Game.select_ruleset(_saved)
		scene.update_ruleset_button()
		_layout()


func _demo_script() -> Array:
	var e: Array = []
	_click(e, 0.6, _at("endless"))
	_click(e, 1.5, _at("campaign"))
	_click(e, 2.4, _at("versus"))            # 隔着一块：跳两步
	_click(e, 3.9, _at("ruleset"))
	_click(e, 5.1, _at("records"))
	_click(e, 6.2, _at("campaign"))          # 绕回去：两步
	_click(e, 7.9, _at("campaign"), 0.01)    # 站着的那块再按一下：跺脚 → 选同伴
	e.append({"t": 10.2, "do": "call", "fn": "demo_back"})
	_click(e, 11.2, _at("ruleset"))
	_click(e, 12.6, _at("ruleset"), 0.01)    # 跺脚 → 难度那四块石头
	_click(e, 13.6, _tier_spot(0))           # 娥眉月
	_click(e, 15.0, _tier_spot(Game.rulesets.size() - 1))   # 一路跳过去：月亮一格一格圆起来
	_click(e, 17.2, _tier_spot(Game.rulesets.size() - 2))
	_click(e, 18.5, _tier_spot(Game.rulesets.size() - 2), 0.01)   # 跺脚：定了
	_click(e, 19.8, _at("settings"))         # 从"难度"那块跳过去：两步
	_click(e, 21.5, _at("settings"), 0.01)   # 跺脚 → 设置
	e.append({"t": 23.6, "do": "call", "fn": "demo_back"})
	return e
