extends RefCounted

const MAX_BODY: int = 1 << 20
var failed: bool = false
var _buffer: PackedByteArray = PackedByteArray()

static func encode(cmd: int, seq: int, payload: PackedByteArray) -> PackedByteArray:
	if cmd < 0 or cmd > 0xffff or seq < 0 or seq > 0xffffffff or payload.size() > MAX_BODY - 6:
		return PackedByteArray()
	var stream: StreamPeerBuffer = StreamPeerBuffer.new()
	stream.big_endian = true
	stream.put_u32(6 + payload.size())
	stream.put_u16(cmd)
	stream.put_u32(seq)
	stream.put_data(payload)
	return stream.data_array

# A malformed length poisons this connection. Create a fresh decoder on reconnect.
func feed(chunk: PackedByteArray) -> Array[Dictionary]:
	var packets: Array[Dictionary] = []
	if failed:
		return packets
	_buffer.append_array(chunk)
	var offset: int = 0
	while _buffer.size() - offset >= 4:
		var size: int = _u32(offset)
		if size < 6 or size > MAX_BODY:
			failed = true
			_buffer.clear()
			break
		var end: int = offset + 4 + size
		if end > _buffer.size():
			break
		packets.append({
			"cmd": (_buffer[offset + 4] << 8) | _buffer[offset + 5],
			"seq": _u32(offset + 6),
			"payload": _buffer.slice(offset + 10, end)
		})
		offset = end
	if offset > 0 and not failed:
		_buffer = _buffer.slice(offset)
	return packets

func _u32(i: int) -> int:
	return (_buffer[i] << 24) | (_buffer[i + 1] << 16) | (_buffer[i + 2] << 8) | _buffer[i + 3]
