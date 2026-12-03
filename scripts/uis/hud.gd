class_name Hud extends Control
## 关卡里画面上那一层界面：顶栏（弯箭头、关卡名、分数、规矩那一行）、连击区、技能槽，和盖在上面的结算、暂停菜单、解锁卡片。
## 这一层的节点都在 scenes/hud.tscn 里，按分区摆：
##   TopBar     MarginContainer → HBox：HudReturnButton | LevelName/LevelLabel（撑开）| TopRight（VBox：Control/分数框在上、RuleRow/规矩那一行在下）
##   LeftColumn MarginContainer → Row（HBox）：ComboControl（"x 几"和收到的小鱼，占左边固定那么宽）| StatusLine（对战的战况，平时藏着）
##   BottomBar  MarginContainer → Center：ActiveControl（技能槽）
##   Overlays   铺满：FinalScoreControl、Menu、UnlockControlContainer —— 这些是"盖在上面的"，不是摆在一角的
## 界面怎么组织只有 hud.tscn 知道。main.gd 不按路径取节点，只跟这一个对象打交道（hud.score_label、hud.rule_row…），
## 所以把某个控件挪个地方、再包一层容器，main.gd 一行都不用改。
## 位置常量（离边多远、之间隔多少）只在 hud.tscn 里，代码里一个都没有；各控件自己的脚本（combo_control.gd 这些）只管画什么。
## 往这一层临时加东西（玩法提示的飘字、对战的战况、选目标的标签）用 add_overlay()，它放进 Overlays，照样盖在棋盘上面。

@onready var top_bar: MarginContainer = $TopBar
@onready var row: HBoxContainer = $TopBar/Row
@onready var hud_return_button: Button = $TopBar/Row/HudReturnButton
@onready var level_label: Label = $TopBar/Row/LevelName/LevelLabel
@onready var score_box: Control = $TopBar/Row/TopRight/Control
@onready var score_label: Label = $TopBar/Row/TopRight/Control/ScoreLabel
@onready var rule_row: RuleHud = $TopBar/Row/TopRight/RuleRow
@onready var combo_control: ComboControl = $LeftColumn/Row/ComboControl
@onready var active_control: ActiveControl = $BottomBar/Center/ActiveControl
@onready var final_score_control: FinalScoreControl = $Overlays/FinalScoreControl
@onready var pause_menu: SettingsMenu = $Overlays/Menu
@onready var unlock_control_container: UnlockControlContainer = $Overlays/UnlockControlContainer
## 结算面板右栏的成绩列表。不按路径取：它开场就被挪进结算卡片里的容器了（final_score_control.gd 的 _build_card）
@onready var leader_board_container_control: LeaderBoardContainerControl = final_score_control.leader_board

## 关卡里那行规矩（更鼓、旗子、蜡烛）。main.gd 一直用 rule_hud 这个名字，留着它，省得几十处调用都改
var rule_hud: RuleHud:
	get:
		return rule_row

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE     # 这一层自己不挡棋盘：各容器各自设了 mouse_filter = 2（忽略）
	# 结算面板是一张居中的卡片：它出来的时侯把顶栏、连击区、技能槽收起来——四角再露着分数、步数、技能槽就显得乱。
	# 面板收回去的时侯都放回来（平时这三条自己是不藏的）
	final_score_control.visibility_changed.connect(_on_settle_visibility)

func _on_settle_visibility() -> void:
	for bars in [top_bar, $LeftColumn, $BottomBar]:
		bars.visible = not final_score_control.visible

## 把一个控件盖在整个画面上（铺满）。给它一个名字，方便按名字找到。放进 Overlays，排在最后（画在最上面）
func add_overlay(node: Control, node_name: String = "") -> Control:
	if node_name != "": node.name = node_name
	$Overlays.add_child(node)
	return node

## 对战的战况那一行（平时藏着）。它在连击区的右边：LeftColumn/Row 里连击区占左边固定那么宽、它撑开剩下的——
## 连击图标排得再宽也压不着它。调用的人只管给它字体、颜色，不用知道连击区在哪儿、有多宽
@onready var status_line: Label = $LeftColumn/Row/StatusLine

func show_status_line(font_size: int, colour: Color) -> Label:
	status_line.label_settings = LabelSettings.new()
	status_line.label_settings.font = Tutorial.FONT
	status_line.label_settings.font_size = font_size
	status_line.label_settings.font_color = colour
	# 描一圈边：主角跳到棋盘上排的时侯，"连击 ×N"的飘字会飘到这一行上来，没描边就看不清了
	status_line.label_settings.outline_size = 9
	status_line.label_settings.outline_color = Color(0.04, 0.06, 0.07)
	status_line.visible = true
	return status_line
