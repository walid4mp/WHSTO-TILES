extends Node
## Everything that changes the player: results, unlocks, coins, gifts, achievements.

signal changed
const GIFTS := [50, 80, 120, 200, 250, 300, 600]
const ACHIEVEMENTS := [["stars_30", "star", 30], ["stars_100", "star", 100], ["plays_25", "music", 25], ["combo_100", "play", 100], ["combo_300", "play", 300], ["full_combo", "check", 1], ["all_perfect", "crown", 1], ["streak_7", "gift", 7], ["gold_200", "coin", 200], ["marathon_5", "marathon", 5], ["duel_10", "duel", 10], ["plus_1000", "check", 1000]]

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

func is_favorite(song: String) -> bool: return song in Save.data.favorites
func toggle_favorite(song: String) -> void:
	if is_favorite(song): Save.data.favorites.erase(song)
	else: Save.data.favorites.append(song)
	Save.touch(); changed.emit()

## Every open song in a new order, starting gently.
func marathon_job() -> Dictionary:
	var list := Library.songs.filter(func(s): return song_open(s)).map(func(s): return s.id); list.shuffle()
	return {"mode": "marathon", "id": "", "song": list[0], "playlist": list, "difficulty": "beginner", "speed": 1.0, "mirror": false, "coins": 0}

## This festival's progress: {id, stars: {stage: n}, claimed}.
func festival_state(id: String) -> Dictionary:
	if Save.data.festival.id != id: Save.data.festival = {"id": id, "stars": {}, "claimed": false}
	return Save.data.festival
func festival_stars(id: String) -> int: return festival_state(id).stars.values().reduce(func(a, n): return a + int(n), 0)
func festival_open(id: String, stage: int) -> bool: return stage == 0 or festival_state(id).stars.has(str(stage - 1))
const FESTIVAL_COINS := 500
const FESTIVAL_SHIELDS := 2
func claim_festival(id: String) -> bool:
	if festival_state(id).claimed or festival_stars(id) < Library.FESTIVAL_GOAL: return false
	Save.data.festival.claimed = true; Save.data.boost.shields = shields() + FESTIVAL_SHIELDS; add_coins(FESTIVAL_COINS); return true

## One chest for every 20 tour stars; every third also holds a shield.
const CHEST_STARS := 20
func chests_waiting() -> int: return total_stars() / CHEST_STARS - int(Save.data.chests)
func open_chest() -> Dictionary:
	if chests_waiting() <= 0: return {}
	Save.data.chests = int(Save.data.chests) + 1; var n := int(Save.data.chests); var out := {"coins": mini(300, 80 + 20 * n), "shields": 1 if n % 3 == 0 else 0}
	Save.data.boost.shields = shields() + out.shields; add_coins(out.coins); return out

const LEAGUE_COINS := 200  ## for each league reached for the first time
## Settles a duel: {won, rival, delta, trophies, league, league_up, coins}.
func _finish_duel(score: int, rival: int) -> Dictionary:
	var u: Dictionary = Save.data.duel; var won := score > rival; var was := int(u.trophies); u.trophies = Duel.after(was, won); u.plays = int(u.plays) + 1; u.streak = int(u.streak) + 1 if won else 0
	var l := Duel.league(int(u.trophies)); var up: bool = l > int(u.league); var coins := Duel.coins(l) if won else 0
	if won: u.wins = int(u.wins) + 1; Missions.duel_won(today())
	if up: u.league = l; coins += LEAGUE_COINS
	return {"won": won, "rival": rival, "delta": int(u.trophies) - was, "trophies": int(u.trophies), "league": l, "league_up": up, "coins": coins}

## job: {mode: level|free|challenge|festival|marathon|duel|party, id, song, difficulty, speed, mirror, coins}
func finish(job: Dictionary, r: Run, rival := 0) -> Dictionary:
	var d: Dictionary = Save.data
	var score := r.score(); var stars := r.stars(); var won := stars > 0; var crowns := r.crowns()
	var duel := _finish_duel(score, rival) if job.mode == "duel" else {}
	var long: bool = job.mode in ["marathon", "party"]; var key: String = job.song + "/" + job.difficulty
	var old: Dictionary = {"score": d[job.mode].score} if long else best(job.song, job.difficulty)
	var before := int(old.get("score", 0)); var had := int(old.get("stars", 0)); var bonus := 0; var first := false
	if job.mode == "level": had = level_stars(job.id); bonus = int(job.coins)
	if job.mode == "festival": had = int(festival_state(job.festival).stars.get(str(job.stage), 0)); bonus = int(job.coins)
	var gain := Rules.rewards(score, stars, had, maxi(0, crowns - int(old.get("crowns", 0))), bonus)
	if job.mode == "challenge" and won:
		if not d.challenges.has(job.id): gain.coins += int(job.coins); first = true
		d.challenges[job.id] = maxi(score, int(d.challenges.get(job.id, 0)))
	if job.mode == "festival" and won: d.festival.stars[str(job.stage)] = maxi(stars, had)
	if job.mode == "party": d.party = {"score": maxi(score, before), "plays": int(d.party.plays) + 1}; Missions.party(today())
	if job.mode == "marathon" and won: d.marathon = {"score": maxi(score, before), "songs": maxi(r.songs_done(), int(d.marathon.songs))}
	if job.mode == "level" and won:
		var l: Dictionary = d.levels.get(job.id, {"stars": 0, "score": 0})
		d.levels[job.id] = {"stars": maxi(stars, int(l.stars)), "score": maxi(score, int(l.score)), "crowns": maxi(crowns, int(l.get("crowns", 0)))}
	var top := {"score": before, "accuracy": old.get("accuracy", 0.0), "combo": old.get("combo", 0)}
	if score > before: top = {"score": score, "accuracy": r.accuracy(), "combo": r.best_combo()}
	if won and not long: d.songs[key] = top.merged({"stars": maxi(stars, int(old.get("stars", 0))), "crowns": maxi(crowns, int(old.get("crowns", 0)))})
	var g := r.grade()
	if won and not long and Rules.GRADES.find(g) > Rules.GRADES.find(old.get("grade", "")): d.songs[key].grade = g
	elif won and not long and old.has("grade"): d.songs[key].grade = old.grade
	if not duel.is_empty(): gain.coins += duel.coins; d.duel.song = job.song
	var points := Season.add(Season.earned(r, duel.get("won", false)) + (40 if first else 0))
	var lv := int(player().level)
	var gold := r.gold(); gain.coins += gold * Rules.GOLD_COINS
	d.xp += gain.xp; d.coins += gain.coins
	var s: Dictionary = d.stats; var first_lap := r.laps[0]
	s.plays += 1; s.gold += gold; s.plus += r.plus(); s.swipes += r.swipes(); s.notes += r.hits(); s.hit_weight += r.accuracy() * r.hits(); s.best_combo = maxi(int(s.best_combo), r.best_combo())
	if won: s.clears += 1
	if first_lap.progress() >= 1.0 and first_lap.revived == 0:
		s.full_combos += 1
		if first_lap.counts[0] == first_lap.size(): s.perfect_runs += 1
	d.history.push_front({"song": job.song, "difficulty": job.difficulty, "score": score, "stars": stars, "crowns": crowns, "at": int(Time.get_unix_time_from_system())})
	if d.history.size() > 30: d.history.resize(30)
	Missions.record(r, today())
	Save.touch(); changed.emit()
	return {"score": score, "stars": stars, "crowns": crowns, "won": won, "record": won and score > before, "gap": score - before, "had": before, "xp": gain.xp, "coins": gain.coins, "gold": gold, "level_up": int(player().level) > lv, "challenge_done": first, "grade": g, "duel": duel, "season": points}

func add_coins(n: int) -> void: Save.data.coins += n; Save.touch(); changed.emit()

const AD_COINS := 60
const AD_COINS_A_DAY := 5
func ad_coins_left(day := today()) -> int:
	var a: Dictionary = Save.data.ad_coins
	return AD_COINS_A_DAY if day > int(a.day) else AD_COINS_A_DAY - int(a.taken) if day == int(a.day) else 0
func take_ad_coins(day := today()) -> int:
	if ad_coins_left(day) <= 0: return 0
	var a: Dictionary = Save.data.ad_coins; Save.data.ad_coins = {"day": day, "taken": int(a.taken) + 1 if int(a.day) == day else 1}
	add_coins(AD_COINS); return AD_COINS

func owns(id: String) -> bool: return id in Save.data.owned or Library.item(id).get("price", 1) == 0
## What the next song is played on: the chosen stage, or any owned one when shuffling.
func stage_now() -> Dictionary:
	if not Save.data.settings.shuffle: return equipped("stage")
	return Library.shop.filter(func(x): return x.kind == "stage" and owns(x.id)).pick_random()
func equipped(kind: String) -> Dictionary: return Library.item(Save.data.equipped[kind])

## Helpers: [id, minutes of wide touch, shields, price]
const HELPERS := [["wide_15", 15, 0, 200], ["wide_60", 60, 0, 600], ["shield_1", 0, 1, 150], ["shield_3", 0, 3, 400]]
const AD_WIDE_MINUTES := 5
func wide_left() -> int: return maxi(0, int(Save.data.boost.wide_until) - int(Time.get_unix_time_from_system()))
func add_wide(minutes: int) -> void:
	Save.data.boost.wide_until = int(Time.get_unix_time_from_system()) + wide_left() + minutes * 60; Save.touch(); changed.emit()
func shields() -> int: return int(Save.data.boost.shields)
func use_shield() -> bool:
	if shields() <= 0: return false
	Save.data.boost.shields = shields() - 1; Save.touch(); changed.emit(); return true
func buy_helper(id: String) -> bool:
	for h in HELPERS:
		if h[0] != id: continue
		if Save.data.coins < h[3]: return false
		Save.data.coins -= h[3]; Save.data.boost.shields = shields() + h[2]
		if h[1] > 0: add_wide(h[1])
		Save.touch(); changed.emit(); return true
	return false
func buy(id: String) -> bool:
	var it := Library.item(id)
	if owns(id) or it.is_empty() or it.has("season") or Save.data.coins < it.price: return false
	Save.data.coins -= it.price; Save.data.owned.append(id); equip(id); return true
func equip(id: String) -> void:
	if owns(id):
		if Library.item(id).kind == "stage": Save.data.settings.shuffle = false
		Save.data.equipped[Library.item(id).kind] = id; Save.touch(); changed.emit()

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
	return int({"full_combo": s.full_combos, "all_perfect": s.perfect_runs, "streak_7": Save.data.gift.streak, "gold_200": s.gold, "marathon_5": Save.data.marathon.songs, "duel_10": Save.data.duel.wins, "plus_1000": s.plus}[id])
func can_claim(a: Array) -> bool: return achievement_value(a[0]) >= a[2] and not a[0] in Save.data.claimed
func claim(a: Array) -> int:
	if not can_claim(a): return 0
	Save.data.claimed.append(a[0]); Save.data.coins += 200; Save.touch(); changed.emit(); return 200
