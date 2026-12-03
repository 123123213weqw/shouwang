extends Node
# 标题页的开关。标题页是一张长卷（scripts/uis/lab/lab_scroll.gd，UiLabBase 是三版共用的底）；这个节点开机就加载
#（project.godot 里的 UiLab），标题页一出来就把它挂到标题页的界面底下，所以游戏一进来看到的就是长卷——开机第一幕、
# 从游戏里回到标题页都一样。原来那个标题页（标志底下一列按钮）换下来了，标志留着当卷首的题字。
#
# 开场动画照旧播：它把标题页的标志从暗里亮出来，最后把菜单淡入；长卷其余的内容跟着那一次淡入一起出来（UiLabBase.showing）。
#
# 另外两版试验稿留着没删，平时不露面：一 · 提灯（lab_lantern.gd）、三 · 跳格子（lab_hops.gd）。环境变量 SW_UI_LAB=1 或 3
# 起来就打开那一版，左上角有换版的那几个字（F6 也轮着换）；SW_UI_LAB=2 起来就是长卷（和平常一样）。
# SW_UI_LAB=0 是反过来：开机起就不挂，看原来那个标题页——测试的那一套脚本（各份步骤、量棋盘、过关流程……）都是从
# 原来那一列按钮进的（click_btn PlayButton），长卷挂着的时候那列按钮是藏着的；tools/playtest/launch_v100.sh 默认带着它
#
# 调试遥控：
#   call autoload/ui_lab.gd debug_state
#   call autoload/ui_lab.gd debug_open 0        把长卷摘下来，看原来那个标题页；debug_open 1 / 2 / 3 打开哪一版（带换版的那几个字）
#   call autoload/ui_lab.gd debug_demo          按时间表演一遍
#   call autoload/ui_lab.gd debug_capture 22 20 接着录 22 秒、每秒 20 张：画面和声音一起录（见 start_capture）
# 环境变量（录片子用）：SW_UI_LAB=1 / 2 / 3 起来就打开哪一版；再加 SW_UI_DEMO=1（或 short）等一会儿自己演、自己录，
#   SW_UI_SECS、SW_UI_FPS 是录多长、每秒几张，SW_REC 是帧和声音存到哪儿，SW_UI_DEV（touch / desktop / pad）是提示按哪种设备显示
const VERSIONS := [
	preload("res://scripts/uis/lab/lab_lantern.gd"),
	preload("res://scripts/uis/lab/lab_scroll.gd"),
	preload("res://scripts/uis/lab/lab_hops.gd")]
const NAMES := ["提灯", "长卷", "跳格子"]
const TITLE := 2                  # 标题页用的是第几版

var lab: UiLabBase = null
var _want := 0                    # 环境变量 SW_UI_LAB 指定的第几版（0 是没指定）：只在头一回挂上去的时侯管用
var _never := false               # 环境变量 SW_UI_LAB=0：开机起就不挂，看原来那个标题页（换了一幕也不挂；调试遥控 debug_open 照旧能挂上）
var _hold := false                # 调试遥控摘下来了（debug_open 0）：这个标题页不再自己挂回去
var _seen: Node = null            # 上回见到的标题页：换了一个就解除上一条
var _rec: AudioEffectRecord       # 录声音：挂在主总线上的一个录音效果
var _rec_left := 0.0
var _rec_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var want := OS.get_environment("SW_UI_LAB")
	if want.is_valid_int():
		if int(want) == 0:
			_never = true
		else:
			_want = clampi(int(want), 0, VERSIONS.size())


func _process(delta: float) -> void:
	if not is_instance_valid(lab):
		lab = null                                   # 标题页整个换掉了（选了同伴进游戏、再回标题页）：挂在它上面的那一层跟着没了
	var scene := get_tree().current_scene as TitleControl
	if scene != _seen:
		_seen = scene
		_hold = false
	if lab == null and scene != null and not _hold and not _never:
		# 标题页出来了（开机第一幕、从游戏里回来都算），还没挂上：挂上
		var n := _want if _want > 0 else TITLE
		_want = 0
		open(n, n != TITLE)
		if OS.get_environment("SW_UI_DEMO") != "":
			_capture_and_demo()
	if _rec != null:
		_rec_left -= delta
		if _rec_left <= 0.0:
			_finish_capture()


func _input(event: InputEvent) -> void:
	# F6 轮着换：只在做试验、比着看的时侯（左上角有换版的那几个字）才认
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_F6 and is_instance_valid(lab) and lab.picking:
			open((lab.version % VERSIONS.size()) + 1, true)


## 把第 n 版（1 起）挂到标题页上；给 0 是摘下来，看原来那个标题页。
## with_chips 是左上角带上「一 · 二 · 三 · 原版」那几个字（比着看的时侯用）。返回一句话给遥控看
func open(n: int, with_chips := false) -> String:
	var scene := get_tree().current_scene as TitleControl
	if scene == null:
		return "不在标题页上"
	close()
	_hold = n < 1 or n > VERSIONS.size()
	if _hold:
		return "摘下来了：现在看的是原来那个标题页（调试遥控 debug_open %d 挂回去）" % TITLE
	var made: UiLabBase = VERSIONS[n - 1].new()
	made.picking = with_chips
	lab = made
	made.switcher = func(v: int) -> void: open(v, true)
	scene.ui_root.add_child(made)
	return "挂上了第 %d 版「%s」" % [n, NAMES[n - 1]]


## 摘下来。马上从树上摘（不等这一帧过完）：接着换一版挂上去的时侯，新的一版得在后头接手
func close() -> void:
	if not is_instance_valid(lab):
		lab = null
		return
	var old := lab
	lab = null
	# 让给原来的页面（设置、选人……）的时侯摘下来：那些页面也收起来，回到标题页本来的样子
	var scene := get_tree().current_scene as TitleControl
	if old.away and scene != null:
		scene.return_to_title()
	if old.get_parent() != null:
		old.get_parent().remove_child(old)
	old.queue_free()


## 录 seconds 秒：画面由 PadAdapter 存成一张张图（tools/playtest 里拼片子的那一套），声音挂在主总线上一起录，
## 存成同目录下的 lab<第几版>.wav。两个是在同一帧里开始的，拼的时侯不用对齐
func start_capture(seconds: float, fps: float) -> String:
	var dir := OS.get_environment("SW_REC")
	if dir == "":
		return "没设 SW_REC：帧和声音不知道存到哪儿"
	if not is_instance_valid(lab):
		return "标题页那一层没挂着"
	DirAccess.make_dir_recursive_absolute(dir)
	_rec = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _rec)
	_rec.set_recording_active(true)
	_rec_left = seconds + 0.6
	# 帧和声音的名字：lab<第几版>，带着设备录的（触屏、电脑、掌机各一段）后面再带上是哪一种
	var name := "lab%d" % lab.version
	match OS.get_environment("SW_UI_DEV"):
		"touch", "desktop", "pad": name += "_" + OS.get_environment("SW_UI_DEV")
	_rec_path = "%s/%s.wav" % [dir, name]
	get_node("/root/PadAdapter").debug_record(seconds, fps, name)
	return "录 %.1f 秒、每秒 %.0f 张，声音存 %s" % [seconds, fps, _rec_path]


func _finish_capture() -> void:
	var rec := _rec
	_rec = null
	rec.set_recording_active(false)
	var err := FAILED
	var stream := rec.get_recording()
	if stream != null:
		err = stream.save_to_wav(_rec_path)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	print("LAB_CAPTURE_DONE %s %s" % [_rec_path, error_string(err)])


## 起来就演、就录（环境变量 SW_UI_DEMO）：挂上去以后稳一会儿再开录
func _capture_and_demo() -> void:
	var wait := 2.5
	if OS.get_environment("SW_UI_WAIT") != "":
		wait = float(OS.get_environment("SW_UI_WAIT"))
	var secs := 22.0
	if OS.get_environment("SW_UI_SECS") != "":
		secs = float(OS.get_environment("SW_UI_SECS"))
	var fps := 20.0
	if OS.get_environment("SW_UI_FPS") != "":
		fps = float(OS.get_environment("SW_UI_FPS"))
	await get_tree().create_timer(wait).timeout
	if not is_instance_valid(lab):
		return
	print("LAB_CAPTURE_START ", start_capture(secs, fps))
	lab.demo()


# ================================================================ 给调试遥控用

func debug_open(n: int) -> String:
	return open(n, n != TITLE)


func debug_demo() -> String:
	if not is_instance_valid(lab):
		return "标题页那一层没挂着"
	lab.demo()
	return "开始演：" + lab.state()


func debug_state() -> String:
	return lab.state() if is_instance_valid(lab) else "标题页那一层没挂着（看的是原来那个标题页）"


func debug_capture(seconds: float, fps: float) -> String:
	return start_capture(seconds, fps)


## 左上角「一 · 二 · 三 · 原版」那几个字露不露（比着看的时侯用）：call autoload/ui_lab.gd debug_pick 1
func debug_pick(on: int) -> String:
	if not is_instance_valid(lab):
		return "标题页那一层没挂着"
	lab.picking = on != 0
	lab.redraw()
	return "RESULT 换版的那几个字：%s" % ("露着" if lab.picking else "收着")


## 转给挂着的那一层：call autoload/ui_lab.gd call_lab debug_kids
func call_lab(method: String, a: Variant = null, b: Variant = null) -> String:
	if not is_instance_valid(lab):
		return "标题页那一层没挂着"
	if not lab.has_method(method):
		return "这一层里没有 " + method
	var args: Array = []
	if a != null:
		args.append(a)
	if b != null:
		args.append(b)
	return str(lab.callv(method, args))
