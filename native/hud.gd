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
var feedback: Label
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
	_label("V0.2     •     LAN      /      " + Room.Info.BUILD, 655, 14, GREY)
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
		if room.server:
			var ips := _label("房间 IP    " + ("  /  ".join(ip_list) if ip_list else "请检查网络"), 264, 15, GREY)
			ips.size = Vector2(334, 32)
			ips.clip_text = true
			ips.tooltip_text = ips.text
			ips.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			_label("已连接    " + address.text, 264, 16, GREY)
		_label("点击选择你控制的一侧", 321, 17)
		for s in [1, 2]:
			var pick := "我 · " if s == side else ("队友 · " if s == other else "")
			var btn := _button(pick + ROLE[s], 360, room.act.bind("seat", 0 if side == s else s), s == side, 44 + (s-1)*171, 159)
			btn.disabled = other == s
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
		_label("即将进入百米试验道", 468, 19)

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
	_bar(Vector2(28,26),Vector2(575,88),Color("0a1c23eb"))
	_bar(Vector2(28,26),Vector2(6,88),COLORS[side])
	_label("林间百米     /     我的" + ROLE[side], 35, 17, COLORS[side], 52)
	stats = _label("",62,24,WHITE,52)
	meter = _bar(Vector2(28,114),Vector2(0,5),ORANGE)
	_button("离开房间",26,room.leave,false,1100,151)
	_bar(Vector2(355,593),Vector2(570,104),Color("081c23e8"))
	cue = _label("",606,23,COLORS[side],378)
	feedback = _label("",652,16,GREY,378)

func _process(_delta: float) -> void:
	if not running or room.sample.is_empty():
		return
	var f := room.sample
	var leg := room.seats[room.local_index()]-1
	var m: float = maxf(0, f.meters)
	var section: String = ["平路","+5%","+10%","坡顶","−8%","落差台","","平路"][Room.Bike.Course.section(m)]
	stats.text = "%4.1f km/h     %3d rpm     %3d / 100 m     %s" % [f.speed*3.6,f.rpm,m,section]
	meter.size.x = minf(575,5.75*m)
	if f.done:
		cue.text = "到达终点！   左腿 %d 次    右腿 %d 次" % f.valid
		feedback.text = "退出房间后可重新建房挑战。"
		return
	var tip := "等队友踩下" if f.leg != leg else "轮到你 · 按住空格或右扳机"
	if f.pending == leg:
		tip = "继续按住 · 即将换脚"
	elif f.active == leg:
		tip = "正在发力 · 踩到底再松开" if room.pressed[room.local_index()] else "已松开 · 等待换脚"
	elif room.pressed[room.local_index()]:
		tip = "松开，准备下一脚"
	cue.text = tip if hints else "有效踩踏    %d 次" % f.valid[leg]
	feedback.text = (f.result[leg] if hints else "提示关闭") + "     /     H 提示    F3 接地    右键转动视角"
