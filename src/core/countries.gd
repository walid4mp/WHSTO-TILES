class_name Countries
## ISO country codes with their names in the game's languages (from Unicode CLDR).
static var _all := []
static func all() -> Array:
	if _all.is_empty(): _all = JSON.parse_string(FileAccess.get_file_as_string("res://data/countries.json"))
	return _all
static func title(row: Array) -> String: return row[{"ar": 1, "fr": 3}.get(TranslationServer.get_locale(), 2)]
static func name_of(code: String) -> String:
	for r in all(): if r[0] == code: return title(r)
	return ""
## Names holding the words, the phone's own country first.
static func search(text: String) -> Array:
	var want := Library.fold(text); var home := OS.get_locale().get_slice("_", 1).left(2); var out := all().filter(func(r): return want == "" or r.any(func(x): return Library.fold(x).contains(want)))
	out.sort_custom(func(a, b): return a[0] == home if (a[0] == home) != (b[0] == home) else Library.fold(title(a)).naturalnocasecmp_to(Library.fold(title(b))) < 0); return out
