extends RefCounted
## Session-independent challenge phases and suggestions. The authority owns the bike,
## timber phase and cursor; this policy never modifies physics or sends network events.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Relay = preload("res://levels/forest_bridge/gate_relay.gd")
const BEND_PACE := 3.6
const WET_PACE := 3.6
const JUMP_PACE := 9.0
const SPRINT_PACE := 10.0
const SPRINT_LENGTH := 34.0
const LOAD_DISTANCE := 9.0
const RELEASE_DISTANCE := 1.4
const JUMP_KMH := 27
const SPEED_CHECK_M := 30.0

static func phase(f: Dictionary) -> StringName:
	var t: Dictionary = f.trail
	match t.segment:
		&"gate":
			return &"fork" if t.s > Timber.AT+1.1 else &"gate"
		&"bends":
			return &"bends"
		&"creek":
			return &"wet"
		Forest.SHORT:
			var left: float = Forest.LIP-t.s
			if left > LOAD_DISTANCE:
				return &"approach"
			if left > RELEASE_DISTANCE:
				return &"load"
			if left > -5.0:
				return &"release"
			return &"merge"
		&"summit":
			return &"sprint" if t.left <= SPRINT_LENGTH else &"climb"
	return &"normal"

static func pace(f: Dictionary) -> float:
	# Keep alternating during the four-stroke window instead of coasting.
	if f.trail.has("coop") and f.trail.coop[0] == Relay.ARMED:
		return 6.0
	match phase(f):
		&"bends": return BEND_PACE
		&"wet": return WET_PACE
		&"approach":
			return JUMP_PACE if f.trail.s > 12.0 else 4.2
		&"load", &"release": return JUMP_PACE if f.trail.s < Forest.LIP else 4.2
		&"sprint": return SPRINT_PACE
	return 4.2

static func brake(f: Dictionary) -> bool:
	match phase(f):
		&"gate":
			return Timber.should_brake(f.trail.timber,f.trail.s,f.speed)
		&"bends", &"wet":
			# Hysteresis keeps both players from rapidly toggling the brake.
			return f.speed > pace(f)+(0.15 if f.braking>0 else 0.8)
	return false

static func crouch(f: Dictionary) -> bool:
	return phase(f) == &"load"

static func caption(f: Dictionary) -> String:
	match phase(f):
		&"gate":
			return "木闸 %dm · %s" % [maxi(0,ceili(Timber.AT-f.trail.s)),Timber.signal_name(f.trail.timber)]
		&"fork": return "左转缓坡 · 直行断桥"
		&"wet": return "湿滑木桥 · 建议 13 km/h"
		&"bends": return "连续发卡弯 · 轮流压弯"
		&"approach": return "断桥 %dm · 目标 %d km/h" % [ceili(Forest.LIP-f.trail.s),JUMP_KMH]
		&"load": return "双人按住 W · 蓄力"
		&"release": return "同时松开 W · 准备落地"
		&"merge": return "准备合流 · 松脚控速"
		&"sprint": return "最后 %dm · 交替冲刺" % maxi(0,ceili(f.trail.left-1.5))
	return Forest.HINTS.get(f.trail.segment,Forest.TITLE)

static func pedal_role(f: Dictionary, leg: int) -> String:
	if leg < 0:
		return "交替踩踏"
	if f.active == leg:
		return "你发力，踩到底再松开"
	return "轮到你踩" if f.leg == leg else "等队友，准备接力"

static func below_jump_target(f: Dictionary) -> bool:
	return phase(f) == &"approach" and Forest.LIP - f.trail.s <= SPEED_CHECK_M and f.speed * 3.6 < JUMP_KMH

static func action_tip(f: Dictionary, leg: int = -1) -> String:
	match phase(f):
		&"bends":
			return "发卡弯 · 合力刹车减速" if brake(f) else "发卡弯 · 左右轮流压弯，出弯回正"
		&"wet":
			if f.sliding:
				return "湿木板打滑 · 松踩踏与压弯，平稳制动"
			return "湿木板 · 双人轻按 S 减速" if brake(f) else "低抓地力 · 稳住方向，约 13 km/h"
		&"approach":
			if below_jump_target(f):
				return "速度不足，轮踩到 %d km/h · %s" % [JUMP_KMH,pedal_role(f,leg)]
			return "断桥加速 · "+pedal_role(f,leg) if f.trail.s>12.0 else "进入捷径 · 回正车身"
		&"load":
			return "双方按住 W 下压 · %d / 2" % f.crouching
		&"release":
			return "同时松开 W · 腾空时保持车身回正" if not f.air else "腾空 · 保持回正，等待双轮接地"
		&"merge": return "落地后松脚减速 · 准备合流"
		&"sprint": return "终点冲刺 · "+pedal_role(f,leg)
	return ""
