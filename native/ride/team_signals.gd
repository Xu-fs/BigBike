extends RefCounted
## Two independent requests, indexed by player. Only the host changes their state.
enum { NONE, COAST, BRAKE, JUMP, ACK, TOGGLE }
const LABELS := ["", "收脚", "一起刹车", "准备起跳"]
const LIFETIME := 240
const COOLDOWN := 36
var slots := [{}, {}]

static func intent(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: return COAST
			KEY_2: return BRAKE
			KEY_3: return JUMP
			KEY_Q: return ACK
			KEY_F4: return TOGGLE
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_LEFT_SHOULDER: return COAST
			JOY_BUTTON_RIGHT_SHOULDER: return BRAKE
			JOY_BUTTON_DPAD_UP: return JUMP
			JOY_BUTTON_DPAD_DOWN: return ACK
			JOY_BUTTON_BACK: return TOGGLE
	return NONE

func clear() -> void:
	slots = [{}, {}]

func current(player: int, tick: int) -> Dictionary:
	var slot: Dictionary = slots[player]
	return slot if not slot.is_empty() and tick < slot.until else {}

func apply(player: int, kind: int, reply_to: int, tick: int) -> bool:
	if kind == ACK:
		var target := current(1-player, tick)
		if target.is_empty() or target.ack or target.until != reply_to:
			return false
		target.ack = true
		return true
	if kind < COAST or kind > JUMP:
		return false
	var old := current(player, tick)
	if not old.is_empty() and (old.kind == kind or tick < old.until - LIFETIME + COOLDOWN):
		return false
	slots[player] = {"kind":kind,"until":tick+LIFETIME,"ack":false}
	return true
