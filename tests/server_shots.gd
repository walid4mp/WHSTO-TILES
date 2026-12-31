extends Node
## Screenshots of the account and ranking screens against the local test server: ... server_shots.tscn -- <out dir> <locale>
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var out: String = a[0]; var loc: String = a[1]; Save.path = "user://shots_server_%s.json" % loc; Save.data = Save.fresh(); Save.data.settings.locale = loc; Save.data.seen_help = true; Save.data.name = "سامي" if loc == "ar" else "Sami"; Save.data.xp = 9000; Save.data.coins = 12480
	Cloud.path = "user://shots_session_%s.json" % loc; DirAccess.remove_absolute(Cloud.path); Cloud.setup(OS.get_environment("SERVER_URL"), "test")
	Cloud.mail = false; var main: Control = load("res://scenes/main.tscn").instantiate(); add_child(main); await wait(0.8); await snap(out, "1home"); main.show_screen("me"); await wait(0.6); await snap(out, "2me_off")
	main.show_screen("account"); await wait(0.6); await snap(out, "2nomail"); Cloud.mail = true
	for p in ["", "register", "login"]: main.show_screen("account", {"page": p}); await wait(0.6); await snap(out, "3account_" + p)
	main.screen._try(Cloud.sign_in.bind("x@example.com", "wrong password"), func(): pass); await wait(0.8); await snap(out, "3account_wrong")
	await Cloud.join_guest(); main.show_screen("ranking"); await wait(0.8); await snap(out, "4rank_total")
	main.screen.scope = "country"; main.reload(); await wait(0.8); await snap(out, "4rank_nocountry"); await Cloud.push_profile("DZ"); main.reload(); await wait(0.8); await snap(out, "4rank_country")
	main.screen.scope = "friends"; main.reload(); await wait(0.8); await snap(out, "4rank_friends"); main.screen.scope = "world"; main.screen.kind = "daily"; main.reload(); await wait(0.8); await snap(out, "4rank_daily")
	main.show_screen("account", {"page": "country"}); await wait(0.8); await snap(out, "5country"); main.show_screen("account"); await wait(0.9); await snap(out, "6account_in"); Cloud.mail = false; main.reload(); await wait(0.9); await snap(out, "6nomail"); Cloud.mail = true
	var list: Array = (await Cloud.rpc_call("board", {"p_board": "total"})).data.rows; main.show_screen("ranking"); await wait(0.6); main.screen._report(list[0]); await wait(0.4); await snap(out, "7report"); main.close_dialog()
	main.play({"mode": "free", "song": "kalinka", "difficulty": "medium", "speed": 1.0, "mirror": false, "coins": 0, "id": ""}); await wait(1.2); var pl: Control = main.screen
	for l in 2:
		var r: Round = pl.run.now()
		for i in r.size(): r.advance(r.t[i] - 0.001); r.tap(r.lane[i], r.t[i]); r.swipe_to(r.lane[i], r.swipe[i])
		r.advance(1e6); if l == 0: pl.run.next_lap()
	await Cloud._send(HTTPClient.METHOD_GET, "/test/wait?secs=900", null); pl._finish(); await wait(2.4); await snap(out, "8results"); main.show_screen("ranking", {"board": "song:kalinka:medium"}); await wait(0.8); await snap(out, "9rank_song"); main.show_screen("ranking"); await wait(0.8); await snap(out, "9rank_total"); main.show_screen("me"); await wait(0.6); await snap(out, "9me_in")
	get_tree().quit()
func wait(s: float) -> void:
	RenderingServer.render_loop_enabled = false; await get_tree().create_timer(s).timeout; RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
func snap(out: String, n: String) -> void: await get_tree().process_frame; RenderingServer.force_draw(); get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
