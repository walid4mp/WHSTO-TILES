class_name Help
## How to play. Shown before the very first show, and from the settings.

static func open(main: Control, button: String, then: Callable) -> void:
	var v := UI.col(8); v.add_child(UI.label(main.tr("help"), 23, 800, Color.WHITE, true))
	for x in [["tap", "help_tap", UI.SKY], ["hold", "help_hold", Color("c79bff")], ["double", "help_double", Color("7df0ff")], ["swipe", "help_swipe", Color("ff9ac4")], ["coin", "help_gold", Color.WHITE], ["empty", "help_empty", Color("ff9db8")], ["star", "help_stars", UI.GOLD]]:
		var c := UI.card(UI.CARD2, 18, Vector2(14, 8)); c.add_child(UI.add(UI.row(14), [UI.icon(x[0], 34, x[2]), UI.wrap(UI.label(main.tr(x[1]), 14, 600))])); v.add_child(c)
	v.add_child(UI.button(button, func(): Save.data.seen_help = true; Save.touch(); main.close_dialog(); then.call(), {"h": 58, "size": 19})); main.dialog(v)
