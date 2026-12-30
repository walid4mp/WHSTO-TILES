extends Node
## Player data on this device. Written to a temp file then swapped, with a backup, so a crash
## or a full disk never costs progress.

const VERSION := 1
signal touched
var path := "user://save.json"
var data := {}
var _dirty := false

func _enter_tree() -> void: load_file()

static func fresh() -> Dictionary:
	return {"version": VERSION, "name": "", "xp": 0, "coins": 200, "levels": {}, "songs": {}, "owned": ["electric", "stage_blue", "fx_shards"],
		"equipped": {"tile": "electric", "stage": "stage_blue", "fx": "fx_shards", "avatar": "av_star"}, "challenges": {}, "boost": {"wide_until": 0, "shields": 1}, "missions": {"day": 0, "progress": {}, "claimed": []}, "marathon": {"score": 0, "songs": 0}, "festival": {"id": "", "stars": {}, "claimed": false}, "duel": {"trophies": 0, "league": 0, "wins": 0, "plays": 0, "streak": 0, "song": ""}, "season": {"id": 0, "points": 0, "claimed": []}, "party": {"score": 0, "plays": 0}, "wheel": {"day": 0, "ad": 0}, "chests": 0, "favorites": [], "seen_help": false, "gift": {"day": 0, "streak": 0}, "ad_coins": {"day": 0, "taken": 0},
		"stats": {"plays": 0, "clears": 0, "notes": 0, "hit_weight": 0.0, "best_combo": 0, "full_combos": 0, "perfect_runs": 0, "gold": 0, "plus": 0, "swipes": 0}, "history": [], "claimed": [],
		"settings": {"locale": "", "music": 1.0, "sfx": 0.7, "haptics": true, "offset_ms": 0, "speed": 1.0, "lite": false, "shuffle": false}}

func load_file() -> void:
	data = fresh()
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p): continue
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if v is Dictionary and v.has("version"):
			_merge(data, v); return
		push_warning("Unreadable save, trying backup: " + p)

func _merge(into: Dictionary, from: Dictionary) -> void:
	for k in from:
		if into.get(k) is Dictionary and from[k] is Dictionary and not into[k].is_empty(): _merge(into[k], from[k])
		else: into[k] = from[k]

func touch() -> void:
	touched.emit()
	if not _dirty: _dirty = true; flush.call_deferred()

func flush() -> void:
	if not _dirty: return
	_dirty = false
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null: push_error("Cannot save: %d" % FileAccess.get_open_error()); return
	f.store_string(JSON.stringify(data)); f.flush(); var err := f.get_error(); f.close()
	if err != OK: _dirty = true; push_error("Save not written: %d" % err); return  # full disk: keep the last good file
	if FileAccess.file_exists(path): DirAccess.rename_absolute(path, path + ".bak")
	DirAccess.rename_absolute(path + ".tmp", path)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]: flush()
