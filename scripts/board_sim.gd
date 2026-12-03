class_name BoardSim extends RefCounted
## 在一张棋盘上按"随手玩"的打法走一遍。纯逻辑，不开游戏。两处用：
##   1. 自动测试和调平衡（tools/test_boards.gd、tools/tier_rates.gd）：一个随手玩的玩家能过多少局、平均踩空几次
##   2. 游戏里的自动试玩（scripts/autoload/pad_adapter.gd 的 debug_autoplay）：贪心机器人每一步问它"下一格跳哪"
## 打法（贪心）：够得着的灯里挑最近的（一样近就挑离水车近的）；没有灯，够得着的道具顺手拿；
## 都够不着，就朝最近的灯走一步（踩空，扣一步）；水车开了就过去。
## 这是最省脑子的打法，真人只要比它多想一步就比它强，所以它的成绩是"下限"。
## 难度四档的几条规矩它都照着算（和 main.gd 里的道理一样，数从 Ruleset 来）：
##   手里的灯   眼前的灯都够不着、走过去要踩好几个空格的时侯，放一盏接过去（见 _best_placement）
##   风向       顺风跳得远、逆风跳得近（can_reach）
##   夜巡       每走一步算它想了 think 秒；蜡烛烧完最远的一盏灯灭掉，灯不够了就是没过（_tick_night）
##   步数带过关、水车开了走回去还要花步数、补给格、蒸笼，也都算
## 关卡自己带的规矩也照着算（scripts/twists/ 里每一条的 apply_sim 把数设进来）：
##   更鼓       时间按 think 累加，时间到了还没进水车就是没过（_tick_drum）
##   追影       影子按时间踩着主角的脚印追，追上主角就是没过（_tick_shadow）
## 不模拟角色的主动技能（所以有技能的真人比它还能多撑一阵）。脆格：长回来的那种当成普通格（2.5 秒就长回来，
## 不限时的话等一等就行）；谜题关里断了不长回的那种照算（crumble_stays_broken）。
## 道具的效果和 main.handle_loot 逐条对齐，隔空取灯的顺序（钓竿取最远的两盏、捞网近的先挪、一样远近按格子排）也一样：
## 谜题要在离线算得出、在游戏里回回一样。三台"不动脑"的对手（bot）见 next_move；tools/puzzle_solver.gd 在它上面搜解法。

const HEART := 99                     # 蒸笼：步数没带满进关时棋盘上多出来的那一个，踩上去 +1 步（不超过上限）

## "不动脑"的对手是哪一种打法（next_move）：
##   0  最近灯就跳：够得着的灯里挑最近的，没有灯才顺手拿够得着的道具（最早的随手玩）
##   1  最近的东西就拿：灯和道具一视同仁，哪个近拿哪个
##   2  灯够不着了才去找道具：没有够得着的灯，就朝最近的道具走过去
const BOT_NEAREST_LAMP := 0
const BOT_NEAREST_THING := 1
const BOT_ITEMS_WHEN_STUCK := 2
const SPRING_GAIN := 2                # 补给格：踩上去加几步（和 Tile.spring_gain 一样）

var bot := BOT_NEAREST_LAMP          # 哪一种打法（见上面的三台对手）
var cells: Dictionary = {}            # Vector2i -> 格子类型（BoardGen.NORMAL / CRUMBLE / BLOCKED / SPRING）
var things: Dictionary = {}           # Vector2i -> 路线上放的东西（BoardGen.Thing，蒸笼是 HEART）
var pos: Vector2i
var back: Vector2i = Vector2i(-99, -99)   # 刚离开的格子（游戏里它总是能跳回去）
var portal: Vector2i
var need: int = 0                     # 收够几盏灯水车才开
var got: int = 0
var combo: float = 0.0
var shoe: float = 0.0                # 每一跳加这么远。现在的道具都不加它了（草鞋以前加），留着和 BoardGen.reach_of 对上
var dash: float = 0.0
var shields: int = 0
var keep_combo := false              # 草鞋（拿起以后这一关都是）：踩空不清连击，步数照样扣
var moves: int = 5
var max_moves := 5                    # 步数上限：蒸笼加步数不超过它，食盒、补给格可以多出两三步
var rp: Dictionary = BoardGen.BASE_REACH

# 角色。谜题关是按"哪个角色、技能怎么用"画的，模拟器得认角色的被动和技能，求解器才量得了。
# 不设（skill 是 SKILL_NONE）就是从前的样子：守夜人、不放技能
var per_combo := 0.2                  # 每点连击多跳多远（小鼓手 0.14：连击涨得慢）
var skill := 0                        # 角色的技能（SKILL_*）；0 是没有
var skill_cost := 0                   # 收几盏灯充满一次（CharacterResource.active_cooldown）
var skill_charges := 0                # 现在充了几格
var skill_item := 0                   # SKILL_PEDLAR：担子里是什么（BoardGen.Thing）。谜题关里由关卡指定，不随机
var skill_uses := 0                   # 这一局放过几次
var skill_limit := -1                 # 这一关最多放几次；-1 不限
var net_pulls := BoardGen.NET_PULLS   # SKILL_NET 一回挪几回：渔娘的技能一回（角色文件里 value = 1），捞网道具两回
var skill_picks_total := 1             # 一回技能挑几下：钓叟收灯、守夜人点灯是两下（角色文件里 value = 2），别的一下
var skill_picks_left := 0              # 正选到一半的时候还剩几下没挑；0 是没在选
var skill_last_pick := Vector2i(-99, -99) # 这一回头一下挑的是哪一格。穷举用的：一回挑两下的，第二下只挑排在它后面的（两下不分先后）
var strict_targets := false            # 求解器量"钥匙必不必需"时开着：小鼓手的莲蓬只认放下去马上跳得到的格子（见 skill_targets）
var no_return := false                 # 求解器穷举时开着：不往"原来有东西、已经收走了"的格子上落（真人的走法里没有回头踩收过灯的格子）
var home_things: Dictionary = {}       # 开局时哪些格子上有东西（no_return、strict_targets 用）
var pole_far := false                 # 求解器给船家少年开着：一篙只认"普通一跳跳不到、上面还有东西"的格子（见 skill_targets）；真游戏里哪都能撑

const SKILL_NONE := 0
const SKILL_LIGHT := 1                # 守夜人：点灯——够得着的空格上多两盏灯（玩家挑格子）
const SKILL_LOTUS := 2                # 小鼓手：连击清零，变出一枚莲蓬落在够得着的空格上（玩家挑格子），拿了 +3
const SKILL_POLE := 3                 # 船家少年：一篙到底——这一跳想多远多远，连击减半（玩家挑落点）
const SKILL_NET := 4                  # 渔娘：撒网——河灯朝主角挪一格（原地）；一回挪几回见 net_pulls（渔娘一回，捞网道具两回）
const SKILL_CANE := 5                 # 钓叟：收灯——隔空收走两盏灯，哪两盏由玩家挑（挑一下就走开也行）
const SKILL_PEDLAR := 6               # 货郎：开担——skill_item 那件道具落在够得着的空格上（玩家挑格子）
const SKILL_PICKS_TILE := [SKILL_LIGHT, SKILL_LOTUS, SKILL_POLE, SKILL_PEDLAR]      # 要挑目标格的几个
const SKILL_NAMES := {SKILL_NONE: "无", SKILL_LIGHT: "点灯", SKILL_LOTUS: "变莲蓬", SKILL_POLE: "一篙到底", SKILL_NET: "撒网", SKILL_CANE: "收灯", SKILL_PEDLAR: "开担"}
var portal_free: bool = true          # 水车开了以后踩空格不扣步
var spawns_lamps: bool = false        # 边收边刷的玩法：踩一下空格子才有新的灯刷出来（摆好的一局里不设）
var springs_used: Dictionary = {}     # 用过的补给格（每格每关只能用一次）
var crumble_stays_broken := false    # 这一关的脆格碎了不长回（谜题关）
var broken: Dictionary = {}          # 碎了没长回来的脆格（crumble_stays_broken 为真的时侯才有）
var opened: Dictionary = {}          # 铜钱让开的障碍（求解器认局面用）
var _own_cells := false              # cells 是不是自己的一份。铜钱开墙要改它：大家共用的那张棋盘（board.cells）不能改

# 规矩"手里的灯"：开局手里有几盏、放一盏花几步。0 是没有这条规矩
var held := 0
var hold_cost := 1
var placed := 0                       # 这一局放了几盏（记下来看机器人用没用）
var placed_cells: Dictionary = {}     # 自己放下去的灯在哪些格子上：踩到算收了一盏，可不加连击
var last_placed := Vector2i(-99, -99) # 最近一盏放在哪一格（真机上的机器人每一步都新建一个 BoardSim，靠它知道该往哪放）

# 规矩"风向"：风往哪边吹（零是没有风）、顺风多跳多远、逆风少跳多远
var wind := Vector2i.ZERO
var wind_bonus := 0.0
var wind_penalty := 0.0
var wind_floor := 1.0                 # 逆风最少也还能跳这么远

# 规矩"夜巡"：night 是不是点着。think 是玩家每走一步想多久（秒）。蜡烛烧完一盏灯就灭，灯不够了就是没过
var night := false
var night_seconds := 30.0             # 一支蜡烧多久（秒），也是蜡最长能长回多少
var night_every := 6.0                # 灭了一盏以后，蜡重新长回这么长
var night_gain := 3.0                 # 每走一步蜡长回几秒
var night_left := 0.0                 # 蜡还能烧多久
var think := 0.0
var night_out := 0                    # 灭了几盏
var night_lost := false               # 是不是灯灭了才没过的

# 关卡的规矩"更鼓"（限时，见 scripts/twists/twist_drum.gd）：drum 是这一关一共有多长时间（秒），0 是没有这条规矩。
# 时间按 think 累加：走一步算它想了 think 秒。时间到了还没进水车就是没过
var drum := 0.0
var drum_left := 0.0
var drum_lost := false

# 关卡的规矩"追影"（见 scripts/twists/twist_shadow.gd）：开局等 shadow_delay 秒，然后每隔 shadow_pace 秒沿着 shadow_path
#（主角走过的脚印，每落一回地多一格）追一格。它走到主角站着的那一格、或者主角跳到它那一格，就是没过。
# shadow_pace 是 0 就没有这条规矩。shadow_at 是影子追到了第几个脚印（-1 是还没出发，在起点）
var shadow_pace := 0.0
var shadow_delay := 0.0
var shadow_path: Array = []
var shadow_at := -1
var shadow_lost := false
var _stood := Vector2i(-99, -99)      # 上一步想的那段时间里主角站在哪一格
var now := -1.0                        # 现在是这一关的第几秒。离线模拟按"走了几步 × think"算；游戏里的机器人每一拍新建一个模拟，
                                       # 时间得从真棋盘上拿（pad_adapter._live_sim 给），那就把它写在这儿（-1 是不给）

var missteps: int = 0
var steps: int = 0
var max_combo: float = 0.0
var items_taken: int = 0
var finished: bool = false
var won: bool = false
var stuck_at: Vector2i = Vector2i(-99, -99)   # 照路线走却走不到的那一格（没卡住时是 -99,-99）

## 用一局摆好的棋开一局
static func from_deal(board: Dictionary, d: Dictionary, moves_left: int, reach: Dictionary, free_portal: bool) -> BoardSim:
	var sim := BoardSim.new()
	sim.cells = board.cells
	sim.portal = board.portal
	sim.pos = board.start
	sim.need = int(d.lamps)
	sim.moves = moves_left
	sim.max_moves = moves_left
	sim.rp = reach
	sim.portal_free = free_portal
	sim._stood = board.start
	var route: Array = d.route
	var kinds: Array = d.kinds
	for i in route.size():
		sim.things[route[i]] = kinds[i]
	# 谜题关：灯和道具是关卡自己画在字符画上的（BoardGen.authored_deal）
	var drawn: Dictionary = d.get("things", {})
	for t in drawn:
		sim.things[t] = drawn[t]
	return sim

func reach() -> float:
	return float(rp.base) + per_combo * minf(combo, float(rp.cap)) + shoe + dash

## 从 a 跳到 b 够不够得着：按现在的连击能跳多远；有风的时侯再按方向算（顺风远、逆风近）
func can_reach(a: Vector2i, b: Vector2i) -> bool:
	return BoardGen.dist(a, b) <= BoardGen.wind_reach(reach(), Vector2(b - a), Vector2(wind), wind_bonus, wind_penalty, wind_floor) - BoardGen.REACH_MARGIN

func portal_open() -> bool:
	return got >= need

func landable(t: Vector2i) -> bool:
	return cells.has(t) and cells[t] != BoardGen.BLOCKED and not broken.has(t)

func lamp_at(t: Vector2i) -> bool:
	return things.has(t) and BoardGen.LAMP_THINGS.has(things[t])

## 这一格是不是还没用过的补给格
func spring_ready(t: Vector2i) -> bool:
	return cells.get(t, -1) == BoardGen.SPRING and not springs_used.has(t)

## 棋盘上还亮着几盏灯
func lamps_left() -> int:
	var n := 0
	for t in things:
		if lamp_at(t): n += 1
	return n

## 跳到这一格花不花步数：上面有东西（灯、道具、开了的水车）、还没用过的补给格都不花
func step_free(t: Vector2i) -> bool:
	if things.has(t): return true
	if spring_ready(t): return true
	if t == portal and portal_open(): return true
	return portal_free and portal_open()

## 现在能跳到哪些格子。步数是 0 的时候，只有不花步数的格子还能跳
func available() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		if c == pos or not landable(c): continue
		if no_return and home_things.has(c) and not things.has(c): continue   # 穷举用的：收走东西的格子不回头
		if c == portal and not portal_open(): continue
		# 刚离开的格子总是能跳回去（游戏里也是）：逆风的时侯靠它才不至于被困住
		if c != back and not can_reach(pos, c): continue
		if moves <= 0 and not step_free(c): continue
		out.append(c)
	return out

## 点上夜巡的蜡烛。seconds 是一支蜡烧多久、every 是灭一盏以后蜡长回多长、gain 是每走一步长回几秒、think_sec 是每步想多久
func enable_night(seconds: float, every: float, gain: float, think_sec: float) -> void:
	night = seconds > 0.0
	night_seconds = seconds
	night_every = every
	night_gain = gain
	think = think_sec
	night_left = seconds

## 跳到 t 并落地。选技能选到一半就走开了，先按"用过了"算（见 _cancel_aim）
func land(t: Vector2i) -> void:
	if skill_picks_left > 0: _cancel_aim()
	steps += 1
	back = pos
	_stood = pos                 # 想这一步的时侯站的地方
	pos = t
	# 断了不长回的脆格：刚离开的那一块现在碎掉（游戏里也是落地那一刻碎）
	if crumble_stays_broken and cells.get(back, -1) == BoardGen.CRUMBLE: broken[back] = true
	if shadow_pace > 0.0: shadow_path.append(pos)      # 追影：多一个脚印
	dash = 0.0
	if t == portal and portal_open():
		finished = true
		won = true
		return
	if things.has(t):
		_take(t)
	elif spring_ready(t):
		springs_used[t] = true
		moves = mini(moves + SPRING_GAIN, max_moves + 2)
	elif not (portal_open() and portal_free):
		if shields > 0:
			shields -= 1
		else:
			moves = maxi(moves - 1, 0)
			if not keep_combo: combo = 0.0      # 穿了草鞋连击保得住，步数照样扣
			missteps += 1
	_tick()
	if finished: return
	if available().is_empty() and not _skill_way_out():
		finished = true
		won = false

## 技能充满了、放了马上就有路：不算走不动。步数是 0 的时侯眼前只剩要花步数的空格，可守夜人的灯、
## 小鼓手的莲蓬放在紧挨着的空格上，跳上去不花步，路就接上了。和真游戏 main._skill_way_out 一个规矩
## 小鼓手的莲蓬放下去连击清零，只算紧挨着的格子；守夜人的灯、货郎的道具连击不减，够得着的都算；一篙到底人跟着飞，哪都行；
## 钓叟收灯人不动，可一回能挑两下，连击多一点也许就够得着了：只要还有灯可挑就不算走不动
func _skill_way_out() -> bool:
	if not skill_active(): return false
	if skill == SKILL_NET:
		# 渔娘：撒一网灯朝人挪一格，挪完有灯落在够得着的格子上（或者挪进网里），路就接上了。和真游戏 main._skill_way_out 一个规矩
		var c := clone()
		c._pull()
		return (c.finished and c.won) or (not c.finished and not c.available().is_empty())
	if not skill_picks_tile(): return false
	if skill == SKILL_POLE: return true
	if skill == SKILL_CANE:
		# 收灯人不动，可一回能挑两下，连击多一点也许就够得着了：只要还有灯可挑就不算走不动
		return not skill_targets().is_empty()
	for t in skill_targets():
		if skill != SKILL_LOTUS or BoardGen.dist(t, pos) <= BoardGen.reach_of(0.0, 0.0, 0.0, rp) - BoardGen.REACH_MARGIN:
			return true
	return false

## 走一步、放一盏灯之后时间往前走了一截（think 秒）：夜巡的蜡烛、更鼓、追影各算各的。哪一条判了没过就停
func _tick() -> void:
	if night: _tick_night()
	if finished: return
	_tick_drum()
	if finished: return
	_tick_shadow()

## 夜巡的蜡烛烧掉一截：走这一步想了 think 秒，落地蜡长回 night_gain 秒（最长 night_seconds）。
## 烧完了：离主角最远的那盏灯灭掉，蜡重新长回 night_every 秒。
## 河灯是摆好的一局，水车要的盏数不因为灯灭了而少：剩下的灯（加上手里的）不够了，这一局就过不了了
func _tick_night() -> void:
	night_left = minf(night_left + night_gain - think, night_seconds)
	if night_left > 0.0: return
	night_left = night_every
	night_out += 1
	var far := Vector2i(-99, -99)
	var fd := -1.0
	for t in things:
		if lamp_at(t) and BoardGen.dist(pos, t) > fd:
			fd = BoardGen.dist(pos, t)
			far = t
	if fd < 0.0: return
	things.erase(far)
	placed_cells.erase(far)
	if lamps_left() + held < need - got:
		finished = true
		won = false
		night_lost = true

## 规矩"更鼓"：想这一步用了 think 秒，时间少了这么多。时间到了还没进水车就是没过
##（进水车那一步不算时间：land 里先判过没过关，过关了就不走到这儿）
func _tick_drum() -> void:
	if drum <= 0.0 or think <= 0.0: return
	drum_left -= think
	if drum_left <= 0.0:
		finished = true
		won = false
		drum_lost = true

## 规矩"追影"：想这一步的 think 秒里影子往前追了几格，一格一格地看（道理和游戏里 main.gd 的 _tick_shadow 一样）。
## 影子追到第 i 个脚印（从 0 数）是在第 shadow_delay + (i + 1) * shadow_pace 秒；-1 是还没出发，在起点。
##   它追到主角上一步站着的那一格（主角还没起跳），就是被追上了
##   主角这一步正好落在它那一格，也算
## 脚印是主角自己走出来的：它只在主角身后，不会挡住主角还没去过的灯
func _tick_shadow() -> void:
	if shadow_pace <= 0.0 or think <= 0.0: return
	if shadow_path.is_empty(): return
	var now := float(steps) * think
	var was := shadow_at
	shadow_at = clampi(_shadow_index_at(now), was, shadow_path.size() - 1)
	for i in range(was + 1, shadow_at + 1):
		if shadow_path[i] == _stood and shadow_delay + float(i + 1) * shadow_pace < now:
			_shadow_caught()
			return
	if shadow_at >= 0 and shadow_path[shadow_at] == pos:
		_shadow_caught()

func _shadow_caught() -> void:
	finished = true
	won = false
	shadow_lost = true

## 第 t 秒的时侯影子追到了第几个脚印
func _shadow_index_at(t: float) -> int:
	if t < shadow_delay + shadow_pace: return -1
	return mini(int(floor((t - shadow_delay) / shadow_pace + 0.000001)) - 1, shadow_path.size() - 1)

## 捡起 t 上的东西。每一样都照 main.handle_loot 来，数也对得上（数写在 BoardGen 的常量里）
func _take(t: Vector2i) -> void:
	var kind: int = things[t]
	things.erase(t)
	# 自己放下去的灯：算收了一盏（水车要的盏数它也顶），可不加连击——它是个落脚点，不是奖励
	if placed_cells.has(t):
		placed_cells.erase(t)
		got += 1
		return
	match kind:
		BoardGen.Thing.LAMP, BoardGen.Thing.BIG:
			got += 1
			combo = minf(combo + 1.0, float(rp.cap))
		BoardGen.Thing.LOTUS:
			combo = minf(combo + BoardGen.LOTUS_COMBO, float(rp.cap))
		BoardGen.Thing.SHOE:
			keep_combo = true
		BoardGen.Thing.UMBRELLA:
			dash = BoardGen.UMBRELLA_DASH
		BoardGen.Thing.HAT:
			shields += 1
		BoardGen.Thing.BOX:
			moves = mini(moves + 3, max_moves + 3)
		HEART:
			moves = mini(moves + 1, max_moves)
		BoardGen.Thing.WHEEL:
			# 水车：卷走身边两格内的灯（木桩上的也算），一盏一盏都算收了
			for u in things.keys():
				if lamp_at(u) and BoardGen.dist(u, t) <= BoardGen.WHEEL_RANGE + 0.01:
					_collect_lamp(u)
		BoardGen.Thing.CANE:
			# 钓竿：收走离主角最远的两盏灯。一样远的按格子排（先上后下、先左后右），和游戏里一个样
			for i in BoardGen.CANE_TAKE:
				var far := _farthest_lamp()
				if far.x < -90: break
				_collect_lamp(far)
		BoardGen.Thing.NET:
			# 捞网：所有河灯朝主角挪一格，挪两回
			for i in BoardGen.NET_PULLS:
				_pull()
		BoardGen.Thing.COIN:
			_open_walls(BoardGen.COIN_RANGE + 0.01)
	if BoardGen.LAMP_THINGS.has(kind): _charge_skill(kind)     # 只有灯充能（大灯两格），道具不充
	if not BoardGen.LAMP_THINGS.has(kind):
		items_taken += 1
	max_combo = maxf(max_combo, combo)

## 隔空收走 u 上的一盏灯（钓竿、水车）：水车要的盏数加一，灯数加一。自己放的灯不加连击
func _collect_lamp(u: Vector2i) -> void:
	if not things.has(u): return
	var kind: int = things[u]
	things.erase(u)
	got += 1
	if placed_cells.has(u):
		placed_cells.erase(u)
	else:
		combo = minf(combo + 1.0, float(rp.cap))
		_charge_skill(kind)

## 离主角最远的那盏灯在哪一格（没有灯是 (-99, -99)）。一样远的按格子排（先上后下、先左后右），和 main._farther_first 一个样
func _farthest_lamp() -> Vector2i:
	var best := Vector2i(-99, -99)
	var best_d := -1.0
	for u in things:
		if not lamp_at(u): continue
		var d := BoardGen.dist(u, pos)
		if d > best_d or (d == best_d and (u.y < best.y or (u.y == best.y and u.x < best.x))):
			best = u
			best_d = d
	return best

## 捞网的一回：所有河灯朝主角挪一格，离主角近的先挪（和 main.attract_fishes、fish.move_toward_grid_position 一个道理）。
## 挪到主角那一格的灯马上算收了。近的先挪，后头的才跟得进它让出来的格子
func _pull() -> void:
	var order: Array = []
	for u in things:
		if lamp_at(u): order.append(u)
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := BoardGen.dist(a, pos)
		var db := BoardGen.dist(b, pos)
		if da != db: return da < db
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	for u in order:
		if not things.has(u): continue
		var to := _pull_step(u)
		if to.x < -90: continue                      # 两个方向都挪不动
		var kind: int = things[u]
		var mine: bool = placed_cells.has(u)
		things.erase(u)
		placed_cells.erase(u)
		if to == pos:
			got += 1
			if not mine:
				combo = minf(combo + 1.0, float(rp.cap))
				_charge_skill(kind)                       # 挪到主角脚下的灯就算收了：充能和踩上去收一样
		else:
			things[to] = kind
			if mine: placed_cells[to] = true

## u 上的灯朝主角挪一格会落到哪一格。规则照 fish.move_toward_grid_position：
## 横竖两个方向里差得少先挪那一头（一样多先挪横的）；那一格得有格子、能落脚、上面没东西，要么就是主角站着的那一格。
## 两个方向都不行返回 (-99, -99)
func _pull_step(u: Vector2i) -> Vector2i:
	var d := u - pos
	var dir := Vector2i(signi(d.x), signi(d.y))
	var order: Array[Vector2i] = [Vector2i(dir.x, 0), Vector2i(0, dir.y)]
	if absi(d.x) > absi(d.y): order = [Vector2i(0, dir.y), Vector2i(dir.x, 0)]
	for step in order:
		if step == Vector2i.ZERO: continue
		var t := u - step
		if not cells.has(t): continue                                   # 水面，没有格子
		if t != pos and (not landable(t) or things.has(t) or t == portal): continue
		return t
	return Vector2i(-99, -99)

## 铜钱：买路。离主角 radius 格以内的空障碍让开，变成普通格（搁着灯的桩不动）。
## cells 可能是大家共用的那张棋盘（from_deal 直接拿 board.cells），改之前先复制一份自己的
func _open_walls(radius: float) -> void:
	if not _own_cells:
		cells = cells.duplicate()
		_own_cells = true
	for c in cells:
		if cells[c] == BoardGen.BLOCKED and not things.has(c) and BoardGen.dist(c, pos) <= radius:
			cells[c] = BoardGen.NORMAL
			opened[c] = true

## 技能充能：只有灯充（一盏一格，大灯两格），道具不充；自己放的灯也不充。水车开了以后收灯不再充（游戏里也是）：
## 技能得在收完以前攒出来。和真游戏 handle_loot 一个规矩（gain_charge(fish.resource.charge_gain)：灯 1、大灯 2、道具 0）
func _charge_skill(kind: int = BoardGen.Thing.LAMP) -> void:
	if skill == SKILL_NONE or portal_open(): return
	skill_charges = mini(skill_charges + (2 if kind == BoardGen.Thing.BIG else 1), maxi(skill_cost, 1))

## 技能充好了没有：收够 skill_cost 盏灯，而且这一关还没放够。充满以后一直握着，不放不掉
func skill_ready() -> bool:
	return skill != SKILL_NONE and skill_cost > 0 and skill_charges >= skill_cost and skill_picks_left == 0 \
		and (skill_limit < 0 or skill_uses < skill_limit)

## 这会儿能放技能：充满了，或者正选到一半（手里还剩一下没挑）
func skill_active() -> bool:
	return skill_picks_left > 0 or skill_ready()

## 技能是不是"玩家挑一格"的那种（真游戏里走选目标的流程：光标挑格子、A 确认、B 取消不消耗）。
## 钓叟收灯、守夜人点灯一回挑两下（skill_picks_total）：挑一下就走开也算用过了（真游戏 aim_cancel），选完了才清充能（_finish_aim）
func skill_picks_tile() -> bool:
	return SKILL_PICKS_TILE.has(skill) or skill == SKILL_CANE

## 现在能对哪些格子放技能。
##   一篙：全棋盘能落的格子（上面有东西也行：落上去照收；水车没开不能进）
##   收灯：场上还亮着的灯（木桩上的也算），多远都行
##   点灯、莲蓬、货郎：够得着的空格（水车口不算空格）
## 不是挑格子的技能（撒网）、或者这会儿放不了，返回空
func skill_targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not skill_active() or not skill_picks_tile(): return out
	if skill == SKILL_CANE:
		for c in things:
			if lamp_at(c): out.append(c)
		return out
	var hop: Array = []               # 一篙（pole_far）：普通一跳就跳得到的格子
	if pole_far and skill == SKILL_POLE: hop = available()
	for c in cells:
		if c == pos or not landable(c): continue
		if c == portal and not portal_open(): continue
		if skill == SKILL_POLE:
			# 一篙到底：真游戏里想撑哪一格撑哪一格。求解器开着 pole_far 时只算"普通一跳跳不到、上面还有东西（灯、道具、补给格）"的格子，
			# 和开了的水车：跳得到的格子普通一跳就到，撑过去白丢一半连击；空格落上去算踩空（扣一步、连击清零）。
			# 不这么限制，一篙每一格都是一种走法，整张图搜不完
			if pole_far and (hop.has(c) or not (things.has(c) or spring_ready(c) or c == portal)): continue
			out.append(c)
		elif not things.has(c) and c != portal and BoardGen.dist(c, pos) <= reach() - BoardGen.REACH_MARGIN:
			# 小鼓手的莲蓬放下去连击清零，只跳得到紧挨着的那几格。放在两格外的空格上，往后一般也够不着，只会让搜索的局面
			# 成倍地多。真游戏里照旧随便放（那是玩家的事）；求解器开着 strict_targets 时只算马上跳得到的
			if strict_targets and skill == SKILL_LOTUS:
				if home_things.has(c): continue          # 只放在原本就是空格的格子上（回头在走过的格子上放一枚借连击的，不算）
				var after := BoardGen.wind_reach(BoardGen.reach_of(0.0, 0.0, 0.0, rp), Vector2(c - pos), Vector2(wind), wind_bonus, wind_penalty, wind_floor)
				if BoardGen.dist(c, pos) > after - BoardGen.REACH_MARGIN: continue
			out.append(c)
	return out

## 选到一半就走开了：选过的那几盏已经收了（放过的灯已经落了），充能照"用过了"算（真游戏 aim_cancel）
func _cancel_aim() -> void:
	skill_picks_left = 0
	skill_last_pick = Vector2i(-99, -99)
	skill_charges = 0

## 放技能。挑格子的技能把目标格给 to；撒网不用给。放不成什么都不动、返回 false
##（没充满、这一关放够了、目标格放不了）
## 充能的先后，和真游戏一个顺序：
##   撒网：先清充能再撒（main.trigger_active_effect 先 reset_active_charges 再 attract_fishes）：挪进网里的灯照常充一格
##   一篙：确认那一下充能就没了，人还在飞；落到灯上那盏再充一格
##   钓叟收灯、守夜人点灯（一回挑两下）：按一下进"选目标"，头一下算"第几次放"；挑进来的灯照常充一格，选完了才清充能（main._finish_aim）；
##                                        挑一下就走开也算用过了（land 开头 _cancel_aim）
##   莲蓬、货郎：放下去什么都不收，先后不要紧
func use_skill(to: Vector2i = Vector2i(-99, -99)) -> bool:
	if not skill_active(): return false
	if skill_picks_tile() and not skill_targets().has(to): return false
	if skill_picks_left == 0:
		skill_picks_left = skill_picks_total          # 开始一回
		skill_uses += 1
		skill_last_pick = to
	skill_picks_left -= 1
	if skill == SKILL_POLE:
		skill_picks_left = 0
		skill_last_pick = Vector2i(-99, -99)
		skill_charges = 0
		combo = floor(combo / 2.0)                    # 连击减半：起跳前就减（和真游戏一个顺序——落到灯上时先减半再加一）
		land(to)                                      # 和普通一跳一样落地（收东西、踩空照算），只是距离不限
		return true
	if skill == SKILL_NET:
		skill_charges = 0
		for i in net_pulls: _pull()
	else:
		match skill:
			SKILL_CANE: _collect_lamp(to)              # 隔空收走：和踩上去收一个样（加连击、充一格）
			SKILL_LIGHT: things[to] = BoardGen.Thing.LAMP      # 点出来的灯就是一盏普通的灯（真游戏不记成"手里放出去的"）
			SKILL_LOTUS:
				# 小鼓手：连击先清零，再变出莲蓬（拿了 +3）。技能是一笔交易：拿连击换莲蓬，连击高时放就亏。
				# 和真游戏 _skill_at 里一个规矩
				things[to] = BoardGen.Thing.LOTUS
				combo = 0.0
			SKILL_PEDLAR: things[to] = skill_item
		if skill_picks_left == 0:
			skill_charges = 0                       # 选完了才清充能
			skill_last_pick = Vector2i(-99, -99)
	if not finished:
		# 原地放的技能也占一步的工夫（选格子、确认）：更鼓照扣、影子照追。真游戏里更鼓是实时走的，选目标的时候不停表。
		# 一篙到底在 land 里已经算过
		steps += 1
		_tick()
		# 放完一步都走不了（莲蓬放得太远、清零以后跳不到）：和落地以后一个判法
		if not finished and available().is_empty() and not _skill_way_out():
			finished = true
			won = false
	return true

## 放灯：把一盏手里的灯放到 t 上（之后它就是一格"有灯"的格子）。放灯花 hold_cost 步，不扣连击。返回放没放成
func place(t: Vector2i) -> bool:
	if held <= 0 or moves < hold_cost: return false
	if t == pos or things.has(t) or not landable(t): return false
	things[t] = BoardGen.Thing.LAMP
	placed_cells[t] = true
	last_placed = t
	held -= 1
	moves -= hold_cost
	placed += 1
	steps += 1
	_stood = pos                 # 放灯的时侯人没挪窝
	_tick()
	if available().is_empty() and not finished:
		finished = true
		won = false
	return true

## 贪心打法：下一格跳哪。没处可去返回现在的位置。
## 手里有灯、眼前的灯却都够不着的时侯，这一拍可能只放灯不跳（也返回现在的位置；放没放看 placed）
func next_move() -> Vector2i:
	var av := available()
	if shadow_pace > 0.0 and not shadow_path.is_empty(): av = _avoid_shadow(av)
	if portal_open():
		if av.has(portal): return portal
		return _step_toward([portal], av)
	var lamps: Array[Vector2i] = []
	var items: Array[Vector2i] = []
	for t in av:
		if lamp_at(t): lamps.append(t)
		elif things.has(t): items.append(t)
		# 步数不多了，够得着的补给格也顺手踩一下
		elif spring_ready(t) and moves * 2 <= max_moves: items.append(t)
	if not lamps.is_empty():
		var best := lamps[0]
		var best_key := Vector2(BoardGen.dist(best, pos), BoardGen.dist(best, portal))
		for t in lamps:
			var key := Vector2(BoardGen.dist(t, pos), BoardGen.dist(t, portal))
			if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
				best = t
				best_key = key
		# 一号对手：灯和道具一视同仁，哪个近拿哪个（一样近先拿灯）
		if bot == BOT_NEAREST_THING:
			for t in items:
				var d := BoardGen.dist(t, pos)
				if d < best_key.x:
					best = t
					best_key.x = d
		return best
	if not items.is_empty():
		var best_item := items[0]
		var best_d := BoardGen.dist(best_item, pos)
		for t in items:
			if BoardGen.dist(t, pos) < best_d:
				best_item = t
				best_d = BoardGen.dist(t, pos)
		return best_item
	var targets: Array[Vector2i] = []
	# 二号对手：眼前的灯都够不着了，先去找道具（够不着的也走过去拿），拿到道具再回来看
	if bot == BOT_ITEMS_WHEN_STUCK:
		for t in things:
			if not lamp_at(t): targets.append(t)
	if targets.is_empty():
		for t in things:
			if lamp_at(t): targets.append(t)
	if targets.is_empty(): return _empty_step(av) if spawns_lamps else pos
	# 手里有灯：看看放一盏接过去划不划算。划算就放，这一拍只放灯不跳
	if held > 0 and moves >= hold_cost:
		var p := _best_placement(targets, av)
		if p != pos:
			place(p)
			return pos
	var next := _step_toward(targets, av)
	# 灯都在、可是一盏也走不到（比如隔着一道要斜跳才过得去的口子，连击又不够）：踩一个空格，等新的灯刷出来
	if next == pos and spawns_lamps: next = _empty_step(av)
	return next

## 有影子的时侯，不往它身上撞（随手玩的人也看得见它）：影子在哪一格待过多久是算得出来的，
## 这一跳落过去、在上面站着想下一步的那段时间，只要和它待在同一格有重叠，这一格就不去
func _avoid_shadow(av: Array[Vector2i]) -> Array[Vector2i]:
	var t_now := self.now if now >= 0.0 else float(steps) * think
	var land_at := t_now + think               # 这一跳落地
	var leave_at := t_now + 2.0 * think        # 想完下一步、起跳离开
	var out: Array[Vector2i] = []
	for c in av:
		var unsafe := false
		for j in range(shadow_at, shadow_path.size()):      # 影子已经走过的格子它不会再去，只看它眼前和前头的
			if shadow_path[j] != c: continue
			var arrives := shadow_delay + float(j + 1) * shadow_pace
			var leaves := (shadow_delay + float(j + 2) * shadow_pace) if j + 1 < shadow_path.size() else 1e18     # 走到最后（水车）就不走了
			if arrives < leave_at and leaves >= land_at: unsafe = true
			break
		if not unsafe: out.append(c)
	return out

## 手里有灯的时侯，放在哪一格最划算。要有灯现在够不着才放（都够得着就不用放）。
## 候选是现在够得着的空格。对每一格算两笔账：从脚下直接走过去要踩几个空格（before），
## 从这一格走过去还要踩几个（after）。放一盏花 hold_cost 步、不清连击：
##   花得比踩空少，才放；放完下一跳就够得着灯的时侯，只要不比踩空多花也放（连击保住了）。
## 一格一格走不到灯（隔着一道要跳远才过得去的口子）：那就只要有一格放得下去、放完走得到，就放。
## 没有划算的返回现在的位置
func _best_placement(targets: Array[Vector2i], av: Array[Vector2i]) -> Vector2i:
	var before := _plan_cost([pos], targets)
	if before == 0: return pos            # 现在就够得着灯
	if before < 0: before = 999            # 走不到：只要放完能走到就划算
	var best := pos
	var best_key := Vector2(1e9, 1e9)
	for p in av:
		if things.has(p) or p == portal: continue
		var after := _plan_cost([p], targets)
		if after < 0: continue             # 从这儿也走不到灯
		if not (hold_cost + after < before or (after == 0 and hold_cost <= before)): continue
		var key := Vector2(hold_cost + after, BoardGen.dist(p, pos))
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best_key = key
			best = p
	return best

## 从 starts 里哪一格出发、一格一格走（不经过主角脚下，逆风的格子按风向算够不够得着），
## 到 targets 里最近的一个要踩几个空格。starts 自己那一格算它自己的（有东西就不算踩空）。走不到返回 -1
func _plan_cost(starts: Array[Vector2i], targets: Array[Vector2i]) -> int:
	for s in starts:
		if targets.has(s): return 0
	var queue: Array = []
	var seen: Dictionary = {}
	for s in starts:
		queue.append([s, 0 if step_free(s) else 1])
		seen[s] = true
	var best := -1
	var head := 0
	while head < queue.size():
		var item: Array = queue[head]
		head += 1
		var t: Vector2i = item[0]
		var cost: int = item[1]
		if targets.has(t):
			if best < 0 or cost < best: best = cost
			continue
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = t + d
			if n == pos or seen.has(n) or not landable(n): continue
			if n == portal and not portal_open(): continue
			if not can_reach(t, n): continue
			seen[n] = true
			queue.append([n, cost + (0 if step_free(n) else 1)])
	return best

## 边收边刷的玩法里，新的灯要踩一下空格子才刷得出来：踩一个空格。
## 刚离开的格子最稳妥，没有就挑离水车最近的。这里不模拟刷灯，只是别让真人试玩的时侯机器人干等
func _empty_step(av: Array[Vector2i]) -> Vector2i:
	if av.has(back): return back
	var best := pos
	var best_d := 1e9
	for t in av:
		if things.has(t) or t == portal: continue
		var d := BoardGen.dist(t, portal)
		if d < best_d:
			best_d = d
			best = t
	return best

## 朝 targets 里最近的一个走：第一步必须是现在够得着的格子，之后一格一格走。要踩的空格最少的路优先；
## 一样多的，走过去总步数最少的优先。走不到返回现在的位置。
## 找路的三处讲究：
##   不能按"离目标的直线距离"裁断：水车躲在障碍后面的时侯，直线距离近的那一格其实绕不过去，机器人会在两格之间来回踱步；
##   先只按上下左右找，找不到路才让它第一步斜跳或者远跳（荷塘那张图两块水面之间要斜着跳一步才过得去；连击 2 起就能斜跳）。
##   一上来就许它跳远，它专挑看着近、其实更险的路，成绩反而差；
##   跳远只算第一步：之后踩了空格连击清零，只能一格一格走。水车开了以后踩空格不清连击，才一直按现在的距离跳。
## 有风的时侯每一跳都按方向算够不够得着（连贴着走一格，逆着风也可能跳不了）
func _step_toward(targets: Array[Vector2i], av: Array[Vector2i]) -> Vector2i:
	var best_first := pos
	var best_cost := 99999
	var best_len := 99999
	var far: Array = _ring(reach())
	var near: Array = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var keep_far := portal_open() and portal_free
	for attempt in 2:
		var found := false
		for first in av:
			var first_cost := 0 if step_free(first) else 1
			var queue: Array = [[first, first_cost, 1]]
			var seen: Dictionary = {first: true}
			while not queue.is_empty():
				var item: Array = queue.pop_front()
				var t: Vector2i = item[0]
				var cost: int = item[1]
				var steps: int = item[2]
				if t in targets:
					if cost < best_cost or (cost == best_cost and steps < best_len):
						best_cost = cost
						best_len = steps
						best_first = first
					found = true
					break
				var nbrs: Array = far if (keep_far or (attempt == 1 and steps == 1)) else near
				for d in nbrs:
					var n: Vector2i = t + d
					if n == pos or seen.has(n) or not landable(n): continue
					if n == portal and not portal_open(): continue
					if not can_reach(t, n): continue
					seen[n] = true
					queue.append([n, cost + (0 if step_free(n) else 1), steps + 1])
		if found: break
	return best_first

## 现在能一下跳到的方向：离原点不超过 r 的所有偏移（原点自己不算）
static func _ring(r: float) -> Array:
	var out: Array = []
	var k := int(ceil(r))
	for x in range(-k, k + 1):
		for y in range(-k, k + 1):
			var d := Vector2i(x, y)
			if d == Vector2i.ZERO: continue
			if Vector2(d).length() <= r - BoardGen.REACH_MARGIN: out.append(d)
	return out

## 照着摆棋的那条路线走一遍：路线上的东西被别的道具提前收走的格子（比如水车卷走的灯）跳过去不踩。
## 用来核对"这一局一步不错就能过"。返回和 run() 一样的结果
func follow(route: Array, limit: int = 500) -> Dictionary:
	for t in route:
		if finished or steps >= limit: break
		if not things.has(t): continue
		if not available().has(t):
			finished = true
			won = false
			stuck_at = t
			return result()
		land(t)
		if finished and not won:
			stuck_at = t
			return result()
	# 灯收齐了：水车开了以后走过去不花步数，照着贪心打法走过去就行
	var guard := 0
	while not finished and guard < 200:
		guard += 1
		var t := next_move()
		if t == pos:
			stuck_at = pos
			break
		land(t)
	if not finished:
		finished = true
		won = false
	return result()

## 照着一条解法走一遍：line 是依次落地的格子（求解器给的），一格都不跳过——里面可能有故意踩的空格、回头的路、
## 走过两遍的格子。哪一步落不到（够不着、花不起步数）就是没过，stuck_at 记那一格。返回和 run() 一样的结果
## 照着解法走一遍。line 是依次落地的格子；skill_at 是其中哪几步（第几项，从 0 数）是放技能——
## 挑格子的技能落在那一项的格子上，撒网、钓竿是原地放（那一项就是主角当时站的格子）。不给 skill_at 就是普通地跳
var trace := false                    # 排查用：replay 每一步打印一步（求解器 rtrace=1）

func replay(line: Array, limit: int = 500, skill_at: Array = []) -> Dictionary:
	for i in line.size():
		var t: Vector2i = line[i]
		if finished or steps >= limit: break
		if trace:
			print("      重放第 %d 步 %s：人在 %s，连击 %.0f，步数 %d，盾 %d，能跳 %.2f，能落 %s" % [i, str(t), str(pos), combo, moves, shields,
				reach(), str(available())])
		if skill_at.has(i):
			if not use_skill(t):
				finished = true
				won = false
				stuck_at = t
				return result()
			if not finished and available().is_empty() and not _skill_way_out():
				finished = true
				won = false
			continue
		if not available().has(t):
			finished = true
			won = false
			stuck_at = t
			return result()
		land(t)
		if finished and not won:
			stuck_at = t
			return result()
	if not finished:
		finished = true
		won = false
	return result()

## 复制一份现在的局面。求解器搜索要从一个局面分出好几种走法，每种都得从一份自己的拷贝走。
## cells 没被自己改过（铜钱开墙）的时侯还是共用那一张，省内存
func clone() -> BoardSim:
	var c := BoardSim.new()
	c.bot = bot
	c.cells = cells.duplicate() if _own_cells else cells
	c._own_cells = _own_cells
	c.things = things.duplicate()
	c.pos = pos
	c.back = back
	c.portal = portal
	c.need = need
	c.got = got
	c.combo = combo
	c.shoe = shoe
	c.dash = dash
	c.per_combo = per_combo
	c.skill = skill
	c.skill_picks_total = skill_picks_total
	c.skill_picks_left = skill_picks_left
	c.skill_last_pick = skill_last_pick
	c.skill_cost = skill_cost
	c.skill_charges = skill_charges
	c.skill_item = skill_item
	c.skill_uses = skill_uses
	c.skill_limit = skill_limit
	c.net_pulls = net_pulls
	c.strict_targets = strict_targets
	c.no_return = no_return
	c.pole_far = pole_far
	c.home_things = home_things
	c.shields = shields
	c.keep_combo = keep_combo
	c.moves = moves
	c.max_moves = max_moves
	c.rp = rp
	c.portal_free = portal_free
	c.spawns_lamps = spawns_lamps
	c.springs_used = springs_used.duplicate()
	c.crumble_stays_broken = crumble_stays_broken
	c.broken = broken.duplicate()
	c.opened = opened.duplicate()
	c.held = held
	c.hold_cost = hold_cost
	c.placed = placed
	c.placed_cells = placed_cells.duplicate()
	c.last_placed = last_placed
	c.wind = wind
	c.wind_bonus = wind_bonus
	c.wind_penalty = wind_penalty
	c.wind_floor = wind_floor
	c.night = night
	c.night_seconds = night_seconds
	c.night_every = night_every
	c.night_gain = night_gain
	c.night_left = night_left
	c.think = think
	c.night_out = night_out
	c.night_lost = night_lost
	c.drum = drum
	c.drum_left = drum_left
	c.drum_lost = drum_lost
	c.shadow_pace = shadow_pace
	c.shadow_delay = shadow_delay
	c.shadow_path = shadow_path.duplicate()
	c.shadow_at = shadow_at
	c.shadow_lost = shadow_lost
	c._stood = _stood
	c.now = now
	c.missteps = missteps
	c.steps = steps
	c.max_combo = max_combo
	c.items_taken = items_taken
	c.finished = finished
	c.won = won
	c.stuck_at = stuck_at
	return c

## 从头走到结束（过了、步数用完又没处去、灯灭了、或者走得比 limit 步还多）
func run(limit: int = 500) -> Dictionary:
	while not finished and steps < limit:
		var before := steps
		var t := next_move()
		if t == pos:
			# 刚放了一盏灯（步数记了），不是卡住，接着走
			if steps != before: continue
			finished = true
			won = false
			break
		land(t)
	return result()

## 这一局的结果
func result() -> Dictionary:
	return {"won": won, "missteps": missteps, "steps": steps, "max_combo": max_combo, "items": items_taken,
		"placed": placed, "night_out": night_out, "night_lost": night_lost, "moves": moves, "got": got,
		"drum_lost": drum_lost, "drum_left": drum_left, "shadow_lost": shadow_lost, "shadow_at": shadow_at}
