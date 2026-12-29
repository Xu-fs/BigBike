extends RefCounted
## Merge held sources before emitting actions. Disconnecting a pad must not release
## a keyboard key (or another controller) that is still physically held.
var _held := {"pedal":{}, "brake":{}, "crouch":{}, "lean":{}}

func clear() -> void:
	for sources: Dictionary in _held.values():
		sources.clear()

func _update_source(action: String, source: String, value: int, deliver: Callable) -> void:
	var sources: Dictionary = _held[action]
	var before: int = 0 if sources.is_empty() else sources.values().max()
	if value:
		sources[source] = value
	else:
		sources.erase(source)
	var after: int = 0 if sources.is_empty() else sources.values().max()
	if before != after:
		deliver.call(action, after)

func disconnect_pad(id: int, deliver: Callable) -> void:
	for action: String in _held:
		for source: String in _held[action].keys():
			if source.begins_with("%d/" % id):
				_update_source(action, source, 0, deliver)

func input(event: InputEvent, seat: int, deliver: Callable) -> void:
	if event is InputEventKey and not event.echo:
		var value := int(event.pressed)
		var lean_key := KEY_A if seat == 1 else KEY_D
		if event.keycode == lean_key:
			_update_source("lean", "key", value, deliver)
		match event.keycode:
			KEY_SPACE: _update_source("pedal", "key", value * 1000, deliver)
			KEY_S: _update_source("brake", "key", value, deliver)
			KEY_W: _update_source("crouch", "key", value, deliver)
			KEY_R:
				if event.pressed:
					deliver.call("reset", 1)
	elif event is InputEventJoypadButton:
		var source := "%d/button" % event.device
		var lean_button := JOY_BUTTON_DPAD_LEFT if seat == 1 else JOY_BUTTON_DPAD_RIGHT
		if event.button_index == lean_button:
			_update_source("lean", source, int(event.pressed), deliver)
		elif event.button_index == JOY_BUTTON_A:
			_update_source("crouch", source, int(event.pressed), deliver)
		elif event.button_index == JOY_BUTTON_Y and event.pressed:
			deliver.call("reset", 1)
	elif event is InputEventJoypadMotion:
		var source := "%d/axis" % event.device
		match event.axis:
			JOY_AXIS_TRIGGER_RIGHT:
				var amount := roundi(clampf(event.axis_value, 0, 1) * 20) * 50
				_update_source("pedal", source, amount if amount >= 100 else 0, deliver)
			JOY_AXIS_TRIGGER_LEFT:
				var threshold := 0.18 if _held.brake.has(source) else 0.32
				_update_source("brake", source, int(event.axis_value > threshold), deliver)
			JOY_AXIS_LEFT_X:
				var threshold := 0.25 if _held.lean.has(source) else 0.45
				var direction := -1 if seat == 1 else 1
				_update_source("lean", source, int(direction * event.axis_value > threshold), deliver)
