extends Control
## The Yass Queen table: you (seat 0) against 1-3 computer characters.
## Your turn: draw two, keep one, give the other to an opponent, discard down to 10.
## With 60+ points in a suit you can call a queen instead. The right queen wins.
## Every step is guided: a blinking frame around what to tap and a prompt saying what to do.

const DARK := Color("#2f3866")
const GREEN := Color("#3fb56b")
const DANGER := Color("#e5483d")
const GOLD := Color("#ffc83d")
const PINK := Color("#ff7aa8")
const ME := 0
const DRAW_RECT := Rect2(40, 268, 132, 185)
const QUEEN_RECT := Rect2(206, 268, 132, 185)
const COURT_POS := Vector2(372, 268)
const METER_Y := 560.0
const COL_Y := 660.0
const COL_W := 170.0
const CARD := Vector2(156, 218)
const STACK := 46.0
const CHOICE_Y := 250.0
const PICK := Vector2(150, 210)     # the two drawn cards
const PREFS := "user://yq_preferences.cfg"

var g: YQState
var bots: Array = []          # per seat: {"role", "care"} (seat 0 = you: {})
var _layer: Control
var _cols: Control            # your cards, one column per suit
var _chips: Array = []
var _prompt: Label
var _sub: Label
var _top: Label
var _choice: Control          # the two drawn cards
var _selected := -1           # the id of the card picked to discard
var _new_id := -1             # the card you just got (highlighted)
var _busy := false            # the computer is playing
var _animating := false
var _speed := 1.0


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#221830")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var rng := RandomNumberGenerator.new()
	var s := OS.get_environment("YQ_SEED")
	rng.seed = int(s) if s != "" else randi()
	var opponents := YQPlay.take_next(rng)
	var names: Array = [Profile.display_name if Profile.display_name != "" else "You"]
	bots = [{}]
	for o in opponents:
		names.append(Profile.face_name(o["role"]))
		bots.append(o)
	g = YQState.new().setup(names, rng.randi())
	_speed = 0.5 if _fast_pref() else 1.0
	if OS.get_environment("YQ_FAST") != "":
		_speed = 0.0
	var back := UI.button("‹", Vector2(16, 28), Vector2(64, 64), DARK, 40)
	back.name = "Back"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://games/yass_queen/scenes/main.tscn"))
	add_child(back)
	_top = UI.label("Yass Queen", Vector2(96, 32), Vector2(460, 56), 36, UI.ACCENT)
	_top.add_theme_font_override("font", UI.font(900))
	add_child(_top)
	var gear := UI.button("", Vector2(568, 28), Vector2(60, 60), DARK, 30)
	gear.name = "Settings"
	gear.add_child(Icon.make("gear", Vector2(12, 12), Vector2(36, 36)))
	gear.pressed.connect(_show_settings)
	add_child(gear)
	var help := UI.button("?", Vector2(640, 28), Vector2(60, 60), DARK, 30)
	help.name = "Help"
	help.pressed.connect(func(): load("res://games/yass_queen/scripts/main.gd").rules_overlay(self))
	add_child(help)
	_build()
	_refresh()


# ------------------------------------------------------------------ layout

func _build() -> void:
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	# Opponents across the top: who they are, their last move, and their land.
	var n := g.players() - 1
	var w := (672.0 - (n - 1) * 10.0) / n
	_layer.add_child(_blinking_frame("ChipFrame", Vector2(16, 98), Vector2(688, 152)))
	for i in n:
		var chip := _Chip.new()
		chip.name = "Chip%d" % (i + 1)
		chip.position = Vector2(24 + i * (w + 10), 106)
		chip.size = Vector2(w, 136)
		chip.role = bots[i + 1]["role"]
		chip.tapped.connect(_give_to.bind(i + 1))
		_layer.add_child(chip)
		_chips.append(chip)
	# The piles: draw pile, Queen pile, and the Court of released queens.
	_layer.add_child(_blinking_frame("DrawFrame", DRAW_RECT.position - Vector2(10, 10), DRAW_RECT.size + Vector2(20, 20)))
	_layer.add_child(_blinking_frame("QueenFrame", QUEEN_RECT.position - Vector2(10, 10), QUEEN_RECT.size + Vector2(20, 20)))
	var pile := YQCardView.new()
	pile.name = "Pile"
	pile.position = DRAW_RECT.position
	pile.size = DRAW_RECT.size
	_layer.add_child(pile)
	pile.setup({"id": -1, "rank": 2, "suit": "S"}, true)
	pile.tapped.connect(func(_v): _draw_cards())
	var qp := YQCardView.new()
	qp.name = "QueenPile"
	qp.position = QUEEN_RECT.position
	qp.size = QUEEN_RECT.size
	_layer.add_child(qp)
	qp.setup({"id": -2, "rank": 12, "suit": "H"}, true)
	qp.tapped.connect(func(_v): _call())
	var court := Control.new()
	court.name = "Court"
	court.position = COURT_POS
	court.size = Vector2(320, 185)
	court.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(court)
	for k in 3:
		var l := UI.label("", Vector2(DRAW_RECT.position.x - 20 + k * 166, 458), Vector2(172 if k < 2 else 330, 28), 19, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = ["PileLabel", "QueenLabel", "CourtLabel"][k]
		_layer.add_child(l)
	_choice = Control.new()
	_choice.name = "Choice"
	_choice.size = Vector2(720, 1280)
	_choice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_choice)
	_prompt = UI.label("", Vector2(14, 490), Vector2(692, 40), 27, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.name = "Prompt"
	_prompt.add_theme_font_override("font", UI.font(900))
	add_child(_prompt)
	_sub = UI.label("", Vector2(14, 524), Vector2(692, 30), 19, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_sub.name = "Sub"
	add_child(_sub)
	# Your four suits: a meter each, with your cards (and gifts) under it.
	_layer.add_child(_blinking_frame("HandFrame", Vector2(14, METER_Y - 8), Vector2(692, 1272 - METER_Y)))
	_cols = Control.new()
	_cols.name = "Cols"
	_cols.size = Vector2(720, 1280)
	_cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_cols)


func _blinking_frame(frame_name: String, pos: Vector2, sz: Vector2) -> Panel:
	var f := Panel.new()
	f.name = frame_name
	f.position = pos
	f.size = sz
	f.add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.07), 18, UI.ACCENT, 4))
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.visible = false
	var t := f.create_tween().set_loops()
	t.tween_property(f, "modulate:a", 0.3, 0.5).set_trans(Tween.TRANS_SINE)
	t.tween_property(f, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	return f


func _my_turn() -> bool:
	return g.phase == "play" and g.turn == ME and not _busy and not _animating


func _refresh() -> void:
	_top.text = "Your turn" if g.turn == ME and g.phase == "play" else ("%s's turn" % g.names[g.turn] if g.phase == "play" else "Yass Queen")
	for i in _chips.size():
		var p := i + 1
		var chip: _Chip = _chips[i]
		chip.title = g.names[p]
		chip.active = g.turn == p and g.phase == "play"
		chip.land = g.lands[p]
		chip.queen = g.held[p]
		chip.pickable = _my_turn() and g.step == "give"
		chip.queue_redraw()
	(_layer.get_node("PileLabel") as Label).text = "Draw pile"
	(_layer.get_node("QueenLabel") as Label).text = "Queen pile (%d)" % g.queens.size()
	(_layer.get_node("QueenPile") as Control).visible = not g.queens.is_empty()
	(_layer.get_node("CourtLabel") as Label).text = "The Court" if not g.court.is_empty() else "The Court (empty)"
	_sync_court()
	_sync_frames()
	_sync_prompt()
	_sync_cols()
	_sync_choice()


func _sync_court() -> void:
	var court: Control = _layer.get_node("Court")
	for c in court.get_children():
		court.remove_child(c)
		c.queue_free()
	for i in g.court.size():
		var v := YQCardView.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.size = Vector2(92, 128)
		v.position = Vector2(8 + (i % 4) * 54 if g.court.size() > 3 else 8 + i * 100, 28 + (i / 4) * 30)
		court.add_child(v)
		v.setup(g.court[i])


func _sync_frames() -> void:
	var mine := _my_turn()
	var calling := mine and g.step == "start" and g.can_call(ME)
	(_layer.get_node("DrawFrame") as Control).visible = mine and g.step == "start" and not calling
	(_layer.get_node("QueenFrame") as Control).visible = calling
	(_layer.get_node("ChipFrame") as Control).visible = mine and g.step == "give"
	(_layer.get_node("HandFrame") as Control).visible = mine and g.step == "discard"


func _sync_prompt() -> void:
	if _animating:
		return
	_prompt.add_theme_color_override("font_color", UI.ACCENT)
	if g.phase != "play":
		_prompt.text = ""
		_sub.text = ""
		return
	if not _my_turn():
		if g.turn != ME:
			_prompt.text = "%s's turn…" % g.names[g.turn]
			_prompt.add_theme_color_override("font_color", UI.MUTED)
		return
	match g.step:
		"start":
			if g.can_call(ME):
				var ready: Array = g.ready_suits(ME)
				_prompt.text = "60+ in %s! Tap the Queen pile to call a queen" % YQState.suit_name(ready[0])
				_sub.text = _call_hint()
			else:
				_prompt.text = "Step 1: Draw two cards"
				_sub.text = "Get to 60 points in a suit, then call her queen."
		"keep":
			_prompt.text = "Step 2: Keep one"
			_sub.text = "The other one goes to an opponent."
		"give":
			_prompt.text = "Step 3: Give this card to an opponent" if g.players() > 2 else "Step 3: Give this card to %s" % g.names[1]
			_sub.text = "It sits in their land for good and counts in their points."
		"discard":
			_prompt.text = "Step 4: Discard one card"
			_sub.text = "Gifts in your land stay put."


## What calling would do now.
func _call_hint() -> String:
	var sure: Array = g._sure_win(ME)
	if sure.is_empty():
		return "Draw from the Queen pile: the right queen wins. (Or draw two cards instead.)"
	var suit := YQState.suit_name(sure[1])
	match sure[0]:
		"crowned":
			return "Your Queen of %s is ready to rule!" % suit
		"summoned":
			return "The Queen of %s is waiting in the Court!" % suit
		"lured":
			return "You can lure the Queen of %s away from %s!" % [suit, g.names[sure[2]]]
	return ""


# ------------------------------------------------------------------ your four suits

func _sync_cols() -> void:
	for c in _cols.get_children():
		_cols.remove_child(c)
		c.queue_free()
	var picking := _my_turn() and g.step == "discard"
	for i in 4:
		var suit: String = YQState.SUITS[i]
		var x := 24.0 + i * COL_W
		var m := _Meter.new()
		m.name = "Meter" + suit
		m.position = Vector2(x, METER_Y)
		m.size = Vector2(COL_W - 8, 88)
		m.suit = suit
		m.points = g.points_of(ME, suit)
		m.building = g.target(ME) == suit
		m.queen = not g.held[ME].is_empty() and g.held[ME]["suit"] == suit
		_cols.add_child(m)
		var mine: Array = g.hands[ME].filter(func(c): return c["suit"] == suit)
		mine.sort_custom(func(a, b): return int(a["rank"]) > int(b["rank"]))
		var gifts: Array = g.lands[ME].filter(func(c): return c["suit"] == suit)
		var all: Array = mine + gifts
		var step := STACK if all.size() <= 10 else (1260.0 - COL_Y - CARD.y) / maxf(1.0, all.size() - 1)
		for k in all.size():
			var c: Dictionary = all[k]
			var v := YQCardView.new()
			v.name = "Card%d" % int(c["id"])
			v.position = Vector2(x + 3, COL_Y + k * step)
			v.size = CARD
			_cols.add_child(v)
			v.setup(c)
			var is_gift := k >= mine.size()
			v.selected = int(c["id"]) == _selected and picking
			v.glow = int(c["id"]) == _new_id
			if is_gift:
				var tag := _Tag.new()
				tag.text = "GIFT"
				tag.color = PINK
				tag.position = Vector2(CARD.x - 58, 4)
				tag.size = Vector2(52, 20)
				v.add_child(tag)
			else:
				v.tapped.connect(func(_v): _pick(int(c["id"])))
	_discard_button(picking)


func _discard_button(picking: bool) -> void:
	if not picking or _selected < 0:
		return
	var v: Control = _cols.get_node_or_null("Card%d" % _selected)
	if v == null:
		return
	var b := UI.button("Discard", Vector2(clampf(v.position.x - 20, 10, 710 - 196), minf(v.position.y + 60, 1190)), Vector2(196, 62), UI.ACCENT, 26)
	b.name = "DiscardPop"
	b.add_theme_font_override("font", UI.font(900))
	b.add_theme_color_override("font_color", Color("#1b2038"))
	b.pressed.connect(_discard)
	_cols.add_child(b)
	b.pivot_offset = b.size / 2
	b.scale = Vector2(0.85, 0.85)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Where a card of this suit lands in your columns.
func _col_rect(suit: String) -> Rect2:
	var i := YQState.SUITS.find(suit)
	return Rect2(24.0 + i * COL_W + 3, COL_Y, CARD.x, CARD.y)


func _chip_rect(p: int) -> Rect2:
	var chip: _Chip = _chips[p - 1]
	return Rect2(chip.position + Vector2(chip.size.x / 2 - 28, 30), Vector2(56, 78))


func _court_rect() -> Rect2:
	return Rect2(COURT_POS + Vector2(8 + mini(g.court.size(), 3) * 100, 28), Vector2(92, 128))


# ------------------------------------------------------------------ the two drawn cards

func _pick_rect(i: int, n := 2) -> Rect2:
	return Rect2(Vector2(360 - (n * (PICK.x + 30) - 30) / 2.0 + i * (PICK.x + 30), CHOICE_Y + 6), PICK)

func _sync_choice() -> void:
	for c in _choice.get_children():
		_choice.remove_child(c)
		c.queue_free()
	var mine := g.turn == ME and g.phase == "play" and not _busy
	if not mine or not g.step in ["keep", "give"]:
		return
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.12, 0.82)
	dim.position = Vector2(0, CHOICE_Y)
	dim.size = Vector2(720, 300)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_choice.add_child(dim)
	var cards: Array = g.drawn if g.step == "keep" else [g.gift]
	for i in cards.size():
		var v := YQCardView.new()
		v.name = "Drawn%d" % i
		var r := _pick_rect(i, cards.size())
		v.size = r.size
		v.position = r.position
		_choice.add_child(v)
		v.setup(cards[i])
		v.glow = g.step == "keep" and not _animating
		if g.step == "keep":
			v.tapped.connect(func(_v): _keep(i))
	if g.step == "keep":
		for i in 2:
			var c: Dictionary = g.drawn[i]
			var gain := YQState.points(g.hands[ME] + g.lands[ME] + [c], g.target(ME)) - g.points_of(ME, g.target(ME))
			var r2 := _pick_rect(i)
			var l := UI.label("%+d %s" % [gain, YQState.suit_name(g.target(ME))], Vector2(r2.position.x - 20, r2.end.y + 2), Vector2(r2.size.x + 40, 26), 18, GREEN if gain > 0 else UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			_choice.add_child(l)


# ------------------------------------------------------------------ your moves

func _draw_cards() -> void:
	if not _my_turn() or g.step != "start":
		return
	if not g.draw_two(ME):
		_refresh()
		if g.phase == "over":
			_show_results()
		return
	Sfx.play("draw")
	_animating = true
	_sync_frames()
	for k in 2:
		_fly(g.drawn[k], DRAW_RECT, _pick_rect(k), true, false, false)
	await _wait(0.5)
	_animating = false
	_refresh()


func _keep(i: int) -> void:
	if not _my_turn() or g.step != "keep":
		return
	var c: Dictionary = g.drawn[i]
	var from := _pick_rect(i)
	g.keep(ME, i)
	Sfx.play("card_play")
	_new_id = int(c["id"])
	_animating = true
	_refresh()
	await _fly(c, from, _col_rect(c["suit"]), false, false)
	_animating = false
	_refresh()


func _give_to(p: int) -> void:
	if not _my_turn() or g.step != "give":
		return
	var c: Dictionary = g.gift
	g.give(ME, p)
	Sfx.play("card_play")
	_animating = true
	_refresh()
	await _fly(c, _pick_rect(0, 1), _chip_rect(p), false, false)
	_animating = false
	_say("You gave %s the %s of %s." % [g.names[p], YQState.rank_name(c["rank"]), YQState.suit_name(c["suit"])])
	_refresh()
	if g.turn != ME:
		_run_bots()


func _pick(id: int) -> void:
	if not _my_turn() or g.step != "discard":
		return
	_selected = -1 if _selected == id else id
	Sfx.play("tap")
	_sync_cols()


func _discard() -> void:
	if not _my_turn() or g.step != "discard" or _selected < 0:
		return
	var v: Control = _cols.get_node_or_null("Card%d" % _selected)
	var from := Rect2(v.position, v.size) if v else DRAW_RECT
	var card := {}
	for c in g.hands[ME]:
		if int(c["id"]) == _selected:
			card = c
	g.discard_card(ME, _selected)
	_selected = -1
	_new_id = -1
	Sfx.play("card_play")
	_animating = true
	_refresh()
	await _fly(card, from, Rect2(DRAW_RECT.position + Vector2(30, 40), Vector2(70, 98)), false, false)
	_animating = false
	_refresh()
	_run_bots()


func _call() -> void:
	if not _my_turn() or not g.can_call(ME):
		return
	_selected = -1
	var r := g.call_queen(ME)
	Sfx.play("draw")
	_animating = true
	_refresh()
	var how: String = r["how"]
	var from := QUEEN_RECT
	if how == "summoned":
		from = Rect2(COURT_POS + Vector2(8, 28), Vector2(92, 128))
	elif how == "lured":
		from = _chip_rect(int(r["from"]))
	await _reveal(r["queen"], from, how == "" or how == "drawn")
	_animating = false
	if r["result"] == "win":
		_refresh()
		_show_results()
		return
	_wrong_queen(r["queen"])


## The queen grows into the middle of the table (flipping if she was face down).
func _reveal(q: Dictionary, from: Rect2, face_down: bool) -> void:
	var to := Rect2(255, 250, 210, 294)
	await _fly(q, from, to, face_down, false, true, 0.7, 0.9)


## You drew the wrong queen: keep her, or release her to the Court.
func _wrong_queen(q: Dictionary) -> void:
	var o := _overlay("WrongQueen")
	var v := YQCardView.new()
	v.size = Vector2(220, 308)
	v.position = Vector2(250, 190)
	o.add_child(v)
	v.setup(q)
	var t := UI.label("The Queen of %s arrives…" % YQState.suit_name(q["suit"]), Vector2(30, 90), Vector2(660, 50), 34, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	o.add_child(t)
	var ready: Array = g.ready_suits(ME)
	var mine := YQState.suit_name(ready[0]) if not ready.is_empty() else ""
	o.add_child(UI.label("…but your 60 is in %s. You have %d in %s." % [mine, g.points_of(ME, q["suit"]), YQState.suit_name(q["suit"])], Vector2(40, 520), Vector2(640, 70), 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var keep := UI.button("Keep her", Vector2(80, 620), Vector2(560, 90), UI.ACCENT, 32)
	keep.name = "KeepQueen"
	keep.add_theme_color_override("font_color", Color("#1b2038"))
	o.add_child(keep)
	o.add_child(UI.label("She rules your land once you reach 60 in %s. Others can lure her away." % YQState.suit_name(q["suit"]), Vector2(70, 716), Vector2(580, 60), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var rel := UI.button("Release her to the Court", Vector2(80, 800), Vector2(560, 90), DARK, 30)
	rel.name = "ReleaseQueen"
	o.add_child(rel)
	o.add_child(UI.label("Anyone with 60 in %s can summon her from there." % YQState.suit_name(q["suit"]), Vector2(70, 896), Vector2(580, 60), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var pick := func(k: bool):
		o.queue_free()
		g.queen_choice(ME, k)
		Sfx.play("card_play")
		_say(("You kept the Queen of %s." if k else "You released the Queen of %s to the Court.") % YQState.suit_name(q["suit"]))
		_refresh()
		_run_bots()
	keep.pressed.connect(pick.bind(true))
	rel.pressed.connect(pick.bind(false))


# ------------------------------------------------------------------ the computer's turns

func _run_bots() -> void:
	_busy = true
	_refresh()
	while g.phase == "play" and g.turn != ME and is_inside_tree():
		var p := g.turn
		var care := float(bots[p]["care"])
		var chip: _Chip = _chips[p - 1]
		await _wait(0.4)
		if g.can_call(p):
			var r := g.call_queen(p)
			chip.action = "called a queen!"
			_refresh()
			var how: String = r["how"]
			var from := QUEEN_RECT
			if how == "summoned":
				from = Rect2(COURT_POS + Vector2(8, 28), Vector2(92, 128))
			elif how == "lured":
				from = _col_rect(r["queen"]["suit"]) if int(r["from"]) == ME else _chip_rect(int(r["from"]))
			_say("%s calls a queen…" % g.names[p])
			await _reveal(r["queen"], from, how == "" or how == "drawn")
			if r["result"] == "win":
				_busy = false
				_refresh()
				_show_results()
				return
			var keep := g.bot_keep_queen(p, care)
			var q: Dictionary = r["queen"]
			g.queen_choice(p, keep)
			chip.action = "kept a queen" if keep else "released a queen"
			_say("The Queen of %s wasn't the one. %s %s." % [YQState.suit_name(q["suit"]), g.names[p], "keeps her" if keep else "releases her to the Court"])
			await _fly(q, Rect2(255, 250, 210, 294), _chip_rect(p) if keep else _court_rect(), false, false)
			_refresh()
			continue
		if not g.draw_two(p):
			break
		Sfx.play("draw")
		chip.action = "drew two"
		_refresh()
		_fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT, _chip_rect(p), true, true, false)
		await _fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT.grow(-6), _chip_rect(p), true, true, true, 0.5)
		g.keep(p, g.bot_keep(p, care))
		var c: Dictionary = g.gift
		var to := g.bot_give(p, care)
		g.give(p, to)
		chip.action = "gave %s a card" % ("you" if to == ME else g.names[to])
		Sfx.play("card_play")
		var target := _col_rect(c["suit"]) if to == ME else _chip_rect(to)
		await _fly(c, _chip_rect(p), target, true, false)
		if to == ME:
			_new_id = int(c["id"])
		_say("%s gave %s the %s of %s." % [g.names[p], "you" if to == ME else g.names[to], YQState.rank_name(c["rank"]), YQState.suit_name(c["suit"])])
		if g.step == "discard":
			g.discard_card(p, g.bot_discard(p, care))
		_refresh()
	_busy = false
	_refresh()
	if g.phase == "over":
		_show_results()


# ------------------------------------------------------------------ results

func _show_results() -> void:
	if get_node_or_null("Results") != null:
		return
	var o := _overlay("Results")
	var w := g.winner
	var q: Dictionary = g.held[w] if w >= 0 else {}
	var title := "Yass Queen!" if w == ME else "%s wins!" % g.names[w]
	var t := UI.label(title, Vector2(20, 70), Vector2(680, 80), 60, UI.ACCENT if w == ME else UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	o.add_child(t)
	if not q.is_empty():
		var v := YQCardView.new()
		v.size = Vector2(200, 280)
		v.position = Vector2(260, 170)
		o.add_child(v)
		v.setup(q)
		var crown := TextureRect.new()
		crown.texture = load("res://art/treasure-crown.png")
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.size = Vector2(120, 120)
		crown.position = Vector2(300, 100)
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		o.add_child(crown)
	var who: String = "You" if w == ME else g.names[w]
	var suit := YQState.suit_name(q["suit"]) if not q.is_empty() else ""
	var line := ""
	match g.how:
		"drawn":
			line = "%s drew the Queen of %s from the pile!" % [who, suit]
		"summoned":
			line = "%s summoned the Queen of %s from the Court!" % [who, suit]
		"lured":
			line = "%s lured the Queen of %s away!" % [who, suit]
		"crowned":
			line = "%s reached 60 in %s, and the Queen of %s rules!" % [who, suit, suit]
		_:
			line = "Out of cards! %s had the most points in one suit." % who
	o.add_child(UI.label(line, Vector2(40, 468), Vector2(640, 70), 25, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var y := 556.0
	for p in g.players():
		var s := g.best_suit(p) if g.held[p].is_empty() or p != w else str(g.held[p]["suit"])
		var row := _ResultRow.new()
		row.position = Vector2(56, y)
		row.size = Vector2(608, 76)
		row.who = "You" if p == ME else g.names[p]
		row.suit = s
		row.points = g.points_of(p, s)
		row.winner = p == w
		row.queen = g.held[p]
		o.add_child(row)
		y += 86
	var again := UI.button("Play again", Vector2(110, 1064), Vector2(500, 90), UI.ACCENT, 34)
	again.name = "Again"
	again.add_theme_color_override("font_color", Color("#1b2038"))
	again.pressed.connect(func(): get_tree().reload_current_scene())
	o.add_child(again)
	var menu := UI.button("Menu", Vector2(210, 1170), Vector2(300, 70), DARK, 26)
	menu.name = "Menu"
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://games/yass_queen/scenes/main.tscn"))
	o.add_child(menu)
	Sfx.play("grand" if w == ME else "lose")


func _overlay(o_name: String) -> Control:
	var o := Control.new()
	o.name = o_name
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.04, 0.1, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	add_child(o)
	return o


# ------------------------------------------------------------------ helpers

## A card flying from one place to another, flipping on the way if it turns over.
func _fly(card: Dictionary, from: Rect2, to: Rect2, start_down: bool, end_down: bool, wait := true, dur := 0.5, linger := 0.0) -> void:
	if _speed <= 0.0:
		return
	var v := YQCardView.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = from.position
	v.size = from.size
	v.pivot_offset = from.size / 2
	add_child(v)
	v.setup(card, start_down)
	var d := dur * _speed
	var t := v.create_tween().set_parallel()
	t.tween_property(v, "position", to.position, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(v, "size", to.size, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(v, "pivot_offset", to.size / 2, d)
	if start_down != end_down:
		var f := v.create_tween()
		f.tween_property(v, "scale:x", 0.0, d / 2).set_trans(Tween.TRANS_SINE)
		f.tween_callback(func(): v.setup(card, end_down))
		f.tween_property(v, "scale:x", 1.0, d / 2).set_trans(Tween.TRANS_SINE)
	if linger > 0.0:
		t.chain().tween_interval(linger * _speed)
	t.chain().tween_callback(v.queue_free)
	if wait:
		await get_tree().create_timer(d + linger * _speed).timeout


func _wait(sec: float) -> void:
	if _speed <= 0.0:
		await get_tree().process_frame
		return
	await get_tree().create_timer(sec * _speed).timeout


func _say(text: String) -> void:
	_sub.text = text


func _fast_pref() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(PREFS) == OK and bool(cfg.get_value("table", "fast", false))


func _show_settings() -> Control:
	var o := _overlay("GameSettings")
	o.add_child(UI.panel(Vector2(40, 300), Vector2(640, 620), UI.PANEL, 24))
	var h := UI.label("Settings", Vector2(60, 330), Vector2(600, 60), 40, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	_choice_row(o, "Sound", ["On", "Off"], "On" if Profile.sound_on else "Off", 430, func(v):
		Profile.sound_on = v == "On"
		Sfx.enabled = Profile.sound_on
		Profile.save_profile())
	_choice_row(o, "Cards move", ["Normal", "Fast"], "Fast" if _fast_pref() else "Normal", 540, func(v):
		var cfg := ConfigFile.new()
		cfg.load(PREFS)
		cfg.set_value("table", "fast", v == "Fast")
		cfg.save(PREFS)
		if _speed > 0.0:
			_speed = 0.5 if v == "Fast" else 1.0)
	var leave := UI.button("Leave game", Vector2(110, 660), Vector2(500, 80), DARK, 28)
	leave.name = "Leave"
	leave.pressed.connect(func(): get_tree().change_scene_to_file("res://games/yass_queen/scenes/main.tscn"))
	o.add_child(leave)
	var done := UI.button("Done", Vector2(210, 780), Vector2(300, 90), UI.ACCENT, 32)
	done.name = "Done"
	done.add_theme_color_override("font_color", Color("#1b2038"))
	done.pressed.connect(o.queue_free)
	o.add_child(done)
	return o


func _choice_row(parent: Control, label: String, options: Array, current: String, y: float, pick: Callable) -> void:
	var l := UI.label(label, Vector2(70, y + 14), Vector2(200, 50), 28, UI.TEXT)
	l.add_theme_font_override("font", UI.font(800))
	parent.add_child(l)
	var buttons: Array = []
	var w := 380.0 / options.size()
	for i in options.size():
		var b := UI.button(options[i], Vector2(270 + i * w, y), Vector2(w - 10, 76), DARK, 26)
		b.name = "%s%s" % [label.replace(" ", ""), options[i]]
		buttons.append(b)
		parent.add_child(b)
	var paint := func(chosen: String):
		for j in options.size():
			var on: bool = options[j] == chosen
			var bb: Button = buttons[j]
			bb.add_theme_stylebox_override("normal", UI.box(UI.ACCENT if on else DARK, 14))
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


# ------------------------------------------------------------------ small widgets

## An opponent: portrait, name, last move, and their land (queen and gifts, face up).
class _Chip extends Control:
	signal tapped
	var role := ""
	var title := ""
	var action := ""
	var active := false
	var pickable := false
	var land: Array = []
	var queen := {}
	var _face: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var rank := 2
		for r in SSCards.CHARACTERS:
			if SSCards.CHARACTERS[r]["role"] == role:
				rank = r
		_face = DSCardView.portrait(rank, Vector2(52, 52))
		_face.position = Vector2(8, 8)
		add_child(_face)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			tapped.emit()
			accept_event()

	func _draw() -> void:
		var edge := UI.ACCENT if (active or pickable) else Color(0, 0, 0, 0)
		draw_style_box(UI.box(Color("#3a2c4f") if pickable else Color("#2b2546"), 16, edge, 3 if (active or pickable) else 0), Rect2(Vector2.ZERO, size))
		var f := UI.font(900)
		draw_string(f, Vector2(68, 32), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 72, 22 if size.x > 200 else 19, UI.TEXT)
		draw_string(UI.font(700), Vector2(68, 56), action, HORIZONTAL_ALIGNMENT_LEFT, size.x - 72, 16, Color("#9fe3c6"))
		# Their land: the queen (if any) and the gifts they've been given.
		var x := 8.0
		var items: Array = ([queen] if not queen.is_empty() else []) + land
		var step := minf(34.0, (size.x - 16 - 30) / maxf(1.0, items.size() - 1))
		for i in items.size():
			var c: Dictionary = items[i]
			var r := Rect2(x + i * step, 72, 30, 56)
			var is_q := i == 0 and not queen.is_empty()
			draw_style_box(UI.box(Color("#fbf7ee"), 5, GOLD if is_q else Color("#d9d2c0"), 3 if is_q else 1), r)
			var col := Color("#c8343e") if YQState.color(c["suit"]) == "R" else Color("#1e2233")
			draw_string(f, Vector2(r.position.x, r.position.y + 24), YQState.rank_short(int(c["rank"])), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, col)
			SSCardView.suit_on(self, c["suit"], Vector2(r.position.x + 15, r.position.y + 40), 7, col)


## One suit: its symbol, your points, and a bar toward 60.
class _Meter extends Control:
	var suit := "S"
	var points := 0
	var building := false
	var queen := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var done := points >= YQState.TARGET
		var edge := GOLD if building else Color(0, 0, 0, 0)
		draw_style_box(UI.box(Color("#2b2546"), 14, edge, 3 if building else 0), Rect2(Vector2.ZERO, size))
		var col := Color("#e5483d") if YQState.color(suit) == "R" else Color("#eae6f2")
		SSCardView.suit_on(self, suit, Vector2(24, 30), 13, col)
		draw_string(UI.font(900), Vector2(44, 44), str(points), HORIZONTAL_ALIGNMENT_LEFT, 80, 32, GOLD if done else UI.TEXT)
		draw_string(UI.font(700), Vector2(size.x - 52, 42), "/60", HORIZONTAL_ALIGNMENT_RIGHT, 44, 16, UI.MUTED)
		var bar := Rect2(10, 58, size.x - 20, 16)
		draw_style_box(UI.box(Color(1, 1, 1, 0.08), 8), bar)
		var fill := clampf(float(points) / YQState.TARGET, 0.0, 1.0)
		if fill > 0:
			draw_style_box(UI.box(GOLD if done else Color("#9b7fd6"), 8), Rect2(bar.position, Vector2(maxf(16, bar.size.x * fill), bar.size.y)))
		if queen:
			draw_string(UI.font(900), Vector2(0, 86), "YOUR QUEEN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, GOLD)


class _Tag extends Control:
	var text := ""
	var color := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(UI.box(color, 6), Rect2(Vector2.ZERO, size))
		draw_string(UI.font(900), Vector2(0, size.y - 5), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color.WHITE)


class _ResultRow extends Control:
	var who := ""
	var suit := "S"
	var points := 0
	var winner := false
	var queen := {}

	func _draw() -> void:
		draw_style_box(UI.box(Color("#2b2546"), 14, GOLD if winner else Color(0, 0, 0, 0), 3 if winner else 0), Rect2(Vector2.ZERO, size))
		draw_string(UI.font(900), Vector2(20, 47), who, HORIZONTAL_ALIGNMENT_LEFT, 260, 26, UI.TEXT)
		var col := Color("#e5483d") if YQState.color(suit) == "R" else Color("#eae6f2")
		SSCardView.suit_on(self, suit, Vector2(330, 38), 13, col)
		draw_string(UI.font(900), Vector2(352, 48), "%d" % points, HORIZONTAL_ALIGNMENT_LEFT, 80, 26, GOLD if points >= YQState.TARGET else UI.TEXT)
		if not queen.is_empty():
			var qc := Color("#e5483d") if YQState.color(queen["suit"]) == "R" else Color("#eae6f2")
			draw_string(UI.font(800), Vector2(430, 46), "Queen", HORIZONTAL_ALIGNMENT_LEFT, 90, 20, GOLD)
			SSCardView.suit_on(self, queen["suit"], Vector2(530, 38), 11, qc)
