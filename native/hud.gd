extends CanvasLayer

const Room = preload("res://session.gd")
const ORANGE := Color("ff712d")
const WHITE := Color("f5faf7")
const GREY := Color("aec4c5")
const DARK := Color("0a1c23")
const ROLE := ["未选择", "左腿", "右腿"]
const COLORS := [WHITE, Color("43dfed"), Color("ffbf4d")]
var room: Room
var address := LineEdit.new()
var content := Control.new()
var ip_list := PackedStringArray()
var hints := true
var bg := ColorRect.new()
var stripe := ColorRect.new()
var running := false
var stats: Label
var cue: Label
var net_status: Label
var feedback: Label
var route: Label
var controls: Label
const CourseMap = preload("res://course_map.gd")
var minimap: CourseMap
var meter: ColorRect
var logo := TextureRect.new()

func setup(session: Room) -> void:
	room = session
	bg.color = Color("081c23f7")
	bg.size = Vector2(418, 720)
	add_child(bg)
	stripe.size = Vector2(4, 720)
	stripe.position.x = 418
	stripe.color = ORANGE
	add_child(stripe)
	logo.texture = preload("res://wordmark.svg")
	logo.position = Vector2(44, 65)
	logo.scale = Vector2(0.56, 0.56)
	add_child(logo)
	add_child(content)
	address.placeholder_text = "房主的局域网 IP"
	address.position = Vector2(44, 406)
	address.size = Vector2(330, 54)
	address.max_length = 45
	address.add_theme_font_size_override("font_size", 19)
	address.add_theme_stylebox_override("normal", _style(Color("20353c")))
	address.add_theme_stylebox_override("focus", _style(Color("30464d")))
	address.text_submitted.connect(func(_t: String): _join())
	add_child(address)
	for ip in IP.get_local_addresses():
		if "." in ip and ":" not in ip and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			ip_list.append(ip)
	room.changed.connect(refresh)
	refresh()

func _style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	return style

func _label(title: String, y: int, size: int, tint := WHITE, x := 44) -> Label:
	var item := Label.new()
	item.position = Vector2(x, y)
	item.text = title
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", tint)
	content.add_child(item)
	return item

func _button(title: String, y: int, action: Callable, main := false, x := 44, width := 330) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.position = Vector2(x, y)
	btn.size = Vector2(width, 54)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 20)
	for key: String in ["normal", "hover", "pressed", "disabled"]:
		var color := ORANGE if main else Color("253f48")
		if key == "hover":
			color = color.lightened(0.17)
		elif key == "pressed":
			color = color.darkened(0.18)
		elif key == "disabled":
			color = Color("162e36")
		btn.add_theme_stylebox_override(key, _style(color))
		var label_color := DARK if main else WHITE
		btn.add_theme_color_override("font_color" if key == "normal" else "font_" + key + "_color",
			Color("74898e") if key == "disabled" else label_color)
	btn.pressed.connect(action)
	content.add_child(btn)
	return btn

func _join() -> void:
	address.release_focus()
	room.join(address.text.strip_edges())

func refresh() -> void:
	if running and room.state == Room.State.RUNNING:
		return
	running = room.state == Room.State.RUNNING
	bg.visible = not running
	stripe.visible = not running
	logo.visible = not running
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	if running:
		_dashboard()
		return
	var home := room.state == Room.State.HOME
	address.visible = home
	_label("双人协作    /    林间试车场", 158, 19, GREY)
	_label("V0.4     •     LAN      /      " + Room.Info.BUILD, 655, 14, GREY)
	_label("右键拖动旋转视角    ·    滚轮缩放", 682, 14, GREY)
	if home:
		_label("局域网联机", 228, 27)
		_button("创建房间    →", 292, room.host, true)
		_label("或加入队友的房间", 370, 16, GREY)
		_button("加入房间", 475, _join)
		var note := _label(room.notice if room.notice else "两台电脑连接同一局域网，使用相同构建。", 553, 16, ORANGE if room.notice else GREY)
		note.size.x = 330
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if room.notice and (room.host_retry or room.retry_address):
			var again := _button("重新建房" if room.host_retry else "重新连接", 605, room.retry if room.host_retry else _join)
			again.size.y = 39
		return
	_button("取消连接" if room.state == Room.State.CONNECTING else "离开房间", 568, room.leave)
	if room.state == Room.State.CONNECTING:
		_label("正在连接队友…", 282, 24)
		return
	var me := room.local_index()
	var side := room.seats[me]
	var other := room.seats[1-me]
	if room.state == Room.State.LOBBY:
		_label(("我是房主" if room.server else "我是队员") + ("      2 / 2" if room.guest else "      1 / 2"), 222, 24)
		var mode: String = ["关闭","标准","入门"][room.assist]
		_label("辅助 · "+mode+("   B 切换" if room.server else ""),291,15,ORANGE)
		if room.server:
			var ips := _label("房间 IP    " + ("  /  ".join(ip_list) if ip_list else "请检查网络"), 264, 15, GREY)
			ips.size = Vector2(334, 32)
			ips.clip_text = true
			ips.tooltip_text = ips.text
			ips.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			_label("已连接    " + address.text, 264, 16, GREY)
		_label("已暂停 · 原腿保留，请重新准备" if room.paused else "点击选择你控制的一侧", 321, 17)
		for s in [1, 2]:
			var pick := "我 · " if s == side else ("队友 · " if s == other else "")
			var btn := _button(pick + ROLE[s], 360, room.act.bind("seat", 0 if side == s else s), s == side, 44 + (s-1)*171, 159)
			btn.disabled = room.paused or other == s
			if side == s:
				btn.add_theme_stylebox_override("normal", _style(COLORS[s]))
		var status := "队友已准备" if room.ready_flags[1-me] else "等待队友准备"
		if not room.guest:
			status = "等待队友加入…" if not room.notice else room.notice
		_label(status, 434, 16, GREY)
		_button("取消准备" if room.ready_flags[me] else "准备", 489, room.act.bind("ready", int(not room.ready_flags[me])), true).disabled = not room.guest or side == 0
	else:
		_label("我控制" + ROLE[side], 241, 30, COLORS[side])
		_label("队友控制" + ROLE[other], 289, 18, COLORS[other])
		_label(str(room.countdown), 344, 80, ORANGE)
		_label("即将进入八字训练场", 468, 19)

func _bar(pos: Vector2, size: Vector2, tint: Color) -> ColorRect:
	var item := ColorRect.new()
	item.position = pos
	item.size = size
	item.color = tint
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(item)
	return item

func _dashboard() -> void:
	var side := room.seats[room.local_index()]
	_bar(Vector2(28,26),Vector2(557,112),Color("0a1c23eb"))
	_bar(Vector2(28,26),Vector2(6,88),COLORS[side])
	_label("松岭训练场     /     我的" + ROLE[side], 35, 17, COLORS[side], 52)
	stats = _label("",62,24,WHITE,52)
	route = _label("",99,17,GREY,52)
	meter = _bar(Vector2(28,138),Vector2(0,5),ORANGE)
	_bar(Vector2(28,143),Vector2(557,35),Color("091923d9"))
	net_status = _label("",148,15,WHITE,52)
	minimap = CourseMap.new()
	minimap.position = Vector2(1007,99)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(minimap)
	_button("离开房间",26,room.leave,false,1100,151)
	_bar(Vector2(306,575),Vector2(668,125),Color("081c23e8"))
	cue = _label("",585,22,COLORS[side],328)
	feedback = _label("",628,16,WHITE,328)
	controls = _label("",661,15,GREY,328)

func _process(_delta: float) -> void:
	if not running or room.sample.is_empty():
		return
	var f := room.sample
	minimap.visible = f.gate < 24 and hints
	minimap.frame = f
	minimap.queue_redraw()
	var leg := room.seats[room.local_index()]-1
	var waiting: bool = f.ack[room.local_index()] < room.local_seq
	var key := "按下" if room.local_down else "松开"
	net_status.text = "本地 %s   ·   %s     房主确认 %d 次     RTT %d ms" % [key, "传输中" if waiting else "已收到",f.valid[leg],room.clock.rtt]
	var m: float = maxf(0, f.meters)
	var surface: String = ["硬土","碎石","湿木板"][f.surface]
	var section := "左圈  ·  蓝线" if f.gate < 12 else "右圈  ·  橙线"
	if f.gate >= 24:
		section = "直道  ·  注意路沿"
		if m > 29 and m < 56:
			section = "已刹停  ·  松开 S 再起步" if f.wet_stop else "湿木板  ·  S 合力刹停"
		elif m >= 56 and m < 72.5:
			section = "跳台  ·  加速后按住 W"
		elif m >= 72.5 and m < 78:
			section = "松开 W  ·  准备落地"
		elif m >= 78:
			section = "冲向终点"
	stats.text = "%4.1f km/h     %3d rpm     %s    %s" % [f.speed*3.6,f.rpm,surface,"滑移" if f.sliding else ""]
	route.text = "%s    CP %02d    尝试 %d    跌落 %d" % [section,f.cp,f.attempt,f.falls]
	meter.size.x = 557 * (0.5*f.gate/24.0 + (0.5*clampf((m-13)/87,0,1) if f.gate==24 else 0.0))
	controls.text = "%s 压弯    S 制动    W 下压    R 双人复位    H 提示    F3 接地    C 震动%s" % [("A" if leg==0 else "D"), "开" if get_parent().chase.shake else "关"]
	if f.done:
		cue.text = "到达终点！   左腿 %d 次    右腿 %d 次" % f.valid
		feedback.text = "湿木板刹停 %s    跳台落地 %d 次    跌落 %d 次" % ["完成" if f.wet_stop else "未完成",f.jumps,f.falls]
		return
	var tip := "等队友踩下" if f.leg != leg else "轮到你 · 按住空格或右扳机"
	if f.pending == leg:
		tip = "继续按住 · 即将换脚"
	elif f.active == leg:
		tip = "正在发力 · 踩到底再松开" if room.pressed[room.local_index()] else "已松开 · 等待换脚"
	elif room.pressed[room.local_index()]:
		tip = "松开，准备下一脚"
	if not room.local_down and f.leg != leg and room.predict_leg(room.host_time())==leg:
		tip = "即将换脚 · 可以提前按下"
	if f.air:
		tip = "腾空 · 等待轮胎接地"
	elif f.braking:
		tip = "制动中  ·  %d / 2" % f.braking
	elif f.crouching:
		tip = "压车中  ·  %d / 2" % f.crouching
	if f.votes > 0:
		tip = "复位已确认 1 / 2 · 队友请在 5 秒内按 R"
	if f.tick < 120 and f.reason != "start":
		tip = {"resume":"连接恢复","reset":"双方已确认复位","miss":"漏过标记门，请沿箭头绕圈","fall":"摔车 · 已回到检查点"}[f.reason]
	cue.text = tip if hints or f.votes > 0 else "有效踩踏    %d 次" % f.valid[leg]
	feedback.text = (f.result[leg] if hints else "提示关闭") + "     /     标记门 %02d / 24    转把 %+.0f°    倾角 %+.0f°" % [f.gate,rad_to_deg(f.steer),rad_to_deg(f.roll)]
