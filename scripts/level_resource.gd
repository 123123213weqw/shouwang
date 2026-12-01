class_name LevelResource extends Resource

## 一关的参数。棋盘用字符画写出来（map，格式见 BoardGen.parse_map），主线关卡用它。
## 无尽模式不在这里定义，它的棋盘和参数由 BoardGen 按关数现算。

@export var level_name := ""
@export var chapter := 1
@export var map: Array[String]

@export var base_color: Color
@export var max_moves_left:= 10        # 谜题关（见下面的 puzzle）自己带几步：进来就是这么多，难度档再加减。别的关不看它
@export var fish_before_end_portal:= 10
@export var starting_credits := 5
@export var deal_seed := 0        # 开局摆河灯用的随机种子：0 = 按关卡序号来（巡夜里每一关是固定的一局）

## 谜题关：灯和道具是关卡自己画在字符画上的（一格一件，见 BoardGen.MAP_THINGS 和 tools/gen_campaign.py），不经过生成器。
## 灯链断成几座灯岛，岛之间是只有某件道具才解得开的锁——难在哪里、要动哪根脑子，画的时候就定好了，
## 由 tools/puzzle_solver.gd 核对（解得出、每把钥匙都必须、不动脑的打法过不了）
@export var puzzle := false
## 这一关刮什么风（有风向的档才用）。零是不定，照种子算（连着两关不刮同一种风）。
## 谜题关自己定：逆风少跳半格，会把刚好够得着的一跳变得够不着，哪一关解得出不能靠种子碰运气（tools/puzzle_solver.gd 逐档核对）
@export var wind := Vector2i.ZERO
## 脆格碎了长不长回来。谜题关里是假的：过去就断，才是真的单向门（不限时的时侯长回来只要等 2.5 秒，构成不了约束）
@export var brittle_regrows := true
## 求解器算出来的一条解法：依次落地的格子（字符画的坐标）。真机机器人和测试照着它走一遍，核对"这一关真的过得去"
@export var solution: Array[Vector2i] = []
## solution 里哪几项（从 0 数）是放技能而不是跳：角色关的解法里技能是玩家主动放的。空的就是一路跳过去（守夜人的关）
@export var skill_steps: Array[int] = []
## 这一关最多放几次技能；-1 不限
@export var skill_limit := -1
## 货郎的担子里是什么：字符画里的一个字母（U 纸伞、L 莲蓬、B 食盒、H 斗笠……）。谜题关里由关卡指定，不随机；别的角色不看
@export var pedlar_item := ""
## 这一关是给哪个角色画的（角色资源的路径）；空的就是谁都能玩
@export var for_character: String = ""

## 这一关的规矩（更鼓、追影……，一条规矩一个文件，见 scripts/twists/）：玩法因此不一样。
## 数写在关卡里；难度档不添规矩，只管松紧（Ruleset 的 twist_time_mul、twist_chase_mul）。空的就是只有基本的规矩
@export var twists: Array[LevelTwist] = []

## 这一关带没带某条规矩（按 LevelTwist.id 找）。没有返回 null
func twist(id: String) -> LevelTwist:
	for t in twists:
		if t != null and t.id == id: return t
	return null

## 起点旁边只有一条能走的道是故意设计的（九曲的入口）：自动检查就不按"开局只有一条路可走"报错。
## 摆棋的会把头一盏灯摆在紧挨起点的那一格上，这一步不吃亏
@export var forced_start := false

## 岔路的图：地图分成几条道（每一道写成 Vector2i(头一行, 末一行)，两头都算；lanes_by_column 为真时是列）。
## 每条道各摆一条路线，水车只收一条道的灯数，走哪边由玩家自己挑（BoardGen.lane_boards）。不分道的图是空的
@export var lanes: Array[Vector2i] = []
@export var lanes_by_column := false

## 巡夜的关卡：一个目录里的每一个文件，按文件名排（c1_1、c1_2……c4_6，所以是章节、关数的顺序；一章别超过 9 关）。
## 一个都读不到返回空数组（调用的人留着场景里摆的那个列表当后备）
## 每个角色可以有一套自己的关卡：resources/campaign/<角色 id>/（角色 id 就是角色资源的文件名，见 CharacterResource.id）。
## for_character 给了、而且那个目录里有文件，就读那一套；不然读 resources/campaign/ 本身（谁都能玩的那一套）。
## 这样求解器、测试和游戏读到的是同一套
## 巡夜的关卡：共用目录（resources/campaign/）里的；这个角色有自己的一套（resources/campaign/<角色 id>/）就读那一套。
## 共用目录里生成出来的关（第 1、2 关，按角色自己的参数摆棋）谁都能玩，留在头里；画出来的谜题关各用各的——
## 所以有自己一套的角色是"共用的生成关 + 自己目录里的关"，关数和守夜人的一样
static func load_campaign(for_character: String = "") -> Array[LevelResource]:
	var base := "res://resources/campaign"
	var out := _load_dir(base)
	if for_character == "":
		return out
	var own_dir := base + "/" + for_character
	if not DirAccess.dir_exists_absolute(own_dir):
		return out
	var own := _load_dir(own_dir)
	if own.is_empty():
		return out
	var mixed: Array[LevelResource] = []
	for res in out:
		if not res.puzzle: mixed.append(res)            # 生成出来的关（不是谜题关）共用
	mixed.append_array(own)
	return mixed

## 一个目录里的关卡资源，按文件名排好
static func _load_dir(dir_path: String) -> Array[LevelResource]:
	var dir := DirAccess.open(dir_path)
	if dir == null: return []
	var names: Array[String] = []
	for f in dir.get_files():
		# 导出包里文字资源改存成二进制的，文件名后面多一个 .remap
		if f.ends_with(".tres") or f.ends_with(".tres.remap"):
			names.append(f.trim_suffix(".remap"))
	# 按序号排，不按字符串排：字符串排的话 ikk_10 会排到 ikk_2 前面
	names.sort_custom(func(a: String, b: String) -> bool: return _order_key(a) < _order_key(b))
	var out: Array[LevelResource] = []
	for f in names:
		var res := load(dir_path + "/" + f) as LevelResource
		if res != null and not res.map.is_empty(): out.append(res)
	return out

## 文件名里的序号补成四位数（ikk_9.tres → ikk_0009.tres），好按先后排。名字里没有数字的原样返回
static func _order_key(name: String) -> String:
	var re := RegEx.new()
	re.compile("^(.*_)(\\d+)((?:\\.tres)?)$")
	var m := re.search(name)
	if m == null: return name
	return "%s%04d%s" % [m.get_string(1), int(m.get_string(2)), m.get_string(3)]
