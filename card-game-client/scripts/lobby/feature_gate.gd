extends RefCounted

# Hero management is core in the current protocol. Honor an explicit switch if supplied.
static func enabled(modules: Dictionary, key: String) -> bool:
	if key=="pass":
		return modules.get("monthlycard",false) or modules.get("battlepass",false)
	return modules.get(key,key=="hero")

static func allow(modules: Dictionary,key: String,ui: Node) -> bool:
	if enabled(modules,key):
		return true
	const PB = preload("res://scripts/net/pb_messages.gd")
	ui.show_error(PB.ErrorCode.ERR_MODULE_DISABLED)
	return false
