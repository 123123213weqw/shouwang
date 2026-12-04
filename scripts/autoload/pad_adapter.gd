extends Node
# 《守望》掌机适配层：手柄操作和自动测试都靠它，开机就加载（project.godot 里自动加载的 PadAdapter）
# 1) 手柄映射到原工程的按键动作：左摇杆/十字键 = WASD，A = Power(空格)，Start/Back = 菜单(Esc)，B = 返回
# 2) 左摇杆同时驱动一个虚拟光标；光标停在界面控件上时，按 A 等于鼠标点击
# 3) 调试遥控：只监听 127.0.0.1，命令 snapshot / full / ui / texts / click / key / call（见文件末尾的两个调试方法）
# 4) 限帧 60：这台掌机满载会突然断电

# 调试遥控的端口和截图的临时文件可以用环境变量 SW_DEBUG_PORT、SW_SNAP 改：
# 几个互不相干的测试实例同时跑的时候各用各的
var port := 9878
var snap_path := "/tmp/sw_snap"
const CURSOR_SPEED := 1400.0
const STICK_DEADZONE := 0.25

var _srv := TCPServer.new()
var _clients: Array = []
var _client_since: Dictionary = {}  # 每个连着的客户端是哪一刻连上的（毫秒，键是那个连接）
const CLIENT_PATIENCE_MS := 2000    # 连上以后这么久还没发来一条命令，就不等它了。这个口是一条命令一个连接，没有连着干等的道理
var _chatter: Array = []            # 调试遥控（debug_port_chatter）开着的几个不发命令的连接
var _cursor: Control
var _cursor_pos := Vector2.ZERO
var _click_state := 0
var _click_target := Vector2.ZERO
var _a_prev := false
var _pad_forced := false          # 调试遥控（debug_pad_cursor）：没有手柄的机器上也按接着手柄来
var _a_forced_until := 0          # 调试遥控（debug_pad_a）：到这个时刻为止算手柄的 A 正按着
var _burst_left := 0
var _burst_phase := -1
var _burst_done := {}
var _burst_started := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 帧率交给垂直同步（跟着屏幕刷新率走）。再叠一个 60 帧的死上限，限速器先睡到 16.6 毫秒、垂直同步再等下一次刷新，
	# 两者互相等，帧时间就会一会儿 16 毫秒一会儿 33 毫秒。要压帧率做测试就设 SW_FPS_CAP
	var cap := OS.get_environment("SW_FPS_CAP")
	Engine.max_fps = int(cap) if cap != "" else 0
	_add_pad_events()
	_record_boot()
	if OS.get_environment("SW_DEBUG_PORT") != "": port = int(OS.get_environment("SW_DEBUG_PORT"))
	if OS.get_environment("SW_SNAP") != "": snap_path = OS.get_environment("SW_SNAP")
	_srv.listen(port, "127.0.0.1")
	_make_cursor.call_deferred()

func _make_cursor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var cursor := Control.new()
	cursor.set_script(preload("res://scripts/autoload/virtual_cursor.gd"))
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cursor)
	get_tree().root.add_child(layer)
	_cursor = cursor
	_cursor_pos = get_viewport().get_visible_rect().size / 2.0

func _process(delta: float) -> void:
	_pump_remote()
	_frame_log(delta)
	_autoplay_step(delta)
	_record_tick(delta)
	_ft_tick(delta)
	# 连拍：着色器的抖动每换到一个还没拍过的相位就拍一张（见 debug_burst）
	if _burst_left > 0:
		var now := Time.get_ticks_msec()
		var phase := int(now * 0.008) % 10
		if phase != _burst_phase and not _burst_done.has(phase):
			_burst_phase = phase
			_burst_done[phase] = true
			_burst_left -= 1
			get_viewport().get_texture().get_image().save_png("%s_P%d.png" % [snap_path, phase])
		elif now - _burst_started > 40000:
			print("BURST 超时：只拍到 ", _burst_done.size(), " 个相位")
			_burst_left = 0
	if _cursor == null:
		return
	var size: Vector2 = get_viewport().get_visible_rect().size
	var pad_connected := has_pad()
	_cursor.visible = pad_connected
	# 正在执行一个排队的点击（遥控的 click，或者手柄的 A）：这三帧里别再推虚拟光标的位置。
	# 中间那一帧的"移回光标处"会把按钮的按下状态取消掉——掌机接着手柄，每帧都在推，遥控的点击就一直点不动
	if pad_connected and _click_state == 0:
		var stick := _stick_vector()
		if stick.length() > 0.0:
			_cursor_pos = (_cursor_pos + stick * CURSOR_SPEED * delta).clamp(Vector2.ZERO, size)
		# 接了手柄就以虚拟光标为准：每帧同步一次悬停位置
		_push_motion(_cursor_pos)
	# 排队的点击不依赖手柄是否连着
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var a_now := pad_connected and (_any_pad_button(JOY_BUTTON_A) or Time.get_ticks_msec() < _a_forced_until)
	if a_now and not _a_prev and hovered != null and _click_state == 0:
		_click_target = _cursor_pos
		_click_state = 1
	_a_prev = a_now
	match _click_state:
		1:
			_push_motion(_click_target)
			_click_state = 2
		2:
			_push_button(_click_target, true)
			_click_state = 3
		3:
			_push_button(_click_target, false)
			_click_state = 0
	_cursor.is_hot = hovered != null
	_cursor.pos_to_draw = _cursor_pos
	_cursor.queue_redraw()

# ---------- 手柄映射 ----------
func _axis(action: String, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = -1
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)

func _button(action: String, index: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = -1
	ev.button_index = index
	InputMap.action_add_event(action, ev)

func _add_pad_events() -> void:
	_axis("MoveForward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("MoveBack", JOY_AXIS_LEFT_Y, 1.0)
	_axis("MoveLeft", JOY_AXIS_LEFT_X, -1.0)
	_axis("MoveRight", JOY_AXIS_LEFT_X, 1.0)
	_button("MoveForward", JOY_BUTTON_DPAD_UP)
	_button("MoveBack", JOY_BUTTON_DPAD_DOWN)
	_button("MoveLeft", JOY_BUTTON_DPAD_LEFT)
	_button("MoveRight", JOY_BUTTON_DPAD_RIGHT)
	_button("Power", JOY_BUTTON_A)
	# "放灯"（手里的灯，规矩见 ruleset.gd）：键盘 E，手柄 X。在代码里注册，工程文件里不用写
	if not InputMap.has_action("PlaceLamp"):
		InputMap.add_action("PlaceLamp")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("PlaceLamp", key)
	_button("PlaceLamp", JOY_BUTTON_X)
	_button("OpenMenu", JOY_BUTTON_START)
	_button("OpenMenu", JOY_BUTTON_BACK)
	if InputMap.has_action("ui_cancel"):
		_button("ui_cancel", JOY_BUTTON_B)

# Legion Go 的左右手柄在系统里是两个独立设备，所以把所有设备的左摇杆加在一起
func _stick_vector() -> Vector2:
	var v := Vector2.ZERO
	for dev in Input.get_connected_joypads():
		var x := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
		if absf(x) < STICK_DEADZONE:
			x = 0.0
		if absf(y) < STICK_DEADZONE:
			y = 0.0
		v += Vector2(x, y)
	return v.limit_length(1.0)

func _any_pad_button(index: JoyButton) -> bool:
	for dev in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(dev, index):
			return true
	return false

## 现在按不按"接着手柄"算：真接着一个，或者调试遥控让按接着算（debug_pad_cursor——服务器上没有手柄，
## 演掌机上的那一路要它）
func has_pad() -> bool:
	return Input.get_connected_joypads().size() > 0 or _pad_forced

## 把手柄的虚拟光标挪到画面上的 p。长卷用（scripts/uis/lab/lab_scroll.gd 的 _pad_cursor_to）：
## 翻到去处那一段的时侯它落到"巡夜"上，滚到同伴那一段的时侯落到头一位结识的同伴上
func place_cursor(p: Vector2) -> void:
	_cursor_pos = p

## 自动测试用（tools/playtest/steps_port.txt）：开 n 个"连着但不发命令"的客户端连接，手一直拉着不松。
## 引擎（4.7）里 get_status 只回缓存的状态，客户端连接要自己 poll 才会从"正连"变成"连着"；服务器沙箱里
## 也要等它连上了才把这条连接交给监听口（掌机上内核是立刻交的）
##   call pad_adapter.gd debug_port_chatter 5
func debug_port_chatter(n: int) -> String:
	for i in n:
		var peer := StreamPeerTCP.new()
		if peer.connect_to_host("127.0.0.1", port) != OK:
			return "RESULT 调试口：没过，第 %d 个连接连不上" % (i + 1)
		for t in 20:
			peer.poll()
			if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
			OS.delay_msec(20)
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			peer.disconnect_from_host()
			return "RESULT 调试口：没过，第 %d 个连接连了 0.4 秒还没连上" % (i + 1)
		_chatter.append(peer)
	return "OK 开了 %d 个连着不发命令的连接（手拉着不松）" % n

## 一组连接各自的状态：没连 ×a 正连 ×b 连着 ×c 出错 ×d
func _statuses(peers: Array) -> String:
	var counts := [0, 0, 0, 0]
	for peer: StreamPeerTCP in peers:
		counts[clampi(peer.get_status(), 0, 3)] += 1
	var names := ["没连", "正连", "连着", "出错"]
	var out := ""
	for i in 4:
		if counts[i] > 0:
			out += " %s ×%d" % [names[i], counts[i]]
	return out.strip_edges()

## 自动测试用：调试口现在留着几个客户端连接（正发着这条命令的那一个也算在内）。
## 连上不发命令的那些过了 CLIENT_PATIENCE_MS 就该被请走（见 _pump_remote）。want 是该留着几个；
## held 是 debug_port_chatter 开的那些里现在还连着的个数（-1 是不查）。查了并且过了以后才把拉着的放手
##   call pad_adapter.gd debug_port_clients 6 5      开了半秒后：都还在
##   call pad_adapter.gd debug_port_clients 1 0      过了两秒：都被请走，对头那边的连接也跟着断了
func debug_port_clients(want: int, held := -1) -> String:
	var got := _clients.size()
	var still := 0
	for peer: StreamPeerTCP in _chatter:
		peer.poll()  # 对头挂断了，要 poll 一回才看得出来
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			still += 1
	var detail := "（开着 %d 个，还连着 %d 个；表里各连接的状态：%s）" % [_chatter.size(), still, _statuses(_clients)]
	if got == want and (held < 0 or still == held):
		if held >= 0:
			_chatter.clear()
		return "RESULT 调试口：通过（留着 %d 个连接）%s" % [got, detail]
	return "RESULT 调试口：没过，留着 %d 个连接，该是 %d 个；该连着 %d 个%s" % [got, want, held, detail]

## 自动测试用，分两步（调试口不等带 await 的函数，所以一条命令只做一半）：
##   call pad_adapter.gd debug_port_blank         连上、只发一个回车，挂着不等
##   call pad_adapter.gd debug_port_blank_check   过一会儿再查：它该得到了一声回话、并且被挂断（以前是留着不答、连着就不放）
var _blank: StreamPeerTCP = null

func debug_port_blank() -> String:
	_blank = StreamPeerTCP.new()
	if _blank.connect_to_host("127.0.0.1", port) != OK:
		return "RESULT 调试口（只发回车）：没过，连不上"
	# 非阻塞的连接刚发起时还没算连上，这会儿往里写是写不进去的：先等它连上
	for i in 20:
		_blank.poll()
		if _blank.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		OS.delay_msec(20)
	if _blank.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return "RESULT 调试口（只发回车）：没过，连了 0.4 秒还没连上"
	_blank.put_data("\n".to_utf8_buffer())
	return "OK 发了一个回车（下一条命令 debug_port_blank_check 查回话）"

func debug_port_blank_check() -> String:
	if _blank == null:
		return "RESULT 调试口（只发回车）：没过，先调 debug_port_blank"
	var peer := _blank
	_blank = null
	# 回话和挂断不一定同时到：一边收一边等，最多等两秒
	var reply := ""
	var gone := false
	for i in 40:
		peer.poll()
		gone = peer.get_status() != StreamPeerTCP.STATUS_CONNECTED
		if gone:
			break
		var n := peer.get_available_bytes()
		if n > 0:
			reply += peer.get_utf8_string(n)
		OS.delay_msec(50)
	if reply.begins_with("ERR 没有命令") and gone:
		return "RESULT 调试口（只发回车）：通过（答了一声就挂断）"
	return "RESULT 调试口（只发回车）：没过，回的是「%s」，挂断=%s" % [reply.strip_edges(), gone]

## 自动测试用：没有手柄的机器上也按接着手柄来——虚拟光标露面，每帧推它的位置（同真接着手柄）。
## 长卷在掌机上的那一路（肩键翻页、光标自己落到该落的那一项上、A 盖章）要在服务器上走一遍，靠的是它
##   call pad_adapter.gd debug_pad_cursor 1     按接着手柄来
##   call pad_adapter.gd debug_pad_cursor 0     照旧
func debug_pad_cursor(on: int) -> String:
	_pad_forced = on != 0
	return "OK %s" % ("按接着手柄来：虚拟光标露面" if _pad_forced else "照旧，有没有手柄看真接着的")

## 自动测试用：算按了一下手柄的 A——不挪虚拟光标，就在它现在停的位置点一下（掌机上按 A 走的就是这一段）
##   call pad_adapter.gd debug_pad_a
func debug_pad_a() -> String:
	_a_forced_until = Time.get_ticks_msec() + 150
	return "OK 按了一下 A（虚拟光标停在 %.0f,%.0f）" % [_cursor_pos.x, _cursor_pos.y]

# ---------- 合成鼠标事件（分三帧：移动、按下、抬起）----------
func _push_motion(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)

func _push_button(p: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.global_position = p
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	get_viewport().push_input(ev, true)

# ---------- 调试遥控 ----------
func _pump_remote() -> void:
	if _srv.is_connection_available():
		var newcomer := _srv.take_connection()
		_clients.append(newcomer)
		_client_since[newcomer] = Time.get_ticks_msec()
	for i in range(_clients.size() - 1, -1, -1):
		var c: StreamPeerTCP = _clients[i]
		var connected := c.get_status() == StreamPeerTCP.STATUS_CONNECTED
		# 连上却不发命令的（2026-12-03 掌机上有个观察脚本把命令写进了没人读的管道，就是这样连一回留一个，攒了 73 个，
		# 每一帧挨个问一遍）：对头关没关得 poll 一回才知道（get_status 回的是缓存），所以照连上多久算，到了数就请它走
		if not connected or Time.get_ticks_msec() - int(_client_since.get(c, 0)) > CLIENT_PATIENCE_MS:
			c.disconnect_from_host()
			_clients.remove_at(i)
			_client_since.erase(c)
			continue
		var n := c.get_available_bytes()
		if n <= 0:
			continue
		var line: String = c.get_data(n)[1].get_string_from_utf8().strip_edges()
		if line.is_empty():
			# 只发来一个回车（或者发来的不是文字）：也答一声、挂断，别让它挂着没完
			c.put_data("ERR 没有命令\n".to_utf8_buffer())
			c.disconnect_from_host()
			_clients.remove_at(i)
			_client_since.erase(c)
			continue
		c.put_data((_handle(line) + "\n").to_utf8_buffer())
		# 答完就挂断：客户端读到结尾符立刻返回，不用干等到超时（一条命令一个连接）
		c.disconnect_from_host()
		_clients.remove_at(i)
		_client_since.erase(c)
		continue

func _handle(line: String) -> String:
	var parts: PackedStringArray = line.split(" ")
	match parts[0]:
		"hello":
			return "OK pad adapter"
		"size":
			var s: Vector2 = get_viewport().get_visible_rect().size
			return "OK viewport %dx%d window %dx%d joypads %d fps %d" % [
				int(s.x), int(s.y),
				DisplayServer.window_get_size().x, DisplayServer.window_get_size().y,
				Input.get_connected_joypads().size(), Engine.get_frames_per_second()]
		"snapshot":
			var img := get_viewport().get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
			img.save_jpg(snap_path + ".jpg", 0.85)
			return "OK snapshot %dx%d" % [img.get_width(), img.get_height()]
		"full":
			get_viewport().get_texture().get_image().save_png(snap_path + ".png")
			return "OK full png"
		"scene":
			var cur: Node = get_tree().current_scene
			return "OK scene %s (%s) paused=%s" % [
				cur.name if cur != null else "<none>",
				cur.scene_file_path if cur != null else "",
				str(get_tree().paused)]
		"pad":
			var lines: Array = []
			for dev in Input.get_connected_joypads():
				lines.append("pad %d '%s' L=(%.2f,%.2f) R=(%.2f,%.2f) A=%s B=%s Start=%s" % [
					dev, Input.get_joy_name(dev),
					Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y),
					Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y),
					Input.is_joy_button_pressed(dev, JOY_BUTTON_A),
					Input.is_joy_button_pressed(dev, JOY_BUTTON_B),
					Input.is_joy_button_pressed(dev, JOY_BUTTON_START)])
			return "\n".join(lines) if lines.size() > 0 else "NO-PAD"
		"ui":
			return _dump_ui()
		"texts":
			return _dump_texts()
		"click":
			if parts.size() < 3:
				return "ERR usage: click x y"
			_click_target = Vector2(parts[1].to_float(), parts[2].to_float())
			_cursor_pos = _click_target          # 虚拟光标跟着挪过去（画面上看得见它在点哪儿）
			_click_state = 1
			return "OK click queued"
		"move":
			if parts.size() < 3:
				return "ERR usage: move x y"
			_cursor_pos = Vector2(parts[1].to_float(), parts[2].to_float())
			_push_motion(_cursor_pos)
			return "OK moved"
		"keydown", "keyup":
			var held := InputEventKey.new()
			held.physical_keycode = OS.find_keycode_from_string(parts[1])
			held.keycode = held.physical_keycode
			held.pressed = parts[0] == "keydown"
			get_viewport().push_input(held)
			return "OK " + parts[0] + " " + parts[1]
		"key":
			var code := OS.find_keycode_from_string(parts[1])
			var down := InputEventKey.new()
			down.physical_keycode = code
			down.keycode = code
			down.pressed = true
			get_viewport().push_input(down)
			var up := InputEventKey.new()
			up.physical_keycode = code
			up.keycode = code
			up.pressed = false
			get_viewport().push_input(up)
			return "OK key " + parts[1]
		"spawn":
			# spawn res://resources/heart.tres [次数]：把指定的那样东西放几个到棋盘上（不清场；清场用 debug_spawn 0）
			if parts.size() < 2:
				return "ERR usage: spawn <资源路径> [次数]"
			return _spawn_path(parts[1], int(parts[2]) if parts.size() > 2 else 1)
		"call":
			# 第三个参数以后：写得成整数的按整数传，其余的按文字传（录像的名字就是文字：debug_record 3 20 ring）
			var args: Array = []
			for extra in parts.slice(3):
				args.append(int(extra) if extra.is_valid_int() else extra)
			return _call(parts[1], parts[2], args)
	return "ERR unknown command"

func _dump_ui() -> String:
	var out := ""
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is BaseButton and node.is_visible_in_tree():
			var b: BaseButton = node
			var r: Rect2 = b.get_global_rect()
			var label: String = (b as Button).text if b is Button else ""
			if label == "":
				for child in b.get_children():
					if child is Label or child is RichTextLabel:
						label = child.text
			if b.tooltip_text != null and b.tooltip_text != "":
				label += "  (tip: %s)" % b.tooltip_text
			# 末尾带上节点名：测试脚本按节点名找按钮，界面文字改了也不受影响
			out += "BTN [%d,%d %dx%d] %s <%s>\n" % [
				int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y), label.strip_edges(), b.name]
		for child in node.get_children():
			stack.push_back(child)
	return out if out != "" else "NO-BUTTONS"

func _dump_texts() -> String:
	var items: Array = []
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if (node is Label or node is RichTextLabel or node is Button) and node.is_visible_in_tree():
			var text: String = ""
			if node is RichTextLabel:
				text = (node as RichTextLabel).get_parsed_text()
			else:
				text = str(node.get("text"))
			text = text.strip_edges()
			if text != "":
				var r: Rect2 = (node as Control).get_global_rect()
				items.append([int(r.position.y), int(r.position.x), text.replace("\n", " / ").substr(0, 80)])
		for child in node.get_children():
			stack.push_back(child)
	items.sort()
	var out: Array = []
	for it in items:
		out.append("(%d,%d) %s" % [it[1], it[0], it[2]])
	return "\n".join(out) if out.size() > 0 else "NO-TEXT"

func _call(script_sub: String, method: String, args: Array) -> String:
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var s: Script = node.get_script()
		if s != null and s.resource_path.contains(script_sub) and node.has_method(method):
			var result: Variant = node.callv(method, args)
			return "OK called %s -> %s" % [method, str(result)]
		for child in node.get_children():
			stack.push_back(child)
	return "ERR not found %s.%s" % [script_sub, method]

# 下面几个是调试用的方法，配合遥控的 call 命令：
#   call pad_adapter.gd debug_state          看当前局面的一行摘要
#   call pad_adapter.gd debug_jump_to 3      让主角直接跳到离它最近的某种类型的格子（0 普通 1 脆格 2 障碍 3 补给格）
#                                            再带一个 1 表示只要上面没有东西的空格子，例如 debug_jump_to 3 1
#   call pad_adapter.gd debug_pick_character 0   在选人界面选第几张卡（从 0 数）并进游戏，不用算卡片的坐标
#   call pad_adapter.gd debug_char_variant 1     排查用：把主角的头、身子临时换成 assets/dev/head_N.png、body_N.png

#   call pad_adapter.gd debug_spawn 0        把格子上的东西清掉（传送门留着）
#   spawn res://resources/heart.tres 3    把指定的那样东西放 3 个到棋盘上，不清场（平时不会自己出现的东西，比如心、宝箱、骰子，用它）
#   call pad_adapter.gd debug_spawn 5        清场，再把编号是 5 的那样东西放在离镜头最近的一块空格子上
#   call pad_adapter.gd debug_spawn 5 12     清场后一次放 12 个（一样东西有几个随机外观的版本时，多放几个才都能看到）
#                                         编号见日志里的 SPAWNABLE 清单：先是能收的（鱼、大鱼、心），再是道具，最后是传送门
var spawnable: Array = []
var spawned_count := 0

func debug_spawn(code: int, times: int = 1) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if spawnable.is_empty():
		for group in [main.fishes, main.upgrades, [main.end_portal]]:
			for res in group:
				if res: spawnable.append(res)
	# 清场：传送门是关卡的一部分，留着
	for tile in main.grid.tiles.values():
		if tile.object and tile.object != main.end_portal_instance:
			tile.object.queue_free()
			tile.object = null
	main.update_tiles_color()
	if code <= 0:
		spawned_count = 0
		return "cleared the board"
	if code == 1 and spawned_count == 0:
		_list_spawnable()
	if code > spawnable.size(): return "no such thing: %d (there are %d)" % [code, spawnable.size()]
	return _put(spawnable[code - 1], times)

func _put(res: ObjectResource, times: int) -> String:
	# 一样东西放几个，从离镜头最近的空格子放起
	var main := get_node("/root/Main")
	var placed: PackedStringArray = []
	for i in maxi(times, 1):
		var empty: Array = main.grid.get_empty_tiles()
		if empty.is_empty(): break
		empty.sort_custom(func(a, b): return a.global_position.z > b.global_position.z or (a.global_position.z == b.global_position.z and a.global_position.x < b.global_position.x))
		var tile: Tile = empty[mini(spawned_count, empty.size() - 1)]
		_place(res, tile)
		spawned_count += 1
		placed.append(tile.name)
	return "spawned %s on %s" % [res.resource_path.get_file(), ", ".join(placed)]

func _spawn_path(res_path: String, times: int) -> String:
	# 游戏平时只往棋盘上放 fishes 和 upgrades 里的那几样；心、宝箱、骰子这些要按资源路径指定
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if not ResourceLoader.exists(res_path): return "no such resource: " + res_path
	var res: ObjectResource = load(res_path)
	if not spawnable.has(res): spawnable.append(res)
	return _put(res, times)

var _listed := false

func _list_spawnable() -> void:
	# 每次进游戏只往日志里打印一次清单；drive_v100.sh 会把它带到输出里
	if _listed: return
	_listed = true
	var listing: PackedStringArray = []
	for i in spawnable.size():
		listing.append("%d=%s" % [i + 1, spawnable[i].resource_path.get_file()])
	print("SPAWNABLE ", ", ".join(listing))

func debug_spawn_all(start: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	debug_spawn(0)
	_list_spawnable()
	var placed: PackedStringArray = []
	# 先把空格子排好再逐个放，不依赖放上去之后格子状态的刷新
	var empty: Array = main.grid.get_empty_tiles()
	empty.sort_custom(func(a, b): return a.global_position.z > b.global_position.z or (a.global_position.z == b.global_position.z and a.global_position.x < b.global_position.x))
	# 最后一样是传送门，它本来就在棋盘上，不放
	var code := 1 + maxi(start, 0)
	while code < spawnable.size() and code - start - 1 < empty.size():
		var tile: Tile = empty[code - start - 1]
		_place(spawnable[code - 1], tile)
		placed.append("%d=%s@%s" % [code, spawnable[code - 1].resource_path.get_file(), tile.name])
		code += 1
	spawned_count = placed.size()
	return "placed %d: %s" % [placed.size(), ", ".join(placed)]

func _place(res: ObjectResource, tile: Tile) -> void:
	# 照 main.gd 里 spawn_fish 的顺序：先进场景树再设位置（原来的 spawn_object_at_position 是先设位置后进树，会报错）
	var main := get_node("/root/Main")
	var obj: Fish = main.FISH.instantiate()
	main.add_child(obj)
	tile.object = obj
	obj.global_position = tile.global_position
	obj.load_resource(res)

func debug_burst(count: int) -> String:
	_burst_left = mini(count, 10)
	_burst_phase = -1
	_burst_done = {}
	_burst_started = Time.get_ticks_msec()
	return "burst started: %d frames" % _burst_left

func debug_burst_status() -> String:
	return "done %d" % _burst_done.size() if _burst_left <= 0 else "waiting %d" % _burst_left

func _tex_name(tex: Texture2D) -> String:
	return tex.resource_path.replace("res://", "") if tex.resource_path != "" else "<内嵌 %dx%d>" % [tex.get_width(), tex.get_height()]

func _thing_name(node: Node) -> String:
	var res = node.get("resource")
	if res is Resource and res.resource_path != "":
		return res.resource_path.get_file()
	return String(node.name)

func _short_path(node: Node, owner_of: Dictionary) -> String:
	# 这个精灵属于什么：格子上的东西、主角、格子本身，或者界面上离它最近的那个有名字的控件
	var cur: Node = node
	var steps := 0
	while cur != null and steps < 6:
		if owner_of.has(cur):
			return String(owner_of[cur])
		cur = cur.get_parent()
		steps += 1
	var names: PackedStringArray = []
	cur = node
	while cur != null and names.size() < 3:
		names.append(String(cur.name))
		cur = cur.get_parent()
	names.reverse()
	return "/".join(names)

func _node_texture(node: Node, cam: Camera3D) -> Array:
	# 返回 [贴图, 类别, 画布大小, 在画面上的范围]；不是带贴图的可见节点就返回空的
	var art: Texture2D = null
	if node is Sprite3D:
		var s: Sprite3D = node
		if cam == null or s.texture == null: return []
		var size: Vector2 = s.texture.get_size()
		if s.region_enabled: size = s.region_rect.size
		if s.hframes > 1: size.x /= s.hframes
		if s.vframes > 1: size.y /= s.vframes
		# 这块面片是按 sprite 自己的贴图定大小的；着色器里真正画出来的那张图（texture_albedo）可能换过
		art = s.texture
		var mat := s.material_override as ShaderMaterial
		if mat != null and mat.get_shader_parameter("texture_albedo") is Texture2D:
			art = mat.get_shader_parameter("texture_albedo")
		var half: Vector3 = Vector3(size.x * s.pixel_size, size.y * s.pixel_size, 0.0) * 0.5
		var r := Rect2()
		for i in 4:
			var corner := Vector3(half.x if (i & 1) != 0 else -half.x, half.y if (i & 2) != 0 else -half.y, 0.0)
			var p: Vector2 = cam.unproject_position(s.global_transform * corner)
			r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
		return [art, "3D", r, Vector2(r.size.x / art.get_width(), r.size.y / art.get_height())]
	var tex: Texture2D = null
	if node is TextureRect:
		var t: TextureRect = node
		# 界面上的精灵也是着色器里 texture_albedo 那张图（比如选人卡片，运行时按角色换图），节点的 texture 只是占位
		var mat := t.material as ShaderMaterial
		if mat != null and mat.get_shader_parameter("texture_albedo") is Texture2D:
			tex = mat.get_shader_parameter("texture_albedo")
		elif t.texture is Texture2D:
			tex = t.texture
		if tex == null: return []
		var r: Rect2 = t.get_global_rect()
		var fit: Vector2 = r.size / Vector2(tex.get_width(), tex.get_height())
		# 保持长宽比的模式下，画布不会铺满整个矩形
		if t.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT or t.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED or t.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			fit = Vector2.ONE * (maxf(fit.x, fit.y) if t.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED else minf(fit.x, fit.y))
		return [tex, "2D", get_viewport().get_final_transform() * r, fit]
	if node is NinePatchRect:
		if not (node.texture is Texture2D): return []
		tex = node.texture
		return [tex, "2D", get_viewport().get_final_transform() * node.get_global_rect(), node.get_global_transform().get_scale()]
	if node is TextureButton:
		if not (node.texture_normal is Texture2D): return []
		tex = node.texture_normal
		return [tex, "2D", get_viewport().get_final_transform() * node.get_global_rect(), node.get_global_transform().get_scale()]
	if node is Sprite2D:
		if not (node.texture is Texture2D): return []
		tex = node.texture
		var r: Rect2 = node.get_rect()
		return [tex, "2D", get_viewport().get_final_transform() * node.get_global_transform() * r, node.get_global_transform().get_scale()]
	return []

func debug_rects() -> String:
	# 标题页、选人页这些纯界面的场景没有镜头，只量界面上的贴图
	var cam: Camera3D = get_viewport().get_camera_3d()
	var main := get_node_or_null("/root/Main")
	var owner_of := {}
	if main != null:
		for tile in main.grid.tiles.values():
			if tile.object: owner_of[tile.object] = "%s@%s" % [_thing_name(tile.object), tile.name]
	# 贴图 → 按类别和 zoom 分组：[个数, 最小 zoom, 最大 zoom, 最大那一个的范围, 它在哪]
	var info := {}
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if (node is CanvasItem or node is Node3D) and node.is_visible_in_tree():
			var found: Array = _node_texture(node, cam)
			if not found.is_empty() and found[3].x > 0.0:
				var zoom: float = found[3].x
				var key := "%s|%s|%.2f" % [_tex_name(found[0]), found[1], zoom]
				if not info.has(key):
					info[key] = [0, zoom, zoom, found[2], _short_path(node, owner_of)]
				info[key][0] += 1
		for child in node.get_children():
			stack.push_back(child)
	if info.is_empty(): return "no textured nodes on screen"
	var keys := info.keys()
	keys.sort()
	var out: PackedStringArray = []
	for key in keys:
		var parts: PackedStringArray = key.split("|")
		var it: Array = info[key]
		var r: Rect2 = it[3]
		out.append("RECT %s  x%d  zoom %s  画面 [%d,%d %dx%d]  %s" % [
			parts[0], it[0], parts[2], r.position.x, r.position.y, r.size.x, r.size.y, it[4]])
	return "
".join(out)

#   call pad_adapter.gd debug_goto_level 12   直接跳到第几关（主线 1 到 12；长夜模式里是第几更，可以更大）。
#                                           镜头会按棋盘大小拉远，棋盘越大、离镜头越远的东西在屏幕上越小：
#                                           细节要在最小的那种情况下也看得出来
#   call pad_adapter.gd debug_seed 7         把长夜模式的随机数定住（只在内存里）：之后再生成的棋盘每次都一样，自动测试用。
#                                           定完要再跳一次关（debug_goto_level），眼前的这张不会变
func debug_goto_level(n: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var name := ""
	if main.is_endless():
		main.current_level_index = n - 1
		main.load_level(main.endless_level(n))
		name = "长夜"
	else:
		var levels: Array = main.levels
		if n < 1 or n > levels.size(): return "no level %d (there are %d)" % [n, levels.size()]
		main.current_level_index = n - 1
		main.load_level(levels[n - 1])
		name = levels[n - 1].level_name
	main.reset_upgrades()
	main.load_character(Game.selected_character)
	return "loading level %d (%s)" % [n, name]

## 把长夜模式的随机数定住（只在内存里）：之后生成的每一更棋盘，都和上一次用同一个种子时的一样。自动测试靠它不靠运气
func debug_seed(seed_value: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	main.endless_rng.seed = seed_value
	return "endless seed set to %d" % seed_value

#   call pad_adapter.gd debug_unlock_all  把所有角色设成已解锁（只在内存里，不写存档），选人界面马上刷新
func debug_unlock_all() -> String:
	Game.unlocked_characters = Game.characters.duplicate()
	var title := get_node_or_null("/root/Title")
	if title and title.has_method("update_characters"): title.update_characters()
	return "unlocked %d characters" % Game.unlocked_characters.size()

#   call pad_adapter.gd debug_play_character 3   游戏里直接把主角换成第几张卡的角色（只换头和身子的图，数值不变），看新角色的实拍用
func debug_play_character(index: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var list: Array = Game.characters
	if index < 0 or index >= list.size(): return "no character %d (there are %d)" % [index, list.size()]
	Game.selected_character = list[index]
	main.character.load_resource(list[index])
	# HUD 上技能按钮里的图标也跟着换（照 main.gd 的 load_character）
	main.active_control.active_effect_sprite.material.set("shader_parameter/texture_albedo", list[index].active_effect_sprite)
	# 没有自己身子图的角色用的是共用的那张；从守夜人换过来的时候要把它换回去
	if not list[index].body_sprite:
		main.character.get_node("SpriteContainer/BodySprite").material_override.set("shader_parameter/texture_albedo", load("res://assets/sprites/characters/body.png"))
	return "now showing %s" % list[index].character_name

#   call pad_adapter.gd debug_icon_set other  把技能按钮上的图标临时换成另一版，看它在这个按钮里长什么样。
#                                             写 a 是甲「器物」，b 是乙「示效」，other 是平时不用的那一版。游戏里平时用的那一版在角色资源
#                                             指着的原图上，另一版在 assets/sprites/ui/actions/<a 或 b>/ 里，哪一版平时用由
#                                             tools/art/skill_icons.py 决定；换角色（debug_play_character）以后图标换回平时那一版，要再调一回
func debug_icon_set(version: String) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var res_path: String = Game.selected_character.active_effect_sprite.resource_path
	var versions: Array = ["a", "b"] if version == "other" else [version]
	for v in versions:
		var path := "%s/%s/%s" % [res_path.get_base_dir(), v, res_path.get_file()]
		if not ResourceLoader.exists(path): continue
		var tex: Texture2D = load(path)
		# 图是着色器画出来的（texture_albedo），TextureRect 自己那张只管占多大地方
		main.active_control.active_effect_sprite.texture = tex
		main.active_control.active_effect_sprite.material.set("shader_parameter/texture_albedo", tex)
		return path
	return "没有 %s 那一版（%s）" % [version, res_path.get_base_dir()]

#   call pad_adapter.gd debug_charge_full    把技能充能充满：HUD 上的技能图标变成亮色，抖动也更大（充能后 displacement_power 从 0.5 变成 2.0）
#   call pad_adapter.gd debug_charge_empty   把充能放空
func debug_charge(amount: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var cc = main.active_control.charges_control
	cc.charges = cc.max_charges if amount > 0 else 0
	for i in cc.charges_container.get_child_count():
		cc.charges_container.get_child(i).set_enabled(i < cc.charges)
	cc.update()
	main.active_control.update()
	return "charges %d/%d" % [cc.charges, cc.max_charges]

#   call pad_adapter.gd debug_lock_all     把除了守夜人以外的角色重新锁上（只在内存里，不写存档），选人界面马上刷新。拍锁定状态用
func debug_lock_all() -> String:
	Game.unlocked_characters = Game.characters.filter(func(a: CharacterResource): return not a.locked)
	var title := get_node_or_null("/root/Title")
	if title and title.has_method("update_characters"): title.update_characters()
	return "locked: %d unlocked left" % Game.unlocked_characters.size()

#   call pad_adapter.gd debug_marker 1    排查用：让主角的技能临时变成"回到上一格"并充满充能，刚离开的格子上就会出现弯箭头记号。
#                                       现在的六个角色都没有这个技能，平时看不到那个记号
func debug_marker(on: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var res: CharacterResource = Game.selected_character
	res.active_effect = CharacterResource.ActiveEffect.ReturnToLastPosition if on > 0 else CharacterResource.ActiveEffect.SpawnFishes
	debug_charge(1)
	main.update_tiles_color()
	return "marker on" if on > 0 else "marker off"

#   call pad_adapter.gd debug_tutorial_reset   把新手教程从头来一遍（只在内存里，不写存档）：之后该弹的提示都会再弹
#   call pad_adapter.gd debug_tutorial_card    随时把"玩法"卡片调出来
func debug_tutorial_reset() -> String:
	Game.tutorial_seen = {}
	var main := get_node_or_null("/root/Main")
	if main and main.tutorial:
		main.tutorial._shown = {}
		main.tutorial.hint_label.visible = false
	return "tutorial reset: %d seen" % Game.tutorial_seen.size()

func debug_tutorial_card() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or main.tutorial == null: return "not in game"
	main.tutorial.show_card(not Game.tutorial_seen.has(Tutorial.RULES_SEEN))
	return "card shown"

#   call pad_adapter.gd debug_tutorial_hint 2   手动弹一条提示（1 踩到空格子，2 技能充满，3 水车开了），拍图用
#   call pad_adapter.gd debug_tutorial_seen    看哪些提示已经看过
func debug_tutorial_hint(code: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or main.tutorial == null: return "not in game"
	var names := ["empty", "skill", "portal"]
	if code < 1 or code > names.size(): return "no such hint: %d" % code
	main.tutorial.hint(names[code - 1])
	return "hint %s" % names[code - 1]

#   call pad_adapter.gd debug_tutorial_fake_pad 1   排查用：让新手教程按"接了手柄"来写操作说明（测试机上没有手柄）
func debug_tutorial_fake_pad(on: int) -> String:
	Tutorial.fake_pad = on > 0
	return "fake pad %s" % Tutorial.fake_pad

func debug_tutorial_seen() -> String:
	return "seen: " + ", ".join(Game.tutorial_seen.keys())

## 让某几条提示再看一遍（ids 用逗号隔开，例如 debug_tutorial_forget drum,shadow）：录录像的时侯用。
## 别的提示照旧，玩法卡片也不会再弹
func debug_tutorial_forget(ids: String) -> String:
	var n := 0
	for id in ids.split(","):
		if Game.tutorial_seen.has(id):
			Game.tutorial_seen.erase(id)
			n += 1
	var main := get_node_or_null("/root/Main")
	if main and main.tutorial:
		for id in ids.split(","):
			main.tutorial._shown.erase(id)
	return "OK 这几条提示会再看一遍：%s（清掉了 %d 条）" % [ids, n]

func debug_char_variant(index: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var swapped: Array[String] = []
	for pair in [["HeadSprite", "head"], ["BodySprite", "body"]]:
		var path := "res://assets/dev/%s_%d.png" % [pair[1], index]
		if ResourceLoader.exists(path):
			main.character.get_node("SpriteContainer/" + pair[0]).material_override.set("shader_parameter/texture_albedo", load(path))
			swapped.append(pair[1])
	return "swapped: " + ", ".join(swapped) if swapped else "no variant %d" % index

func debug_char_tree() -> String:
	# 排查用：列出主角下面的所有节点，精灵的话带上位置、贴图、是否受灯光
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var out: PackedStringArray = []
	var stack: Array = [[main.character, 0]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var extra := ""
		if node is Sprite3D:
			var s: Sprite3D = node
			extra = "  pos=(%.2f,%.2f,%.2f) vis=%s shaded=%s tex=%s size=%s" % [s.global_position.x, s.global_position.y, s.global_position.z,
				s.visible, s.shaded, s.texture.resource_path.get_file() if s.texture else "-",
				str(s.texture.get_size()) if s.texture else "-"]
		elif node is MeshInstance3D or node is GPUParticles3D or node is Label3D:
			extra = "  vis=%s" % node.visible
		out.append("%s%s (%s)%s" % ["  ".repeat(pair[1]), node.name, node.get_class(), extra])
		var kids: Array = node.get_children()
		kids.reverse()
		for child in kids:
			stack.push_back([child, pair[1] + 1])
	return "\n".join(out)

func debug_char_flags(flags: int) -> String:
	# 排查用，按位开关：1 隐藏头的精灵，2 隐藏身子的精灵，4 关掉拖尾粒子，8 关掉格子上所有物体的粒子
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var ch: Node3D = main.character
	ch.get_node("SpriteContainer/HeadSprite").visible = flags & 1 == 0
	ch.get_node("SpriteContainer/BodySprite").visible = flags & 2 == 0
	ch.get_node("SpriteContainer/TrailParticles3D").emitting = flags & 4 == 0
	if flags & 8:
		for tile in main.grid.tiles.values():
			if tile.object and tile.object is Fish:
				for n in ["BubbleParticles", "SplashParticles", "LootParticles"]:
					var part = tile.object.get_node_or_null(n)
					if part: part.emitting = false
	return "flags=%d head_visible=%s body_visible=%s trail_emitting=%s" % [flags,
		ch.get_node("SpriteContainer/HeadSprite").visible, ch.get_node("SpriteContainer/BodySprite").visible,
		ch.get_node("SpriteContainer/TrailParticles3D").emitting]

func debug_pick_character(index: int) -> String:
	var container := get_node_or_null("/root/Title/CanvasLayer/TitleControl/CharacterSelect/CharactersContainer")
	if container == null: return "not on the character select screen"
	if index < 0 or index >= container.get_child_count():
		return "no card %d (there are %d)" % [index, container.get_child_count()]
	var card = container.get_child(index)
	if not card.is_enabled: return "card %d is locked" % index
	Game.selected_character = card.resource
	SceneManager.load_game()
	return "picked card %d (%s), loading game" % [index, card.resource.character_name]

## 自动测试用（tools/playtest/steps_lab_enter.txt）：进了游戏以后核对这一局是按哪个去处开的，结论给 RESULT。
## want 是 campaign（巡夜）、endless（长夜）或 versus（对战）：巡夜、长夜要对得上、而且不是对战（Game.versus 是空的、
## 场上没挂对战的玩法）；对战要有对战的玩法。在长卷上挑去处那一步以前没记进 Game，这儿就是查这个
func debug_run_check(want: String) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 进游戏（%s）：没过，现在不在游戏里" % want
	var problems: Array[String] = []
	var said := "长夜" if Game.game_mode == Game.GameMode.ENDLESS else "巡夜"
	if want == "versus":
		if Game.versus == "" or main.versus == null:
			problems.append("挑的是对战，开出来的不是对战（Game.versus=%s）" % Game.versus)
	else:
		if want == "campaign" and Game.game_mode != Game.GameMode.CAMPAIGN:
			problems.append("挑的是巡夜，开出来是%s（Game.game_mode=%d）" % [said, Game.game_mode])
		if want == "endless" and Game.game_mode != Game.GameMode.ENDLESS:
			problems.append("挑的是长夜，开出来是%s（Game.game_mode=%d）" % [said, Game.game_mode])
		if Game.versus != "" or main.versus != null:
			problems.append("开着对战（Game.versus=%s）" % Game.versus)
	if not problems.is_empty():
		return "RESULT 进游戏（%s）：没过，%s" % [want, "；".join(problems)]
	if want == "versus":
		return "RESULT 进游戏（versus）：通过（开的是%s）" % VersusBase.NAMES.get(Game.versus, "?")
	return "RESULT 进游戏（%s）：通过（开的是%s，不是对战，第 %d 关）" % [want, said, main.current_level_index + 1]

## 自动测试用（tools/playtest/steps_lab_enter.txt）：进了游戏以后调，最好趁玩法说明卡片还开着——幕布（换关的过场）得已经收起了。
## 进游戏时幕布由 SceneManager 盖上，该由 Main.load_level 在棋盘摆好以后掀、掀完了才弹会暂停游戏的卡片；以前 SceneManager
## 在换幕那一段也抢先掀了一回，棋盘没摆好幕布就开了，头一回进关卡片在掀到一半时弹出来，墨幕冻在半路（GitHub 上的 #12）。
## 结论给 RESULT
func debug_curtain_check() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 幕布：没过，现在不在游戏里"
	var card: String = "开着" if main.tutorial.card_open() else "没开"
	if SceneManager.scene_transition_control.visible:
		return "RESULT 幕布：没过，进了游戏幕布还盖着（卡片%s，这一关%s）" % [card, "摆好了" if main.level_ready else "没摆好"]
	return "RESULT 幕布：通过（已经收起；卡片%s）" % card

func debug_state() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game (scene has no Main node)"
	var counts := {}
	var available := 0
	var broken := 0
	for tile in main.grid.tiles.values():
		counts[tile.tile_type] = counts.get(tile.tile_type, 0) + 1
		if tile.is_available: available += 1
		if tile.is_broken(): broken += 1
	var pos: Vector2 = main.grid.world_to_grid_position(main.character.global_position)
	return "label='%s' index=%d mode=%d tiles=%d types=%s available=%d broken=%d moves=%d combo=%d fish=%d/%d credits=%.1f pos=(%.1f,%.1f) score=%d records=%s missteps=%d shields=%d reach=%.2f dealt=%s ready=%s skill=%d/%d usable=%s aim=%d left=%d cand=%d levels=%d twist='%s'" % [
		main.level_label.text, main.current_level_index, Game.game_mode, main.grid.tiles.size(), counts, available, broken,
		main.moves_left, main.combo, main.current_fish_count, main.fish_before_end_portal, main.credits, pos.x, pos.y,
		main.score, Game.best_records, main.level_missteps, main.shields, main._reach_now(), str(not main.current_deal.is_empty()), str(main.level_ready),
		main.active_control.charges_control.charges, main.active_control.charges_control.max_charges, str(main.can_use_skill()),
		main.aiming, main.aim_left, main.aim_list.size(), main.levels.size(), main.fail_title]

func debug_jump_to(tile_type: int, empty_only: int = 0) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.character.is_jumping: return "busy: still jumping"
	var best: Tile = null
	var best_d := 1e12
	var cpos: Vector3 = main.character.global_position
	for tile in main.grid.tiles.values():
		if tile.tile_type != tile_type or tile == main.character.target_tile or not tile.is_landable(): continue
		if empty_only != 0 and tile.object != null: continue
		var d: float = tile.global_position.distance_to(cpos)
		if d < best_d:
			best_d = d
			best = tile
	if best == null: return "no such tile"
	main.character.move_to(best)
	return "jumping to (%.1f, %.1f), distance %.1f" % [best.global_position.x, best.global_position.z, best_d]

#   call pad_adapter.gd debug_next_fish      让主角跳到离它最近的有鱼的格子；鱼吃完了就跳进终点传送门
# 配合起来就能把"吃满鱼 → 传送门打开 → 进门 → 下一关"这条真实的过关流程整个走一遍

func debug_next_fish() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.character.is_jumping: return "busy: still jumping"
	var cpos: Vector3 = main.character.global_position
	var best_fish: Tile = null
	var best_portal: Tile = null
	var fish_d := 1e12
	var portal_d := 1e12
	for tile in main.grid.tiles.values():
		if tile == main.character.target_tile or not tile.is_landable() or tile.object == null: continue
		var d: float = tile.global_position.distance_to(cpos)
		if tile.object.is_portal:
			if d < portal_d:
				portal_d = d
				best_portal = tile
		elif not tile.object.is_upgrade and d < fish_d:
			fish_d = d
			best_fish = tile
	if best_fish != null:
		main.character.move_to(best_fish)
		return "jumping to fish at (%.1f, %.1f)" % [best_fish.global_position.x, best_fish.global_position.z]
	if best_portal != null:
		main.character.move_to(best_portal)
		return "no fish left, jumping to portal at (%.1f, %.1f)" % [best_portal.global_position.x, best_portal.global_position.z]
	return "no fish and no portal found"

#   call pad_adapter.gd debug_board_screen   棋盘在屏幕上占的范围（像素），用来确认整张棋盘都在画面里

func debug_board_screen() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var size: Vector2 = get_viewport().get_visible_rect().size
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	var half: float = main.grid.tile_size.x * 0.5
	for tile in main.grid.tiles.values():
		# 四个角都算：格子有大小，只算中心点的话边缘可能已经出画面了
		for corner in [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(-half, 0, half), Vector3(half, 0, half)]:
			var p: Vector2 = main.camera_3d.unproject_position(tile.global_position + corner)
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var fits: bool = lo.x >= 0.0 and hi.x <= size.x and lo.y >= 0.0 and hi.y <= size.y
	return "棋盘在画面里: x %.0f..%.0f  y %.0f..%.0f（画面 %dx%d）  镜头距离 %.2f  可挪 %.2f  放得下=%s" % [
		lo.x, hi.x, lo.y, hi.y, size.x, size.y, main.camera_dist, main.camera_slack, fits]

#   call pad_adapter.gd debug_set_view_height 720   把窗口改成 1152×720（16:10，掌机屏幕的比例）；改回 648 就是 16:9
# 注意：在 V100 那个没有窗口管理器的测试环境里，窗口变了但画面尺寸不会跟着变，所以量掌机比例
# 要在启动时就指定分辨率（tools/playtest/launch_v100.sh 的 SW_RES），这个方法留给有桌面环境的情况

func debug_set_view_height(height: int) -> String:
	DisplayServer.window_set_size(Vector2i(1152, height))
	var size := DisplayServer.window_get_size()
	return "window %dx%d" % [size.x, size.y]

#   call pad_adapter.gd debug_watch         在游戏里按帧记录 14 秒：碎掉的脆格数、步数、连击、是否在跳、所在的格子
#   call pad_adapter.gd debug_report        取上面记录到的内容（只列状态发生变化的时刻）
# 脆格从碎掉到恢复只有 2.5 秒，在游戏里记时间线比从外面掐表可靠。

var _watch_log: PackedStringArray = []
var _watching := false

func debug_watch() -> String:
	if _watching: return "already watching"
	if get_node_or_null("/root/Main") == null: return "not in game"
	_watching = true
	_watch_log.clear()
	var start := Time.get_ticks_msec()
	var last := ""
	while Time.get_ticks_msec() - start < 14000:
		await get_tree().process_frame
		var main := get_node_or_null("/root/Main")
		if main == null: break
		var broken := 0
		for tile in main.grid.tiles.values():
			if tile.is_broken(): broken += 1
		# 位置取落脚的格子而不是实时坐标，免得跳跃途中每一帧都记一行
		var pos := Vector2(-99.0, -99.0)
		if main.character.target_tile != null:
			pos = main.grid.world_to_grid_position(main.character.target_tile.global_position)
		var s := "broken=%d moves=%d combo=%d jumping=%s tile=(%.1f,%.1f)" % [
			broken, main.moves_left, main.combo, main.character.is_jumping > 0.0, pos.x, pos.y]
		if s != last:
			_watch_log.append("%6.2fs %s" % [(Time.get_ticks_msec() - start) / 1000.0, s])
			last = s
	_watch_log.append("  (记录结束)")
	_watching = false
	return "watch finished"

func debug_report() -> String:
	if _watching: return "still watching, call again later"
	return "\n".join(_watch_log) if _watch_log.size() > 0 else "nothing recorded"

# ================================================================ 自动试玩
## 让游戏自己玩（真机、真渲染、真计时）：调平衡和回归测试用。
##   call pad_adapter.gd debug_autoplay 1        照着摆棋的那条路线走：必须一步不错、每关都过。哪一跳引擎说跳不到，就是摆棋的模型和引擎对不上
##   call pad_adapter.gd debug_autoplay 2        贪心打法（BoardSim 的那套：够得着的灯里挑最近的）：当作"随手玩的玩家"的下限
##   call pad_adapter.gd debug_autoplay 0        停
##   第二个参数是最多打到第几关（长夜里用，免得停不下来）
## 玩法卡片开着、正在跳、正在换关的时侯它等着。一局结束了（结算面板出来，或者打到指定的关数）自己停，
## 并把这一局的记录打印成一行 AUTOPLAY_RESULT（JSON），debug_autoplay_report 随时能再要一份
var _auto_mode := 0
var _auto_max_level := 999
var _auto_wait := 0.0
var _auto_route_i := 0
var _auto_serial := -1
var _auto_report: Dictionary = {}
var _auto_broken := 0              # 照路线走却走不到的次数（模型和引擎对不上）
var _auto_waited := false           # 这一关等到灯摆完了才动手（换关后 1.5 秒还没载入完）
var _auto_t0 := 0.0                 # 这一关开始载入的时刻
var _auto_n := 0                    # 这一关里机器人走了几步
var _auto_trace := OS.get_environment("SW_AUTO_TRACE") != ""   # 设了就把机器人每一步都打进日志
var _auto_eager := OS.get_environment("SW_AUTO_EAGER") != ""   # 设了就换关后只等 0.2 秒：试它在灯还没摆完的时侯会不会乱动
var _auto_bad_seen := ""            # 这一关里棋盘登记上最近一次查出的毛病（同一种只报一次）
var _auto_rec_pending := false     # 换了关、这一关的记录还没记：等它载入完了再记（那时风、灯数、步数才是这一关的）
var _auto_idle := 0.0               # 机器人连续多久没处可去了。贪心打法走进死路（剩下的灯它够不着）的时侯它会一直干等，
									# 游戏却没结束（人还能在空格子上跳到步数用完）。等够了就不等了，记作没过
var _auto_placed := 0               # 这一局机器人放了几盏手里的灯
var _auto_pace := 0.4               # 每走一步等多久（秒）。环境变量 SW_AUTO_PACE 设了就按它来：
									# 夜巡是真的计时，机器人想都不想（0.4 秒一步）蜡烛永远烧不完；按真人每步想多久来走，量的才是真人的过关率

## 棋盘上的登记对不对：每盏灯只登记在一个格子上；格子指着的节点都还在，也都停在它登记的那个格子附近
##（捞网挪灯要 0.2 秒，挪到一半的时侯灯在两个格子之间，算正常）。没问题返回空字符串
func _board_check(main: Node) -> String:
	var seen: Dictionary = {}
	for t in main.grid.tiles.values():
		if t.object == null: continue
		if not is_instance_valid(t.object): return "格子 (%d, %d) 指着一个已经不存在的灯" % [main.to_cell(t.global_position).x, main.to_cell(t.global_position).y]
		var here := Vector2(t.global_position.x, t.global_position.z)
		var there := Vector2(t.object.global_position.x, t.object.global_position.z)
		if here.distance_to(there) > main.grid.tile_size.x * 1.6:
			return "格子 (%d, %d) 登记的灯不在它登记的格子上" % [main.to_cell(t.global_position).x, main.to_cell(t.global_position).y]
		if not seen.has(t.object): seen[t.object] = 0
		seen[t.object] = int(seen[t.object]) + 1
	for fish in seen:
		if int(seen[fish]) > 1: return "同一盏灯登记在 %d 个格子上" % int(seen[fish])
	return ""

func debug_autoplay(mode: int, max_level: int = 999) -> String:
	var main := get_node_or_null("/root/Main")
	_auto_mode = clampi(mode, 0, 2)
	_auto_max_level = max_level
	_auto_wait = 1.0
	_auto_route_i = 0
	_auto_serial = -1
	_auto_broken = 0
	_auto_placed = 0
	if OS.get_environment("SW_AUTO_PACE") != "": _auto_pace = maxf(float(OS.get_environment("SW_AUTO_PACE")), 0.05)
	_auto_report = {"mode": _auto_mode, "levels": [], "broken": 0, "ruleset": Game.ruleset.id if Game.ruleset else "", "max": _auto_max_level,
		"pace": _auto_pace}
	if _auto_mode == 0: return "autoplay off"
	return "autoplay mode %d%s" % [_auto_mode, "" if main == null else " (already in game: the report counts from the current level)"]

func debug_autoplay_report() -> String:
	return JSON.stringify(_auto_report)

## 贪心机器人（debug_autoplay 2）用哪一种打法，同 BoardSim.BOT_*：0 最近灯就跳、1 最近的东西就拿、2 灯够不着了才找道具。
## 给"不动脑必输"的检查用（tools/playtest/puzzle_bots_v100.sh）：三台各打一遍，按章要求前几台必须输
var _auto_bot := 0

func debug_auto_bot(b: int) -> String:
	_auto_bot = clampi(b, 0, 2)
	return "OK 贪心机器人换成 %d 号打法（%s）" % [_auto_bot, ["最近灯就跳", "最近的东西就拿", "灯够不着了才找道具"][_auto_bot]]

## 现在选哪一档难度（0 起，按文件名排）。只对之后开的局生效
func debug_ruleset(index: int) -> String:
	if index < 0 or index >= Game.rulesets.size(): return "no ruleset %d (there are %d)" % [index, Game.rulesets.size()]
	var r: Ruleset = Game.rulesets[index]
	Game.select_ruleset(r)
	return "ruleset %d: %s (%s)" % [index, r.id, r.title]

## 排查用：导出包里该读到的都读到了没有。包里没被别的资源引用的文本资源是转成二进制的，
## 按目录列名字再读的那几处最容易漏（2026-11-25 方案就因此在包里一套都没读到，只剩代码里的默认值）
func debug_export_check() -> String:
	var problems: Array[String] = []
	# 四档是简单、中等、困难、非常困难；自己再加一档也行，所以只查"读到了"和"没读全"
	if Game.rulesets.size() < 4:
		problems.append("难度只读到 %d 档（应有 4 档：简单、中等、困难、非常困难）" % Game.rulesets.size())
	# 四档得是由易到难排的，规矩也是一档比一档多
	for i in range(1, Game.rulesets.size()):
		if Game.rulesets[i].tier <= Game.rulesets[i - 1].tier:
			problems.append("第 %d 档（%s）没有排在第 %d 档（%s）后面" % [i + 1, Game.rulesets[i].title, i, Game.rulesets[i - 1].title])
		if Game.rulesets[i].rule_count() < Game.rulesets[i - 1].rule_count():
			problems.append("%s 的规矩比 %s 还少" % [Game.rulesets[i].title, Game.rulesets[i - 1].title])
	# 画面右上角的旗子、蜡烛、灯盏：有风向或夜巡的档要用的图
	for path in ["res://assets/sprites/ui/rules/wind_flag.png", "res://assets/sprites/ui/rules/candle.png", "res://assets/sprites/ui/rules/candle_holder.png",
			"res://assets/sprites/ui/rules/chevron.png", "res://scripts/uis/difficulty_stepper.gd"]:
		if load(path) == null: problems.append("读不到 %s" % path)
	for r in Game.rulesets:
		if r.title == "" or r.summary == "": problems.append("难度 %s 没读全" % r.id)
	var paths := [
		"res://resources/upgrades/combooo.tres", "res://resources/upgrades/umbrella.tres", "res://resources/upgrades/shoe.tres",
		"res://resources/upgrades/hat.tres", "res://resources/upgrades/cane.tres", "res://resources/upgrades/magnet.tres",
		"res://resources/upgrades/portal.tres", "res://resources/upgrades/chest.tres", "res://resources/upgrades/clover.tres",
		"res://resources/fishes/fish.tres", "res://resources/fishes/big_fish.tres", "res://resources/heart.tres"]
	for path in paths:
		var res = load(path)
		if res == null or not res is ObjectResource:
			problems.append("读不到 %s" % path)
	for key in Opening.NAMES:
		var stream = load("res://assets/audio/opening/open%s.wav" % key)
		if stream == null or not stream is AudioStream or stream.get_length() < 4.0:
			problems.append("读不到开场 %s 的声音" % key)
	# 设置里选的开场得是认得的；随机要三个都抽得到，不连着两次一样
	if Game.opening != "random" and Game.opening != "off" and not Opening.NAMES.has(Game.opening):
		problems.append("设置里选的开场不认识：%s" % Game.opening)
	var counts := {}
	var last := ""
	var repeats := 0
	for i in 400:
		var w := Game.pick_opening(last)
		if w == last: repeats += 1
		counts[w] = int(counts.get(w, 0)) + 1
		last = w
	if counts.size() != Opening.NAMES.size() or repeats != 0:
		problems.append("随机开场不对：抽到 %d 种，连着重复 %d 次" % [counts.size(), repeats])
	if problems.is_empty():
		return "RESULT 导出包自检：通过（%d 档难度，%d 件东西的资源，%d 段开场的声音都读到了）" % [Game.rulesets.size(), paths.size(), Opening.NAMES.size()]
	return "RESULT 导出包自检：没过，%d 处：%s" % [problems.size(), "；".join(problems)]

# ================================================================ 逐帧计时（查"不够顺滑"用）
## 每一帧花了多少毫秒都记下来（最多 30000 帧，够一分多钟）。统计见 debug_frame_stats
var _frames: Array = []
var _frames_on := true
var _opening_seen := ""        # 这一局开局真的播过哪个开场（空是没有播）。开场自己播的时侯记下来，给检查用

func _frame_log(delta: float) -> void:
	if not _frames_on or _frames.size() >= 30000: return
	_frames.append([Time.get_ticks_msec() / 1000.0, delta * 1000.0])

## 排查用：这些帧的时间都花在哪。报平均、中位数、最差的几帧，以及超过 20 毫秒（掉到 50 帧以下）、
## 超过 33 毫秒（掉到 30 帧以下）的各有多少帧，最差的十帧在什么时刻（秒，从游戏启动算）
##   call pad_adapter.gd debug_frame_stats
func debug_frame_stats() -> String:
	if _frames.is_empty(): return "还没有记录到帧"
	var ms: Array = []
	for f in _frames: ms.append(float(f[1]))
	var sorted := ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for v in ms: total += v
	var over20 := 0
	var over33 := 0
	for v in ms:
		if v > 20.0: over20 += 1
		if v > 33.0: over33 += 1
	# 最差的十帧（按毫秒挑，记下时刻）
	var worst: Array = _frames.duplicate()
	worst.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	var picks := PackedStringArray()
	for i in mini(10, worst.size()):
		picks.append("%.2fs:%.0fms" % [float(worst[i][0]), float(worst[i][1])])
	return "帧计时：%d 帧，平均 %.1f 毫秒（%.0f 帧/秒），中位 %.1f，95%% 不超过 %.1f，最差 %.1f；超过 20 毫秒 %d 帧，超过 33 毫秒 %d 帧；最差的十帧 %s；帧率上限 %d" % [
		n, total / n, 1000.0 * n / maxf(total, 0.001), sorted[n / 2], sorted[int(n * 0.95)], sorted[n - 1], over20, over33, " ".join(picks), Engine.max_fps]

## 清空记录，从现在重新开始数
func debug_frame_clear() -> String:
	_frames.clear()
	return "帧计时已清空"

## 帧率上限：0 是交给垂直同步（跟着屏幕的刷新率走），60 是死限 60。开着垂直同步又限 60 帧，两者会打架
func debug_fps_cap(n: int) -> String:
	Engine.max_fps = n
	return "帧率上限 %d（0 表示不限制，交给垂直同步）" % n

## 排查用：开场动画此刻的状态——在不在播、播的哪一个、声音放出来没有、标题页的音乐压低了没有。
## 播着的时侯查一回、播完了再查一回，没过的会报出来
##   call pad_adapter.gd debug_opening_state
## 开场动画播起来的时侯调一下：记下播的是哪一个。debug_opening_state 靠它判断"这一局到底播过没有"
func note_opening_played(id: String) -> void:
	_opening_seen = id

func debug_opening_state() -> String:
	var scene := get_tree().current_scene
	var opening: Node = null
	# 按类型找开场那一层（它挂在标题页的根上）。不按名字找：设置页里也有叫"开场"的东西
	if scene != null:
		for child in scene.get_children():
			if child is Opening:
				opening = child
				break
	var voice: AudioStreamPlayer = scene.find_child("OpeningVoice", true, false) as AudioStreamPlayer if scene != null else null
	var music: AudioStreamPlayer = scene.get_node_or_null("MainTitle2") as AudioStreamPlayer if scene != null else null
	var narration: AudioStreamPlayer = scene.find_child("OpeningNarration", true, false) as AudioStreamPlayer if scene != null else null
	var problems: Array[String] = []
	var music_db := music.volume_db if music != null else 0.0
	if music == null:
		problems.append("找不到标题页的音乐（MainTitle2）")
	var playing := opening != null
	if playing:
		if voice == null or not is_instance_valid(voice) or not voice.playing:
			problems.append("开场在播，声音没放出来")
		if music != null and music_db > -6.0:
			problems.append("开场在播，标题音乐没有压低（%.1f 分贝）" % music_db)
	else:
		# 开机盖上的那块黑幕要撤：以前只有开场动画才撤它，设置里选了"不播"的话标题页一直压在黑幕底下，整个画面是黑的
		if scene != null and get_node_or_null("/root/SceneManager/BootCover") != null:
			problems.append("开机盖上的黑幕没有撤掉，标题页看不见")
		if voice != null and is_instance_valid(voice) and voice.playing and voice.volume_db > -40.0:
			problems.append("开场已经结束，声音还在响")
		if music != null and absf(music_db) > 0.5:
			problems.append("开场结束了，标题音乐没有回到原来的音量（%.1f 分贝）" % music_db)
		if narration != null and is_instance_valid(narration) and narration.playing:
			problems.append("开场已经结束，旁白还在说")
	# 硬要求：这一局得真的播过开场。设置里是"不播"才允许没播；否则一次都没播就是没过
	#（有一次类型转换写错了，开场根本没播，这个检查却因为"没在播的时候什么都不要求"连着三次报通过）
	if _opening_seen == "" and Game.opening != "off":
		problems.append("这一局没有播过开场（设置里是 %s，应该播）" % Game.opening)
	if problems.is_empty():
		var what := "没在播（这一局播过%s）" % _opening_seen if not playing else "播着%s，第 %.1f 秒" % [str(opening.variant), float(opening._elapsed)]
		var said := "" if narration == null else "；旁白%s" % ("在说" if narration.playing else "说过了")
		return "RESULT 开场状态：通过（%s；音乐 %.1f 分贝%s；设置里选的是 %s，上一次播的是 %s）" % [what, music_db, said, Game.opening, Game.opening_last]
	return "RESULT 开场状态：没过，%d 处：%s" % [problems.size(), "；".join(problems)]

## 大厅那条河（标题页才有）
##   call pad_adapter.gd debug_lobby 1 600 400     在画面上 (600, 400) 那一点荡开一圈大的
##   call pad_adapter.gd debug_lobby 2 12          河上马上凑到 12 盏灯（给 0 回到平时那样，看等了多久）
##   call pad_adapter.gd debug_lobby 0             一行状态：画面多大、几盏灯、几圈涟漪
##   call pad_adapter.gd debug_lobby 3             排查用：每一盏河灯在哪、有多淡、在避让什么
##   call pad_adapter.gd debug_lobby 4             河灯是不是画在标题页的界面底下（每盏灯的 z_index 都得比界面的小）；
##                                                 难度页开着的时候再说一句有几盏灯正漂在卡片底下
func debug_lobby(action: int, a: int = 0, b: int = 0) -> String:
	var scene := get_tree().current_scene as TitleControl
	if scene == null: return "不在标题页上"
	var river: Node = scene.lobby_river()
	if river == null: return "标题页上没有河（LobbyRiver）"
	match action:
		1:
			river.debug_ripple(Vector2(a, b), 1.0)
			return "OK 在 (%d, %d) 荡开一圈" % [a, b]
		2:
			river.debug_lamps(a)
			return "OK 河上的灯：%d 盏%s" % [a, "（硬性规定）" if a > 0 else "（回到平时那样）"]
		3:
			return "河灯：" + str(river.debug_lamps_detail())
		4:
			return _lobby_layers(scene, river)
		_:
			return "RESULT 大厅的河：" + str(river.debug_state())

## 河灯是不是画在标题页的界面底下。河灯每盏带着 z_index（远近的顺序），而 z_index 是整个画面层里一起排的：
## 有一盏灯的比界面的大，它就漂到菜单、难度页的上头（难度页上的字被灯盖住过）。数字都按最终生效的算（自己的加上祖先的）。
## 难度页开着的时候，再数有几盏灯正漂在卡片底下：一盏都没有的话，这一下截的图说明不了"灯没盖住卡片"
func _lobby_layers(scene: TitleControl, river: Node) -> String:
	var ui := scene.get_node_or_null("CanvasLayer/TitleControl") as CanvasItem
	if ui == null: return "RESULT 河灯的层级：没过，标题页上找不到界面（CanvasLayer/TitleControl）"
	var ui_z := _effective_z(ui)
	var lamp_z := -1000000             # 灯里最大的那个 z_index（初值取一个肯定比谁都小的；一盏灯都没有的情况下面单独报）
	var count := 0
	var over_card := 0
	var card: Control = null
	if scene.ruleset_picker != null and scene.ruleset_picker.is_open():
		card = scene.ruleset_picker.get_node_or_null("RulesetCard") as Control
	for root in river.get_node("Lamps").get_children():
		if not root is CanvasItem: continue
		count += 1
		lamp_z = maxi(lamp_z, _effective_z(root as CanvasItem))
		if card != null and card.get_global_rect().has_point((root as Control).global_position):
			over_card += 1
	if count == 0:
		return "RESULT 河灯的层级：没过，河上现在一盏灯都没有，量不出来（先 call pad_adapter.gd debug_lobby 2 14）"
	if lamp_z >= ui_z:
		return "RESULT 河灯的层级：没过，有灯的 z_index 到了 %d，界面是 %d（灯漂到界面上头了）" % [lamp_z, ui_z]
	var note := "难度页没开" if card == null else "难度页开着，%d 盏灯正漂在卡片底下" % over_card
	return "RESULT 河灯的层级：通过（%d 盏灯，z_index 最大 %d，界面 %d；%s）" % [count, lamp_z, ui_z, note]

## 这个东西最终生效的 z_index：自己的，加上祖先们的（只要它们写的是"相对于上一级"），往上到画面层为止。
## 引擎里那个现成的算法（get_effective_z_index）在这个版本里运行时调不到，所以自己算
static func _effective_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node is CanvasItem:
		var c := node as CanvasItem
		z += c.z_index
		if not c.z_as_relative: break
		node = c.get_parent()
	return z

## 关卡自己的规矩（更鼓、追影）现在什么样（在游戏里）
func debug_twist_state() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var drum := "没有更鼓" if main.drum_total <= 0.0 else "更鼓还剩 %.1f/%.1f 秒" % [main.drum_left, main.drum_total]
	var shadow := "没有影子" if main.shadow_pace <= 0.0 else "影子追到第 %d 个脚印（共 %d 个），%.2f 秒一格，等 %.1f 秒出发，已过 %.1f 秒%s" % [
		main.shadow_at, main.shadow_path.size(), main.shadow_pace, main.shadow_delay, main.shadow_clock, "，画面上有影子" if main.shadow_figure != null else "，画面上没有影子"]
	var title := "结算面板没出来" if not main.final_score_control.visible else "结算面板出来了，标题「%s」" % main.final_score_control.game_over.text
	return "%s｜%s｜时钟%s｜%s｜%s" % [drum, shadow, "停着" if not main._time_flows() else "走着", title, debug_rules_state()]

var _twist_mark := -1.0                 # 排查用：记一下更鼓还剩几秒（看它停没停）

## 关卡的规矩在游戏里对不对。stage 是查哪一步（查 over 的时侯第二个参数给预期的标题，例如 debug_twist_check over 更鼓响了）：
##   loaded   这一关载入完了：带的规矩都在（鼓在旗子、蜡烛右边，影子站在起点），数按这一档换算过；没带的一样都没有
##            （更鼓载入完就开始走，所以只查它剩下的和总时间对得上、没有走得太快）
##   ticking  更鼓在走（载入完以后过了几秒，剩下的时间少了）
##   mark     记下更鼓现在剩几秒
##   held     更鼓没走（暂停菜单开着、提示条弹着的时侯）：和 mark 那一回一样
##   over     结算面板出来了，标题是预期的（更鼓响了 / 被影子追上了）
##   retry    重来这一关以后：面板收了，更鼓从头走，影子回到起点、脚印清空
##   lanes    岔路的图：每条道上都摆了东西（棋盘上的东西比头一条路线上的多）
##   shadow_moved  影子出发了，追到了脚印上
func debug_twist_check(stage: String, expect: String = "") -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 关卡的规矩（%s）：没过，不在游戏里" % stage
	var bad: Array[String] = []
	match stage:
		"loaded":
			var level: LevelResource = main.current_level
			if level == null:
				bad.append("没有当前关卡")
			else:
				var drum := level.twist("drum")
				if drum == null:
					if main.drum_total > 0.0: bad.append("这一关没带更鼓，更鼓却有 %.1f 秒" % main.drum_total)
					if main.rule_hud != null and main.rule_hud.has_drum(): bad.append("这一关没带更鼓，右上角却有鼓")
				else:
					var want: float = drum.seconds_for(main.ruleset)
					if absf(main.drum_total - want) > 0.01: bad.append("更鼓该是 %.1f 秒，是 %.1f 秒" % [want, main.drum_total])
					# 载入完就开始走了，查的时侯已经过去几秒：剩下的不能比总时间多，也不能少掉太多（超过四成就是它走得太快）
					if main.drum_left > want + 0.01 or main.drum_left < want * 0.6: bad.append("更鼓总共 %.1f 秒，载入完才几秒就只剩 %.1f 秒" % [want, main.drum_left])
					if main.rule_hud == null or not main.rule_hud.has_drum(): bad.append("右上角没有鼓")
					elif absf(main.rule_hud.drum_left() - main.drum_left) > 0.5: bad.append("右上角写着还剩 %.1f 秒，实际剩 %.1f 秒" % [main.rule_hud.drum_left(), main.drum_left])
				var shadow := level.twist("shadow")
				if shadow == null:
					if main.shadow_pace > 0.0: bad.append("这一关没带追影，影子却有（%.2f 秒一格）" % main.shadow_pace)
					if main.shadow_figure != null: bad.append("这一关没带追影，画面上却有影子")
				else:
					var pace: float = shadow.pace_for(main.ruleset)
					if absf(main.shadow_pace - pace) > 0.001: bad.append("影子该是 %.2f 秒一格，是 %.2f" % [pace, main.shadow_pace])
					if absf(main.shadow_delay - shadow.delay) > 0.001: bad.append("影子该等 %.1f 秒出发，是 %.1f" % [shadow.delay, main.shadow_delay])
					if main.shadow_figure == null: bad.append("画面上没有影子")
					else:
						# 还没出发的影子站在主角身后偏左的半格上（main._shadow_start_offset），不是踩在主角身上
						var home: Vector3 = main.character.global_position + main._shadow_start_offset()
						if main.shadow_figure.global_position.distance_to(home) > 0.05:
							bad.append("影子没站在起点上（离该站的半格水面 %.2f，离主角 %.2f）" % [
								main.shadow_figure.global_position.distance_to(home), main.shadow_figure.global_position.distance_to(main.character.global_position)])
					if main.shadow_at != -1 or not main.shadow_path.is_empty(): bad.append("刚载入影子就该在起点、一个脚印都没有（第 %d 个，%d 个脚印）" % [main.shadow_at, main.shadow_path.size()])
				var extras: Array = main.current_deal.get("extras", [])
				# 谜题关的摆法里也带着 extras（空的，没有别的道）：只看键在不在会误报
				if level.lanes.is_empty() and not extras.is_empty(): bad.append("不是岔路的图，却有别的道上的东西")
		"ticking":
			if main.drum_total <= 0.0: bad.append("这一关没带更鼓")
			elif main.drum_left > main.drum_total - 1.0: bad.append("更鼓没在走：还剩 %.1f/%.1f 秒" % [main.drum_left, main.drum_total])
		"mark":
			_twist_mark = main.drum_left
		"held":
			if main.drum_total <= 0.0: bad.append("这一关没带更鼓")
			elif absf(main.drum_left - _twist_mark) > 0.05: bad.append("更鼓走了：记下的时侯剩 %.2f 秒，现在剩 %.2f 秒" % [_twist_mark, main.drum_left])
		"over":
			if not main.final_score_control.visible: bad.append("结算面板没出来")
			else:
				if main.final_score_control.game_over.text != expect: bad.append("结算面板的标题是「%s」，该是「%s」" % [main.final_score_control.game_over.text, expect])
		"retry":
			if main.final_score_control.visible: bad.append("结算面板没收起来")
			if main.drum_total > 0.0 and (main.drum_left > main.drum_total + 0.01 or main.drum_left < main.drum_total * 0.6):
				bad.append("重来以后更鼓该从头走，总共 %.1f 秒，剩 %.1f 秒" % [main.drum_total, main.drum_left])
			if main.shadow_pace > 0.0:
				if main.shadow_at != -1 or not main.shadow_path.is_empty(): bad.append("重来以后影子该回到起点（第 %d 个，%d 个脚印）" % [main.shadow_at, main.shadow_path.size()])
				if main.shadow_figure == null: bad.append("重来以后画面上没有影子")
			if main.twist_failed: bad.append("重来以后还记着上一回没守住")
		"lanes":
			var level: LevelResource = main.current_level
			if level == null or level.lanes.is_empty(): bad.append("这一关不是岔路的图")
			else:
				var on_board: int = _placed_count(main)
				var on_route: int = main.current_deal.route.size() if not main.current_deal.is_empty() else 0
				if on_board <= on_route: bad.append("棋盘上 %d 件东西，头一条路线上就有 %d 件：别的道上没摆东西" % [on_board, on_route])
				if main.fish_before_end_portal >= on_board: bad.append("水车要 %d 盏，可棋盘上一共才 %d 件东西，没有挑的余地" % [main.fish_before_end_portal, on_board])
		"shadow_moved":
			if main.shadow_pace <= 0.0: bad.append("这一关没带追影")
			else:
				if main.shadow_path.is_empty(): bad.append("一个脚印都没有（主角没跳过）")
				if main.shadow_at < 0: bad.append("影子还没出发（已过 %.1f 秒，要等 %.1f 秒）" % [main.shadow_clock, main.shadow_delay])
	if bad.is_empty():
		return "RESULT 关卡的规矩（%s）：通过（%s）" % [stage, debug_twist_state()]
	return "RESULT 关卡的规矩（%s）：没过，%d 处：%s" % [stage, bad.size(), "；".join(bad)]

## 排查、测试用（在游戏里）。参数都从遥控上来，是字符串也行：
##   call pad_adapter.gd debug_twist 0             一行现状（同 debug_twist_state）
##   call pad_adapter.gd debug_twist 1 1           让更鼓和影子停住（1）或接着走（0）
##   call pad_adapter.gd debug_twist 2 1.5         把更鼓拨到还剩 1.5 秒
##   call pad_adapter.gd debug_twist 3 20          把影子的时钟往前拨 20 秒（影子马上追到该到的脚印上）
##   call pad_adapter.gd debug_twist 5 17          把影子的时钟直接拨到第 17 秒（影子追到第 i 个脚印是在第 shadow_delay + (i + 1) * shadow_pace 秒）
##   call pad_adapter.gd debug_twist 4 [几步=1]    主角照着摆好的路线真的跳一步（追影：脚印多一个）。给几步就一步一步跳几步
func debug_twist(action: int, a = 0.0) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	match action:
		0:
			return debug_twist_state()
		1:
			main.twist_hold = int(float(str(a))) != 0
			return "OK 更鼓和影子%s" % ("停住了" if main.twist_hold else "接着走")
		2:
			if main.drum_total <= 0.0: return "这一关没带更鼓"
			main.drum_left = clampf(float(str(a)), 0.0, main.drum_total)
			if main.rule_hud != null: main.rule_hud.set_drum(main.drum_left / main.drum_total, main.drum_left)
			return "OK 更鼓拨到还剩 %.1f 秒" % main.drum_left
		3:
			if main.shadow_pace <= 0.0: return "这一关没带追影"
			main.shadow_clock += maxf(float(str(a)), 0.0)
			return "OK 影子的时钟往前拨了 %.1f 秒（已过 %.1f 秒）" % [float(str(a)), main.shadow_clock]
		5:
			if main.shadow_pace <= 0.0: return "这一关没带追影"
			main.shadow_clock = maxf(float(str(a)), 0.0)
			return "OK 影子的时钟拨到第 %.1f 秒" % main.shadow_clock
		4:
			# 接着上回往下跳（这一关重新载入才从头：换了关，或者 debug_goto_level 把同一关重来了一遍）：谜题关的解法里有空格、走过的格子，从头跳会踩成一串空格
			_route_sync(main)
			_hop_start(main, maxi(int(float(str(a))), 1))
			return "OK 让主角照着路线跳 %d 步（落了地一步步跳，从第 %d 格起）" % [maxi(int(float(str(a))), 1), _hop_route_i]
	return "不认识的动作 %d" % action

## 主角照着摆好的路线真的跳几步（落了地再跳下一步，跳到跳不到为止）：追影的脚印一格一格多出来。
## 遥控那一套不等函数跑完，所以不能在这儿等（await）：每落一回地由主角的 moved 信号接着跳下一步
var _hop_route_i := 0                 # 跳到路线上第几格了
var _hop_serial := -1                 # 上回跳的是哪一回载入的关（level_serial）：重新载入就从路线头一格重跳
var _hop_busy := false                # 这一串还在走（接下来还有回调接着跳）：debug_next_route 这中间只答 busy
var _hop_chain := 0                   # 起到第几串了：换了关、或者又起了一串，老那一串挂着的回调就不接着跳了

## 这一关让机器人照着走的格子：生成的关是摆出来的路线（只踩有东西的格子），谜题关是关卡里贴的解法
## （LevelResource.solution，一格都不跳过：里面有故意踩的空格、回头的路）
func _follow_line(main: Node) -> Array:
	var d: Dictionary = main.current_deal
	if d.is_empty(): return []
	return d.get("solution", []) if d.has("authored") else d.route

## 一回挑两下的技能（钓叟收灯、守夜人点灯）只挑了一下就走：机器人要跳以前先把"选目标"收了。
## 真游戏里收了就算用过了（main.aim_cancel → _finish_aim），充能这时候才清；没收的话人跳走了选目标还开着
func _end_aim(main: Node) -> void:
	if main.aiming != Main.Aim.NONE: main.aim_cancel()

## 起一串：照着路线跳 left 下（跳到跳不到为止）。起以前把上一串作废：它落了地不再接着跳。
## 两串同时走会抢：主角在跳的时侯 move_to 不理，路线数却照加，解法里的一格就这么跳过去了
## （过关流程在灯楼上丢过最后一回点的那盏灯，14/15 进不了水车）
func _hop_start(main: Node, left: int) -> void:
	_hop_chain += 1
	_hop_more(main, left, _hop_chain)

## 这一串的一步。chain 是第几串：已经不是当前这一串（换了关、又起了一串），挂着的回调到这儿就停
func _hop_more(main: Node, left: int, chain: int) -> void:
	if chain != _hop_chain: return
	_hop_busy = _hop_step(main, left, chain)

## 跳一步（或者放一下技能）。返回这一串是不是还在走（接下来还有回调接着跳）
func _hop_step(main: Node, left: int, chain: int) -> bool:
	if left <= 0 or main.current_deal.is_empty(): return false
	var route: Array = _follow_line(main)
	var authored: bool = main.current_deal.has("authored")
	var t: Tile = null
	while _hop_route_i < route.size():
		var c: Tile = main.tile_at_cell(route[_hop_route_i])
		if authored and _is_skill_step(main, _hop_route_i):
			# 解法里这一项是放技能：真按玩家那一套放（按技能 → 选目标 → 确认）。放完接着走下一项；
			# 一篙到底那种人跟着飞的，等落了地再走
			_hop_route_i += 1
			var from: Tile = main.character.target_tile
			var why := _use_skill_at(main, c)
			if why != "":
				print("ROUTE_STOP 照解法走到第 %d 项放技能没放成：%s" % [_hop_route_i - 1, why])
				return false
			var next := func() -> void:
				_hop_more(main, left - 1, chain)
			if main.character.target_tile != from:        # 一篙到底那种人跟着飞的：等落了地再走（起跳后第一帧 is_jumping 还是假的，看落点变没变）
				main.character.moved.connect(func() -> void:
					main.get_tree().process_frame.connect(next, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)
			else:
				main.get_tree().process_frame.connect(next, CONNECT_ONE_SHOT)
			return true
		_hop_route_i += 1
		if c == null: continue
		if not authored and c.object == null: continue       # 生成的关：上面东西已经被收走的格子跳过去不踩
		t = c
		break
	if t == null: return false                               # 路线上剩下的格子都没东西了
	main.character.move_to(t)
	# 起跳后的第一帧主角的 is_jumping 还是假的（它要到下一帧才更新），所以看它是不是把这一格当成了落点
	if main.character.target_tile != t: return false         # 没起跳（跳不到）：到此为止
	if left > 1:
		# 等这一跳落了地（moved 信号）再跳下一步；落地那一帧主角还算"在跳"（is_jumping 要等这一帧过完才变假），所以再等一帧
		main.character.moved.connect(func() -> void:
			main.get_tree().process_frame.connect(func() -> void: _hop_more(main, left - 1, chain), CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)
		return true
	return false                                             # 这是最后一下：人还在跳，跳完了这一串也就完了

var _route_level := -1                  # _hop_route_i 是哪一关的路线数到第几格了（换了关从头数）

## 照着路线走以前先过这一道：换了关、或者这一关重新载入了（level_serial 加了一），路线就从头一格数起。
## 接着往下跳的（debug_twist 4、debug_next_route）和把路线数往前推的（debug_puzzle_hop、debug_skill 放的正好是解法里那一项）
## 都得走它：原先只有 debug_twist 4 认 level_serial，单步跳走过的格子它不认，接着往下跳又从头把那一格踩一遍
## （道具关的脚本：单步跳到第 4 关的食盒上，接着往下跳又从头踩一遍，步数白花，路线终点落在最后一盏灯上，进不了水车）
func _route_sync(main: Node) -> void:
	if _route_level == main.current_level_index and _hop_serial == main.level_serial: return
	_route_level = main.current_level_index
	_hop_serial = main.level_serial
	_hop_route_i = 0
	_hop_chain += 1                     # 上一回载入的那一串要是还挂着回调，不接着跳了
	_hop_busy = false

## 让主角照着这一关摆好的路线把剩下的路一口气跳完（落了地就跳下一步，跳到跳不到为止），返回的时侯还在跳；
## 隔几秒再调一次：这一串还在走就答 busy（人落在两跳之间那一两帧也算），跳完了就交给 debug_next_fish（收完了跳进水车）。
## 带着更鼓、追影的关要这么走：遥控一步一等太慢，"哪条鱼近跳哪条"又会绕远，真人这么走本来也该输
func debug_next_route() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.character.is_jumping: return "busy: still jumping"
	_route_sync(main)
	if _hop_busy: return "busy: still hopping the route"
	var route: Array = _follow_line(main)
	var left := 0
	if main.current_deal.has("authored"):
		left = route.size() - _hop_route_i                 # 谜题关：解法里剩下的每一格都要踩
	else:
		for i in range(_hop_route_i, route.size()):
			var t: Tile = main.tile_at_cell(route[i])
			if t != null and t.object != null: left += 1
	if left <= 0: return debug_next_fish()
	_hop_start(main, left)
	return "hopping the remaining %d steps of the route" % left

## 这一位角色、这一档、这个模式的成绩表上记着打到第几关（没记过是 0）
func _record_level() -> int:
	var key := "%d/%s/%s" % [Game.game_mode, Game.ruleset.id, Game.selected_character.id]
	var rec = Game.best_records.get(key, {})
	return int(rec.get("level", 0)) if rec is Dictionary else 0

var _practice_record := -1            # 试玩局开头（start 那一步）成绩表上记的第几关，norecord 那一步拿它比

## 试玩局（SW_START_LEVEL 直接从某一关打起）对不对。stage 是查哪一步：
##   start     一进游戏就在第 from 关上（from 默认 13），这一局记成了试玩局
##   norecord  试玩局里没过、结算了：成绩表没有变（和 start 那一步记下的一样）
func debug_practice_check(stage: String, from: String = "13") -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 试玩入口（%s）：没过，不在游戏里" % stage
	var bad: Array[String] = []
	match stage:
		"start":
			if not main.practice: bad.append("这一局没记成试玩局")
			if main.current_level_index != int(from) - 1: bad.append("该从第 %s 关打起，现在在第 %d 关" % [from, main.current_level_index + 1])
			_practice_record = _record_level()       # 先记下成绩表：共用的测试存档里可能已经打通了（通关流程测完就是），不能拿"不到第 13 关"当前提
		"norecord":
			var level := _record_level()
			# 成绩表和开头一样就是没记。试玩局没过的话，记进去只会变成"打到第 from 关"（它从这一关打起，没过）
			if level != _practice_record: bad.append("试玩局的成绩记进去了：成绩表开头是第 %d 关，现在是第 %d 关" % [_practice_record, level])
			if not main.final_score_control.visible: bad.append("结算面板没出来")
			if not main.practice: bad.append("这一局没记成试玩局")
	if bad.is_empty():
		return "RESULT 试玩入口（%s）：通过（第 %d 关，试玩局 %s）" % [stage, main.current_level_index + 1, "是" if main.practice else "不是"]
	return "RESULT 试玩入口（%s）：没过，%d 处：%s" % [stage, bad.size(), "；".join(bad)]

## 游戏里的背景（进了游戏才有）
##   call pad_adapter.gd debug_stage 0             一行状态：哪种布局、水到哪儿到头、几盏河灯
##   call pad_adapter.gd debug_stage 1             在主角站的那个格子底下荡开一圈
func debug_stage(action: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "不在游戏里"
	var stage: Node = main.get_node_or_null("StageBackdrop")
	if stage == null: return "游戏场景里没有背景（StageBackdrop）"
	if action == 1:
		stage.debug_ripple()
		return "OK 在主角脚下荡开一圈"
	return "RESULT 游戏里的背景：" + str(stage.debug_state())

## 排查用：关卡左上角"返回"按钮露不露面，卡在哪一个条件上（同 main._update_hud_return_visibility）
func debug_hud_return_state() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return "not in game"
	var b: Control = main.hud_return_button
	return "返回按钮%s｜关卡载入完 %s｜暂停菜单开着 %s｜结算面板开着 %s｜玩法卡片开着 %s｜换关的幕布 %s｜按钮在场 %s｜不在对战里 %s" % [
		"露面" if b.visible else "没露面", str(main.level_ready), str(main.pause_menu.visible), str(main.final_score_control.visible),
		str(main.tutorial != null and main.tutorial.card_open()), str(SceneManager.scene_transition_control.visible), str(b.is_inside_tree()),
		str(main.versus == null)]

## 对战的玩法（scripts/versus/）。在标题页上调：
##   call pad_adapter.gd debug_versus 2        直接开一局：抢灯 1、追影 2、夺岸 3、轮战 4、对弈 5（用第一位同伴，不经过选人页）
##   call pad_adapter.gd debug_versus 2 1      同上，但主角也交给机器人打（录预览、自动测试用）
##   call pad_adapter.gd debug_versus 0        已经在对战里：一行这一局的状况（没分出胜负时报"进行中"）
##   call pad_adapter.gd debug_versus_check    已经在对战里：这一局有没有被标题页上选的难度串味（见 debug_versus_check）
func debug_versus(n: int, autopilot: int = 0) -> String:
	var ids: Array = VersusBase.IDS
	if n <= 0:
		var main := get_node_or_null("/root/Main") as Main
		if main == null or main.versus == null: return "不在对战的局里"
		var state := "进行中" if not main.versus.over else ("赢了" if main.versus.won else "输了")
		return "RESULT 对战 %s：%s｜%s" % [VersusBase.NAMES.get(Game.versus, "?"), state, main.versus.debug_state()]
	if n > ids.size(): return "没有第 %d 个对战的玩法（一共 %d 个）" % [n, ids.size()]
	# 开不了局就报没过：以前只回一句提示，测试里下一种玩法没开起来也照样通过（2026-11-28 对弈就这么漏过一回）
	if get_tree().current_scene as TitleControl == null: return "RESULT 对战开局：没过，不在标题页上（上一种玩法还没退出去）"
	if Game.characters.is_empty(): return "RESULT 对战开局：没过，没有角色"
	Game.versus = ids[n - 1]
	Game.versus_auto = autopilot != 0
	Game.selected_character = Game.characters[0]
	SceneManager.load_game()
	return "开了一局%s（%s）" % [VersusBase.NAMES[Game.versus], "主角交给机器人" if Game.versus_auto else "主角自己操作"]

## 让对战里替主角打的机器人停手（0）或接着打（1）。量数的脚本离开这一局以前先让它停手：
## 不然轮战里它几秒就换一张棋盘，正好赶上灯摆到一半把场景切走，会报一条错
func debug_versus_auto(on: int) -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null or main.versus == null: return "不在对战的局里"
	main.versus.auto = on != 0
	return "OK 替主角打的机器人%s" % ("接着打" if on != 0 else "停手了")

## 对战的局有没有被标题页上选的难度串味。对战用自己的数（resources/versus/），不该带上难度的规矩：
## 步数的加减、风向、夜巡、手里的灯；暂停菜单和结算面板上也不放难度的加减器。在对战的局里调，哪一条不对就报"没过"
func debug_versus_check() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null or main.versus == null: return "RESULT 对战的局：没过，现在不在对战的局里"
	var bad: Array[String] = []
	var r: Ruleset = main.ruleset
	if r == null:
		bad.append("没有规矩")
	else:
		if Game.rulesets.has(r): bad.append("套的是标题页上选的难度「%s」" % r.title)
		if r.wind: bad.append("规矩里带着风向")
		if r.night_watch: bad.append("规矩里带着夜巡")
		if r.hold_lamps > 0: bad.append("规矩里给了 %d 盏手里的灯" % r.hold_lamps)
	if main.wind_dir != Vector2i.ZERO: bad.append("这一关刮着风 %s" % main.wind_dir)
	if main.night_on: bad.append("蜡烛在烧")
	if main.held_lamps > 0: bad.append("手里有 %d 盏灯" % main.held_lamps)
	if main.pause_stepper != null and main.pause_stepper.visible: bad.append("暂停菜单里露着难度的加减器")
	if main.versus.over and main.over_stepper != null and main.over_stepper.visible: bad.append("结算面板上露着难度的加减器")
	if not bad.is_empty(): return "RESULT 对战的局：没过，%s" % "；".join(bad)
	return "RESULT 对战的局：通过（%s，没套标题页上选的难度）" % VersusBase.NAMES.get(main.versus.id, "?")

## 量一下平时每帧多长：接下来几秒里每一帧的间隔，报平均的和最长的。到掌机上验过渡以前先量这个，
## 才知道过渡期间量出来的数算不算卡（掌机的显卡比服务器弱得多）。
## 遥控不等带等待的函数（见 _call），所以不在函数里等：call pad_adapter.gd debug_frame_time 3 开始量 3 秒，
## 过几秒再调 debug_frame_time（不带参数）取结果。量在 _ft_tick 里做
## 参数不写类型，理由同 debug_record
var _ft_left := 0.0
var _ft_frames := 0
var _ft_worst := 0
var _ft_span := 0
var _ft_last := 0
var _ft_done := "还没量过：先 call pad_adapter.gd debug_frame_time 3"

func debug_frame_time(seconds = 0) -> String:
	if float(str(seconds)) > 0.0:
		_ft_left = float(str(seconds))
		_ft_frames = 0
		_ft_worst = 0
		_ft_span = 0
		_ft_last = 0
		_ft_done = "正在量，再等几秒"
		return "开始量 %.1f 秒的帧时间；过这几秒再调 debug_frame_time（不带参数）取结果" % _ft_left
	return _ft_done

func _ft_tick(delta: float) -> void:
	if _ft_left <= 0.0: return
	var now := Time.get_ticks_usec()
	if _ft_last != 0:
		_ft_frames += 1
		_ft_worst = maxi(_ft_worst, now - _ft_last)
		_ft_span += now - _ft_last
	_ft_last = now
	_ft_left -= delta
	if _ft_left <= 0.0 and _ft_frames > 0:
		_ft_done = "RESULT 帧时间：平均 %.1f 毫秒，最长 %.1f 毫秒（%d 帧）" % [_ft_span / 1000.0 / _ft_frames, _ft_worst / 1000.0, _ft_frames]

## 音乐在不在放、放的是哪一条。挂在 Music 总线上的就两个：标题页的 MainTitle2、游戏里的 MainTheme。换了音乐
## （tools/audio/music.py）以后在游戏里调一下，确认放的是新的那一条——我听不见，只能让它自己报。隔一两秒再调一次，
## 会报第二次比第一次往前走了多少。长短和 MUSIC_LENGTHS 对不上、没在放、没在往前走、总线静音了，都算没过。
##   call pad_adapter.gd debug_music
const MUSIC_LENGTHS := {"MainTitle2": 50.9, "MainTheme": 91.4}       # 两首各多长（秒），和 tools/audio/music.py 生成的成品一致
var _music_seen := {}                                                   # 上一次查的时候：播放器的名字 → [走到第几秒, 那一刻的毫秒数]

func debug_music() -> String:
	var scene := get_tree().current_scene
	if scene == null: return "RESULT 音乐：没过，现在没有场景"
	var now := Time.get_ticks_msec()
	var lines: Array[String] = []
	var problems: Array[String] = []
	for child in scene.find_children("*", "AudioStreamPlayer", true, false):
		var player := child as AudioStreamPlayer
		if player == null or player.bus != &"Music": continue
		var who := str(player.name)
		var stream := player.stream
		var seconds := stream.get_length() if stream != null else 0.0
		var expected: float = MUSIC_LENGTHS.get(who, 0.0)
		var loops := false
		if stream == null:
			problems.append("%s 没有音频" % who)
		else:
			if stream is AudioStreamWAV:
				var wav := stream as AudioStreamWAV
				loops = wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0
			if not loops:
				problems.append("%s 不是从头到尾循环的" % who)
			if expected > 0.0 and absf(seconds - expected) > 0.25:
				problems.append("%s 放的不是现在生成的那一首（%.1f 秒，应该是 %.1f 秒）" % [who, seconds, expected])
		if not player.playing:
			problems.append("%s 没在放" % who)
		var at := player.get_playback_position()
		var moved := ""
		if _music_seen.has(who):
			var before: Array = _music_seen[who]
			var gap := (now - int(before[1])) / 1000.0
			moved = "，比上一次查（%.1f 秒前）往前走了 %+.1f 秒" % [gap, at - float(before[0])]
			if player.playing and gap > 0.5 and absf(at - float(before[0])) < 0.001:
				problems.append("%s 没在往前走" % who)
		_music_seen[who] = [at, now]
		lines.append("%s %s，%.1f 秒%s，走到第 %.1f 秒%s" % [who, "在放" if player.playing else "没在放", seconds, "，循环" if loops else "", at, moved])
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		problems.append("没有 Music 这条总线")
	else:
		if AudioServer.is_bus_mute(bus):
			problems.append("音乐总线是静音的")
		lines.append("音乐总线 %.1f 分贝%s" % [AudioServer.get_bus_volume_db(bus), "（静音）" if AudioServer.is_bus_mute(bus) else ""])
	if lines.size() <= 1:
		problems.append("这个场景里没有挂在 Music 总线上的播放器")
	var text := "；".join(lines)
	if problems.is_empty(): return "RESULT 音乐：通过（%s）" % text
	return "RESULT 音乐：没过（%s；%s）" % ["；".join(problems), text]

## 音效：挂在 SFX 总线上的播放器里装的是不是现在生成的这一套（tools/audio/sfx.py）。换了音效以后在游戏里调一下，
## 标题页调一次、进了关卡再调一次——我听不见，只能让它自己报。每一条音频按它的文件名查 SFX_LENGTHS 里该有多长，
## 差过 0.02 秒就不算（旧的那几套长短都不一样）；没装的、空的、名字不认识的，都报没过。每个播放器报它装了几条、各多长。
##   call pad_adapter.gd debug_sfx
const SFX_LENGTHS := {"Button_Click": 0.17, "Button_Hover A": 0.13, "Button_Hover B": 0.18, "Jump_Launch": 0.24, "Jump_Land": 0.24,
		"Fish_Spawn Layer A": 0.8, "Fish_Land": 0.55, "Fish_Loot": 0.45, "Upgrade_Loot ST": 1.9, "Portal_Loot ST": 2.6}
const SFX_NAMES := ["Button_Hover A", "Button_Hover B", "Button_Click", "Fish_Spawn Layer A", "Jump_Launch", "Jump_Land", "Fish_Land",
		"Fish_Loot", "Upgrade_Loot ST", "Portal_Loot ST"]        # 文件名的开头。长的排前面，免得"Button_Hover A"被别的先对上

## 这一条音频该多长、装的差多少。没问题就返回空串
func _sfx_problem(one: AudioStream) -> String:
	var file := str(one.resource_path).get_file()
	var length := one.get_length()
	if file == "":                                          # 导出以后可能不带文件名：那长短总得对得上其中的一类
		for prefix in SFX_NAMES:
			if absf(length - float(SFX_LENGTHS[prefix])) <= 0.02:
				return ""
		return "一条 %.2f 秒的，哪一类都不是" % length
	for prefix in SFX_NAMES:
		if file.begins_with(prefix):
			var expected := float(SFX_LENGTHS[prefix])
			return "" if absf(length - expected) <= 0.02 else "%s 该 %.2f 秒，装的是 %.2f 秒" % [file, expected, length]
	return "不认识这一条（%s，%.2f 秒）" % [file, length]

func debug_sfx() -> String:
	var scene := get_tree().current_scene
	if scene == null: return "RESULT 音效：没过，现在没有场景"
	var problems: Array[String] = []
	var seen := {}                                           # 播放器的名字和它的几条音频 → 有几个这样的播放器
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D", "AudioStreamPlayer2D"]:
		for child in scene.find_children("*", kind, true, false):
			if str(child.get("bus")) != "SFX" or str(child.name).begins_with("Opening"): continue      # 开场动画的声音不归这儿管
			var who := str(child.name)
			var stream: AudioStream = child.get("stream")
			var lengths: Array[float] = []
			var bad := ""
			if stream is AudioStreamRandomizer:
				var bag := stream as AudioStreamRandomizer
				for k in bag.get_streams_count():
					var one: AudioStream = bag.get_stream(k)
					if one == null:
						bad = "第 %d 条是空的" % k
						break
					lengths.append(one.get_length())
					var issue := _sfx_problem(one)
					if issue != "" and problems.size() < 12:
						problems.append("%s %s" % [who, issue])
			elif stream == null:
				bad = "没有装音频"
			else:
				lengths.append(stream.get_length())
				var issue := _sfx_problem(stream)
				if issue != "" and problems.size() < 12:
					problems.append("%s %s" % [who, issue])
			if lengths.is_empty():
				bad = "一条音频都没有"
			if bad != "":
				problems.append("%s %s" % [who, bad])
			lengths.sort()
			var key := "%s：%d 条，%.2f–%.2f 秒" % [who, lengths.size(), lengths[0] if not lengths.is_empty() else 0.0, lengths[-1] if not lengths.is_empty() else 0.0]
			seen[key] = int(seen.get(key, 0)) + 1
	if seen.is_empty(): return "RESULT 音效：没过，这个场景里没有挂在 SFX 总线上的播放器"
	var lines: Array[String] = []
	for key: String in seen:
		lines.append(key if int(seen[key]) == 1 else "%s ×%d" % [key, seen[key]])
	var text := "；".join(lines)
	if problems.is_empty(): return "RESULT 音效：通过（%s）" % text
	return "RESULT 音效：没过（%s；%s）" % ["；".join(problems), text]

## 连击的音效：收灯是一把十级的梯子（Fish.LOOT_LADDER），连击到几就放第几级，一级比一级高、比一级强。进了关卡以后调：
##   call pad_adapter.gd debug_loot_ladder
## 查的是：梯子正好十级、按文件名的顺序、每条的长短对；按连击算出来的级数对（连击加一就上一级，满堂停在最高一级，
## 不让连击加一的按现在的连击）；再挑一盏灯真放一遍第 1、5、10 级，放出来的那条得是对的。放的时候只动了收灯的播放器，不动棋盘
func debug_loot_ladder() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return "RESULT 连击音效：没过，现在不在关卡里"
	var problems: Array[String] = []
	var ladder: Array = Fish.LOOT_LADDER
	if ladder.size() != 10:
		problems.append("梯子只有 %d 级（该有 10 级）" % ladder.size())
	var want := float(SFX_LENGTHS["Fish_Loot"])
	for k in ladder.size():
		var one: AudioStream = ladder[k]
		if not str(one.resource_path).get_file().begins_with("Fish_Loot_%03d.wav" % (k + 1)):
			problems.append("第 %d 级是 %s" % [k + 1, str(one.resource_path).get_file()])
		if absf(one.get_length() - want) > 0.02:
			problems.append("第 %d 级是 %.2f 秒（该 %.2f 秒）" % [k + 1, one.get_length(), want])
	var walked: Array[String] = []
	var saved: int = main.combo
	for combo in [0, 1, 4, 9, 10]:
		main.combo = combo
		var up: int = main.loot_step(true)
		var same: int = main.loot_step(false)
		if up != mini(combo + 1, ladder.size()) or same != maxi(combo, 1):
			problems.append("连击 %d 的时候算出来的是 %d 和 %d（该是 %d 和 %d）" % [combo, up, same, mini(combo + 1, ladder.size()), maxi(combo, 1)])
		walked.append("%d→%d" % [combo, up])
	main.combo = saved
	var fish: Fish = null
	for node in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if node is Fish and (node as Fish).is_fish:
			fish = node
			break
	if fish == null:
		problems.append("这个场景里没有灯，没能真放一遍")
	else:
		for step in [1, 5, ladder.size()]:
			fish.play_loot(step)
			var got: AudioStream = fish.loot_audio.stream
			if got != fish.LOOT_LADDER[step - 1] or not fish.loot_audio.playing:
				problems.append("放第 %d 级，放出来的是 %s%s" % [step, str(got.resource_path).get_file(), "" if fish.loot_audio.playing else "，没在放"])
			fish.loot_audio.stop()
	var text := "十级，每条 %.2f 秒；按连击算出来的级数：%s" % [want, "、".join(walked)]
	if problems.is_empty(): return "RESULT 连击音效：通过（%s）" % text
	return "RESULT 连击音效：没过（%s；%s）" % ["；".join(problems), text]

## 连击音效的实战检查：在棋盘上摆十盏灯，让主角按游戏自己的流程一盏一盏收过去（跳过去、落地、handle_loot），每收一盏报放的是第几级。
## 会把这一局棋盘上的灯和道具清掉（水车留着），只拿来看声音。和 tools/playtest/steps_loot_ladder.txt 配着用：
##   call pad_adapter.gd debug_ladder_arrange     清掉灯和道具、连击清零、步数给满，在空格上摆十盏普通的灯
##   call pad_adapter.gd debug_ladder_hop         跳向下一盏灯（游戏不限一跳多远）
##   sleep 0.8
##   call pad_adapter.gd debug_ladder_heard       报：连击到几、刚收的那盏放的是第几级（两个得一样）
const LADDER_RUNGS := 10
var _ladder_tiles: Array[Tile] = []
var _ladder_log: Array[String] = []            # 实战里每收一盏记一笔："连击几:放的那一条"

## 连在主角的"落地"上（排在游戏自己的 handle_movement 后面）：那一瞬间灯已经收了、收灯的那一条刚开始放，这时候记下来是准的
func _ladder_on_moved() -> void:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return
	for node in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if node is Fish and (node as Fish).loot_audio.playing:
			_ladder_log.append("%d:%s" % [main.combo, str((node as Fish).loot_audio.stream.resource_path).get_file()])

func debug_ladder_arrange() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return "RESULT 连击实战：没过，现在不在关卡里"
	if main.character.is_jumping: return "RESULT 连击实战：没过，主角还在半空"
	for tile in main.grid.tiles.values():
		if tile.object != null and not ((tile.object as Fish) != null and (tile.object as Fish).is_portal):
			tile.object.queue_free()
			tile.object = null
	main.reset_combo()
	main.moves_left = 100
	_ladder_log.clear()
	if not main.character.moved.is_connected(_ladder_on_moved): main.character.moved.connect(_ladder_on_moved)
	var scene: PackedScene = load("res://scenes/fish.tscn")
	var lantern: ObjectResource = load("res://resources/fishes/fish.tres")
	_ladder_tiles.clear()
	var cells: Array = main.grid.tiles.keys()
	cells.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for pos in cells:
		var tile = main.grid.get_tile(pos)
		if tile == null or tile == main.character.target_tile or tile.object != null: continue     # 水车那格摆着东西，也就跟着略过了
		var fish := scene.instantiate() as Fish
		main.add_child(fish)
		tile.object = fish
		fish.global_position = tile.global_position
		fish.load_resource(lantern)
		_ladder_tiles.append(tile)
		if _ladder_tiles.size() == LADDER_RUNGS: break
	if _ladder_tiles.size() < LADDER_RUNGS:
		return "RESULT 连击实战：没过，棋盘上只摆得下 %d 盏灯" % _ladder_tiles.size()
	return "OK 摆好了：%d 盏灯，连击清零" % LADDER_RUNGS

func debug_ladder_hop() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return "RESULT 连击实战：没过，现在不在关卡里"
	if _ladder_tiles.is_empty(): return "RESULT 连击实战：没过，灯都收完了"
	var tile: Tile = _ladder_tiles.pop_front()
	main.character.move_to(tile)
	return "OK 跳向下一盏灯（跳以前连击 %d）" % main.combo

func debug_ladder_heard() -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null: return "RESULT 连击实战：没过，现在不在关卡里"
	if _ladder_log.is_empty(): return "RESULT 连击实战：没过（连击 %d，可是一盏灯收了放哪一条都没记下来）" % main.combo
	var bad: Array[String] = []
	for row in _ladder_log:
		var parts: PackedStringArray = row.split(":")
		if not parts[1].begins_with("Fish_Loot_%03d.wav" % int(parts[0])):
			bad.append("连击 %s 的时候放的是 %s" % [parts[0], parts[1]])
	var text := "到现在收了 %d 盏，连击 %d：%s" % [_ladder_log.size(), main.combo, "、".join(_ladder_log)]
	if bad.is_empty(): return "RESULT 连击实战：通过（%s）" % text
	return "RESULT 连击实战：没过（%s；%s）" % ["；".join(bad), text]

## 换关的过渡（scripts/uis/scene_transition_control.gd，样式在 scripts/uis/transitions/）。在游戏里调：
##   call pad_adapter.gd debug_transition 0 [往回数第几趟]   现在是随机还是固定的一种、最近一趟（或者往回数第几趟）量出来的数
##                                                  （用的是哪一种、盖住和掀开各多久、最长的一帧多长；卡了就报"没过"）
##   call pad_adapter.gd debug_transition lanterns   固定成某一种：tiles 是原来的石砖墙，别的见 scripts/uis/transitions/；
##                                                  call pad_adapter.gd debug_transition random 改回随机
##   call pad_adapter.gd debug_transition_test 0.5   现在就地放一遍（不换关）：盖住、停这么久、掀开。调样式、录片子的时侯用
func debug_transition(id = 0, back = 0) -> String:
	var ctl = SceneManager.scene_transition_control      # 不写类型：SceneManager 里它本来就没写，写 := 推断不出来
	if ctl == null: return "RESULT 过渡：没过，找不到过渡那一层（SceneManager.scene_transition_control）"
	# 先变成文字再比：文字和数字用"不等于"比，这个语言会报运行时错（"等于"倒是可以）。遥控传过来的 0 是整数、样式名是文字
	var name := str(id)
	if name != "0":
		ctl.set_style(name)
		return "过渡换成「%s」" % ctl.style_id
	# 还没放过一次的时侯不写 RESULT：测试的步骤文件一看到"RESULT …：没过"就判这一步没过
	if ctl.records.is_empty(): return "过渡：现在用的是%s，还没放过一次" % ctl.describe()
	return ctl.report(int(str(back)))

## 参数不写类型，理由同 debug_record
func debug_transition_test(hold = 0.5) -> String:
	var ctl = SceneManager.scene_transition_control      # 不写类型：SceneManager 里它本来就没写，写 := 推断不出来
	if ctl == null: return "找不到过渡那一层"
	if ctl.is_opened: return "画面正盖着（正在换关），先不放"
	var ctx := {"mode": "level"}
	# 停多久从盖住做完以后才算：盖住没做完就去掀，掀会被忽略，画面就一直盖着了（盖住 0.5 秒的样式配 0.5 秒就会这样）
	var fired := [false]
	get_tree().create_timer(maxf(float(str(hold)), 0.05)).timeout.connect(func() -> void: fired[0] = true)
	await ctl.open(ctx)
	while not fired[0]:
		await get_tree().process_frame
	await ctl.close(ctx)
	return "放了一遍「%s」" % ctl.style_id

## 这一关摆好的那一局，画成字符画
func debug_deal() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.current_deal.is_empty(): return "this level has no deal (lamps are spawned as you go)"
	# 谜题关：灯和道具就是关卡字符画上画的那些（解法另外打一行）
	if main.current_deal.has("authored"):
		var line: Array = _follow_line(main)
		var steps: PackedStringArray = PackedStringArray()
		for c in line: steps.append(str(c))
		return BoardGen.drawn_ascii(BoardGen.parse_map(main.current_level.map)) + "\n解法（棋盘坐标，依次落地）：" + " ".join(steps)
	return BoardGen.deal_ascii(main.current_board(), main.current_deal)

## 排查用：这几条规矩现在的状态（难度、风向、夜巡的蜡、手里的灯、步数、重来过几次）
func debug_rules_state() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var r: Ruleset = main.ruleset
	var parts: Array[String] = []
	parts.append("难度 %s" % (r.id if r != null else "无"))
	parts.append("风 %s" % str(main.wind_dir))
	parts.append("夜巡开着，蜡还剩 %.1f 秒%s" % [main.night_left, "" if main._candle_burning() else "（这会儿停着不烧：被停住了、菜单开着或者正弹着提示）"] if main.night_on else "夜巡没开")
	parts.append("手里的灯 %d" % main.held_lamps)
	parts.append("步数 %d/%d" % [main.moves_left, main.max_moves_left])
	parts.append("这一关重来过 %d 次" % main.level_retries)
	if main.rule_hud != null: parts.append(main.rule_hud.debug_state())
	return " | ".join(parts)

## 排查用：朝着四个方向现在各能跳多远（格）。有风向的时侯顺风远、逆风近；没有风四个方向一样
func debug_reach() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var here := Vector2(main.character.global_position.x, main.character.global_position.z)
	var dirs: Array = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]
	var names: Array[String] = ["右(+x)", "左(-x)", "近(+z)", "远(-z)"]
	var out: Array[String] = []
	for i in dirs.size():
		out.append("%s %.2f" % [names[i], main.reach_toward(here, here + dirs[i] * main.grid.tile_size.x)])
	return "能跳（格）：%s；连击 %d，风 %s" % ["，".join(out), main.combo, str(main.wind_dir)]

var _stuck_tile: Tile        # debug_stuck 摆局面时用到的那块脆格：等它长回来以后由下一条命令看结果

## 排查"走不动了"的两种局面。都是先摆好、让主角真的跳一下（走的是平时那套落地、判死的代码），
## 等脆格长回来（2.5 秒）以后由另一条命令看结果：
##   call pad_adapter.gd debug_stuck 0     局面一（步数用完）：主角站在一块脆格上，步数剩 1，跳到旁边的空格 → 步数 0，
##                                         刚离开的脆格碎掉。这个空格周围一跳之内没有不花步数、能落的格子：应该出结算
##   call pad_adapter.gd debug_stuck 1     局面一的结果。2026-11-27 掌机上卡住过：判死只在落地的当下查一次，那一刻脆格
##                                         正碎着，被判成"等一等"；它长回来以后没人再看一眼，而步数是 0 的时侯长回来的
##                                         空格也跳不起 → 0 步、没有能跳的格子、也不结算
##   call pad_adapter.gd debug_stuck 2     局面二（等脆格长回来）：步数剩 3，主角从脆格跳到旁边的空格，脆格碎了
##   call pad_adapter.gd debug_stuck 3     局面二的结果：脆格长回来以后应该又能跳回去（不结算）
## 先摆局面二再摆局面一：局面一出结算面板，摆不了第二个
func debug_stuck(action: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var panel: FinalScoreControl = main.final_score_control
	match action:
		0, 2:
			if panel.visible: return "RESULT 走不动了：没过，结算面板已经开着，先换一关再摆"
			var pick := _stuck_pair(main, action == 0)
			if pick.is_empty():
				# 棋盘上没有现成的脆格（谜题关的脆格上摆着灯，断了也不长回来）：挑一块空格现改成脆格（碎了会长回来）
				pick = _stuck_make_pair(main, action == 0)
			if pick.is_empty():
				return "RESULT 走不动了：没过，这一关的棋盘上找不到能摆这个局面的脆格和空格"
			var t: Tile = pick[0]
			var e: Tile = pick[1]
			_stuck_tile = t
			main.character.set_tile(t)
			main.moves_left = 1 if action == 0 else 3
			main.update_moves_left()
			main.update_tiles_color()
			if not e.is_available:
				return "RESULT 走不动了：没过，站到脆格上以后旁边那块空格还是不能跳（%s）" % _stuck_brief(main)
			var before: int = main.moves_left
			main.character.move_to(e)
			return "OK 局面%s：已从脆格跳到空格，跳之前步数 %d" % ["一" if action == 0 else "二", before]
		1:
			var brief := _stuck_brief(main)
			if panel.visible and panel.game_over.visible:
				return "RESULT 步数用完：通过（%s）" % brief
			return "RESULT 步数用完：没过（%s）" % brief
		3:
			var brief := _stuck_brief(main)
			var t := _stuck_tile
			if t == null or not is_instance_valid(t): return "RESULT 等脆格长回来：没过（还没摆过局面二）"
			if panel.visible: return "RESULT 等脆格长回来：没过（%s；不该结算）" % brief
			if t.is_available: return "RESULT 等脆格长回来：通过（%s；长回来的那块又能跳了）" % brief
			return "RESULT 等脆格长回来：没过（%s；长回来的那块还是不能跳）" % brief
		_:
			return "RESULT 走不动了：没过，不认识的动作 %d" % action

## 一行现状：步数、能跳的格子有几块、碎着的脆格有几块、结算面板出没出来
func _stuck_brief(main: Node) -> String:
	var available := 0
	var broken := 0
	for tile in main.grid.tiles.values():
		if tile.is_available: available += 1
		if tile.is_broken(): broken += 1
	return "步数 %d，能跳的格子 %d 块，碎着的脆格 %d 块，结算面板%s" % [
		main.moves_left, available, broken, "出来了" if main.final_score_control.visible else "没出来"]

## 找一块脆格 t 和旁边一块空格 e（从 t 一跳就到）。strict 为真时再要求 e 周围一跳之内，除了 t，
## 没有不花步数、能落的格子：局面一跳过去步数变 0 以后就真的无处可去
func _stuck_pair(main: Node, strict: bool) -> Array:
	var reach: float = main._reach_now() * main.grid.tile_size.x
	for t in main.grid.tiles.values():
		if t.tile_type != Tile.TileType.CRUMBLE or t.object != null or not t.is_landable(): continue
		for e in main.grid.tiles.values():
			if e == t or e.object != null or not e.is_landable() or e.tile_type == Tile.TileType.SPRING: continue
			if _flat_distance(t, e) > reach: continue
			if not strict: return [t, e]
			var clear := true
			for o in main.grid.tiles.values():
				if o == t or o == e or not o.is_landable() or _flat_distance(o, e) > reach: continue
				if main.step_is_free(o): clear = false
			if clear: return [t, e]
	return []

## 棋盘上没有现成的脆格时现摆：挑一块空格 t（一跳之内挨着另一块空格 e），把 t 改成脆格。strict 为真时再把 e 一跳之内
## 摆着灯的格子上的灯收走（不然主角跳到 e 上还有不花步数的格子可去，摆不成"无处可去"）。摆不出来返回空数组
func _stuck_make_pair(main: Node, strict: bool) -> Array:
	var reach: float = main._reach_now() * main.grid.tile_size.x
	for e in main.grid.tiles.values():
		if e.object != null or not e.is_landable() or e.tile_type != Tile.TileType.NORMAL or e == main.character.target_tile: continue
		for t in main.grid.tiles.values():
			if t == e or t.object != null or not t.is_landable() or t.tile_type != Tile.TileType.NORMAL: continue
			if _flat_distance(t, e) > reach: continue
			t.tile_type = Tile.TileType.CRUMBLE
			t.regrows = true
			t.update_color()
			if strict:
				for o in main.grid.tiles.values():
					if o == t or o == e or not o.is_landable() or _flat_distance(o, e) > reach: continue
					if o.object != null and is_instance_valid(o.object) and o.object != main.end_portal_instance:
						o.object.queue_free()
						o.object = null
			return [t, e]
	return []

## 两块格子中心隔着多远（只算水平方向：格子会上下轻轻地晃，竖着的高度不算）
func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x, a.global_position.z).distance_to(Vector2(b.global_position.x, b.global_position.z))

## 排查用：暂停菜单开着的时候，把每一行（加减器里的箭头、档名各算一样）量一遍，看有没有出画面、互相重叠
##   call pad_adapter.gd debug_menu_layout
func debug_menu_layout() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or main.menu == null or not main.menu.visible: return "RESULT 暂停菜单版面：没过，菜单没开着"
	var items: Array = []
	for row in main.menu.buttons_container.get_children():
		if row is Control and row.visible: _add_row_items(items, row)
	return _layout_report("暂停菜单版面", items)

## 排查用：结算面板出来、底栏的按钮都露面以后（分数报完要等几秒），把卡片上的东西量一遍：不出卡片、不互相压。
## 怎么量归结算面板自己管（它知道卡片里的东西各在哪儿）
##   call pad_adapter.gd debug_over_layout
func debug_over_layout() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or not main.final_score_control.visible: return "RESULT 结算面板版面：没过，结算面板没出来"
	return main.final_score_control.debug_layout()

## 一行按钮量它看得见的字（带图标的按整个按钮算）；加减器那一行把它里面的箭头、档名各量一样
func _add_row_items(items: Array, row: Control) -> void:
	if row is HBoxContainer:
		for c in row.get_children():
			if c is Control and c.visible: items.append(["%s 的 %s" % [row.name, c.name], Rect2(c.global_position, c.size), false])
	elif row is Button:
		items.append([row.name, Tutorial.button_text_rect(row), false])

## 逐个报有没有出画面，再两两查一遍有没有重叠，明细跟着结论一起带回去（只打进游戏日志的话，看步骤输出的人看不到）。
## 字是按"字面实际占的高度"量的：字体的行高比字本身高出一截，按行高算，上下挨着的两行字会被冤枉成重叠
func _layout_report(what: String, items: Array) -> String:
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var out: PackedStringArray = []
	var rects: Array = []
	for it in items:
		var r: Rect2 = it[1]
		rects.append(Rect2(r.position + Vector2(0.0, r.size.y * 0.16), Vector2(r.size.x, r.size.y * 0.68)))
	var bad := 0
	for i in items.size():
		if not view.grow(1.0).encloses(rects[i]):
			bad += 1
			out.append("× %s 出了画面：%s" % [items[i][0], items[i][1]])
		for j in range(i + 1, items.size()):
			if (rects[i] as Rect2).grow(0.1).intersects(rects[j]):
				bad += 1
				out.append("× 重叠：%s（%s）和 %s（%s）" % [items[i][0], items[i][1], items[j][0], items[j][1]])
	out.append("RESULT %s：%s（%d 项）" % [what, "通过" if bad == 0 else "没过，%d 处" % bad, items.size()])
	return "\n".join(out)

## 排查用：核对换了难度以后的样子。tier 是该是哪一档的 id；where 是 "pause"（暂停菜单开着，这一关按新难度载入完了）、
## "over"（结算面板出来了，按钮也露面了）或 "playing"（在玩，没有面板）
##   call pad_adapter.gd debug_difficulty_check hard pause
func debug_difficulty_check(tier: String, where: String) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 换难度：没过，不在游戏里"
	var r: Ruleset = main.ruleset
	var bad: Array[String] = []
	if r == null or r.id != tier: bad.append("现在是 %s，该是 %s" % [r.id if r != null else "无", tier])
	if Game.ruleset != r: bad.append("标题页记的难度和这一局用的不是同一档")
	if r != null:
		if main.max_moves_left != maxi(Game.selected_character.max_moves_left + r.moves_add, 1): bad.append("步数上限 %d，按 %s 该是 %d" % [main.max_moves_left, r.id, maxi(Game.selected_character.max_moves_left + r.moves_add, 1)])
		if r.wind != main.rule_hud.has_wind(): bad.append("有风向的规矩和旗子露不露面对不上")
		if r.night_watch != main.rule_hud.has_night(): bad.append("有夜巡的规矩和蜡烛露不露面对不上")
		if r.hold_lamps > 0 or main.character.held_label != null:
			var want := "灯 ×%d" % main.held_lamps if main.held_lamps > 0 else ""
			var got: String = main.character.held_label.text if main.character.held_label != null else ""
			if got != want: bad.append("头顶的标签写着「%s」，该是「%s」" % [got, want])
		# 没拿环境变量临时指定难度的时侯，存档里记的该是这一档（下一局也用它）
		if OS.get_environment("SW_RULESET") == "" and FileAccess.file_exists(Game.save_path):
			var data = JSON.parse_string(FileAccess.get_file_as_string(Game.save_path))
			if typeof(data) == TYPE_DICTIONARY and str(data.get("ruleset")) != tier: bad.append("存档里记的是 %s，该是 %s" % [str(data.get("ruleset")), tier])
	match where:
		"pause":
			if not main.menu.visible: bad.append("暂停菜单没开着")
			if not main.level_ready: bad.append("这一关还没按新难度载入完")
			else:
				var want_moves: int = mini(main.level_start_moves, main.max_moves_left + r.moves_cap_add) if r.moves_carry else main.max_moves_left
				if main.moves_left != maxi(want_moves, 1): bad.append("带着 %d 步进来，该是 %d" % [main.moves_left, maxi(want_moves, 1)])
		"over":
			if not main.final_score_control.visible or not main.final_score_control.game_over.visible: bad.append("结算面板没出来")
			if not main.final_score_control.buttons_container.visible: bad.append("结算面板底栏的按钮还没露面")
			# 小字条上只有"还剩几次"这一句：重来次数有限的档才露面，露了面就不能是空的
			if main.over_note.visible and main.over_note.text == "": bad.append("标题下的小字是空的")
			if r.retry_max > 0 and main.can_retry() and not main.over_note.visible: bad.append("该写「还剩几次」的小字没露面")
			var retry: Node = main.final_score_control.buttons_container.get_node_or_null("RetryLevelButton")
			if retry != null and retry.visible != main.can_retry(): bad.append("「再守这一关」露不露面不对")
			# 这一局的成绩记在用过的最低一档名下
			if main.run_ruleset != null and main.run_ruleset.tier > r.tier: bad.append("成绩要记在 %s 名下，可它比现在的 %s 还高" % [main.run_ruleset.id, r.id])
			var key := "%d/%s/%s" % [Game.game_mode, main.run_ruleset.id if main.run_ruleset != null else r.id, Game.selected_character.id]
			if not Game.best_records.has(key): bad.append("纪录里没有「%s」这一条" % key)
		"playing":
			if main.final_score_control.visible: bad.append("结算面板还露着")
			if not main.level_ready: bad.append("这一关还没载入完")
	if not bad.is_empty(): return "RESULT 换难度（%s，%s）：没过，%s" % [tier, where, "；".join(bad)]
	return "RESULT 换难度（%s，%s）：通过" % [tier, where]

## 排查用：存档文件里现在记的难度和开场（读文件本身，不看内存里的）
func debug_save_peek() -> String:
	if not FileAccess.file_exists(Game.save_path): return "存档文件还不存在"
	var text := FileAccess.get_file_as_string(Game.save_path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY: return "存档读不出来：%s" % text.left(80)
	return "存档里记的：难度 %s，开场 %s" % [str(data.get("ruleset")), str(data.get("opening"))]

## 自动测试用（tools/playtest/steps_lab_enter.txt）：存档读不出来的时侯标题页还能不能用（在标题页上调）。
## 拿一个临时的存档路径，写半截进去再读：得当没有存档接着走——角色按默认的解锁、难度读得进来，坏文件挪到一边留着；
## 最后把存档路径换回真的那一个、重读一遍，临时的文件都删掉。结论给 RESULT。
## 读的时候真报了错的话这一段走不完，日志里有 SCRIPT ERROR，步骤脚本照样判没过
func debug_save_broken_check() -> String:
	var problems: Array[String] = []
	var real: String = Game.save_path
	var temp := "user://savegame.broken_test"
	Game.save_path = temp
	_remove_user_files("savegame.broken_test")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	file.store_string('{"characters": ["night"], "master_value": 0.5, "best_records": {')
	file.close()
	Game.load()
	var stashed := 0
	for f in DirAccess.get_files_at("user://"):
		if not f.begins_with("savegame.broken_test"):
			continue
		if f.contains("坏了"):
			stashed += 1
		else:
			problems.append("坏文件还占着存档的位置（%s）" % f)
	if stashed != 1:
		problems.append("坏文件没有挪到一边留着（找到 %d 个）" % stashed)
	var defaults: Array[CharacterResource] = Game.characters.filter(func(a: CharacterResource): return not a.locked)
	if Game.unlocked_characters != defaults:
		problems.append("角色没有按默认的解锁（%d 个）" % Game.unlocked_characters.size())
	if Game.rulesets.is_empty() or Game.ruleset == null:
		problems.append("难度没有读进来")
	Game.save_path = real
	Game.load()
	_remove_user_files("savegame.broken_test")
	if problems.is_empty():
		return "RESULT 存档读不出来：通过（当没有存档接着走，坏文件挪到一边留着）"
	return "RESULT 存档读不出来：没过，%s" % "；".join(problems)

## 对战的玩法分出胜负时给结算面板的说法（照 scripts/versus/ 里各处的原文），debug_settle 摆样子用
const SETTLE_VERSUS := [
	"岸是你的了\n同时亮着 7 盏灯，占了七成",        # 夺岸赢了：第二行最长的一种
	"天快亮了，岸没守住\n同时亮着 21 盏，还差 6 盏",  # 夺岸输了
	"你赢了\n3 比 1",                             # 对弈
]

## 自动测试用（tools/playtest/steps_over_panel.txt）：把结算面板的几种样子摆出来拍图、量版面，不用真打到那一步。在关卡里调。
## n 是哪一种：
##   1  巡夜没过，能有限次重来的档（困难）：有"再守这一关"，小字条上写着还剩几次，难度加减器
##   2  巡夜没过，不能重来的档（非常困难）：没有"再守这一关"，小字条上只有加减器
##   3  长夜：标题"长夜未尽"，小字条上"守到了第 N 更"
##   4  5  6  对战的局（要先真的开一局）：照上面的说法分出胜负——夺岸赢了、夺岸输了、对弈赢了
##   7  守到天明
##   8  巡夜没过，一条成绩都没有（右栏写着"还没有纪录"）
## 巡夜、长夜、守到天明那几种先把成绩表填成八条（只在内存里，不写存档）：测试存档里只有一两条，看不出条数多了以后列哪几条
##   call pad_adapter.gd debug_settle 1
func debug_settle(n: int) -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null or main.final_score_control == null: return "RESULT 结算面板摆样子：没过，不在关卡里"
	if n >= 4 and n <= 6:
		if main.versus == null: return "RESULT 结算面板摆样子：没过，这一局不是对战的局"
		main.score = 3
		main.versus.finish(n != 5, SETTLE_VERSUS[n - 4])
	elif (n >= 1 and n <= 3) or n == 7 or n == 8:
		# 一条成绩都没有：成绩表清空，这一局算试玩局（试玩局不记成绩；不然只要打过一关，这一局自己就会记成第一条）
		if n == 8: Game.best_records = {}
		else: _settle_records()
		main.practice = n == 8
		main.score = 3529
		main.fail_title = ""
		var tier := 2 if n == 1 else (3 if (n == 2 or n == 8) else 1)      # 困难 / 非常困难 / 中等
		if Game.rulesets.size() > tier:
			# 难度走 change_difficulty 换：步数上限、右上角的旗子这些才跟着换（游戏里也是在结算面板上点箭头换的）
			var now: int = Game.rulesets.find(main.ruleset)
			if now >= 0 and now != tier: main.change_difficulty(tier - now)
			main.run_ruleset = Game.rulesets[tier]
		main.level_retries = 1 if n == 1 else 0
		Game.game_mode = Game.GameMode.ENDLESS if n == 3 else Game.GameMode.CAMPAIGN
		var level: int = main.current_level_index
		if n == 3: main.current_level_index = 5              # 只为了小字和成绩上写"第 6 更"，摆完就改回来
		main.end_game()
		main.current_level_index = level
		if n == 7: main._show_completed()
	else:
		return "没有第 %d 种（1 到 8）" % n
	return "结算面板摆好了（第 %d 种）" % n

## debug_settle 摆出来的样子对不对（编号一一对应）：标题、小字条上的话、难度加减器、"再守这一关"、纪录列了几条；
## 结算面板出来的时侯顶栏、连击区、技能槽都收起来了。等底栏的按钮露面以后调。结论给 RESULT
##   call pad_adapter.gd debug_settle_check 1
func debug_settle_check(n: int) -> String:
	var main := get_node_or_null("/root/Main") as Main
	if main == null or main.final_score_control == null: return "RESULT 结算面板（第 %d 种）：没过，不在关卡里" % n
	if n < 1 or n > 8: return "没有第 %d 种（1 到 8）" % n
	var p: FinalScoreControl = main.final_score_control
	if not p.visible: return "RESULT 结算面板（第 %d 种）：没过，结算面板没出来" % n
	var bad: Array[String] = []
	if not p.buttons_container.visible: bad.append("底栏的按钮还没露面")
	var title: String = p.game_over.text if p.game_over.visible else (p.completed.text if p.completed.visible else "")
	var note: String = main.over_note.text if main.over_note.visible else ""
	var retry: Node = p.buttons_container.get_node_or_null("RetryLevelButton")
	if main.hud.top_bar.visible or main.hud.get_node("LeftColumn").visible or main.hud.get_node("BottomBar").visible:
		bad.append("结算面板出来了，顶栏、连击区、技能槽没收起来")
	# 每一种该有的样子：标题；小字条上的话（空是没有）；难度加减器；"再守这一关"；纪录几条
	#（-1 是对战的局：不记成绩，纪录那一栏整个不露）
	var want: Array = [
		["灯火暗了", "再守这一关还剩 2 次", true, true, 4],
		["灯火暗了", "", true, false, 4],
		["长夜未尽", "守到了第 6 更", true, false, 4],
		["岸是你的了", "同时亮着 7 盏灯，占了七成", false, false, -1],
		["天快亮了，岸没守住", "同时亮着 21 盏，还差 6 盏", false, false, -1],
		["你赢了", "3 比 1", false, false, -1],
		["守到天明", "", false, false, 4],
		["灯火暗了", "", true, false, 0],
	][n - 1]
	if title != want[0]: bad.append("标题是「%s」，该是「%s」" % [title, want[0]])
	if note != want[1]: bad.append("小字条上是「%s」，该是「%s」" % [note, want[1]])
	if main.over_stepper.visible != want[2]: bad.append("难度加减器%s" % ("没露面" if want[2] else "不该露面"))
	if (retry != null and retry.visible) != want[3]: bad.append("「再守这一关」%s" % ("没露面" if want[3] else "不该露面"))
	var rows: Array = p.leader_board.scores
	var heading: Label = p.leader_board.get_parent().get_node("RecordsHeading")
	if want[4] < 0:
		if p.leader_board.visible or heading.visible: bad.append("对战的局不记成绩，纪录那一栏不该露面")
	else:
		if not p.leader_board.visible or not heading.visible: bad.append("纪录那一栏没露面")
		if rows.size() != want[4]: bad.append("纪录列了 %d 条，该是 %d 条" % [rows.size(), want[4]])
		# 这一会（模式）的成绩表里有几条，列出来的前几条就得都是它的；条数够了（最多列 want[4] 条）才轮到别的模式
		var mode_name := "长夜" if n == 3 else "巡夜"
		var mode := Game.GameMode.ENDLESS if n == 3 else Game.GameMode.CAMPAIGN
		var mine := 0
		for key in Game.best_records:
			if int((key as String).split("/")[0]) == int(mode): mine += 1
		var want_mine := mini(mine, want[4])
		for i in rows.size():
			var of_mine: bool = rows[i].name_label.text.begins_with(mode_name)
			if (i < want_mine) != of_mine:
				bad.append("纪录的第 %d 条是「%s」：%s" % [i + 1, rows[i].name_label.text,
					"该先列这一局所在的模式" if i < want_mine else "这一模式的已经列完了，后面不该再有"])
				break
		if want[4] == 0 and not p.leader_board.no_response_label.visible: bad.append("一条成绩都没有，没写「还没有纪录」")
	if bad.is_empty():
		return "RESULT 结算面板（第 %d 种）：通过（标题「%s」，小字「%s」，纪录 %d 条）" % [n, title, note, rows.size()]
	return "RESULT 结算面板（第 %d 种）：没过，%s" % [n, "；".join(bad)]

## 结算面板摆样子用的成绩表（键是 "模式/难度id/角色id"）：巡夜五条——四档难度、两个同伴，分数高的不一定档高；
## 长夜三条。第一位同伴是现在选的这位
func _settle_records() -> void:
	var first: String = Game.selected_character.id if Game.selected_character != null else str(Game.characters[0].id)
	var second: String = first
	for c in Game.characters:
		if c.id != first:
			second = c.id
			break
	var t: Array = []
	for r in Game.rulesets:
		t.append(r.id)
	while t.size() < 4:
		t.append("normal")
	Game.best_records = {
		"0/%s/%s" % [t[0], second]: {"score": 5200, "level": 30},
		"0/%s/%s" % [t[1], first]: {"score": 4100, "level": 21},
		"0/%s/%s" % [t[2], first]: {"score": 3529, "level": 18},
		"0/%s/%s" % [t[3], first]: {"score": 900, "level": 4},
		"0/%s/%s" % [t[1], second]: {"score": 2600, "level": 15},
		"1/%s/%s" % [t[0], first]: {"score": 3000, "level": 9},
		"1/%s/%s" % [t[1], first]: {"score": 1204, "level": 6},
		"1/%s/%s" % [t[2], second]: {"score": 800, "level": 4},
	}


## 删掉用户数据目录里名字以 prefix 开头的文件（测试留下的临时文件）
func _remove_user_files(prefix: String) -> void:
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with(prefix):
			DirAccess.remove_absolute("user://" + f)

## 排查用：核对"测试里临时指定的不写进存档"。要在带着 SW_RULESET、SW_OPENING 起的一局里、有过别的保存动作以后调
func debug_save_check() -> String:
	var problems: Array[String] = []
	var forced_ruleset := OS.get_environment("SW_RULESET")
	var forced_opening := OS.get_environment("SW_OPENING")
	if forced_ruleset == "" and forced_opening == "":
		return "RESULT 存档隔离：没过，这一局没带 SW_RULESET、SW_OPENING，查不了"
	if not FileAccess.file_exists(Game.save_path): return "RESULT 存档隔离：没过，存档文件还不存在（这一局还没有过保存动作？）"
	var data = JSON.parse_string(FileAccess.get_file_as_string(Game.save_path))
	if forced_ruleset != "" and str(data.get("ruleset")) == forced_ruleset:
		problems.append("临时指定的难度 %s 被写进了存档" % forced_ruleset)
	if forced_opening != "" and str(data.get("opening")) == forced_opening:
		problems.append("临时指定的开场 %s 被写进了存档" % forced_opening)
	if Game.ruleset == null or Game.ruleset.id != forced_ruleset:
		problems.append("这一局用的难度是 %s，不是环境变量指定的 %s" % [Game.ruleset.id if Game.ruleset else "无", forced_ruleset])
	if not problems.is_empty(): return "RESULT 存档隔离：没过，%s" % "；".join(problems)
	return "RESULT 存档隔离：通过（这一局用的是临时指定的 %s，存档里照旧记着 %s）" % [forced_ruleset, str(data.get("ruleset"))]

## 排查用：把夜巡的蜡设成还剩 seconds 秒（想马上看灯灭就给 0.3）。
## 参数不写类型：遥控传过来的数会先被认成整数或浮点数，写成带类型的参数反倒转不过去
##（写成 float 时 "0.3" 可以、"19" 不行；写成 String 时 "19" 可以、"0.3" 不行。2026-11-26 两种都碰上了）
func debug_night(seconds) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	main.night_left = maxf(float(str(seconds)), 0.0)
	return debug_rules_state()

## 排查用：让夜巡的蜡烛停住不烧（on 是 1）或者接着烧（0）。拍蜡烛烧到一半的样子用：不然截图的几秒钟里它一直短
func debug_night_pause(on: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.ruleset == null or not main.ruleset.night_watch: return "这一档没有夜巡，没有蜡烛可停"
	main.night_hold = on > 0
	return debug_rules_state()

## 排查用：手里的灯改成 n 盏（标签跟着变）
func debug_held(n: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	main.held_lamps = maxi(n, 0)
	main.character.make_held_label(main.character_moves_font())
	main.character.set_held(main.held_lamps)
	main.update_tiles_color()
	return debug_rules_state()

## 排查用：照玩家没指着格子时的办法放一盏手里的灯（引擎自己挑格子）。这一档手里没有灯就什么都不放
func debug_place_auto() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.held_lamps <= 0: return "RESULT 放灯：这一档手里没有灯，没什么可放的"
	var before: int = main.held_lamps
	var moves0: int = main.moves_left
	if main._place_target() == null:
		# 开局灯摆得满、身边够得着的格子上都有东西：这时本来就没处放，不算错
		return "RESULT 放灯：身边暂时没有能放的空格（够得着的格子都占着），没放"
	main.place_lamp()
	if main.held_lamps != before - 1: return "RESULT 放灯：没过，有能放的空格却没放成，%s" % debug_rules_state()
	return "RESULT 放灯：放成，手里从 %d 盏剩 %d 盏，步数 %d → %d" % [before, main.held_lamps, moves0, main.moves_left]

## 排查用：这一档的几条规矩在游戏里的样子对不对，给 drive 的步骤文件用（tools/playtest/steps_rules.txt）。
## stage 是 "play"（正在玩）或者 "over"（出结算了，多查"再守这一关"那个按钮）
func debug_rules_check(stage: String) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or main.ruleset == null: return "RESULT 规矩自检：没过，不在游戏里"
	var r: Ruleset = main.ruleset
	var bad: Array[String] = []
	var good: Array[String] = []
	# 风向：有这条规矩的档，每一关都有风，旗子露面，顺风比逆风跳得远；没有的档什么都不该有
	if r.wind:
		if main.wind_dir == Vector2i.ZERO: bad.append("有风向的规矩，可这一关没有风")
		if main.rule_hud == null or not main.rule_hud.has_wind(): bad.append("旗子没露面")
		elif main.rule_hud.wind_name() == "": bad.append("旗子露面了，可旁边没写风的名字")
		if main.wind_dir != Vector2i.ZERO:
			var here := Vector2(main.character.global_position.x, main.character.global_position.z)
			var down: float = main.reach_toward(here, here + Vector2(main.wind_dir) * main.grid.tile_size.x)
			var up: float = main.reach_toward(here, here - Vector2(main.wind_dir) * main.grid.tile_size.x)
			if down <= up + 0.05: bad.append("顺风能跳 %.2f 格、逆风能跳 %.2f 格，风没起作用" % [down, up])
			else: good.append("顺风 %.2f 格、逆风 %.2f 格" % [down, up])
	else:
		if main.wind_dir != Vector2i.ZERO: bad.append("没有风向的规矩，却有风")
		if main.rule_hud != null and main.rule_hud.has_wind(): bad.append("没有风向的规矩，旗子却露面了")
	# 夜巡：有这条规矩的档，这一关载入完了蜡烛就该点着；没有的档不该烧
	if r.night_watch:
		# 出了结算蜡烛就灭了，所以"该点着"只在玩的时侯查
		if stage == "play" and main.level_ready and not main.night_on: bad.append("有夜巡的规矩，蜡烛没点着")
		if main.rule_hud == null or not main.rule_hud.has_night(): bad.append("蜡烛没露面")
		if main.level_ready: good.append("蜡烛还剩 %.1f 秒" % main.night_left)
	else:
		if main.night_on: bad.append("没有夜巡的规矩，蜡烛却在烧")
		if main.rule_hud != null and main.rule_hud.has_night(): bad.append("没有夜巡的规矩，蜡烛却露面了")
	# 手里的灯：头顶的标签和数对得上
	var want := "灯 ×%d" % main.held_lamps if main.held_lamps > 0 else ""
	var got: String = main.character.held_label.text if main.character.held_label != null else ""
	# 玩的时侯手里还没放过灯：该和这一档给的一样多
	if stage == "play" and main.held_lamps != r.hold_lamps: bad.append("开局手里该有 %d 盏灯，现在是 %d 盏" % [r.hold_lamps, main.held_lamps])
	if got != want: bad.append("头顶的标签写着「%s」，该是「%s」" % [got, want])
	good.append("第 %d 关，步数 %d（上限 %d）" % [main.current_level_index + 1, main.moves_left, main.max_moves_left])
	# 结算面板上的"再守这一关"。面板还没出来的时侯没什么可查的（没有夜巡的档，这一步还打着呢）
	if stage == "over" and not main.final_score_control.visible:
		good.append("结算面板还没出来，重来按钮没查")
	elif stage == "over":
		var retry: Node = main.final_score_control.buttons_container.get_node_or_null("RetryLevelButton")
		if retry == null: bad.append("结算面板上没有「再守这一关」这个按钮的节点")
		else:
			var want_text := ""
			if r.retry_level: want_text = "再守这一关"
			if retry.visible != (want_text != ""): bad.append("「再守这一关」%s，这一档%s" % ["露面了" if retry.visible else "没露面", "该能重来" if want_text != "" else "不该能重来"])
			elif retry.visible and retry.text != want_text: bad.append("「再守这一关」上写的是「%s」，该是「%s」" % [retry.text, want_text])
			else:
				good.append("重来按钮：" + (retry.text if retry.visible else "没有（这一档不能重来）"))
				if main.over_note.visible and main.over_note.text == "": bad.append("结算面板标题下的小字是空的")
	# 右上角那一行（旗子、蜡烛、更鼓）压没压着别的
	for problem in debug_hud_problems(): bad.append(problem)
	if not bad.is_empty(): return "RESULT 规矩自检：没过，%s" % "；".join(bad)
	return "RESULT 规矩自检：通过（%s；%s）" % [r.title, "；".join(good)]

## 右上角那一行规矩（RuleHud.row_rect）有没有压着别的：连击的那一行、分数、关卡名、提示条、棋盘的格子。
## 返回压着了的几条（一条都没有就是空的）。连击和提示条按它们最多能占到的地方算，现在没收鱼、没弹提示也算占着
func debug_hud_problems() -> PackedStringArray:
	var out: PackedStringArray = []
	var main := get_node_or_null("/root/Main")
	if main == null or main.rule_hud == null: return out
	var row: Rect2 = main.rule_hud.row_rect()
	if row.size.x <= 0.0: return out
	row.position += main.rule_hud.global_position
	var vp: Vector2 = main.get_viewport().get_visible_rect().size
	if row.position.x < 0.0 or row.end.x > vp.x or row.end.y > vp.y:
		out.append("右上角那一行超出画面了（%s，画面 %d×%d）" % [str(row), int(vp.x), int(vp.y)])
	var combo: Control = main.combo_control
	if combo != null:
		var taken: Rect2 = combo.get_global_rect()
		var units: Control = combo.get_node_or_null("UnitContainer")
		if units != null: taken = taken.merge(units.get_global_rect())
		if taken.intersects(row): out.append("右上角那一行（%s）压着连击的那一行（%s）" % [str(row), str(taken)])
	var score: Control = main.get_node_or_null("CanvasLayer/Control/Control")
	if score != null and score.get_global_rect().intersects(row): out.append("右上角那一行（%s）压着分数（%s）" % [str(row), str(score.get_global_rect())])
	var name_rect: Rect2 = main.level_label.get_global_rect()
	if row.position.y < name_rect.end.y + 8.0: out.append("右上角那一行（%s）压着关卡名（%s）" % [str(row), str(name_rect)])
	if main.tutorial != null and main.tutorial.hint_label != null:
		var hint_rect: Rect2 = main.tutorial.hint_label.get_global_rect()
		if hint_rect.intersects(row): out.append("右上角那一行（%s）压着提示条（%s）" % [str(row), str(hint_rect)])
	# 棋盘：每一格顶面的四个角落在画面上的哪儿（格子的高点就是它的原点那么高）。镜头会跟着主角左右挪，所以查的是现在的样子
	var cam: Camera3D = main.camera_3d
	var half: Vector2 = main.grid.tile_size * 0.5
	var pad := row.grow(6.0)
	var corners: Array[Vector3] = [Vector3(-half.x, 0.1, -half.y), Vector3(half.x, 0.1, -half.y), Vector3(half.x, 0.1, half.y), Vector3(-half.x, 0.1, half.y)]
	var hit := 0
	for tile in main.grid.tiles.values():
		var c: Vector3 = tile.global_position
		for corner in corners:
			if pad.has_point(cam.unproject_position(c + corner)):
				hit += 1
				break
	if hit > 0: out.append("右上角那一行（%s）压着棋盘（有 %d 格的顶角落在这一行里）" % [str(row), hit])
	return out

## 量具：右上角那一行离棋盘的格子还有几像素。镜头跟着主角左右挪，挪到左头、正中、右头各量一遍，报最小的那个数，
## 顺带说是哪一格的哪个角。量的是格子现在的高度（架高的灰格比别的格子高）。量完镜头放回原处。
## 这一行的宽窄看露面的有哪几样，所以简单和中等（只有更鼓）、困难（更鼓、旗子）、非常困难（三样）各量一遍；
## 这一关不带更鼓就只量旗子、蜡烛那两种。哪一档跑都一样，跑一档就够。挑这一行的位置用，不在回归里
func debug_hud_clearance() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null or main.rule_hud == null: return "not in game"
	var has_drum: bool = main.drum_total > 0.0
	var combos: Array = [["简单、中等", has_drum, false, false], ["困难", has_drum, true, false], ["非常困难", has_drum, true, true]]
	var cam: Camera3D = main.camera_3d
	var was: float = cam.global_position.x
	var half: Vector2 = main.grid.tile_size * 0.5
	var corners: Array[Vector3] = [Vector3(-half.x, 0.1, -half.y), Vector3(half.x, 0.1, -half.y), Vector3(half.x, 0.1, half.y), Vector3(-half.x, 0.1, half.y)]
	var out: Array[String] = []
	var worst := 1e9
	var where := ""
	for combo in combos:
		var row: Rect2 = main.rule_hud.row_rect(combo[1], combo[2], combo[3])
		if row.size.x <= 0.0: continue
		row.position += main.rule_hud.global_position
		var best := 1e9
		var found := ""
		for shift in [-main.camera_slack, 0.0, main.camera_slack]:
			cam.global_position.x = shift
			cam.force_update_transform()
			for tile in main.grid.tiles.values():
				var c: Vector3 = tile.global_position
				var cell: Vector2 = main.grid.world_to_grid_position(c)
				for corner in corners:
					var p: Vector2 = cam.unproject_position(c + corner)
					var nearest := Vector2(clampf(p.x, row.position.x, row.end.x), clampf(p.y, row.position.y, row.end.y))
					var dist := p.distance_to(nearest)
					if dist < best:
						best = dist
						found = "格子 (%.1f, %.1f) 高 %.1f 的一个角落在 (%.0f, %.0f)，镜头在 %.1f" % [cell.x, cell.y, c.y, p.x, p.y, shift]
		out.append("%s：这一行 x %.0f 到 %.0f、y %.0f 到 %.0f，离最近的格子角 %.0f 像素" % [combo[0], row.position.x, row.end.x, row.position.y, row.end.y, best])
		if best < worst:
			worst = best
			where = "%s的时侯%s" % [combo[0], found]
	cam.global_position.x = was
	cam.force_update_transform()
	return "CLEARANCE 第 %d 关（%s）：%s。离得最近的是：%s" % [main.current_level_index + 1, "带更鼓" if has_drum else "不带更鼓", "；".join(out), where]

## 给 drive 的步骤文件用：RESULT 一行，压着了列出是哪几条
func debug_hud_check() -> String:
	var problems := debug_hud_problems()
	if problems.is_empty(): return "RESULT 右上角那一行：没压着别的"
	return "RESULT 右上角那一行：没过，%s" % "；".join(problems)

## 画面正下方那个技能按钮（方框、技能图标、水车开了时侯的叉）多大。expect 写 "宽,高"，比它小就报没过。
## 关卡里那一层抽成 scenes/hud.tscn 的那一回（2026-11-30）它被放进容器里、又没给最小尺寸，缩成了充能点那么大的一点，
## 方框和图标跟着没了；充能点和「空格」是圆点和文字还看得见，所以三天没人发现
func debug_skill_button_check(expect = "94,94") -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var want := str(expect).split(",")
	var w := float(want[0]) if want.size() > 0 else 94.0
	var h := float(want[1]) if want.size() > 1 else 94.0
	var r: Rect2 = main.active_control.get_global_rect()
	if r.size.x < w or r.size.y < h:
		return "RESULT 技能按钮：没过，只有 %.0f×%.0f（该不小于 %.0f×%.0f）" % [r.size.x, r.size.y, w, h]
	return "RESULT 技能按钮：通过（%.0f×%.0f）" % [r.size.x, r.size.y]

## 技能按钮底下那行按键提示跟着设备换没有：接着手柄（调试遥控让按接着算也一样）是 [A]，没接是 [空格]。给 drive 的步骤文件用，结论给 RESULT
func debug_skill_label_check(pad: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if pad >= 0: debug_pad_cursor(pad)
	main.active_control.update()
	var want := "[A]" if has_pad() else "[空格]"
	var got: String = main.active_control.space_label.text
	if got != want:
		return "RESULT 技能按键提示：没过，写着 %s（该是 %s）" % [got, want]
	return "RESULT 技能按键提示：通过（%s）" % got

## 排查用：往 (x, y) 那一格放一盏手里的灯（格子坐标，debug_deal 画出来的那张字符画用的是同一套坐标）
func debug_place(x: int, y: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var t: Tile = main.tile_at_cell(Vector2i(x, y))
	if t == null: return "没有 (%d, %d) 这一格" % [x, y]
	if not main.place_lamp_on(t): return "RESULT 放灯：没放成，%s" % debug_rules_state()
	return "RESULT 放灯：放到了 (%d, %d)，%s" % [x, y, debug_rules_state()]

func _autoplay_level_start(main: Node, label: String) -> void:
	_auto_route_i = 0
	_auto_n = 0
	_auto_bad_seen = ""
	_auto_idle = 0.0
	_auto_serial = main.level_serial
	_auto_rec_pending = true
	# 这一关的记录（风、收几盏、带着几步进来）等载入完了再写：load_level 一开始就把 level_serial 加了，
	# 这时风还没刮出来、灯还没摆，写下来的会是上一关的

func _autoplay_step(delta: float) -> void:
	if _auto_mode == 0: return
	var main := get_node_or_null("/root/Main")
	if main == null or not is_instance_valid(main.character) or main.tutorial == null: return
	if main.final_score_control.visible:
		var done: bool = main.final_score_control.completed.visible and not main.is_endless()
		_autoplay_finish("completed" if done else "game over")
		return
	if main.tutorial.card_open() or main.character.is_jumping: return
	if main.grid.tiles.is_empty(): return
	if main.level_serial != _auto_serial:
		_autoplay_level_start(main, main.level_label.text)
		_auto_wait = 0.2 if _auto_eager else 1.5
		_auto_t0 = main.get_time()
		_auto_waited = false
		return
	if main.current_level_index + 1 > _auto_max_level and _auto_max_level != 999:
		_autoplay_finish("reached level limit %d" % _auto_max_level)
		return
	_auto_wait -= delta
	if _auto_wait > 0.0: return
	# 这一关还在载入（灯一件一件往下落，要一秒多；机器忙的时侯更久）：等它载入完再动手。
	# 不等的话，机器人会在灯只摆了一半的时侯就跳出去捡，之后照着路线走就对不上了
	if not main.level_ready:
		if not _auto_waited:
			_auto_waited = true
			print("AUTOPLAY_WAIT level %d：换关后 %.1f 秒灯还没摆完（已经摆上 %d 件），等这一关载入完" % [
				main.current_level_index + 1, main.get_time() - _auto_t0, _placed_count(main)])
		_auto_wait = 0.1
		return
	if _auto_t0 > 0.0:
		print("AUTOPLAY_LOAD level %d：换关后 %.1f 秒机器人动手%s" % [
			main.current_level_index + 1, main.get_time() - _auto_t0, "（灯摆得慢，等过它）" if _auto_waited else ""])
		_auto_t0 = 0.0
		_auto_waited = false
	if _auto_rec_pending:
		_auto_rec_pending = false
		_auto_report.levels.append({"level": main.current_level_index + 1, "name": main.level_label.text, "missteps": [], "score0": main.score,
			"wind": str(main.wind_dir), "moves0": main.moves_left, "lamps": main.fish_before_end_portal})
	# 每一步之前查一遍棋盘上的登记对不对（捞网挪过灯以后最容易出错）
	var bad := _board_check(main)
	if bad != "" and bad != _auto_bad_seen:
		_auto_bad_seen = bad
		_auto_report["board_bad"] = int(_auto_report.get("board_bad", 0)) + 1
		print("AUTOPLAY_BOARD_BAD level %d 第 %d 步之后：%s" % [main.current_level_index + 1, _auto_n, bad])
	_auto_wait = _auto_pace
	var tile: Tile = null
	var route_tile := false
	if _auto_mode == 1 and not main.current_deal.is_empty():
		var route: Array = _follow_line(main)
		var authored: bool = main.current_deal.has("authored")
		# 路线上还有东西的下一格就是下一跳（被水车卷走的灯那一格跳过去不踩）；
		# 谜题关照着解法一格一格走（空格、走过的格子也踩）。道具的效果还在演的时侯（捞网）等它演完
		while _auto_route_i < route.size():
			var t: Tile = main.tile_at_cell(route[_auto_route_i])
			if t != null and authored and _is_skill_step(main, _auto_route_i):
				# 解法里这一项是放技能：真按玩家那一套放（按技能 → 选目标 → 确认）。这一拍只放技能，下一拍接着跳
				_auto_route_i += 1
				var why := _use_skill_at(main, t)
				if why != "":
					_auto_broken += 1
					_auto_report.broken = _auto_broken
					print("AUTOPLAY_BROKEN level %d 解法第 %d 项放技能没放成：%s | 人在 %s，连击 %.0f，步数 %d" % [
						main.current_level_index + 1, _auto_route_i, why, main.to_cell(main.character.global_position), main.combo, main.moves_left])
				_auto_wait = _auto_pace
				return
			if t != null and (authored or t.object != null):
				tile = t
				break
			_auto_route_i += 1
		if tile != null and authored and main.item_busy:
			tile = null
			_auto_wait = 0.3
			return
		if tile != null:
			route_tile = true
			_auto_route_i += 1
			_end_aim(main)                       # 钓叟收灯、守夜人点灯只挑了一下：先收了"选目标"，再跳（见 _end_aim）
			if not tile.is_available:
				# 引擎说这一跳跳不到：摆棋的模型和引擎对不上了，记下来，改用贪心走法接着走
				_auto_broken += 1
				_auto_report.broken = _auto_broken
				print("AUTOPLAY_BROKEN level %d step %d tile %s combo %.0f moves %d | 人在 %s，%s | %s" % [
					main.current_level_index + 1, _auto_route_i, route[_auto_route_i - 1], main.combo, main.moves_left,
					main.to_cell(main.character.global_position), "正在跳" if main.character.is_jumping else "站着", _why_not(main, tile)])
				tile = null
	if tile == null:
		var sim := _live_sim(main)
		sim.bot = _auto_bot
		var placed := sim.placed
		var cell := sim.next_move()
		# 机器人放了一盏手里的灯（见 BoardSim._best_placement）：照它挑的那一格在真棋盘上放。放灯不算跳，这一拍只放灯
		if sim.placed != placed:
			var t: Tile = main.tile_at_cell(sim.last_placed)
			if t != null and main.place_lamp_on(t):
				_auto_placed += 1
				_auto_report["placed"] = _auto_placed
				if _auto_trace:
					print("AUTOPLAY_PLACE level %d 第 %d 步之后 放灯 %s | 人在 %s，手里还剩 %d 盏，步数 %d" % [
						main.current_level_index + 1, _auto_n, sim.last_placed, main.to_cell(main.character.global_position), main.held_lamps, main.moves_left])
			else:
				print("AUTOPLAY_PLACE_FAILED level %d：%s | %s" % [main.current_level_index + 1, sim.last_placed, debug_rules_state()])
			_auto_wait = _auto_pace
			return
		if cell != sim.pos: tile = main.tile_at_cell(cell)
		if tile != null and not tile.is_available:
			# 贪心挑了一格引擎说跳不到的：模型和引擎对不上了。记下来，这一拍不跳（机器人不能跳到人跳不到的格子）
			_auto_broken += 1
			_auto_report.broken = _auto_broken
			print("AUTOPLAY_BROKEN level %d 第 %d 步之后 贪心想跳 %s，引擎说跳不到 | %s" % [main.current_level_index + 1, _auto_n, cell, _why_not(main, tile)])
			tile = null
	var levels: Array = _auto_report.levels
	if tile == null:
		_auto_idle += 1.0
		if _auto_idle >= 12.0:
			_autoplay_finish("stuck: 没处可去，剩下的灯它够不着（人还能在空格子上跳到步数用完）")
			return
		_auto_wait = 1.0          # 没处可去：多半是在等脆格长回来
		return
	_auto_idle = 0.0
	var from: Vector2i = main.to_cell(main.character.global_position)
	var to: Vector2i = main.to_cell(tile.global_position)
	main.character.move_to(tile)
	if main.character.target_tile != tile:
		# 没起跳（被同一拍的别的输入抢了先，或者步数不够）：路线上的这一步不算走过，下一拍重来
		if route_tile: _auto_route_i -= 1
		_auto_wait = 0.2
		return
	_auto_n += 1
	if _auto_trace:
		print("AUTOPLAY_STEP level %d 第 %d 步 %s %s → %s combo %d moves %d" % [
			main.current_level_index + 1, _auto_n, "路线" if route_tile else "贪心", from, to, main.combo, main.moves_left])
	if levels.size() > 0:
		var rec: Dictionary = levels[levels.size() - 1]
		if int(rec.missteps.size()) == 0 or int(rec.missteps.back()) != main.level_missteps:
			rec.missteps.append(main.level_missteps)

## 棋盘上现在摆着几件东西（灯和道具，不算水车）
func _placed_count(main: Node) -> int:
	var n := 0
	for t in main.grid.tiles.values():
		if t.object != null and t.object is Fish and not t.object.is_portal: n += 1
	return n

## 这一格现在为什么跳不到（"照着路线走却跳不到"的记录里带上，省得再猜）
func _why_not(main: Node, tile: Tile) -> String:
	var why: Array[String] = []
	if not tile.is_landable(): why.append("这一格落不上去" if tile.is_blocked() else "这一格碎了")
	if tile.object != null and not tile.object.is_available(): why.append("上面的东西还不能捡")
	if tile == main.character.target_tile: why.append("人就站在这一格")
	var here := Vector2(main.character.global_position.x, main.character.global_position.z)
	var there := Vector2(tile.global_position.x, tile.global_position.z)
	why.append("离 %.2f 格、朝这个方向能跳 %.2f 格" % [there.distance_to(here) / main.grid.tile_size.x, main.reach_toward(here, there)])
	if main.moves_left <= 0 and not main.step_is_free(tile): why.append("没步数了")
	return "；".join(why)

func _autoplay_finish(why: String) -> void:
	var main := get_node_or_null("/root/Main")
	_auto_mode = 0
	_auto_report["result"] = why
	if main != null:
		_auto_report["score"] = main.score
		_auto_report["reached"] = main.current_level_index + 1
		_auto_report["retries"] = main.level_retries
	_auto_report["night_left"] = snappedf(main.night_left, 0.1) if main.night_on else -1.0
	print("AUTOPLAY_RESULT " + JSON.stringify(_auto_report))

## 把现在的局面整理成 BoardSim 认的样子（贪心机器人靠它想下一跳）。棋盘上每样东西都按它真有的效果认（_kind_of）
func _live_sim(main: Node) -> BoardSim:
	var sim := BoardSim.new()
	var board: Dictionary = main.current_board()
	sim.cells = {}
	for cell in board.cells:
		var t: Tile = main.tile_at_cell(cell)
		sim.cells[cell] = board.cells[cell]
		# 碎着的脆格落不了脚（长回来了下一拍自然就又能落脚了；谜题关里断了不长回的一直是碎的）
		if t != null and t.is_broken(): sim.broken[cell] = true
	var level: LevelResource = main.current_level
	if level != null and not level.brittle_regrows: sim.crumble_stays_broken = true
	sim.portal = board.portal
	sim.pos = board.start
	sim.rp = main.deal_options(1).reach
	sim.moves = main.moves_left
	sim.combo = float(main.combo)
	sim.shoe = main.level_reach_bonus
	sim.dash = main.temporary_mov_distance
	sim.shields = main.shields
	sim.keep_combo = main.keep_combo
	sim.need = main.fish_before_end_portal
	sim.got = main.current_fish_count
	sim.portal_free = main.ruleset != null and main.ruleset.portal_free
	sim.spawns_lamps = not main.lamps_dealt()
	# 几条规矩：手里的灯、风向、步数上限（蒸笼、食盒加步数不超过它）
	sim.held = main.held_lamps
	sim.hold_cost = main.ruleset.hold_cost if main.ruleset != null else 1
	# 角色：每点连击多跳多远（小鼓手 0.14，别人 0.2）从真游戏的参数里取，别用模型自己的默认值；
	# 技能：谜题关里落在玩家挑的格子上，是解法的一部分（见 _skill_of）。充能数、这一关能放几回也照真游戏的
	sim.per_combo = sim.rp.per
	var ch: CharacterResource = Game.selected_character
	if level != null and level.puzzle and ch != null:
		sim.skill = _skill_of(ch, level)
		sim.skill_cost = maxi(ch.active_cooldown, 1)
		sim.skill_charges = main.active_control.charges_control.charges
		sim.skill_limit = level.skill_limit
		if sim.skill == BoardSim.SKILL_PEDLAR:
			sim.skill_item = BoardGen.MAP_THINGS[level.pedlar_item]      # 货郎：担子里是关卡定的那一件
		if sim.skill == BoardSim.SKILL_NET:
			sim.net_pulls = maxi(int(ch.value), 1)                      # 渔娘：一回撒网挪几回（角色文件里的 value）
		if sim.skill == BoardSim.SKILL_CANE or sim.skill == BoardSim.SKILL_LIGHT:
			sim.skill_picks_total = maxi(int(ch.value), 1)              # 钓叟收灯、守夜人点灯：一回挑几下（角色文件里的 value = 2）
			if main.aiming != Main.Aim.NONE: sim.skill_picks_left = main.aim_left   # 正选到一半：还剩几下没挑
	sim.wind = main.wind_dir
	sim.wind_bonus = main.ruleset.wind_bonus if main.ruleset != null else 0.0
	sim.wind_penalty = main.ruleset.wind_penalty if main.ruleset != null else 0.0
	sim.max_moves = main.max_moves_left
	# 关卡的规矩"追影"：机器人也看得见影子，不往它身上撞（BoardSim._avoid_shadow）。时间是真棋盘上的
	sim.shadow_pace = main.shadow_pace
	sim.shadow_delay = main.shadow_delay
	sim.shadow_path = main.shadow_path
	sim.shadow_at = main.shadow_at
	sim.think = _auto_pace
	sim.now = main.shadow_clock
	var last: Tile = main.grid.get_tile(main.grid.world_to_grid_position(main.character.last_position))
	sim.back = main.to_cell(last.global_position) if last else Vector2i(-99, -99)
	for cell in board.cells:
		var t: Tile = main.tile_at_cell(cell)
		if t == null or t.object == null: continue
		var fish: Fish = t.object as Fish
		if fish == null or fish.is_portal or fish.resource == null: continue
		sim.things[cell] = _kind_of(fish)
		# 自己放下去的灯在游戏里不加连击（handle_loot），模型里也得这样：不然机器人会以为自己收了它连击更高、跳得更远
		if main._placed.has(t): sim.placed_cells[cell] = true
	return sim

## 这位角色的技能在 BoardSim 里是哪一种（scripts/board_sim.gd 的 SKILL_*）。小鼓手、货郎都是"开担"（SpawnUpgrade）：
## 小鼓手的担子里只有莲蓬，货郎的担子里是什么由关卡定（LevelResource.pedlar_item），关卡没定模型里就当没有技能
func _skill_of(ch: CharacterResource, level: LevelResource) -> int:
	match ch.active_effect:
		CharacterResource.ActiveEffect.SpawnFishes: return BoardSim.SKILL_LIGHT
		CharacterResource.ActiveEffect.TemporaryMovementIncrease: return BoardSim.SKILL_POLE
		CharacterResource.ActiveEffect.AttractFishes: return BoardSim.SKILL_NET
		CharacterResource.ActiveEffect.LootFishesForMaxMoves: return BoardSim.SKILL_CANE
		CharacterResource.ActiveEffect.SpawnUpgrade:
			# 开担：担子里有东西的是小鼓手（只有莲蓬），空的才是货郎（谜题关里由关卡指定）
			if not ch.spawned_upgrades.is_empty():
				return BoardSim.SKILL_LOTUS if ch.spawned_upgrades[0].effect == ObjectResource.ObjectEffect.GainCombo else BoardSim.SKILL_NONE
			if not BoardGen.MAP_THINGS.has(level.pedlar_item): return BoardSim.SKILL_NONE
			return BoardSim.SKILL_PEDLAR
	return BoardSim.SKILL_NONE

## 解法里第 i 项是不是放技能。谜题关的解法里，放技能的那一项记的是目标格（LevelResource.skill_steps 是它们的下标）；
## 小鼓手、守夜人、货郎放完人没动，下一项才是跳过去；船家少年一篙到底，人就在放的那一刻飞到了目标格
func _is_skill_step(main: Node, i: int) -> bool:
	var d: Dictionary = main.current_deal
	return d.has("authored") and d.has("skill_steps") and d.skill_steps.has(i)

## 真按玩家那一套放技能，落在 t 上：按技能 → 进"选目标" → 光标挪到这一格 → 确认（取消不消耗充能那条另见 debug_skill）。
## 不挑格子的技能没有目标这一步。放不成返回原因，放成了返回 ""
func _use_skill_at(main: Node, t: Tile) -> String:
	if not main.can_use_skill(): return "技能现在放不了（菜单开着，或者新手卡片开着）"
	if not main.active_control.is_charged: return "技能没充满"
	main.trigger_active_effect()                                  # 钓叟收灯、守夜人点灯一回挑两下：第二下的时候已经进了"选目标"，这一下什么都不做
	if main.aiming == Main.Aim.NONE: return ""                   # 不挑格子的技能：按下就放了
	if t == null or not main.aim_list.has(t):
		main.aim_cancel()
		return "这一格不在能选的格子里（能选 %d 格）" % main.aim_list.size()
	main.aim_index = main.aim_list.find(t)
	main.update_tiles_color()
	main.aim_confirm()
	return ""

## 排查用：在谜题关里放技能，目标写字符画的坐标（和 debug_puzzle_hop 同一套坐标）。
##   x、y 给 -1：只按一下技能，停在"选目标"上（看光标落在哪、能选几格），不放
##   x、y 给 -2：按一下技能进"选目标"，再取消（充能不该少）
## 放以前先按离线的规矩算一遍放完的局面（_pz_predict），隔一秒用 debug_puzzle_check match 和真游戏比
func debug_skill(x, y) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var level: LevelResource = main.current_level
	if level == null or not level.puzzle: return "RESULT 技能：这一关不是谜题关"
	_pz_before = _live_sim(main)
	_pz_predict = null
	if int(float(str(x))) == -1 or int(float(str(y))) == -2:
		main.trigger_active_effect()
		if int(float(str(y))) == -2:
			var n: int = main.aim_list.size()
			main.aim_cancel()
			return "OK 按了技能又取消：选目标的格子 %d 个，充能 %d/%d，连击 %.0f" % [n, main.active_control.charges_control.charges,
				main.active_control.charges_control.max_charges, main.combo]
		if main.aiming == Main.Aim.NONE: return "RESULT 技能：按了没进选目标（技能没充满，或者这一位不挑格子），充能 %d" % main.active_control.charges_control.charges
		var first: Tile = main.aim_list[main.aim_index]
		return "OK 进了选目标：能选 %d 格，光标在 %s；充能 %d/%d" % [main.aim_list.size(), _pz_name(main, main.to_cell(first.global_position)),
			main.active_control.charges_control.charges, main.active_control.charges_control.max_charges]
	var t: Tile = main.tile_at_cell(_pz_cell(main, int(float(str(x))), int(float(str(y)))))
	if t == null: return "没有 (%s, %s) 这一格" % [str(x), str(y)]
	_pz_predict = _live_sim(main)
	_pz_predict.shadow_pace = 0.0            # 影子和更鼓按真时间走，离线这儿不算
	_pz_predict.drum = 0.0
	var cell: Vector2i = main.to_cell(t.global_position)
	if not _pz_predict.use_skill(cell):
		_pz_predict = null
		return "RESULT 技能：离线的规矩算着放不到 (%s, %s)（充能 %d/%d，连击 %.0f）" % [str(x), str(y), _pz_before.skill_charges,
			_pz_before.skill_cost, _pz_before.combo]
	var why := _use_skill_at(main, t)
	if why != "":
		_pz_predict = null
		return "RESULT 技能：真游戏里没放成：%s" % why
	# 解法里下一条就是这一格上的放技能：接着照解法走要从它后面一项起（跳到这一格上那一项还在后头）
	var line: Array = _follow_line(main)
	_route_sync(main)
	for i in range(_hop_route_i, line.size()):
		if _is_skill_step(main, i) and main.tile_at_cell(line[i]) == t:
			_hop_route_i = i + 1
			break
	return "OK 技能放到了 (%s, %s)；离线算的放完以后：连击 %.0f，步数 %d，充能 %d，收到 %d/%d 盏" % [str(x), str(y), _pz_predict.combo,
		_pz_predict.moves, _pz_predict.skill_charges, _pz_predict.got, _pz_predict.need]

## 小鼓手放技能那几步对不对（tools/playtest/steps_skill_ikk.txt）。expect 用逗号隔开：
##   aim     能选几格,光标在第几格（字符画坐标）,连击    按了技能停在"选目标"上：模式是技能、只选一格、充能和连击都没动
##   cancel  不用给                                  取消以后：不在选目标上了，充能一格没少
##   used    第几格,连击,充能                        放完：那一格上是一枚莲蓬，连击清零了，充能空了，人没动
##   stuck   连击,充能                               步数 0、眼前只有要花步数的空格、鼓是满的：没结算，还能靠莲蓬接上路
##   noway   不用给                                  鼓是空的：接不上路，这就要结算了
func debug_skill_check(stage: String, expect = "") -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 技能（%s）：没过，不在游戏里" % stage
	expect = str(expect)
	var bad: Array[String] = []
	var good: Array[String] = []
	var cc = main.active_control.charges_control
	match stage:
		"aim":
			var p := expect.split(",")
			if main.aiming != Main.Aim.SKILL: bad.append("该停在选目标上（技能），现在是 %d" % main.aiming)
			if main.aim_left != 1: bad.append("该只选一格，现在是 %d 格" % main.aim_left)
			if main.aim_list.size() != int(p[0]): bad.append("能选的格子该是 %s 个，现在是 %d 个" % [p[0], main.aim_list.size()])
			if not main.aim_list.is_empty() and p.size() > 2:
				var here: Vector2i = main.to_cell(main.aim_list[main.aim_index].global_position)
				if _pz_name(main, here) != "(%s,%s)" % [p[1], p[2]]: bad.append("光标该在 (%s,%s)，在 %s" % [p[1], p[2], _pz_name(main, here)])
			if cc.charges != cc.max_charges: bad.append("选着的时侯充能不该动：现在 %d/%d" % [cc.charges, cc.max_charges])
			if p.size() > 3 and main.combo != float(p[3]): bad.append("选着的时侯连击不该动：该是 %s，现在 %.0f" % [p[3], main.combo])
			if bad.is_empty(): good.append("按了技能停在选目标上：能选 %d 格，光标在 (%s,%s)，充能 %d/%d 没动" % [main.aim_list.size(), p[1], p[2], cc.charges, cc.max_charges])
		"cancel":
			if main.aiming != Main.Aim.NONE: bad.append("取消了还停在选目标上")
			if cc.charges != cc.max_charges: bad.append("取消不该消耗充能：现在 %d/%d" % [cc.charges, cc.max_charges])
			if bad.is_empty(): good.append("取消：充能 %d/%d 一格没少" % [cc.charges, cc.max_charges])
		"used":
			var p := expect.split(",")
			var t: Tile = main.tile_at_cell(_pz_cell(main, int(p[0]), int(p[1])))
			if main.aiming != Main.Aim.NONE: bad.append("放完了还停在选目标上")
			if t == null: bad.append("没有 (%s,%s) 这一格" % [p[0], p[1]])
			else:
				# 该落在那格上的是什么：小鼓手是莲蓬，货郎是这一关担子里的那一件
				var want: int = BoardGen.Thing.LOTUS if not Game.selected_character.spawned_upgrades.is_empty() \
					else BoardGen.MAP_THINGS.get(main.current_level.pedlar_item, BoardGen.Thing.BOX)
				if t.object == null or not (t.object is Fish) or _kind_of(t.object) != want:
					bad.append("(%s,%s) 上该是 %d 号东西（现在是 %s）" % [p[0], p[1], want,
						"空的" if t.object == null else str(_kind_of(t.object))])
			if main.combo != float(p[2]): bad.append("放完连击该清到 %s，现在 %.0f" % [p[2], main.combo])
			if cc.charges != int(p[3]): bad.append("放完充能该是 %s，现在 %d" % [p[3], cc.charges])
			if bad.is_empty(): good.append("%s放到了 (%s,%s)：连击 %.0f，充能 %d/%d" % ["莲蓬" if not Game.selected_character.spawned_upgrades.is_empty() else "担里的东西",
				p[0], p[1], main.combo, cc.charges, cc.max_charges])
		"stuck":
			var p := expect.split(",")
			if main.final_score_control.visible: bad.append("结算面板出来了")
			if main.moves_left != 0: bad.append("步数该是 0，现在是 %d" % main.moves_left)
			if main.grid.has_available_tile(): bad.append("该一块能跳的格子都没有（空格都要花步），现在有" )
			if cc.charges != cc.max_charges: bad.append("鼓该是满的，现在 %d/%d" % [cc.charges, cc.max_charges])
			if not main._skill_way_out(): bad.append("_skill_way_out 说接不上路")
			if p.size() > 1 and main.combo != float(p[1]): bad.append("连击该是 %s，现在 %.0f" % [p[1], main.combo])
			if bad.is_empty(): good.append("步数 0、一块能跳的格子都没有、鼓满着：没结算")
		"pole":
			# 船家少年：一篙到底人跟着飞。查落在哪一格、落地以后的连击、充能
			var p := expect.split(",")
			if main.aiming != Main.Aim.NONE: bad.append("放完了还停在选目标上")
			# 人站在哪一格：看脚底下那一块（跳到半路 global_position 还在两格之间）；坐标是字符画的，不是棋盘的
			var here: Vector2i = main.to_cell(main.character.target_tile.global_position)
			if _pz_name(main, here) != "(%s,%s)" % [p[0], p[1]]: bad.append("人该落在 (%s,%s)，在 %s" % [p[0], p[1], _pz_name(main, here)])
			if main.combo != float(p[2]): bad.append("落地连击该是 %s，现在 %.0f" % [p[2], main.combo])
			if cc.charges != int(p[3]): bad.append("放完充能该是 %s，现在 %d" % [p[3], cc.charges])
			if bad.is_empty(): good.append("一篙落在 (%s,%s)：连击 %.0f，充能 %d/%d" % [p[0], p[1], main.combo, cc.charges, cc.max_charges])
		"noway":
			if main._skill_way_out(): bad.append("鼓是空的，_skill_way_out 却说接得上路")
			elif not main._end_if_stuck(): bad.append("走不动了却没结算")
			elif not main.final_score_control.visible: bad.append("结算了，面板没出来")
			else: good.append("鼓是空的：走不动了，结算面板出来了")
		_:
			bad.append("不认识这一步 %s（aim、cancel、used、pole、stuck、noway）" % stage)
	if not bad.is_empty(): return "RESULT 技能（%s）：没过，%s" % [stage, "；".join(bad)]
	return "RESULT 技能（%s）：通过（%s）" % [stage, "；".join(good)]

func _kind_of(fish: Fish) -> int:
	if fish.is_fish:
		return BoardGen.Thing.BIG if fish.resource.score > 1.0 else BoardGen.Thing.LAMP
	match fish.resource.effect:
		ObjectResource.ObjectEffect.TemporaryMoveDistance: return BoardGen.Thing.UMBRELLA
		ObjectResource.ObjectEffect.KeepCombo, ObjectResource.ObjectEffect.ReachUp: return BoardGen.Thing.SHOE
		ObjectResource.ObjectEffect.GainCombo: return BoardGen.Thing.LOTUS
		ObjectResource.ObjectEffect.Shield: return BoardGen.Thing.HAT
		ObjectResource.ObjectEffect.AddMoves: return BoardGen.Thing.BOX
		ObjectResource.ObjectEffect.CollectNear: return BoardGen.Thing.WHEEL
		ObjectResource.ObjectEffect.CollectFarestFishes: return BoardGen.Thing.CANE
		ObjectResource.ObjectEffect.AttractFishes: return BoardGen.Thing.NET
		ObjectResource.ObjectEffect.OpenWalls: return BoardGen.Thing.COIN
		ObjectResource.ObjectEffect.RegainMovesLeft: return BoardSim.HEART     # 蒸笼：步数 +1
	return BoardGen.Thing.COIN

# ================================================================ 谜题关：道具的效果在真棋盘上对不对
## 给 drive 的步骤文件用（tools/playtest/steps_puzzles.txt）。坐标都是字符画的（列、行），这儿换成棋盘上的格子。
##   call pad_adapter.gd debug_puzzle_check start              这一关摆得对不对：画了几件棋盘上就有几件、步数按关卡给、水车要几盏
##   call pad_adapter.gd debug_puzzle_mark                     记下现在的连击、步数、盾
##   call pad_adapter.gd debug_puzzle_check hat                踩了空格以后盾少了一个，连击、步数都没因为踩空少（斗笠）。
##                                                                记下以后到踩空以前又踩着收的灯照算：一盏连击 +1、不花步
##   call pad_adapter.gd debug_puzzle_check shoe 2             踩了 2 下空格以后连击没因为踩空少，步数正好少 2（草鞋）
##   call pad_adapter.gd debug_puzzle_check at 11,0            主角站在字符画的这一格上（纸伞跳过了水面）
##   call pad_adapter.gd debug_puzzle_check oneway 4,0|5,0     这几块脆格碎了，等了以后也没长回来
##   call pad_adapter.gd debug_puzzle_check wheel 5            水车卷过：收到 5 盏
##   call pad_adapter.gd debug_puzzle_scene coin_post       在第 10 关（有障碍的图）上摆一个试铜钱的小局面：coin、coin_post
##   call pad_adapter.gd debug_puzzle_hop 3 1                  主角跳到这一格。跳以前先按离线的规矩（BoardSim，求解器用的那一套）
##                                                                算出"落了这一步以后"的局面记下来
##   call pad_adapter.gd debug_puzzle_check match              落地以后（等它演完）比对：棋盘上每格的东西、连击、步数、盾、墙开没开，
##                                                                真游戏和离线算的一样才对。不一样就是两边的规矩走岔了

var _pz_mark := {}
var _pz_predict: BoardSim = null
var _pz_before: BoardSim = null

func _pz_shift(main: Node) -> Vector2i:
	return main._map_shift(main.current_level, main.current_board())

func _pz_cell(main: Node, x: int, y: int) -> Vector2i:
	return Vector2i(x, y) + _pz_shift(main)

## 棋盘上的格子坐标写回字符画的（打印用）
func _pz_name(main: Node, c: Vector2i) -> String:
	var m := c - _pz_shift(main)
	return "(%d,%d)" % [m.x, m.y]

## 排查用：字符画的坐标换到棋盘上对不对、画的东西摆上了没有
func debug_puzzle_cells() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	if main.current_level == null or not main.level_ready: return "这一关正在换（棋盘拆了），没什么可看的"
	var board: Dictionary = main.current_board()
	var shift: Vector2i = main._map_shift(main.current_level, board)
	var drawn := BoardGen.parse_map(main.current_level.map)
	var fishes: Array[String] = []
	for n in main.get_children():
		if n is Fish: fishes.append(str(main.to_cell(n.global_position)))
	var with_object: Array[String] = []
	for t in main.grid.tiles.values():
		if t.object != null: with_object.append(str(main.to_cell(t.global_position)))
	var where: Array[String] = []
	for c in drawn.things:
		var cell: Vector2i = c + shift
		where.append("%s→%s%s" % [str(c), str(cell), "" if main.tile_at_cell(cell) != null else "（没有这一格）"])
	return "第 %d 关 puzzle=%s：棋盘坐标的起点 %s，要挪 %s；棋盘 %d 格；画了 %d 件：%s；场上的灯/道具节点 %d 个，在 %s；格子上登记着东西的 %d 个，在 %s" % [
		main.current_level_index + 1, str(main.current_level.puzzle), str(board.start), str(shift), main.grid.tiles.size(),
		drawn.things.size(), " ".join(where), fishes.size(), " ".join(fishes), with_object.size(), " ".join(with_object)]

## 把一样东西摆到字符画的某一格上。字母同 BoardGen.MAP_THINGS（o 灯、U 纸伞……），T 是木桩上的灯（格子得是障碍）
func debug_puzzle_place(letter: String, x: int, y: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var kind: int = BoardGen.MAP_THINGS.get(letter, BoardGen.Thing.LAMP)
	var t: Tile = main.tile_at_cell(_pz_cell(main, x, y))
	if t == null: return "没有 (%d, %d) 这一格" % [x, y]
	if t.object != null: return "(%d, %d) 上已经有东西了" % [x, y]
	if letter == "T" and not t.is_blocked(): return "(%d, %d) 不是障碍，摆不成木桩上的灯" % [x, y]
	var res: ObjectResource = main._thing_resources.get(kind)
	if res == null: return "不认识 %s" % letter
	main._place_thing(t, res, null)
	main.update_tiles_color()
	return "OK 把 %s 摆到了 (%d, %d)" % [letter, x, y]

## 把主角放到字符画的某一格上（不跳，直接站过去）
func debug_puzzle_stand(x: int, y: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var t: Tile = main.tile_at_cell(_pz_cell(main, x, y))
	if t == null: return "没有 (%d, %d) 这一格" % [x, y]
	main.character.set_tile(t)
	main.update_tiles_color()
	return "OK 主角站到了 (%d, %d)" % [x, y]

## 摆一个试铜钱的小局面：先把棋盘上的东西全清掉，主角站到 (16,2)，连击、盾清零，步数给满。
## 要在有障碍的图上用（第 10 关 堡墙：离主角两格以内，(13,2)、(14,2)、(14,3) 是障碍，(13,3) 在两格以外）。
## 钓竿、捞网不现摆局面，各在它自己那一关上照解法走到道具跟前、跳上去验（tools/playtest/steps_puzzles.txt）
func debug_puzzle_scene(scene: String) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var portal: Node3D = main.end_portal_instance
	var cleared := 0
	for t in main.grid.tiles.values():
		if t.object == null or t.object == portal or not is_instance_valid(t.object): continue
		t.object.queue_free()
		t.object = null
		cleared += 1
	main.reset_combo()
	main.shields = 0
	main.keep_combo = false
	main.item_busy = false
	main.moves_left = main.max_moves_left
	main.update_moves_left()
	debug_puzzle_stand(16, 2)
	var said: Array[String] = []
	match scene:
		"coin":
			said.append(debug_puzzle_place("C", 15, 2))
		"coin_post":                 # 搁着灯的桩不动：铜钱只开空着的障碍
			said.append(debug_puzzle_place("T", 14, 3))
			said.append(debug_puzzle_place("C", 15, 2))
		_:
			return "不认识的小局面 %s（coin、coin_post）" % scene
	main.update_tiles_color()
	return "OK 小局面 %s：清掉了 %d 件东西，主角在 (16,2)，步数 %d；%s" % [scene, cleared, main.moves_left, "；".join(said)]

## 记下现在的连击、步数、盾（给 debug_puzzle_check hat / shoe 比）
func debug_puzzle_mark() -> String:
	return debug_puzzle_check("mark")

## 主角跳到字符画的某一格上。跳以前先按离线的规矩算出落地以后的局面（_pz_predict）。
## 跳的正好是解法里的下一格时，接着用 debug_twist 4 往下跳就从它后面一格起
func debug_puzzle_hop(x: int, y: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	var t: Tile = main.tile_at_cell(_pz_cell(main, x, y))
	if t == null: return "没有 (%d, %d) 这一格" % [x, y]
	if main.character.is_jumping: return "busy: still jumping"
	_end_aim(main)                           # 钓叟收灯、守夜人点灯只挑了一下：先收了"选目标"，再跳
	var cell: Vector2i = main.to_cell(t.global_position)
	_pz_before = _live_sim(main)
	_pz_predict = _live_sim(main)
	_pz_predict.shadow_pace = 0.0            # 影子和更鼓按真时间走，离线这儿不算
	_pz_predict.drum = 0.0
	_pz_predict.land(cell)
	var line: Array = _follow_line(main)
	_route_sync(main)
	for i in range(_hop_route_i, line.size()):
		if _is_skill_step(main, i): continue                 # 放技能那一项记的也是这一格，可它不是"跳过去"（debug_skill 已经用掉它了）
		if main.tile_at_cell(line[i]) == t:
			_hop_route_i = i + 1
			break
	main.character.move_to(t)
	return "OK 跳向 (%d, %d)；离线算的落地以后：连击 %.0f，步数 %d，盾 %d，收到 %d/%d 盏" % [x, y, _pz_predict.combo, _pz_predict.moves,
		_pz_predict.shields, _pz_predict.got, _pz_predict.need]

func _pz_brief(main: Node) -> String:
	return "第 %d 关，主角在 %s，连击 %.0f，步数 %d，盾 %d，草鞋 %s，收到 %d/%d 盏" % [main.current_level_index + 1,
		main.to_cell(main.character.target_tile.global_position), main.combo, main.moves_left, main.shields, "穿着" if main.keep_combo else "没穿",
		main.current_fish_count, main.fish_before_end_portal]

func debug_puzzle_state() -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	return _pz_brief(main)

## 给"不动脑必输"的检查用（tools/playtest/puzzle_bots_v100.sh）：收起结算面板、清掉"没守住"，从第 n 关从头开始
func debug_puzzle_restart(n: int) -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "not in game"
	main.final_score_control.set_visible(false)
	main.twist_failed = false
	main.level_retries = 0
	return debug_goto_level(n)

## 真游戏里落地以后的局面和离线算的（debug_puzzle_hop）比一比
func _pz_match(main: Node) -> Array[String]:
	var bad: Array[String] = []
	if _pz_predict == null or _pz_before == null:
		bad.append("还没用 debug_puzzle_hop 跳过")
		return bad
	if main.character.is_jumping: bad.append("主角还在跳，等落了地再比")
	if main.item_busy: bad.append("道具的效果还在演，等它演完再比")
	var live := _live_sim(main)
	for c in _pz_predict.things:
		if not live.things.has(c): bad.append("%s 离线算着还有东西，真游戏里没了" % _pz_name(main, c))
		elif live.things[c] != _pz_predict.things[c]: bad.append("%s 上真游戏是 %d 号、离线是 %d 号" % [_pz_name(main, c), live.things[c], _pz_predict.things[c]])
	for c in live.things:
		if not _pz_predict.things.has(c): bad.append("%s 真游戏里有东西，离线算着没有" % _pz_name(main, c))
	if live.combo != _pz_predict.combo: bad.append("连击：真游戏 %.0f，离线 %.0f" % [live.combo, _pz_predict.combo])
	if live.moves != _pz_predict.moves: bad.append("步数：真游戏 %d，离线 %d" % [live.moves, _pz_predict.moves])
	if live.shields != _pz_predict.shields: bad.append("盾：真游戏 %d，离线 %d" % [live.shields, _pz_predict.shields])
	if live.keep_combo != _pz_predict.keep_combo: bad.append("草鞋：真游戏 %s，离线 %s" % ["穿着" if live.keep_combo else "没穿", "穿着" if _pz_predict.keep_combo else "没穿"])
	if live.got != _pz_predict.got: bad.append("收到：真游戏 %d 盏，离线 %d 盏" % [live.got, _pz_predict.got])
	if live.skill_charges != _pz_predict.skill_charges: bad.append("技能充能：真游戏 %d，离线 %d" % [live.skill_charges, _pz_predict.skill_charges])
	for c in _pz_predict.cells:
		if live.cells.get(c, -99) != _pz_predict.cells[c]:
			bad.append("格子 %s：真游戏是 %d 号格子，离线是 %d 号" % [_pz_name(main, c), live.cells.get(c, -99), _pz_predict.cells[c]])
	return bad

## 这一步离线算着发生了什么（打出来给人看）：收走、挪动了哪些灯，开了哪几块墙
func _pz_what(main: Node) -> String:
	var parts: Array[String] = []
	var gone: Array[String] = []        # 原来那格上的灯没了
	var arrived: Array[String] = []     # 别的格子上多出来的灯
	for c in _pz_before.things:
		if BoardGen.LAMP_THINGS.has(_pz_before.things[c]) and not _pz_predict.things.has(c): gone.append(_pz_name(main, c))
	for c in _pz_predict.things:
		if BoardGen.LAMP_THINGS.has(_pz_predict.things[c]) and not _pz_before.things.has(c): arrived.append(_pz_name(main, c))
	if not arrived.is_empty(): parts.append("灯挪到了 %s" % "、".join(arrived))
	if not gone.is_empty() and arrived.is_empty(): parts.append("收走了 %s" % "、".join(gone))
	if not _pz_predict.opened.is_empty():
		var opened: Array[String] = []
		for c in _pz_predict.opened: opened.append(_pz_name(main, c))
		parts.append("开了墙 %s" % "、".join(opened))
	return "；".join(parts) if not parts.is_empty() else "什么都没变"

func debug_puzzle_check(stage: String, expect = "") -> String:
	var main := get_node_or_null("/root/Main")
	if main == null: return "RESULT 谜题关（%s）：没过，不在游戏里" % stage
	var level: LevelResource = main.current_level
	expect = str(expect)                       # 遥控传进来的数字会变成 int，统一成字
	var bad: Array[String] = []
	var good: Array[String] = []
	match stage:
		"start":
			if level == null or not level.puzzle:
				bad.append("这一关不是谜题关")
			else:
				var drawn := BoardGen.parse_map(level.map)
				var on_board := 0
				for t in main.grid.tiles.values():
					if t.object != null and is_instance_valid(t.object) and t.object != main.end_portal_instance: on_board += 1
				if on_board != drawn.things.size(): bad.append("字符画上画了 %d 件东西，棋盘上是 %d 件" % [drawn.things.size(), on_board])
				var want: int = maxi(level.max_moves_left + mini(main.ruleset.moves_add, 2), 1)
				if main.moves_left != want or main.max_moves_left != want: bad.append("步数该按关卡给 %d，现在是 %d（上限 %d）" % [want, main.moves_left, main.max_moves_left])
				var lamps := 0
				for c in drawn.things:
					if BoardGen.LAMP_THINGS.has(drawn.things[c]): lamps += 1
				if main.fish_before_end_portal != lamps: bad.append("水车该收 %d 盏，现在是 %d 盏" % [lamps, main.fish_before_end_portal])
				# 谜题关不带手里的灯（它放在空格上连击不断，会把道具的锁顶掉）
				if main.held_lamps != 0: bad.append("谜题关不该带手里的灯，现在有 %d 盏" % main.held_lamps)
				# 风向：有风向这条规矩的档照关卡定的刮；没有这条规矩的档必须是零。留着一个风向的话，顺风逆风的加减会悄悄生效
				# （reach_toward 只看风向是不是零），离线求解器却按无风算。2026-11-28 简单、中等档的谜题关就这么多跳过半格
				var want_wind: Vector2i = level.wind if (main.ruleset != null and main.ruleset.wind) else Vector2i.ZERO
				if main.wind_dir != want_wind:
					bad.append("风向该是 %s，现在是 %s（这一档%s风向这条规矩）" % [str(want_wind), str(main.wind_dir), "有" if want_wind != Vector2i.ZERO else "没有"])
				var broken_tiles := 0
				for t in main.grid.tiles.values():
					if t.tile_type == Tile.TileType.CRUMBLE and t.regrows != level.brittle_regrows: broken_tiles += 1
				if broken_tiles > 0: bad.append("有 %d 块脆格长不长回设反了（这一关%s）" % [broken_tiles, "该长回来" if level.brittle_regrows else "不该长回来"])
				good.append("画了 %d 件（灯 %d 盏），步数 %d，脆格%s" % [drawn.things.size(), lamps, main.moves_left, "长了回来" if level.brittle_regrows else "断了不长回"])
		"mark":
			_pz_mark = {"combo": main.combo, "moves": main.moves_left, "shields": main.shields, "fish": main.current_fish_count}
			return "OK 记下了：" + _pz_brief(main)
		"hat", "shoe":
			# 记下以后到踩空以前，路上又踩着收的灯照算（一盏连击 +1、不花步）：要比的是踩空有没有把连击清掉、把步扣了
			var spent := int(float(expect)) if expect != "" else 0          # shoe：踩了几下空格
			if _pz_mark.is_empty(): bad.append("还没记（先调 debug_puzzle_mark）")
			else:
				var was := float(_pz_mark.combo)
				var gained: int = main.current_fish_count - int(_pz_mark.fish)
				var moves_now := int(_pz_mark.moves) - spent
				if stage == "hat":
					if main.shields != int(_pz_mark.shields) - 1: bad.append("盾该少一个：%d → %d" % [int(_pz_mark.shields), main.shields])
				elif not main.keep_combo: bad.append("没穿上草鞋")
				if main.combo != was + gained:
					bad.append("踩了 %d 下空格连击掉了：记下时 %.0f，后来又收了 %d 盏，该是 %.0f，现在是 %.0f" % [spent, was, gained, was + gained, main.combo])
				if main.moves_left != moves_now: bad.append("踩了 %d 下空格步数该是 %d，现在是 %d" % [spent, moves_now, main.moves_left])
				if main.combo == was + gained and main.moves_left == moves_now:
					good.append("%s：踩了 %d 下空格，连击 %.0f（记下时 %.0f，后来又收了 %d 盏），步数 %d" % ["斗笠挡了一下" if stage == "hat" else "草鞋", spent, main.combo, was, gained, main.moves_left])
		"at":
			if expect == "": bad.append("没说该站在哪一格")
			else:
				var p := expect.split(",")
				var want: Vector2i = _pz_cell(main, int(p[0]), int(p[1]))
				var here: Vector2i = main.to_cell(main.character.target_tile.global_position)
				if here != want: bad.append("主角该在 %s，在 %s" % [expect, _pz_name(main, here)])
				else: good.append("主角站在 %s" % expect)
		"oneway":
			if expect == "": bad.append("没说是哪几格")
			else:
				for item in expect.split("|"):
					var p := item.split(",")
					var t: Tile = main.tile_at_cell(_pz_cell(main, int(p[0]), int(p[1])))
					if t == null: bad.append("没有 %s 这一格" % item)
					elif not t.is_broken(): bad.append("%s 没碎" % item)
					elif t.is_landable(): bad.append("%s 碎了却还能落上去" % item)
					elif t.regrows: bad.append("%s 还会长回来（这一关不该长）" % item)
					else: good.append("%s 碎了，没长回来" % item)
		"wheel":
			var want := int(float(expect)) if expect != "" else -1
			if main.current_fish_count != want: bad.append("水车卷过以后该收到 %d 盏，现在是 %d 盏" % [want, main.current_fish_count])
			else: good.append("水车卷过：收到 %d 盏" % main.current_fish_count)
			if main.item_busy: bad.append("效果还在演")
		"match":
			bad = _pz_match(main)
			if bad.is_empty(): good.append("和离线算的一模一样：%s" % _pz_what(main))
	if not bad.is_empty(): return "RESULT 谜题关（%s）：没过，%s" % [stage, "；".join(bad)]
	return "RESULT 谜题关（%s）：通过（%s）" % [stage, "；".join(good)]

# ================================================================ 录像 / 开场动画
## 把画面按真实时间存下来（每秒 fps 张），事后拼成视频看。按时间而不按帧数：游戏刚启动的那一两秒帧率不满 60，
## 按帧数存的话拼出来的视频开头会比真实的慢
##   call pad_adapter.gd debug_record 4 20 opening      录 4 秒、每秒 20 张，存成 <目录>/opening_0000.jpg …
##   环境变量 SW_REC 是存的目录（默认 /tmp/sw_rec）；SW_AUTOREC="秒数,每秒几张,名字" 设了的话，游戏一启动就自动开始录（录的是真正的开机画面）
##   SW_REC_FMT 选存成什么：jpg（默认）是 JPG；png 是无损的 PNG（暗色的画面存 JPG 会偏色，要给人看的片子用这个）；
##   both 是同一帧两种都存（量 JPG 偏多少用）。存 PNG 每帧要二三十毫秒，录出来的帧会稀一点（按真实时间存，时间不会错）
##   call pad_adapter.gd debug_opening 1               在标题页上立刻重播一遍开场动画（1 到 3 是 A、B、D；不给或者给 0 就按设置里的来）
var _rec_left := 0.0
var _rec_fps := 20.0
var _rec_acc := 0.0
var _rec_name := "rec"
var _rec_frame := 0
var _rec_dir := "/tmp/sw_rec"
var _rec_fmt := "jpg"

func _record_boot() -> void:
	if OS.get_environment("SW_REC") != "": _rec_dir = OS.get_environment("SW_REC")
	var spec := OS.get_environment("SW_AUTOREC")
	if spec == "": return
	var parts := spec.split(",")
	debug_record(float(parts[0]), float(parts[1]) if parts.size() > 1 else 20.0, parts[2] if parts.size() > 2 else "boot")

## 参数不写类型：遥控传过来的数会先被认成整数或浮点数，写成带类型的参数有的传得进来、有的传不进来（见 debug_night）
func debug_record(seconds, fps = 20.0, name = "rec") -> String:
	if OS.get_environment("SW_REC") != "": _rec_dir = OS.get_environment("SW_REC")
	DirAccess.make_dir_recursive_absolute(_rec_dir)
	_rec_left = float(str(seconds))
	_rec_fps = maxf(float(str(fps)), 1.0)
	_rec_name = str(name)
	_rec_acc = 1.0          # 第一帧马上存
	_rec_frame = 0
	print("RECORD_START %d %s" % [Time.get_ticks_usec(), _rec_fps])      # 录换关的过渡时，按这一行和 TRANSITION_BEGIN 对齐
	return "recording %.1f s at %.0f frames/s to %s/%s_*.jpg" % [_rec_left, _rec_fps, _rec_dir, _rec_name]

func _record_tick(delta: float) -> void:
	if _rec_left <= 0.0: return
	_rec_left -= delta
	_rec_acc += delta
	if _rec_acc < 1.0 / _rec_fps: return
	_rec_acc = fmod(_rec_acc, 1.0 / _rec_fps)
	var img := get_viewport().get_texture().get_image()
	_rec_fmt = OS.get_environment("SW_REC_FMT") if OS.get_environment("SW_REC_FMT") != "" else "jpg"
	var base := "%s/%s_%04d" % [_rec_dir, _rec_name, _rec_frame]
	if _rec_fmt == "png" or _rec_fmt == "both": img.save_png(base + ".png")
	if _rec_fmt != "png": img.save_jpg(base + ".jpg", 0.88)
	_rec_frame += 1
	if _rec_left <= 0.0: print("RECORD_DONE %s %d %d" % [_rec_name, _rec_frame, Time.get_ticks_usec()])      # 最后一个数是录完的时刻：拼片子的按它算实际的帧率

func debug_opening(which: int = 0) -> String:
	var scene := get_tree().current_scene
	if scene == null: return "no current scene"
	for old in scene.get_children():
		if old is Opening:
			old._skip()
			break
	# 标题页场景的根节点就是 TitleControl（见 scene_manager 里同样的说明）
	var tc := scene as TitleControl
	if tc == null: return "not on the title screen"
	# 遥控的参数只能是整数：1 起按 Opening.NAMES 的顺序（现在是 A、B、D），0 是设置里的那一个
	var ids: Array = Opening.NAMES.keys()
	if which > 0 and which > ids.size(): return "没有第 %d 个开场（一共 %d 个）" % [which, ids.size()]
	var id: String = Game.opening if which <= 0 else str(ids[which - 1])
	if not Opening.NAMES.has(id): return "no such opening '%s'" % id
	var opening := Opening.new()
	scene.add_child(opening)
	opening.play(id, tc)
	return "opening %s (%s) playing" % [id, Opening.NAMES[id]]
