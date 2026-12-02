class_name UiLabBase extends Control
## 界面的试验稿共用的那一半。三版各在自己的文件里：
##   lab_lantern.gd  第一版「提灯」      lab_scroll.gd  第二版「长卷」      lab_hops.gd  第三版「跳格子」
## 开关在 scripts/autoload/ui_lab.gd（那个开机就加载的节点把试验稿挂到标题页的界面底下，关掉再摘下来）。
##
## 这一层是盖在标题页上的：原来那列按钮藏起来，由这一层自己画（标志留给长卷用：它就是卷首的题字）；
## "设置""纪录""选同伴""对战"还是原来那几页——
## 试验稿只管怎么过去、怎么回来。换页的时侯用一块遮罩（shaders/ui_lab/lab_cover.gdshader）盖上去，盖严了让给原来的页面；
## 原页面按"返回"回到标题页（标题页的菜单列重新露出来），试验稿再接手、把遮罩揭开。
##
## 指针：鼠标、触摸、手柄的虚拟光标（PadAdapter 把摇杆变成鼠标的动作）都从 _input 收。演示（debug_demo）的时侯
## 由一份时间表自己挪一个虚拟的指针，和真手操作走的是同一段代码；录片子用。
##
## 每一版要写的都在下面标了"每一版自己写"的那几个函数里。

const SH_WATER := preload("res://shaders/ui_lab/lab_water.gdshader")
const SH_COVER := preload("res://shaders/ui_lab/lab_cover.gdshader")
const SH_SPRITE := preload("res://shaders/opening_sprite.gdshader")
const SH_GLOW := preload("res://shaders/opening_glow.gdshader")
const SH_JITTER := preload("res://shaders/button.gdshader")
const FLOW: Texture2D = preload("res://assets/sprites/FlowMap.png")
const TEX_LAMP: Texture2D = preload("res://assets/sprites/upgrades/fish.png")
const TEX_LOGO: Texture2D = preload("res://assets/sprites/ui/title-logo.png")
const TEX_TILE: Texture2D = preload("res://assets/sprites/tile.png")
const FONT: FontFile = preload("res://assets/fonts/ZCOOLKuaiLe-Regular.ttf")

const S_CLICK: Array[AudioStream] = [
	preload("res://assets/audio/sfx/Button_Click_001.wav"), preload("res://assets/audio/sfx/Button_Click_002.wav"),
	preload("res://assets/audio/sfx/Button_Click_003.wav"), preload("res://assets/audio/sfx/Button_Click_004.wav")]
const S_HOVER: Array[AudioStream] = [
	preload("res://assets/audio/sfx/Button_Hover A_001.wav"), preload("res://assets/audio/sfx/Button_Hover A_002.wav"),
	preload("res://assets/audio/sfx/Button_Hover A_003.wav"), preload("res://assets/audio/sfx/Button_Hover B_001.wav"),
	preload("res://assets/audio/sfx/Button_Hover B_002.wav"), preload("res://assets/audio/sfx/Button_Hover B_003.wav")]
const S_JUMP: Array[AudioStream] = [
	preload("res://assets/audio/sfx/Jump_Launch_001.wav"), preload("res://assets/audio/sfx/Jump_Launch_002.wav"),
	preload("res://assets/audio/sfx/Jump_Launch_003.wav"), preload("res://assets/audio/sfx/Jump_Launch_004.wav")]

const WARM := Color(1.0, 0.84, 0.55)       # 烛火的颜色（难度页选中的那一套）
const EMBER := Color(1.0, 0.70, 0.34)      # 灯底下的那团光
const INK := Color(0.94, 0.96, 0.92)       # 正文（同 Tutorial.INK）
const IDLE := Color(0.402, 0.402, 0.402)   # 按钮平时的灰（同 RulesetPicker.IDLE）
const MINT := Color(0.56, 0.86, 0.77)      # 边框的颜色（同 Tutorial.MINT）
const SEAL := Color(0.90, 0.25, 0.16)      # 朱砂
const NIGHT := Color(0.035, 0.055, 0.075)  # 石头的面
const CHIPS := ["一 · 提灯", "二 · 长卷", "三 · 跳格子", "原版"]
const CHIP_SIZE := 22

const COVER_IN := 0.34       # 遮罩盖严要多久（秒）
const COVER_OUT := 0.48      # 揭开要多久

# ================================================================ 用的是哪种设备（操作提示照这个换）

## 手上正用着的是哪一种。三种提示：触屏、鼠标键盘（电脑）、手柄（掌机）
enum Dev { TOUCH, DESKTOP, PAD }
const DEV_NAMES := ["触屏", "鼠标 · 键盘", "手柄"]

var version := 0                    # 第几版（1 起）
var title := ""                     # 这一版叫什么
var scene: TitleControl             # 标题页
var river: LobbyRiver               # 标题页那条河（水面和河灯还是它的）
var page := "menu"                  # 试验稿自己的页
var pointer := Vector2(-9999.0, -9999.0)   # 指针在这一层里的位置；还没收到过指针的时侯在画面外很远
var down := false                   # 指针正按着
var down_at := Vector2.ZERO         # 是在哪儿按下去的
var away := false                   # 让给原来的页面了（设置、纪录、选同伴、对战）
var swapping := false               # 正在换页（遮罩在动）
var switcher: Callable              # 换一版（autoload 的 open）：1、2、3 是第几版，0 是关掉回原版
var dev: int = Dev.DESKTOP          # 手上正用着哪一种设备（Dev）：底下的操作提示照它换
var _pad_at := -10.0                # 最近一回收到手柄自己的输入是什么时候（秒）
var _dev_forced := false            # 录片子、调试：硬性按哪一种显示（环境变量 SW_UI_DEV，或 debug_device），不跟着输入换
var picking := false                # 左上角露着「一 · 二 · 三 · 原版」那几个字（比着看的时侯用）
var stock_logo := false             # 用标题页原来那个标志（长卷：它就是卷首的题字，开场动画也是把它亮出来的）
var showing := 1.0                  # 这一层该露出几分：开场动画收尾把菜单淡入的那一下，字和线条跟着它一起出来
var L: CanvasItem                   # 字、线条画在它上面（见 _ready）；每一版画东西都写 L.draw_…（画教程的那一层时它临时指向 T）
var T: Control                      # 交互教程那一层（卷首底下的示范、底下的提示条……）：会了以后整层淡出去，见 teaching
var teaching := 1.0                 # 教程露着几分（0 到 1）：每一版自己往哪儿带
var U: Control                      # 压在字底下的那一层：石头、小灯底下的光摆在它上面（光在字上面会把字冲淡）

var _cover: ColorRect
var _cover_mat: ShaderMaterial
var _cover_mode := 0
var _cover_at := Vector2.ZERO
var _cover_dir := 1.0
var _cover_t := 0.0
var _cover_phase := 0
var _cover_do := Callable()
var _water_mat: ShaderMaterial      # 大厅那条河的材质（换成了试验稿的着色器）
var _water_shader: Shader           # 原来的着色器，摘下来的时侯换回去
var _water_pointer := 0.0           # 原来的"灯照"有多亮，摘下来的时侯还回去
var _decor: Array[CanvasItem] = []  # 每一版自己摆的小东西（光晕、灯、图标）：让出去的时侯一起藏起来
var _avoid: Control                 # 挡在河灯前头的一块看不见的框：框里的河灯淡下去（RiverLamps.avoid）
var _chips: Array[Rect2] = []
var _voices: Array[AudioStreamPlayer] = []
var _demo: Array = []               # 演示的时间表
var _demo_i := 0
var _demo_t := 0.0
var _demo_on := false
var _demo_from := Vector2.ZERO
var _demo_to := Vector2.ZERO
var _demo_t0 := 0.0
var _demo_dur := 0.0
var _demo_bow := Vector2.ZERO
var _demo_log := 0.0


func _init() -> void:
	name = "UiLab"
	mouse_filter = Control.MOUSE_FILTER_STOP       # 整层都接鼠标：手柄的 A 要知道光标下有东西才点得下去
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	scene = get_tree().current_scene as TitleControl
	river = scene.lobby_river() as LobbyRiver
	dev = _guess_dev()
	var jitter := ShaderMaterial.new()             # 字和线条都在抖（和菜单上的按钮是一个材质）
	jitter.shader = SH_JITTER
	jitter.set_shader_parameter("texture_flow_map", FLOW)
	jitter.set_shader_parameter("displacement_power", 150.0)
	# 字、线条都画在 L 这一层上（带着会抖的材质，和菜单上的按钮一个样），它是这一层底下最底下的一样东西：
	# 灯、光晕、遮罩都摆在它上头。不直接画在这一层自己身上，是因为带着这种材质的这一层会画在它底下摆的东西后面
	#（2026-12-01 在服务器上试出来的：材质一摘，灯就到字前面来了）
	U = Control.new()
	U.name = "Under"
	U.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(U)
	U.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	L = Control.new()
	L.name = "Layer"
	L.mouse_filter = Control.MOUSE_FILTER_IGNORE
	L.material = jitter
	add_child(L)
	L.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	L.draw.connect(_draw_layer)
	# 教程那一层：摆在 L 上头。画它的时侯把 L 临时指到它身上，所以每一版照旧写 L.draw_…（见 _draw_teach_layer）
	T = Control.new()
	T.name = "Teach"
	T.mouse_filter = Control.MOUSE_FILTER_IGNORE
	T.material = jitter
	add_child(T)
	T.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	T.draw.connect(_draw_teach_layer)
	_build()                                       # 每一版自己写
	_layout_chips()
	_layout()                                      # 每一版自己写
	_build_cover()                                 # 遮罩最后加：它得画在这一层所有东西的上头
	_take_over()
	resized.connect(_layout)


## 接手标题页：原来的菜单列和标志藏起来
func _take_over() -> void:
	scene.buttons_container.visible = false
	scene.title.visible = stock_logo          # 不用它的那几版自己另画一个大的


## 摘下来：原来的菜单列和标志放回来，河换回原来的着色器
func _exit_tree() -> void:
	if _water_mat != null and is_instance_valid(_water_mat):
		_water_mat.shader = _water_shader
		_water_mat.set_shader_parameter("pointer_strength", _water_pointer)
	if is_instance_valid(scene) and scene.buttons_container != null:
		scene.buttons_container.visible = true
		scene.title.visible = true


func _process(delta: float) -> void:
	_step_demo(delta)                              # 演示的时间表一直在走：让给原来的页面的那阵也要走（到了点它替那一页按"返回"）
	if away and not swapping:
		# 让给原来的页面了。标题页的菜单列什么时候重新露出来，就是那一页按了"返回"
		if scene.buttons_container.visible:
			away = false
			visible = true
			for d in _decor:
				d.visible = true
			_take_over()
			_layout()
			_return()                             # 每一版自己写：回到自己的第一页
		else:
			return
	# 露出几分：跟着标题页原来那列按钮的透明度走。开场动画一开头把它按到 0，收尾的时侯淡回 1（没有开场的时侯一直是 1）；
	# 那列按钮自己是藏着的，看不见，只借它这个数
	showing = 1.0
	if is_instance_valid(scene) and scene.buttons_container != null:
		showing = clampf(scene.buttons_container.modulate.a, 0.0, 1.0)
	L.modulate.a = showing
	U.modulate.a = showing
	T.modulate.a = showing * teaching
	if not away:
		_tick(delta)                              # 每一版自己写
	_step_cover(delta)
	redraw()


## L 该重画的时候：每一版自己的那些，加上左上角换版的那几个字
func _draw_layer() -> void:
	if away:
		return
	_lab_draw()                                      # 每一版自己写
	if picking:
		_draw_chips()


## T 该重画的时候：每一版自己的教程画在它上头。画的时候 L 指向 T，所以教程里的字和图标照旧写 L.draw_…、text(…)。
## 这一层整个乘着 teaching（会了以后淡到 0，就不画了）和 showing（跟着开场动画淡入）
func _draw_teach_layer() -> void:
	if away or teaching <= 0.004:
		return
	var real := L
	L = T
	_lab_draw_teach()                                # 每一版自己写
	L = real


func redraw() -> void:
	for layer in [L, T]:
		if layer != null:
			layer.queue_redraw()


# ================================================================ 用的是哪种设备

## 还没收到过输入：接着手柄就算手柄（掌机开机就是这样），再是有触屏就算触屏，剩下是鼠标键盘。
## 环境变量 SW_UI_DEV（touch / desktop / pad）硬性指定：录片子、调试用
func _guess_dev() -> int:
	_dev_forced = OS.get_environment("SW_UI_DEV") != ""
	match OS.get_environment("SW_UI_DEV"):
		"touch": return Dev.TOUCH
		"desktop": return Dev.DESKTOP
		"pad": return Dev.PAD
	if Input.get_connected_joypads().size() > 0:
		return Dev.PAD
	if DisplayServer.is_touchscreen_available():
		return Dev.TOUCH
	return Dev.DESKTOP


## 按刚收到的事件认：触屏上真按了是触屏，敲键盘是电脑，手柄自己的输入是手柄。
## 手柄那一套（PadAdapter 把摇杆变成鼠标的动作、A 变成点击）发出来的也是鼠标的事件，长得和真鼠标一模一样：
## 所以摇杆正拨着、或者刚收到手柄自己的输入，这会儿来的鼠标事件就还算是手柄的
func _which_device(event: InputEvent) -> void:
	if _dev_forced:
		return
	var was := dev
	var now := Time.get_ticks_msec() / 1000.0
	_which_device_go(event, now)
	if dev != was:
		_device_changed()                             # 换了一种设备在用：每一种设备的教程是分开教的


func _which_device_go(event: InputEvent, now: float) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device != InputEvent.DEVICE_ID_EMULATION:          # 鼠标模拟出来的触摸不算
			dev = Dev.TOUCH
	elif event is InputEventKey:
		dev = Dev.DESKTOP
	elif event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			dev = Dev.PAD
			_pad_at = now
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.3:
			dev = Dev.PAD
			_pad_at = now
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:          # 触屏模拟出来的鼠标不算
			return
		# 接着手柄的时侯，手柄适配层（PadAdapter）每一帧都推一个"鼠标挪到了虚拟光标那儿"：它自己合成的，只说位置、
		# 没有挪动量。真鼠标只有真挪了才有事件，带着挪动量。不带挪动量的不拿来认设备：不然掌机上摇杆一松、
		# 刚按过的键过去半秒多，提示就自己跳成"鼠标 · 键盘"，"会了"还记到电脑名下、手柄的那一回又从头教（2026-12-02）
		if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative == Vector2.ZERO:
			return
		if now - _pad_at < 0.6 or _stick_active():
			dev = Dev.PAD
		else:
			dev = Dev.DESKTOP


## 手上换了一种设备在用（触屏 → 手柄……）：每一种设备的教程分开教，每一版在这儿把它那条教程的"做到哪了"重新数。
## 没有输入、用 debug_device 硬切的时侯也会调
func _device_changed() -> void:
	pass


## 手柄的摇杆此刻是不是正拨着（和 PadAdapter 的死区一样，0.25）
func _stick_active() -> bool:
	var v := Vector2.ZERO
	for d in Input.get_connected_joypads():
		var x := Input.get_joy_axis(d, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(d, JOY_AXIS_LEFT_Y)
		v += Vector2(x if absf(x) >= 0.25 else 0.0, y if absf(y) >= 0.25 else 0.0)
	return v.length() > 0.0


func device_name() -> String:
	return DEV_NAMES[clampi(dev, 0, DEV_NAMES.size() - 1)]


## 给调试遥控用：一个键名认成哪个键码。call autoload/ui_lab.gd call_lab debug_keycode Enter
func debug_keycode(name: String) -> String:
	return "RESULT 键名 %s → 键码 %d" % [name, OS.find_keycode_from_string(name)]


## 给调试遥控用：call autoload/ui_lab.gd call_lab debug_device touch（或 desktop、pad、auto、keep）。
## auto 是回到跟着输入认（重新猜现在是哪种）；keep 也是回到跟着输入认，但先留着现在认的这一个——
## 服务器上没有手柄，一猜只能是电脑，要验掌机上的情形得从"手柄"起步（见 debug_device_check）
func debug_device(which: String) -> String:
	var was := dev
	match which:
		"touch":
			_dev_forced = true
			dev = Dev.TOUCH
		"desktop":
			_dev_forced = true
			dev = Dev.DESKTOP
		"pad":
			_dev_forced = true
			dev = Dev.PAD
		"auto":
			_dev_forced = false
			dev = _guess_dev()
		"keep":
			_dev_forced = false
		_:
			return "不认识 %s（touch、desktop、pad、auto、keep）" % which
	if dev != was:
		_device_changed()
	redraw()
	return "RESULT 提示按「%s」显示%s" % [device_name(), "" if _dev_forced else "（跟着输入换）"]


## 自动测试用（tools/playtest/steps_lab_enter.txt 调它）：验"认设备"的几条规矩，结论给 RESULT。调完设备和原来一样
##   接着手柄、摇杆松着、刚按过的键也过去一会儿了：手柄适配层每一帧推的那个鼠标挪动（只有位置、没有挪动量）不该把提示跳走
##   真鼠标挪了一下（带着挪动量）：跳到"鼠标 · 键盘"；之后适配层推的那一种照旧不动它
##   触屏模拟出来的鼠标：不算
func debug_device_check() -> String:
	var problems: Array[String] = []
	var was := dev
	var was_forced := _dev_forced
	var was_at := _pad_at
	_dev_forced = false
	dev = Dev.PAD
	_pad_at = -10.0                                     # 刚按过的键早就过去了（服务器上摇杆也是松着的）
	var sync := InputEventMouseMotion.new()             # 手柄适配层每帧推的那一种（同 PadAdapter._push_motion）
	sync.position = Vector2(500.0, 400.0)
	sync.global_position = sync.position
	_which_device(sync)
	if dev != Dev.PAD:
		problems.append("接着手柄、摇杆松着，适配层推的鼠标挪动把提示跳成了「%s」" % device_name())
	var real := InputEventMouseMotion.new()             # 真鼠标挪了一下
	real.position = Vector2(503.0, 400.0)
	real.global_position = real.position
	real.relative = Vector2(3.0, 0.0)
	_which_device(real)
	if dev != Dev.DESKTOP:
		problems.append("真鼠标挪了，提示没跳到「鼠标 · 键盘」（还是「%s」）" % device_name())
	_which_device(sync)
	if dev != Dev.DESKTOP:
		problems.append("没碰别的，提示自己变了（「%s」）" % device_name())
	sync.device = InputEvent.DEVICE_ID_EMULATION       # 触屏模拟出来的鼠标
	_which_device(sync)
	if dev != Dev.DESKTOP:
		problems.append("触屏模拟出来的鼠标挪动把提示跳成了「%s」" % device_name())
	dev = was
	_dev_forced = was_forced
	_pad_at = was_at
	redraw()
	if problems.is_empty():
		return "RESULT 认设备：通过"
	return "RESULT 认设备：没过，%d 处：%s" % [problems.size(), "；".join(problems)]


## 自动测试用（tools/playtest/steps_lab_enter.txt）：从原来的页面（纪录、设置、对战面板）按"返回"回到长卷以后调，
## 这一层得接回来了：没让出去、露着、遮罩收了、原来那一列按钮重新藏起来。结论给 RESULT
func debug_back_check() -> String:
	var problems: Array[String] = []
	if away:
		problems.append("还让着原来的页面")
	if not is_visible_in_tree():
		problems.append("这一层还藏着")
	if swapping:
		problems.append("遮罩还没收完")
	if is_instance_valid(scene) and scene.buttons_container.visible:
		problems.append("原来那一列按钮还露着")
	return "RESULT 回到长卷：通过" if problems.is_empty() else "RESULT 回到长卷：没过，%s" % "；".join(problems)


func _input(event: InputEvent) -> void:
	_which_device(event)                             # 先认设备：演示、让出去的时侯收的也算
	if away:
		return
	if _demo_on:
		return                                        # 演示的时侯指针归时间表管
	if event is InputEventMouseMotion:
		pointer = _local((event as InputEventMouseMotion).position)
		_moved()                                     # 每一版自己写
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		pointer = _local(b.position)
		if swapping:
			return
		if b.pressed:
			_press()
		else:
			_release()
	elif event is InputEventKey and event.pressed and not event.echo:
		if not swapping:
			_key((event as InputEventKey).keycode)   # 每一版自己写


# ================================================================ 指针按下、松开

func _press() -> void:
	if away:
		return                                       # 让给原来的页面了：按下、松开归那一页，试验稿不接
	down = true
	down_at = pointer
	for i in (_chips.size() if picking else 0):
		if _chips[i].has_point(pointer):
			_sfx(S_CLICK.pick_random())
			down = false
			switcher.call(i + 1 if i < CHIPS.size() - 1 else 0)
			return
	_lab_press()                                     # 每一版自己写


func _release() -> void:
	if away:
		return
	down = false
	_lab_release()                                   # 每一版自己写


# ================================================================ 换页

## 换页：遮罩盖上去（从画面上的 at 盖起）→ 盖严了做 action → 揭开。mode 见 lab_cover.gdshader
func _swap(action: Callable, mode: int, at: Vector2, dir := 1.0) -> void:
	if swapping:
		return
	swapping = true
	_cover_mode = mode
	_cover_at = at
	_cover_dir = dir
	_cover_do = action
	_cover_phase = 0
	_cover_t = 0.0
	_cover.visible = true
	_set_cover(0.0)


## 从原来的页面回来：遮罩本来就是盖严的，直接揭开
func _uncover(mode: int, at: Vector2, dir := 1.0) -> void:
	swapping = true
	_cover_mode = mode
	_cover_at = at
	_cover_dir = dir
	_cover_do = Callable()
	_cover_phase = 1
	_cover_t = 0.0
	_cover.visible = true
	_set_cover(1.0)


func _step_cover(delta: float) -> void:
	if not swapping:
		return
	_cover_t += delta
	if _cover_phase == 0:
		var k := clampf(_cover_t / COVER_IN, 0.0, 1.0)
		_set_cover(k * k)
		if k >= 1.0:
			_cover_do.call()
			_cover_phase = 1
			_cover_t = 0.0
			redraw()
	else:
		var k := clampf(_cover_t / COVER_OUT, 0.0, 1.0)
		_set_cover((1.0 - k) * (1.0 - k))
		if k >= 1.0:
			swapping = false
			_cover.visible = false
			if away:
				visible = false


func _set_cover(v: float) -> void:
	_cover_mat.set_shader_parameter("progress", v)
	_cover_mat.set_shader_parameter("mode", _cover_mode)
	_cover_mat.set_shader_parameter("centre", _uv(_cover_at))
	_cover_mat.set_shader_parameter("dir", _cover_dir)


func _build_cover() -> void:
	_cover = ColorRect.new()
	_cover.name = "Cover"
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_mat = ShaderMaterial.new()
	_cover_mat.shader = SH_COVER
	_cover.material = _cover_mat
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.visible = false
	add_child(_cover)


## 让给原来的页面：这一层的东西都藏起来（遮罩留着，它还得揭开）
func _leave() -> void:
	away = true
	for d in _decor:
		d.visible = false
	redraw()


# ================================================================ 去原来的那几页

func go_campaign() -> void:
	scene.start_run(Game.GameMode.CAMPAIGN)
	_leave()


func go_endless() -> void:
	scene.start_run(Game.GameMode.ENDLESS)
	_leave()


func go_versus() -> void:
	scene.show_versus()
	_leave()


func go_records() -> void:
	scene.show_leaderboard()
	_leave()


func go_settings() -> void:
	scene.show_settings()
	_leave()


## 演示里替原有的页面按一下"返回"
func demo_back() -> void:
	scene.return_to_title()


## 菜单、石头占着画面上的哪一块：告诉河灯躲着走（漂到这块后面时淡下去）。框自己什么都不画
func _avoid_rect(r: Rect2) -> void:
	if _avoid == null:
		_avoid = Control.new()
		_avoid.name = "Avoid"
		_avoid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_avoid)
		river.avoid(_avoid)
	_avoid.position = r.position
	_avoid.size = r.size


# ================================================================ 水面

## 把大厅那条河的着色器换成试验稿的这一份（参数名都一样，LobbyRiver 照旧管涟漪）
func _use_lab_water() -> void:
	_water_mat = river.get_node("Water").material as ShaderMaterial
	_water_shader = _water_mat.shader
	var before: Variant = _water_mat.get_shader_parameter("pointer_strength")
	_water_pointer = float(before) if before != null else 0.0     # 刚换上来的时候这一项还没写过（是空的）
	_water_mat.shader = SH_WATER


func _water(n: String, v: Variant) -> void:
	if _water_mat != null:
		_water_mat.set_shader_parameter(n, v)


## 提灯照在水面上（压过 LobbyRiver 自己那一小块"灯照"，摘下来的时侯还回去）
func _water_light(at: Vector2, power: float) -> void:
	_water("lamp", _uv(at))
	_water("lamp_power", power)


# ================================================================ 坐标、字、月亮

## 画面（视口）坐标换到这一层里
func _local(p: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * p


## 画面上的某一点换算成"宽、高各是几分之几"
func _uv(at: Vector2) -> Vector2:
	return at / size


func text_width(s: String, font_size: int) -> float:
	return FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## 写一行字：at 是这一行字正中的位置（左右居中，上下按字身居中）。画在 L 上，只能在 L 正画着的时候调
func text(at: Vector2, s: String, font_size: int, colour: Color, centre := true) -> void:
	var ascent := FONT.get_ascent(font_size)
	var descent := FONT.get_descent(font_size)
	var pos := at + Vector2(0.0, (ascent - descent) / 2.0)
	if centre:
		pos.x -= text_width(s, font_size) / 2.0
	L.draw_string(FONT, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


## 竖着写：一个字一个字往下排，at 是最上头那个字的正中
func text_v(at: Vector2, s: String, font_size: int, colour: Color) -> void:
	for i in s.length():
		text(at + Vector2(0.0, font_size * 1.1 * i), s[i], font_size, colour)


## 0 到 1 之间两头缓的那一种（和着色器里的 smoothstep 一样）
static func smooth(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(c.a * a, 0.0, 1.0))      # 乘上去：原来就淡着的（示范里淡出的图标）还能再淡


## 月亮亮着 lit（0 到 1）的时侯是个什么形状：月亮的圆面，减去往右挪了"两个半径 × lit"远的一模一样大的一个圆面。
## 挪 0 是新月，挪一个半径是半月，挪两个半径是满月
static func moon_shape(centre: Vector2, radius: float, lit: float, steps: int = 30) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if lit <= 0.004:
		return pts
	if lit >= 0.996:
		for i in steps:
			pts.append(centre + Vector2.from_angle(TAU * i / steps) * radius)
		return pts
	var s := radius * 2.0 * lit
	var yi := sqrt(maxf(radius * radius - s * s / 4.0, 0.0))
	var th := acos(clampf(s / (2.0 * radius), -1.0, 1.0))
	for i in steps + 1:                                 # 圆面上亮着的那一道弧：从上头的交点绕过左边到下头的交点
		pts.append(centre + Vector2.from_angle(th + (TAU - 2.0 * th) * i / steps) * radius)
	var b := centre + Vector2(s, 0.0)                   # 挡光的那个圆面的圆心
	var lo := atan2(-yi, -s / 2.0)
	var hi := atan2(yi, -s / 2.0) - TAU
	for i in steps + 1:                                 # 再沿着它的边从下头的交点回到上头的交点
		pts.append(b + Vector2.from_angle(lo + (hi - lo) * i / steps) * radius)
	return pts


func draw_moon(centre: Vector2, radius: float, lit: float, colour: Color) -> void:
	var pts := moon_shape(centre, radius, lit)
	if pts.size() >= 3:
		L.draw_colored_polygon(pts, colour)


# ================================================================ 光晕、会抖的小图

## 一团只加不减的暖光。要挪它就改它的 position（它的正中在原点上）
func make_glow(side: float, colour: Color, strength: float) -> ColorRect:
	var g := ColorRect.new()
	g.size = Vector2(side, side)
	g.position = -g.size / 2.0
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SH_GLOW
	m.set_shader_parameter("color", colour)
	m.set_shader_parameter("strength", strength)
	g.material = m
	return g


## 把一个小图摆进这一层（记在 _decor 里，让出去的时侯跟着藏）
func _decorate(node: CanvasItem) -> CanvasItem:
	if node is Control and (node as Control).name == &"":
		(node as Control).name = "Decor%d" % _decor.size()
	add_child(node)
	_decor.append(node)
	return node


## 把一个小图摆在字底下（U 这一层上，也记在 _decor 里）
func _under(node: CanvasItem) -> CanvasItem:
	if node is Control and (node as Control).name == &"":
		(node as Control).name = "Under%d" % _decor.size()
	U.add_child(node)
	_decor.append(node)
	return node


static func set_glow(g: CanvasItem, strength: float) -> void:
	(g.material as ShaderMaterial).set_shader_parameter("strength", strength)


## 一张会抖的剪影（和河灯一个画法）：白色的图染成 colour
func make_sprite(tex: Texture2D, side: Vector2, colour: Color, wobble := 2.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = side
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SH_SPRITE
	m.set_shader_parameter("texture_albedo", tex)
	m.set_shader_parameter("texture_flow_map", FLOW)
	m.set_shader_parameter("color", colour)
	m.set_shader_parameter("wobble", wobble)
	r.material = m
	return r


static func tint(node: CanvasItem, colour: Color) -> void:
	# 这些会抖的剪影自己算最终的颜色，节点的 modulate 管不到：亮暗、透明都得写进着色器
	var m := node.material as ShaderMaterial
	m.set_shader_parameter("color", Color(colour.r, colour.g, colour.b))
	m.set_shader_parameter("alpha", colour.a)


## 一段话按宽度折成几行（一个字一个字往前数；原来有的换行留着）
func wrap_text(s: String, font_size: int, max_w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for para in s.split("\n"):
		var line := ""
		for ch in para:
			if line != "" and text_width(line + ch, font_size) > max_w:
				out.append(line)
				line = ch
			else:
				line += ch
		out.append(line)
	return out


# ================================================================ 声音

func _sfx(stream: AudioStream, db := 0.0) -> void:
	for p in _voices:
		if not p.playing:
			p.stream = stream
			p.volume_db = db
			p.play()
			return
	if _voices.size() >= 14:
		return
	var p := AudioStreamPlayer.new()
	p.bus = &"SFX"
	add_child(p)
	_voices.append(p)
	p.stream = stream
	p.volume_db = db
	p.play()


# ================================================================ 操作提示：底下那一条，和里面的小图标

## 底下的一条操作提示：几样"怎么做 → 做什么"从左到右排开，正中是哪一种设备的说法；右头写现在按哪种设备显示。
## items 是 [{icon: …, text: …}]，icon 的写法见 draw_icon
func draw_hint_strip(items: Array, font_size := 23) -> void:
	var total := 0.0
	for it in items:
		total += icon_width(it.icon) + 9.0 + text_width(it.text, font_size) + 36.0
	total += 10.0 + text_width(device_name(), 20)                 # 右头：现在按哪种设备显示
	var x := (size.x - total) / 2.0
	var yc := size.y - 31.0
	L.draw_style_box(_box(21, Color(0.008, 0.022, 0.038, 0.70), with_alpha(MINT, 0.35), 1), Rect2(x - 18.0, yc - 21.0, total + 36.0, 42.0))
	for it in items:
		var c: Vector2 = Vector2(x + icon_width(it.icon) / 2.0, yc)
		draw_icon(c, it.icon, INK)
		x += icon_width(it.icon) + 9.0
		text(Vector2(x + text_width(it.text, font_size) / 2.0, yc + 1.0), it.text, font_size, with_alpha(INK, 0.92))
		x += text_width(it.text, font_size) + 36.0
	text(Vector2(x + 5.0 + text_width(device_name(), 20) / 2.0, yc + 1.0), device_name(), 20, with_alpha(WARM, 0.80))

## 圆角的小底。同一种样子只用一个（画下去的命令到渲染时才读它的样子，一帧里改来改去会全变成最后那一种）
var _boxes := {}

func _box(radius: int, fill: Color, border := Color(0, 0, 0, 0), border_width := 0) -> StyleBoxFlat:
	var key := "%d|%s|%s|%d" % [radius, fill, border, border_width]
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.set_corner_radius_all(radius)
		b.bg_color = fill
		b.border_color = border
		b.set_border_width_all(border_width)
		b.anti_aliasing = true
		_boxes[key] = b
	return _boxes[key]

const ICON_SIDE := 36.0       # 提示里小图标的高（左右按它算）

## 一个图标多宽。icon 的写法：
##   {"kind": "key", "label": "A"}                       一个键帽；label 是 "<" ">" 时画成箭头，"wheel" 画成滚轮；
##                                                       两个字以上的（"回车"）键帽放宽
##   {"kind": "keys", "labels": ["LB", "RB", "<", ">"]}  一排键帽
##   {"kind": "mouse", "part": "drag"/"click"/"wheel"}   鼠标：按住拖动 / 点一下 / 滚轮
##   {"kind": "finger", "part": "drag"/"tap"}            手指：左右滑 / 点一下
##   {"kind": "stick"}                                   摇杆
func icon_width(icon: Dictionary) -> float:
	match str(icon.get("kind", "")):
		"key": return _key_side(str(icon.get("label", "")))
		"keys":
			var labels: Array = icon.get("labels", [])
			var w := 0.0
			for label in labels:
				w += _key_side(str(label)) + 4.0
			return maxf(w - 4.0, 0.0)
		"mouse": return ICON_SIDE * (1.4 if str(icon.get("part", "")) == "drag" else 0.75)
		"finger": return ICON_SIDE * (1.25 if str(icon.get("part", "")) == "drag" else 0.6)
		"stick": return ICON_SIDE * 0.95
	return 0.0

## 把 icon 画在正中 centre 上（画在 L 上）。写法见 icon_width
func draw_icon(centre: Vector2, icon: Dictionary, colour: Color) -> void:
	var s := ICON_SIDE
	match str(icon.get("kind", "")):
		"key":
			_draw_key(centre, str(icon.get("label", "")), colour)
		"keys":
			var labels: Array = icon.get("labels", [])
			var x := centre.x - icon_width(icon) / 2.0
			for label in labels:
				_draw_key(Vector2(x + _key_side(str(label)) / 2.0, centre.y), str(label), colour)
				x += _key_side(str(label)) + 4.0
		"mouse":
			var part := str(icon.get("part", ""))
			var w := s * 0.6
			var r := Rect2(centre - Vector2(w, s) / 2.0, Vector2(w, s))
			if part != "wheel":                                         # 左边那一半（左键）涂亮
				L.draw_style_box(_box(0, with_alpha(colour, 0.65)), Rect2(r.position + Vector2(2.0, 2.0), Vector2(w / 2.0 - 2.0, s * 0.38 - 2.0)))
			L.draw_style_box(_box(int(w * 0.5), Color(0, 0, 0, 0), colour, 2), r)
			L.draw_line(r.position + Vector2(2.0, s * 0.38), r.position + Vector2(w - 2.0, s * 0.38), colour, 1.6, true)
			if part == "wheel":
				L.draw_style_box(_box(3, with_alpha(colour, 0.9)), Rect2(centre - Vector2(3.5, s * 0.30), Vector2(7.0, s * 0.24)))
			elif part == "click":
				L.draw_line(centre + Vector2(0.0, -s / 2.0 + 2.0), centre + Vector2(0.0, -s * 0.12), colour, 1.6, true)
			if part == "drag":                                          # 两头各一个箭头：左右拖
				_chevron(centre - Vector2(w / 2.0 + 9.0, -s * 0.12), -1.0, colour)
				_chevron(centre + Vector2(w / 2.0 + 9.0, s * 0.12), 1.0, colour)
		"finger":
			var part := str(icon.get("part", ""))
			var tip := centre + Vector2(0.0, -s * 0.46)
			L.draw_polyline(PackedVector2Array([tip + Vector2(0.0, s * 0.1), centre + Vector2(0.0, s * 0.44)]), colour, s * 0.22, true)
			L.draw_circle(tip + Vector2(0.0, s * 0.1), s * 0.11, colour)
			if part == "tap":                                           # 指尖碰着的那一下
				L.draw_arc(tip + Vector2(0.0, -1.5), 4.5, 0.0, TAU, 20, with_alpha(colour, 0.7), 1.5, true)
			else:                                                       # 两头各一个箭头：左右滑
				_chevron(centre - Vector2(s * 0.42, -s * 0.2), -1.0, colour)
				_chevron(centre + Vector2(s * 0.42, s * 0.2), 1.0, colour)
		"stick":
			L.draw_circle(centre, s * 0.42, with_alpha(colour, 0.07))
			L.draw_arc(centre, s * 0.42, 0.0, TAU, 36, with_alpha(colour, 0.75), 1.6, true)
			L.draw_circle(centre + Vector2(s * 0.08, -s * 0.08), s * 0.26, with_alpha(colour, 0.92))

## 键帽多宽：一个字的（A、LB、箭头、滚轮）是方的；两个字以上的（回车）按字放宽
func _key_side(label: String) -> float:
	if label == "<" or label == ">" or label == "wheel" or label.length() <= 2 and label.length() >= 1 and label.unicode_at(0) < 128:
		return ICON_SIDE * 0.86
	return text_width(label, int(ICON_SIDE * 0.4)) + 12.0


## 一个键帽：圆角方块（边上是 colour，里面淡淡地填一层），中间写 label；"<" ">" 画成箭头，"wheel" 画成滚轮
func _draw_key(centre: Vector2, label: String, colour: Color) -> void:
	var side := _key_side(label)
	L.draw_style_box(_box(int(side * 0.26), with_alpha(colour, 0.16), colour, 2), Rect2(centre - Vector2(side, side) / 2.0, Vector2(side, side)))
	if label == "<" or label == ">":
		var d := -1.0 if label == "<" else 1.0
		var tip := centre + Vector2(d * side * 0.18, 0.0)
		L.draw_polyline(PackedVector2Array([tip - Vector2(d * side * 0.24, -side * 0.2), tip, tip - Vector2(d * side * 0.24, side * 0.2)]), colour, 2.4, true)
	elif label == "wheel":
		L.draw_style_box(_box(3, with_alpha(colour, 0.9)), Rect2(centre - Vector2(4.0, side * 0.3), Vector2(8.0, side * 0.6)))
	else:
		text(centre + Vector2(0.0, 1.0), label, int(side * 0.46) if label.length() <= 2 else int(ICON_SIDE * 0.4), colour)


## 一个小箭头（"<" 或 ">"）：at 是箭头的尖，d 是 -1 朝左、1 朝右
func _chevron(at: Vector2, d: float, colour: Color) -> void:
	L.draw_polyline(PackedVector2Array([at - Vector2(d * 6.0, -5.0), at, at - Vector2(d * 6.0, 5.0)]), colour, 2.2, true)


# ================================================================ 左上角：换一版、回原版

func _layout_chips() -> void:
	_chips.clear()
	var x := 12.0
	for i in CHIPS.size():
		var w := text_width(CHIPS[i], CHIP_SIZE) + 14.0
		_chips.append(Rect2(x, 8.0, w, 27.0))
		x += w + 8.0


func _draw_chips() -> void:
	for i in _chips.size():
		var mine := i + 1 == version
		var c := Color(1.0, 1.0, 1.0, 0.95) if _chips[i].has_point(pointer) else (with_alpha(WARM, 0.9) if mine else Color(1.0, 1.0, 1.0, 0.38))
		text(_chips[i].get_center(), CHIPS[i], CHIP_SIZE, c)
	var note := "界面试验稿 · 第%s版「%s」" % [CHARS[version - 1] if version >= 1 and version <= 3 else "?", title]
	text(Vector2(size.x - text_width(note, CHIP_SIZE) / 2.0 - 14.0, 21.0), note, CHIP_SIZE, Color(1.0, 1.0, 1.0, 0.38))


const CHARS := ["一", "二", "三", "四", "五", "六", "七", "八", "九"]


# ================================================================ 演示：一份时间表自己挪指针

## 按时间表演一遍（每一版的 _demo_script）。和真手操作走同一段代码：时间表只会挪指针、按下、松开、调几个函数
func demo() -> void:
	_demo = _demo_script()
	_demo_i = 0
	_demo_t = 0.0
	_demo_dur = 0.0
	_demo_on = true
	down = false
	pointer = _demo_start()
	_demo_begin()
	redraw()


func _step_demo(delta: float) -> void:
	if not _demo_on:
		return
	_demo_t += delta
	_demo_log += delta                       # 演示的时侯每秒钟往日志里报一行现状（对着帧看它走到哪儿了）
	if _demo_log >= 1.0:
		_demo_log = 0.0
		print("LAB_DEMO 第%.0f秒 %s" % [_demo_t, state()])
	while _demo_i < _demo.size() and float(_demo[_demo_i].t) <= _demo_t:
		var e: Dictionary = _demo[_demo_i]
		_demo_i += 1
		match str(e.do):
			"move":
				_demo_from = pointer
				_demo_to = e.to
				_demo_dur = maxf(float(e.get("dur", 0.6)), 0.01)
				_demo_t0 = 0.0
				_demo_bow = e.get("bow", Vector2.ZERO)
			"down":
				_press()
			"up":
				_release()
			"call":
				if e.has("arg"):
					call(str(e.fn), e.arg)
				else:
					call(str(e.fn))
			_:
				push_warning("演示的时间表里有不认识的一步：%s" % str(e))
	if _demo_dur > 0.0:
		_demo_t0 += delta
		var k := clampf(_demo_t0 / _demo_dur, 0.0, 1.0)
		pointer = _demo_from.lerp(_demo_to, smooth(k)) + _demo_bow * sin(k * PI)
		_moved()
		if k >= 1.0:
			_demo_dur = 0.0
	if _demo.size() > 0 and _demo_t > float(_demo.back().t) + 2.5:
		_demo_on = false
		if down:
			_release()
		_demo_end()


func demo_on() -> bool:
	return _demo_on


## 演示走到第几秒了
func demo_time() -> float:
	return _demo_t


# ================================================================ 给调试遥控用（call autoload/ui_lab.gd debug_state）

func state() -> String:
	return "第%d版「%s」：页=%s 设备=%s 指针=%d,%d 按着=%s 让出去=%s 换页中=%s 演示=%s" % [
		version, title, page, device_name(), int(pointer.x), int(pointer.y), down, away, swapping,
		"走到第%.1f秒" % _demo_t if _demo_on else "没在演"]


## 排查用：这一层底下的东西逐个报出来（第几个、看不看得见、z_index、在画面上的位置和大小）
func debug_kids() -> String:
	var out := "RESULT 这一层在 %s，大小 %s，z=%d，材质=%s；底下：" % [global_position, size, z_index, material != null]
	for i in get_child_count():
		var c := get_child(i) as Control
		if c == null:
			continue
		out += " [%d %s %s 可见=%s z=%d 位置=%s 大小=%s]" % [i, c.name, c.get_class(), c.is_visible_in_tree(), c.z_index, c.global_position.round(), c.size.round()]
		for k in c.get_child_count():
			var g := c.get_child(k) as Control
			if g != null:
				out += " {%s %s 可见=%s 位置=%s 大小=%s}" % [g.name, g.get_class(), g.is_visible_in_tree(), (g.global_position - c.global_position).round(), g.size.round()]
	return out


# ================================================================ 每一版自己写的（下面这些是空白的）

func _build() -> void:
	pass


func _layout() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _lab_draw() -> void:
	pass


func _lab_draw_teach() -> void:
	pass


func _moved() -> void:
	pass


func _lab_press() -> void:
	pass


func _lab_release() -> void:
	pass


func _key(_code: Key) -> void:
	pass


func _return() -> void:
	pass


func _demo_start() -> Vector2:
	return size / 2.0


func _demo_script() -> Array:
	return []


func _demo_begin() -> void:
	pass


func _demo_end() -> void:
	pass
