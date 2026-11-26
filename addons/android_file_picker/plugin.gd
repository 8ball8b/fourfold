@tool
extends EditorPlugin

var export_plugin: AndroidFilePickerExport


func _enter_tree() -> void:
	export_plugin = AndroidFilePickerExport.new()
	add_export_plugin(export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(export_plugin)
	export_plugin = null


class AndroidFilePickerExport extends EditorExportPlugin:
	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["res://addons/android_file_picker/bin/fourfold-file-picker.aar"])

	func _get_name() -> String:
		return "FourfoldFilePicker"
