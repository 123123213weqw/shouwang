class_name FinalScoreControl extends Control
## 一局打完的结算面板：没过（"灯火暗了"；更鼓响了、被影子追上了的时侯写原因）、守到天明、对战的输赢，都在这一张卡片上。
## 卡片和标题页「难度」「对战」那两张是一个搭法（Tutorial.make_card 的底和边框），里面用容器分区，
## 改一个按钮的宽窄不会把别的挤走（同 scripts/uis/versus_picker.gd）。从上到下四条：
##   标题    这一局的结果。守到天明的时侯字的两边各一颗星
##   小字条  难度的加减器"难度 ‹ 中等 ›"，旁边一句小字（"再守这一关还剩 3 次""守到了第 6 更""3 比 1"）。没有就不占地方
##   正文    左栏：同伴的头像、这一局的分数；一道竖线；右栏："纪录"和本机的最好成绩（最多几条）。对战的局不记成绩，没有右栏
##   底栏    再守这一关（有的档才有）、重来、角色、主菜单，一排
## 加减器、"再守这一关"和小字是 main.gd 放进来的（换难度、重来这些事归它管），这儿只管它们落在哪一条上。
## scenes/hud.tscn 里存的是字、头像、按钮这些东西本身，位置不在场景里定：一出来就挪进卡片里的容器（见 _build_card）。
## 以前是各块各定各的位置、没有底板，直接浮在压暗的棋盘上——左下一栏分数和一列按钮，正中一块纪录列表，
## 两行的标题都是 64 号字、横着甩出老远，顶栏、技能槽还从四角露出来（2026-12-03 改成卡片）

const CARD_SIZE := Vector2(940, 580)    # 同玩法卡片。画面是 1152×720（掌机）到 1152×648（16:9），卡片放在正中
const EDGE_LEFT := 63.0                 # 卡片里的东西离卡片左边、顶、右边（同对战卡片）
const EDGE_TOP := 64.0
const EDGE_RIGHT := 78.0
const EDGE_BOTTOM := 87.0               # 离卡片底边。卡片的内沿在 57，按钮底下再留三十来像素，圆角才不吃到按钮角（同对战卡片）
const FOOTER_INSET := 10.0              # 底栏再往里收一点：按钮的左下角离左下角那段弧远一些
const TITLE_GAP := 8.0                  # 标题和小字条之间
const SUB_GAP := 16.0                   # 小字条和正文之间
const FOOTER_GAP := 16.0                # 正文和底栏之间
const SUB_ITEM_GAP := 36.0              # 小字条里：加减器和小字之间
const COLUMN_GAP := 31.0                # 左栏、竖线、右栏之间
const FACE_SIZE := Vector2(86.0, 96.0)  # 头像连框多大。场景里头 68×96、框 85×78，都围着同一个点
const SCORE_GAP := 6.0                  # 头像和"分数"之间
const BUTTON_H := 55.0                  # 底栏的按钮多高
const BUTTON_GAP := 16.0
const BUTTON_SIZE := 44                 # 底栏按钮的字号（按钮主题里是 54：四个排一排放不下）
const RETRY_W := 240.0                  # "再守这一关"多宽（五个字，别的按钮两个字、三个字，平分剩下的）
const RECORD_ROWS := 4                  # 右栏最多列几条
const RECORD_HEAD_SIZE := 28            # "纪录"两个字的字号
const RECORD_GAP := 6.0                 # "纪录"和列表之间
const SCORE_COLOUR := Color(0.62, 0.62, 0.62)   # "分数"两个字的灰。场景里那个 0.36 是配原来那块底板的，卡片上太暗
const DIM := Color(0, 0, 0, 0.72)       # 卡片后面压暗棋盘的那一层（场景里是 0.86 的深灰，压得棋盘一点都看不见）
const STAR_W := 47.0                    # 守到天明的星多大（场景里就是这么大）、离字多远
const STAR_H := 41.0
const STAR_GAP := 22.0

@onready var main:Main = $/root/Main
@onready var character_texture: TextureRect = $ScoreContainer/CharacterControl/CharacterTexture
@onready var final_score_label: Label = $ScoreContainer/Control/FinalScoreLabel
@onready var restart_button: Button = $ScoreContainer/ButtonsContainer/RestartButton
@onready var characters_button: Button = $ScoreContainer/ButtonsContainer/CharactersButton
@onready var main_menu: Button = $ScoreContainer/ButtonsContainer/MainMenu
@onready var game_over: Label = $Panel/GameOver
@onready var completed: Label = $Panel/Completed

var card: Control                                       # 那张卡片（量版面用的坐标都是卡片里的）
var sub_row: HBoxContainer                               # 小字条：main.gd 把难度加减器、小字放进来
var buttons_container: HBoxContainer                     # 底栏：重来、角色、主菜单；main.gd 把"再守这一关"放在最前头
var leader_board: LeaderBoardContainerControl            # 右栏的成绩列表（标题页「纪录」页用的是同一个，排法不同）
var _score_title: Label
var _records_heading: Label
var _divider: ColorRect


func _ready():
	leader_board = $LeaderBoardContainerControl
	_build_card()
	character_texture.material.set("shader_parameter/texture_albedo", Game.selected_character.head_sprite)
	restart_button.pressed.connect(main.restart)
	characters_button.pressed.connect(func():
		SceneManager.load_character_select()
	)
	main_menu.pressed.connect(func():
		SceneManager.load_title()
	)

## 分数一个数字一个数字地报，报完了底栏的按钮才出来
func animate():
	buttons_container.set_visible(false)
	final_score_label.text = ""
	for c in str(main.score).split():
		await get_tree().create_timer(0.3).timeout
		final_score_label.text += c
	await get_tree().create_timer(0.5).timeout
	buttons_container.set_visible(true)


# ================================================================ 搭卡片

func _build_card() -> void:
	var dim := StyleBoxFlat.new()
	dim.bg_color = DIM
	($Panel as Panel).add_theme_stylebox_override("panel", dim)

	card = Tutorial.make_card(self, CARD_SIZE)
	card.name = "OverCard"

	# 整张卡片是一竖条，四条从上到下；每条多高由里面的东西定，正文把剩下的都占上
	var page := MarginContainer.new()
	page.name = "Page"
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", int(EDGE_LEFT))
	page.add_theme_constant_override("margin_top", int(EDGE_TOP))
	page.add_theme_constant_override("margin_right", int(EDGE_RIGHT))
	page.add_theme_constant_override("margin_bottom", int(EDGE_BOTTOM))
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(page)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(column)

	# ---- 标题。两个标签平时只露一个：没过的、守到天明的
	for l: Label in [game_over, completed]:
		_move(l, column)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	completed.size_flags_horizontal = Control.SIZE_SHRINK_CENTER     # 字多宽它就多宽：两颗星贴着字的两边
	_place_stars()
	column.add_child(_gap("TitleGap", TITLE_GAP))

	# ---- 小字条：居中一行。加减器和小字是 main.gd 稍后放进来的（_add_over_panel_bits）
	sub_row = HBoxContainer.new()
	sub_row.name = "SubRow"
	sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_row.add_theme_constant_override("separation", int(SUB_ITEM_GAP))
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(sub_row)
	column.add_child(_gap("SubGap", SUB_GAP))

	# ---- 正文：左栏（头像、分数）| 竖线 | 右栏（纪录）。两栏里的东西都是竖着居中的：右栏的条数多少不一样，
	#      可两栏的中线总是同一条
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", int(COLUMN_GAP))
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)

	var left := VBoxContainer.new()
	left.name = "Score"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL     # 右栏有多宽是定死的，剩下的都归左栏（右栏藏起来的时侯就是整张卡片）
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", int(SCORE_GAP))
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(left)
	# 头像：场景里它是个 32×32 的点，头和框都是围着这个点探出去的。进了容器得让它老老实实占一块 86×96 的地方
	var face: Control = $ScoreContainer/CharacterControl
	face.custom_minimum_size = FACE_SIZE
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for t: TextureRect in face.get_children():
		t.offset_left = 0.0
		t.offset_top = 0.0
		t.offset_right = 0.0
		t.offset_bottom = 0.0
	_move(face, left)
	_score_title = $ScoreContainer/Control/Label
	_move(_score_title, left)
	_score_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_title.label_settings.font_color = SCORE_COLOUR
	_move(final_score_label, left)
	final_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_divider = ColorRect.new()
	_divider.name = "Divider"
	_divider.color = Color(Tutorial.MINT, 0.35)
	_divider.custom_minimum_size = Vector2(2.0, 0.0)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_divider)

	var right := VBoxContainer.new()
	right.name = "Records"
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", int(RECORD_GAP))
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(right)
	_records_heading = Tutorial.make_label(RECORD_HEAD_SIZE, Tutorial.MINT)
	_records_heading.name = "RecordsHeading"
	_records_heading.text = "纪录"
	right.add_child(_records_heading)
	_move(leader_board, right)
	leader_board.compact = true
	leader_board.max_rows = RECORD_ROWS
	# 对战的局不记成绩，main.gd（versus_base.gd）把列表藏起来：标题、竖线跟着藏
	leader_board.visibility_changed.connect(_on_records_visibility)
	_on_records_visibility()

	# ---- 底栏：一排按钮。"再守这一关"五个字占固定的一块，别的平分剩下的
	column.add_child(_gap("FooterGap", FOOTER_GAP))
	var footer := MarginContainer.new()
	footer.name = "Footer"
	footer.add_theme_constant_override("margin_left", int(FOOTER_INSET))
	footer.add_theme_constant_override("margin_right", int(FOOTER_INSET))
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	buttons_container = HBoxContainer.new()
	buttons_container.name = "ButtonsContainer"
	buttons_container.add_theme_constant_override("separation", int(BUTTON_GAP))
	footer.add_child(buttons_container)
	for b: Button in [restart_button, characters_button, main_menu]:
		_move(b, buttons_container)
		_style_footer_button(b, 0.0)

	# 场景里原来装这几样的壳子，空了，收走
	for shell in [$ScoreContainer/Control, $ScoreContainer/ButtonsContainer, $ScoreContainer]:
		shell.queue_free()

## 把场景里的一样东西挪进卡片里的容器。它在场景里的位置是定死的，进了容器就由容器排
func _move(node: Node, box: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	box.add_child(node)

## 两条之间的一段空白，多高由调用的人给
func _gap(node_name: String, h: float) -> Control:
	var g := Control.new()
	g.name = node_name
	g.custom_minimum_size = Vector2(0.0, h)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

## 守到天明的两颗星：一颗贴在字的左边、一颗贴在右边。场景里它们是按那个 192 宽的字框定的，
## 字框缩成字那么宽以后照旧那么摆会压在字上，所以在这儿按字的两头重新定
func _place_stars() -> void:
	var stars := completed.get_children()
	if stars.size() < 2:
		return
	var left: Control = stars[0]
	var right: Control = stars[1]
	for star: Control in [left, right]:
		star.set_anchor(SIDE_TOP, 0.5)
		star.set_anchor(SIDE_BOTTOM, 0.5)
		star.offset_top = -STAR_H / 2.0
		star.offset_bottom = STAR_H / 2.0
	left.set_anchor(SIDE_LEFT, 0.0)
	left.set_anchor(SIDE_RIGHT, 0.0)
	left.offset_left = -(STAR_GAP + STAR_W)
	left.offset_right = -STAR_GAP
	right.set_anchor(SIDE_LEFT, 1.0)
	right.set_anchor(SIDE_RIGHT, 1.0)
	right.offset_left = STAR_GAP
	right.offset_right = STAR_GAP + STAR_W

func _on_records_visibility() -> void:
	_records_heading.visible = leader_board.visible
	_divider.visible = leader_board.visible

## 底栏里放一个按钮（它得还没有爹）。fixed_width 给了就占这么宽（"再守这一关"），不给就和别的按钮平分这一排。
## at 是排在第几个（-1 是最后）
func add_footer_button(b: Button, at := -1, fixed_width := 0.0) -> void:
	buttons_container.add_child(b)
	if at >= 0:
		buttons_container.move_child(b, at)
	_style_footer_button(b, fixed_width)

## 底栏里的按钮长什么样：字居中、44 号、55 高。fixed_width 给了就占这么宽，不给就和别的按钮平分这一排
func _style_footer_button(b: Button, fixed_width: float) -> void:
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", BUTTON_SIZE)
	b.custom_minimum_size = Vector2(fixed_width, BUTTON_H)
	if fixed_width <= 0.0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## 小字条上的那句话。露不露、写什么由调用的人管（main.gd）
func set_note(l: Label) -> void:
	sub_row.add_child(l)


# ================================================================ 给调试遥控用

## 排查用（自动测试的步骤文件调它）：结算面板出来、底栏的按钮露面以后，把卡片上的东西逐个量一遍（卡片里的坐标），
## 看有没有出框、互相压着。字量的是字真正占的那一块，按钮量整个按钮；加减器那一行把它里面的箭头、档名各量一样
##   call final_score_control.gd debug_layout
func debug_layout() -> String:
	if not visible:
		return "RESULT 结算面板版面：没过，结算面板没出来"
	if not buttons_container.visible:
		return "RESULT 结算面板版面：没过，底栏的按钮还没露面（分数还没报完？）"
	var items: Array = []
	for l: Label in [game_over, completed]:
		if l.visible and l.text != "":
			items.append(["标题", _in_card(Tutorial.text_rect(l)), false])
	for c in sub_row.get_children():
		if c is Control and c.visible:
			_add_row_items(items, c)
	items.append(["头像", _rect_in_card(character_texture.get_parent()), false])
	items.append(["分数", _in_card(Tutorial.text_rect(_score_title)), false])
	items.append(["这一局的分数", _in_card(Tutorial.text_rect(final_score_label)), false])
	if leader_board.visible:
		items.append(["纪录", _in_card(Tutorial.text_rect(_records_heading)), false])
		if leader_board.scores.is_empty():
			items.append(["还没有纪录", _in_card(Tutorial.text_rect(leader_board.no_response_label)), false])
		for i in leader_board.scores.size():
			var row: LeaderboardControl = leader_board.scores[i]
			items.append(["纪录%d 的名字" % (i + 1), _in_card(Tutorial.text_rect(row.name_label)), false])
			items.append(["纪录%d 的关卡" % (i + 1), _in_card(Tutorial.text_rect(row.level_label)), false])
			items.append(["纪录%d 的成绩" % (i + 1), _in_card(Tutorial.text_rect(row.score_label)), false])
	for b in buttons_container.get_children():
		if b is Button and b.visible:
			items.append([b.text, _rect_in_card(b), true])
	return Tutorial.check_layout(CARD_SIZE, items)

## 加减器那一行：把它里面的"难度"、两个箭头、档名各量一样；小字量字
func _add_row_items(items: Array, row: Control) -> void:
	if row is HBoxContainer:
		for c in row.get_children():
			if c is Control and c.visible:
				items.append(["%s 的 %s" % [row.name, c.name], _rect_in_card(c), false])
	elif row is Label:
		items.append(["小字", _in_card(Tutorial.text_rect(row)), false])

func _rect_in_card(c: Control) -> Rect2:
	return Rect2(_to_card(c.global_position), c.size)

func _in_card(r: Rect2) -> Rect2:
	return Rect2(_to_card(r.position), r.size)

func _to_card(p: Vector2) -> Vector2:
	return card.get_global_transform().affine_inverse() * p
