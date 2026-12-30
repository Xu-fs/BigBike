extends RefCounted
## Presentation only. A guide never advances checkpoints or mutates the snapshot.
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Layout = preload("res://levels/park_layout.gd")

static func progress(layout: Layout, gate: int, m: float) -> float:
	if gate < layout.gate_count:
		return 0.5 * gate / layout.gate_count
	return 0.5 + 0.5 * clampf(inverse_lerp(layout.crossing, layout.finish, m), 0, 1)

static func section(layout: Layout, gate: int, m: float, wet_stop: bool) -> String:
	if gate < layout.gate_count:
		return "左圈  ·  蓝线" if gate < layout.gates_per_loop else "右圈  ·  橙线"
	if m <= layout.gravel_start + 4:
		return "直道  ·  注意路沿"
	if m < layout.wet_end:
		return "已刹停  ·  松开 S 再起步" if wet_stop else "湿木板  ·  S 合力刹停"
	if m < layout.lip - 1.5:
		return "跳台  ·  加速后按住 W"
	if m < layout.lip + 4:
		return "松开 W  ·  准备落地"
	return "冲向终点"

static func trail_hint(f: Dictionary) -> String:
	if f.trail.route == Forest.ID:
		if f.trail.segment == &"gate":
			var distance: float = Timber.AT - f.trail.s
			if distance < -1.1:
				return "左转缓坡 · 直行断桥"
			return "木闸 %dm · %s" % [maxi(0,ceili(distance)),Timber.signal_name(f.trail.timber)]
		if f.trail.segment == Forest.SHORT:
			var left: float = Forest.LIP - f.trail.s
			if left < -5:
				return "准备合流 · 松脚控速"
			if left <= 1.4:
				return "松开 W · 稳住车身"
			if left < 9:
				return "按住 W · 坡唇松开"
			return "断桥 %dm · 目标 27 km/h" % ceili(left)
		return "林间桥 · 抵达营地" if f.done else Forest.HINTS.get(f.trail.segment, Forest.TITLE)
	if f.done:
		return "山路测试完成"
	if f.trail.fork:
		return "前方分岔 · " + ("右侧碎石捷径" if f.trail.exit == &"cut" else "左侧山脊主线")
	if f.trail.last:
		return "沿木板前往终点"
	if f.trail.left < 10:
		return "前方合流 · 准备回正"
	return "连续弯道 · 控速" if f.trail.segment == &"ridge" else "碎石捷径 · 控速"
