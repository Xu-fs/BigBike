extends RefCounted
## Translate keyboard and D-pad input to menu intents before GUI focus consumes them.
static func intent(event: InputEvent) -> String:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT: return "left"
			KEY_RIGHT: return "right"
			KEY_UP: return "up"
			KEY_DOWN: return "down"
			KEY_TAB: return "prev" if event.shift_pressed else "next"
			KEY_ENTER, KEY_KP_ENTER: return "accept"
			KEY_ESCAPE: return "back"
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: return "left"
			JOY_BUTTON_DPAD_RIGHT: return "right"
			JOY_BUTTON_DPAD_UP: return "up"
			JOY_BUTTON_DPAD_DOWN: return "down"
			JOY_BUTTON_A: return "accept"
			JOY_BUTTON_B: return "back"
			JOY_BUTTON_Y: return "assist"
			JOY_BUTTON_START: return "start"
	return ""

static func choices(content: Control, address: LineEdit) -> Array[Control]:
	var items: Array[Control] = []
	if address.visible:
		items.append(address)
	for child in content.get_children():
		if child is Button and child.visible and not child.disabled:
			items.append(child)
	items.sort_custom(func(a: Control, b: Control) -> bool:
		return a.position.x < b.position.x if a.position.y == b.position.y else a.position.y < b.position.y)
	return items

static func move(items: Array[Control], current: Control, direction: String) -> void:
	if items.is_empty():
		return
	var index := items.find(current)
	if index == -1:
		items[-1 if direction in ["prev","up"] else 0].grab_focus()
		return
	if direction in ["prev","next"]:
		items[posmod(index + (-1 if direction == "prev" else 1), items.size())].grab_focus()
		return
	var horizontal := direction in ["left","right"]
	var candidates: Array[Control] = []
	for item in items:
		if (item.position.y == current.position.y) == horizontal:
			candidates.append(item)
	if candidates.is_empty():
		return
	if horizontal:
		var shift := -1 if direction == "left" else 1
		candidates[posmod(candidates.find(current)+shift,candidates.size())].grab_focus()
		return
	var row := candidates[0].position.y
	if direction == "up":
		row = candidates.back().position.y
		for item in candidates:
			if item.position.y < current.position.y:
				row = item.position.y
	else:
		for item in candidates:
			if item.position.y > current.position.y:
				row = item.position.y
				break
	var best: Control
	for item in candidates:
		if item.position.y == row and (not best or absf(item.position.x-current.position.x) < absf(best.position.x-current.position.x)):
			best = item
	if best:
		best.grab_focus()
