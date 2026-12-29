class_name SongClock
extends RefCounted
## Song time that is smooth between audio mixes. The audio device is the master; the system
## clock only fills the gaps, so tiles can never drift away from the music.

var player: AudioStreamPlayer
var offset := 0.0  ## player calibration, seconds; positive = they hear the music late
var rate := 1.0    ## the song's playback speed
var _bias := 0.0
var _live := false
var _last := -INF
var _odd := 0  ## readings in a row that disagree strongly with the clock

func _ticks() -> float: return Time.get_ticks_usec() / 1000000.0 * rate

func _heard() -> float:
	# Position and mix age are two reads; if the audio thread mixes in between, they do not belong together.
	var pos := 0.0; var age := 0.0
	for attempt in 3:
		var before := AudioServer.get_time_since_last_mix(); pos = player.get_playback_position(); age = AudioServer.get_time_since_last_mix()
		if age >= before: break
	return pos + (age - AudioServer.get_output_latency()) * rate

func start(from := 0.0) -> void:
	player.pitch_scale = rate; player.play(from); _live = false; sync()

func sync() -> void:
	if not player.playing or player.stream_paused: return
	var want := _heard() - _ticks()
	if not _live: _bias = want; _live = true; _last = -INF
	elif absf(want - _bias) > 0.05:  # one wild reading is noise; several in a row mean the audio really stalled
		_odd += 1
		if _odd >= 4: _bias = want; _odd = 0
	else: _odd = 0; _bias += (want - _bias) * 0.06

## Never goes backwards while the song runs, even when a correction is negative.
func now() -> float:
	_last = maxf(_last, _ticks() + _bias)
	return _last - offset * rate
func pause(on: bool) -> void:
	player.stream_paused = on
	if not on: _live = false; sync()
