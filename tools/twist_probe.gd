extends SceneTree
## 给"换了样子、带着规矩"的关卡把关。不开游戏，纯逻辑：
##   godot --headless --path <工程目录> --script res://tools/twist_probe.gd -- [runs=40] [from=13] [tiers=easy,normal,hard,extreme] [paces=2,4,6,8] [ascii=0]
##   （tools/playtest/agent.sh a7 twists [局数] [从第几关] [档，逗号隔开]）
##
## 摆法和游戏里是同一套代码（BoardGen.deal_board：按难度的规矩改摆法、带风向、岔路的图每条道各摆一条），
## 机器人也是同一个（BoardSim），关卡自己的规矩（LevelResource.twists）按 scripts/twists/ 里每一条的 apply_sim 设进去。
##
## 从第 from 关起，每一关、每一档量四样：
##   1. 摆不摆得出：游戏里真正摆的那一局（种子、风和游戏里一样），再随机摆 runs 回
##   2. 照着路线走（一步不错的玩家）：按"每步想几秒"（paces）各走一遍。摆出来的局在这条规矩下也得有解
##   3. 随手玩（贪心的机器人）：按"每步想几秒"各打 runs 局（每局现摆），报过关率、平均几步、踩空几次
##   4. 岔路的图：每条道各是不是都摆上了东西
## 更鼓、追影这类规矩只对想得慢的人起作用，所以要看 paces 那一排数怎么变。
## 用的是默认角色（守夜人）的数：5 步（加减这一档的 moves_add），连击为 0 时跳 1.1 格、每点连击加 0.2 格。它不用主动技能。
## 退出码：每一关都摆得出（随机摆的那几回摆不出来不超过 2%），照路线走的、每步想 paces 里最短的那个时间，每一档都过得了；
## 简单档随手玩的、每步想 paces 里第二个那么久，也要有八成过得去。都满足是 0，否则是 1

var _runs := 40
var _from := 1
var _paces: Array = [2.0, 4.0, 6.0, 8.0]
var _want: PackedStringArray = PackedStringArray()
var _ascii := false
var _trace_on := false                   # 把随手玩的机器人头两回没守住的局一步一步打出来
var _seed := 20261127
var _fail := 0
var _levels: Array = []
var _tiers: Array = []

func _init() -> void:
	_read_args()
	_levels = LevelResource.load_campaign()
	_tiers = _load_rulesets()
	if _levels.is_empty():
		print("FAIL 读不到 resources/campaign/ 里的关卡")
		quit(1)
		return
	print("关卡把关：第 %d 到 %d 关，每一档随手玩 %d 局；每步想 %s 秒各量一遍" % [_from, _levels.size(), _runs, _pace_names()])
	for r in _tiers:
		_probe_tier(r)
	print("RESULT failures=%d" % _fail)
	quit(1 if _fail > 0 else 0)

func fail(msg: String) -> void:
	_fail += 1
	print("FAIL " + msg)

func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() != 2: continue
		match kv[0]:
			"runs": _runs = maxi(int(kv[1]), 5)
			"from": _from = maxi(int(kv[1]), 1)
			"tiers": _want = kv[1].split(",")
			"paces":
				_paces = []
				for p in kv[1].split(","):
					_paces.append(maxf(float(p), 0.0))
			"ascii": _ascii = kv[1] == "1"
			"trace": _trace_on = kv[1] == "1"
			"seed": _seed = int(kv[1])

func _pace_names() -> String:
	var out: Array[String] = []
	for p in _paces: out.append(("%.1f" % float(p)).trim_suffix(".0"))
	return "/".join(out)

## resources/rulesets/ 里要量的那几档（按文件名排，也就是由易到难）
func _load_rulesets() -> Array:
	var out: Array = []
	var names: Array[String] = []
	var dir := DirAccess.open("res://resources/rulesets")
	if dir:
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

func _moves(r: Ruleset) -> int:
	return maxi(5 + r.moves_add, 1)

func _seed_of(i: int) -> int:
	var level: LevelResource = _levels[i]
	return level.deal_seed if level.deal_seed != 0 else 7000 + i * 37

# ---------------------------------------------------------------- 摆一局、打一局

## 按这一档的规矩给第 i 关摆一局（和游戏里一个算法）。摆不出来返回 {"dealt": false, "why": …}
func _deal(r: Ruleset, i: int, deal_seed: int, last_wind: Vector2i, avoid: Vector2i) -> Dictionary:
	var level: LevelResource = _levels[i]
	var board := BoardGen.parse_map(level.map)
	var n := maxi(1, int(round(level.fish_before_end_portal * r.lamp_scale)))
	var base: Dictionary = BoardGen.campaign_opt(i, n)
	base.reach = _reach_for(r)
	var picked := BoardGen.deal_board(board, base, level.lanes, level.lanes_by_column, r, deal_seed, last_wind, avoid, not level.twists.is_empty())
	if picked.deal.is_empty():
		return {"dealt": false, "why": BoardGen.last_fail, "wind": picked.wind, "wind_tried": picked.wind_tried}
	var rng := RandomNumberGenerator.new()
	rng.seed = deal_seed
	# 和游戏里一样：先摆出路线，再在路线以外增减补给格
	var cells: Dictionary = (board.cells as Dictionary).duplicate()
	BoardGen.adjust_springs(cells, board.start, board.portal, r.spring_add, picked.deal.route, rng)
	return {"dealt": true, "board": {"cells": cells, "portal": board.portal, "start": board.start}, "deal": picked.deal,
		"extras": picked.extras, "lamps": picked.lamps, "wind": picked.wind, "wind_tried": picked.wind_tried,
		"initial_wind": BoardGen.level_initial_wind(deal_seed, last_wind) if r.wind else Vector2i.ZERO}

## 用摆好的一局开一个机器人。twist_think 是"每步想几秒"，只用在没有 twist 的时侯传 0 也行
func _sim(r: Ruleset, res: Dictionary, think: float) -> BoardSim:
	var level: LevelResource = _levels[_current]
	var sim := BoardSim.from_deal(res.board, res.deal, _moves(r), _reach_for(r), r.portal_free)
	sim.max_moves = _moves(r)
	sim.held = r.hold_lamps
	sim.hold_cost = r.hold_cost
	sim.wind = res.wind
	sim.wind_bonus = r.wind_bonus
	sim.wind_penalty = r.wind_penalty
	sim.wind_floor = r.wind_floor
	if res.deal.get("lamps", 0) != res.lamps:
		sim.need = int(res.lamps)                 # 岔路：水车只收一条道的灯数
	for e in res.extras:
		sim.things[e.cell] = e.kind
	if r.night_watch:
		sim.enable_night(r.night_seconds, r.night_every, r.night_gain, think)
	for t in level.twists:
		if t != null: t.apply_sim(sim, r, think, res.deal.route, res.board.portal)
	return sim

var _current := 0
var _traced := 0

## 一步一步打一局：第几步、从哪跳到哪、那格上是什么、连击、步数、影子走到第几格
func _trace(r: Ruleset, res: Dictionary, think: float) -> void:
	var sim := _sim(r, res, think)
	var path: Array = sim.shadow_path
	print("      ~ 一局没守住的（每步想 %.1f 秒）：" % think)
	var guard := 0
	while not sim.finished and guard < 60:
		guard += 1
		var from := sim.pos
		var t := sim.next_move()
		var what := ""
		if sim.things.has(t): what = str(sim.things[t])
		sim.land(t)
		print("      ~ 第 %2d 步 %s → %s%s｜连击 %.0f 步数 %d｜影子第 %d 格（%s）%s" % [sim.steps, from, t, (" 收" + what) if what != "" else " 踩空",
			sim.combo, sim.moves, sim.shadow_at, path[sim.shadow_at] if sim.shadow_at >= 0 else "起点",
			"｜没守住" if sim.finished and not sim.won else ("｜过了" if sim.won else "")])

# ---------------------------------------------------------------- 量一档

func _probe_tier(r: Ruleset) -> void:
	print("\n==== %s（%s）====" % [r.title, r.id])
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + 31 * r.tier
	# 头一个风向只跟上一关头一个试的方向有关：从第一关挨个算过来，直接从第 from 关量也是游戏里那个风
	var prev_wind := Vector2i.ZERO
	for i in range(0, _from - 1):
		prev_wind = BoardGen.level_initial_wind(_seed_of(i), prev_wind) if r.wind else Vector2i.ZERO
	var summary: Array = []
	for i in range(_from - 1, _levels.size()):
		# 谜题关（灯和道具画在字符画上的）由 tools/puzzle_solver.gd 量（a7 puzzles），这把尺子只量生成出来的关
		if _levels[i].puzzle: continue
		_current = i
		var level: LevelResource = _levels[i]
		var rules: Array[String] = []
		for t in level.twists:
			if t != null: rules.append(t.line())
		if not level.lanes.is_empty(): rules.append("岔路（%d 条道各摆一条路线）" % level.lanes.size())
		print("-- 第 %d 关 %s%s" % [i + 1, level.level_name, "：" + "；".join(rules) if not rules.is_empty() else ""])
		# 1. 游戏里那一局
		var fixed := _deal(r, i, _seed_of(i), prev_wind, Vector2i.ZERO)
		prev_wind = BoardGen.level_initial_wind(_seed_of(i), prev_wind) if r.wind else Vector2i.ZERO
		var row := {"level": i + 1, "name": level.level_name, "dealt": fixed.dealt, "nodeal": 0, "route": [], "greedy": [], "lanes": 0}
		if fixed.dealt:
			var d: Dictionary = fixed.deal
			var lanes_full: int = 1 + fixed.extras.size()
			print("   游戏里那一局：收 %d 盏，道具 %d 件，路线 %d 步%s%s" % [int(fixed.lamps), d.kinds.size() - int(d.lamps), d.route.size(),
				"" if fixed.wind == Vector2i.ZERO else "，风 %s%s" % [_wind_name(fixed.wind), "（头一个方向摆不出来，换过）" if int(fixed.wind_tried) > 1 else ""],
				"" if level.lanes.is_empty() else "；另一条道上摆了 %d 件东西" % fixed.extras.size()])
			if _ascii:
				var all_route: Array = d.route.duplicate()
				var all_kinds: Array = d.kinds.duplicate()
				for e in fixed.extras:
					all_route.append(e.cell)
					all_kinds.append(e.kind)
				for line in BoardGen.deal_ascii(BoardGen.parse_map(level.map), {"route": all_route, "kinds": all_kinds}).split("\n"):
					print("      | " + line)
			# 2. 照路线走
			var first_sim: BoardSim = null
			for p in _paces:
				var fsim := _sim(r, fixed, float(p))
				var res: Dictionary = fsim.follow(d.route)
				row.route.append(res.won and res.missteps == 0)
				if first_sim == null: first_sim = fsim
			print("   照路线走（每步想 %s 秒）：%s" % [_pace_names(), _marks(row.route)])
			if not row.route[0]:
				fail("%s 第 %d 关：照着路线走、每步想 %s 秒也没过（更鼓还剩 %.1f 秒，影子在第 %d 格，停在 %s）" % [r.title, i + 1, _paces[0], first_sim.drum_left, first_sim.shadow_at, first_sim.pos])
		else:
			fail("%s 第 %d 关：游戏里那一局摆不出来：%s" % [r.title, i + 1, fixed.why])
			print("   游戏里那一局摆不出来：%s" % fixed.why)
			print("      ~ 最后一回的细节：%s" % BoardGen._last_fail_detail)
		# 3. 随机摆 N 回：摆不出来的有几回；摆出来的让随手玩的机器人各走一遍
		var won: Array = []
		var steps_sum: Array = []
		var mis_sum: Array = []
		var lost_drum: Array = []
		var lost_shadow: Array = []
		var lanes_missing := 0
		for p in _paces:
			won.append(0); steps_sum.append(0); mis_sum.append(0); lost_drum.append(0); lost_shadow.append(0)
		var dealt := 0
		_traced = 0
		for run in _runs:
			var res := _deal(r, i, rng.randi_range(1, 2000000000), Vector2i.ZERO, Vector2i.ZERO)
			if not res.dealt:
				row.nodeal = int(row.nodeal) + 1
				continue
			dealt += 1
			if not level.lanes.is_empty() and res.extras.is_empty(): lanes_missing += 1
			if _trace_on and int(won[0]) + _traced < dealt and dealt - int(won[0]) - _traced <= 2:
				_traced += 1
				_trace(r, res, float(_paces[0]))
			for k in _paces.size():
				var sim := _sim(r, res, float(_paces[k]))
				var out: Dictionary = sim.run()
				if out.won: won[k] = int(won[k]) + 1
				steps_sum[k] = int(steps_sum[k]) + int(out.steps)
				mis_sum[k] = int(mis_sum[k]) + int(out.missteps)
				if out.drum_lost: lost_drum[k] = int(lost_drum[k]) + 1
				if out.shadow_lost: lost_shadow[k] = int(lost_shadow[k]) + 1
		row.lanes = lanes_missing
		if dealt > 0:
			var parts: Array[String] = []
			var why: Array[String] = []
			for k in _paces.size():
				row.greedy.append(100.0 * int(won[k]) / dealt)
				parts.append("%.0f%%" % (100.0 * int(won[k]) / dealt))
				if int(lost_drum[k]) > 0: why.append("更鼓响了 %d 局" % int(lost_drum[k]))
				if int(lost_shadow[k]) > 0: why.append("影子追上 %d 局" % int(lost_shadow[k]))
				if k == 1 or _paces.size() == 1:
					print("   随手玩（每步想 %s 秒，下同）：平均 %.1f 步，踩空 %.2f 次" % [_paces[k], float(steps_sum[k]) / dealt, float(mis_sum[k]) / dealt])
			print("   随手玩的过关率（每步想 %s 秒）：%s" % [_pace_names(), " ".join(parts)])
			if not why.is_empty(): print("   没守住的：%s" % "；".join(why))
		print("   随机摆 %d 回：摆不出来 %d 回%s" % [_runs, int(row.nodeal), "" if level.lanes.is_empty() or lanes_missing == 0 else "；摆出来的里有 %d 回只有一条道摆上了东西" % lanes_missing])
		if float(row.nodeal) / float(_runs) > 0.02:
			fail("%s 第 %d 关：随机摆 %d 回有 %d 回摆不出来，超过 2%%" % [r.title, i + 1, _runs, int(row.nodeal)])
		if level.lanes.size() > 1 and lanes_missing > 0:
			fail("%s 第 %d 关：岔路有 %d 回没能在每条道上都摆上东西" % [r.title, i + 1, lanes_missing])
		summary.append(row)
	if summary.is_empty():
		print("   （第 %d 关起都是谜题关，这把尺子不量）" % _from)
	# 小结
	print("   ---- 小结（%s）----" % r.title)
	for row in summary:
		print("   第 %2d 关 %-4s  摆不出 %2d 回｜照路线走 %s｜随手玩 %s" % [int(row.level), str(row.name), int(row.nodeal), _marks(row.route), _percents(row.greedy)])
	if r.tier <= 1 and _paces.size() >= 2:
		for row in summary:
			if row.greedy.size() > 1 and float(row.greedy[1]) < 80.0:
				fail("%s 第 %d 关：随手玩、每步想 %s 秒只有 %.0f%% 过得了，简单档该有八成以上" % [r.title, int(row.level), _paces[1], float(row.greedy[1])])

func _marks(list: Array) -> String:
	var out: Array[String] = []
	for v in list: out.append("过" if v else "×")
	return " ".join(out)

func _percents(list: Array) -> String:
	var out: Array[String] = []
	for v in list: out.append("%3.0f%%" % float(v))
	return " ".join(out)

func _wind_name(w: Vector2i) -> String:
	if w.y > 0: return "北风"
	if w.y < 0: return "南风"
	if w.x > 0: return "西风"
	return "东风"
