extends Control
## Dire Straights menu (opened from the You're a Card home screen).

const RULES := [
	["play", "AVOID STRAIGHTS", "A straight is [b]3 or more values in a row[/b]: 2-3-4, 9-10-J, 10-J-Q-K-A.\nSuits don't matter. An Ace counts low (A-2-3) or high (Q-K-A), but never K-A-2.", "#e5483d"],
	["reference", "EVERY TURN: TAKE · PASS · DISCARD", "1. [b]Take[/b] the top face-down card or the top face-up card.\n2. [b]Pass[/b] one card face down to the player on your left.\n3. [b]Discard[/b] one card face up.", "#ffce3a"],
	["check", "7 ROUNDS, A FINAL PASS, THEN REVEAL", "Everyone starts with [b]20 cards[/b]. After 7 rounds comes the [b]final pass[/b]: everyone passes one card left at the same time. Then everyone shows their hand.\n[b]3 in a row[/b] = 3 points · [b]4[/b] = 6 · [b]5[/b] = 10 · [b]6[/b] = 15… Lowest score wins.", "#7cdbca"],
	["check", "One Set to the Rescue", "Your best [b]3-of-a-kind[/b] cancels one 3-card straight. A [b]4-of-a-kind[/b] cancels one 4-card straight.", "#ffb627"],
	["replay", "SUDDEN DEATH", "Tied? Everyone plays [b]one more round[/b] and final pass, and only the tied players can win it. Repeat until someone's ahead.", "#e5483d"],
	["camera", "MAKE THE CARDS YOURS", "Every card from [b]2 to Ace[/b] has a character. Use these character cards, or personalize them with yourself, your friends and your pets in [b]My Cards[/b].", "#ffce3a"],
]


const FOOTER := "Use these character cards, or personalize them with yourself, your friends and your pets!"


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var emblem := CardGameEmblem.new()
	emblem.kind = "dire_straights"
	emblem.position = Vector2(84, 98)
	emblem.size = Vector2(132, 120)
	add_child(emblem)
	var t := UI.label("Dire Straights", Vector2(220, 110), Vector2(470, 110), 54, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	t.name = "Title"
	add_child(t)
	var sub := UI.label("a You're a Card game", Vector2(20, 210), Vector2(680, 44), 28, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	sub.add_theme_font_override("font", UI.font(700))
	add_child(sub)
	# A fan of four cards in a row: a straight, the thing to avoid.
	var ranks := [7, 8, 9, 10]
	var suits := ["H", "S", "D", "C"]
	for i in 4:
		var v := DSCardView.new()
		v.size = Vector2(200, 280)
		v.pivot_offset = Vector2(100, 560)
		v.position = Vector2(260, 330)
		v.rotation = deg_to_rad(-21 + i * 14)
		v.setup({"id": 100 + i, "rank": ranks[i], "suit": suits[i]})
		v.mouse_filter = Control.MOUSE_FILTER_STOP
		var role: String = SSCards.CHARACTERS[ranks[i]]["role"]
		v.tapped.connect(func(_card): _customize(role))
		add_child(v)
	var how := UI.label("Dodge straights. Give your troubles away.\nLowest score after 7 rounds wins.", Vector2(40, 700), Vector2(640, 100), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	how.add_theme_font_override("font", UI.font(600))
	add_child(how)
	var y := 830.0
	var height := 100.0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var upcoming := DSPlay.upcoming(rng)
	var names: Array = upcoming.map(func(o): return Profile.face_name(o["role"]))
	var play := UI.button("", Vector2(110, y), Vector2(500, height), UI.ACCENT, 30)
	play.name = "Play"
	var rank := 2
	for r in SSCards.CHARACTERS:
		if SSCards.CHARACTERS[r]["role"] == upcoming[0]["role"]:
			rank = r
	var face := DSCardView.portrait(rank, Vector2(70, 70))
	face.position = Vector2(12, 15)
	play.add_child(face)
	var pl := UI.label(DSPlay.play_label(names), Vector2(94, 0), Vector2(396, height), 28, UI.BG, HORIZONTAL_ALIGNMENT_CENTER)
	pl.add_theme_font_override("font", UI.font(800))
	play.add_child(pl)
	play.tooltip_text = pl.text
	play.accessibility_name = pl.text
	for state in ["normal", "hover", "pressed", "focus"]:
		play.add_theme_stylebox_override(state, UI.box(Color.WHITE if state == "normal" else Color("#eeeef2"), 16))
	play.pressed.connect(func():
		Sfx.play("tap")
		get_tree().change_scene_to_file("res://games/dire_straights/scenes/game.tscn"))
	add_child(play)
	y += height + 16
	var online := UI.button("Play Online", Vector2(110, y), Vector2(500, height), Color("#4c8dff"), 30)
	online.name = "PlayOnline"
	online.add_theme_font_override("font", UI.font(800))
	online.pressed.connect(_online)
	add_child(online)
	y += height + 16
	var cards := UI.button("My Cards", Vector2(110, y), Vector2(242, 82), Color("#7a4fd6"), 28)
	cards.name = "MyCards"
	cards.add_theme_font_override("font", UI.font(800))
	cards.pressed.connect(_customize.bind("trickster"))
	add_child(cards)
	var help := UI.button("How to Play", Vector2(368, y), Vector2(242, 82), Color("#2f3866"), 28)
	help.name = "Rules"
	help.add_theme_font_override("font", UI.font(800))
	help.pressed.connect(func(): get_tree().change_scene_to_file("res://games/dire_straights/scenes/tutorial.tscn"))
	add_child(help)
	add_child(UI.label(FOOTER, Vector2(60, y + 100), Vector2(600, 70), 21, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	# Back to the You're a Card home screen.
	var home := Button.new()
	home.position = Vector2(20, 24)
	home.size = Vector2(68, 68)
	home.add_theme_stylebox_override("normal", UI.box(Color("#2f3866"), 34))
	home.add_theme_stylebox_override("hover", UI.box(Color("#3a4580"), 34))
	home.tooltip_text = "Home"
	home.pressed.connect(func(): Profile.go("home"))
	home.add_child(Icon.make("back", Vector2(16, 16), Vector2(36, 36)))
	add_child(home)
	# Game settings: how many opponents, how sharp the computer plays.
	var gear := Button.new()
	gear.name = "Settings"
	gear.position = Vector2(632, 24)
	gear.size = Vector2(68, 68)
	gear.add_theme_stylebox_override("normal", UI.box(Color("#2f3866"), 34))
	gear.add_theme_stylebox_override("hover", UI.box(Color("#3a4580"), 34))
	gear.tooltip_text = "Game settings"
	gear.pressed.connect(show_settings)
	gear.add_child(Icon.make("gear", Vector2(14, 14), Vector2(40, 40)))
	add_child(gear)


## Opponents (1-3) and how sharp the computer plays.
func show_settings() -> Control:
	var o := Control.new()
	o.name = "SettingsPanel"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	o.add_child(UI.panel(Vector2(40, 300), Vector2(640, 560), UI.PANEL, 24))
	var h := UI.label("Game settings", Vector2(60, 330), Vector2(600, 60), 40, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	add_child(o)
	_choice(o, "Opponents", ["1", "2", "3"], str(DSPlay.opponents), 440, func(v): DSPlay.opponents = int(v))
	_choice(o, "Computer", ["Easy", "Medium", "Hard"], DSPlay.level, 560, func(v): DSPlay.level = v)
	var done := UI.button("Done", Vector2(210, 720), Vector2(300, 90), UI.ACCENT, 32)
	done.name = "Done"
	done.add_theme_color_override("font_color", Color("#1b2038"))
	done.pressed.connect(func():
		o.queue_free()
		get_tree().reload_current_scene())   # the Play button names the new opponents
	o.add_child(done)
	return o


## Dire Straights online isn't built yet.
func _online() -> void:
	var o := Control.new()
	o.name = "OnlineSoon"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	o.add_child(UI.panel(Vector2(60, 420), Vector2(600, 360), UI.PANEL, 24))
	var h := UI.label("Online is coming soon", Vector2(80, 450), Vector2(560, 60), 34, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	o.add_child(UI.label("For now, play against the characters. Online Dire Straights with your friends is on its way!", Vector2(90, 520), Vector2(540, 120), 25, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var ok := UI.button("OK", Vector2(210, 670), Vector2(300, 80), UI.ACCENT, 30)
	ok.add_theme_color_override("font_color", Color("#1b2038"))
	ok.pressed.connect(o.queue_free)
	o.add_child(ok)
	add_child(o)


## A row of buttons to pick one value ("Opponents: 1 2 3").
func _choice(parent: Control, label: String, options: Array, current: String, y: float, pick: Callable) -> void:
	var l := UI.label(label, Vector2(70, y + 14), Vector2(200, 50), 28, UI.TEXT)
	l.add_theme_font_override("font", UI.font(800))
	parent.add_child(l)
	var buttons: Array = []
	var w := 380.0 / options.size()
	for i in options.size():
		var b := UI.button(options[i], Vector2(270 + i * w, y), Vector2(w - 10, 76), Color("#2f3866"), 26)
		b.name = "%s%s" % [label, options[i]]
		buttons.append(b)
		parent.add_child(b)
	var paint := func(chosen: String):
		for j in options.size():
			var on: bool = options[j] == chosen
			var bb: Button = buttons[j]
			bb.add_theme_stylebox_override("normal", UI.box(UI.ACCENT if on else Color("#2f3866"), 14))
			bb.add_theme_stylebox_override("hover", UI.box(UI.ACCENT if on else Color("#3a4580"), 14))
			bb.add_theme_color_override("font_color", Color("#1b2038") if on else Color.WHITE)
			bb.add_theme_color_override("font_hover_color", Color("#1b2038") if on else Color.WHITE)
	for i in options.size():
		var v: String = options[i]
		buttons[i].pressed.connect(func():
			Sfx.play("tap")
			pick.call(v)
			paint.call(v))
	paint.call(current)


func _customize(role: String) -> void:
	Profile.edit_slot = role
	Profile.voice_game = "dire_straights"
	Profile.creator_return = "res://games/dire_straights/scenes/main.tscn"
	Profile.go("my_cards")


## How to Play, over any screen (the menu or the table).
static func rules_overlay(parent: Control) -> Control:
	var o := Control.new()
	o.name = "Rules"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	o.add_child(UI.panel(Vector2(24, 60), Vector2(672, 1160)))
	var h := UI.label("How to Play", Vector2(48, 76), Vector2(624, 60), 38, UI.ACCENT)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	o.add_child(UI.label("Dodge straights. Give your troubles away.", Vector2(48, 140), Vector2(624, 44), 24, UI.TEXT))
	var scroll := ScrollContainer.new()
	UI.touch_scroll(scroll)
	scroll.position = Vector2(48, 196)
	scroll.size = Vector2(624, 900)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	o.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 600
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)
	for section in RULES:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UI.box(Color("#303956"), 16))
		var margin := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 18)
		panel.add_child(margin)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		margin.add_child(column)
		var head := Label.new()
		head.text = section[1]
		head.add_theme_font_override("font", UI.font(900))
		head.add_theme_font_size_override("font_size", 24)
		head.add_theme_color_override("font_color", Color(section[3]))
		column.add_child(head)
		var body := RichTextLabel.new()
		body.bbcode_enabled = true
		body.fit_content = true
		body.scroll_active = false
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		body.text = section[2]
		body.add_theme_font_size_override("normal_font_size", 23)
		body.add_theme_font_size_override("bold_font_size", 23)
		body.add_theme_font_override("normal_font", UI.font(600))
		body.add_theme_font_override("bold_font", UI.font(900))
		column.add_child(body)
		list.add_child(panel)
	var close := UI.button("Got it", Vector2(210, 1110), Vector2(300, 80), UI.ACCENT, 30)
	close.add_theme_color_override("font_color", Color("#1b2038"))
	close.pressed.connect(o.queue_free)
	o.add_child(close)
	parent.add_child(o)
	return o
