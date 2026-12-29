extends Node
## Everything that changes the player: results, unlocks, coins, gifts, achievements.

signal changed
const GIFTS := [50, 80, 120, 200, 250, 300, 600]
const ACHIEVEMENTS := [["stars_30", "star", 30], ["stars_100", "star", 100], ["plays_25", "music", 25], ["combo_100", "play", 100], ["combo_300", "play", 300], ["full_combo", "check", 1], ["all_perfect", "crown", 1], ["streak_7", "gift", 7]]

func total_stars() -> int:
	var n := 0
	for k in Save.data.levels: n += int(Save.data.levels[k].stars)
	return n
func level_stars(id: String) -> int: return int(Save.data.levels.get(id, {}).get("stars", 0))
func city_open(c: Dictionary) -> bool: return total_stars() >= int(c.stars)
func song_open(s: Dictionary) -> bool: return total_stars() >= int(s.stars)
func level_open(l: Dictionary) -> bool:
	if not city_open(Library.find(Library.cities, l.city)): return false
	var before := Library.in_city(l.city).filter(func(x): return x.number < l.number)
	return before.is_empty() or level_stars(before[-1].id) > 0
func current_level() -> Dictionary:
	var last: Dictionary = Library.levels[0]
	for l in Library.levels:
		if level_open(l):
			last = l
			if level_stars(l.id) == 0: return l
	return last
func best(song: String, difficulty: String) -> Dictionary: return Save.data.songs.get(song + "/" + difficulty, {})
func player() -> Dictionary: return Rules.level_of(int(Save.data.xp))

## job: {mode: level|free|challenge, id, song, difficulty, speed, mirror, coins}
func finish(job: Dictionary, r: Round) -> Dictionary:
	var d: Dictionary = Save.data
	var score := r.score(); var won := not r.failed
	var stars := Rules.stars(score) if won else 0
	var key: String = job.song + "/" + job.difficulty
	var old := best(job.song, job.difficulty)
	var before := int(old.get("score", 0)); var had := int(old.get("stars", 0)); var bonus := 0; var first := false
	if job.mode == "level": had = level_stars(job.id); bonus = int(job.coins)
	var gain := Rules.rewards(score, stars, had, bonus)
	if job.mode == "challenge" and stars > 0 and not d.challenges.has(job.id):
		gain.coins += int(job.coins); first = true
	if job.mode == "challenge": d.challenges[job.id] = maxi(score, int(d.challenges.get(job.id, 0))) if stars > 0 or d.challenges.has(job.id) else 0
	if d.challenges.get(job.get("id", ""), 1) == 0: d.challenges.erase(job.id)
	if job.mode == "level" and stars > 0:
		var l: Dictionary = d.levels.get(job.id, {"stars": 0, "score": 0})
		d.levels[job.id] = {"stars": maxi(stars, int(l.stars)), "score": maxi(score, int(l.score))}
	if won and score > before: d.songs[key] = {"score": score, "stars": stars, "accuracy": r.accuracy(), "combo": r.best_combo}
	var lv := int(player().level)
	d.xp += gain.xp; d.coins += gain.coins
	var s: Dictionary = d.stats; var hits: int = r.counts[0] + r.counts[1] + r.counts[2] + r.counts[3]
	s.plays += 1; s.notes += hits; s.hit_weight += r.accuracy() * hits; s.best_combo = maxi(int(s.best_combo), r.best_combo)
	if won:
		s.clears += 1
		if r.counts[3] == 0: s.full_combos += 1
		if r.counts[0] == r.size(): s.perfect_runs += 1
	d.history.push_front({"song": job.song, "difficulty": job.difficulty, "score": score, "stars": stars, "at": int(Time.get_unix_time_from_system())})
	if d.history.size() > 30: d.history.resize(30)
	Save.touch(); changed.emit()
	return {"score": score, "stars": stars, "won": won, "record": won and score > before, "gap": score - before, "had": before, "xp": gain.xp, "coins": gain.coins, "level_up": int(player().level) > lv, "challenge_done": first}

func owns(id: String) -> bool: return id in Save.data.owned
func equipped(kind: String) -> Dictionary: return Library.item(Save.data.equipped[kind])
func buy(id: String) -> bool:
	var it := Library.item(id)
	if owns(id) or it.is_empty() or Save.data.coins < it.price: return false
	Save.data.coins -= it.price; Save.data.owned.append(id); equip(id); return true
func equip(id: String) -> void:
	if owns(id): Save.data.equipped[Library.item(id).kind] = id; Save.touch(); changed.emit()

func today() -> int:  # local calendar day, so the gift renews at the player's midnight
	return int(Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system())) / 86400
func gift(day := today()) -> Dictionary:
	var g: Dictionary = Save.data.gift
	var streak := int(g.streak) if day - int(g.day) <= 1 else 0
	return {"ready": day > int(g.day), "step": streak % 7, "coins": GIFTS[streak % 7]}
func claim_gift(day := today()) -> int:
	var g := gift(day)
	if not g.ready: return 0
	var streak: int = int(Save.data.gift.streak) + 1 if day - int(Save.data.gift.day) == 1 else 1
	Save.data.gift = {"day": day, "streak": streak}; Save.data.coins += g.coins
	Save.touch(); changed.emit(); return g.coins

func achievement_value(id: String) -> int:
	var s: Dictionary = Save.data.stats
	if id.begins_with("stars"): return total_stars()
	if id.begins_with("plays"): return int(s.plays)
	if id.begins_with("combo"): return int(s.best_combo)
	return int({"full_combo": s.full_combos, "all_perfect": s.perfect_runs, "streak_7": Save.data.gift.streak}[id])
func can_claim(a: Array) -> bool: return achievement_value(a[0]) >= a[2] and not a[0] in Save.data.claimed
func claim(a: Array) -> int:
	if not can_claim(a): return 0
	Save.data.claimed.append(a[0]); Save.data.coins += 200; Save.touch(); changed.emit(); return 200
