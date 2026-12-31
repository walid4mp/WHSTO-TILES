extends Node
## The player's account, cloud save and rankings, on a Supabase server (see docs/SERVER.md).
## Without an address in data/server.json `on()` is false and the game shows nothing of this.
## Nothing here ever holds up the game: every call may fail quietly and is tried again later.

signal changed           ## signed in or out, or the profile changed
signal ranked(out: Dictionary)
const SYNC_EVERY := 30.0
var url := ""
var key := ""
var mail := false        ## the server can send messages; until then the game offers guest accounts only
var path := "user://session.json"
var me := {}             ## the profile as the server knows it
var last_run := {}       ## what the server said about the latest run
var _s := {}             ## {access, refresh, until, id, email, rev}
var _stale := true
var _busy := false
var _wait := 0.0
var _run := ""
var _turn := 0            ## counts begun runs, so a late answer never lands on the next one
var _sent := ""          ## name and picture the server has
var _renewing := false
signal _renewed

func _ready() -> void:
	Save.touched.connect(touched)
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/server.json")); mail = c.email; setup(c.url, c.key)
func setup(address: String, public_key: String) -> void:
	url = address.trim_suffix("/"); key = public_key; _s = {}; me = {}; _sent = ""; _stale = true; _turn += 1; _run = ""
	if on() and FileAccess.file_exists(path):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if v is Dictionary: _s = v
	set_process(on())
	if signed_in(): refresh_me()

func on() -> bool: return url != ""
func signed_in() -> bool: return _s.get("refresh", "") != ""
func guest() -> bool: return signed_in() and _s.get("email", "") == ""
func email() -> String: return _s.get("email", "")

func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or not signed_in(): return
	_wait = SYNC_EVERY
	if me.is_empty(): refresh_me()
	elif _sent != _look(): push_profile(country())
	if _stale: sync()
func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_PAUSED and on() and signed_in() and _stale: sync()

# ---------- requests

## {ok, code, data, why}. why: "" or a short name for the reason, "offline" when no answer came.
func _send(method: int, where: String, body: Variant, token := "") -> Dictionary:
	var h := HTTPRequest.new(); h.timeout = 12.0; add_child(h)
	var head := ["apikey: " + key, "Content-Type: application/json"]
	if token != "": head.append("Authorization: Bearer " + token)
	if h.request(url + where, head, method, "" if body == null else JSON.stringify(body)) != OK: h.queue_free(); return {"ok": false, "code": 0, "data": null, "why": "offline"}
	var r: Array = await h.request_completed; h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS: return {"ok": false, "code": 0, "data": null, "why": "offline"}
	var text: String = r[3].get_string_from_utf8(); var data: Variant = JSON.parse_string(text) if text != "" else null; var good: bool = r[1] >= 200 and r[1] < 300
	return {"ok": good, "code": r[1], "data": data, "why": "" if good else str(data.get("error_code", data.get("code", "server"))) if data is Dictionary else "server"}

func _token() -> String:
	if not signed_in(): return ""
	if float(_s.until) - Time.get_unix_time_from_system() > 60.0: return _s.access
	if _renewing: await _renewed; return _s.get("access", "")
	_renewing = true; var used: String = _s.refresh; var r := await _send(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token", {"refresh_token": used})
	if _s.get("refresh", "") == used:
		if r.ok: _keep(r.data)
		elif r.code >= 400 and r.code < 500 and r.code != 429: _forget()  # the server no longer knows this device
	_renewing = false; _renewed.emit(); return _s.get("access", "") if r.ok else ""

func _auth(method: int, where: String, body: Variant) -> Dictionary:
	var t: String = await _token()
	if t == "": return {"ok": false, "code": 0, "data": null, "why": "offline" if signed_in() else "signed_out"}
	var r := await _send(method, where, body, t)
	if r.code != 401: return r
	_s.until = 0; t = await _token()  # the phone's clock may be wrong: ask for a new pass once
	return r if t == "" else await _send(method, where, body, t)
func rpc_call(name_: String, a := {}) -> Dictionary: return await _auth(HTTPClient.METHOD_POST, "/rest/v1/rpc/tiles_" + name_, a)

# ---------- account

func _keep(d: Dictionary) -> void:
	var u: Dictionary = d.user; var same: bool = _s.get("id", "") == u.id
	_s = {"access": d.access_token, "refresh": d.refresh_token, "until": Time.get_unix_time_from_system() + float(d.expires_in), "id": u.id, "email": str(u.get("email", "")), "rev": _s.get("rev", 0) if same else 0, "owner": _s.get("owner", "")}
	_store()
func _store() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(_s))
## Keeps only whose progress is on this device, so another account never inherits it.
func _forget() -> void: _s = {"owner": _s.get("owner", "")}; me = {}; last_run = {}; _run = ""; _sent = ""; _stale = true; _store(); changed.emit()

func _enter(r: Dictionary) -> String:
	if not r.ok: return r.why
	if not (r.data is Dictionary and r.data.has("access_token")): return "confirm_email"
	_keep(r.data); _wait = SYNC_EVERY; await sync(); await refresh_me()
	if _sent != _look() and not me.is_empty(): await push_profile(country())
	changed.emit(); return ""
func join_guest() -> String: return await _enter(await _send(HTTPClient.METHOD_POST, "/auth/v1/signup", {"data": {}}))
## A guest keeps their account and adds the address to it.
func register(mail: String, password: String) -> String:
	if not guest(): return await _enter(await _send(HTTPClient.METHOD_POST, "/auth/v1/signup", {"email": mail, "password": password}))
	var r := await _auth(HTTPClient.METHOD_PUT, "/auth/v1/user", {"email": mail, "password": password})
	if not r.ok: return r.why
	if str(r.data.get("email", "")) != mail.to_lower(): return "confirm_email"
	_s.email = str(r.data.email); _s.owner = _s.id; _store(); changed.emit(); return ""
## After "confirm_email": the code from the message finishes `register`.
func confirm(mail: String, code: String, password: String) -> String:
	var r := await _send(HTTPClient.METHOD_POST, "/auth/v1/verify", {"type": "email_change" if guest() else "signup", "email": mail, "token": code}); var was_guest := guest()
	if not r.ok: return r.why
	var why := await _enter(r)
	if why != "" or not was_guest: return why
	why = (await _auth(HTTPClient.METHOD_PUT, "/auth/v1/user", {"password": password})).why
	return "" if why == "same_password" else why  # the first request already set it
func sign_in(mail: String, password: String) -> String: return await _join(await _send(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=password", {"email": mail, "password": password}))
## A guest who enters an existing account brings their progress; the empty guest account is removed.
func _join(r: Dictionary) -> String:
	var old: String = await _token() if guest() and r.ok else ""; var id: String = _s.get("id", ""); var why := await _enter(r)
	if why == "" and old != "" and not _stale and _s.get("id", "") != id: await _send(HTTPClient.METHOD_POST, "/rest/v1/rpc/tiles_delete_me", {}, old)
	return why
func send_code(mail: String) -> String: return (await _send(HTTPClient.METHOD_POST, "/auth/v1/recover", {"email": mail})).why
func use_code(mail: String, code: String, password: String) -> String:
	var why := await _join(await _send(HTTPClient.METHOD_POST, "/auth/v1/verify", {"type": "recovery", "email": mail, "token": code}))
	return why if why != "" else (await _auth(HTTPClient.METHOD_PUT, "/auth/v1/user", {"password": password})).why
## Refuses with "offline" while there is progress the server has not seen, unless forced.
func sign_out(force := false) -> String:
	if _stale: await sync()
	if _stale and not force: return "offline"
	var t: String = await _token(); _forget()
	if t != "": await _send(HTTPClient.METHOD_POST, "/auth/v1/logout?scope=local", {}, t)
	return ""
func delete_account() -> String:
	var r := await rpc_call("delete_me")
	if r.ok: _s.owner = ""; _forget()
	return r.why

func refresh_me() -> void:
	var r := await rpc_call("me")
	if r.ok: me = r.data; _sent = "%s|%s" % [me.name, me.avatar] if _sent == "" else _sent; changed.emit()
func country() -> String: return str(me.country) if me.get("country") != null else ""
func _look() -> String: return "%s|%s" % [Save.data.name, Save.data.equipped.avatar]
func push_profile(land: String) -> String:
	var look := _look(); var r := await rpc_call("set_profile", {"p_name": Save.data.name, "p_avatar": Save.data.equipped.avatar, "p_country": land})
	if r.ok: _sent = look; await refresh_me()
	return r.why

# ---------- cloud save

func touched() -> void: _stale = true
## Sends this device's progress; when another device was faster, joins both and sends again.
func sync() -> void:
	if _busy or not signed_in(): return
	_busy = true; var who: String = _s.id
	if _s.get("owner", "") not in ["", who]:  # someone else's progress is on this device: put it aside, take this player's
		var g := await rpc_call("push_save", {"p_rev": -1, "p_data": {}})
		if not g.ok or _s.get("id", "") != who: _busy = false; return
		var clean := Save.fresh(); clean.settings = Save.data.settings; _replace(Merge.saves(clean, g.data.get("data", {}))); _s.rev = int(g.data.rev); _s.owner = who; _store()
	for attempt in 4:
		_stale = false; var r := await rpc_call("push_save", {"p_rev": int(_s.get("rev", 0)), "p_data": Save.data})
		if not r.ok or _s.get("id", "") != who: _stale = true; break
		_s.rev = int(r.data.rev)
		if not guest(): _s.owner = who
		_store()
		if r.data.ok: break
		if r.data.has("data"): _replace(Merge.saves(Save.data, r.data.data))
	_busy = false
## Changes the save in place: settings stay the same object, for screens that hold on to it.
func _replace(d: Dictionary) -> void:
	for k in d: if k != "settings": Save.data[k] = d[k]
	Save.touch(); Game.changed.emit()

# ---------- rankings

const RANKED := ["level", "free", "challenge", "festival"]
func begin(job: Dictionary) -> void:
	_run = ""; last_run = {}; _turn += 1; var turn := _turn
	if not signed_in() or not job.mode in RANKED: return
	var a := {"p_song": job.song, "p_difficulty": job.difficulty}
	if job.mode == "challenge": a.p_challenge = job.id
	var r := await rpc_call("start_run", a)
	if r.ok and turn == _turn: _run = str(r.data)
func submit(r: Run) -> void:
	var id := _run; _run = ""; var turn := _turn
	if id == "" or not r.job.mode in RANKED: return
	var x := await rpc_call("finish_run", {"p_run": id, "p_counts": r.counts(), "p_score": r.score(), "p_combo": r.best_combo()})
	if x.ok and x.data.ok and turn == _turn: last_run = x.data; ranked.emit(last_run)
static func board_of(song: String, difficulty: String) -> String: return "song:%s:%s" % [song, difficulty]
static func challenge_board(c: Dictionary) -> String: return "%s:%s:%s" % [str(c.id).replace("_", ":"), c.song, c.difficulty]
