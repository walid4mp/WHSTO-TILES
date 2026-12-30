class_name Merge
## Joins two saves of the same player, for when two devices played apart. Nothing earned is lost.

static func saves(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	var o: Dictionary = Save.fresh(); _over(o, theirs); theirs = o; var m := mine.duplicate(true)
	for k in ["xp", "coins", "chests"]: m[k] = maxi(int(m[k]), int(theirs[k]))
	for k in ["owned", "claimed", "favorites"]: m[k] = _union(m[k], theirs[k])
	for k in ["levels", "songs", "challenges"]:
		for id in theirs[k]: m[k][id] = _best(m[k][id], theirs[k][id]) if m[k].has(id) else theirs[k][id]
	for k in ["stats", "marathon", "party", "boost"]: m[k] = _best(m[k], theirs[k])
	if int(theirs.duel.plays) > int(m.duel.plays): m.duel = theirs.duel
	m.missions = _latest(m.missions, theirs.missions, "day"); m.season = _latest(m.season, theirs.season, "id")
	for k in ["gift", "ad_coins", "wheel"]: m[k] = _latest(m[k], theirs[k], "day")
	var a := int(str(m.festival.id).get_slice("_", 1)); var b := int(str(theirs.festival.id).get_slice("_", 1))
	if b > a: m.festival = theirs.festival
	elif b == a and m.festival.id != "": m.festival = {"id": m.festival.id, "stars": _best(m.festival.stars, theirs.festival.stars), "claimed": m.festival.claimed or theirs.festival.claimed}
	if m.history.is_empty(): m.history = theirs.history
	if m.name == "": m.name = theirs.name; m.equipped = theirs.equipped  # a fresh device takes the look along
	m.seen_help = m.seen_help or theirs.seen_help
	return m

static func _over(into: Dictionary, from: Dictionary) -> void:
	for k in into:
		if into[k] is Dictionary and from.get(k) is Dictionary:
			if into[k].is_empty(): into[k] = from[k].duplicate(true)
			else: _over(into[k], from[k])
		elif from.has(k) and (typeof(from[k]) == typeof(into[k]) or (into[k] is int and from[k] is float) or (into[k] is float and from[k] is int)): into[k] = from[k].duplicate(true) if from[k] is Array else from[k]
static func _union(a: Array, b: Array) -> Array:
	var o := a.duplicate()
	for x in b: if not x in o: o.append(x)
	return o
## The higher number for every key; grades by their order.
static func _best(a: Variant, b: Variant) -> Variant:
	if a is Dictionary and b is Dictionary:
		var o: Dictionary = a.duplicate(true)
		for k in b: o[k] = _best(o[k], b[k]) if o.has(k) else b[k]
		return o
	if a is String and b is String: return b if Rules.GRADES.find(b) > Rules.GRADES.find(a) else a
	return b if (a is int or a is float) and (b is int or b is float) and b > a else a
## The later period wins; within one period, both sides' progress counts.
static func _latest(a: Dictionary, b: Dictionary, key: String) -> Dictionary:
	if int(a[key]) != int(b[key]): return a if int(a[key]) > int(b[key]) else b
	var o: Dictionary = _best(a, b)
	if o.has("claimed"): o.claimed = _union(a.claimed, b.claimed)
	return o
