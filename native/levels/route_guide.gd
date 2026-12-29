extends RefCounted
## Presentation only. A guide never advances checkpoints or mutates the snapshot.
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
