class_name VersusPicker extends Control
## 标题页的"对战"选择面板。
## 左边一列是对战的五种玩法（scripts/versus/），右边是鼠标停着的那个的说明；
## 点"开战"就用现在看着的这个开局（记进 Game.versus），去选同伴；按"返回"收起。
## 面板由 TitleControl 建出来，挂在 CanvasLayer/TitleControl 下；显示和收起都由 TitleControl 通知。
## 卡片、字体、按钮和"难度"那个面板（ruleset_picker.gd）是同一套。

signal chosen(id: String)      ## 按了"开战"
signal closed                  ## 按了"返回"

# ---- 版面 ----
# 卡片是固定大小、钉在画面正中的对话框，里面的东西只和卡片有关系（没有会变宽变窄的邻居，棋盘也压不到这里），
# 所以"卡片里怎么排"用三条容器：标题条、正文两栏、底栏。下面这些数只定"卡片多大、几条边距"，
# 每个控件落在哪儿由容器算——改一个按钮的宽窄不会把别的挤走，说明再长也压不到返回按钮
const CARD_SIZE := Vector2(940, 530)
const TITLE := "对战"
const TITLE_Y := 62.0                    # 标题条的顶离卡片顶多远
const BODY_TOP := 112.0                  # 正文（左栏列表 + 右栏说明）的顶、离卡片左右边、离底栏
const BODY_LEFT := 63.0
const BODY_RIGHT := 78.0
const BODY_BOTTOM := 142.0
const LIST_W := 170.0                    # 左栏：玩法列表多宽
const OPTION_H := 44.0                   # 一个玩法一行
const OPTION_GAP := 8
const OPTION_SIZE := 38
const TEXT_X := 12.0                     # 玩法名字离按钮左边多远（给选中标记让地方）
const LIST_DIVIDER_GAP := 29.0           # 列表和竖线之间
const COLUMN_GAP := 28.0                 # 竖线和右栏之间
const RIGHT_GAP := 15.0                  # 右栏里：名字和说明之间
const RIGHT_W := 570.0                   # 右栏多宽（剩下多少就是多少：940-63-78-… ）
const NAME_SIZE := 40
const SUMMARY_SIZE := 25
const SUMMARY_SPACING := 10
const FOOTER_LEFT := 73.0                # 底栏：离卡片左右边、离底边；返回在左、开战在右
const FOOTER_BOTTOM := 87.0                # 卡片的内沿离底边 57 像素；按钮底下要再留出十来像素，圆角才不吃到按钮角
                                          # （以前是 57，正好压在内框线上——那张卡片以前没有量具，没被发现）
const RETURN_W := 200.0
const GO_W := 240.0
const BUTTON_H := 55.0

const IDLE := Color(0.40234375, 0.40234375, 0.40234375)   # 按钮主题里平时的灰
const HOVER := Color(1, 1, 1)
const LOOKING := Color(1.0, 0.84, 0.55)                   # 右边正在看的那个：烛火的颜色
const BACK_ICON := preload("res://assets/sprites/ui/actions/back.png")

var _card: Control
var _heading: Label
var _name_label: Label
var _summary: Label
var _go: Button
var _return_button: Button
var _buttons: Array[Button] = []         # 和 VersusBase.IDS 一一对应
var _looking := 0                        # 右边显示的是第几个

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP     # 挡住落在卡片外面的点击
	visible = false
	_build()

func open() -> void:
	_refresh()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)

func close() -> void:
	visible = false

## 右边改成看第 i 个（从 0 数起）。鼠标停在哪个玩法上、点了哪个，都是看哪个
func _look(i: int) -> void:
	_looking = clampi(i, 0, _buttons.size() - 1)
	_refresh()

## 排查用：让面板看着第 i 个（调试遥控调）
func debug_look(i: int) -> void:
	_look(i - 1)

func _make_option(i: int) -> Button:
	var id: String = VersusBase.IDS[i]
	var b := Tutorial.BUTTON.instantiate() as Button
	b.name = "VersusOption_" + id
	b.custom_minimum_size = Vector2(LIST_W, OPTION_H)
	b.add_theme_font_size_override("font_size", OPTION_SIZE)
	b.text = VersusBase.NAMES[id]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := StyleBoxEmpty.new()
		box.content_margin_left = TEXT_X
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(_look.bind(i))
	b.mouse_entered.connect(_look.bind(i))
	_buttons.append(b)
	return b

## 名字的颜色和右栏都按"现在看的是哪个"刷一遍
func _refresh() -> void:
	for i in _buttons.size():
		var b := _buttons[i]
		var idle: Color = LOOKING if i == _looking else IDLE
		# 点过的按钮会一直占着焦点，文字用的是"焦点"那个颜色：各种状态的颜色都写明白
		b.add_theme_color_override("font_color", idle)
		b.add_theme_color_override("font_focus_color", idle)
		b.add_theme_color_override("font_hover_color", HOVER)
		b.add_theme_color_override("font_pressed_color", HOVER)
		b.add_theme_color_override("font_hover_pressed_color", HOVER)
	var id: String = VersusBase.IDS[_looking]
	_name_label.text = VersusBase.NAMES[id]
	_summary.text = VersusBase.SUMMARIES[id]

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_card = Tutorial.make_card(self, CARD_SIZE)
	_card.name = "VersusCard"

	# 标题条：卡片顶上一条，字居中
	var title_strip := _strip("TitleStrip", Control.PRESET_TOP_WIDE)
	title_strip.add_theme_constant_override("margin_top", int(TITLE_Y))
	_heading = Tutorial.make_label(46, Color(1, 1, 1))
	_heading.name = "VersusTitle"
	_heading.text = TITLE
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_strip.add_child(_heading)

	# 正文：左栏（玩法列表 + 竖线）| 右栏（名字、说明）。竖线跟着列表一样高：它和列表包在左边这一格里
	var body := _strip("Body", Control.PRESET_FULL_RECT)
	body.add_theme_constant_override("margin_left", int(BODY_LEFT))
	body.add_theme_constant_override("margin_top", int(BODY_TOP))
	body.add_theme_constant_override("margin_right", int(BODY_RIGHT))
	body.add_theme_constant_override("margin_bottom", int(BODY_BOTTOM))
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", int(COLUMN_GAP))
	body.add_child(columns)

	var list_group := HBoxContainer.new()
	list_group.name = "ListGroup"
	list_group.size_flags_vertical = Control.SIZE_SHRINK_BEGIN      # 只占列表那么高，不跟着正文撑满
	list_group.add_theme_constant_override("separation", int(LIST_DIVIDER_GAP))
	columns.add_child(list_group)
	var options := VBoxContainer.new()
	options.name = "VersusOptions"
	options.custom_minimum_size = Vector2(LIST_W, 0)
	options.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	options.add_theme_constant_override("separation", OPTION_GAP)
	list_group.add_child(options)
	for i in VersusBase.IDS.size():
		options.add_child(_make_option(i))
	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.color = Color(Tutorial.MINT, 0.35)
	divider.custom_minimum_size = Vector2(2, 0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_group.add_child(divider)

	var right := VBoxContainer.new()
	right.name = "Right"
	right.custom_minimum_size = Vector2(RIGHT_W, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL      # 右栏吃掉剩下的宽度（不然只拿到字的最小宽，挤成一条缝）
	right.add_theme_constant_override("separation", int(RIGHT_GAP))
	columns.add_child(right)
	_name_label = Tutorial.make_label(NAME_SIZE, Color(1, 1, 1))
	_name_label.name = "VersusName"
	right.add_child(_name_label)
	_summary = Tutorial.make_label(SUMMARY_SIZE, Tutorial.INK)
	_summary.name = "VersusSummary"
	_summary.label_settings.line_spacing = SUMMARY_SPACING
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_summary)

	# 底栏：返回在左、开战在右，中间撑开
	var footer := _strip("Footer", Control.PRESET_FULL_RECT)
	# 底栏是卡片底下一条固定高的带：上边从"按钮高 + 下边距"之上开始，下边贴卡片底
	footer.anchor_top = 1.0
	footer.offset_top = -(BUTTON_H + FOOTER_BOTTOM)
	footer.offset_bottom = 0.0
	footer.add_theme_constant_override("margin_left", int(FOOTER_LEFT))
	footer.add_theme_constant_override("margin_right", int(FOOTER_LEFT))
	footer.add_theme_constant_override("margin_bottom", int(FOOTER_BOTTOM))
	var row := HBoxContainer.new()
	row.name = "Row"
	footer.add_child(row)
	_return_button = Tutorial.BUTTON.instantiate() as Button
	_return_button.name = "VersusReturnButton"
	_return_button.text = "返回"
	_return_button.icon = Tutorial.icon_texture(BACK_ICON)
	_return_button.add_theme_constant_override("icon_max_width", 34)
	_return_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_return_button.custom_minimum_size = Vector2(RETURN_W, BUTTON_H)
	_return_button.pressed.connect(func() -> void: closed.emit())
	row.add_child(_return_button)
	var gap := Control.new()
	gap.name = "Gap"
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	_go = Tutorial.BUTTON.instantiate() as Button
	_go.name = "VersusGoButton"
	_go.text = "开战"
	_go.custom_minimum_size = Vector2(GO_W, BUTTON_H)
	_go.pressed.connect(func() -> void: chosen.emit(VersusBase.IDS[_looking]))
	row.add_child(_go)

## 卡片里的一条容器：铺在卡片的某一段上，只认边距
func _strip(node_name: String, preset: int) -> MarginContainer:
	var strip := MarginContainer.new()
	strip.name = node_name
	strip.set_anchors_and_offsets_preset(preset)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(strip)
	return strip

## 排查用：把面板上的东西逐个量一遍（卡片坐标），看有没有出框、互相压着。面板开着的时候调
##   call versus_picker.gd debug_picker_layout
func debug_picker_layout() -> String:
	if not visible:
		return "面板没开着"
	var items: Array = []
	_add_text(items, "标题", _heading)
	_add_text(items, "名字", _name_label)
	_add_text(items, "说明", _summary)
	for i in _buttons.size():
		items.append(["玩法%d" % i, _rect_in_card(_buttons[i]), true])
	items.append(["返回", _rect_in_card(_return_button), true])
	items.append(["开战", _rect_in_card(_go), true])
	return Tutorial.check_layout(CARD_SIZE, items)

func _add_text(items: Array, what: String, label: Label) -> void:
	var rect := Tutorial.text_rect(label)
	items.append([what, Rect2(_to_card(rect.position), rect.size), false])

func _rect_in_card(c: Control) -> Rect2:
	return Rect2(_to_card(c.global_position), c.size)

func _to_card(p: Vector2) -> Vector2:
	return _card.get_global_transform().affine_inverse() * p
