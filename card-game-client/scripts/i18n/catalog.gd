extends RefCounted

const LOCALES: Array[String] = ["zh_CN","en_US","ja_JP"]
const REMOTE: Array[String] = ["ui","content"]

static func read(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>1048576:
		return {}
	var header: PackedStringArray = file.get_csv_line()
	if header!=PackedStringArray(["keys","zh_CN","en_US","ja_JP"]):
		return {}
	var rows: Dictionary = {}
	while file.get_position()<file.get_length():
		var fields: PackedStringArray = file.get_csv_line()
		if fields.size()==1 and fields[0].is_empty():
			continue
		if fields.size()!=4 or rows.has(fields[0]):
			return {}
		for field: String in fields:
			if field.strip_edges().is_empty():
				return {}
		for col: int in range(1,4):
			fields[col] = fields[col].replace("\\n","\n")
		rows[fields[0]] = fields.slice(1)
	return rows

static func compatible(base: Dictionary,custom: Dictionary) -> bool:
	if base.is_empty() or custom.size()!=base.size():
		return false
	for key: String in base:
		if not custom.has(key):
			return false
		for i: int in LOCALES.size():
			if custom[key][i].count("%")!=base[key][i].count("%"):
				return false
	return true
