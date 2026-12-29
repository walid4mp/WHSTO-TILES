extends VBoxContainer
var main: Control
var args := {}
static var tab := "tile"

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var money := UI.card(Color("1b1550"), 14, Vector2(12, 9)); money.add_child(UI.coins(Save.data.coins))
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("shop"), 28, 800)), money])))
	var v := UI.col(16); add_child(UI.scroll(UI.pad(v))); v.add_child(_gift())
	if Ads.offered(): v.add_child(_free())
	var tabs := UI.row(8)
	for t in [["tile", "tiles"], ["stage", "stages"], ["fx", "effects"]]:
		var on: bool = t[0] == tab
		tabs.add_child(UI.grow(UI.button(tr(t[1]), func(): tab = t[0]; main.reload(), {"style": Color.WHITE if on else Color("1b1550"), "fg": Color("1a0f66") if on else Color.WHITE, "h": 44, "size": 14, "r": 13})))
	v.add_child(tabs)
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

func _claim() -> void:
	var n := Game.claim_gift(); Sound.play("win"); main.reload()
	if Ads.offered() and n > 0: main.dialog(UI.add(UI.col(14), [UI.icon("gift", 64, UI.SKY), UI.label("+%d" % n, 32, 800, UI.GOLD, true), UI.ad_button(tr("double_it"), func(): Game.add_coins(n); main.close_dialog(); Sound.play("win"); main.reload(), {"h": 60}), UI.button(tr("close"), main.close_dialog, {"style": "soft"})]))

func _free() -> Control:
	var left := Game.ad_coins_left(); var c := UI.card(UI.CARD, 20, Vector2(16, 12))
	var r := UI.add(UI.row(12), [UI.icon("coin", 34), UI.add(UI.grow(UI.col(0)), [UI.wrap(UI.label(tr("free_coins") % Game.AD_COINS, 15, 700)), UI.wrap(UI.label(tr("left_today") % left, 12, 500, UI.MUTE))])])
	if left > 0: r.add_child(UI.ad_button(tr("watch"), func(): Game.take_ad_coins(); Sound.play("win"); main.reload(), {"h": 46, "w": 110, "size": 14, "r": 15}))
	c.add_child(r); return c

func _item(it: Dictionary) -> Control:
	var own := Game.owns(it.id); var on: bool = Game.equipped(it.kind).id == it.id; var art: Control
	if it.kind == "stage": art = UI.fill(Color.WHITE, Color.WHITE, 14, {"tex": preload("res://art/backdrop_thumb.webp"), "hue": it.hue}); art.custom_minimum_size = Vector2(0, 104)
	else: art = UI.pic(load("res://art/%s.png" % it.icon), 78 if it.kind == "tile" else 46, 78); art.modulate = Color.WHITE if it.kind == "tile" else UI.SKY
	var foot: Control
	if on: foot = UI.label(tr("in_use"), 13, 700, UI.SKY, true)
	elif own: foot = UI.label(tr("use"), 13, 700, Color.WHITE, true)
	else: foot = UI.coins(int(it.price), 13); foot.alignment = ALIGNMENT_CENTER
	var plate := UI.card(Color("2a2270") if own else UI.BLUE.lerp(UI.VIOLET, 0.35), 10, Vector2(4, 6)); foot.custom_minimum_size.y = 20; plate.add_child(foot)
	var b := UI.button("", func(): _tap(it), {"style": Color("2c2380") if on else UI.CARD, "h": 150})
	return UI.grow(UI.inside(b, UI.add(UI.col(6), [art, UI.label(tr(it.id), 13, 600, Color.WHITE, true), plate]), 8, 9))

func _tap(it: Dictionary) -> void:
	if Game.owns(it.id): Game.equip(it.id); main.reload(); return
	var short: int = int(it.price) - int(Save.data.coins)
	if short > 0: main.dialog(UI.add(UI.col(16), [UI.wrap(UI.label(tr("short_coins") % short, 17, 600, Color.WHITE, true)), UI.button(tr("close"), main.close_dialog, {"style": "soft"})]))
	else: main.ask(tr("buy_q") % [tr(it.id), int(it.price)], tr("buy"), func(): if Game.buy(it.id): Sound.play("win"); main.reload())
