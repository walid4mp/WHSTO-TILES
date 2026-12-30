extends VBoxContainer
var main: Control
var args := {}
var _timers := []

func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var p := Game.player()
	var who: String = Save.data.name if Save.data.name != "" else tr("guest")
	var chip := UI.inside(UI.button("", func(): main.show_screen("me"), {"style": Color("1b1550"), "r": 14, "h": 50, "w": 130}), UI.add(UI.row(8), [UI.fill(Color.WHITE, Color.WHITE, 10, {"tex": load("res://art/%s.png" % Game.equipped("avatar").icon)}), UI.add(UI.col(0), [UI.label(who, 13, 700), UI.label(tr("level_n") % p.level, 11, 500, UI.MUTE)])]), 6, 5)
	chip.get_child(0).get_child(0).get_child(0).custom_minimum_size = Vector2(36, 36)
	var money := UI.card(Color("1b1550"), 14, Vector2(12, 13)); money.add_child(UI.coins(Save.data.coins, 14))
	add_child(UI.pad(UI.add(UI.row(8), [chip, UI.gap(), money] + ([UI.button("", func(): main.show_screen("ranking"), {"style": Color("1b1550"), "fg": UI.GOLD, "r": 14, "h": 50, "w": 50, "icon": "crown"})] if Cloud.on() else []) + [UI.button("", func(): Settings.open(main), {"style": Color("1b1550"), "r": 14, "h": 50, "w": 50, "icon": "gear"})]), 16))
	add_child(UI.gap(18))
	var title := UI.number("WHSTO TILES", 48, 900); title.add_theme_constant_override("outline_size", 14); title.add_theme_color_override("font_outline_color", Color(0.35, 0.2, 1, 0.35)); add_child(title)
	# the mascot stands on the podium painted into the background, at any screen height
	var area := Control.new(); area.size_flags_vertical = SIZE_EXPAND_FILL; area.mouse_filter = MOUSE_FILTER_IGNORE; add_child(area)
	var bot := UI.pic(preload("res://art/mascot.png"), 10); area.add_child(bot)
	var place := func():
		var s: Vector2 = main.size; var k := maxf(s.x / 640.0, s.y / 1000.0); var feet := s.y / 2 + (748 - 500) * k; var w := 378.0 * k * 0.844
		bot.size = Vector2(w, w * 1.125); bot.position = Vector2(area.size.x / 2 - w / 2, feet - area.global_position.y - w * 1.125 * 0.955)
	area.resized.connect(place); place.call_deferred()
	var side := UI.row(0); side.set_anchors_preset(PRESET_TOP_WIDE); side.offset_left = 14; side.offset_right = -14; side.offset_top = 16; area.add_child(side)
	UI.add(side, [UI.add(UI.col(8), [_challenge("daily", "cal", Color("5fb0ff")), _missions_chip(), _duel_chip()]), UI.gap(), UI.add(UI.col(8), [_festival_chip(), _challenge("weekly", "cup", UI.GOLD), _season_chip()])])
	var l := Game.current_level()
	var b := UI.button("", func(): main.play(job(l)), {"h": 94, "r": 24})
	var words := UI.add(UI.col(0), [UI.label(tr("play_now"), 27, 800), UI.label(tr("next_up") % tr(l.song), 13, 500, Color("e6e4ff"))]); words.alignment = ALIGNMENT_CENTER
	var r := UI.add(UI.row(14), [UI.icon("play", 32), words]); r.alignment = ALIGNMENT_CENTER; r.set_anchors_preset(PRESET_FULL_RECT); b.add_child(r)
	var long := UI.col(6)
	for x in [["party", _open_party, Color("ff7ab0")], ["marathon", _open_marathon, UI.GOLD]]: long.add_child(UI.inside(UI.button("", x[1], {"style": Color("1b1550"), "h": 44, "w": 112, "r": 15}), UI.add(UI.row(7), [UI.icon(x[0], 24, x[2]), UI.label(tr(x[0]), 13, 700)]), 10, 9))
	add_child(UI.pad(UI.add(UI.row(10), [UI.grow(b), long]), 20)); add_child(UI.gap(18)); _tick()

static func job(l: Dictionary) -> Dictionary:
	var j := l.duplicate(); j.mode = "level"; return j

func _challenge(kind: String, ic: String, c: Color) -> Button:
	var ch := Library.challenge(kind); var done: bool = Save.data.challenges.has(ch.id)
	var t := UI.number("", 12, 600, Color("9fd0ff") if kind == "daily" else Color("ffd875")); t.custom_minimum_size.y = 17
	var v := UI.add(UI.col(3), [UI.icon(ic, 30, c), UI.wrap(UI.label(tr(kind), 12, 700, Color.WHITE, true)), t])
	if done: t.text = tr("done"); t.text_direction = Control.TEXT_DIRECTION_AUTO
	else: _timers.append([t, int(ch.ends)])
	return UI.inside(UI.button("", func(): _open(ch), {"style": Color(0.106, 0.082, 0.314, 0.93), "w": 92, "h": 96}), v, 6, 11)

func _festival_chip() -> Button:
	var f := Library.festival(); var got := Game.festival_stars(f.id); var hot: bool = got >= Library.FESTIVAL_GOAL and not Game.festival_state(f.id).claimed
	var t := UI.number("", 12, 600, Color("ffd875")); t.custom_minimum_size.y = 17; _timers.append([t, int(f.ends)])
	return UI.inside(UI.button("", func(): Festival.open(main), {"style": Color("3a1fb8") if hot else Color(0.106, 0.082, 0.314, 0.93), "w": 92, "h": 86}), UI.add(UI.col(3), [UI.icon("festival", 28, Color("ff7ab0")), UI.label(tr("festival"), 12, 700, Color.WHITE, true), t]), 6, 10)

func _duel_chip() -> Button:
	var t := int(Save.data.duel.trophies); var l := Duel.league(t); var n := UI.label(tr(Duel.LEAGUES[l][0]), 12, 700, Color(Duel.COLORS[l]), true)
	return UI.inside(UI.button("", _open_duel, {"style": Color(0.106, 0.082, 0.314, 0.93), "w": 92, "h": 86}), UI.add(UI.col(3), [UI.icon("duel", 28, Color(Duel.COLORS[l])), UI.label(tr("duel"), 12, 700, Color.WHITE, true), n]), 6, 10)
func _season_chip() -> Button:
	var hot := Season.waiting() > 0
	return UI.inside(UI.button("", func(): main.show_screen("season"), {"style": Color("3a1fb8") if hot else Color(0.106, 0.082, 0.314, 0.93), "w": 92, "h": 86}), UI.add(UI.col(3), [UI.icon("season", 28, UI.GOLD if hot else Color("b99bff")), UI.label(tr("season"), 12, 700, Color.WHITE, true), UI.number("%d/%d" % [Season.tier(), Season.TIERS], 13, 700, UI.GOLD if hot else UI.SKY)]), 6, 10)

func _open_duel() -> void:
	var d: Dictionary = Save.data.duel; var t := int(d.trophies); var l := Duel.league(t); var c := Color(Duel.COLORS[l]); var v := UI.col(13); var ic := UI.icon("duel", 64, c); ic.size_flags_horizontal = SIZE_SHRINK_CENTER
	var cup := UI.add(UI.row(6), [UI.icon("cup", 22, UI.GOLD), UI.number(UI.num(t), 20, 800)]); cup.alignment = ALIGNMENT_CENTER
	UI.add(v, [ic, UI.label(tr("league_of") % tr(Duel.LEAGUES[l][0]), 23, 800, c, true), cup, UI.wrap(UI.label(tr("duel_help"), 14, 500, Color("d6d3f5"), true))])
	if l < Duel.LEAGUES.size() - 1: v.add_child(UI.wrap(UI.label(tr("next_league") % [tr(Duel.LEAGUES[l + 1][0]), int(Duel.LEAGUES[l + 1][1]) - t], 14, 700, UI.SKY, true)))
	v.add_child(UI.label(tr("duel_stats") % [int(d.wins), int(d.plays), int(d.streak)], 13, 600, UI.MUTE, true))
	v.add_child(UI.button(tr("start"), func(): main.close_dialog(); main.play(Duel.job()), {"icon": "play", "size": 20, "h": 60})); main.dialog(v)

func _open_party() -> void:
	var v := UI.col(12); var ic := UI.icon("party", 60, Color("ff7ab0")); ic.size_flags_horizontal = SIZE_SHRINK_CENTER; UI.add(v, [ic, UI.label(tr("party_title"), 23, 800, Color.WHITE, true), UI.wrap(UI.label(tr("party_help"), 14, 500, Color("d6d3f5"), true))])
	var tags := HFlowContainer.new(); tags.alignment = FlowContainer.ALIGNMENT_CENTER; tags.add_theme_constant_override("h_separation", 7); tags.add_theme_constant_override("v_separation", 7); v.add_child(tags)
	for t in Party.TRICKS: var c := UI.card(UI.CARD2, 11, Vector2(11, 6)); c.add_child(UI.label(tr("trick_" + t), 13, 700, UI.SKY)); tags.add_child(c)
	if int(Save.data.party.score) > 0: v.add_child(UI.label(tr("your_best") + " " + UI.num(int(Save.data.party.score)), 15, 700, UI.GOLD, true))
	v.add_child(UI.button(tr("start"), func(): main.close_dialog(); main.play(Party.job()), {"icon": "play", "size": 20, "h": 60})); main.dialog(v)

func _open_marathon() -> void:
	var m: Dictionary = Save.data.marathon; var v := UI.col(14); UI.add(v, [UI.icon("marathon", 64, UI.GOLD), UI.label(tr("marathon"), 24, 800, Color.WHITE, true), UI.wrap(UI.label(tr("marathon_help"), 15, 500, Color("d6d3f5"), true))]); v.get_child(0).size_flags_horizontal = SIZE_SHRINK_CENTER
	if int(m.songs) > 0: v.add_child(UI.label(tr("marathon_best") % [int(m.songs), UI.num(int(m.score))], 15, 700, UI.SKY, true))
	v.add_child(UI.button(tr("start"), func(): main.close_dialog(); main.play(Game.marathon_job()), {"icon": "play", "size": 20, "h": 60})); main.dialog(v)

func _missions_chip() -> Button:
	var day := Game.today(); var hot := Missions.waiting(day); var n := UI.number("%d/3" % Missions.done_count(day), 13, 700, UI.GOLD if hot else UI.SKY)
	return UI.inside(UI.button("", _open_missions, {"style": Color("3a1fb8") if hot else Color(0.106, 0.082, 0.314, 0.93), "w": 92, "h": 86}), UI.add(UI.col(3), [UI.icon("list", 28, UI.GOLD if hot else UI.SKY), UI.label(tr("missions"), 12, 700, Color.WHITE, true), n]), 6, 10)

func _open_missions() -> void:
	var day := Game.today(); var v := UI.col(12); v.add_child(UI.label(tr("missions"), 23, 800, Color.WHITE, true))
	for m in Missions.of_day(day):
		var got := Missions.progress(m, day); var full: bool = got >= m[1]; var c := UI.card(UI.CARD2, 18, Vector2(12, 11)); var foot: Control
		var text: String = tr("m_" + m[0]); if "%s" in text: text = text % UI.num(m[1])
		if Missions.claimed(m, day): foot = UI.icon("check", 26, UI.SKY)
		elif full: foot = UI.button(tr("claim"), func(): _claim_mission(m, day), {"h": 44, "w": 78, "size": 14, "r": 14})
		else: foot = UI.coins(m[2], 14)
		c.add_child(UI.add(UI.row(10), [UI.icon(m[3], 26, UI.GOLD if full else UI.MUTE), UI.add(UI.grow(UI.col(1)), [UI.wrap(UI.label(text, 14, 600)), UI.number("%s / %s" % [UI.num(got), UI.num(m[1])], 12, 500, UI.MUTE)]), foot])); v.add_child(c)
	v.add_child(UI.add(UI.row(8), [UI.icon("shield", 24, UI.SKY), UI.wrap(UI.label(tr("missions_bonus"), 13, 500, UI.MUTE))])); v.add_child(UI.button(tr("close"), func(): main.close_dialog(); main.reload(), {"style": "soft"})); main.dialog(v)
func _claim_mission(m: Array, day: int) -> void:
	if not Missions.claim(m, day).is_empty(): Sound.play("win"); _open_missions()

func _open(ch: Dictionary) -> void:
	var j := ch.duplicate(); j.mode = "challenge"; var s := Library.song(ch.song)
	var pic := UI.fill(Color.WHITE, Color.WHITE, 22, {"tex": Library.cover(s.cover), "border": 2.0}); pic.custom_minimum_size = Vector2(150, 150); pic.size_flags_horizontal = SIZE_SHRINK_CENTER
	var info := tr(ch.difficulty) + (" • " + tr("mirrored") if ch.mirror else "") + (" • x%.1f" % ch.speed if ch.speed > 1 else "")
	var prize := UI.coins(ch.coins, 18); prize.alignment = ALIGNMENT_CENTER
	main.dialog(UI.add(UI.col(12), [UI.label(tr(ch.kind), 22, 800, Color.WHITE, true), pic, UI.label(tr(s.id), 24, 800, Color.WHITE, true), UI.label(info, 14, 500, UI.MUTE, true), prize if not Save.data.challenges.has(ch.id) else UI.label(tr("your_best") + " " + UI.num(int(Save.data.challenges[ch.id])), 15, 600, UI.SKY, true),
		UI.button(tr("start"), func(): main.close_dialog(); main.play(j), {"icon": "play", "size": 20, "h": 60})]))

func _tick() -> void:
	while is_inside_tree():
		for t in _timers:
			var left := maxi(0, t[1] - int(Time.get_unix_time_from_system()))
			if left >= 172800: t[0].text = tr("days_left") % (left / 86400); t[0].text_direction = Control.TEXT_DIRECTION_AUTO
			else: t[0].text = UI.clock(left)
		await get_tree().create_timer(1.0).timeout
