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
##       [tiers=easy,normal,hard,extreme] [depth=3] [cap=1500000] [opencap=60000] [think=3.0] [ascii=0]
##   （tools/playtest/agent.sh a7 puzzles）
## 退出码：每一关在每一档都解得出、贴的解法走得通；钥匙必需（中等起）；对手按章输了；活路在这一章的范围里（中等）；
## 步数余量不小于这一章的目标、也不比目标多过 1 步（中等）。都满足是 0，否则是 1。哪一项没算完（搜到上限）也算没过

## 谜题关不带手里的灯（main.load_level 也是这么给的）：手里的灯是帮着过关的，要踩空格的地方放一盏就不断连击、还算收了一盏，
## 会把斗笠、食盒、草鞋这些锁整个顶掉。谜题关里每件道具是唯一的钥匙，所以这儿搜索、对手都不放手里的灯
## 带规矩的关（更鼓、追影）谜题轻、难在规矩：不量活路，改查"每步想 think 秒过得去、想两倍的秒数过不去"；对手照样要输
##
## 每一章的要求（量的都是中等档，活路量开头 depth 步）：活路的下限、上限；必须输到第几台对手
## （0 只要求第一台输，1 前两台，2 三台）；步数余量（关卡给的步数减去最省的走法要带的步数，不放手里的灯）
## 三、四章是三四段的大关，「开头三步的活路」说明不了难易（头三步多半只有一条道），所以这两章不拿活路把关、只报数；
## 改拿试玩者把关：fails_min 至少栽几回、time_min 至少玩多少秒（会省事的那种试玩者，中等档）。
## PLAY_MIN 是整条巡夜的要求：把第 3 到 18 关全量量一遍的时侯，试玩者打完这些关的总时间不能少于它（秒）
## 角色关（给某个角色画的谜题关）另有一条：skill_ways 技能至少有几种时机（按"第几次放、放的那时已经收了几盏灯"数，取得最多的那一次）。
## 技能是玩家主动放的，不是走到哪一步自动触发的——只有一种放法就是"走到这儿必须按 A"。
## 第一章是教学关，先学会"收满了、把东西放在有用的格子上"，一种就够；后面要两种以上
const CHAPTER := {
	1: {"alive_min": 0.15, "alive_max": 1.01, "bots": 0, "slack": 1, "skill_ways": 1},
	2: {"alive_min": 0.08, "alive_max": 0.80, "bots": 1, "slack": 2, "skill_ways": 2},
	3: {"alive_min": 0.0, "alive_max": 1.01, "bots": 1, "slack": 1, "fails_min": 3, "time_min": 240, "skill_ways": 2},
	4: {"alive_min": 0.0, "alive_max": 1.01, "bots": 2, "slack": 1, "fails_min": 3, "time_min": 300, "skill_ways": 2},
}
const PLAY_MIN := 3900.0        # 一个小时以上，留十分钟余量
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
var _cap := 1500000             # 大关查"拿掉一件还解不解得出"要搜上百万个局面（第 12、16 关），30 万不够
var _open_cap := 60000
var _think := 3.0
var _ascii := false
var _trace := false              # trace=1：把搜索走到每个局面的样子打出来（排查技能为什么没被用上）
var _rtrace := false            # 重放贴的解法时每一步打印一步（rtrace=1）：查模拟器和本地检查器对不上的地方
var _model := true                 # 量不量试玩者要多久（model=0 关掉，设计关卡的时候省时间）
var _char_name := ""            # 扮演哪个角色（resources/characters/<名字>.tres）：空的是守夜人、不放技能
var _ex_trace := false             # 把试玩者每一回怎么走的、怎么栽的打出来（extrace=1；设计关卡的时侯看它在哪儿犯错）
var _prune := true                # 搜解法的时侯剪掉死局面（prune=0 关掉）
var _pruned := 0                  # 剪掉了多少（报出来看它管不管用）
var _ex_tail := 6                  # 打印每回路线的最后几步（extail=40 就是整条）
var _fail := 0
var _warn := 0

# 搜索中的状态
var _memo: Dictionary = {}       # 局面 → 见过它的时候最多有几步（步数多的局面搜过没赢，步数少的就不用再搜）
var _states := 0
var _cap_now := 0
var _capped := false
var _line: Array = []            # 搜出来的解法：依次落地的格子
var _skill_got_lo := -1              # 量"时机"用的约束：放技能时已经收了几盏灯，不得少于它；-1 不限
var _skill_got_hi := -1              # 同上，不得多于它；-1 不限
var _skill_use_idx := -1             # 这两条只管第几次放技能（从 0 数）；-1 每一次都管
var _walk_skills := false            # 量活路的时侯把"放技能"也算进开头的走法（角色关才量）
var _skill_from_end: Array = []  # 解法里哪几步是放技能：记的是"从末尾数第几个"（解法往回拼，这个数不会变；搜完换算成下标）
var _t_plain := 0.0              # 试玩者（老实人）把量过的关打一遍要多久：秒
var _t_smart := 0.0              # 试玩者（会省事的）：秒
var _t_levels := 0               # 量过试玩者的关数

func _init() -> void:
	_read_args()
	# 扮演哪个角色就读哪个角色那套关卡（resources/campaign/<角色 id>/）；那个角色没有自己的一套，就是谁都能玩的那一套
	_levels = LevelResource.load_campaign(_char_name)
	_tiers = _load_rulesets()
	if _levels.is_empty():
		print("FAIL 读不到 resources/campaign/ 里的关卡")
		quit(1)
		return
	print("谜题把关：第 %d 到 %d 关里画了灯和道具的，每一档量一遍；一、二章量开头 %d 步的活路，三、四章量试玩者；带规矩的关按每步想 %.0f 秒走" % [
		_from, mini(_to, _levels.size()), _depth, _think])
	for r in _tiers:
		_probe_tier(r)
	if _model and _t_levels > 0:
		# 分、秒都先截成整数再拆（以前分和秒各四舍五入，84 分 52 秒会印成"85 分 52 秒"）
		print("\n试玩者把量过的 %d 关从头打到第一遍过关：会省事的 %d 分 %d 秒，老实的 %d 分 %d 秒（中等档；前两关是生成出来的，不在这儿算）" % [
			_t_levels, int(_t_smart) / 60, int(_t_smart) % 60, int(_t_plain) / 60, int(_t_plain) % 60])
		# 全量量第 3 到 18 关的时侯才查总时长（只量几关的时候总数没意义）
		if _from <= 3 and _to >= _levels.size() and _only.is_empty() and _t_levels == _levels.size() - 2 and _t_smart < PLAY_MIN:
			_fail += 1
			print("FAIL 巡夜总时长：会省事的试玩者把第 3 到 18 关打一遍只要 %d 分 %d 秒，不到要求的 %d 分" % [
				int(_t_smart) / 60, int(_t_smart) % 60, int(PLAY_MIN) / 60])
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
			"trace": _trace = kv[1] == "1"
			"rtrace": _rtrace = kv[1] == "1"
			"prune": _prune = kv[1] != "0"
			"model": _model = kv[1] != "0"
			"char": _char_name = kv[1]
			"extrace": _ex_trace = kv[1] == "1"
			"extail": _ex_tail = maxi(int(kv[1]), 1)
	if _char_name != "":
		assert(CHARACTERS.has(_char_name), "不认识的角色：%s（有 %s）" % [_char_name, ", ".join(CHARACTERS.keys())])
		_character = CHARACTERS[_char_name]
		print("扮演：%s（每点连击 %.2f 格，技能 %s，充能 %d 盏灯）" % [_character.name, _character.per,
			BoardSim.SKILL_NAMES[_character.skill], _character.cost])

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
## plain 为真是照真规矩来（活路、试玩者、机器人、照解法走那几处）；默认是给穷举用的（找解法、量钥匙必不必需、量时机），
## 多两条限制：这一套关画的时候就不回头踩收过灯的格子，莲蓬也只放在原本就是空格的格子上。
## 不加这两条，大关的局面有几百万个，搜穿一遍要很久。只有 tidy 的角色（见 CHARACTERS）才这么限制
func _sim(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, moves: int, think: float, plain: bool = false) -> BoardSim:
	var sim := BoardSim.from_deal(board, BoardGen.authored_deal(board), moves, _reach_for(r), r.portal_free)
	sim.max_moves = moves
	sim.held = 0                               # 谜题关不带手里的灯
	sim.hold_cost = r.hold_cost
	sim.crumble_stays_broken = not level.brittle_regrows
	_apply_character(sim, level)
	if not plain and not _character.is_empty() and bool(_character.get("tidy", false)):
		sim.no_return = true
		for c in sim.things:
			sim.home_things[c] = true
	if not plain and sim.skill == BoardSim.SKILL_POLE:
		sim.pole_far = true     # 穷举时一篙只算跳不到的灯、道具：不然每一格都是一种走法，图搜不完（真规矩见 _pole_targets）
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

## 六个角色。数值照 resources/characters/*.tres（改了那边的数，这儿要跟着改）：
##   per 每点连击多跳多远；skill 是 BoardSim.SKILL_*；cost 收几盏灯充满一次；
##   tidy 这一套关画得规整（不回头踩收过灯的格子、莲蓬只放原本的空格），穷举的时侯可以按这两条限制来搜
const CHARACTERS := {
	"default": {"name": "守夜人", "per": 0.2, "skill": BoardSim.SKILL_LIGHT, "cost": 4, "picks": 2},
	"ikk": {"name": "小鼓手", "per": 0.14, "skill": BoardSim.SKILL_LOTUS, "cost": 5, "tidy": true},
	"oye": {"name": "船家少年", "per": 0.2, "skill": BoardSim.SKILL_POLE, "cost": 5},
	"nohz": {"name": "渔娘", "per": 0.2, "skill": BoardSim.SKILL_NET, "cost": 3, "pulls": 1},
	"paha": {"name": "钓叟", "per": 0.2, "skill": BoardSim.SKILL_CANE, "cost": 3, "picks": 2},
	"YV": {"name": "货郎", "per": 0.2, "skill": BoardSim.SKILL_PEDLAR, "cost": 5, "tidy": true},
}
var _character: Dictionary = {}      # 现在扮演的角色（CHARACTERS 里的一条）；空的是守夜人、不放技能

## 给这一局的模拟器按上角色的被动和技能。货郎的担子：谜题关由关卡指定（level.pedlar_item，一个字符画里的字母，
## 和 U、L、B、H… 一套），没指定就当没技能
func _apply_character(sim: BoardSim, level: LevelResource) -> void:
	if _character.is_empty(): return
	sim.per_combo = float(_character.per)
	sim.skill = int(_character.skill)
	sim.skill_cost = int(_character.cost)
	sim.skill_limit = level.skill_limit
	sim.strict_targets = true                # 莲蓬只算马上跳得到的格子：不然大关把整张图搜不完（钥匙必不必需就量不出来）
	if sim.skill == BoardSim.SKILL_PEDLAR:
		if level.pedlar_item == "" or not BoardGen.MAP_THINGS.has(level.pedlar_item): sim.skill = BoardSim.SKILL_NONE
		else: sim.skill_item = BoardGen.MAP_THINGS[level.pedlar_item]
	if sim.skill == BoardSim.SKILL_NET: sim.net_pulls = int(_character.get("pulls", 2))     # 渔娘一回挪一格（resources/characters/nohz.tres 的 value）
	sim.skill_picks_total = int(_character.get("picks", 1))                                # 钓叟收灯、守夜人点灯一回挑两下（角色文件里 value = 2）

## 从 s 往下搜：能不能赢。place_ok 为真时也允许放手里的灯。赢了的话 _line 是解法（依次落地的格子）。
## 搜到 cap 个局面还没完就停，capped 为真：这时候的"没赢"不算数
func _solve(s: BoardSim, place_ok: bool, cap: int) -> Dictionary:
	_memo.clear()
	_states = 0
	_cap_now = cap
	_capped = false
	_line.clear()
	_skill_from_end.clear()
	var won := s.won if s.finished else _search(s, place_ok)
	var line: Array = _line.duplicate()
	var skills: Array = []
	for k in _skill_from_end: skills.append(line.size() - int(k))     # "从末尾数第 k 个" → 下标
	skills.sort()
	return {"won": won, "line": line, "skills": skills, "states": _states, "capped": _capped}

func _search(s: BoardSim, place_ok: bool) -> bool:
	_states += 1
	if _states > _cap_now:
		_capped = true
		return false
	if s.finished: return s.won
	if _trace and _states < 60:
		print("      [%d] 在 (%d,%d) 连击 %.0f 步 %d 充能 %d/%d%s → 能跳 %s%s" % [_states, s.pos.x, s.pos.y, s.combo, s.moves,
			s.skill_charges, s.skill_cost, "（充满了）" if s.skill_ready() else "", str(s.available()),
			"  技能能放 " + str(s.skill_targets()) if s.skill_ready() and s.skill_picks_tile() else ""])
	var key := _key(s)
	if _memo.has(key) and int(_memo[key]) >= s.moves: return false      # 同一个局面带着不少于它的步数搜过了，没赢
	_memo[key] = s.moves
	var av: Array[Vector2i] = s.available()
	if av.is_empty() and not s.skill_active(): return false     # 没格子可跳、可技能能放（充满了，或者正选到一半）：莲蓬一放、灯一收就有路了，往下试技能
	# 死局面（走也走不到任何东西）往下不可能赢：剪掉。大关里空格多，不剪的话穷举要搜几百万个局面
	if _prune and _dead(s):
		_pruned += 1
		return false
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
	# 技能：玩家主动放的，不是走到哪一步自动触发的，所以和跳格子一样是搜索里的一种走法。
	# 挑格子的技能每种目标各算一种走法；撒网、钓竿原地放。没充满、这一关放够了，就没有这一种走法（往下照常）
	var skill_ok := s.skill_active() \
		and (_skill_got_lo < 0 or (_skill_use_idx >= 0 and s.skill_uses != _skill_use_idx) or (s.got >= _skill_got_lo and s.got <= _skill_got_hi))
	if skill_ok:
		if _trace: print("      [%d] 试放技能，目标 %s" % [_states, str(s.skill_targets()) if s.skill_picks_tile() else "原地"])
		# 和跳格子一个记法：递归成功了才把这一步插到解法最前面（解法是从终点往回拼的）。
		# 挑格子的技能记目标格；撒网记放的时候站的那一格。钓叟收灯、守夜人点灯一回挑两下，就是连着两项
		if s.skill_picks_tile():
			for t in _pick_options(s):
				var c := s.clone()
				c.use_skill(t)
				if _search(c, place_ok):
					_line.push_front(t)
					_skill_from_end.append(_line.size())      # 这一步是放技能：记下它"从末尾数第几个"
					return true
		elif s.skill_ready():
			var c := s.clone()
			c.use_skill()
			if _search(c, place_ok):
				_line.push_front(s.pos)
				_skill_from_end.append(_line.size())
				return true
	if place_ok and s.held > 0 and s.moves >= s.hold_cost:
		for t in av:
			if s.things.has(t) or t == s.portal or not s.landable(t): continue
			var c := s.clone()
			if c.place(t) and _search(c, place_ok):
				_line.push_front(t)
				return true
	return false

## 解法里哪几步是放技能（在 line 里是第几项）。解法是确定的格子序列，从头重走一遍就知道：
## 跳得到的是普通一跳；跳不到、但技能能落到那一格的，是放技能。返回下标（从小到大），给的解法走不通返回空
func _skill_steps(s: BoardSim, line: Array) -> Array:
	var out: Array = []
	var sim := s.clone()
	for i in line.size():
		var t: Vector2i = line[i]
		if sim.finished: return []
		if not sim.available().has(t):
			if not sim.skill_active() or not sim.skill_targets().has(t): return []
			sim.use_skill(t)
			out.append(i)
		else:
			sim.land(t)
	return out

## 局面的指纹：主角在哪、连击、盾、手里的灯、纸伞、草鞋、棋盘上还剩什么、哪些格子碎了、开了、补给用过了、技能挑到一半还剩几下。
## 不含步数（它记在 _memo 的值里）
func _key(s: BoardSim) -> String:
	var ks: Array = s.things.keys()
	ks.sort()
	var parts: PackedStringArray = PackedStringArray()
	# 不回头踩收过东西的格子时（no_return），"刚离开的格子总能跳回去"只对空地里的格子有用，而那些格子本来就紧挨着、够得着，
	# 所以 back 不影响能跳到哪：不记进指纹，同样的格子、同样的灯就算同一个局面，少一大截状态
	var bx := s.back.x
	var by := s.back.y
	if s.no_return:
		bx = -99
		by = -99
	parts.append("%d|%d,%d|%d|%d,%d|%d|%d,%d|%d,%d|%d,%d,%d" % [int(s.combo), s.pos.x, s.pos.y, s.shields, bx, by,
		s.held, 1 if s.dash > 0.0 else 0, 1 if s.keep_combo else 0, s.skill_charges, s.skill_uses, s.skill_picks_left, s.skill_last_pick.x, s.skill_last_pick.y])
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
		if _trace: print("      最省步数：带 %d 步%s（搜了 %d 个局面）" % [m, "过得去" if res.won else "过不去", int(res.states)])
		if res.capped: return -2
		if res.won: return m
	return -1

## 把从 s 往下能到的一切局面都走一遍，记下每个局面往下能不能赢；赢的局面再记下"往下能赢的走法里，第几次放技能、
## 放的那时已经收了几盏灯"（记成 第几次 × 1000 + 盏数）。量"时机"用：逐个限定各搜一遍的话，每一个不成的限定都要把整张图
## 搜穿（大关要搜四十万个局面），这么走一遍就全有了。
## 这张图没有环（步数只减不增、灯只收不少、技能只放不少），所以先把局面记成"没赢"，走完孩子再定。
## 步数得算进指纹：同一格、同样的灯，步数多的能赢、步数少的不能（搜索里 _memo 记的是"带着不少于几步搜过"，这儿直接分开记）
func _lab_key(s: BoardSim) -> String:
	return _key(s) + "|m%d" % s.moves

var _lab_taken: Dictionary = {}     # 量时机时不往这些格子上落：关卡上原本摆着东西的格子（收走以后人不会再回去）
var _lab_win: Dictionary = {}       # 局面的指纹 → 1 赢 / 0 没赢
var _lab_pairs: Dictionary = {}     # 赢的局面的指纹 → {第几次放 × 1000 + 放时收了几盏： true}
func _label(s: BoardSim, path: Array = []) -> bool:
	if _cane_short(s): return false                        # 钓叟的竿不够用了，往下怎么走都赢不了
	if s.finished:
		# 排查用（trace）：量时机的那张图里，赢到头的那条线要是放过技能，把它打出来
		if s.won and _trace and path.size() > 0:
			for p in path:
				if p is String:
					print("      时机线：%s" % " ".join(PackedStringArray(path)))
					break
		return s.won
	_states += 1
	if _states > _cap_now:
		_capped = true
		return false
	var key := _lab_key(s)
	if _lab_win.has(key): return int(_lab_win[key]) == 1
	_lab_win[key] = 0
	var acc := {"win": false}         # 匿名函数按值捕获局部变量：要带回结果，得放在字典里（字典是引用）
	var pairs := {}
	var take := func(c: BoardSim, mine: int, npath: Array = []) -> void:
		# c 是走了一步（跳了一格、或者放了技能）以后的局面。它往下能赢，我就能赢；它往下用过的时机，加上这一步用的，我都记下
		if not _label(c, npath): return
		acc.win = true
		if mine >= 0: pairs[mine] = true
		var ck := _lab_key(c)
		if _lab_pairs.has(ck):
			for p in _lab_pairs[ck]: pairs[p] = true
	if not s.finished:
		for t in s.available():
			# 不往"原来有东西、已经收走了"的格子上落：真人的走法里没有回头踩收过的灯的（那是白扣一步、白清连击），
			# 可搜索会在这些空格之间来回蹦，带不相同的步数，局面多出几百万个。画成空格的（空地、灯荒）照踩
			if _lab_taken.has(t) and not s.things.has(t): continue
			var c := s.clone()
			c.land(t)
			take.call(c, -1, path + ["(%d,%d)" % [t.x, t.y]] if _trace else [])
	if s.skill_active():
		var mine: int = s.skill_uses * 1000 + s.got
		var first: bool = s.skill_picks_left == 0        # 一回挑两下的技能（钓叟、守夜人），头一下才算"第几次放"
		if s.skill_picks_tile():
			for t in _pick_options(s):
				var c := s.clone()
				c.use_skill(t)
				take.call(c, mine if first else -1, path + ["技能→(%d,%d)@%d" % [t.x, t.y, s.got]] if _trace else [])   # 一回挑两下：第二下不算"第几次放"
		elif s.skill_ready():
			var c := s.clone()
			c.use_skill()
			take.call(c, mine, path + ["技能@%d" % s.got] if _trace else [])
	var win: bool = acc.win
	_lab_win[key] = 1 if win else 0
	if win: _lab_pairs[key] = pairs
	return win

## 活路：开头 depth 步的所有走法里，还能赢的占几成。返回 {"total", "alive", "unknown"}（unknown 是搜到上限没算完的）
func _alive(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, budget: int, depth: int) -> Dictionary:
	var acc := {"total": 0, "alive": 0, "unknown": 0}
	_walk(_sim(level, board, r, wind, budget, 0.0, true), depth, acc)
	return acc

func _walk(s: BoardSim, left: int, acc: Dictionary, path: Array = []) -> void:
	if left == 0 or s.finished:
		acc.total += 1
		var verdict := "赢"
		if s.won:
			acc.alive += 1
		elif not s.finished:
			var res := _solve(s, false, _open_cap)
			if res.capped:
				acc.unknown += 1
				verdict = "没算完"
			elif res.won: acc.alive += 1
			else: verdict = "输（%s）" % _why(s)
		else:
			verdict = "输（%s）" % _why(s)
		if _trace: print("      活路：%s → %s" % [" ".join(PackedStringArray(path)), verdict])
		return
	for t in s.available():
		var c := s.clone()
		c.land(t)
		_walk(c, left - 1, acc, path + ["(%d,%d)" % [t.x, t.y]])
	# 角色关：鼓充满了放一下也是一种走法（人手痒）。放错了地方这一回鼓就没了，后面靠它的锁就开不了
	if _walk_skills and s.skill_active() and not s.finished:
		if s.skill_picks_tile():
			var ts: Array = _pick_options(s, false)
			if s.skill == BoardSim.SKILL_POLE:
				# 一篙：跳不到的灯有十几盏，人开头只会想撑最近的那几盏。只算一两盏的话，开头 6 步里在灯之间来回蹦的都算活得下来，
				# 手痒撑错的占不到两成；六盏正好
				ts = _pole_targets(s)
				ts = ts.slice(0, EX_POLE_TRIES)
			for t in ts:
				var c := s.clone()
				c.use_skill(t)
				_walk(c, left - 1, acc, path + ["技能(%d,%d)" % [t.x, t.y]])
		else:
			var c := s.clone()
			c.use_skill()
			_walk(c, left - 1, acc, path + ["技能"])

## 解法写成一行（字符画坐标），好贴回 tools/gen_campaign.py
func _line_text(line: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for t in line:
		if t is String:
			parts.append('"%s"' % t)                        # 技能步："skill:x,y"
		else:
			parts.append('"%d,%d"' % [t.x, t.y])
	return "[" + ", ".join(parts) + "]"


# ---------------------------------------------------------------- 试玩者模型：第一次过关要多久
## 求解器量的是"有没有解、钥匙必不必需"。能玩多久是另一回事：这儿让一个"不背解法、会记路"的试玩者从头打，量它
## 第一回过关用了多久（虚拟时间，中等档）。它的每一步按人的先后次序挑：开了的水车、灯（近的先）、道具和补给格（近的先）、
## 空格（朝还没收的东西走）。栽了（走进死路、眼前一样东西都摸不着、步数用完、规矩没守住）就从头再来：再来时走过的那一段
## 不用想，新走的每一步都要想。两种记性，一慢一快，真真人在两者之间：
##   老实的   把每条死路都走一遍才换方向
##   会省事的 栽了就回到最近一个真岔路（有两样以上的东西可挑，或者只能挑方向踩空格）换下一样，那条岔路里别的走法不再试
## 时间参数都往快里取：真真人多半更慢。真机上也照这套规矩实时打一遍（pad_adapter 的 debug_autoplay 3），核对这个数
const EX_THINK := 4.0          # 新走的每一步想多久
const EX_JUMP := 1.0           # 跳一下、落地
const EX_KNOWN := 2.0          # 重来时走过的那段，每步
const EX_RETRY := 8.0          # 栽一回：看见没过、点重来、关卡重新载入
const EX_START := 8.0          # 一开头看棋盘
const EX_LIMIT := 400000       # 试了这么多步还没过，当它放弃了

## 试玩者在 s 这一步的候选，按人的先后次序排好。人只在显眼的东西里挑：
##   开了的水车；够得着的灯里最近的那个，和跟它差不多近（差不到一格）的；够得着的道具、补给格里最近的那个，和跟它差不多近的；
##   一样都没有，才踩空格，而且只挑一条最短的路（_walk_plan）。再远的灯先不去想：近的拿完它自然就是下一个
const EX_SALIENT := 0.75      # 离最近的那个差不到这么多，算一样显眼
const EX_POLE_TRIES := 6      # 船家少年：量活路的时侯一篙只算最近的几盏灯（对岸的灯有十几盏，人开头只会想撑最近的那几盏）

## seen：这一路上从哪儿都够得着过、却没拿的道具。人不会为了它们踩着空格往回走；从没见过（没够着过）的可以走过去拿
func _human_order(s: BoardSim, seen: Array = []) -> Array:
	var out: Array = []
	var av := s.available()
	var here_items: Array = []
	if s.portal_open() and av.has(s.portal): out.append(s.portal)
	var aiming: Array = []                                                 # 正选到一半：手里还握着一下没放，先想它（走开就算用过了）
	if s.skill_picks_left > 0: aiming = _skill_plans(s, seen)
	var lamps: Array = []
	var items: Array = []
	for t in av:
		if t == s.portal: continue
		elif s.lamp_at(t): lamps.append(t)
		elif _substantive(s, t):
			items.append(t)
			if not s.spring_ready(t): here_items.append(t)
	if lamps.is_empty() and items.is_empty():
		out.append_array(aiming)
		if s.skill_picks_left == 0: out.append_array(_skill_plans(s, seen))   # 技能充满了：先想技能（充能的图标亮着），再想踩空格
		if s.skill == BoardSim.SKILL_POLE: out.append(_WALK_MARK)     # 船家少年：往后是踩空格的方向（一篙会把灯落在身后，踩空格的方向就有回头和往前两种）
		out.append_array(_walk_plans(s, seen))        # 开了的水车已经在 out 里了，别把它弄丢
		return out
	lamps.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return BoardGen.dist(a, s.pos) < BoardGen.dist(b, s.pos))
	items.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return BoardGen.dist(a, s.pos) < BoardGen.dist(b, s.pos))
	if not lamps.is_empty():
		var d0 := BoardGen.dist(lamps[0], s.pos)
		for l in lamps:
			if BoardGen.dist(l, s.pos) <= d0 + EX_SALIENT: out.append(l)
	if not items.is_empty():
		var d1 := BoardGen.dist(items[0], s.pos)
		for it in items:
			if BoardGen.dist(it, s.pos) <= d1 + EX_SALIENT: out.append(it)
	# 近的先；一样近先拿灯；再一样，先拿离别的东西近的
	var best_d := {}
	for t in out:
		var d := 1e9
		for g in _targets_of(s):
			if g != t and BoardGen.dist(t, g) < d: d = BoardGen.dist(t, g)
		best_d[t] = d
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ka := Vector3(BoardGen.dist(a, s.pos), 0.0 if s.lamp_at(a) else 1.0, best_d[a])
		var kb := Vector3(BoardGen.dist(b, s.pos), 0.0 if s.lamp_at(b) else 1.0, best_d[b])
		return ka < kb)
	var merged: Array = aiming                 # 正选到一半的时侯，先把手里那一下放出去，再拿眼前的灯
	merged.append_array(out)
	out = merged
	if EX_CANE_EAGER and s.skill_picks_left == 0 and s.skill == BoardSim.SKILL_CANE and s.skill_ready() and not out.is_empty():
		out.append_array(_skill_plans(s, seen))     # 钓叟：竿满了、场上有走不到的灯，手边的灯拿下就顺手甩一下（排在灯后头）
	if EX_LIGHT_EAGER and s.skill_picks_left == 0 and s.skill == BoardSim.SKILL_LIGHT and s.skill_ready() and not out.is_empty():
		out.append_array(_skill_plans(s, seen))     # 守夜人：充能满了、手边还有灯，也会想想先点一回（排在灯后头）
	out.append(_SEEN_MARK)
	out.append_array(here_items)
	return out

## 技能充满了、眼前又没东西可拿：人会先想技能。选项是 {"skill": 格子}（跳格子的选项是 Vector2i 本身）。
##   挑格子的技能（小鼓手的莲蓬、守夜人的点灯、货郎开担）：放哪儿？人就挑"本来要踩空格走的那一步"那一格——
##     放上去再跳过去，省一步，连击还回到 3。踩空格的路一条都没有（斜跳锁那种），身边够得着的空格挨个试，离要收的东西近的先
##   不挑格子的技能（撒网、钓叟）：就一个选项，原地放
## 没充满、这一关放够了，或者身边没有能放的格子，就没有选项。正选到一半（钓叟、守夜人一回挑两下）的时侯 options 照出，人先想把手里那一下放出去。
## 钓叟：人会想收跳不到、走也走不到的灯——木桩上的、洲上的、水那边的，近的先（头一下挑最近的三盏；第二下木桩上的排前头）；够得着的灯走过去拿就是了
## 人在够得着灯、道具的时侯不会先放技能：先把手边的东西拿了。所以"连击高的时候放就亏"那种坑它踩不着，
## 钓叟例外（EX_CANE_EAGER）：甩竿不占步，竿满了人会边走边甩，排在手边的灯后头。
## 守夜人也例外（EX_LIGHT_EAGER）：充能封顶，满了再收灯那一下白充，人会想到先点一回，排在手边的灯后头；
## 不然"一满就点"那种坑它想不到、也爬不出来。
## 它栽的是"鼓只有一回，放在这儿了，后面那道锁就没得放"（回头找到最近的真岔路换一条）
func _skill_plans(s: BoardSim, seen: Array = []) -> Array:
	var out: Array = []
	if not s.skill_active(): return out
	if not s.skill_picks_tile():
		out.append({"skill": s.pos})
		return out
	if s.skill == BoardSim.SKILL_CANE:
		# 木桩彼此没差别（竿多远都够得着），最近的算一座就够了；一个地方一共只挑最近的三盏（EX_CANE_OPTIONS），三盏里没有该挑的，人就想不到
		# 头一下：近的先；第二下：木桩上的排前头（收过一盏才看出来哪些非得用竿）。距离一样：上头的、左边的先（本地模型一个样）
		var far: Array = _stuck_lamps(s)
		var stumps: Array = []
		var others: Array = []
		for t in far:
			if s.landable(t): others.append(t)
			else: stumps.append(t)
		var near: Array = []
		var stumps_first: bool = s.skill_picks_left > 0
		for group in [[stumps, 1], [others, EX_CANE_OPTIONS - 1]]:
			var pool: Array = group[0]
			pool.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				var ka := Vector3(BoardGen.dist(a, s.pos), a.y, a.x)
				var kb := Vector3(BoardGen.dist(b, s.pos), b.y, b.x)
				return ka < kb)
			near.append_array(pool.slice(0, group[1]))
		near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var ka := Vector3(0.0 if (stumps_first and not s.landable(a)) else 1.0, BoardGen.dist(a, s.pos), a.y * 1000 + a.x)
			var kb := Vector3(0.0 if (stumps_first and not s.landable(b)) else 1.0, BoardGen.dist(b, s.pos), b.y * 1000 + b.x)
			return ka < kb)
		for t in near: out.append({"skill": t})
		return out
	var targets := s.skill_targets()
	if targets.is_empty(): return out
	var chosen: Array = []
	if s.skill == BoardSim.SKILL_POLE:
		# 一篙：跳不到的灯里离自己最近的先试（对岸最近的那盏看着最顺眼），栽了再换远的。
		chosen = _pole_targets(s).slice(0, EX_POLE_OPTIONS)
	else:
		for f in _walk_plans(s, seen):
			if targets.has(f) and not chosen.has(f): chosen.append(f)
	if chosen.is_empty():
		chosen = targets.duplicate()
		var goals := _targets_of(s)
		chosen.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := 1e9
			var db := 1e9
			for g in goals:
				da = minf(da, BoardGen.dist(a, g))
				db = minf(db, BoardGen.dist(b, g))
			return da < db)
	for t in chosen: out.append({"skill": t})
	return out

## 一篙人会撑去的格子：普通一跳跳不到的灯、道具，和开了的水车，离自己近的在前。
## 跳得到的格子普通一跳就到，撑过去白丢一半连击；空格落上去算踩空（扣一步、连击清零），这一套关里没有要这么走的。
## 真规矩里哪一格都能撑（真游戏照旧）；穷举用的模拟器开着 BoardSim.pole_far，同一个限制
func _pole_targets(s: BoardSim) -> Array:
	var hop: Array = s.available()
	var out: Array = []
	for c in s.skill_targets():
		if hop.has(c) or not (s.things.has(c) or c == s.portal): continue
		out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return BoardGen.dist(a, s.pos) < BoardGen.dist(b, s.pos))
	return out

## 试玩者的两个选项是不是同一个（跳格子的选项是 Vector2i，放技能的是 {"skill": 格子}，两种类型不能直接比）
func _opt_same(a, b) -> bool:
	if a is Dictionary or b is Dictionary: return a is Dictionary and b is Dictionary and a.skill == b.skill
	return a == b

## 试玩者的一个选项写成字（跳到哪一格、把技能放到哪一格）
func _opt_name(o) -> String:
	if o is Dictionary: return "技能→(%d,%d)" % [o.skill.x, o.skill.y]
	return "(%d,%d)" % [o.x, o.y]

## 这一步值得专门跳过去（灯、道具、补给格、开了的水车）
func _substantive(s: BoardSim, t: Vector2i) -> bool:
	return s.lamp_at(t) or s.things.has(t) or s.spring_ready(t) or (t == s.portal and s.portal_open())

## 这一步值得朝它走的东西：还亮着的灯、道具、没用过的补给格；水车开了就只有水车
func _targets_of(s: BoardSim) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if s.portal_open():
		targets.append(s.portal)
		return targets
	for c in s.things.keys():
		targets.append(c)
	for c in s.cells:
		if s.spring_ready(c): targets.append(c)
	if targets.is_empty(): targets.append(s.portal)
	return targets

## 踩着空格走的找路：只在格子图上走，不拷贝局面（求解器每搜一个局面都要用它判死活，拷贝太慢）。
## 眼前够得着的空格各算第一步（这一跳用的是现在的连击），之后一步踩一个空格：连击清零以后只能跳到紧挨着的格子；
## 穿着草鞋、或者手里有斗笠（头一下不清连击）的，按现在的连击能跳多远走；有风的档把顺风多跳的那一半也算上——宁可多算。
## 每个目标要踩几个空格才摸到、第一步踩哪块。limit 是最多踩几个空格。别的灯、道具不路过（只朝目标走）。
## 这是往宽松里算的（步数花不花得起、脆格碎没碎都不管）：说"走不到"就是真走不到，说"走得到"未必花得起步数
var _ring_cache: Dictionary = {}     # 能跳多远（乘 100 取整）→ 这个范围内所有的偏移

func _walk_static(s: BoardSim, targets: Array, limit: int, use_back := true) -> Dictionary:
	var want := {}
	for g in targets: want[g] = true
	if want.is_empty(): return {}
	var starts: Array = []
	for t in s.available():
		if not _substantive(s, t) and (use_back or BoardGen.dist(t, s.pos) <= 1.5): starts.append(t)     # use_back 为假时离得远的那格（刚撑过篙的起脚格）不算一步
	# 刚离开的那一格游戏里总能跳回去
	if use_back and s.back.x > -90 and s.cells.has(s.back) and s.cells[s.back] != BoardGen.BLOCKED and not s.broken.has(s.back) \
			and s.back != s.pos and not s.things.has(s.back) and not s.spring_ready(s.back) and not starts.has(s.back):
		starts.append(s.back)
	if starts.is_empty(): return {}
	starts.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return BoardGen.dist(a, s.pos) < BoardGen.dist(b, s.pos))
	var step_reach: float = BoardGen.reach_of(0.0, s.shoe, 0.0, s.rp)
	# 穿着草鞋、手里有斗笠，或者水车开了以后随便走的档：踩空格连击不掉，按现在的连击算
	if s.keep_combo or s.shields > 0 or (s.portal_open() and s.portal_free):
		step_reach = maxf(step_reach, BoardGen.reach_of(s.combo, s.shoe, 0.0, s.rp))
	step_reach += maxf(s.wind_bonus, s.wind_penalty)
	var rk := int(round(step_reach * 100.0))
	if not _ring_cache.has(rk): _ring_cache[rk] = BoardSim._ring(step_reach)
	var ring: Array = _ring_cache[rk]
	var out := {}
	var queue: Array = []
	var seen := {}
	for f in starts:
		seen[f] = true
		queue.append([f, f, 1])
	var head := 0
	while head < queue.size():
		var it: Array = queue[head]
		head += 1
		var u: Vector2i = it[0]
		var st: int = it[2]
		for off in ring:
			var v: Vector2i = u + off
			if v == s.pos or not s.cells.has(v) or s.cells[v] == BoardGen.BLOCKED or s.broken.has(v): continue
			if want.has(v):
				out[v] = [it[1], st]
				want.erase(v)
				if want.is_empty(): return out
				continue
			if _substantive(s, v) or v == s.portal: continue
			if st >= limit or seen.has(v): continue
			seen[v] = true
			queue.append([v, it[1], st + 1])
	return out

## 眼前一样东西都够不着：踩着空格走。通往不同目标的第一步各算一个选项（最多三步，路短的先，一样长离得近的先），
## 走错了人才会换一条。哪都走不到返回空
func _walk_plans(s: BoardSim, seen: Array = []) -> Array:
	var targets: Array = []
	for c in s.things.keys():
		if s.lamp_at(c): targets.append(c)
		elif not seen.has(c): targets.append(c)
	for c in s.cells:
		if s.spring_ready(c): targets.append(c)
	if s.portal_open(): targets.append(s.portal)
	var limit: int = s.moves + (1 if s.shields > 0 else 0) + 2      # 步数花得起的空格数（斗笠挡头一下；补给格能加步，放宽两格）
	# 船家少年：刚撑过篙，起脚那格离得老远，人不会把它当成"踩一步空格就回去"。算进去的话试玩者会撑过去、跳回来、再撑过去，来回个没完
	var m := _walk_static(s, targets, limit, s.skill != BoardSim.SKILL_POLE)
	var best: Dictionary = {}           # 第一步 → [走几个空格, 离主角多远]
	for g in m:
		var f: Vector2i = m[g][0]
		if not best.has(f) or int(m[g][1]) < int(best[f][0]):
			best[f] = [int(m[g][1]), BoardGen.dist(f, s.pos)]
	var out: Array = best.keys()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if best[a][0] != best[b][0]: return best[a][0] < best[b][0]
		return best[a][1] < best[b][1])
	return out.slice(0, 3)

## 这个岔路还没试的走法里，有没有能加步数的（食盒、没用过的补给格）
func _has_more_moves(n: Dictionary) -> bool:
	for o in n.opts.slice(n.next, n.opts.size()):
		if o is Dictionary: continue
		if n.sim.things.get(o, -1) == BoardGen.Thing.BOX or n.sim.spring_ready(o): return true
	return false

## 这一回为什么栽（一行）
func _ex_why(s: BoardSim) -> String:
	if s.drum_lost: return "更鼓响了"
	if s.shadow_lost: return "被影子追上了"
	if s.moves <= 0: return "步数用完"
	if s.available().is_empty(): return "没处可去"
	return "眼前的东西都够不着（连击 %.0f，步数 %d）" % [s.combo, s.moves]

## 死局面：眼前一样东西都够不着，踩着空格一路走也摸不到任何东西（灯、道具、补给格、开了的水车）。
## 从这种局面往下不管怎么走都收不到东西，所以搜解法的时侯可以直接剪掉。
## 这是往宽松里算的（见 _walk_static）：说走不到就是真走不到。更鼓和影子没算：它们只会让局面更糟，不会把死局面变活。
## 技能算在内：技能充满了就是"手里还握着一样东西"，能放就不算死（撒网、钓竿满了就能放；挑格子的得有格子可放）。
## 不算的话，"站在缺口前、莲蓬一放就过去"的局面会被当成死的剪掉——技能是钥匙这件事就永远验不出来
func _dead(s: BoardSim) -> bool:
	var av := s.available()
	for t in av:
		if _substantive(s, t): return false
	if s.portal_open() and av.has(s.portal): return false
	if s.skill_active() and (not s.skill_picks_tile() or not s.skill_targets().is_empty()) and not _cane_short(s): return false
	return _walk_static(s, _targets_of(s), 999).is_empty() or _cane_short(s)

## 钓叟会想拿竿收的灯：这会儿跳不到、踩着空格走也走不到的（木桩上的、洲上的、水那边的）。
## 够得着的、走得到的灯，人走过去拿就是了，拿竿收不占便宜（灯落上去本来就不扣步）
func _stuck_lamps(s: BoardSim) -> Array:
	var av: Array = s.available()
	var walk := _walk_static(s, s.skill_targets(), 999)
	var out: Array = []
	for t in s.skill_targets():
		if not av.has(t) and not walk.has(t): out.append(t)
	return out

## 钓叟的竿不够用了：剩下的木桩上的灯（只有竿收得走），比往后还能挑的几下还多。这是往多了算的（往后的灯都当能收到手），
## 说不够就真不够
func _cane_short(s: BoardSim) -> bool:
	if s.skill != BoardSim.SKILL_CANE: return false
	var stumps := 0
	var land := 0
	for c in s.things:
		if not s.lamp_at(c): continue
		if s.landable(c): land += 1
		else: stumps += 1
	if stumps == 0: return false
	var now := 0
	if s.skill_picks_left > 0: now = s.skill_picks_left
	elif s.skill_ready(): now = s.skill_picks_total
	var later: int = s.skill_picks_total * ((s.skill_charges + land) / s.skill_cost)
	return stumps > now + later

## 穷举（找解法、量时机、量活路）的时侯挑格子的技能能对哪些格子放。两条限制，都是为了搜得完，而且不漏解：
## 钓叟只挑走也走不到的灯（_stuck_lamps）——够得着的灯走过去拿就是了，拿竿收不占便宜；
## 一回挑两下的（钓叟、守夜人），第二下只挑排在头一下后面的格子——两下不分先后，反过来是同一个局面；
## 木桩上的灯彼此没差别（竿多远都够得着，人反正跳不到）：穷举时只认排在最前的那一座（same=false 时全都算——
## 量活路要数人真会走的每一条路，挑哪一座木桩在人眼里是两回事）
func _pick_options(s: BoardSim, same := true) -> Array:
	var ts: Array = s.skill_targets()
	if s.skill == BoardSim.SKILL_CANE:
		# 走也走不到的灯里，木桩上的灯彼此没差别（竿多远都够得着，人反正跳不到）：只留排在最前的那一座，
		# 不然六座木桩两两配对，每撒一回局面就多出十几份
		var far: Array = _stuck_lamps(s)
		var stumps: Array = []
		for t in far:
			if not s.landable(t): stumps.append(t)
		stumps.sort()
		ts = []
		for t in far:
			if s.landable(t): ts.append(t)
		if not stumps.is_empty():
			if same: ts.append(stumps[0])
			else: ts.append_array(stumps)
	if s.skill_picks_left > 0 and s.skill_last_pick.x > -90:
		var out: Array = []
		for t in ts:
			if t > s.skill_last_pick: out.append(t)
		return out
	return ts

## 没处可去：走进死路、步数用完，或者眼前一样东西都够不着、踩着空格也走不到（人看得出没戏，不会把步数踩完才认）
func _hopeless(s: BoardSim) -> bool:
	if _cane_short(s): return true                    # 钓叟：剩下的木桩比往后还能挑的几下还多，这盘输了，人看得出来
	for o in _human_order(s):
		if not (o is String): return false          # 记号（@walk、@seen）不算选项
	return true


const _SEEN_MARK := "@seen"      # _human_order 的返回里，它后面跟着的是"这一步够得着、没拿的道具"（给候选排序用，不是格子）
const _WALK_MARK := "@walk"      # 同上，它后面跟着的是"踩空格的方向"（船家少年才有）
const EX_CANE_OPTIONS := 3        # 钓叟：一个地方甩竿只挑走也走不到的灯里最近的三盏（全试的话几十盏灯两两配对，几万种）
const EX_CANE_EAGER := true       # 钓叟：竿满了、手边还有灯，先拿灯、再想甩竿（甩竿不占步，人会边走边甩；憋着不甩白充的坑它才踩得着、也才爬得出来）
const EX_LIGHT_EAGER := true      # 守夜人：充能满了、手边还有灯，先拿灯、再想点一回（排在灯后头；满了再收灯白充的坑它才踩得着、也爬得出来）
const EX_WALK_TRIES := 2         # 船家少年：一个地方踩空格的方向最多想这两个。人过灯荒是一路走过去的，不会在空格之间来回蹦着试
const EX_POLE_OPTIONS := 2       # 船家少年：一个地方一篙的落点最多想最近这两个（对岸最近的那盏看着最顺眼）。跳不到的灯有十几盏，全试的话
                                # 每到一处都从头试一遍回不去的落点，几万回。画关的时候把该撑的那一盏放在最近的两盏里

func _ex_node(s: BoardSim, seen: Array = []) -> Dictionary:
	var raw := _human_order(s, seen)
	var opts: Array = []
	var now_seen: Array = seen.duplicate()
	var walking := false
	var walks := 0
	var solid := 0              # 不是踩空格的选项：灯、道具、技能
	for o in raw:
		if o is String:
			if o == _WALK_MARK:
				walking = true
				continue
			break
		if walking:
			walks += 1
			if walks > EX_WALK_TRIES: continue
		else:
			solid += 1
		opts.append(o)
	var k := -1
	for i in raw.size():
		if raw[i] is String: k = i
	if k >= 0:
		for o in raw.slice(k + 1, raw.size()):
			if not now_seen.has(o): now_seen.append(o)
	# 真岔路：有两样以上的东西可挑，或者只能挑方向踩空格。
	# 船家少年例外：一篙会把灯落在身后，灯荒上"回头收"和"往前走"两种方向各有各的一串走法，一格格都当岔路，来回蹦的走法有几万种。
	# 只有踩空格的方向就不算岔路——栽了回到上一个真岔路（那儿还有别的落点可挑）
	var real := opts.size() >= 2 and (solid >= 1 or s.skill != BoardSim.SKILL_POLE)
	return {"sim": s, "opts": opts, "next": 0, "real": real, "seen": now_seen}

## 让试玩者打一关。smart 为真它会省事。返回 found（过没过）、attempts（栽了几回才过）、time（秒）、hops（最后那一回的步数）、why
func _explore(level: LevelResource, board: Dictionary, r: Ruleset, wind: Vector2i, budget: int, smart: bool) -> Dictionary:
	var nodes: Array = [_ex_node(_sim(level, board, r, wind, budget, EX_THINK, true), [])]
	var attempts := 0
	var t := EX_START
	var known := 0            # 这一会儿里从头走过来的步数（以前走过的，不用想）
	var fresh := 0            # 这一会儿里新走的步数（每步都要想）
	var path: Array = []      # 这一会儿走过的格子（排查用）
	var descend := false      # 正在同一会儿里往下走
	var guard := 0
	while true:
		guard += 1
		if guard > EX_LIMIT:
			return {"found": false, "attempts": attempts, "time": t, "hops": 0, "why": "试了 %d 步还没过，当它放弃了" % guard}
		var top: Dictionary = nodes.back()
		if top.next >= top.opts.size():
			nodes.pop_back()
			descend = false
			if nodes.is_empty():
				return {"found": false, "attempts": attempts, "time": t, "hops": 0, "why": "它看得出的走法都试过了还没过（解法里有它看不见的走法）"}
			continue
		if not descend:
			known = nodes.size() - 1
			fresh = 0
		var cell = top.opts[top.next]          # Vector2i：跳到那一格；{"skill": 格子}：把技能放到那一格（不挑格子的记的是站的那一格）
		top.next += 1
		fresh += 1
		var c: BoardSim = top.sim.clone()
		if cell is Dictionary:
			c.use_skill(cell.skill)
		else:
			c.land(cell)
		path.append(cell)
		if _ex_trace:
			var opts := ""
			for o in top.opts.slice(top.next - 1, mini(top.next + 2, top.opts.size())):
				opts += "%s%s " % [_opt_name(o), "*" if _opt_same(o, cell) else ""]
			print("         (%d,%d)[连击 %.0f 步 %d] → %s  候选 %s" % [top.sim.pos.x, top.sim.pos.y, top.sim.combo, top.sim.moves, _opt_name(cell), opts])
		if c.finished and c.won:
			attempts += 1
			t += known * EX_KNOWN + fresh * (EX_THINK + EX_JUMP)
			if _ex_trace: print("      第 %d 回：过关，%d 步（走过 %d、新走 %d）" % [attempts, path.size(), known, fresh])
			return {"found": true, "attempts": attempts, "time": t, "hops": known + fresh, "why": ""}
		if c.finished or _hopeless(c):
			attempts += 1
			t += EX_RETRY + known * EX_KNOWN + fresh * (EX_THINK + EX_JUMP)
			if _ex_trace:
				var tail := ""
				for v in path.slice(maxi(path.size() - _ex_tail, 0), path.size()):
					tail += _opt_name(v) + " "
				print("      第 %d 回：栽了，%d 步（走过 %d、新走 %d），%s；在 (%d,%d)；路线 %s" % [attempts, path.size(), known, fresh, _ex_why(c),
					c.pos.x, c.pos.y, tail])
			path.clear()
			if smart:
				# 回到最近一个还有得挑的真岔路：它上面那些、和挑完了的那些，都不再走。
				# 栽在步数上（步数用完了）就不一样：人知道是步数不够，回头去找还没拿的食盒、没踩的补给格
				var short := c.moves <= 0
				if short:
					# 先看这一路走来有没有还没拿的食盒、没踩的补给格：有就回到那儿；没有就当普通的岔路问题
					var k := nodes.size() - 1
					var found := false
					while k >= 0:
						var n: Dictionary = nodes[k]
						if n.real and n.next < n.opts.size() and _has_more_moves(n):
							found = true
							break
						k -= 1
					if not found: short = false
				while nodes.size() > 1:
					var n: Dictionary = nodes.back()
					if n.real and n.next < n.opts.size() and (not short or _has_more_moves(n)): break
					nodes.pop_back()
				if _ex_trace and not nodes.is_empty():
					var n: Dictionary = nodes.back()
					var left := ""
					for o in n.opts.slice(n.next, n.opts.size()): left += _opt_name(o) + " "
					print("         ↩ 回到 (%d,%d)[连击 %.0f 步 %d]，还剩 %s" % [n.sim.pos.x, n.sim.pos.y, n.sim.combo, n.sim.moves, left])
			descend = false
			continue
		nodes.append(_ex_node(c, top.seen))
		descend = true
	return {"found": false, "attempts": attempts, "time": t, "hops": 0, "why": "走不到这儿"}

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
	var solved_by_paste := false
	var tier_line: Array = []              # 这一档自己搜出来的解法（贴的那条在这一档走不通的时侯打出来对照）
	var tier_skills: Array = []           # 那条解法里哪几步是放技能
	if easy and not level.solution.is_empty():
		# 简单档跳得远、步数多，局面最多，穷举最费时间：贴了解法就照着走一遍，走得通就是解得出（别的档走得通的它都走得通）
		var s0 := _sim(level, board, r, wind, budget, 0.0, true)
		var out0: Dictionary = s0.replay(level.solution, 500, level.skill_steps)
		if not out0.won:
			fail(tag + "：贴的解法走不通：%s" % _why(s0))
			return
		solved_by_paste = true
		print("   解得出（贴的解法 %d 步照着走了一遍；简单档不穷举）" % level.solution.size())
	elif not normal and not level.solution.is_empty():
		# 困难、非常困难：贴的解法（中等档搜出来的最省步数的那一条）带着规矩走一遍，走得通就是解得出，不用再搜一遍
		#（大关搜一遍要把几百万个局面过手）。走不通才往下重新搜，搜出来的那条留给"换一条这一档自己的解法"用
		var s0 := _sim(level, board, r, wind, budget, _think, true)
		var out0: Dictionary = s0.replay(level.solution, 500, level.skill_steps)
		if out0.won:
			solved_by_paste = true
			print("   解得出（贴的解法 %d 步照着走了一遍%s）" % [level.solution.size(), "；带着规矩、每步想 %.0f 秒" % _think if rules_now else ""])
	var least := -3                 # 最少带几步进关才过得去（中等档量；-3 还没量）
	if not solved_by_paste:
		var res := _solve(_sim(level, board, r, wind, budget, 0.0), false, _cap)
		if res.capped:
			fail(tag + "：搜了 %d 个局面还没搜完，解没解出不知道" % res.states)
			return
		if not res.won:
			fail(tag + "：解不出（搜遍了 %d 个局面）" % res.states)
			return
		var line: Array = res.line
		tier_line = line
		tier_skills = res.skills
		print("   解得出（%d 步）" % line.size())
		if normal:
			# 贴回关卡的那一条取最省步数的：困难、非常困难档步数少 1，宽裕的走法到那儿就不够踩了，最省的每一档都走得通
			least = _min_moves(level, board, r, wind, budget)
			if least == -2:
				fail(tag + "：最少带几步才过得去，搜到上限没算完")
			elif least < 0:
				fail(tag + "：一步都不带也过得去？")
			else:
				var tight := _solve(_sim(level, board, r, wind, least, 0.0), false, _cap)
				if tight.capped:
					fail(tag + "：按最省步数搜解法，搜了 %d 个局面还没搜完" % tight.states)
				elif not tight.won:
					fail(tag + "：带着最省的 %d 步反倒解不出，模拟器和搜索对不上" % least)
				else:
					res = tight
					line = tight.line
					tier_line = line
					tier_skills = tight.skills
			if _ascii:
				for l in BoardGen.drawn_ascii(board).split("\n"): print("      | " + l)
			print("   解法（贴回 tools/gen_campaign.py）：solution %s%s" % [_line_text(line),
				"  skill_steps %s" % str(res.skills) if not res.skills.is_empty() else ""])
		# 带着规矩（更鼓、追影、夜巡）走一遍：每步想 think 秒要过得去
		if rules_now:
			var again := _sim(level, board, r, wind, budget, _think, true)
			var out: Dictionary = again.replay(line, 500, res.skills)
			if not out.won: fail(tag + "：解法每步想 %.0f 秒就走不通：%s" % [_think, _why(again)])
			if twisted and not easy:
				# 规矩关：想得慢一倍要过不去，规矩才真的在难为人（简单档的更鼓本来就宽 1.6 倍，不查）
				var slow := _sim(level, board, r, wind, budget, _think * 2.0, true)
				var out2: Dictionary = slow.replay(line, 500, res.skills)
				if out2.won: fail(tag + "：解法每步想 %.0f 秒也过得去，更鼓/影子没在难为人，把规矩收紧一点" % (_think * 2.0))
				else: print("   规矩：每步想 %.0f 秒过得去，想 %.0f 秒过不去（%s）" % [_think, _think * 2.0, _why(slow)])
	# 2. 步数余量、5. 活路：只量中等；规矩关不量活路
	var ch: Dictionary = CHAPTER.get(level.chapter, {"alive_min": 0.0, "alive_max": 1.0, "bots": 0, "slack": 0})
	if normal:
		if least == -3:
			least = _min_moves(level, board, r, wind, budget)
			if least == -2:
				fail(tag + "：最少带几步才过得去，搜到上限没算完")
			elif least < 0:
				fail(tag + "：一步都不带也过得去？")
		if least >= 0:
			var slack := budget - least
			print("   步数：关卡给 %d，最省的走法要带 %d，余 %d（这一章要 %d）" % [budget, least, slack, int(ch.slack)])
			if slack < int(ch.slack): fail(tag + "：步数余 %d，比这一章要的 %d 少" % [slack, int(ch.slack)])
			elif slack > int(ch.slack) + 1: warn(tag + "：步数余 %d，比这一章要的 %d 多过 1 步，偏松" % [slack, int(ch.slack)])
	# 3. 钥匙必需：拿掉一件就无解（简单档跳得远、步数多，拿掉也过得去的只提醒）
	var optional: Array[String] = []
	var unknown: Array[String] = []         # 拿掉哪几件的时侯搜到上限没算完
	# 技能也是一把钥匙（角色关）：拿掉它——整关一次都不让放——必须无解。
	# 只在这一关真是给这个角色画的时侯查（守夜人跑通用的关，技能本来就可有可无，不算）
	var checks: Array = []                   # [名字, 要拿掉的东西]；东西是 null 就是拿掉技能
	for c in board.things:
		var kind: int = board.things[c]
		if not BoardGen.LAMP_THINGS.has(kind): checks.append(["%s(%d,%d)" % [THING_NAMES[kind], c.x, c.y], c])
	if not _character.is_empty() and level.for_character == _char_name and level.puzzle:
		checks.append(["技能", null])
	if not easy:                              # 简单档本来只提醒：它跳得远、局面最多，穷举最费时间，不查
		for check in checks:
			var what: String = check[0]
			var bare := _sim(level, board, r, wind, budget, 0.0)
			if check[1] == null: bare.skill = BoardSim.SKILL_NONE
			else: bare.things.erase(check[1])
			var a := _solve(bare, false, _cap)
			if a.capped:
				unknown.append(what)
				print("      拿掉 %s：搜了 %d 个局面还没搜完" % [what, a.states])
			elif a.won:
				optional.append(what)
				print("      不靠 %s 的走法：%s" % [what, _line_text(a.line)])
	else:
		print("   钥匙：简单档不查（跳得远、步数多，有的锁本来就该松）")
	if unknown:
		fail(tag + "：拿掉 %s 以后有没有解，搜到上限没算出来（关卡太大，减几样东西或者把 cap 调大）" % "、".join(unknown))
	elif easy and not optional.is_empty():
		warn(tag + "：简单档（多跳 0.7 格、手里四盏灯、步数多 2）拿掉这些也过得去：%s" % "、".join(optional))      # 搜到上限的时侯才会有这一句
	elif not optional.is_empty():
		fail(tag + "：这些道具不是必需的，不放手里的灯、拿掉它也过得去：%s" % "、".join(optional))
	else:
		print("   钥匙：%d 件都得有（拿掉任何一件就无解）%s" % [items.size(), "，技能也得有（一次都不放就无解）" if checks.size() > items.size() else ""])
	# 3b. 时机（角色关，中等量）：技能是玩家主动放的，不是走到哪一步自动触发的——所以"什么时候放"得不止一种。
	#     量法：把整张图走一遍（_label），数"第几次放"各有几种"放的那时已经收了几盏灯"能通关。
	#     取得最多的那一次不到要求就是「走到这儿必须按 A」：两次都得放、可每次只有一个时机的，一样不是主动放
	if normal and not _character.is_empty() and level.for_character == _char_name and level.puzzle:
		var s0 := _sim(level, board, r, wind, budget, 0.0)
		var k0 := _lab_key(s0)
		_lab_taken.clear()
		for c in s0.things:
			_lab_taken[c] = true
		_lab_win.clear()
		_lab_pairs.clear()
		_states = 0
		_cap_now = _cap
		_capped = false
		var win0 := _label(s0)
		var ways := int(ch.skill_ways) if ch.has("skill_ways") else 2
		if _capped:
			fail(tag + "：量时机要把整张图走一遍，搜了 %d 个局面还没走完（关卡太大，把 cap 调大）" % _states)
		elif not win0:
			# 钥匙必需那一步已经报过"一次都不放也过得去"；到这儿说明放了技能反而过不去，也报一声
			fail(tag + "：放了技能反倒过不去（不限时机时解得出），模拟器和搜索对不上")
		else:
			var by_use: Dictionary = {}             # 第几次放（从 0 数）→ 这一次在收了几盏灯时放能通关
			if _lab_pairs.has(k0):
				for p in _lab_pairs[k0]:
					var j := int(p) / 1000
					if not by_use.has(j): by_use[j] = []
					by_use[j].append(int(p) % 1000)
			var best := 0
			var parts: Array[String] = []
			var j := 0
			while by_use.has(j):
				by_use[j].sort()
				best = maxi(best, by_use[j].size())
				var got_txt: Array[String] = []
				for k in by_use[j]: got_txt.append(str(k))
				parts.append("第 %d 次放 %d 种（收 %s 盏灯时）" % [j + 1, by_use[j].size(), "、".join(got_txt)])
				j += 1
			if by_use.is_empty():
				fail(tag + "：整张图走了一遍，能赢的走法里一次技能都没放——技能不是必需的")
			elif best < ways:
				fail(tag + "：技能最多只有 %d 种时机（%s），这一章要 %d 种——只有一种就是「走到这儿必须按 A」，不是主动放" % [best, "；".join(parts), ways])
			else:
				print("   时机：%s（整张图 %d 个局面）" % ["；".join(parts), _states])
	# 4. 对手：按章要求前几台必须输（简单档不要求；带规矩的关也一样要输）
	var lost: Array[String] = []
	var won: Array[String] = []
	for b in 3:
		var s := _sim(level, board, r, wind, budget, _think, true)
		s.bot = b
		var out: Dictionary = s.run()
		if out.won: won.append(BOT_NAMES[b])
		else: lost.append(BOT_NAMES[b])
	print("   对手：输 %s；赢 %s" % ["、".join(lost) if not lost.is_empty() else "无", "、".join(won) if not won.is_empty() else "无"])
	if not easy:
		for b in int(ch.bots) + 1:
			if won.has(BOT_NAMES[b]): fail(tag + "：第 %d 台对手（%s）赢了，这一章要求它输" % [b + 1, BOT_NAMES[b]])
	if normal and not twisted and int(ch.get("fails_min", 0)) == 0:
		# 角色关量开头 6 步：鼓要收满 5 盏灯才响，头一道锁多在第 6 步前后，只量 3 步看不见那个坑。
		# （量 8 步不行：来回蹦跳踩空格扣的步数会把数压到零，量出来的全是步数松紧，不是坑）
		var mine := not _character.is_empty() and level.for_character == _char_name
		var depth := 6 if mine else _depth
		_walk_skills = mine
		var a := _alive(level, board, r, wind, budget, depth)
		_walk_skills = false
		var frac := float(a.alive) / maxf(float(a.total), 1.0)
		print("   活路：开头 %d 步 %d 种走法，还能赢的 %d 种（%.0f%%）%s" % [depth, a.total, a.alive, frac * 100.0,
			"，%d 种没算完" % a.unknown if a.unknown > 0 else ""])
		if a.unknown > 0: fail(tag + "：活路有 %d 种走法搜到上限没算完" % a.unknown)
		elif frac < float(ch.alive_min) - 0.001: fail(tag + "：活路 %.0f%%，比这一章的下限 %.0f%% 还窄" % [frac * 100.0, float(ch.alive_min) * 100.0])
		elif frac > float(ch.alive_max) + 0.001: fail(tag + "：活路 %.0f%%，比这一章的上限 %.0f%% 还宽，不够考脑子" % [frac * 100.0, float(ch.alive_max) * 100.0])
	# 6. 贴的解法
	if level.solution.is_empty():
		fail(tag + "：关卡里还没贴解法（把上面那行 solution 贴回 tools/gen_campaign.py，重新生成）")
		return
	# 7. 试玩者：不背解法从头打，第一回过关要多久（只量中等）
	if normal and _model:
		var smart: Dictionary = _explore(level, board, r, wind, budget, true)
		var plain: Dictionary = _explore(level, board, r, wind, budget, false)
		var why: String = ""
		if not smart.found or not plain.found:
			why = "；" + (smart.why if not smart.found else plain.why)
			fail(tag + "：试玩者打不过：%s" % why)
		else:
			_t_smart += float(smart.time)
			_t_plain += float(plain.time)
			_t_levels += 1
			# 大关的门槛：至少栽几回、至少玩多久
			var fails := int(smart.attempts) - 1
			if int(ch.get("fails_min", 0)) > 0:
				if fails < int(ch.fails_min): fail(tag + "：试玩者只栽 %d 回，这一章要求至少 %d 回（坑不够）" % [fails, int(ch.fails_min)])
				if float(smart.time) < float(ch.time_min): fail(tag + "：试玩者 %.0f 秒就过了，这一章要求至少 %.0f 秒（%d 分）" % [float(smart.time), float(ch.time_min), int(ch.time_min) / 60])
		print("   试玩者：会省事的栽 %d 回、%d 分 %.0d 秒；老实的栽 %d 回、%d 分 %.0d 秒%s" % [int(smart.attempts) - 1, int(smart.time) / 60,
			int(smart.time) % 60, int(plain.attempts) - 1, int(plain.time) / 60, int(plain.time) % 60, why])
	var s := _sim(level, board, r, wind, budget, _think, true)
	s.trace = _rtrace
	var out: Dictionary = s.replay(level.solution, 500, level.skill_steps)
	if out.won:
		print("   贴的解法：%d 步，走得通%s" % [level.solution.size(), "（带着规矩、每步想 %.0f 秒）" % _think if rules_now else ""])
	else:
		fail(tag + "：关卡里贴的解法走不通：%s" % _why(s))
		# 别的档搜出来的解法会靠这一档没有的宽限（比如水车开了以后踩空不花步数）：把它打出来，好挑一条四档都走得通的贴回去
		if not tier_line.is_empty(): print("      这一档自己搜出来的一条走法：solution %s  skill_steps %s" % [_line_text(tier_line), str(tier_skills)])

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
