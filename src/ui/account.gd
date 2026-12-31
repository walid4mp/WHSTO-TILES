extends VBoxContainer
## Signing in, the player's country and friends. args.page: "", register, login, code, forgot, reset or country.
var main: Control
var args := {}
var _v: VBoxContainer
var _note: Label
var _busy := false

static func why(code: String) -> String:
	return TranslationServer.translate({"offline": "e_offline", "invalid_credentials": "e_login", "user_already_exists": "e_taken", "email_exists": "e_taken", "weak_password": "e_weak", "validation_failed": "e_email", "email_address_invalid": "e_email", "otp_expired": "e_code",
		"over_request_rate_limit": "e_many", "over_email_send_rate_limit": "e_many", "email_not_confirmed": "e_confirm", "same_password": "e_same"}.get(code, "e_server"))

func _ready() -> void:
	add_theme_constant_override("separation", 14); var page: String = args.get("page", "")
	add_child(UI.header(tr({"register": "register", "login": "sign_in", "code": "confirm", "forgot": "forgot", "reset": "new_password", "country": "choose_country"}.get(page, "account_on" if Cloud.signed_in() else "account_off")), back))
	_v = UI.col(12); _note = UI.wrap(UI.label("", 14, 700, UI.PINK, true)); _note.hide()
	if page == "country": _countries(); return
	add_child(UI.scroll(UI.pad(_v)))
	if page != "": _form(page)
	elif Cloud.signed_in(): _account()
	else: _welcome()
func back() -> void: main.show_screen("account" if args.get("page", "") != "" else "me")
func go(page: String, more := {}) -> void: main.show_screen("account", {"page": page}.merged(more))

func say(text: String, good := false) -> void:
	_note.text = text; _note.visible = text != ""; _note.add_theme_color_override("font_color", UI.SKY if good else UI.PINK)
## Runs one request at a time; the note says what went wrong.
func _try(what: Callable, then: Callable) -> void:
	if _busy: return
	_busy = true; modulate.a = 0.6; say(""); var code: String = await what.call()
	if not is_inside_tree(): return
	_busy = false; modulate.a = 1.0
	if code == "": then.call()
	else: say(why(code))

func _welcome() -> void:
	var pic := UI.pic(preload("res://art/mascot.png"), 130, 146); var help := UI.wrap(UI.label(tr("join_guest_help"), 12, 500, UI.MUTE, true))
	UI.add(_v, [pic, UI.wrap(UI.label(tr("account_why"), 17, 700, Color.WHITE, true))])
	if Cloud.mail: UI.add(_v, [UI.button(tr("register"), go.bind("register"), {"h": 60, "size": 18}), UI.button(tr("have_account"), go.bind("login"), {"style": "soft"})])
	UI.add(_v, [UI.button(tr("join_guest"), func(): _try(Cloud.join_guest, main.show_screen.bind("account")), {"style": "soft"} if Cloud.mail else {"h": 60, "size": 18}), help, _note, UI.gap(4), UI.wrap(UI.label(tr("stored_note"), 12, 500, UI.MUTE, true)), Settings.legal(), UI.gap(10)])

func _form(page: String) -> void:
	var mail := UI.input(tr("email"), {"keys": LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS, "text": args.get("mail", "")}); mail.text_direction = Control.TEXT_DIRECTION_LTR if mail.text != "" else Control.TEXT_DIRECTION_AUTO
	var code := UI.input(tr("code"), {"keys": LineEdit.KEYBOARD_TYPE_NUMBER, "max": 8}); code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var word := UI.input(tr("password"), {"secret": true, "keys": LineEdit.KEYBOARD_TYPE_PASSWORD, "max": 72}); var home: Callable = main.show_screen.bind("account"); var act: Callable; var first := mail
	match page:
		"register":
			UI.add(_v, [mail, word]); act = func():
				if word.text.length() < 8: say(tr("e_weak")); return
				var m := mail.text.strip_edges(); var p := word.text; _busy = true; modulate.a = 0.6; say(""); var r := await Cloud.register(m, p)
				if not is_inside_tree(): return
				_busy = false; modulate.a = 1.0
				if r == "": home.call()
				elif r == "confirm_email": go("code", {"mail": m, "word": p})
				else: say(why(r))
		"login": UI.add(_v, [mail, word]); act = func(): _try(Cloud.sign_in.bind(mail.text.strip_edges(), word.text), home)
		"code": UI.add(_v, [UI.wrap(UI.label(tr("code_sent") % args.mail, 15, 500, Color.WHITE, true)), code]); first = code; act = func(): _try(Cloud.confirm.bind(args.mail, code.text.strip_edges(), args.word), home)
		"forgot": _v.add_child(mail); act = func(): _try(Cloud.send_code.bind(mail.text.strip_edges()), go.bind("reset", {"mail": mail.text.strip_edges()}))
		"reset":
			UI.add(_v, [UI.wrap(UI.label(tr("code_sent") % args.mail, 15, 500, Color.WHITE, true)), code, word]); first = code; act = func():
				if word.text.length() < 8: say(tr("e_weak"))
				else: _try(Cloud.use_code.bind(args.mail, code.text.strip_edges(), word.text), home)
	var run := func(): if not _busy: act.call()
	UI.add(_v, [_note, UI.button(tr({"register": "register", "login": "sign_in", "forgot": "send_code"}.get(page, "confirm")), run, {"h": 58, "size": 18})])
	if page == "login": _v.add_child(UI.button(tr("forgot"), go.bind("forgot"), {"style": "soft"}))
	if page == "register": _v.add_child(UI.wrap(UI.label(tr("stored_note"), 12, 500, UI.MUTE, true)))
	for e in [mail, code, word]:
		if e.get_parent(): e.text_submitted.connect(func(_t): run.call())
		else: e.queue_free()
	first.grab_focus.call_deferred()

func _account() -> void:
	if Cloud.me.is_empty(): _v.add_child(UI.label(tr("loading"), 15, 500, UI.MUTE, true)); _load_me(); return
	if Cloud.guest() and not Cloud.mail: _v.add_child(UI.wrap(UI.label(tr("join_guest_help"), 13, 500, UI.MUTE, true)))
	elif Cloud.guest(): var c := UI.card(Color("3a1fb8"), 20, Vector2(16, 14)); c.add_child(UI.add(UI.col(10), [UI.wrap(UI.label(tr("guest_keep"), 15, 700)), UI.button(tr("add_email"), go.bind("register"), {"h": 48}), UI.button(tr("have_account"), go.bind("login"), {"h": 44, "style": Color("52369f"), "size": 14})])); _v.add_child(c)
	else: _v.add_child(UI.number(Cloud.email(), 15, 600, UI.MUTE))
	var land := Cloud.country(); _v.add_child(UI.inside(UI.button("", go.bind("country"), {"style": UI.CARD2, "h": 56, "r": 16}), UI.add(UI.row(10), [UI.fit(UI.label(tr("country"), 15, 600)), UI.label(Countries.name_of(land) if land != "" else tr("choose_country"), 15, 700, UI.SKY), UI.icon(UI.onward(), 16, UI.MUTE)]), 16, 8))
	var copy: Button; copy = UI.button(tr("copy"), func(): DisplayServer.clipboard_set(Cloud.me.code); copy.text = tr("copied"), {"h": 42, "w": 84, "size": 14, "r": 13})
	var own := UI.card(UI.CARD2, 16, Vector2(16, 8)); own.add_child(UI.add(UI.row(12), [UI.fit(UI.label(tr("friend_code"), 15, 600)), UI.number(Cloud.me.code, 18, 800, UI.GOLD), copy])); _v.add_child(own)
	_v.add_child(UI.label(tr("friends_n"), 18, 700)); var box := UI.input(tr("friend_code_hint"), {"max": 8}); box.text_changed.connect(func(_t): var at := box.caret_column; box.text = box.text.to_upper(); box.caret_column = at)
	var send := func():
		if box.text.strip_edges() == "" or _busy: return
		_busy = true; var r := await Cloud.rpc_call("add_friend", {"p_code": box.text}); _busy = false
		if not is_inside_tree(): return
		if not r.ok: say(why(r.why)); return
		say(tr("f_" + r.data), r.data in ["sent", "accepted"])
		if r.data in ["sent", "accepted"]: box.text = ""; _friends()
	box.text_submitted.connect(func(_t): send.call()); _v.add_child(UI.add(UI.row(8), [UI.grow(box), UI.button(tr("add_friend"), send, {"h": 52, "w": 116, "size": 14, "r": 14})])); _v.add_child(_note)
	var list := UI.col(8); list.name = "list"; _v.add_child(list); _friends(); _v.add_child(UI.gap(14))
	_v.add_child(UI.add(UI.row(10), [UI.grow(UI.button(tr("sign_out"), _sign_out, {"style": "soft", "size": 14})), UI.grow(UI.button(tr("delete_account"), _delete, {"style": "soft", "size": 14, "fg": UI.PINK}))])); _v.add_child(UI.gap(10))
func _load_me() -> void:
	await Cloud.refresh_me()
	if not is_inside_tree(): return
	for c in _v.get_children(): c.queue_free(); _v.remove_child(c)
	_note = UI.wrap(UI.label("", 14, 700, UI.PINK, true)); _note.hide()
	if not Cloud.signed_in(): _welcome()
	elif Cloud.me.is_empty(): UI.add(_v, [UI.wrap(UI.label(tr("e_offline"), 15, 500, UI.MUTE, true)), UI.button(tr("try_again"), main.reload, {"style": "soft"})])
	else: _account()

func _friends() -> void:
	var r := await Cloud.rpc_call("friend_list")
	if not is_inside_tree(): return
	var list := _v.find_child("list", false, false)
	for c in list.get_children(): c.queue_free(); list.remove_child(c)
	if not r.ok: list.add_child(UI.wrap(UI.label(why(r.why), 14, 500, UI.MUTE, true))); return
	if r.data.is_empty(): list.add_child(UI.wrap(UI.label(tr("no_friends"), 14, 500, UI.MUTE, true)))
	for f in r.data:
		var line := UI.add(UI.row(10), [face(f.avatar), UI.fit(UI.label(f.name, 15, 700))]); var who: String = f.id
		if f.accepted: line.add_child(UI.number(UI.num(int(f.points)), 14, 700, UI.GOLD))
		elif f.incoming: line.add_child(UI.button(tr("accept"), func(): _answer("accept_friend", who), {"h": 40, "w": 76, "size": 13, "r": 12}))
		else: line.add_child(UI.label(tr("waiting"), 12, 500, UI.MUTE))
		line.add_child(UI.button("", func(): main.ask(tr("remove_friend_q") % f.name, tr("remove"), func(): _answer("remove_friend", who)), {"style": Color(1, 1, 1, 0.08), "h": 40, "w": 40, "r": 12, "icon": "close", "isize": 14, "fg": UI.MUTE}))
		var c := UI.card(UI.CARD, 16, Vector2(12, 7)); c.add_child(line); list.add_child(c)
func _answer(what: String, who: String) -> void:
	var r := await Cloud.rpc_call(what, {"p_other": who})
	if not r.ok and is_inside_tree(): say(why(r.why)); return
	await Cloud.refresh_me()
	if is_inside_tree(): _friends()
static func face(avatar: String, size := 40) -> Control:
	var it := Library.item(avatar); var c := UI.fill(Color.WHITE, Color.WHITE, size * 0.28, {"tex": load("res://art/%s.png" % it.icon) if it.get("kind", "") == "avatar" else preload("res://art/avatar.png")}); c.custom_minimum_size = Vector2(size, size); c.size_flags_vertical = SIZE_SHRINK_CENTER; return c

func _sign_out() -> void:
	main.ask(tr("sign_out_guest_q" if Cloud.guest() else "sign_out_q"), tr("sign_out"), func():
		if Cloud.guest(): await Cloud.sign_out(true)
		elif await Cloud.sign_out() != "": main.ask(tr("sign_out_lost_q"), tr("sign_out"), func(): await Cloud.sign_out(true); main.show_screen("me")); return
		main.show_screen("me"))
func _delete() -> void: main.ask(tr("delete_q"), tr("delete_account"), func(): _try(Cloud.delete_account, main.show_screen.bind("me")))

func _countries() -> void:
	var find := UI.input(tr("search_country"), {"max": 30}); add_child(UI.pad(find)); add_child(UI.pad(_note)); var list := ItemList.new(); list.size_flags_vertical = SIZE_EXPAND_FILL; list.add_theme_font_override("font", UI.font(600)); list.add_theme_font_size_override("font_size", 17); list.add_theme_constant_override("v_separation", 24)
	for s in ["panel", "focus", "selected", "selected_focus", "hovered", "hovered_selected", "hovered_selected_focus", "cursor", "cursor_unfocused"]: list.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	list.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED; add_child(UI.pad(list, 26)); list.get_parent().size_flags_vertical = SIZE_EXPAND_FILL; var codes := []
	var fill := func(t: String):
		list.clear(); codes.clear()
		if t == "" and Cloud.country() != "": list.add_item(tr("no_country")); codes.append("")
		for r in Countries.search(t): list.add_item(Countries.title(r)); codes.append(r[0])
	fill.call(""); find.text_changed.connect(fill); list.item_clicked.connect(func(i, _at, _b): _try(Cloud.push_profile.bind(codes[i]), back))
