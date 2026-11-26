extends Control
## Dire Straights menu (opened from the You're a Card home screen).

const RULES := [
	["play", "AVOID STRAIGHTS", "A straight is [b]3 or more values in a row[/b]: 2-3-4, 9-10-J, 10-J-Q-K-A.\nSuits don't matter. An Ace counts low (A-2-3) or high (Q-K-A), but never K-A-2.", "#e5483d"],
	["reference", "EVERY TURN: TAKE · PASS · DISCARD", "1. [b]Take[/b] the top face-down card or the top face-up card.\n2. [b]Pass[/b] one card face down to the player on your left.\n3. [b]Discard[/b] one card face up.", "#ffce3a"],
	["check", "10 ROUNDS, A FINAL PASS, THEN REVEAL", "Everyone starts with [b]20 cards[/b]. After 10 rounds comes the [b]final pass[/b]: everyone passes one card left at the same time. Then everyone shows their hand.\n[b]3 in a row[/b] = 3 points · [b]4[/b] = 6 · [b]5[/b] = 10 · [b]6[/b] = 15… Lowest score wins.", "#7cdbca"],
	["check", "SETS TO THE RESCUE", "Your best [b]3-of-a-kind[/b] cancels one 3-card straight. A [b]4-of-a-kind[/b] cancels one 4-card straight.", "#ffb627"],
	["replay", "SUDDEN DEATH", "Tied? Everyone plays [b]one more round[/b] and final pass, and only the tied players can win it. Repeat until someone's ahead.", "#e5483d"],
	["camera", "MAKE THE CARDS YOURS", "The same characters as See Saw: every card from [b]2 to Ace[/b] has one. Put yourself, friends or pets on them in [b]My Cards[/b].", "#ffce3a"],
]


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#1d1830")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var home := UI.button("‹", Vector2(16, 36), Vector2(64, 64), Color("#2f3866"), 40)
	home.tooltip_text = "Home"
	home.pressed.connect(func(): Profile.go("home"))
	add_child(home)
	var emblem := CardGameEmblem.new()
	emblem.kind = "dire_straights"
	emblem.position = Vector2(200, 80)
	emblem.size = Vector2(320, 260)
	add_child(emblem)
	var t := UI.label("Dire Straights", Vector2(20, 336), Vector2(680, 100), 70, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	t.name = "Title"
	add_child(t)
	var sub := UI.label("a You're a Card game", Vector2(20, 428), Vector2(680, 40), 26, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	sub.add_theme_font_override("font", UI.font(700))
	add_child(sub)
	var how := UI.label("Dodge straights. Pass your trouble to the left.\nLowest score after 10 rounds wins.", Vector2(40, 480), Vector2(640, 90), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	how.add_theme_font_override("font", UI.font(600))
	add_child(how)
	_choice("Opponents", ["1", "2", "3"], str(DSPlay.opponents), 600, func(v): DSPlay.opponents = int(v))
	_choice("Computer", ["Easy", "Medium", "Hard"], DSPlay.level, 700, func(v): DSPlay.level = v)
	var play := UI.button("Play", Vector2(110, 820), Vector2(500, 110), UI.ACCENT, 42)
	play.name = "Play"
	play.add_theme_font_override("font", UI.font(800))
	play.add_theme_color_override("font_color", Color("#1b2038"))
	play.pressed.connect(func():
		Sfx.play("tap")
		get_tree().change_scene_to_file("res://games/dire_straights/scenes/game.tscn"))
	add_child(play)
	var customize := UI.button("My Cards", Vector2(110, 956), Vector2(242, 84), Color("#7a4fd6"), 30)
	customize.name = "MyCards"
	customize.add_theme_font_override("font", UI.font(800))
	customize.pressed.connect(_customize.bind("trickster"))
	add_child(customize)
	var rules := UI.button("How to Play", Vector2(368, 956), Vector2(242, 84), Color("#2f3866"), 30)
	rules.name = "Rules"
	rules.add_theme_font_override("font", UI.font(800))
	rules.pressed.connect(func(): rules_overlay(self))
	add_child(rules)
	add_child(UI.label("Same characters as See Saw. Your faces and names\nshow up here too.", Vector2(50, 1066), Vector2(620, 80), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))


## A row of buttons to pick one value ("Opponents: 1 2 3").
func _choice(label: String, options: Array, current: String, y: float, pick: Callable) -> void:
	var l := UI.label(label, Vector2(60, y + 14), Vector2(200, 50), 28, UI.TEXT)
	l.add_theme_font_override("font", UI.font(800))
	add_child(l)
	var buttons: Array = []
	var w := 400.0 / options.size()
	for i in options.size():
		var b := UI.button(options[i], Vector2(260 + i * w, y), Vector2(w - 10, 76), Color("#2f3866"), 28)
		b.name = "%s%s" % [label, options[i]]
		buttons.append(b)
		add_child(b)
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
	o.add_child(UI.label("Dodge straights. Pass your trouble to the left.", Vector2(48, 140), Vector2(624, 44), 24, UI.TEXT))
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
