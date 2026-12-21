extends Node

signal authenticated()
signal response(cmd: int, seq: int, data: Dictionary)
signal failed(code: int)
signal kicked(reason: int)
signal reconnecting(attempt: int)

const PB = preload("res://scripts/net/pb_messages.gd")
const Cmd = PB.CmdID
const Codes = PB.ErrorCode
const Codec = preload("res://scripts/net/codec.gd")
const Mock = preload("res://scripts/net/mock_server.gd")
enum Mode { MOCK, REAL }
enum Phase { IDLE, LOGIN, CONNECTING, AUTH, ONLINE, RETRY }

var mode: Mode = Mode.MOCK:
	set(value):
		if mode != value:
			logout()
			mode = value
var phase: Phase = Phase.IDLE
var _http: HTTPRequest
var _ws: WebSocketPeer
var starter_demo: bool = false
var _mock: Mock
var _decoder: Codec
var _uid: int
var _token: String
var _url: String
var _seq: int = 0
var _pending: Dictionary[int, int] = {}
var _attempt: int = 0
var _elapsed: float = 0.0
var _heartbeat: float = 0.0
var _generation: int = 0

func _close() -> void:
	_generation += 1
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	if _ws != null:
		_ws.close()
		_ws = null
	_pending.clear()
	_decoder = Codec.new()
	_elapsed = 0.0
	_heartbeat = 0.0

func logout() -> void:
	_close()
	phase = Phase.IDLE
	_mock = null
	_token = ""
	_uid = 0
	_url = ""
	_attempt = 0
	get_node("/root/GameState").reset()

func _fail(code: int) -> void:
	logout()
	failed.emit(code)

func login(account: String, password: String = "", base_url: String = "") -> void:
	logout()
	if mode == Mode.MOCK:
		_mock = Mock.new(starter_demo)
		starter_demo = false
		_mock.nickname = account
		_uid = Mock.UID
		_token = Mock.TOKEN
		_auth()
		return
	if not (base_url.begins_with("http://") or base_url.begins_with("https://")):
		_fail(Codes.ERR_INVALID_ARGUMENT)
		return
	phase = Phase.LOGIN
	_http = HTTPRequest.new()
	add_child(_http)
	_http.timeout = 10.0
	_http.body_size_limit = 65536
	_http.max_redirects = 0
	_http.request_completed.connect(_login_done.bind(_generation))
	var body: String = JSON.stringify({"account": account, "password": password})
	if _http.request(base_url.trim_suffix("/") + "/api/v1/login",
			["Content-Type: application/json"], HTTPClient.METHOD_POST, body) != OK:
		_fail(Codes.ERR_SERVER_BUSY)

func _login_done(result: int, status: int, _headers: PackedStringArray,
		body: PackedByteArray, generation: int) -> void:
	if generation != _generation:
		return
	_http.queue_free()
	_http = null
	if result != HTTPRequest.RESULT_SUCCESS or status not in [200,400]:
		_fail(Codes.ERR_SERVER_BUSY)
		return
	var json: JSON = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or not json.data is Dictionary:
		_fail(Codes.ERR_INVALID_PACKET)
		return
	var info: Dictionary = json.data
	if typeof(info.get("code")) not in [TYPE_FLOAT, TYPE_INT]:
		_fail(Codes.ERR_INVALID_PACKET)
		return
	if status==400 and info.code==0:
		_fail(Codes.ERR_INVALID_PACKET)
		return
	if info.code != 0:
		_fail(int(info.code))
		return
	if typeof(info.get("uid")) not in [TYPE_FLOAT, TYPE_INT] or not info.get("token") is String or not info.get("ws_addr") is String:
		_fail(Codes.ERR_INVALID_PACKET)
		return
	_uid = int(info.uid)
	_token = info.token
	_url = info.ws_addr
	if _uid <= 0 or _uid != info.uid or _uid > 9007199254740991 or _token.is_empty() or not (_url.begins_with("ws://") or _url.begins_with("wss://")):
		_fail(Codes.ERR_INVALID_PACKET)
		return
	_connect_gate()

func _connect_gate() -> void:
	phase = Phase.CONNECTING
	_elapsed = 0.0
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 2 * Codec.MAX_BODY
	_ws.outbound_buffer_size = 2 * Codec.MAX_BODY
	if _ws.connect_to_url(_url) != OK:
		_retry()

func _retry() -> void:
	_close()
	_attempt += 1
	if _attempt > 3:
		_fail(Codes.ERR_SERVER_BUSY)
		return
	phase = Phase.RETRY
	reconnecting.emit(_attempt)

func _auth() -> void:
	phase = Phase.AUTH
	_elapsed = 0.0
	_send(Cmd.CMD_AUTH_REQ, {"uid": _uid, "token": _token})

func request(cmd: int, data: Dictionary = {}) -> int:
	if phase != Phase.ONLINE or cmd == Cmd.CMD_AUTH_REQ or not PB.REPLIES.has(cmd):
		return 0
	return _send(cmd, data)

func _send(cmd: int, data: Dictionary) -> int:
	_seq = (_seq % 0xffffffff) + 1
	var frame: PackedByteArray = Codec.encode(cmd, _seq, PB.encode(PB.COMMANDS[cmd], data))
	if frame.is_empty():
		return 0
	_pending[_seq] = PB.REPLIES[cmd]
	if mode == Mode.MOCK:
		_receive.call_deferred(_mock.exchange(frame), _generation)
	elif _ws.send(frame, WebSocketPeer.WRITE_MODE_BINARY) != OK:
		_retry()
		return 0
	return _seq

func _receive(frame: PackedByteArray, generation: int) -> void:
	if generation != _generation:
		return
	var packets: Array[Dictionary] = _decoder.feed(frame)
	if _decoder.failed:
		_fail(Codes.ERR_INVALID_PACKET)
		return
	for packet: Dictionary in packets:
		if generation != _generation:
			return
		var cmd: int = packet.cmd
		var seq: int = packet.seq
		var push: bool = cmd in [Cmd.CMD_MAIL_NOTIFY,Cmd.CMD_CHAT_NOTIFY]
		if push and (phase!=Phase.ONLINE or seq!=0):
			_fail(Codes.ERR_INVALID_PACKET)
			return
		if not push and cmd != Cmd.CMD_KICK_NOTIFY and _pending.get(seq, -1) != cmd:
			_fail(Codes.ERR_INVALID_PACKET)
			return
		var data: Dictionary = PB.decode(PB.COMMANDS[cmd], packet.payload)
		if data.has("_error"):
			_fail(Codes.ERR_INVALID_PACKET)
			return
		if cmd == Cmd.CMD_KICK_NOTIFY:
			logout()
			kicked.emit(data.reason)
			return
		if push:
			get_node("/root/GameState").apply_response(cmd,data)
			continue
		_pending.erase(seq)
		if cmd == Cmd.CMD_AUTH_RESP:
			if data.code != 0:
				_fail(data.code)
				return
			phase = Phase.ONLINE
			_attempt = 0
			_elapsed = 0.0
			authenticated.emit()
		elif data.code != 0:
			get_node("/root/UIManager").show_error(data.code)
		elif cmd == Cmd.CMD_HEARTBEAT_RESP:
			_elapsed = 0.0
		else:
			get_node("/root/GameState").apply_response(cmd, data)
		if generation == _generation:
			response.emit(cmd, seq, data)

func _process(delta: float) -> void:
	_elapsed += delta
	if phase == Phase.RETRY:
		if _elapsed >= (1 << (_attempt - 1)):
			_connect_gate()
		return
	if _ws != null:
		_ws.poll()
		match _ws.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				if phase == Phase.CONNECTING:
					_auth()
				while _ws != null and _ws.get_available_packet_count() > 0:
					var frame: PackedByteArray = _ws.get_packet()
					if _ws.was_string_packet():
						_fail(Codes.ERR_INVALID_PACKET)
						return
					_receive(frame, _generation)
			WebSocketPeer.STATE_CLOSED:
				_retry()
				return
		if phase in [Phase.AUTH, Phase.CONNECTING] and _elapsed > 10.0:
			_retry()
			return
	if phase == Phase.ONLINE:
		_heartbeat += delta
		if mode == Mode.REAL and _elapsed > 30.0:
			_retry()
		elif _heartbeat >= 10.0:
			_heartbeat = 0.0
			request(Cmd.CMD_HEARTBEAT_REQ)

func _exit_tree() -> void:
	_close()
