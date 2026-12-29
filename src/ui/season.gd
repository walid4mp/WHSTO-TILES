extends VBoxContainer
var main: Control
var args := {}

func _ready() -> void:
	add_theme_constant_override("separation", 12); var tier := Season.tier(); var full := tier >= Season.TIERS
	add_child(UI.pad(UI.add(UI.row(), [UI.fit(UI.label(tr("season_n") % (Season.number() - Season.FIRST + 1), 28, 800)), UI.label(tr("days_left") % ceili((Season.ends() - Time.get_unix_time_from_system()) / 86400.0), 14, 600, UI.GOLD)])))
	var c := UI.card(Color("3a1fb8"), 22, Vector2(16, 14)); var bar := ProgressBar.new(); bar.show_percentage = false; bar.max_value = Season.STEP; bar.value = Season.STEP if full else Season.points() % Season.STEP; bar.custom_minimum_size.y = 12
	bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.2), 6, Vector2.ZERO)); bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, 6, Vector2.ZERO))
	c.add_child(UI.add(UI.col(9), [UI.add(UI.row(10), [UI.icon("season", 30, UI.GOLD), UI.fit(UI.label(tr("tier_n") % tier, 18, 800)), UI.number("%d/%d" % [bar.value, Season.STEP], 15)]), bar, UI.wrap(UI.label(tr("season_help"), 13, 500, Color("dcd8ff")))])); add_child(UI.pad(c))
	if Season.waiting() > 1: add_child(UI.pad(UI.button(tr("claim_all") % Season.waiting(), _claim_all, {"h": 50, "icon": "gift"})))
	var v := UI.col(8); var s := UI.scroll(UI.pad(v)); add_child(s); var see: Control
	for n in range(1, Season.TIERS + 1):
		var line := _tier(n, tier); v.add_child(line)
		if see == null and not Season.claimed(n): see = line
	v.add_child(UI.gap(8)); await get_tree().process_frame; await get_tree().process_frame
	if see: s.scroll_vertical = int(maxf(0.0, see.position.y - 70))

static func words(g: Dictionary) -> String:
	var t := TranslationServer
	return str(t.translate(g.item)) if g.has("item") else str(t.translate("shields_gift")) % g.shields if g.has("shields") else str(t.translate("wide_gift")) % g.wide if g.has("wide") else str(t.translate("n_coins")) % UI.num(g.coins)

func _tier(n: int, tier: int) -> Control:
	var g := Season.reward(n); var got := Season.claimed(n); var open := n <= tier; var big := Season.PRIZES.has(n); var item := Library.item(g.get("item", "")); var pic: Control
	if item.is_empty(): pic = UI.icon("shield" if g.has("shields") else "wide" if g.has("wide") else "coin", 32, UI.SKY if g.has("shields") else UI.GOLD if g.has("wide") else Color.WHITE)
	elif item.kind == "stage": pic = UI.fill(Color.WHITE, Color.WHITE, 10, {"tex": load("res://art/%s_thumb.webp" % item.art)}); pic.custom_minimum_size = Vector2(76, 54)
	else: pic = UI.pic(load("res://art/%s.png" % item.icon), 50)
	var foot: Control = UI.icon("check", 26, UI.SKY) if got else UI.button(tr("claim"), func(): if not Season.claim(n).is_empty(): Sound.play("win"); main.reload(), {"h": 44, "w": 82, "size": 14, "r": 14}) if open else UI.icon("lock", 20, UI.MUTE)
	var no := UI.number(str(n), 17, 800, UI.GOLD if open else UI.MUTE); no.custom_minimum_size.x = 30
	var c := UI.card(Color("3a1fb8") if big else UI.CARD2 if open else UI.CARD, 17, Vector2(12, 8)); c.custom_minimum_size.y = 60; c.add_child(UI.add(UI.row(12), [no, pic, UI.wrap(UI.label(words(g), 15, 700 if big else 600, Color.WHITE if open or big else Color("d6d3f5"))), foot])); return c

func _claim_all() -> void:
	for n in range(1, Season.tier() + 1): Season.claim(n)
	Sound.play("win"); main.reload()
