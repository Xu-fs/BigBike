extends RefCounted
## Stable representation of the numeric data shared by desktop peers.
## Dictionaries have string keys. Arrays retain gameplay order (e.g. forks).
static func digest(data: Array) -> String:
	return JSON.stringify(_canonical(data), "", true).sha256_text()

static func _canonical(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			# Avoid platform-specific decimal formatting without losing precision.
			var bytes := PackedByteArray()
			bytes.resize(8)
			bytes.encode_double(0, 0.0 if value == 0.0 else value)
			return {"f64": bytes.hex_encode()}
		TYPE_DICTIONARY:
			var fields := {}
			for key in value:
				fields[String(key)] = _canonical(value[key])
			return fields
		TYPE_ARRAY:
			var items := []
			for item in value:
				items.append(_canonical(item))
			return items
		TYPE_STRING_NAME:
			return String(value)
	return value
