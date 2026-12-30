extends Node
## The account client against a real auth server and database (supabase/tests/stack.sh starts them).
## Every "phone" has its own save and session, so two of them can be one player.
var _fail := 0
var _n := 0
var _phones := {}
var _now := ""
func ok(c: bool, what: String) -> void:
	_n += 1; print("ok    " if c else "FAIL  ", what)
	if not c: _fail += 1

func phone(n: String) -> void:
	if _now != "": _phones[_now] = Save.data
	_now = n; var fresh: bool = not _phones.has(n); Save.data = _phones.get(n, Save.fresh()); Cloud.path = "user://test_phone_%s_%s.json" % [n, OS.get_process_id()]
	if fresh: DirAccess.remove_absolute(Cloud.path)
	Cloud.setup(OS.get_environment("SERVER_URL"), "test"); await get_tree().create_timer(0.25).timeout
func ask(where: String) -> Variant: return (await Cloud._send(HTTPClient.METHOD_GET, where, null)).data
func played(song: String, difficulty: String, laps: int, extra := {}) -> Run:
	var r := Run.new({"mode": "free", "id": "", "song": song, "difficulty": difficulty, "speed": 1.0, "mirror": false, "coins": 0}.merged(extra, true)); var secs := 0.0
	for l in laps:
		var n := r.next_lap(); secs += n.t[-1] / Run.rate_at(l)
		for i in n.size(): n.advance(n.t[i] - 0.001); n.tap(n.lane[i], n.t[i] + (0.07 if i % 5 == 0 else 0.01)); n.swipe_to(n.lane[i], n.swipe[i])
		n.advance(1e6)
	r.set_meta("secs", secs); return r
## The latest message's code, and an account made with it where the server asks for one.
func mailed() -> String:
	await get_tree().create_timer(0.4).timeout; var m := RegEx.create_from_string("\\b\\d{6,8}\\b").search(str(await ask("/test/mail")).get_slice("letter-spacing", 1)); return m.get_string() if m else ""
func join(mail: String, password: String) -> String:
	var why := await Cloud.register(mail, password)
	if why != "confirm_email": return why
	ok(await Cloud.confirm(mail, "000000", password) == "otp_expired", "a wrong code does not confirm"); return await Cloud.confirm(mail, await mailed(), password)
func rank_run(r: Run, wait := true) -> void:
	await Cloud.begin(r.job)
	if wait: await ask("/test/wait?secs=%f" % r.get_meta("secs"))
	await Cloud.submit(r)

func _ready() -> void:
	Save.path = "user://test_server_%d.json" % OS.get_process_id(); Save.data = Save.fresh(); await phone("a")
	ok(Cloud.on() and not Cloud.signed_in(), "a new phone is signed out")
	Save.data.name = "Sami"; Save.data.xp = 900; ok(await Cloud.join_guest() == "" and Cloud.guest(), "playing as a guest")
	ok(Cloud.me.name == "Sami" and Cloud.me.code.length() == 8, "the profile reaches the server"); ok(await Cloud.push_profile("DZ") == "" and Cloud.country() == "DZ", "the country")
	for x in [["night_pulse", "beginner", 1], ["night_pulse", "expert", 2], ["kalinka", "medium", 4]]:
		var r := played(x[0], x[1], x[2]); await rank_run(r); ok(int(Cloud.last_run.get("best", -1)) == r.score() and Cloud.last_run.rank == 1, "a fair run of %s %s x%d counts: %d" % [x[0], x[1], x[2], r.score()])
	await rank_run(played("kalinka", "expert", 1), false); ok(Cloud.last_run.is_empty(), "a run that took no time does not count")
	await rank_run(played("kalinka", "expert", 1, {"mode": "practice", "rate": 1.0})); ok(Cloud.last_run.is_empty(), "practice is never ranked")
	var c := Library.challenge("daily"); var cr := played(c.song, c.difficulty, 1, {"mode": "challenge", "id": c.id}); await rank_run(cr)
	var b: Dictionary = (await Cloud.rpc_call("board", {"p_board": Cloud.challenge_board(c), "p_scope": "country"})).data; ok(b.players == 1 and b.rows[0].name == "Sami" and int(b.rows[0].score) == cr.score(), "today's challenge board")
	Cloud._s.until = 0; var before: String = Cloud._s.refresh; await Cloud.refresh_me(); ok(Cloud._s.refresh != before and Cloud.signed_in(), "an old pass is renewed")
	Cloud._s.access = Cloud._s.access.left(-3) + "xxx"; ok((await Cloud.rpc_call("me")).ok, "a refused pass is renewed once")
	var id: String = Cloud._s.id; ok(await Cloud.register("sami@example.com", "short") == "weak_password", "a weak password is refused")
	ok(await join("sami@example.com", "correct horse 1") == "" and not Cloud.guest() and Cloud._s.id == id, "the guest keeps their account with an address")
	Save.data.xp = 1500; Save.data.owned.append("prism"); Save.touch(); await Cloud.sync(); ok(not Cloud._stale, "progress is sent")

	await phone("b"); Save.data.coins = 5000; Save.data.name = ""
	ok(await Cloud.sign_in("sami@example.com", "wrong password") == "invalid_credentials", "a wrong password"); ok(await Cloud.register("sami@example.com", "correct horse 1") in ["user_already_exists", "email_exists", "confirm_email"], "a taken address")
	await Cloud.join_guest(); ok(await Cloud.sign_in("sami@example.com", "correct horse 1") == "", "a guest on a second phone signs in")
	ok(Save.data.name == "Sami" and Save.data.xp == 1500 and "prism" in Save.data.owned and Save.data.coins == 5000, "both phones' progress is joined")
	b = (await Cloud.rpc_call("board", {"p_board": "total"})).data; ok(b.players == 1, "the left guest account is gone")
	Save.data.levels["oran_01"] = {"stars": 5, "score": 9}; Save.touch(); await Cloud.sync()
	await phone("a"); Save.data.levels["oran_02"] = {"stars": 4, "score": 8}; Save.touch(); await Cloud.sync(); ok(Save.data.levels.has("oran_01") and Save.data.levels.has("oran_02") and not Cloud._stale, "playing apart loses nothing")
	var code: String = Cloud.me.code

	await phone("c"); Save.data.name = "Lina"; ok(await join("lina@example.com", "another pass 2") == "", "a new account with an address"); await Cloud.push_profile("FR")
	ok((await Cloud.rpc_call("add_friend", {"p_code": code.to_lower()})).data == "sent", "a friend request")
	await rank_run(played("kalinka", "medium", 1)); ok(Cloud.last_run.rank == 2, "second place")
	await phone("a"); ok(int(Cloud.me.requests) == 1, "the request is announced"); var f: Array = (await Cloud.rpc_call("friend_list")).data; ok((await Cloud.rpc_call("accept_friend", {"p_other": f[0].id})).data == true, "accepted")
	b = (await Cloud.rpc_call("board", {"p_board": "total", "p_scope": "friends"})).data; ok(b.players == 2 and b.rows[0].name == "Sami" and b.rows[1].name == "Lina", "the friends board")

	ok(await Cloud.send_code("sami@example.com") == "", "a code for a forgotten password"); var sent := await mailed()
	await phone("d"); ok(await Cloud.use_code("sami@example.com", "000000", "new password 3") == "otp_expired", "a wrong code"); ok(sent != "" and await Cloud.use_code("sami@example.com", sent, "new password 3") == "", "the code sets a new password")
	ok(Save.data.xp == 1500, "and brings the progress"); ok(await Cloud.sign_out() == "" and not Cloud.signed_in(), "signing out"); ok(await Cloud.sign_in("sami@example.com", "new password 3") == "", "the new password works")
	await Cloud.sign_out(); ok(await Cloud.sign_in("lina@example.com", "another pass 2") == "" and Save.data.name == "Lina" and Save.data.xp < 1500, "another player on this phone gets their own progress")

	var url := Cloud.url; Cloud.url = "http://127.0.0.1:9"; Save.data.xp += 7; Save.touch(); await Cloud.sync(); ok(Cloud._stale and Cloud.signed_in(), "offline: progress waits, the player stays signed in")
	ok(await Cloud.sign_out() == "offline" and Cloud.signed_in(), "signing out waits for unsent progress"); Cloud.url = url; await Cloud.sync(); ok(not Cloud._stale, "sent once the network is back")
	ok(await Cloud.delete_account() == "" and not Cloud.signed_in(), "deleting the account"); ok(await Cloud.sign_in("lina@example.com", "another pass 2") == "invalid_credentials", "a deleted account is gone")
	await phone("c"); ok(not (await Cloud.rpc_call("me")).ok or Cloud.me.is_empty(), "its other phone cannot use it")
	for n in _phones: DirAccess.remove_absolute("user://test_phone_%s_%s.json" % [n, OS.get_process_id()])
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	print("%d checks, %d failed" % [_n, _fail]); get_tree().quit(1 if _fail else 0)
