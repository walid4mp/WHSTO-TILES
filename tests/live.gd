extends "res://tests/server.gd"
## A short check of the real server in data/server.json. Makes two guests, plays one real-length song and deletes both.
func open(n: String) -> void:
	if _now != "": _phones[_now] = Save.data
	_now = n; Save.data = _phones.get(n, Save.fresh()); Cloud.path = "user://live_%s.json" % n
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/server.json")); Cloud.setup(c.url, c.key); await get_tree().create_timer(1.0).timeout
func _ready() -> void:
	Save.path = "user://live_save.json"; Save.data = Save.fresh(); for n in ["a", "b"]: DirAccess.remove_absolute("user://live_%s.json" % n)
	await open("a"); Save.data.name = "TestA"; Save.data.xp = 77; ok(await Cloud.join_guest() == "" and Cloud.guest(), "guest account"); if not Cloud.signed_in(): get_tree().quit(1); return
	ok(await Cloud.push_profile("DZ") == "" and Cloud.me.name == "TestA" and Cloud.country() == "DZ" and not Cloud._stale, "profile and cloud save"); var code: String = Cloud.me.code
	var r := played("sugar_plum", "beginner", 1); await Cloud.begin(r.job); await Cloud.submit(r); ok(Cloud.last_run.is_empty(), "an instant score is refused")
	var c := Library.challenge("daily"); await Cloud.begin({"mode": "challenge", "id": c.id, "song": c.song, "difficulty": c.difficulty}); ok(Cloud._run != "", "today's challenge is open on the server too")
	await Cloud.begin(r.job); await get_tree().create_timer(57.0).timeout; await Cloud.submit(r); ok(int(Cloud.last_run.get("best", 0)) == r.score(), "a score of real length counts: %d" % r.score())
	for s in ["world", "country"]: var b: Dictionary = (await Cloud.rpc_call("board", {"p_board": "total", "p_scope": s})).data; ok(b.rows.any(func(x): return x.me and x.name == "TestA"), "the %s ranking" % s)
	Cloud._s.until = 0; await Cloud.refresh_me(); ok(Cloud.signed_in() and not Cloud.me.is_empty(), "the pass is renewed")
	await open("b"); Save.data.name = "TestB"; ok(await Cloud.join_guest() == "" and (await Cloud.rpc_call("add_friend", {"p_code": code})).data == "sent", "a second guest sends a friend request"); ok(await Cloud.delete_account() == "", "delete the second guest")
	await open("a"); ok(Save.data.xp == 77 and await Cloud.delete_account() == "" and not Cloud.signed_in(), "delete the first guest")
	for n in ["a", "b"]: DirAccess.remove_absolute("user://live_%s.json" % n)
	for p in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(Save.path + p)
	print("%d checks, %d failed" % [_n, _fail]); get_tree().quit(1 if _fail else 0)
