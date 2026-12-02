extends Node
# 界面的试验稿（scripts/uis/lab/）的开关。开机就加载（project.godot 里的 UiLab），平时只做两件事：
# 标题页的左上角放一个"界面试验稿"的小按钮；按 F6 在三版里换着看。
# 打开哪一版，就把那一版挂到标题页的界面底下（UiLabBase）；关掉就摘下来，标题页恢复原样。
#
# 调试遥控：
#   call autoload/ui_lab.gd debug_open 2        打开第二版（1 提灯、2 长卷、3 跳格子）；debug_open 0 关掉
#   call autoload/ui_lab.gd debug_demo          把现在这一版按时间表演一遍
#   call autoload/ui_lab.gd debug_state
#   call autoload/ui_lab.gd debug_capture 22 20 接着录 22 秒、每秒 20 张：画面和声音一起录（见 start_capture）
# 环境变量（录片子用）：SW_UI_LAB=2 起来就打开第二版；再加 SW_UI_DEMO=1 等一会儿自己演、自己录，
#   SW_UI_SECS、SW_UI_FPS 是录多长、每秒几张，SW_REC 是帧和声音存到哪儿
const VERSIONS := [
	preload("res://scripts/uis/lab/lab_lantern.gd"),
	preload("res://scripts/uis/lab/lab_scroll.gd"),
	preload("res://scripts/uis/lab/lab_hops.gd")]
const NAMES := ["提灯", "长卷", "跳格子"]
const FIRST := 2                  # 标题页左上角的小按钮点进去先开第几版：第二版（长卷）是定了要往下做的那一版

var lab: UiLabBase = null
var _entry: Button
var _layer: CanvasLayer
var _auto := 0                     # 起来就打开第几版（0 是不自动开）
var _auto_wait := 0.0
var _rec: AudioEffectRecord        # 录声音：挂在主总线上的一个录音效果
var _rec_left := 0.0
var _rec_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_entry = Tutorial.BUTTON.instantiate() as Button
	_entry.name = "UiLabEntry"
	_entry.text = "界面试验稿"
	_entry.add_theme_font_size_override("font_size", 22)
	_entry.position = Vector2(14.0, 6.0)
	_entry.pressed.connect(func() -> void: open(FIRST))
	_entry.visible = false
	_layer.add_child(_entry)
	var want := OS.get_environment("SW_UI_LAB")
	if want != "" and want.is_valid_int():
		_auto = clampi(int(want), 0, VERSIONS.size())


func _process(delta: float) -> void:
	if not is_instance_valid(lab):
		lab = null                                   # 标题页整个换掉了（选了同伴进游戏、再回标题页）：挂在它上面的试验稿跟着没了
	var scene := get_tree().current_scene as TitleControl
	if lab == null:
		# 原版的标题页上才露这个小按钮：在别的页上、试验稿开着的时候都不露
		var showing := scene != null and scene.buttons_container.is_visible_in_tree()
		_entry.visible = showing
		if showing and _auto > 0:
			_auto_wait += delta
			if _auto_wait > 1.0:
				var n := _auto
				_auto = 0
				open(n)
				if OS.get_environment("SW_UI_DEMO") != "":
					_capture_and_demo()
	else:
		_entry.visible = false
	if _rec != null:
		_rec_left -= delta
		if _rec_left <= 0.0:
			_finish_capture()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_F6 and get_tree().current_scene is TitleControl:
			open((lab.version % VERSIONS.size()) + 1 if is_instance_valid(lab) else FIRST)


## 打开第 n 版（1 起）；给 0 是关掉。返回一句话给遥控看
func open(n: int) -> String:
	var scene := get_tree().current_scene as TitleControl
	if scene == null:
		return "不在标题页上"
	close()
	if n < 1 or n > VERSIONS.size():
		return "关上了：回到原来的标题页"
	# 开场动画还没播完就打开了试验稿：先把开场收掉（同 PadAdapter.debug_opening），不然它播到结尾会把原来的菜单、标志又放出来
	for child in scene.get_children():
		if child is Opening:
			(child as Opening)._skip()
	var made: UiLabBase = VERSIONS[n - 1].new()
	lab = made
	made.switcher = open
	scene.ui_root.add_child(made)
	return "打开了第 %d 版「%s」" % [n, NAMES[n - 1]]


## 摘下来。马上从树上摘（不等这一帧过完）：接着换一版打开的时候，新的一版得在后头接手
func close() -> void:
	if not is_instance_valid(lab):
		lab = null
		return
	var old := lab
	lab = null
	# 试验稿让给原来的页面（设置、选人……）的时侯关掉：那些页面也收起来，回到标题页本来的样子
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
		return "没打开试验稿"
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


## 起来就演、就录（环境变量 SW_UI_DEMO）：等标题页稳一会儿再开录
func _capture_and_demo() -> void:
	var wait := 1.5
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
	return open(n)


func debug_demo() -> String:
	if not is_instance_valid(lab):
		return "没打开试验稿"
	lab.demo()
	return "开始演：" + lab.state()


func debug_state() -> String:
	return lab.state() if is_instance_valid(lab) else "试验稿没开着（原版的标题页）"


func debug_capture(seconds: float, fps: float) -> String:
	return start_capture(seconds, fps)


## 转给现在开着的这一版：call autoload/ui_lab.gd call_lab debug_kids
func call_lab(method: String, a: Variant = null, b: Variant = null) -> String:
	if not is_instance_valid(lab):
		return "没打开试验稿"
	if not lab.has_method(method):
		return "试验稿里没有 " + method
	var args: Array = []
	if a != null:
		args.append(a)
	if b != null:
		args.append(b)
	return str(lab.callv(method, args))
