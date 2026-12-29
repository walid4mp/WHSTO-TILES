extends VBoxContainer
var main: Control
var args := {}
static var tab := "help"

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var money := UI.card(Color("1b1550"), 14, Vector2(12, 9)); money.add_child(UI.coins(Save.data.coins))
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("shop"), 28, 800)), money])))
	var v := UI.col(16); add_child(UI.scroll(UI.pad(v))); v.add_child(_gift()); v.add_child(_wheel())
	if Ads.offered(): v.add_child(_free())
	var tabs := UI.row(8)
	for t in [["help", "helpers"], ["tile", "tiles"], ["stage", "stages"], ["fx", "effects"], ["avatar", "avatars"]]:
		var on: bool = t[0] == tab
		var b := UI.button("  %s  " % tr(t[1]), func(): tab = t[0]; main.reload(), {"style": Color.WHITE if on else Color("1b1550"), "fg": Color("1a0f66") if on else Color.WHITE, "h": 44, "size": 14, "r": 13, "weight": 600}); b.set_meta("on", on); tabs.add_child(b)
	v.add_child(UI.strip(tabs, tabs.get_children().filter(func(b): return b.get_meta("on"))[0]))
	if tab == "help": _helpers(v)
	else:
		if tab == "stage": v.add_child(_shuffle())
		var g := GridContainer.new(); g.columns = 3 if tab != "stage" else 2; g.add_theme_constant_override("h_separation", 12); g.add_theme_constant_override("v_separation", 12); v.add_child(g)
		for it in Library.shop: if it.kind == tab: g.add_child(_item(it))
	v.add_child(UI.gap(10))

func _gift() -> Control:
	var g := Game.gift(); var c := UI.card(Color("3a1fb8"), 24, Vector2(16, 14)); var days := UI.row(6)
	for i in 7:
		var past: bool = i < g.step; var now: bool = i == g.step and g.ready
		var d := UI.card(Color.WHITE if now else Color(1, 1, 1, 0.14), 10, Vector2(2, 6)); d.add_child(UI.icon("check", 15) if past else UI.number(str(Game.GIFTS[i]), 12, 700, Color("1a0f66") if now else Color("dcd8ff"))); days.add_child(UI.grow(d))
	var r := UI.add(UI.row(12), [UI.icon("gift", 36, UI.SKY), UI.add(UI.grow(UI.col(0)), [UI.wrap(UI.label(tr("gift_day") % (g.step + 1), 16, 700)), UI.wrap(UI.label((tr("gift_ready") if g.ready else tr("gift_later")) % g.coins, 13, 500, Color("dcd8ff")))])])
	if g.ready: r.add_child(UI.button(tr("claim"), _claim, {"h": 48, "w": 92}))
	c.add_child(UI.add(UI.col(12), [r, days])); return c

func _wheel() -> Control:
	var hot := Wheel.ready(); var c := UI.card(Color("3a1fb8") if hot else UI.CARD, 20, Vector2(16, 12))
	c.add_child(UI.add(UI.row(12), [UI.icon("wheel", 38, UI.GOLD), UI.add(UI.grow(UI.col(0)), [UI.wrap(UI.label(tr("wheel"), 16, 700)), UI.wrap(UI.label(tr("wheel_ready" if hot else "wheel_later"), 13, 500, Color("dcd8ff")))]), UI.button(tr("spin") if hot else tr("open"), func(): WheelView.open(main), {"h": 46, "w": 92, "size": 14, "r": 15, "style": "main" if hot else UI.CARD2})])); return c

func _helpers(v: Control) -> void:
	for k in [["wide", "wide_name", "wide_help"], ["shield", "shield_name", "shield_help"]]:
		var c := UI.card(UI.CARD, 20, Vector2(14, 14)); var box := UI.col(12); c.add_child(box); v.add_child(c)
		var have: String = (tr("active_for") % ceili(Game.wide_left() / 60.0) if Game.wide_left() > 0 else "") if k[0] == "wide" else tr("you_have") % Game.shields()
		var words := UI.add(UI.grow(UI.col(1)), [UI.label(tr(k[1]), 17, 700), UI.wrap(UI.label(tr(k[2]), 13, 500, UI.MUTE))])
		if have != "": words.add_child(UI.label(have, 13, 700, UI.GOLD))
		box.add_child(UI.add(UI.row(14), [UI.icon(k[0], 44, UI.GOLD if k[0] == "wide" else UI.SKY), words])); var r := UI.row(10); box.add_child(r)
		for h in Game.HELPERS:
			if not h[0].begins_with(k[0]): continue
			var what: String = tr("minutes") % h[1] if h[1] > 0 else tr("n_shields") % h[2]; var price := UI.coins(h[3], 14); price.alignment = ALIGNMENT_CENTER
			r.add_child(UI.grow(UI.inside(UI.button("", func(): _buy_helper(h, what, tr(k[1])), {"h": 62, "r": 16}), UI.add(UI.col(1), [UI.label(what, 14, 700, Color.WHITE, true), price]), 4, 8)))
		if k[0] == "wide" and Ads.offered(): box.add_child(UI.ad_button(tr("ad_wide") % Game.AD_WIDE_MINUTES, func(): Game.add_wide(Game.AD_WIDE_MINUTES); Sound.play("win"); main.reload(), {"h": 46, "size": 14, "r": 15, "style": UI.CARD2}))

func _buy_helper(h: Array, what: String, title: String) -> void:
	if Save.data.coins < h[3]: _short(h[3] - int(Save.data.coins))
	else: main.ask(tr("buy_q") % [title + " " + what, h[3]], tr("buy"), func(): if Game.buy_helper(h[0]): Sound.play("win"); main.reload())
func _short(n: int) -> void: main.dialog(UI.add(UI.col(16), [UI.wrap(UI.label(tr("short_coins") % n, 17, 600, Color.WHITE, true)), UI.button(tr("close"), main.close_dialog, {"style": "soft"})]))

func _claim() -> void:
	var n := Game.claim_gift(); Sound.play("win"); main.reload()
	if Ads.offered() and n > 0: main.dialog(UI.add(UI.col(14), [UI.icon("gift", 64, UI.SKY), UI.label("+%d" % n, 32, 800, UI.GOLD, true), UI.ad_button(tr("double_it"), func(): Game.add_coins(n); main.close_dialog(); Sound.play("win"); main.reload(), {"h": 60}), UI.button(tr("close"), main.close_dialog, {"style": "soft"})]))

func _free() -> Control:
	var left := Game.ad_coins_left(); var c := UI.card(UI.CARD, 20, Vector2(16, 12))
	var r := UI.add(UI.row(12), [UI.icon("coin", 34), UI.add(UI.grow(UI.col(0)), [UI.wrap(UI.label(tr("free_coins") % Game.AD_COINS, 15, 700)), UI.wrap(UI.label(tr("left_today") % left, 12, 500, UI.MUTE))])])
	if left > 0: r.add_child(UI.ad_button(tr("watch"), func(): Game.take_ad_coins(); Sound.play("win"); main.reload(), {"h": 46, "w": 110, "size": 14, "r": 15}))
	c.add_child(r); return c

func _shuffle() -> Control:
	var on: bool = Save.data.settings.shuffle; var c := UI.card(Color("2c2380") if on else UI.CARD, 20, Vector2(16, 12))
	c.add_child(UI.add(UI.row(12), [UI.icon("shuffle", 34, UI.SKY), UI.add(UI.grow(UI.col(0)), [UI.wrap(UI.label(tr("shuffle"), 16, 700)), UI.wrap(UI.label(tr("shuffle_help"), 13, 500, UI.MUTE))]), UI.button(tr("in_use") if on else tr("use"), func(): Save.data.settings.shuffle = not on; Save.touch(); main.reload(), {"h": 46, "w": 100, "size": 14, "r": 15, "style": "main" if on else "soft"})])); return c

func _item(it: Dictionary) -> Control:
	var own := Game.owns(it.id); var on: bool = Game.equipped(it.kind).id == it.id and not (it.kind == "stage" and Save.data.settings.shuffle); var art: Control
	if it.kind == "stage": art = UI.fill(Color.WHITE, Color.WHITE, 14, {"tex": load("res://art/%s_thumb.webp" % it.get("art", "backdrop")), "hue": it.hue}); art.custom_minimum_size = Vector2(0, 104)
	else: art = UI.pic(load("res://art/%s.png" % it.icon), 46 if it.kind == "fx" else 78, 78); art.modulate = UI.SKY if it.kind == "fx" else Color.WHITE
	var foot: Control
	if on: foot = UI.label(tr("in_use"), 13, 700, UI.SKY, true)
	elif own: foot = UI.label(tr("use"), 13, 700, Color.WHITE, true)
	elif it.has("season"): foot = UI.label(tr("season"), 13, 700, UI.GOLD, true)
	else: foot = UI.coins(int(it.price), 13); foot.alignment = ALIGNMENT_CENTER
	var plate := UI.card(Color("2a2270") if own else UI.BLUE.lerp(UI.VIOLET, 0.35), 10, Vector2(4, 6)); foot.custom_minimum_size.y = 20; plate.add_child(foot)
	var b := UI.button("", func(): _tap(it), {"style": Color("2c2380") if on else UI.CARD, "h": 150})
	return UI.grow(UI.inside(b, UI.add(UI.col(6), [art, UI.label(tr(it.id), 13, 600, Color.WHITE, true), plate]), 8, 9))

func _tap(it: Dictionary) -> void:
	if Game.owns(it.id): Game.equip(it.id); main.reload(); return
	if it.has("season"): main.show_screen("season"); return
	var short: int = int(it.price) - int(Save.data.coins)
	if short > 0: _short(short)
	else: main.ask(tr("buy_q") % [tr(it.id), int(it.price)], tr("buy"), func(): if Game.buy(it.id): Sound.play("win"); main.reload())
