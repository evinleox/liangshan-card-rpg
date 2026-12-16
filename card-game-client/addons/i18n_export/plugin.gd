@tool
extends EditorPlugin

class CatalogExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "LiangshanCatalogs"

	func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		# The translation importer normally strips the original CSV, even with an include filter.
		for source: String in ["ui","content","extra"]:
			var path: String = "res://assets/i18n/"+source+".csv"
			add_file(path,FileAccess.get_file_as_bytes(path),false)

var exporter: CatalogExport = CatalogExport.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
