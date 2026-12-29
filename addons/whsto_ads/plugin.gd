@tool
extends EditorPlugin
## Adds the AdMob library and manifest entries to Android builds. The Java side is in java/,
## copied into the Gradle project by tools/build_android.sh.
var _export := Exporter.new()
func _enter_tree() -> void: add_export_plugin(_export)
func _exit_tree() -> void: remove_export_plugin(_export)

class Exporter extends EditorExportPlugin:
	func _get_name() -> String: return "WhstoAds"
	func _supports_platform(p: EditorExportPlatform) -> bool: return p is EditorExportPlatformAndroid
	func _get_android_dependencies(_p: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return ["com.google.android.gms:play-services-ads:25.6.0", "com.google.android.ump:user-messaging-platform:4.0.0"]
	func _get_android_manifest_application_element_contents(_p: EditorExportPlatform, _debug: bool) -> String:
		var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ads.json"))
		return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>\n<meta-data android:name="org.godotengine.plugin.v2.WhstoAds" android:value="com.whsto.ads.WhstoAds"/>\n' % c.app_id
