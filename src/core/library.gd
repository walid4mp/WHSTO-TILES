extends Node
## Read-only catalogue: songs, charts, cities, levels and shop items, all from data files.

var songs: Array = []
var cities: Array = []
var levels: Array = []
var shop: Array = []
var _charts := {}

func _enter_tree() -> void:
	songs = read("res://data/songs.json")
	var l: Dictionary = read("res://data/levels.json")
	cities = l.cities; levels = l.levels
	shop = read("res://data/shop.json")

static func read(path: String) -> Variant:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v == null: push_error("Bad data file: " + path)
	return v

func find(list: Array, id: String) -> Dictionary:
	for x in list:
		if x.id == id: return x
	return {}
func song(id: String) -> Dictionary: return find(songs, id)
func level(id: String) -> Dictionary: return find(levels, id)
func item(id: String) -> Dictionary: return find(shop, id)
## Folds case, accents and the Arabic letters people type interchangeably.
static func fold(s: String) -> String:
	s = s.to_lower().strip_edges()
	for x in ["أا", "إا", "آا", "ةه", "ىي", "ée", "èe", "êe", "àa", "âa", "çc", "ôo", "îi", "ûu", "ùu"]: s = s.replace(x[0], x[1])
	for x in ["ً", "ٌ", "ٍ", "َ", "ُ", "ِ", "ّ", "ْ", "ـ", "'", "’", "-"]: s = s.replace(x, "")
	return s
## Songs whose title (in any language), id or artist holds every word. order: "" as in the gallery, "newest" or "new_to_me".
func search(words: String, genre := "all", order := "") -> Array:
	var w := fold(words).split(" ", false)
	var out := songs.filter(func(s):
		if genre != "all" and s.genre != genre and not (genre == "favorites" and Game.is_favorite(s.id)): return false
		if order == "new_to_me" and Rules.DIFFICULTIES.any(func(d): return not Game.best(s.id, d).is_empty()): return false
		var hay := fold(" ".join([s.id.replace("_", " "), tr(s.id), tr(s.artist)] + Array(TranslationServer.get_loaded_locales()).map(func(l): return TranslationServer.get_translation_object(l).get_message(s.id))))
		return Array(w).all(func(x): return x in hay))
	if order == "newest": out.sort_custom(func(a, b): return a.cover > b.cover)
	return out
func in_city(city: String) -> Array: return levels.filter(func(x): return x.city == city)
func level_after(id: String) -> Dictionary:
	for i in levels.size() - 1:
		if levels[i].id == id: return levels[i + 1]
	return {}
func chart(song_id: String, difficulty: String) -> Array:
	if not _charts.has(song_id): _charts[song_id] = read("res://data/charts/%s.json" % song_id)
	return _charts[song_id].charts[difficulty]
func audio(song_id: String) -> AudioStream: return load("res://audio/songs/%s.ogg" % song_id)
func cover(i: int) -> Texture2D: return load("res://art/covers/%d.webp" % i)

## The same daily and weekly challenge for everyone, derived from the UTC date.
func challenge(kind: String, unix := Time.get_unix_time_from_system()) -> Dictionary:
	var weekly := kind == "weekly"
	var span := 604800 if weekly else 86400
	var shift := 259200 if weekly else 0  # weeks start on Monday
	var n := int(unix + shift) / span
	var h := hash("%s:%d" % [kind, n])
	var s: Dictionary = songs[h % songs.size()]
	return {"id": "%s_%d" % [kind, n], "kind": kind, "song": s.id, "difficulty": ["advanced", "expert"][(h / 97) % 2] if weekly else ["beginner", "medium", "medium"][(h / 97) % 3],
		"speed": 1.1 if weekly else 1.0, "mirror": (h / 7) % 2 == 1, "coins": 600 if weekly else 150, "ends": (n + 1) * span - shift}


const FESTIVAL_SECONDS := 259200
const THEMES := ["hype", "oriental", "electro", "classical", "rhythm", "piano"]
const FESTIVAL_GOAL := 15  ## stars out of 25 that open the festival chest
## Five special stages around one kind of music, renewed every three days. Locked songs are playable here.
func festival(unix := Time.get_unix_time_from_system()) -> Dictionary:
	var n := int(unix) / FESTIVAL_SECONDS; var theme: String = THEMES[n % THEMES.size()]; var own := songs.filter(func(s): return s.genre == theme); var from := absi(hash("festival:%d" % n)) % own.size(); var out := []
	for i in 5:
		out.append({"id": "festival_%d_%d" % [n, i], "mode": "festival", "festival": "festival_%d" % n, "stage": i, "song": own[(from + i) % own.size()].id, "difficulty": ["beginner", "medium", "medium", "advanced", "expert"][i], "speed": [1.0, 1.0, 1.05, 1.1, 1.1][i], "mirror": i % 2 == 1, "coins": 60 + 20 * i})
	return {"id": "festival_%d" % n, "theme": theme, "stages": out, "ends": (n + 1) * FESTIVAL_SECONDS}
