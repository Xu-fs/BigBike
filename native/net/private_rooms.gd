extends HTTPRequest
## Local directory only. Neither the room code nor the grant is written to logs.
signal resolved(info: Dictionary, error: String)
const ERRORS := {
	"EXPIRED":"房间码不存在或已过期",
	"INVALID":"请输入 8 位房间码",
	"FULL":"房间已满或保留原座位",
	"VERSION":"版本、赛道或配置不一致",
	"BUSY":"房间服务繁忙，请稍后重试"
}
const OFFLINE := "本机房间服务不可用，请检查服务进程"
var pending := false

func _ready() -> void:
	timeout = 8.0
	max_redirects = 0
	body_size_limit = 512
	request_completed.connect(_received)

static func valid_code(value: String, size := 8) -> bool:
	return value.length() == size and value.is_valid_hex_number(false) and not value.begins_with("-") and not value.begins_with("+")

static func trust() -> TLSOptions:
	var cert := X509Certificate.new()
	if cert.load(OS.get_environment("BB_ROOM_CA")) != OK:
		return null
	return TLSOptions.client(cert,"localhost")

func lookup(code: String, protocol: int, build: String, config: String) -> void:
	var port := OS.get_environment("BB_DIRECTORY_PORT").to_int()
	if port == 0:
		port = 27432
	var url := "http://127.0.0.1:%d/rooms" % port
	if not OS.get_environment("BB_ROOM_CA").is_empty():
		var tls := trust()
		if not tls:
			resolved.emit({},OFFLINE)
			return
		set_tls_options(tls)
		url = "https://127.0.0.1:%d/rooms" % port
	var body := JSON.stringify({"action":"create" if code.is_empty() else "join",
		"code":code,"protocol":protocol,"build":build,"config":config})
	pending = true
	if request(url,["Content-Type: application/json"],HTTPClient.METHOD_POST,body) != OK:
		pending = false
		resolved.emit({},OFFLINE)

func _received(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not pending:
		return
	pending = false
	var data := JSON.new()
	if result != RESULT_SUCCESS or status != 200 or data.parse(body.get_string_from_utf8()) != OK or not data.data is Dictionary:
		resolved.emit({},OFFLINE)
		return
	var info: Dictionary = data.data
	if info.has("error"):
		resolved.emit({},ERRORS.get(info.error,OFFLINE))
	elif not valid_code(str(info.get("code",""))) or not valid_code(str(info.get("grant","")),32) \
			or not info.get("port") is float or info.port < 1024 or info.port > 65535 or info.port != floorf(info.port):
		resolved.emit({},OFFLINE)
	else:
		resolved.emit(info,"")
