extends Node
## Short sounds, vibration and song previews.

var _pool: Array[AudioStreamPlayer] = []
var _preview := AudioStreamPlayer.new()
var _tween: Tween
var _i := 0
var _sfx := {}
var previewing := ""

func _ready() -> void:
	for b in ["Music", "Sfx"]:
		AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for n in ["tap", "miss", "click", "win", "coin"]: _sfx[n] = load("res://audio/sfx/%s.wav" % n)
	for i in 8:
		var p := AudioStreamPlayer.new(); p.bus = "Sfx"; add_child(p); _pool.append(p)
	_preview.bus = "Music"; add_child(_preview); apply()

func apply() -> void:
	var s: Dictionary = Save.data.settings
	for b in [["Music", s.music], ["Sfx", s.sfx]]:
		var i := AudioServer.get_bus_index(b[0])
		AudioServer.set_bus_mute(i, b[1] < 0.01); AudioServer.set_bus_volume_db(i, linear_to_db(maxf(b[1], 0.01)))
func play(n: String, pitch := 1.0) -> void:
	var p := _pool[_i]; _i = (_i + 1) % _pool.size()
	p.stream = _sfx[n]; p.pitch_scale = pitch; p.play()
func buzz(ms := 18) -> void:
	if Save.data.settings.haptics and OS.has_feature("mobile"): Input.vibrate_handheld(ms)
func preview(song: Dictionary) -> void:
	stop_preview(); previewing = song.id
	_preview.stream = Library.audio(song.id); _preview.volume_db = -30; _preview.play(song.preview)
	_tween = create_tween()
	_tween.tween_property(_preview, "volume_db", -3.0, 0.5); _tween.tween_interval(12)
	_tween.tween_property(_preview, "volume_db", -40.0, 1.2); _tween.tween_callback(stop_preview)
func stop_preview() -> void:
	if _tween: _tween.kill()
	_preview.stop(); previewing = ""
