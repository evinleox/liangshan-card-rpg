extends RefCounted

# Only the proto3 types used by this project's schemas. A reader owns one cursor.
var _data: PackedByteArray
var _pos: int = 0
var _bad: bool = false
var _schemas: Dictionary

static func varint(value: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	while value < 0 or value >= 128:
		out.append(128 | (value & 127))
		# GDScript shifts signed ints arithmetically.
		value = (value >> 7) & 0x01ffffffffffffff
	out.append(value)
	return out

static func _numeric(kind: String) -> bool:
	return kind in ["int32", "int64", "bool"]

static func _blob(out: PackedByteArray, number: int, bytes: PackedByteArray) -> void:
	out.append_array(varint((number << 3) | 2))
	out.append_array(varint(bytes.size()))
	out.append_array(bytes)

static func encode(schemas: Dictionary, message: String, fields: Dictionary) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	var schema: Dictionary = schemas[message]
	for number: int in schema:
		var field: Array = schema[number]
		var key: String = field[0]
		var kind: String = field[1]
		var many: bool = field[2]
		if not fields.has(key):
			continue
		var values: Array = fields[key] if many else [fields[key]]
		if many and _numeric(kind):
			var packed: PackedByteArray = PackedByteArray()
			for item: Variant in values:
				packed.append_array(varint(int(item)))
			if not packed.is_empty():
				_blob(out, number, packed)
			continue
		for value: Variant in values:
			if _numeric(kind):
				if int(value) != 0:
					out.append_array(varint(number << 3))
					out.append_array(varint(int(value)))
			elif kind == "string":
				if many or value != "":
					_blob(out, number, String(value).to_utf8_buffer())
			else:
				_blob(out, number, encode(schemas, kind, value))
	return out

func decode(schemas: Dictionary, message: String, bytes: PackedByteArray) -> Dictionary:
	_schemas = schemas
	_data = bytes
	_pos = 0
	_bad = not schemas.has(message)
	if _bad:
		return {"_error": true}
	var result: Dictionary = _message(message, bytes.size())
	return {"_error": true} if _bad else result

func _varint(limit: int) -> int:
	var result: int = 0
	for shift: int in range(0, 64, 7):
		if _pos >= limit:
			break
		var octet: int = _data[_pos]
		_pos += 1
		if shift == 63 and octet > 1:
			break
		result |= (octet & 127) << shift
		if octet < 128:
			return result
	_bad = true
	return 0

func _end(limit: int) -> int:
	var count: int = _varint(limit)
	if count < 0 or count > limit - _pos:
		_bad = true
		return _pos
	return _pos + count

func _skip(wire: int, limit: int) -> void:
	match wire:
		0: _varint(limit)
		1: _pos += 8
		2: _pos = _end(limit)
		5: _pos += 4
		_: _bad = true
	if _pos > limit:
		_bad = true

func _number(kind: String, limit: int) -> Variant:
	var n: int = _varint(limit)
	if kind == "bool":
		return n != 0
	if kind == "int32":
		return (n << 32) >> 32
	return n

func _message(message: String, limit: int) -> Dictionary:
	var schema: Dictionary = _schemas[message]
	var result: Dictionary = {}
	for field: Array in schema.values():
		if field[2]:
			result[field[0]] = []
		elif field[1] == "string":
			result[field[0]] = ""
		elif field[1] == "bool":
			result[field[0]] = false
		elif _numeric(field[1]):
			result[field[0]] = 0
	while _pos < limit and not _bad:
		var tag: int = _varint(limit)
		if tag < 8 or tag > 0xffffffff:
			_bad = true
			break
		var wire: int = tag & 7
		var number: int = tag >> 3
		if not schema.has(number):
			_skip(wire, limit)
			continue
		var spec: Array = schema[number]
		var key: String = spec[0]
		var kind: String = spec[1]
		var many: bool = spec[2]
		var value: Variant
		if _numeric(kind):
			if many and wire == 2:
				var stop: int = _end(limit)
				while _pos < stop and not _bad:
					result[key].append(_number(kind, stop))
				continue
			if wire != 0:
				_bad = true
				break
			value = _number(kind, limit)
		elif wire == 2:
			var end: int = _end(limit)
			if kind == "string":
				var raw: PackedByteArray = _data.slice(_pos, end)
				var decoded: String = raw.get_string_from_utf8()
				if decoded.to_utf8_buffer() != raw:
					_bad = true
				value = decoded
				_pos = end
			else:
				value = _message(kind, end)
		else:
			_bad = true
			break
		if many:
			result[key].append(value)
		else:
			result[key] = value
	return result
