extends Control
## The Dire Straights table: you (seat 0) against 1-3 computer characters.
## Each turn: TAKE a card (face-down pile or face-up discard), PASS one to the player on
## your left, DISCARD one. After 10 rounds: the final pass (everyone at once), then the
## lowest score wins; ties go to sudden death.

const DARK := Color("#2f3866")
const GREEN := Color("#3fb56b")
const DANGER := Color("#e5483d")
const SET_GOLD := Color("#ffb627")
const COL_W := 48.0
const COL_X0 := 24.0
const HAND_Y := 676.0
const ME := 0

var g: DSState
var bots: Array = []          # per seat: {"role", "care"} (seat 0 = you: {})
var _top: Label
var _sub: Label
var _layer: Control           # the table, rebuilt as things change
var _hand: Control
var _prompt: Label
var _score: Label
var _main: Button
var _note: Label
var _chips: Array = []
var _selected := -1           # the value (2..14) picked for passing or discarding
var _busy := false            # the computer is playing
var _speed := 1.0
var _shown_over := false


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#1d1830")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var rng := RandomNumberGenerator.new()
	var s := OS.get_environment("DS_SEED")
	rng.seed = int(s) if s != "" else randi()
	var opponents := DSPlay.take_next(rng)
	var names: Array = [Profile.display_name if Profile.display_name != "" else "You"]
	bots = [{}]
	for o in opponents:
		names.append(Profile.face_name(o["role"]))
		bots.append(o)
	g = DSState.new().setup(names, rng.randi())
	_speed = 0.0 if OS.get_environment("DS_FAST") != "" else 1.0
	var back := UI.button("‹", Vector2(16, 28), Vector2(64, 64), DARK, 40)
	back.name = "Back"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://games/dire_straights/scenes/main.tscn"))
	add_child(back)
	_top = UI.label("", Vector2(96, 32), Vector2(520, 56), 36, UI.ACCENT)
	_top.add_theme_font_override("font", UI.font(900))
	add_child(_top)
	_sub = UI.label("", Vector2(96, 70), Vector2(540, 30), 20, UI.MUTED)
	add_child(_sub)
	var help := UI.button("?", Vector2(640, 28), Vector2(60, 60), DARK, 30)
	help.pressed.connect(func(): load("res://games/dire_straights/scripts/main.gd").rules_overlay(self))
	add_child(help)
	_build()
	_refresh()


# ------------------------------------------------------------------ layout

func _build() -> void:
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	# Opponents across the top.
	var n := g.players() - 1
	var w := (672.0 - (n - 1) * 12.0) / n
	for i in n:
		var chip := _Chip.new()
		chip.position = Vector2(24 + i * (w + 12), 112)
		chip.size = Vector2(w, 100)
		chip.role = bots[i + 1]["role"]
		_layer.add_child(chip)
		_chips.append(chip)
	# The piles, with one glowing frame around both when it's time to take.
	var pframe := Panel.new()
	pframe.name = "PileFrame"
	pframe.position = Vector2(124, 248)
	pframe.size = Vector2(472, 236)
	pframe.add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.06), 18, UI.ACCENT, 3))
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.visible = false
	_layer.add_child(pframe)
	var ppulse := pframe.create_tween().set_loops()
	ppulse.tween_property(pframe, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
	ppulse.tween_property(pframe, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	var pile := DSCardView.new()
	pile.name = "Pile"
	pile.position = Vector2(176, 262)
	pile.size = Vector2(132, 185)
	_layer.add_child(pile)
	pile.setup({"id": -1, "rank": 2, "suit": "S"}, true)
	pile.tapped.connect(func(_v): _take("down"))
	var slot := Panel.new()
	slot.position = Vector2(412, 262)
	slot.size = Vector2(132, 185)
	slot.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.04), 12, Color(1, 1, 1, 0.18), 2))
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(slot)
	var up := DSCardView.new()
	up.name = "FaceUp"
	up.position = Vector2(412, 262)
	up.size = Vector2(132, 185)
	_layer.add_child(up)
	up.tapped.connect(func(_v): _take("up"))
	for k in 2:
		var l := UI.label(["Face-down pile", "Face-up pile"][k], Vector2(136 + k * 236, 450), Vector2(212, 28), 19, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = ["PileLabel", "UpLabel"][k]
		_layer.add_child(l)
	_prompt = UI.label("", Vector2(20, 484), Vector2(680, 50), 32, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.add_theme_font_override("font", UI.font(900))
	_layer.add_child(_prompt)
	_score = UI.label("", Vector2(20, 534), Vector2(680, 74), 23, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_score.add_theme_font_override("font", UI.font(800))
	_layer.add_child(_score)
	_layer.add_child(UI.label("YOUR HAND", Vector2(24, 612), Vector2(300, 28), 18, UI.MUTED))
	var tip := UI.label("Straights in red · sets in gold", Vector2(300, 612), Vector2(396, 28), 18, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_layer.add_child(tip)
	var frame := Panel.new()
	frame.name = "HandFrame"
	frame.position = Vector2(14, HAND_Y - 8)
	frame.size = Vector2(692, 186)
	frame.add_theme_stylebox_override("panel", UI.box(Color(UI.ACCENT, 0.06), 16, UI.ACCENT, 3))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.visible = false
	_layer.add_child(frame)
	var pulse := frame.create_tween().set_loops()
	pulse.tween_property(frame, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(frame, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	_hand = Control.new()
	_hand.name = "Hand"
	_hand.position = Vector2(0, 0)
	_hand.size = Vector2(720, 1280)
	_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_hand)
	_note = UI.label("", Vector2(20, 960), Vector2(680, 90), 24, Color("#9fe3c6"), HORIZONTAL_ALIGNMENT_CENTER)
	_note.add_theme_font_override("font", UI.font(800))
	_layer.add_child(_note)
	_main = UI.button("", Vector2(60, 1130), Vector2(600, 104), UI.ACCENT, 32)
	_main.name = "Main"
	_main.add_theme_font_override("font", UI.font(800))
	_main.add_theme_color_override("font_color", Color("#1b2038"))
	_main.add_theme_color_override("font_disabled_color", UI.MUTED)
	_main.add_theme_stylebox_override("disabled", UI.box(Color("#2a2342"), 18))
	_main.pressed.connect(_confirm)
	_main.visible = false     # no bottom button: what to tap next glows instead
	_layer.add_child(_main)


func _refresh() -> void:
	var sudden := g.phase == "sudden"
	_top.text = ("Sudden death!" if sudden else "Round %d of %d" % [mini(g.round, DSState.ROUNDS), DSState.ROUNDS])
	if g.step == "final" and g.phase != "over":
		_top.text = "Final pass!" if not sudden else "Sudden death · final pass"
	_top.add_theme_color_override("font_color", DANGER if sudden or g.step == "final" else UI.ACCENT)
	for i in _chips.size():
		var p := i + 1
		var chip: _Chip = _chips[i]
		chip.title = g.names[p]
		chip.cards = g.hands[p].size()
		chip.active = g.turn == p and g.phase != "over"
		chip.out = sudden and not p in g.contenders
		chip.queue_redraw()
	var pile: Control = _layer.get_node("Pile")
	var up: Control = _layer.get_node("FaceUp")
	var top := g.top_discard()
	up.visible = not top.is_empty()
	if not top.is_empty():
		up.setup(top)
	var my_take := _my_turn() and g.step == "take"
	pile.glow = false
	up.glow = false
	(_layer.get_node("PileFrame") as Control).visible = my_take
	(_layer.get_node("HandFrame") as Control).visible = _my_turn() and g.step in ["pass", "discard", "final"]
	(_layer.get_node("PileLabel") as Label).text = "Face-down pile (%d)" % g.stock.size()
	_sync_prompt()
	_sync_hand()


## A gentle pulse on what to tap next.
func _pulse(c: Control, on: bool) -> void:
	var t: Tween = c.get_meta("pulse") if c.has_meta("pulse") else null
	if on and (t == null or not t.is_valid()):
		t = c.create_tween().set_loops()
		t.tween_property(c, "modulate", Color(1.12, 1.12, 1.12), 0.6).set_trans(Tween.TRANS_SINE)
		t.tween_property(c, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)
		c.set_meta("pulse", t)
	elif not on and t != null:
		t.kill()
		c.remove_meta("pulse")
		c.modulate = Color.WHITE


func _my_turn() -> bool:
	return g.phase != "over" and (g.turn == ME or g.step == "final") and not _busy


func _sync_prompt() -> void:
	var sc: Dictionary = DSState.score(g.hands[ME])
	_score.text = _score_line(sc)
	_score.add_theme_color_override("font_color", GREEN if sc["score"] == 0 else UI.TEXT)
	_main.disabled = true
	if g.phase == "over":
		_prompt.text = "Game over"
		_main.text = "See the results"
		_main.disabled = false
		return
	if not _my_turn():
		_prompt.text = "%s is playing…" % g.names[g.turn]
		_main.text = "Waiting…"
		return
	var left: String = g.names[g.left_of(ME)]
	match g.step:
		"take":
			_prompt.text = "Take a card"
			_main.text = "Tap a pile above"
		"pass":
			_prompt.text = "Pass a card to %s" % left
			_main.text = "Tap a card in your hand"
		"discard":
			_prompt.text = "Discard a card"
			_main.text = "Tap a card in your hand"
		"final":
			_prompt.text = "Final pass to %s" % left
			_main.text = "Tap a card in your hand"
	if _selected > 0 and g.step in ["pass", "discard", "final"]:
		var after := _without(_selected)
		var change := " · score %d → %d" % [sc["score"], after] if after != sc["score"] else ""
		_main.text = "Or tap a different card"
		_prompt.text = {"pass": "Pass a card to %s" % left, "discard": "Discard a card", "final": "Final pass to %s" % left}[g.step] + change


## The hand's score line: "Clean!" or its straights.
func _score_line(sc: Dictionary) -> String:
	if sc["runs"].is_empty():
		return "Clean! No straights."
	var parts: Array = []
	for r in sc["runs"]:
		if r["cancelled"]:
			continue   # your set takes care of it (it shows in gold)
		var vals: Array = []
		for k in r["len"]:
			vals.append(DSState.rank_short(int(r["start"]) + k))
		parts.append("%s +%d" % ["-".join(vals), r["points"]])
	if parts.is_empty():
		return "Score 0"
	return "Score %d   ·   %s" % [sc["score"], "  ·  ".join(parts)]


## Your score if you gave up one card of this value.
func _without(rank: int) -> int:
	var rest: Array = g.hands[ME].duplicate()
	for c in rest:
		if int(c["rank"]) == rank:
			rest.erase(c)
			break
	return DSState.score(rest)["score"]


# ------------------------------------------------------------------ your hand: one column per value

## A low Ace column (only when you hold an Ace), then 2..K, then the Ace.
func _sync_hand() -> void:
	for c in _hand.get_children():
		_hand.remove_child(c)
		c.queue_free()
	var counts := DSState.counts(g.hands[ME])
	var sc: Dictionary = DSState.score(g.hands[ME])
	var picking := _my_turn() and g.step in ["pass", "discard", "final"]
	var columns := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]
	for i in columns.size():
		var v: int = columns[i]
		var real := 14 if v == 1 else v
		var n := int(counts.get(real, 0))
		var col := _Column.new()
		col.position = Vector2(COL_X0 + i * COL_W, HAND_Y)
		col.size = Vector2(COL_W - 3, 176)
		col.value = v
		col.count = n
		col.low_ace = v == 1
		col.selected = _selected == real and picking
		col.is_set = not sc["set"].is_empty() and int(sc["set"]["rank"]) == real
		col.pickable = picking and n > 0
		col.name = "Col%d" % v
		if n > 0:
			var face := DSCardView.portrait(v, Vector2(43, 43))
			face.position = Vector2(1, 44)
			face.modulate.a = 0.55 if v == 1 else 1.0
			col.add_child(face)
		col.tapped.connect(_pick_value.bind(real))
		_hand.add_child(col)
	# Straights: a red band under each run, gold if your set cancels it.
	for r in sc["runs"]:
		var x0 := COL_X0 + (int(r["start"]) - 1) * COL_W
		var band := Panel.new()
		band.position = Vector2(x0 + 2, HAND_Y + 186)
		band.size = Vector2(int(r["len"]) * COL_W - 7, 34)
		band.add_theme_stylebox_override("panel", UI.box(SET_GOLD if r["cancelled"] else DANGER, 10))
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hand.add_child(band)
		var lab := UI.label("+0" if r["cancelled"] else "+%d" % r["points"], Vector2.ZERO, band.size, 20, Color("#1b2038") if r["cancelled"] else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		lab.add_theme_font_override("font", UI.font(900))
		band.add_child(lab)
	if sc["runs"].is_empty():
		var clean := UI.label("No straights in your hand!", Vector2(24, HAND_Y + 186), Vector2(672, 34), 22, GREEN, HORIZONTAL_ALIGNMENT_CENTER)
		clean.add_theme_font_override("font", UI.font(900))
		_hand.add_child(clean)
	_action_button(picking)


## The button for the picked stack, right above it: "Pass to Juno" or "Discard".
func _action_button(picking: bool) -> void:
	if not picking or _selected < 0:
		return
	var index := _selected - 1          # the high Ace column for Aces
	var cx := COL_X0 + index * COL_W + (COL_W - 3) / 2.0
	var w := 236.0
	var left: String = g.names[g.left_of(ME)]
	var b := UI.button(("Discard" if g.step == "discard" else "Pass to %s" % left), Vector2(clampf(cx - w / 2, 10, 710 - w), HAND_Y - 82), Vector2(w, 62), UI.ACCENT, 25)
	b.name = "ActionPop"
	b.add_theme_font_override("font", UI.font(900))
	b.add_theme_color_override("font_color", Color("#1b2038"))
	b.pressed.connect(_confirm)
	_hand.add_child(b)
	var tip := _Pointer.new()
	tip.position = Vector2(cx - 12, HAND_Y - 21)
	tip.size = Vector2(24, 14)
	_hand.add_child(tip)
	b.pivot_offset = b.size / 2
	b.scale = Vector2(0.85, 0.85)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _pick_value(rank: int) -> void:
	if not _my_turn() or not g.step in ["pass", "discard", "final"]:
		return
	if not g.hands[ME].any(func(c): return int(c["rank"]) == rank):
		return
	_selected = -1 if _selected == rank else rank
	Sfx.play("tap")
	_sync_prompt()
	_sync_hand()


# ------------------------------------------------------------------ your moves

func _take(from: String) -> void:
	if not _my_turn() or g.step != "take":
		return
	if not g.take(ME, from):
		return
	Sfx.play("draw")
	var c: Dictionary = g.hands[ME][-1]
	_say("You took the %s%s." % [DSState.rank_name(c["rank"]), " from the face-up pile" if from == "up" else " from the pile"])
	_selected = -1
	_refresh()


func _confirm() -> void:
	if g.phase == "over":
		_show_results()
		return
	if not _my_turn() or _selected < 0:
		return
	var card := _card_of(ME, _selected)
	if card.is_empty():
		return
	if g.step == "final":
		_final_pass(int(card["id"]))
		return
	if g.step == "pass":
		g.pass_card(ME, int(card["id"]))
		Sfx.play("card_play")
		_say("You passed a %s to %s." % [DSState.rank_name(_selected), g.names[g.left_of(ME)]])
		_selected = -1
		_refresh()
	elif g.step == "discard":
		var round_before := g.round
		var phase_before := g.phase
		g.discard_card(ME, int(card["id"]))
		Sfx.play("card_play")
		_selected = -1
		_refresh()
		_after_turn(round_before, phase_before)


## Everyone passes one card left at once; then hands are scored.
func _final_pass(my_id: int) -> void:
	var ids: Array = [my_id]
	for p in range(1, g.players()):
		ids.append(g.bot_final_choice(p, float(bots[p]["care"])))
	var before: Array = g.hands[ME].duplicate()
	var phase_before := g.phase
	if not g.final_pass(ids):
		return
	Sfx.play("card_play")
	_selected = -1
	var got := _new_card(before, g.hands[ME])
	if not got.is_empty():
		_say("Final pass: %s passed you a %s." % [g.names[g.players() - 1], DSState.rank_name(got["rank"])])
	_refresh()
	if not got.is_empty():
		_flash(int(got["rank"]))
	if g.phase == "over":
		await _wait(0.9)
		_show_results()
	elif g.phase == "sudden" and phase_before != "sudden":
		_sudden_death()
	elif g.phase == "sudden":
		_say(_note.text + "\nStill tied! Another round of sudden death.")


func _card_of(p: int, rank: int) -> Dictionary:
	for c in g.hands[p]:
		if int(c["rank"]) == rank:
			return c
	return {}


# ------------------------------------------------------------------ the computer's turns

func _after_turn(round_before: int, phase_before: String) -> void:
	if g.phase == "over":
		_refresh()
		_show_results()
		return
	if g.turn != ME:
		_run_bots()
		return
	_round_started(round_before, phase_before)


func _run_bots() -> void:
	_busy = true
	_refresh()
	while g.phase != "over" and g.turn != ME and is_inside_tree():
		var p := g.turn
		var round_before := g.round
		var phase_before := g.phase
		await _wait(0.35)
		var hand_before: Array = g.hands[ME].duplicate()
		var moves := g.bot_turn(p, float(bots[p]["care"]))
		for m in moves:
			match m["t"]:
				"take":
					_chips[p - 1].action = "took the face-up card" if m["from"] == "up" else "took from the pile"
					Sfx.play("draw")
				"pass":
					_chips[p - 1].action = "passed to %s" % ("you" if g.left_of(p) == ME else g.names[g.left_of(p)])
				"discard":
					_chips[p - 1].action = "discarded a %s" % DSState.rank_name(g.top_discard()["rank"])
					Sfx.play("card_play")
			_refresh()
			await _wait(0.3)
		if g.left_of(p) == ME:
			var got := _new_card(hand_before, g.hands[ME])
			if not got.is_empty():
				_say("%s passed you a %s." % [g.names[p], DSState.rank_name(got["rank"])])
				_flash(int(got["rank"]))
		if g.turn == ME or g.phase == "over":
			_busy = false
			if g.step == "final":
				_say("That's the last turn. Final pass: everyone passes one card to the left at the same time, then hands are revealed.")
			_refresh()
			if g.phase == "over":
				_show_results()
			else:
				_round_started(round_before, phase_before)
			return
	_busy = false
	_refresh()


func _new_card(before: Array, after: Array) -> Dictionary:
	var ids := {}
	for c in before:
		ids[int(c["id"])] = true
	for c in after:
		if not ids.has(int(c["id"])):
			return c
	return {}


func _round_started(round_before: int, phase_before: String) -> void:
	if g.phase == "sudden" and phase_before != "sudden":
		_sudden_death()
	elif g.round != round_before and g.phase == "play" and g.round == DSState.ROUNDS:
		_say("Last round! Make it count.")


func _wait(sec: float) -> void:
	if _speed <= 0.0:
		await get_tree().process_frame
		return
	await get_tree().create_timer(sec * _speed).timeout


func _say(text: String) -> void:
	_note.text = text


func _flash(rank: int) -> void:
	var col: Control = _hand.get_node_or_null("Col%d" % rank)
	if col == null:
		return
	col.pivot_offset = col.size / 2
	var t := col.create_tween()
	t.tween_property(col, "scale", Vector2(1.18, 1.18), 0.15)
	t.tween_property(col, "scale", Vector2.ONE, 0.2)


# ------------------------------------------------------------------ sudden death and results

func _sudden_death() -> void:
	var tied: Array = g.contenders.map(func(p): return "you" if p == ME else g.names[p])
	var you_in := ME in g.contenders
	var o := _overlay("Sudden death!")
	var body := "%s tied. Everyone plays one more round and final pass, and only %s can win it.\nEvery pass counts!" % [_join(tied), "you two" if tied.size() == 2 and you_in else "those players"]
	if not you_in:
		body += "\n\nYou're out of the running, but your passes can still decide it."
	var l := UI.label(body, Vector2(80, 520), Vector2(560, 220), 27, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", UI.font(800))
	o.add_child(l)
	_overlay_button(o, "Let's go!", func(): o.queue_free())
	Sfx.play("grand")


func _join(names: Array) -> String:
	var out: Array = []
	for i in names.size():
		var n: String = names[i]
		out.append(n.capitalize() if i == 0 and n == "you" else n)
	if out.size() <= 2:
		return " and ".join(out)
	return ", ".join(out.slice(0, out.size() - 1)) + " and " + out[-1]


func _show_results() -> void:
	if _shown_over:
		return
	_shown_over = true
	var won := g.winners == [ME]
	var title := "You win!" if won else ("It's a shared win!" if g.winners.size() > 1 else "%s wins!" % g.names[g.winners[0]])
	var o := _overlay(title)
	o.name = "Results"
	Sfx.play("grand" if won else "lose")
	var y := 420.0
	if g.sudden_rounds > 0:
		var sd := UI.label("Decided in sudden death (%d extra round%s)" % [g.sudden_rounds, "" if g.sudden_rounds == 1 else "s"], Vector2(60, 340), Vector2(600, 34), 22, DANGER, HORIZONTAL_ALIGNMENT_CENTER)
		o.add_child(sd)
	# Everyone's hand, lowest score first.
	var order: Array = range(g.players())
	order.sort_custom(func(a, b): return DSState.score(g.hands[a])["score"] < DSState.score(g.hands[b])["score"])
	for p in order:
		var sc: Dictionary = DSState.score(g.hands[p])
		var row := _Strip.new()
		row.position = Vector2(56, y)
		row.size = Vector2(608, 120)
		row.who = "You" if p == ME else g.names[p]
		row.counts = DSState.counts(g.hands[p])
		row.result = sc
		row.winner = p in g.winners
		o.add_child(row)
		y += 132
	var again := UI.button("Play again", Vector2(110, 1000), Vector2(500, 96), UI.ACCENT, 34)
	again.add_theme_color_override("font_color", Color("#1b2038"))
	again.pressed.connect(func(): get_tree().reload_current_scene())
	o.add_child(again)
	var menu := UI.button("Menu", Vector2(210, 1110), Vector2(300, 70), DARK, 26)
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://games/dire_straights/scenes/main.tscn"))
	o.add_child(menu)


func _overlay(title: String) -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.1, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var emblem := CardGameEmblem.new()
	emblem.kind = "dire_straights"
	emblem.position = Vector2(270, 120)
	emblem.size = Vector2(180, 140)
	o.add_child(emblem)
	var h := UI.label(title, Vector2(40, 270), Vector2(640, 70), 54, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	add_child(o)
	return o


func _overlay_button(o: Control, text: String, cb: Callable) -> void:
	var b := UI.button(text, Vector2(160, 800), Vector2(400, 100), UI.ACCENT, 34)
	b.add_theme_color_override("font_color", Color("#1b2038"))
	b.pressed.connect(cb)
	o.add_child(b)


# ------------------------------------------------------------------ little drawings

## One value in your hand: its character, how many you hold, and whether it's picked.
class _Column extends Control:
	signal tapped
	var value := 2
	var count := 0
	var low_ace := false
	var selected := false
	var is_set := false
	var pickable := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
			tapped.emit()
			accept_event()

	func _draw() -> void:
		var w := size.x
		var f := UI.font(900)
		var label := DSState.rank_short(value)
		draw_string(f, Vector2(0, 24), label, HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color("#cfd3e8") if count > 0 else Color("#4b4566"))
		var card := Rect2(0, 30, w, 100)
		if count == 0:
			draw_style_box(UI.box(Color(1, 1, 1, 0.04), 8, Color(1, 1, 1, 0.12), 1), card)
			return
		var edge := SET_GOLD if is_set else (UI.ACCENT if selected else Color("#d9d2c0"))
		draw_style_box(UI.box(Color("#fbf7ee") if not low_ace else Color("#d9d3c4"), 8, edge, 4 if (selected or is_set) else 1), card)
		# How many you hold: a number and little stacked edges.
		for k in mini(count - 1, 3):
			draw_line(Vector2(4, 133 + k * 4), Vector2(w - 4, 133 + k * 4), Color("#fbf7ee", 0.6), 2)
		draw_string(f, Vector2(0, 168), "×%d" % count, HORIZONTAL_ALIGNMENT_CENTER, w, 22, SET_GOLD if is_set else Color.WHITE)
		if selected:
			draw_style_box(UI.box(Color(UI.ACCENT, 0.0), 10, UI.ACCENT, 3), Rect2(-3, -3, w + 6, size.y + 6))
		if low_ace:
			draw_string(UI.font(700), Vector2(0, 122), "low", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color("#6b647f"))


## The little arrow from the pop-up button down to its stack.
class _Pointer extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x / 2, size.y)]), UI.ACCENT)


## An opponent: portrait, name, and what they just did.
class _Chip extends Control:
	var role := ""
	var title := ""
	var cards := 0
	var active := false
	var out := false
	var action := "":
		set(v):
			action = v
			queue_redraw()
	var _face: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rank := 2
		for r in SSCards.CHARACTERS:
			if SSCards.CHARACTERS[r]["role"] == role:
				rank = r
		_face = DSCardView.portrait(rank, Vector2(70, 70))
		_face.position = Vector2(8, 15)
		add_child(_face)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UI.box(Color("#2b2546") if not active else Color("#3d3466"), 16, UI.ACCENT if active else Color(0, 0, 0, 0), 3 if active else 0), r)
		var f := UI.font(900)
		var x := 82.0
		var w := size.x - x - 8
		draw_string(f, Vector2(x, 44), title, HORIZONTAL_ALIGNMENT_LEFT, w, 26 if size.x > 300 else 21, UI.TEXT)
		draw_string(UI.font(700), Vector2(x, 76), ("Out of the running" if out else action), HORIZONTAL_ALIGNMENT_LEFT, w, 18 if size.x > 300 else 16, DANGER if out else Color("#9fe3c6"))
		if _face:
			_face.modulate.a = 0.4 if out else 1.0


## A revealed hand at the end: 13 little value boxes, straights underlined.
class _Strip extends Control:
	var who := ""
	var counts := {}
	var result := {}
	var winner := false

	func _draw() -> void:
		draw_style_box(UI.box(Color("#2b2546"), 16, UI.ACCENT if winner else Color(0, 0, 0, 0), 3 if winner else 0), Rect2(Vector2.ZERO, size))
		var f := UI.font(900)
		draw_string(f, Vector2(18, 36), who, HORIZONTAL_ALIGNMENT_LEFT, 380, 26, UI.TEXT)
		var s: int = result["score"]
		draw_string(f, Vector2(size.x - 220, 36), ("Clean! 0" if s == 0 else "Score %d" % s), HORIZONTAL_ALIGNMENT_RIGHT, 200, 26, GREEN if s == 0 else UI.ACCENT)
		var bw := (size.x - 36) / 14.0
		for i in 14:
			var v := i + 1
			var real := 14 if v == 1 else v
			var n := int(counts.get(real, 0))
			var box := Rect2(18 + i * bw, 52, bw - 3, 34)
			draw_style_box(UI.box(Color("#fbf7ee") if n > 0 else Color(1, 1, 1, 0.05), 5), box)
			if n > 0:
				draw_string(f, box.position + Vector2(0, 24), DSState.rank_short(v), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 17, Color("#1e2233"))
		for r in result["runs"]:
			var x0 := 18 + (int(r["start"]) - 1) * bw
			draw_style_box(UI.box(SET_GOLD if r["cancelled"] else DANGER, 4), Rect2(x0, 92, int(r["len"]) * bw - 3, 12))
