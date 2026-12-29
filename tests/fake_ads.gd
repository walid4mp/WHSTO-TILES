class_name FakeAds
extends RefCounted
## Stands in for the Android ad service in tests.
signal ad_ready(ok: bool)
signal ad_closed(earned: bool)
var earn := true
var shown := 0
func start(_unit: String, _test: bool) -> void: ad_ready.emit(true)
func show() -> void: shown += 1; ad_ready.emit(false); ad_closed.emit(earn); ad_ready.emit(true)
