class_name LeaderBoardContainerControl extends Control
## 成绩列表。原来会把成绩上传到原作者的服务器、再拉取全球排行榜；
## 这是个独立的新游戏，不再联网，只显示保存在本机的最好成绩（每个模式、每一档难度、每个角色各一条）。
## 挂在两处，排法不一样：标题页「纪录」页是场景里定死的（32 号字、每样占一格，几条都列）；
## 结算面板里卡片右半边只有四百来像素宽，所以字小一号、不写名次、最多列几条（compact，见 scripts/final_score_control.gd）。
const LEADERBOARD_CONTROL = preload("res://scenes/uis/leaderboard_control.tscn")

const ROW_H := 50.0                    # 一条多高（scenes/uis/leaderboard_control.tscn 里定的）
const COMPACT_SIZE := 28               # 结算面板里每一条的字号
const COMPACT_SEP := -8                # 结算面板里行和行之间（标题页是 -6）
const COMPACT_TEXT_X := 62.0           # 结算面板里：字从头像后面多远开始（头像 50 宽）
const COMPACT_GAP := 16                # 结算面板里：名字、关卡、成绩之间
const COMPACT_EMPTY_H := 36.0          # 结算面板里一条成绩都没有的时侯，"还没有纪录"这一行多高
const MARK := Color(1.0, 0.84, 0.55)   # 结算面板里刚打的这一局：染成烛火的颜色（标题页那边的做法是整条轮着变色闪）

@onready var v_box_container: VBoxContainer = $VBoxContainer
@onready var loading_label: Label = $LoadingLabel
@onready var no_response_label: Label = $NoResponse

var scores: Array[LeaderboardControl]
## 刚打完的那一局的记录键，用来在列表里标出这一局
var current_key := ""
## 结算面板里用它：字小一号、不写名次，最多列 max_rows 条（0 是不限），刚打的这一局所在的模式排前面
var compact := false
var max_rows := 0

func _ready() -> void:
	v_box_container.set_visible(false)

## key 是刚打完的那一局的记录键，给了就在列表里标出它。以前是列完了另调 set_current 标；
## 现在条数有限的时侯要挑哪几条，得先知道这一局是哪个模式的
func update(key := "") -> void:
	current_key = key
	for child in v_box_container.get_children(): child.queue_free()
	scores.clear()
	loading_label.set_visible(false)

	# 每条记录的键是 "模式/难度id/角色id"
	var rows := []
	for record_key in Game.best_records:
		var parts := (record_key as String).split("/")
		if parts.size() != 3: continue
		var character: CharacterResource = Game.get_character_resource_by_id(parts[2])
		if not character: continue
		var rec: Dictionary = Game.best_records[record_key]
		rows.append({
			"key": record_key, "mode": int(parts[0]), "score": int(rec["score"]), "level": int(rec["level"]),
			"character": character, "tier": parts[1],
		})
	# 主线在前、无尽在后；同一个模式里分数高的在前
	rows.sort_custom(func(a, b):
		if a.mode != b.mode: return a.mode < b.mode
		return a.score > b.score
	)
	if compact and max_rows > 0 and rows.size() > max_rows:
		rows = _pick(rows)

	no_response_label.set_visible(rows.is_empty())
	v_box_container.set_visible(not rows.is_empty())
	if compact: _fit_compact()
	if rows.is_empty(): return

	var rank := 0
	var last_mode := -1
	for row in rows:
		if row.mode != last_mode:
			last_mode = row.mode
			rank = 1
		else:
			rank += 1
		var new_score = LEADERBOARD_CONTROL.instantiate() as LeaderboardControl
		v_box_container.add_child(new_score)
		new_score.load_character(row.character)
		new_score.score_label.text = str(row.score)
		# 模式后面跟着这一局是哪一档难度打的（"巡夜 · 困难"）。难度认不出（删掉的旧档）就只写模式
		var tier_title := ""
		for r in Game.rulesets:
			if r.id == row.tier: tier_title = r.title
		new_score.name_label.text = ("长夜" if row.mode == Game.GameMode.ENDLESS else "巡夜") + ("" if tier_title == "" else " · " + tier_title)
		new_score.rank_label.text = str("#", rank)
		new_score.level_label.text = str("第 ", row.level, " 更" if row.mode == Game.GameMode.ENDLESS else " 关")
		new_score.background.set_visible(rank % 2 == 0)
		new_score.run_id = 1 if row.key == current_key else 0
		if compact: _make_compact(new_score)
		scores.append(new_score)
	set_current(current_key)
	if compact: _fit_compact()

## 结算面板里只列 max_rows 条：刚打的这一局所在的模式排最前（这一局自己的那一条一定要在），其余照原来的次序
func _pick(rows: Array) -> Array:
	var mode := -1
	if current_key != "": mode = int(current_key.split("/")[0])
	var ordered: Array = []
	for mine in 2:
		for row in rows:
			if (row.mode == mode) == (mine == 0): ordered.append(row)
	var kept: Array = ordered.slice(0, max_rows)
	var has_current := func(row): return row.key == current_key
	if current_key != "" and not kept.any(has_current):
		for row in rows:
			if row.key == current_key:
				kept[maxi(kept.size() - 1, 0)] = row
	return kept

## 结算面板里的一条：字小一号；不写名次（头像后面直接是名字）；名字占掉多余的宽，关卡、成绩靠右。
## 标题页那边是每样占一格定宽的："巡夜 · 非常困难"这样的名字会溢到"第 N 关"上，一条要五百来像素宽，卡片右半边放不下
func _make_compact(row: LeaderboardControl) -> void:
	row.rank_label.visible = false
	for l in [row.name_label, row.level_label, row.score_label]:
		l.label_settings = l.label_settings.duplicate()      # 字的设置是几条共用的一份，改字号只改这一条
		l.label_settings.font_size = COMPACT_SIZE
	row.name_label.custom_minimum_size.x = 0.0
	row.name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.level_label.custom_minimum_size.x = 0.0
	row.score_label.custom_minimum_size.x = 0.0
	var text: HBoxContainer = row.get_node("Control")
	text.offset_left = COMPACT_TEXT_X
	text.add_theme_constant_override("separation", COMPACT_GAP)

## 结算面板里列表要多大：每一条一样宽（照最宽的那条），下面好让关卡、成绩对齐；高度照条数。
## 标题页那边不用管：列表多大是场景里定死的。要在条都建好了以后调（先知道最宽的多宽），没有条的时侯也调一回
func _fit_compact() -> void:
	# "纪录"写在列表上面这一行，列表自己带的那个标题不用了；一条都没有的时侯那句话跟着字小一号、写成一行，占满整块
	(get_node("Title") as Label).visible = false
	if no_response_label.label_settings.font_size != COMPACT_SIZE:
		no_response_label.label_settings = no_response_label.label_settings.duplicate()
		no_response_label.label_settings.font_size = COMPACT_SIZE
		no_response_label.label_settings.font_color = Tutorial.MINT
		no_response_label.text = "还没有纪录"
	no_response_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	no_response_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# 一条都没有的时侯这一块就是那句话那么宽（场景里它是按一块 264 宽的地方摆的，照那个宽会探出卡片）
	var widest := 0.0
	if scores.is_empty(): widest = no_response_label.get_minimum_size().x
	for row in scores:
		widest = maxf(widest, (row.get_node("Control") as Control).get_combined_minimum_size().x + COMPACT_TEXT_X)
	for row in scores:
		row.custom_minimum_size = Vector2(widest, ROW_H)
	v_box_container.add_theme_constant_override("separation", COMPACT_SEP)
	v_box_container.offset_bottom = 0.0
	var h := COMPACT_EMPTY_H
	if not scores.is_empty():
		h = 2.0 + scores.size() * (ROW_H + COMPACT_SEP) - COMPACT_SEP
	custom_minimum_size = Vector2(widest, h)

func set_current(key):
	current_key = key
	for new_score in scores:
		var mine: bool = new_score.run_id == 1
		new_score.is_current = mine and not compact
		new_score.tint = MARK if (mine and compact) else Color.WHITE
