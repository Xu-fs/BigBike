extends CanvasLayer

const Room = preload("res://session.gd")
const Drill = preload("res://ride/practice_drill.gd")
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
var reservation: Label
var feedback: Label
var route: Label
var controls: Label
var replay: Button
const Navigation = preload("res://menu_navigation.gd")
var pad := false
var leave_button: Button
var leave_until := 0
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
const CourseGate = preload("res://levels/forest_bridge/timber_gate.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Guide = preload("res://levels/route_guide.gd")
const CourseMap = preload("res://course_map.gd")
var minimap: CourseMap
const TurnGuide = preload("res://turn_guide.gd")
var turn_guide: TurnGuide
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
	address.position = Vector2(44, 414)
	address.size = Vector2(330, 54)
	address.max_length = 45
	address.add_theme_font_size_override("font_size", 19)
	address.add_theme_stylebox_override("normal", _style(Color("20353c")))
	address.add_theme_stylebox_override("focus", _outline(Color("30464d")))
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

func _outline(tint: Color) -> StyleBoxFlat:
	var style := _style(tint)
	style.border_color = WHITE
	style.set_border_width_all(3)
	style.set_expand_margin_all(3)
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
	btn.focus_mode = Control.FOCUS_NONE if running else Control.FOCUS_CLICK
	btn.add_theme_stylebox_override("focus", _outline(Color.TRANSPARENT))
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

func show_pad(enabled: bool) -> void:
	if pad == enabled:
		return
	pad = enabled
	if not running:
		refresh()

func _ride_hint(message: String) -> String:
	if not pad:
		return message
	return message.replace(" S", " LT").replace(" W", " A").replace("按 R", "按 Y")

func navigate(event: InputEvent) -> bool:
	var action := Navigation.intent(event)
	if action.is_empty():
		return false
	if running:
		if room.sample.get("done", false):
			if action == "back":
				room.leave()
				return true
			if action == "accept" and room.practice:
				room.repeat_practice()
				return true
		if not room.practice and (action == "start" or (action == "back" and event is InputEventKey)):
			var now := Time.get_ticks_msec()
			if now < leave_until:
				room.leave()
			else:
				leave_until = now + 3000
				leave_button.text = "再次确认退出"
			return true
		return false
	var owner := get_viewport().gui_get_focus_owner()
	if owner == address and event is InputEventKey and action in ["left","right","accept"]:
		return false
	if action == "back":
		if owner == address:
			address.release_focus()
		elif room.practice and room.state == Room.State.COUNTDOWN:
			room.pause_practice()
		elif room.state != Room.State.HOME:
			room.leave()
		return true
	if room.state == Room.State.LOBBY:
		if action == "assist" and room.server:
			room.act("assist", (room.assist+1)%3)
			return true
		if action == "start" and room.practice:
			room.act("ready", 1)
			return true
	if action in ["assist","start"]:
		return false
	var items := Navigation.choices(content, address)
	if action == "accept":
		if owner is Button and items.has(owner):
			owner.pressed.emit()
		elif owner == address:
			_join()
		elif not items.is_empty():
			items[0].grab_focus()
	else:
		Navigation.move(items, owner, action)
	return true

func _practice_menu(side: int) -> void:
	var n := room.drill.mode
	if room.paused:
		_label("已暂停    ·    " + Drill.TITLES[n], 210, 23)
		_label("保留当前位置与选腿，继续后倒数三秒", 266, 16, GREY)
	elif room.route and room.route.route_id == Forest.ID:
		var fast := room.run.trail.preferred_exit == Forest.SHORT
		_button("AI 领骑    ·    " + ("断桥捷径" if fast else "缓坡绕行"),203,_cycle_forest)
		_label("点击切换领骑路线，实际走向由压弯决定",266,16,GREY)
	elif room.route:
		_label("山路全程练习",210,23)
		_label("按领骑提示通过分岔和合流",266,16,GREY)
	else:
		_button("‹", 203, room.cycle_drill.bind(-1), false, 44, 55)
		_button("›", 203, room.cycle_drill.bind(1), false, 319, 55)
		var title := _label("%02d    %s" % [n+1, Drill.TITLES[n]], 214, 21, WHITE, 100)
		title.size.x = 218
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label(_ride_hint(Drill.TASKS[n]), 266, 15, GREY)
	var level: String = ["关闭","标准","入门"][room.assist]
	_label("辅助 · " + level + ("" if room.paused else ("   Y 切换" if pad else "   B 切换")), 296, 15, ORANGE)
	var completed := room.records.completed(side, room.assist)
	if not room.route:
		_label("专项 %d / %d" % [completed, Drill.TITLES.size()-1], 296, 15, COLORS[side], 286)
	var best := room.records.lookup(n, side, room.assist)
	var summary := "选择你的腿位，AI 负责另一侧"
	if room.records.error:
		summary = room.records.error
	elif best:
		summary = "最佳 %.2f 秒    ·    上次 %.2f 秒    ·    %d 次" % [best.best/60.0, best.last/60.0, best.wins]
	_label(summary, 325, 15, WHITE)
	for s in [1, 2]:
		var btn := _button(("我 · " if side == s else "AI · ") + ROLE[s], 360,
			room.act.bind("seat", s), side == s, 44 + (s-1)*171, 159)
		btn.disabled = room.paused and side != s
		if side == s:
			btn.add_theme_stylebox_override("normal", _style(COLORS[s]))
	for i in range(1, 1 if room.route else Drill.TITLES.size()):
		var finished := not room.records.lookup(i, side, room.assist).is_empty()
		_bar(Vector2(44 + (i-1)*84, 467), Vector2(78, 4), COLORS[side] if finished else Color("253f48"))
	var mapping := "空格 踩踏    %s 压弯    S 制动    W 下压" % ("A" if side == 1 else "D")
	_label("RT 踩踏    左摇杆压弯    LT 制动    A 下压" if pad else mapping, 434, 16, GREY)
	_button("继续练习" if room.paused else "开始练习    →", 489, room.act.bind("ready", 1), true)

func refresh() -> void:
	if running and room.state == Room.State.RUNNING:
		return
	var owner := get_viewport().gui_get_focus_owner()
	var previous := owner.position if owner is Button else Vector2(-1, -1)
	_rebuild()
	if not running and previous.x >= 0:
		for item in Navigation.choices(content, address):
			if item.position == previous:
				item.grab_focus()
				break

func _cycle_forest() -> void:
	var trail := room.run.trail
	trail.preferred_exit = &"creek" if trail.preferred_exit == Forest.SHORT else Forest.SHORT
	refresh()

func _switch_map() -> void:
	if room.state != Room.State.HOME:
		return
	var path := "res://main.tscn" if room.route else "res://levels/forest_bridge/forest_bridge.tscn"
	if get_tree().change_scene_to_file(path) != OK:
		room.notice = "地图载入失败"
		refresh()

func _rebuild() -> void:
	reservation = null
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
	_label(("单人练习" if room.practice else "双人协作") + "    /    " + room.layout.title, 158, 19, GREY)
	_label("V0.5.0   •     " + ("离线" if room.practice else "桌面版") + "      /      " + Room.Info.BUILD, 655, 14, GREY)
	_label("方向键选择    A 确认    B 返回" if pad else "方向键选择    Enter 确认    Esc 返回", 682, 14, GREY)
	if home:
		_button("单人练习    ·    AI 队友", 210, room.start_practice)
		_label("局域网联机", 284, 20)
		_button("创建房间    →", 319, room.host, true)
		_label("或加入队友的房间", 384, 16, GREY)
		_button("加入房间", 479, _join)
		var note := _label(room.notice if room.notice else "两台电脑连接同一局域网，使用相同构建。", 553, 16, ORANGE if room.notice else GREY)
		note.size.x = 330
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if room.notice and (room.host_retry or room.retry_address):
			var again := _button("重新建房" if room.host_retry else "重新连接", 605, room.retry if room.host_retry else _join)
			again.size.y = 39
		elif not room.route or room.route.route_id == Forest.ID:
			var title := "切换地图    ·    松岭训练场" if room.route else "切换地图    ·    林间桥"
			_button(title, 599, _switch_map).size.y = 43
		return
	var exit_title := "取消连接" if room.state == Room.State.CONNECTING else "离开房间"
	_button("退出练习" if room.practice else exit_title, 568, room.leave)
	if room.state == Room.State.CONNECTING:
		_label("正在连接队友…", 282, 24)
		return
	var me := room.local_index()
	var side := room.seats[me]
	var other := room.seats[1-me]
	if room.state == Room.State.LOBBY:
		if room.practice:
			_practice_menu(side)
			return
		_label(("我是房主" if room.server else "我是队员") + ("      2 / 2" if room.guest else "      1 / 2"), 222, 24)
		var mode: String = ["关闭","标准","入门"][room.assist]
		var switch_key := "   Y 切换" if pad else "   B 切换"
		_label("辅助 · "+mode+(switch_key if room.server and not room.paused else ""),291,15,ORANGE)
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
		var label := _label(status, 434, 16, GREY)
		if room.paused and room.server and not room.guest:
			reservation = label
		_button("取消准备" if room.ready_flags[me] else "准备", 489, room.act.bind("ready", int(not room.ready_flags[me])), true).disabled = not room.guest or side == 0
	else:
		_label("我控制" + ROLE[side], 241, 30, COLORS[side])
		_label(("AI 控制" if room.practice else "队友控制") + ROLE[other], 289, 18, COLORS[other])
		_label(str(room.countdown), 344, 80, ORANGE)
		_label(Drill.TITLES[room.drill.mode] + "    ·    左脚先踩" if room.practice else "即将进入山路" if room.route else "即将进入八字训练场", 468, 19)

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
	var title: String = Drill.TITLES[room.drill.mode] if room.practice else room.layout.title
	_label(title + "     /     我的" + ROLE[side], 35, 17, COLORS[side], 52)
	stats = _label("",62,24,WHITE,52)
	route = _label("",99,17,GREY,52)
	meter = _bar(Vector2(28,138),Vector2(0,5),ORANGE)
	_bar(Vector2(28,143),Vector2(557,35),Color("091923d9"))
	net_status = _label("",148,15,WHITE,52)
	minimap = CourseMap.new()
	minimap.layout = room.layout
	if room.route:
		minimap.set_route(room.route)
	minimap.position = Vector2(1007,99)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(minimap)
	turn_guide = TurnGuide.new()
	turn_guide.position = Vector2(1007, 263)
	content.add_child(turn_guide)
	leave_until = 0
	leave_button = _button("退出练习" if room.practice else "离开房间",26,room.leave,false,1100,151)
	if room.practice:
		replay = _button("再练一次",26,room.repeat_practice,true,932,151)
		replay.visible = false
	_bar(Vector2(306,575),Vector2(668,125),Color("081c23e8"))
	cue = _label("",585,22,COLORS[side],328)
	feedback = _label("",628,16,WHITE,328)
	controls = _label("",661,15,GREY,328)

func _process(_delta: float) -> void:
	if reservation:
		var seconds := ceili(maxi(0, room.reserve_until - Time.get_ticks_msec()) / 1000.0)
		reservation.text = "等待队友回座 · 剩余 %d 秒" % seconds
	if not running or room.sample.is_empty():
		return
	if leave_until and Time.get_ticks_msec() >= leave_until:
		leave_until = 0
		leave_button.text = "离开房间"
	var f := room.sample
	minimap.visible = f.gate < room.layout.gate_count and hints
	minimap.frame = f
	minimap.queue_redraw()
	var leg := room.seats[room.local_index()]-1
	var turn_drill := room.practice and room.drill.mode == Drill.TURN
	turn_guide.visible = minimap.visible and not f.done and (room.drill.mode == Drill.FULL or turn_drill)
	if turn_guide.visible:
		turn_guide.update_hint(f, room.layout, leg, pad, room.practice, turn_drill, room.assist == 2)
	var waiting: bool = f.ack[room.local_index()] < room.local_seq
	var key := "按下" if room.local_down else "松开"
	net_status.text = "本地 %s   ·   %s     房主确认 %d 次     RTT %d ms" % [key, "传输中" if waiting else "已收到",f.valid[leg],room.clock.rtt]
	if room.practice:
		replay.visible = f.done
		net_status.text = "单人练习    我 %s · 有效 %d 次      AI %s · 有效 %d 次" % [key, f.valid[leg], "踩踏" if f.down[1] else "松开", f.valid[1-leg]]
		if f.done:
			net_status.text = "本轮未通过    ·    个人纪录未改变"
			if room.drill.mode == Drill.FULL or room.drill.passed:
				var record := room.records.lookup(room.drill.mode, leg+1, room.assist)
				net_status.text = room.records.comparison(room.drill.ticks)
				if record and not room.records.error and record.wins > 1:
					net_status.text += "    ·    最佳 %.2f 秒    ·    首次 %.2f 秒" % [record.best / 60.0, record.first / 60.0]
				elif record and not room.records.error:
					net_status.text += "    ·    已保存%s成绩，下次挑战个人最佳" % ROLE[leg+1]
	var m: float = maxf(0, f.meters)
	var surface: String = ["硬土","碎石","湿木板"][f.surface]
	var section := _ride_hint(Guide.section(room.layout, f.gate, m, f.wet_stop))
	if f.has("trail"):
		section = _ride_hint(Guide.trail_hint(f))
	stats.text = "%4.1f km/h     %3d rpm     %s    %s" % [f.speed*3.6,f.rpm,surface,"滑移" if f.sliding else ""]
	route.text = "%s    CP %02d    尝试 %d    跌落 %d" % [section,f.cp,f.attempt,f.falls]
	meter.size.x = 557 * (clampf(m/f.trail.total,0,1) if f.has("trail") else Guide.progress(room.layout, f.gate, m))
	controls.text = "%s 压弯    S 制动    W 下压    R 双人复位    H 提示    F3 接地    C 震动%s" % [("A" if leg==0 else "D"), "开" if get_parent().chase.shake else "关"]
	if room.practice:
		var elapsed := room.drill.ticks / 60.0
		controls.text = "%s 压弯    空格 踩踏    S 制动    W 下压    R 复位    Esc 暂停    H 提示" % ("A" if leg==0 else "D")
		if room.drill.mode == Drill.FULL:
			route.text = "%s    CP %02d    跌落 %d    %.1f 秒" % [section,f.cp,f.falls,elapsed]
		else:
			var prompt := room.drill.guidance(f, room.layout, leg, room.assist == 2) if hints else "专项练习"
			if pad and hints and room.drill.mode == Drill.TURN:
				prompt = prompt.replace(" A ", " 左方向键 ").replace(" D ", " 右方向键 ")
			else:
				prompt = _ride_hint(prompt)
			route.text = "%s    ·    %.1f 秒" % [prompt, elapsed]
			meter.size.x = 557 * room.drill.progress(f, room.layout)
			minimap.visible = hints and room.drill.mode == Drill.TURN
			if f.done:
				cue.text = ("专项完成" if room.drill.passed else "再试一次") + "    ·    %.2f 秒" % elapsed
				feedback.text = _ride_hint(room.drill.result)
				controls.text = "A 再练一次    B 退出练习" if pad else "Enter 再练一次    Esc 退出练习"
				route.text = "本轮有效踩踏 %d 次    ·    跌落 %d 次" % [f.valid[leg], f.falls]
				return
	if pad:
		controls.text = "RT 踩踏   左摇杆压弯   LT 刹车   A 下压   Y 复位   X 提示   Start " + ("暂停" if room.practice else "退出")
	if f.done:
		cue.text = "到达终点！   左腿 %d 次    右腿 %d 次" % f.valid
		if room.practice:
			cue.text += "    ·    %.2f 秒" % (room.drill.ticks / 60.0)
			controls.text = "A 再练一次    B 退出练习" if pad else "Enter 再练一次    Esc 退出练习"
		feedback.text = "湿木板刹停 %s    跳台落地 %d 次    跌落 %d 次" % ["完成" if f.wet_stop else "未完成",f.jumps,f.falls]
		if f.has("trail"):
			feedback.text = "已完成山路    ·    CP %02d    ·    跌落 %d 次" % [f.cp,f.falls]
			if f.trail.route == Forest.ID:
				cue.text += "    ·    " + ("断桥捷径" if Forest.SHORT in f.trail.path else "缓坡绕行")
			if room.practice and f.trail.route == Forest.ID:
				var times := PackedStringArray()
				var last := 0
				for tick in room.run.split_ticks:
					times.append("%.1f" % ((tick-last)/60.0))
					last = tick
				feedback.text = "分段用时（秒）  " + " / ".join(times)
		return
	var tip := "等队友踩下" if f.leg != leg else "轮到你 · 按住空格或右扳机"
	if room.practice and f.leg != leg:
		tip = "AI 正在发力 · 准备接力" if f.active == 1-leg else "AI 滑行控速 · 保持方向"
	if f.pending == leg:
		tip = "继续按住 · 即将换脚"
	elif f.active == leg:
		tip = "正在发力 · 踩到底再松开" if room.pressed[room.local_index()] else "已松开 · 等待换脚"
	elif room.pressed[room.local_index()]:
		tip = "松开，准备下一脚"
	if not room.local_down and f.leg != leg and room.predict_leg(room.host_time())==leg:
		tip = "即将换脚 · 可以提前按下"
	if turn_guide.visible and TurnGuide.coast(f, room.layout):
		tip = "弯道控速 · 松开踏板，先滑行到约 15 km/h"
	if f.air:
		tip = "腾空 · 等待轮胎接地"
	elif f.braking:
		tip = "制动中  ·  %d / 2" % f.braking
	elif f.crouching:
		tip = "压车中  ·  %d / 2" % f.crouching
	if f.has("trail") and f.trail.route == Forest.ID and f.trail.segment == &"gate":
		var distance: float = CourseGate.AT - f.trail.s
		if distance < -1.1:
			tip = "左转走缓坡    /    直行挑战断桥"
		elif distance > 1.1 and distance < maxf(15.0, f.speed * f.speed / 4.0 + 5):
			if f.trail.timber >= CourseGate.LOWER:
				tip = "按住 S 合力刹停 · %.1f 秒后通行" % ((CourseGate.PERIOD - f.trail.timber) / 60.0)
			elif f.trail.timber >= CourseGate.WARN:
				tip = "木闸即将关闭 · 准备制动"
	if f.has("trail") and f.trail.route == Forest.ID and f.trail.segment != &"gate":
		var challenge := Challenges.action_tip(f,leg)
		if not challenge.is_empty():
			tip = challenge
	if f.votes > 0:
		tip = "复位已确认 1 / 2 · 队友请在 5 秒内按 R"
	if f.tick < (35 if room.practice and f.reason in ["resume", "reset"] else 120) and f.reason != "start":
		tip = {"timber":"撞上木闸 · 红灯时合力制动","gap":"未越过断桥 · 提前加速再试","resume":"连接恢复","reset":"双方已确认复位","miss":"漏过标记门，请沿箭头绕圈","fall":"摔车 · 已回到检查点"}[f.reason]
		if f.has("trail") and f.reason == "miss":
			tip = "偏离路线 · 已回到检查点"
		if room.practice and f.reason in ["resume", "reset"]:
			tip = "继续练习" if f.reason == "resume" else "已回到检查点"
	cue.text = _ride_hint(tip) if hints or f.votes > 0 else "有效踩踏    %d 次" % f.valid[leg]
	feedback.text = (f.result[leg] if hints else "提示关闭") + "     /     标记门 %02d / %02d    转把 %+.0f°    倾角 %+.0f°" % [f.gate,room.layout.gate_count,rad_to_deg(f.steer),rad_to_deg(f.roll)]
	if f.has("trail") or (room.practice and room.drill.mode != Drill.FULL):
		feedback.text = (f.result[leg] if hints else "提示关闭") + "    ·    转把 %+.0f°    倾角 %+.0f°" % [rad_to_deg(f.steer), rad_to_deg(f.roll)]
