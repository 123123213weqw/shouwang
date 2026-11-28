extends SceneTree
## 棋盘逻辑的自动测试，不需要开游戏：
##   godot --headless --path <工程目录> --script res://tools/test_boards.gd
##
## 巡夜的关卡按目录读（resources/campaign/ 里有多少读多少，现在是 18 关）。检查三样东西：
##   1. 主线棋盘：起点和传送门各一个且在普通格上，
##      所有能走的格子连满连击也跳得到，起点旁边至少有两个能走的格子（LevelResource.forced_start 为真的关不查这一条）
##   2. 无尽模式：前 80 关，每关按固定的随机种子生成 20 张，检查能走的格子四方向连成一片、
##      传送门离起点足够远、格子不越界、特殊格的数量不超过设定、格子数不少于设定、
##      起点旁边至少有两个能走的格子（开局就有得选）
##   3. 摆一局河灯：巡夜每一关各按固定种子摆一局，长夜抽几更各摆几十局。每一局都从头走一遍核对
##      （每跳够得着、不重复、带沟的地方不靠道具过不去、最后一盏灯收完能进水车），照着路线走必须一步不错就过；
##      再让"随手玩"的机器人（BoardSim）每关打 200 局，报出它的过关率、一步没错的比例和平均踩空次数。
##      带岔路、带规矩（更鼓、追影）的关按游戏里同一个摆法（BoardGen.deal_board），机器人每步想 2 秒；
##      四档难度、每步想 2/4/6/8 秒的过关率另由 tools/tier_rates.gd、tools/twist_probe.gd 量
## 退出码：全部通过为 0，否则为 1。

const ENDLESS_LEVELS := 80
const SAMPLES := 20
const GREEDY_PLAYS := 200                 # 随手玩的机器人每关打几局
const TWIST_THINK := 2.0                  # 带规矩的关，机器人每步想几秒

var failures := 0
var _levels: Array = []                   # 巡夜的关卡（LevelResource.load_campaign）
var _normal: Ruleset                      # 中等这一档：带岔路、带规矩的关按它摆（它不改摆法）

func _init() -> void:
	_levels = LevelResource.load_campaign()
	_normal = load("res://resources/rulesets/2_normal.tres") as Ruleset
	test_campaign()
	test_endless()
	test_deals()
	print("RESULT failures=%d" % failures)
	quit(1 if failures > 0 else 0)

func fail(msg: String) -> void:
	failures += 1
	if failures <= 40: print("FAIL ", msg)

## 能走的格子（去掉障碍）
func walkable(cells: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in cells:
		if cells[k] != BoardGen.BLOCKED:
			out[k] = cells[k]
	return out

## 连满连击（最远约 3.1 格）能不能从起点走到每一个能走的格子
func jump_connected(cells: Dictionary, start: Vector2i) -> bool:
	if not cells.has(start): return false
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	while queue.size() > 0:
		var c: Vector2i = queue.pop_back()
		for k in cells:
			if not seen.has(k) and (k.x - c.x) * (k.x - c.x) + (k.y - c.y) * (k.y - c.y) <= BoardGen.MAX_JUMP2:
				seen[k] = true
				queue.append(k)
	return seen.size() == cells.size()

func check_common(label: String, board: Dictionary, forced_start := false) -> void:
	var cells: Dictionary = board.cells
	if cells.is_empty():
		fail(label + ": 没有格子")
		return
	var portal: Vector2i = board.portal
	if not cells.has(portal):
		fail(label + ": 传送门不在棋盘上")
	elif cells[portal] != BoardGen.NORMAL:
		fail(label + ": 传送门不在普通格上")
	var start: Vector2i = board.start
	if start.x >= 0:
		if not cells.has(start):
			fail(label + ": 起点不在棋盘上")
		elif cells[start] != BoardGen.NORMAL:
			fail(label + ": 起点不在普通格上")
		# 开局要有得选：起点旁边至少有两个能走的格子
		var around := 0
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if cells.has(start + d) and cells[start + d] != BoardGen.BLOCKED:
				around += 1
		if around < 2 and not forced_start:
			fail(label + ": 起点旁边只有 %d 个能走的格子，开局只有一条路可走" % around)

func ascii(board: Dictionary) -> String:
	var cells: Dictionary = board.cells
	var lo := Vector2i(9999, 9999)
	var hi := Vector2i(-9999, -9999)
	for k in cells:
		lo = Vector2i(mini(lo.x, k.x), mini(lo.y, k.y))
		hi = Vector2i(maxi(hi.x, k.x), maxi(hi.y, k.y))
	var lines: Array[String] = []
	for y in range(lo.y, hi.y + 1):
		var line := ""
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, y)
			if not cells.has(cell):
				line += " "
			elif cell == board.start:
				line += "S"
			elif cell == board.portal:
				line += "P"
			else:
				match cells[cell]:
					BoardGen.NORMAL: line += "."
					BoardGen.CRUMBLE: line += "c"
					BoardGen.BLOCKED: line += "x"
					BoardGen.SPRING: line += "s"
		lines.append(line)
	return "\n".join(lines)

func test_campaign() -> void:
	print("==== 主线棋盘（%d 关）====" % _levels.size())
	if _levels.is_empty():
		fail("resources/campaign/ 里一个关卡都没读到")
	for i in _levels.size():
		var res: LevelResource = _levels[i]
		var name := "第 %d 关 %s" % [i + 1, res.level_name]
		if res.map.is_empty():
			fail(name + ": 关卡没有棋盘")
			continue
		var board := BoardGen.parse_map(res.map)
		# 谜题关：灯岛之间本来就隔着跳不过去的锁，"起点旁边有两个格子""满连击也跳得到每一格"都不查（能不能过见 _test_puzzle）
		check_common(name, board, res.forced_start or res.puzzle)
		if board.start.x < 0:
			fail(name + ": 没有起点")
			continue
		if not jump_connected(walkable(board.cells), board.start) and not res.puzzle:
			fail(name + ": 有格子连满连击也跳不到")
		var rules: Array[String] = []
		for t in res.twists:
			if t != null: rules.append(t.line())
		if not res.lanes.is_empty(): rules.append("岔路 %d 条道" % res.lanes.size())
		if res.forced_start: rules.append("入口只有一条道")
		print("%s  第 %d 章  鱼 %d  资源 %d%s" % [name, res.chapter, res.fish_before_end_portal, res.starting_credits,
			"  " + "；".join(rules) if not rules.is_empty() else ""])
		print(ascii(board))

func test_endless() -> void:
	print("\n==== 无尽模式：前 %d 关，每关 %d 张 ====" % [ENDLESS_LEVELS, SAMPLES])
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261123
	var boards := 0
	var roomy_starts := 0
	for n in ENDLESS_LEVELS:
		var p := BoardGen.params(n)
		var sum_tiles := 0
		var sum_walk := 0
		var sum_crumble := 0
		var sum_blocked := 0
		var sum_spring := 0
		var sum_dist := 0
		for i in SAMPLES:
			var board := BoardGen.generate(n, rng)
			var label := "无尽第 %d 关 第 %d 张" % [n + 1, i + 1]
			boards += 1
			check_common(label, board)
			var cells: Dictionary = board.cells
			var w := walkable(cells)
			# 挖洞和放障碍的时候每一步都保证剩下的还连通，所以格子数不会少于设定值
			var planned := int(round(p.width * p.height * p.ground_ratio))
			if cells.size() < planned:
				fail(label + ": 只有 %d 个格子，比设定的 %d 个少" % [cells.size(), planned])
			# 开局要有得选：只要棋盘上有邻居不少于两个的格子，起点就得是其中之一
			var start_degree := BoardGen.neighbour_count(w, board.start)
			if start_degree >= 2:
				roomy_starts += 1
			else:
				for k in w:
					if BoardGen.neighbour_count(w, Vector2i(k)) >= 2:
						fail(label + ": 起点只有 %d 个邻居，开局只有一条路可走" % start_degree)
						break
			if BoardGen.keep_largest_group(w, rng).size() != w.size():
				fail(label + ": 能走的格子不止连成一块")
			var dist: Dictionary = BoardGen.distances(w, board.start)
			if not dist.has(board.portal):
				fail(label + ": 从起点走不到传送门")
			else:
				sum_dist += dist[board.portal]
				if dist[board.portal] < 3 and w.size() > 12:
					fail(label + ": 传送门离起点只有 %d 步" % dist[board.portal])
			var crumbles := 0
			var blocks := 0
			var springs := 0
			for k in cells:
				if k.x < 0 or k.x >= p.width or k.y < 0 or k.y >= p.height:
					fail(label + ": 格子 %s 越界" % k)
				match cells[k]:
					BoardGen.CRUMBLE: crumbles += 1
					BoardGen.BLOCKED: blocks += 1
					BoardGen.SPRING: springs += 1
			var normal_count := w.size() - crumbles - springs
			if crumbles > ceili(w.size() * p.crumble_ratio) + 1:
				fail(label + ": 脆格 %d 个，超过设定比例 %.2f" % [crumbles, p.crumble_ratio])
			if blocks > ceili(cells.size() * p.blocked_ratio) + 1:
				fail(label + ": 障碍 %d 个，超过设定比例 %.2f" % [blocks, p.blocked_ratio])
			if normal_count < 3:
				fail(label + ": 普通格只剩 %d 个" % normal_count)
			sum_tiles += cells.size()
			sum_walk += w.size()
			sum_crumble += crumbles
			sum_blocked += blocks
			sum_spring += springs
			if i == 0 and (n < 8 or n % 10 == 0):
				print("\n-- 第 %d 关的一张样例（%d×%d）--" % [n + 1, p.width, p.height])
				print(ascii(board))
		if n % 10 == 0 or n == ENDLESS_LEVELS - 1:
			print("第 %2d 关：平均 %.1f 格（能走 %.1f）脆格 %.1f 障碍 %.1f 补给 %.1f  传送门平均离起点 %.1f 步  要吃 %d 条鱼" % [
				n + 1, float(sum_tiles) / SAMPLES, float(sum_walk) / SAMPLES, float(sum_crumble) / SAMPLES,
				float(sum_blocked) / SAMPLES, float(sum_spring) / SAMPLES, float(sum_dist) / SAMPLES, p.fish])
	print("共检查 %d 张随机棋盘，其中 %d 张的起点旁边有不少于两个能走的格子" % [boards, roomy_starts])

## 巡夜的某一关按一个种子摆一局：没有岔路、没有规矩的关还是 BoardGen.deal（和以前一样，报出来的数才对得上）；
## 带岔路、带规矩的关走游戏里那一条（BoardGen.deal_board：每条道各摆一条路线，最后一盏灯够得着水车）。
## 返回 {"deal": 一局（摆不出来是空字典）, "extras": 别的道上的东西, "lamps": 水车要几盏, "why"}
func _deal_level(res: LevelResource, board: Dictionary, li: int, deal_seed: int) -> Dictionary:
	# 谜题关：灯和道具是关卡画在字符画上的，不生成
	if res.puzzle:
		var drawn := BoardGen.authored_deal(board)
		return {"deal": drawn, "extras": [], "lamps": int(drawn.lamps), "why": ""}
	var opt := BoardGen.campaign_opt(li, res.fish_before_end_portal)
	if res.lanes.is_empty() and res.twists.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = deal_seed
		var plain := BoardGen.deal(board, opt, rng)
		return {"deal": plain, "extras": [], "lamps": int(plain.get("lamps", 0)), "why": BoardGen.last_fail}
	var picked := BoardGen.deal_board(board, opt, res.lanes, res.lanes_by_column, _normal, deal_seed, Vector2i.ZERO, Vector2i.ZERO, true)
	return {"deal": picked.deal, "extras": picked.extras, "lamps": int(picked.lamps), "why": BoardGen.last_fail}

## 照着摆好的一局开一个机器人。带规矩的关每步想 TWIST_THINK 秒
func _sim_level(res: LevelResource, board: Dictionary, picked: Dictionary) -> BoardSim:
	var d: Dictionary = picked.deal
	var sim := BoardSim.from_deal(board, d, res.max_moves_left if res.puzzle else 5, BoardGen.BASE_REACH, true)
	sim.max_moves = res.max_moves_left if res.puzzle else 5
	sim.crumble_stays_broken = res.puzzle and not res.brittle_regrows
	sim.need = int(picked.lamps)                     # 岔路：水车只收一条道的灯数；别的道上的东西也在棋盘上
	for e in picked.extras:
		sim.things[e.cell] = e.kind
	for t in res.twists:
		if t != null: t.apply_sim(sim, _normal, TWIST_THINK, d.route, board.portal)
	return sim

## 没守住的局：更鼓响了几局、被影子追上几局（都没有就是空字符串）
func _lost_text(drum_lost: int, shadow_lost: int) -> String:
	var parts: Array[String] = []
	if drum_lost > 0: parts.append("更鼓响了 %d 局" % drum_lost)
	if shadow_lost > 0: parts.append("影子追上 %d 局" % shadow_lost)
	return "" if parts.is_empty() else "；" + "，".join(parts)

## 谜题关（灯和道具画在字符画上的）：照着关卡里贴的解法走一遍必须过（这一关自己的步数、默认角色）；再把三台"不动脑"的对手
## 各走一遍，只记输赢。难够不够由 tools/puzzle_solver.gd 四档逐关量（agent.sh a7 puzzles），这儿只核对解法贴对了、没走样
func _test_puzzle(res: LevelResource, board: Dictionary, li: int) -> void:
	var name := "第 %d 关 %s" % [li + 1, res.level_name]
	var picked := _deal_level(res, board, li, 0)
	if res.solution.is_empty():
		fail("%s: 谜题关里没贴解法（tools/puzzle_solver.gd 算出来、贴回 tools/gen_campaign.py）" % name)
		return
	var out: Dictionary = _sim_level(res, board, picked).replay(res.solution)
	if not out.won:
		var s := _sim_level(res, board, picked)
		s.replay(res.solution)
		fail("%s: 谜题关贴的解法走不通：第 %d 步落不到 %s（连击 %.0f，步数 %d，收到 %d/%d 盏）" % [name, s.steps + 1, s.stuck_at, s.combo, s.moves, s.got, s.need])
		return
	var lost := 0
	var must := 3                                   # 这一章要求前几台输，同 tools/puzzle_solver.gd 的 CHAPTER：第一章 1、第二三章 2、第四章 3
	match res.chapter:
		1: must = 1
		2, 3: must = 2
	for b in 3:
		var s := _sim_level(res, board, picked)
		s.bot = b
		if not s.run().won: lost += 1
		elif b < must: fail("%s: 第 %d 台不动脑的对手赢了（0 最近灯就跳、1 最近的东西就拿、2 卡住才找道具），这一章要求前 %d 台输" % [name, b, must])
	print("\n第 %d 关 %s：谜题关，灯 %d 盏，步数 %d；贴的解法 %d 步走得通（踩空 %d 次）；三台不动脑的对手输了 %d 台" % [
		li + 1, res.level_name, int(picked.lamps), res.max_moves_left, res.solution.size(), int(out.missteps), lost])
	print(BoardGen.drawn_ascii(board))

func test_deals() -> void:
	var greedy_plays := GREEDY_PLAYS
	print("\n==== 摆一局河灯：巡夜 %d 关各摆固定的一局，再让随手玩的机器人每关打 %d 局 ====" % [_levels.size(), greedy_plays])
	for li in _levels.size():
		var res: LevelResource = _levels[li]
		var name := "第 %d 关 %s" % [li + 1, res.level_name]
		if res.map.is_empty():
			fail("%s: 没有棋盘" % name)
			continue
		var board := BoardGen.parse_map(res.map)
		if board.start.x < 0:
			fail("%s: 没有起点，摆不了" % name)
			continue
		if res.puzzle:
			_test_puzzle(res, board, li)
			continue
		var opt := BoardGen.campaign_opt(li, res.fish_before_end_portal)
		var seed := 7000 + li * 37
		var plain := res.lanes.is_empty() and res.twists.is_empty()
		var picked := _deal_level(res, board, li, seed)
		var d: Dictionary = picked.deal
		if d.is_empty():
			fail("%s: 摆不出来（%s）" % [name, picked.why])
			print("   最后一次卡在：" + BoardGen._last_fail_detail)
			continue
		var check := {}
		# 没有岔路、没有规矩的关，从头把这一局走一遍核对；带岔路、带规矩的关，最后一盏灯够得着水车是摆的时侯就要求的，
		# 下面照着路线走一遍同样查得出
		if plain:
			check = BoardGen.check_deal(board, d, opt)
			if not check.ok:
				fail("%s: 摆出来的这一局走不通：%s" % [name, check.error])
		# 照着路线走（道具的副作用也算在内）：必须一步不错，收完就能进水车
		var fsim := _sim_level(res, board, picked)
		var follow := fsim.follow(d.route)
		if not follow.won or follow.missteps != 0:
			fail("%s: 照着路线走没能一步不错地过关（过了 %s，踩空 %d 次；走到第 %d 步，停在 %s，卡在 %s，收到 %d/%d 盏，连击 %.0f，步数 %d）" % [
				name, follow.won, int(follow.missteps), int(follow.steps), fsim.pos, fsim.stuck_at, fsim.got, fsim.need, fsim.combo, fsim.moves])
			# 一步一步重走一遍，把每一步摆出来的情况打出来
			var trace := _sim_level(res, board, picked)
			for t in d.route:
				var has := trace.things.has(t)
				var can := trace.available().has(t)
				print("      到 %s：上面%s，现在%s，连击 %.0f 能跳 %.2f" % [t, "有东西" if has else "空了", "够得着" if can else "够不着", trace.combo, trace.reach()])
				if not can: break
				trace.land(t)
		# 随手玩：同一关换 200 个种子
		var won := 0
		var perfect := 0
		var missteps := 0
		var failed_deals := 0
		var branches := 0
		var attempts := 0
		var drum_lost := 0
		var shadow_lost := 0
		for i in greedy_plays:
			var one := _deal_level(res, board, li, seed * 1000 + i)
			var dd: Dictionary = one.deal
			if dd.is_empty():
				failed_deals += 1
				continue
			branches += int(dd.branches)
			attempts += int(dd.attempts)
			var r := _sim_level(res, board, one).run()
			if r.won: won += 1
			if r.won and r.missteps == 0: perfect += 1
			missteps += int(r.missteps)
			if r.drum_lost: drum_lost += 1
			if r.shadow_lost: shadow_lost += 1
		var dealt := greedy_plays - failed_deals
		print("\n第 %d 关 %s（%d 格）：收 %d 盏，道具 %d 件（带沟 %d），贴极限 %.2f，绕 %.2f" % [
			li + 1, res.level_name, board.cells.size(), int(d.lamps), d.kinds.size() - int(d.lamps), int(opt.gates), float(opt.gap), float(opt.detour)])
		if plain:
			print("   固定的那一局：试了 %d 回摆成，岔路 %d 处，最松的一跳还余 %.2f 格，最后一盏灯%s够得着水车" % [
				int(d.attempts), int(check.branches), float(check.min_slack), "" if d.ends_at_portal else "不"])
		else:
			print("   固定的那一局：试了 %d 回摆成，岔路 %d 处，最后一盏灯够得着水车%s" % [int(d.attempts), int(d.branches),
				"" if picked.extras.is_empty() else "；另一条道上摆了 %d 件东西" % picked.extras.size()])
		print(BoardGen.deal_ascii(board, d))
		print("   随手玩 %d 局%s：摆不出来 %d 局；摆出来的里面过关 %.0f%%，一步没错 %.0f%%，平均踩空 %.2f 次；平均岔路 %.1f 处%s" % [
			greedy_plays, "（每步想 %.0f 秒）" % TWIST_THINK if not res.twists.is_empty() else "", failed_deals,
			100.0 * won / maxf(dealt, 1), 100.0 * perfect / maxf(dealt, 1), float(missteps) / float(maxi(dealt, 1)), float(branches) / maxf(dealt, 1),
			_lost_text(drum_lost, shadow_lost)])
		if failed_deals > greedy_plays / 20:
			fail("%s: 有 %d/%d 局摆不出来（%s）" % [name, failed_deals, greedy_plays, BoardGen.last_fail])

	print("\n==== 摆一局河灯：长夜抽几更，每更摆 40 局 ====")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261125
	for n in [0, 3, 6, 10, 15, 20, 30]:
		var p := BoardGen.params(n)
		var won := 0
		var perfect := 0
		var missteps := 0
		var failed_deals := 0
		var tries := 0
		for i in 40:
			var board := BoardGen.generate(n, rng)
			var opt := BoardGen.endless_opt(n, p.fish)
			var d := BoardGen.deal(board, opt, rng)
			if d.is_empty():
				failed_deals += 1
				continue
			var check := BoardGen.check_deal(board, d, opt)
			if not check.ok:
				fail("长夜第 %d 更第 %d 局：摆出来的这一局走不通：%s" % [n + 1, i + 1, check.error])
			tries += int(d.attempts)
			var r := BoardSim.from_deal(board, d, 5, BoardGen.BASE_REACH, true).run()
			if r.won: won += 1
			if r.won and r.missteps == 0: perfect += 1
			missteps += int(r.missteps)
		var dealt := 40 - failed_deals
		print("第 %2d 更：收 %d 盏，道具 %d 件（带沟 %d），贴极限 %.2f  摆不出来 %d 局，平均试 %.1f 回；随手玩：过关 %.0f%%，一步没错 %.0f%%，平均踩空 %.2f" % [
			n + 1, p.fish, int(BoardGen.endless_opt(n, p.fish).items), int(BoardGen.endless_opt(n, p.fish).gates), float(BoardGen.endless_opt(n, p.fish).gap),
			failed_deals, float(tries) / maxf(dealt, 1), 100.0 * won / maxf(dealt, 1), 100.0 * perfect / maxf(dealt, 1), float(missteps) / maxf(dealt, 1)])
		if failed_deals > 4:
			fail("长夜第 %d 更：40 局里有 %d 局摆不出来（%s）" % [n + 1, failed_deals, BoardGen.last_fail])
