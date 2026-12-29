extends Node
## Rewarded ads. `await Ads.watch()` is true only when the player earned the reward.
## Where there is no ad service (desktop builds) `offered()` is false and the game hides the offers.

signal changed
signal _closed(earned: bool)
var ready_now := false
var _plugin: Object
var _showing := false

func _ready() -> void:
	if Engine.has_singleton("WhstoAds"): attach(Engine.get_singleton("WhstoAds"))

func attach(service: Object) -> void:
	_plugin = service; _plugin.connect("ad_ready", _on_ready); _plugin.connect("ad_closed", _on_closed)
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ads.json")); _plugin.start(c.rewarded, c.test)

## Plugin signals arrive on Android's thread; hop to the main one.
func _on_ready(ok: bool) -> void: _set_ready.call_deferred(ok)
func _on_closed(earned: bool) -> void: _finish.call_deferred(earned)
func _set_ready(ok: bool) -> void: ready_now = ok; changed.emit()
func _finish(earned: bool) -> void: _showing = false; AudioServer.set_bus_mute(0, false); _closed.emit(earned)

func offered() -> bool: return _plugin != null
func watch() -> bool:
	if not offered() or not ready_now or _showing: return false
	_showing = true; AudioServer.set_bus_mute(0, true); _plugin.show()
	return await _closed
