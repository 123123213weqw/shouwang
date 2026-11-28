extends SceneTree
## 谜题关的把关，不开游戏。巡夜里字符画上画了灯和道具的关（LevelResource.puzzle，第 3 关起）逐关、逐档核对：
##   1. 解得出   按这一档的步数、跳得远近、风向搜一条能进水车的走法，搜出来的解法四档通用
##   2. 最省几步 最少带几步进关才过得去。关卡给的步数减它就是"步数余量"
##   3. 钥匙必需 把某一件道具从棋盘上拿掉，这一关就无解（简单档跳得远、步数多，有的锁会松，只提醒）
##   4. 对手     三台"不动脑"的机器人（BoardSim.bot）从开头打到结束。按章有要求：第几台必须输
##   5. 活路     开头 depth 步的所有走法里，还能赢的占几成。越窄越考脑子。按章有范围
##   6. 贴的解法 关卡里贴的那条解法（LevelResource.solution）照着走一遍必须赢；带着规矩的关（更鼓、追影）按每步想 think 秒再走一遍
## 难在哪里是画关卡的时候定的（tools/gen_campaign.py 的字符画），这个工具只管量。每章的要求见 CHAPTER。
## 量的是默认角色（守夜人）：连击为 0 时跳 1.1 格、每点连击加 0.2 格，和 tools/tier_rates.gd 一样。
##   godot --headless --path <工程目录> --script res://tools/puzzle_solver.gd -- [from=3] [to=18] [only=5,6]
##       [tiers=easy,normal,hard,extreme] [depth=3] [cap=300000] [opencap=60000] [think=3.0] [ascii=0]
##   （tools/playtest/agent.sh a7 puzzles）
## 退出码：每一关在每一档都解得出、贴的解法走得通；钥匙必需（中等起）；对手按章输了；活路在这一章的范围里（中等）；
## 步数余量不小于这一章的目标、也不比目标多过 1 步（中等）。都满足是 0，否则是 1。哪一项没算完（搜到上限）也算没过

## 谜题关不带手里的灯（main.load_level 也是这么给的）：手里的灯是帮着过关的，要踩空格的地方放一盏就不断连击、还算收了一盏，
## 会把斗笠、食盒、草鞋这些锁整个顶掉。谜题关里每件道具是唯一的钥匙，所以这儿搜索、对手都不放手里的灯
## 带规矩的关（更鼓、追影）谜题轻、难在规矩：不量活路，改查"每步想 think 秒过得去、想两倍的秒数过不去"；对手照样要输
##
## 每一章的要求（量的都是中等档，活路量开头 depth 步）：活路的下限、上限；必须输到第几台对手
## （0 只要求第一台输，1 前两台，2 三台）；步数余量（关卡给的步数减去最省的走法要带的步数，不放手里的灯）
const CHAPTER := {
	1: {"alive_min": 0.15, "alive_max": 1.01, "bots": 0, "slack": 1},
	2: {"alive_min": 0.08, "alive_max": 0.80, "bots": 1, "slack": 2},
	3: {"alive_min": 0.03, "alive_max": 0.25, "bots": 1, "slack": 1},
	4: {"alive_min": 0.0, "alive_max": 0.08, "bots": 2, "slack": 0},
}
const THING_NAMES := {
	BoardGen.Thing.LAMP: "灯", BoardGen.Thing.BIG: "大灯", BoardGen.Thing.LOTUS: "莲蓬", BoardGen.Thing.UMBRELLA: "纸伞",
	BoardGen.Thing.SHOE: "草鞋", BoardGen.Thing.HAT: "斗笠", BoardGen.Thing.BOX: "食盒", BoardGen.Thing.WHEEL: "水车",
	BoardGen.Thing.COIN: "铜钱", BoardGen.Thing.CANE: "钓竿", BoardGen.Thing.NET: "捞网",
}
const BOT_NAMES := ["最近灯", "最近的东西", "卡住才找道具"]

var _levels: Array = []
var _tiers: Array = []
var _want: PackedStringArray = PackedStringArray()
var _from := 3
var _to := 999
var _only: PackedStringArray = PackedStringArray()
var _depth := 3
var _cap := 300000
var _open_cap := 60000
var _think := 3.0
var _ascii := false
var _fail := 0
var _warn := 0

# 搜索中的状态
var _memo: Dictionary = {}       # 局面 → 见过它的时候最多有几步（步数多的局面搜过没赢，步数少的就不用再搜）
var _states := 0
var _cap_now := 0
var _capped := false
var _line: Array = []            # 搜出来的解法：依次落地的格子

func _init() -> void:
	_read_args()
	_levels = LevelResource.load_campaign()
	_tiers = _load_rulesets()
	if _levels.is_empty():
		print("FAIL 读不到 resources/campaign/ 里的关卡")
		quit(1)
		return
	print("谜题把关：第 %d 到 %d 关里画了灯和道具的，每一档量一遍；活路量开头 %d 步；带规矩的关按每步想 %.0f 秒走" % [
		_from, mini(_to, _levels.size()), _depth, _think])
	for r in _tiers:
		_probe_tier(r)
	if _warn > 0: print("另有 %d 处只是提醒（不算没过），见上" % _warn)
	print("RESULT failures=%d" % _fail)
	quit(1 if _fail > 0 else 0)

func fail(msg: String) -> void:
	_fail += 1
	print("FAIL " + msg)

func warn(msg: String) -> void:
	_warn += 1
	print("提醒 " + msg)

func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() != 2: continue
		match kv[0]:
			"from": _from = maxi(int(kv[1]), 1)
			"to": _to = int(kv[1])
			"only": _only = kv[1].split(",")
			"tiers": _want = kv[1].split(",")
			"depth": _depth = maxi(int(kv[1]), 1)
			"cap": _cap = maxi(int(kv[1]), 1000)
			"opencap": _open_cap = maxi(int(kv[1]), 1000)
			"think": _think = maxf(float(kv[1]), 0.0)
			"ascii": _ascii = kv[1] == "1"

## resources/rulesets/ 里要量的那几档（按文件名排，也就是由易到难）
func _load_rulesets() -> Array:
	var out: Array = []
	var names: Array[String] = []
	var dir := DirAccess.open("res://resources/rulesets")
	if dir == null: return out
	for f in dir.get_files():
		if f.ends_with(".tres"): names.append(f)
	names.sort()
	for f in names:
		var r := load("res://resources/rulesets/" + f) as Ruleset
		if r == null:
			fail("读不到 resources/rulesets/" + f)
			continue
		if _want.is_empty() or _want.has(r.id): out.append(r)
	return out

func _reach_for(r: Ruleset) -> Dictionary:
	return {"base": 1.0 + BoardGen.REACH_PAD + r.reach_add, "per": 0.2, "cap": 10.0}

## 谜题关的步数是关卡自己带的，难度档再加减：简单档平时多 3 步，谜题关只多 2 步；别的档照它自己的加减（main.load_level 一个算法）
func _moves_add(r: Ruleset) -> int:
	return mini(r.moves_add, 2)

func _seed_of(i: int) -> int:
	var level: LevelResource = _levels[i]
	return level.deal_seed if level.deal_seed != 0 else 7000 + i * 37

func _wanted(n: int) -> bool:
	if n < _from or n > _to: return false
	if _only.is_empty(): return true
	return _only.has(str(n))

# ---------------------------------------------------------------- 一局、搜解法

## 按这一档开一局。think 大于 0 才把关卡的规矩（更鼓、追影）和夜巡设进去：搜解法的时侯不给（那是纯逻辑），验解法、跑对手的时侯给
func _sim(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, moves: int, think: float) -> BoardSim:
	var sim := BoardSim.from_deal(board, BoardGen.authored_deal(board), moves, _reach_for(r), r.portal_free)
	sim.max_moves = moves
	sim.held = 0                               # 谜题关不带手里的灯
	sim.hold_cost = r.hold_cost
	sim.crumble_stays_broken = not level.brittle_regrows
	if r.wind and wind != Vector2i.ZERO:
		sim.wind = wind
		sim.wind_bonus = r.wind_bonus
		sim.wind_penalty = r.wind_penalty
		sim.wind_floor = r.wind_floor
	if think > 0.0:
		if r.night_watch:
			sim.enable_night(r.night_seconds, r.night_every, r.night_gain, think)
		for t in level.twists:
			if t != null: t.apply_sim(sim, r, think, [], board.portal)
	return sim

## 从 s 往下搜：能不能赢。place_ok 为真时也允许放手里的灯。赢了的话 _line 是解法（依次落地的格子）。
## 搜到 cap 个局面还没完就停，capped 为真：这时候的"没赢"不算数
func _solve(s: BoardSim, place_ok: bool, cap: int) -> Dictionary:
	_memo.clear()
	_states = 0
	_cap_now = cap
	_capped = false
	_line.clear()
	var won := s.won if s.finished else _search(s, place_ok)
	return {"won": won, "line": _line.duplicate(), "states": _states, "capped": _capped}

func _search(s: BoardSim, place_ok: bool) -> bool:
	_states += 1
	if _states > _cap_now:
		_capped = true
		return false
	if s.finished: return s.won
	var key := _key(s)
	if _memo.has(key) and int(_memo[key]) >= s.moves: return false      # 同一个局面带着不少于它的步数搜过了，没赢
	_memo[key] = s.moves
	var av: Array[Vector2i] = s.available()
	if av.is_empty(): return false
	# 先试有东西的格子（近的先），再试空格（离还没收的东西近的先）；水车开了以后离水车近的先。这样解法出来得快，也不绕远
	var rank: Dictionary = {}
	for t in av:
		if s.portal_open():
			rank[t] = BoardGen.dist(t, s.portal)
		elif s.things.has(t):
			rank[t] = BoardGen.dist(t, s.pos)
		else:
			var best := 1e9
			for g in s.things:
				var d := BoardGen.dist(t, g)
				if d < best: best = d
			rank[t] = 1000.0 + best
	av.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return rank[a] < rank[b])
	for t in av:
		var c := s.clone()
		c.land(t)
		if _search(c, place_ok):
			_line.push_front(t)
			return true
	if place_ok and s.held > 0 and s.moves >= s.hold_cost:
		for t in av:
			if s.things.has(t) or t == s.portal or not s.landable(t): continue
			var c := s.clone()
			if c.place(t) and _search(c, place_ok):
				_line.push_front(t)
				return true
	return false

## 局面的指纹：主角在哪、连击、盾、手里的灯、纸伞、草鞋、棋盘上还剩什么、哪些格子碎了、开了、补给用过了。
## 不含步数（它记在 _memo 的值里）
func _key(s: BoardSim) -> String:
	var ks: Array = s.things.keys()
	ks.sort()
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%d|%d,%d|%d|%d,%d|%d|%d,%d" % [int(s.combo), s.pos.x, s.pos.y, s.shields, s.back.x, s.back.y,
		s.held, 1 if s.dash > 0.0 else 0, 1 if s.keep_combo else 0])
	for t in ks:
		parts.append("%d,%d:%d" % [t.x, t.y, s.things[t]])
	parts.append("|")
	for d in [s.placed_cells, s.springs_used, s.broken, s.opened]:
		var a: Array = d.keys()
		a.sort()
		for t in a:
			parts.append("%d,%d" % [t.x, t.y])
		parts.append("/")
	return "".join(parts)

## 最少带几步进关才过得去（不放手里的灯）。带 m 步能过，带 m+1 步一定也能过，所以从小往大找头一个。搜到上限算不出来返回 -2
func _min_moves(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, budget: int) -> int:
	for m in range(0, budget + 1):
		var res := _solve(_sim(level, board, r, wind, m, 0.0), false, _cap)
		if res.capped: return -2
		if res.won: return m
	return -1

## 活路：开头 depth 步的所有走法里，还能赢的占几成。返回 {"total", "alive", "unknown"}（unknown 是搜到上限没算完的）
func _alive(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, budget: int) -> Dictionary:
	var acc := {"total": 0, "alive": 0, "unknown": 0}
	_walk(_sim(level, board, r, wind, budget, 0.0), _depth, acc)
	return acc

func _walk(s: BoardSim, left: int, acc: Dictionary) -> void:
	if left == 0 or s.finished:
		acc.total += 1
		if s.won:
			acc.alive += 1
		elif not s.finished:
			var res := _solve(s, false, _open_cap)
			if res.capped: acc.unknown += 1
			elif res.won: acc.alive += 1
		return
	for t in s.available():
		var c := s.clone()
		c.land(t)
		_walk(c, left - 1, acc)

## 解法写成一行（字符画坐标），好贴回 tools/gen_campaign.py
func _line_text(line: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for t in line:
		parts.append('"%d,%d"' % [t.x, t.y])
	return "[" + ", ".join(parts) + "]"

# ---------------------------------------------------------------- 量一档

func _probe_tier(r: Ruleset) -> void:
	print("\n==== %s（%s）====" % [r.title, r.id])
	# 头一个风向只跟上一关头一个试的方向有关：从第一关挨个算过来，直接从第 from 关量也是游戏里那个风
	var prev_wind := Vector2i.ZERO
	for i in _levels.size():
		var level: LevelResource = _levels[i]
		# 谜题关自己定了风向的照它刮，别的照种子算
		var wind := level.wind if level.wind != Vector2i.ZERO else (BoardGen.level_initial_wind(_seed_of(i), prev_wind) if r.wind else Vector2i.ZERO)
		if level.wind == Vector2i.ZERO: prev_wind = BoardGen.level_initial_wind(_seed_of(i), prev_wind) if r.wind else Vector2i.ZERO
		if not level.puzzle or not _wanted(i + 1): continue
		_probe_level(r, level, i + 1, wind)

func _probe_level(r: Ruleset, level: LevelResource, n: int, wind: Vector2i) -> void:
	var board := BoardGen.parse_map(level.map)
	var budget := maxi(level.max_moves_left + _moves_add(r), 1)
	var tag := "%s 第 %d 关 %s" % [r.title, n, level.level_name]
	var need: int = BoardGen.authored_deal(board).lamps
	var items: Array[String] = []
	for c in board.things:
		if not BoardGen.LAMP_THINGS.has(board.things[c]): items.append(THING_NAMES[board.things[c]])
	var twisted := not level.twists.is_empty()
	var rules_now := twisted or r.night_watch
	print("-- 第 %d 关 %s（%s）：灯 %d 盏，道具 %s，步数 %d%s%s" % [n, level.level_name, r.id, need,
		"、".join(items) if not items.is_empty() else "无", budget, "" if wind == Vector2i.ZERO else "，风 %s" % _wind_name(wind),
		"；带着规矩" if twisted else ""])
	var normal := r.id == "normal"
	var easy := r.id == "easy"
	# 1. 解得出（不放手里的灯）
	var res := _solve(_sim(level, board, r, wind, budget, 0.0), false, _cap)
	if res.capped:
		fail(tag + "：搜了 %d 个局面还没搜完，解没解出不知道" % res.states)
		return
	if not res.won:
		fail(tag + "：解不出（搜遍了 %d 个局面）" % res.states)
		return
	var line: Array = res.line
	print("   解得出（%d 步）" % line.size())
	if normal:
		if _ascii:
			for l in BoardGen.drawn_ascii(board).split("\n"): print("      | " + l)
		print("   解法（贴回 tools/gen_campaign.py）：solution %s" % _line_text(line))
	# 带着规矩（更鼓、追影、夜巡）走一遍：每步想 think 秒要过得去
	if rules_now:
		var again := _sim(level, board, r, wind, budget, _think)
		var out: Dictionary = again.replay(line)
		if not out.won: fail(tag + "：解法每步想 %.0f 秒就走不通：%s" % [_think, _why(again)])
		if twisted and not easy:
			# 规矩关：想得慢一倍要过不去，规矩才真的在难为人（简单档的更鼓本来就宽 1.6 倍，不查）
			var slow := _sim(level, board, r, wind, budget, _think * 2.0)
			var out2: Dictionary = slow.replay(line)
			if out2.won: fail(tag + "：解法每步想 %.0f 秒也过得去，更鼓/影子没在难为人，把规矩收紧一点" % (_think * 2.0))
			else: print("   规矩：每步想 %.0f 秒过得去，想 %.0f 秒过不去（%s）" % [_think, _think * 2.0, _why(slow)])
	# 2. 步数余量、5. 活路：只量中等；规矩关不量活路
	var ch: Dictionary = CHAPTER.get(level.chapter, {"alive_min": 0.0, "alive_max": 1.0, "bots": 0, "slack": 0})
	if normal:
		var least := _min_moves(level, board, r, wind, budget)
		if least == -2:
			fail(tag + "：最少带几步才过得去，搜到上限没算出来")
		elif least < 0:
			fail(tag + "：一步都不带也过得去？")
		else:
			var slack := budget - least
			print("   步数：关卡给 %d，最省的走法要带 %d，余 %d（这一章要 %d）" % [budget, least, slack, int(ch.slack)])
			if slack < int(ch.slack): fail(tag + "：步数余 %d，比这一章要的 %d 少" % [slack, int(ch.slack)])
			elif slack > int(ch.slack) + 1: warn(tag + "：步数余 %d，比这一章要的 %d 多过 1 步，偏松" % [slack, int(ch.slack)])
	# 3. 钥匙必需：拿掉一件就无解（简单档跳得远、步数多，拿掉也过得去的只提醒）
	var optional: Array[String] = []
	var unknown := false
	for c in board.things:
		var kind: int = board.things[c]
		if BoardGen.LAMP_THINGS.has(kind): continue
		var bare := _sim(level, board, r, wind, budget, 0.0)
		bare.things.erase(c)
		var a := _solve(bare, false, _cap)
		if a.capped: unknown = true
		elif a.won: optional.append("%s(%d,%d)" % [THING_NAMES[kind], c.x, c.y])
	if unknown:
		fail(tag + "：拿掉某件道具以后有没有解，搜到上限没算出来")
	elif easy and not optional.is_empty():
		warn(tag + "：简单档（多跳 0.7 格、手里四盏灯、步数多 2）拿掉这些也过得去：%s" % "、".join(optional))
	elif not optional.is_empty():
		fail(tag + "：这些道具不是必需的，不放手里的灯、拿掉它也过得去：%s" % "、".join(optional))
	else:
		print("   钥匙：%d 件都得有（拿掉任何一件就无解）" % items.size())
	# 4. 对手：按章要求前几台必须输（简单档不要求；带规矩的关也一样要输）
	var lost: Array[String] = []
	var won: Array[String] = []
	for b in 3:
		var s := _sim(level, board, r, wind, budget, _think)
		s.bot = b
		var out: Dictionary = s.run()
		if out.won: won.append(BOT_NAMES[b])
		else: lost.append(BOT_NAMES[b])
	print("   对手：输 %s；赢 %s" % ["、".join(lost) if not lost.is_empty() else "无", "、".join(won) if not won.is_empty() else "无"])
	if not easy:
		for b in int(ch.bots) + 1:
			if won.has(BOT_NAMES[b]): fail(tag + "：第 %d 台对手（%s）赢了，这一章要求它输" % [b + 1, BOT_NAMES[b]])
	if normal and not twisted:
		var a := _alive(level, board, r, wind, budget)
		var frac := float(a.alive) / maxf(float(a.total), 1.0)
		print("   活路：开头 %d 步 %d 种走法，还能赢的 %d 种（%.0f%%）%s" % [_depth, a.total, a.alive, frac * 100.0,
			"，%d 种没算完" % a.unknown if a.unknown > 0 else ""])
		if a.unknown > 0: fail(tag + "：活路有 %d 种走法搜到上限没算完" % a.unknown)
		elif frac < float(ch.alive_min) - 0.001: fail(tag + "：活路 %.0f%%，比这一章的下限 %.0f%% 还窄" % [frac * 100.0, float(ch.alive_min) * 100.0])
		elif frac > float(ch.alive_max) + 0.001: fail(tag + "：活路 %.0f%%，比这一章的上限 %.0f%% 还宽，不够考脑子" % [frac * 100.0, float(ch.alive_max) * 100.0])
	# 6. 贴的解法
	if level.solution.is_empty():
		fail(tag + "：关卡里还没贴解法（把上面那行 solution 贴回 tools/gen_campaign.py，重新生成）")
		return
	var s := _sim(level, board, r, wind, budget, _think)
	var out: Dictionary = s.replay(level.solution)
	if out.won:
		print("   贴的解法：%d 步，走得通%s" % [level.solution.size(), "（带着规矩、每步想 %.0f 秒）" % _think if rules_now else ""])
	else:
		fail(tag + "：关卡里贴的解法走不通：%s" % _why(s))

## 这一局为什么没过（一行）
func _why(s: BoardSim) -> String:
	if s.night_lost: return "蜡烛烧完了"
	if s.drum_lost: return "更鼓响了（还剩 %.1f 秒）" % s.drum_left
	if s.shadow_lost: return "被影子追上了"
	if s.stuck_at.x > -90: return "第 %d 步落不到 (%d,%d)" % [s.steps, s.stuck_at.x, s.stuck_at.y]
	return "走了 %d 步没走进水车（收到 %d/%d 盏，步数 %d）" % [s.steps, s.got, s.need, s.moves]

func _wind_name(w: Vector2i) -> String:
	if w.y > 0: return "北风"
	if w.y < 0: return "南风"
	if w.x > 0: return "西风"
	return "东风"
