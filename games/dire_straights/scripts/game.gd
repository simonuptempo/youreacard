extends Control
## The Dire Straights table: you (seat 0) against 1-3 computer characters.
## Each turn: TAKE a card (face-down pile or the discard pile), PASS one to the player on
## your left, DISCARD one. After 7 rounds: the final pass (everyone at once), then the
## lowest score wins; ties go to sudden death.
## Every step is guided: a blinking frame around what to tap, a prompt saying what to do,
## and cards that fly where they go (into your row, off to an opponent, onto the discard pile).

const DARK := Color("#2f3866")
const GREEN := Color("#3fb56b")
const DANGER := Color("#e5483d")
const SET_GOLD := Color("#ffb627")
const COL_W := 48.0
const COL_X0 := 24.0
const HAND_Y := 620.0
const ME := 0
const PILE_RECT := Rect2(176, 306, 132, 185)
const DISCARD_RECT := Rect2(412, 306, 132, 185)
const CHIPS_W := 516.0         # the opponents' row; the score box sits to its right
const PREFS := "user://ds_preferences.cfg"

var g: DSState
var bots: Array = []          # per seat: {"role", "care"} (seat 0 = you: {})
var _top: Label
var _sub: Label
var _layer: Control           # the table
var _hand: Control
var _take_prompt: Label       # step 1, inside the frame around the piles
var _take_sub: Label
var _prompt: Label            # steps 2 and 3, just above your row
var _score_num: Label
var _score_box: Panel
var _main: Button
var _note: Label
var _chips: Array = []
var _selected := -1           # the value (2..14) picked for passing or discarding
var _new_rank := -1           # the value you just got (highlighted in your row)
var _busy := false            # the computer is playing
var _animating := false       # one of your cards is on its way
var _speed := 1.0
var _shown_over := false
# Online (DSOnline.game_id set when opening the table)
const POLL := 2.5
var _online := false
var _game_id := ""
var _move_count := 0
var _seen := 0                # events already shown
var _final_waiting := false   # you've picked your final pass; the other player hasn't
var _polling := false


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#1d1830")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if DSOnline.game_id != "":
		_online = true
		_game_id = DSOnline.game_id
		DSOnline.game_id = ""
		var loading := UI.label("Loading your game…", Vector2(0, 560), Vector2(720, 80), 32, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		add_child(loading)
		var r := await DSOnline.call_fn(Online, "state", {"game_id": _game_id})
		loading.queue_free()
		if not r["ok"]:
			_fatal(r["error"])
			return
		_adopt(r["data"])
		_seen = g.events.size()
		bots = [{}, {"role": "", "care": 0.0}]
	else:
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
	_speed = 0.5 if _fast_pref() else 1.0
	if OS.get_environment("DS_FAST") != "":
		_speed = 0.0
	var back := UI.button("‹", Vector2(16, 28), Vector2(64, 64), DARK, 40)
	back.name = "Back"
	back.pressed.connect(_leave)
	add_child(back)
	_top = UI.label("", Vector2(96, 32), Vector2(460, 56), 36, UI.ACCENT)
	_top.add_theme_font_override("font", UI.font(900))
	add_child(_top)
	_sub = UI.label("", Vector2(96, 70), Vector2(460, 30), 20, UI.MUTED)
	add_child(_sub)
	var gear := UI.button("", Vector2(568, 28), Vector2(60, 60), DARK, 30)
	gear.name = "Settings"
	gear.tooltip_text = "Settings"
	gear.add_child(Icon.make("gear", Vector2(12, 12), Vector2(36, 36)))
	gear.pressed.connect(_show_settings)
	add_child(gear)
	var help := UI.button("?", Vector2(640, 28), Vector2(60, 60), DARK, 30)
	help.name = "Help"
	help.pressed.connect(func(): load("res://games/dire_straights/scripts/main.gd").rules_overlay(self))
	add_child(help)
	_build()
	_refresh()
	if _online:
		if g.phase == "over":
			_show_results()
		elif g.phase == "sudden" and g.turn == ME and g.step == "take" and g.events.size() > 0 and g.events[-1]["kind"] == "sudden":
			_sudden_death()
		_poll_loop()


func _leave() -> void:
	_online = false     # stops polling
	get_tree().change_scene_to_file("res://games/dire_straights/scenes/online.tscn" if _game_id != "" else "res://games/dire_straights/scenes/main.tscn")


func _fatal(text: String) -> void:
	add_child(UI.label(text, Vector2(40, 520), Vector2(640, 120), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var b := UI.button("Back", Vector2(210, 680), Vector2(300, 80), DARK, 28)
	b.pressed.connect(_leave)
	add_child(b)


# ------------------------------------------------------------------ online

## Take the server's view of the game (you are player 0 in it).
func _adopt(data: Dictionary) -> void:
	g = DSState.from_view(data["view"])
	_move_count = int(data.get("move_count", 0))
	_final_waiting = bool(data["view"].get("final_waiting", false))


## Send one of your moves; the server's answer becomes the table. False if refused.
func _remote(m: Dictionary) -> bool:
	var r := await DSOnline.call_fn(Online, "act", {"game_id": _game_id, "move": m})
	if not r["ok"]:
		_say(str(r["error"]))
		await _poll_once(true)
		return false
	_adopt(r["data"])
	return true


func _poll_loop() -> void:
	if _polling:
		return
	_polling = true
	while _online and is_inside_tree():
		await get_tree().create_timer(POLL).timeout
		if not _online or not is_inside_tree():
			break
		if _busy or _animating or g.phase == "over":
			continue
		await _poll_once()
	_polling = false


## Fetch the game; if the other player moved, show their moves, then the new table.
func _poll_once(force := false) -> void:
	var r := await DSOnline.call_fn(Online, "state", {"game_id": _game_id})
	if not r["ok"] or not is_inside_tree():
		return
	if int(r["data"].get("move_count", 0)) == _move_count and not force:
		return
	var phase_before := g.phase
	var round_before := g.round
	var view := DSState.from_view(r["data"]["view"])
	var fresh: Array = view.events.slice(_seen)
	_busy = true
	await _replay(fresh)
	_adopt(r["data"])
	_seen = g.events.size()
	_busy = false
	_refresh()
	_after_online(phase_before, round_before)


func _after_online(phase_before: String, round_before: int) -> void:
	if g.phase == "over":
		await _wait(0.6)
		_show_results()
	elif g.phase == "sudden" and phase_before != "sudden":
		_sudden_death()
	elif g.turn == ME and g.step == "final" and not _final_waiting:
		_say("That's the last turn. Final pass: you both pass one card at the same time, then hands are revealed.")
	else:
		_round_started(round_before, phase_before)


## Show the other player's moves (and a finished final pass) with the usual animations.
func _replay(events: Array) -> void:
	var finals: Array = events.filter(func(e): return e["kind"] == "final")
	var chip: _Chip = _chips[0]
	for e in events:
		if e["p"] != 1 or e["kind"] == "final":
			continue
		var c: Dictionary = e["card"]
		match e["kind"]:
			"take_down":
				chip.action = "took face-down"
				Sfx.play("draw")
				await _fly({"id": -1, "rank": 2, "suit": "S"}, PILE_RECT, _off_top(1), true, true)
			"take_up":
				chip.action = "took the %s" % DSState.rank_name(c["rank"])
				Sfx.play("draw")
				await _fly(c, DISCARD_RECT, _off_top(1), false, false)
			"pass":
				chip.action = "passed to you"
				await _fly(c, _chip_rect(1), _col_rect(int(c["rank"])), true, false)
				_new_rank = int(c["rank"])
				_say("%s passed you a %s." % [g.names[1], DSState.rank_name(c["rank"])])
			"discard":
				chip.action = "discarded a %s" % DSState.rank_name(c["rank"])
				Sfx.play("card_play")
				await _fly(c, _chip_rect(1), DISCARD_RECT, true, false)
				_sync_piles(c)
		await _wait(0.15)
	if finals.size() >= 2:
		var mine: Dictionary = {}
		var theirs: Dictionary = {}
		for e in finals:
			if e["p"] == ME:
				mine = e["card"]
			else:
				theirs = e["card"]
		Sfx.play("card_play")
		if not mine.is_empty():
			_fly(mine, _col_rect(int(mine["rank"])), _chip_rect(1), false, true, false)
		if not theirs.is_empty():
			await _fly(theirs, _chip_rect(1), _col_rect(int(theirs["rank"])), true, false)
			_new_rank = int(theirs["rank"])
			_say("Final pass: %s passed you a %s." % [g.names[1], DSState.rank_name(theirs["rank"])])


# ------------------------------------------------------------------ layout

func _build() -> void:
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	# Opponents across the top, your score to their right (under the ? button).
	var n := g.players() - 1
	var w := (CHIPS_W - (n - 1) * 10.0) / n
	for i in n:
		var chip := _Chip.new()
		chip.position = Vector2(24 + i * (w + 10), 112)
		chip.size = Vector2(w, 100)
		chip.role = bots[i + 1]["role"]
		chip.title = g.names[i + 1]
		_layer.add_child(chip)
		_chips.append(chip)
	_score_box = Panel.new()
	_score_box.name = "ScoreBox"
	_score_box.position = Vector2(556, 112)
	_score_box.size = Vector2(144, 100)
	_score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_score_box)
	_score_box.add_child(UI.label("YOUR SCORE", Vector2(0, 8), Vector2(144, 24), 16, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_score_num = UI.label("0", Vector2(0, 30), Vector2(144, 62), 46, GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	_score_num.name = "Score"
	_score_num.add_theme_font_override("font", UI.font(900))
	_score_box.add_child(_score_num)
	# Step 1: one blinking frame around both piles, with the prompt inside it.
	_layer.add_child(_blinking_frame("PileFrame", Vector2(88, 226), Vector2(544, 304)))
	_take_prompt = UI.label("Step 1: Take a card", Vector2(88, 234), Vector2(544, 40), 29, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_take_prompt.name = "TakePrompt"
	_take_prompt.add_theme_font_override("font", UI.font(900))
	_layer.add_child(_take_prompt)
	_take_sub = UI.label("from either pile", Vector2(88, 272), Vector2(544, 28), 20, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_layer.add_child(_take_sub)
	var pile := DSCardView.new()
	pile.name = "Pile"
	pile.position = PILE_RECT.position
	pile.size = PILE_RECT.size
	_layer.add_child(pile)
	pile.setup({"id": -1, "rank": 2, "suit": "S"}, true)
	pile.tapped.connect(func(_v): _take("down"))
	var slot := Panel.new()
	slot.position = DISCARD_RECT.position
	slot.size = DISCARD_RECT.size
	slot.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.04), 12, Color(1, 1, 1, 0.18), 2))
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(slot)
	var up := DSCardView.new()
	up.name = "FaceUp"
	up.position = DISCARD_RECT.position
	up.size = DISCARD_RECT.size
	_layer.add_child(up)
	up.tapped.connect(func(_v): _take("up"))
	# A round "or" between the piles: take one or the other.
	var orb := Panel.new()
	orb.name = "OrBadge"
	orb.position = Vector2(332, 370)
	orb.size = Vector2(56, 56)
	orb.add_theme_stylebox_override("panel", UI.box(Color("#2b2546"), 28, Color(1, 1, 1, 0.25), 2))
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ol := UI.label("or", Vector2(0, 0), Vector2(56, 52), 24, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	ol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ol.add_theme_font_override("font", UI.font(800))
	orb.add_child(ol)
	_layer.add_child(orb)
	for k in 2:
		var l := UI.label(["Face-down pile", "Discard pile"][k], Vector2(136 + k * 236, 494), Vector2(212, 28), 19, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = ["PileLabel", "UpLabel"][k]
		_layer.add_child(l)
	# Steps 2 and 3: the frame moves to your row, with the prompt just above it.
	_layer.add_child(_blinking_frame("HandFrame", Vector2(14, 556), Vector2(692, 294)))
	_prompt = UI.label("", Vector2(14, 564), Vector2(692, 46), 28, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.name = "Prompt"
	_prompt.add_theme_font_override("font", UI.font(900))
	_layer.add_child(_prompt)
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
	_main.pressed.connect(_confirm)
	_main.visible = false     # no bottom button: what to tap next blinks instead
	_layer.add_child(_main)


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
		chip.active = g.turn == p and g.phase != "over" and g.step != "final"
		chip.out = sudden and not p in g.contenders
		chip.queue_redraw()
	_sync_piles()
	_sync_prompt()
	_sync_hand()


## The discard pile shows its top card (or `top`, while a card is still flying there).
func _sync_piles(top = null) -> void:
	var up: DSCardView = _layer.get_node("FaceUp")
	var shown: Dictionary = g.top_discard() if top == null else top
	up.visible = not shown.is_empty()
	if not shown.is_empty():
		up.setup(shown)
	var my_take := _my_turn() and g.step == "take"
	(_layer.get_node("PileFrame") as Control).visible = my_take
	_take_prompt.visible = my_take
	_take_sub.visible = my_take
	(_layer.get_node("OrBadge") as Control).visible = my_take
	(_layer.get_node("HandFrame") as Control).visible = _my_turn() and g.step in ["pass", "discard", "final"]


func _my_turn() -> bool:
	return g.phase != "over" and (g.turn == ME or g.step == "final") and not _busy and not _animating and not _final_waiting


func _sync_prompt() -> void:
	var sc: Dictionary = DSState.score(g.hands[ME])
	_score_num.text = str(sc["score"])
	_score_num.add_theme_color_override("font_color", GREEN if sc["score"] == 0 else DANGER)
	_score_box.add_theme_stylebox_override("panel", UI.box(Color("#2b2546"), 16, GREEN if sc["score"] == 0 else DANGER, 3))
	if _animating:
		return
	_prompt.add_theme_color_override("font_color", UI.ACCENT)
	if g.phase == "over":
		_prompt.text = "Game over"
		return
	if _final_waiting:
		_prompt.text = "Waiting for %s's final pass…" % g.names[1]
		_prompt.add_theme_color_override("font_color", UI.MUTED)
		return
	if not _my_turn():
		_prompt.text = "%s's turn…" % g.names[g.turn]
		_prompt.add_theme_color_override("font_color", UI.MUTED)
		return
	var left: String = g.names[g.left_of(ME)]
	match g.step:
		"take":
			_prompt.text = ""
		"pass":
			_prompt.text = "Step 2: Click to pass a card to %s" % left
		"discard":
			_prompt.text = "Step 3: Click to discard one card"
		"final":
			_prompt.text = "Final pass: click to pass a card to %s" % left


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
	for i in 14:
		var v: int = i + 1
		var real := 14 if v == 1 else v
		var n := int(counts.get(real, 0))
		var col := _Column.new()
		col.position = Vector2(COL_X0 + i * COL_W, HAND_Y)
		col.size = Vector2(COL_W - 3, 176)
		col.value = v
		col.count = n
		col.low_ace = v == 1
		col.selected = _selected == real and picking
		col.fresh = _new_rank == real and n > 0 and v != 1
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


## The button for the picked stack, right under it: "Pass to Juno" or "Discard".
func _action_button(picking: bool) -> void:
	if not picking or _selected < 0:
		return
	var index := _selected - 1          # the high Ace column for Aces
	var cx := COL_X0 + index * COL_W + (COL_W - 3) / 2.0
	var w := 236.0
	var left: String = g.names[g.left_of(ME)]
	var b := UI.button(("Discard" if g.step == "discard" else "Pass to %s" % left), Vector2(clampf(cx - w / 2, 10, 710 - w), HAND_Y + 240), Vector2(w, 62), UI.ACCENT, 25)
	b.name = "ActionPop"
	b.add_theme_font_override("font", UI.font(900))
	b.add_theme_color_override("font_color", Color("#1b2038"))
	b.pressed.connect(_confirm)
	_hand.add_child(b)
	var tip := _Pointer.new()
	tip.position = Vector2(cx - 12, HAND_Y + 226)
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
	_sync_hand()


# ------------------------------------------------------------------ where cards fly

## The spot in your row for a value (Aces land on the high Ace).
func _col_rect(rank: int) -> Rect2:
	return Rect2(COL_X0 + (rank - 1) * COL_W, HAND_Y + 30, COL_W - 3, 100)


func _chip_rect(p: int) -> Rect2:
	var chip: _Chip = _chips[p - 1]
	return Rect2(chip.position + Vector2(18, 15), Vector2(50, 70))


func _off_top(p: int) -> Rect2:
	var chip: _Chip = _chips[p - 1]
	return Rect2(chip.position.x + chip.size.x / 2 - 30, -200, 60, 84)


func _spot(p: int, rank: int) -> Rect2:
	return _col_rect(rank) if p == ME else _chip_rect(p)


## A card flying from one place to another, flipping over on the way if it turns face up
## (or down). Waits for it to land unless `wait` is false.
func _fly(card: Dictionary, from: Rect2, to: Rect2, start_down: bool, end_down: bool, wait := true, dur := 0.5) -> void:
	if _speed <= 0.0:
		return
	var v := DSCardView.new()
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
	t.chain().tween_callback(v.queue_free)
	if wait:
		await get_tree().create_timer(d).timeout


# ------------------------------------------------------------------ your moves

func _take(from: String) -> void:
	if not _my_turn() or g.step != "take":
		return
	var top := g.top_discard()
	var c: Dictionary
	if _online:
		var before: Array = g.hands[ME].map(func(x): return int(x["id"]))
		_animating = true
		var ok := await _remote({"t": "take", "from": from})
		_animating = false
		if not ok:
			_refresh()
			return
		_seen = g.events.size()
		for x in g.hands[ME]:
			if not int(x["id"]) in before:
				c = x
		if c.is_empty():
			_refresh()
			return
	else:
		if not g.take(ME, from):
			return
		c = g.hands[ME][-1]
	Sfx.play("draw")
	_selected = -1
	_new_rank = int(c["rank"])
	_animating = true
	_sync_piles()
	_note.text = ""
	await _fly(c if from == "down" else top, PILE_RECT if from == "down" else DISCARD_RECT, _col_rect(_new_rank), from == "down", false)
	_animating = false
	_say("You took the %s%s." % [DSState.rank_name(c["rank"]), " from the discard pile" if from == "up" else " from the face-down pile"])
	_refresh()
	_flash(_new_rank)


func _confirm() -> void:
	if g.phase == "over":
		_show_results()
		return
	if not _my_turn() or _selected < 0:
		return
	var card := _card_of(ME, _selected)
	if card.is_empty():
		return
	var rank := _selected
	_selected = -1
	if g.step == "final":
		_final_pass(card)
		return
	if g.step == "pass":
		var to := g.left_of(ME)
		if _online:
			_animating = true
			var ok := await _remote({"t": "pass", "id": int(card["id"])})
			_animating = false
			_seen = g.events.size()
			if not ok:
				_refresh()
				return
		else:
			g.pass_card(ME, int(card["id"]))
		Sfx.play("card_play")
		if _new_rank == rank and _card_of(ME, rank).is_empty():
			_new_rank = -1
		_animating = true
		_refresh()
		await _fly(card, _col_rect(rank), _chip_rect(to), false, true)
		_animating = false
		_say("You passed a %s to %s." % [DSState.rank_name(rank), g.names[to]])
		_refresh()
	elif g.step == "discard":
		var round_before := g.round
		var phase_before := g.phase
		var top_before := g.top_discard()
		if _online:
			_animating = true
			var ok := await _remote({"t": "discard", "id": int(card["id"])})
			_animating = false
			_seen = g.events.size()
			if not ok:
				_refresh()
				return
		else:
			g.discard_card(ME, int(card["id"]))
		Sfx.play("card_play")
		_new_rank = -1
		_animating = true
		_refresh()
		_sync_piles(top_before)
		await _fly(card, _col_rect(rank), DISCARD_RECT, false, false)
		_animating = false
		_refresh()
		_after_turn(round_before, phase_before)


## Everyone passes one card left at once; then hands are scored.
func _final_pass(mine: Dictionary) -> void:
	if _online:
		var phase_was := g.phase
		var round_was := g.round
		var n := g.events.size()
		_animating = true
		var ok := await _remote({"t": "final", "id": int(mine["id"])})
		_animating = false
		if not ok:
			_refresh()
			return
		var fresh: Array = g.events.slice(n)
		_seen = g.events.size()
		if _final_waiting:
			_refresh()
			_say("Waiting for %s to make their final pass…" % g.names[1])
			return
		_busy = true
		await _replay(fresh)
		_busy = false
		_refresh()
		_after_online(phase_was, round_was)
		return
	var cards: Array = [mine]
	for p in range(1, g.players()):
		cards.append(_card_by_id(p, g.bot_final_choice(p, float(bots[p]["care"]))))
	var ids: Array = cards.map(func(c): return int(c["id"]))
	var phase_before := g.phase
	if not g.final_pass(ids):
		return
	Sfx.play("card_play")
	var got: Dictionary = cards[-1]      # the player on your right passes to you
	_new_rank = int(got["rank"])
	_animating = true
	_refresh()
	for p in g.players():
		var to := g.left_of(p)
		var c: Dictionary = cards[p]
		_fly(c, _spot(p, int(c["rank"])), _spot(to, int(c["rank"])), p != ME, to != ME, false)
	await _wait(0.55)
	_animating = false
	_say("Final pass: %s passed you a %s." % [g.names[g.players() - 1], DSState.rank_name(got["rank"])])
	_refresh()
	_flash(_new_rank)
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


func _card_by_id(p: int, id: int) -> Dictionary:
	for c in g.hands[p]:
		if int(c["id"]) == id:
			return c
	return {}


# ------------------------------------------------------------------ the computer's turns

func _after_turn(round_before: int, phase_before: String) -> void:
	if g.phase == "over":
		_refresh()
		_show_results()
		return
	if _online:
		_refresh()       # the other player's moves arrive by polling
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
		var care := float(bots[p]["care"])
		var chip: _Chip = _chips[p - 1]
		await _wait(0.35)
		# Step 1: take. The card slides up and off toward them.
		var from := g.bot_take_choice(p, care)
		var top := g.top_discard()
		g.take(p, from)
		chip.action = "took the %s" % DSState.rank_name(top["rank"]) if from == "up" else "took face-down"
		Sfx.play("draw")
		_refresh()
		if from == "up":
			await _fly(top, DISCARD_RECT, _off_top(p), false, false)
		else:
			await _fly({"id": -1, "rank": 2, "suit": "S"}, PILE_RECT, _off_top(p), true, true)
		await _wait(0.15)
		# Step 2: pass one to their left (to you: it lands in your row, face up).
		var to := g.left_of(p)
		var pc := _card_by_id(p, g.bot_pick(p, care))
		g.pass_card(p, int(pc["id"]))
		chip.action = "passed to %s" % ("you" if to == ME else g.names[to])
		if to == ME:
			await _fly(pc, _chip_rect(p), _col_rect(int(pc["rank"])), true, false)
			_new_rank = int(pc["rank"])
			_say("%s passed you a %s." % [g.names[p], DSState.rank_name(pc["rank"])])
			_refresh()
			_flash(_new_rank)
		else:
			_refresh()
			await _fly(pc, _chip_rect(p), _chip_rect(to), true, true)
		await _wait(0.15)
		# Step 3: discard, face up onto the discard pile.
		var dc := _card_by_id(p, g.bot_pick(p, care))
		var top_before := g.top_discard()
		g.discard_card(p, int(dc["id"]))
		chip.action = "discarded a %s" % DSState.rank_name(dc["rank"])
		Sfx.play("card_play")
		_refresh()
		_sync_piles(top_before)
		await _fly(dc, _chip_rect(p), DISCARD_RECT, true, false)
		_refresh()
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


# ------------------------------------------------------------------ settings

func _fast_pref() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(PREFS) == OK and bool(cfg.get_value("table", "fast", false))


func _show_settings() -> Control:
	var o := Control.new()
	o.name = "GameSettings"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	o.add_child(UI.panel(Vector2(40, 300), Vector2(640, 620), UI.PANEL, 24))
	var h := UI.label("Settings", Vector2(60, 330), Vector2(600, 60), 40, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	h.add_theme_font_override("font", UI.font(900))
	o.add_child(h)
	add_child(o)
	_choice(o, "Sound", ["On", "Off"], "On" if Profile.sound_on else "Off", 430, func(v):
		Profile.sound_on = v == "On"
		Sfx.enabled = Profile.sound_on
		Profile.save_profile())
	_choice(o, "Cards move", ["Normal", "Fast"], "Fast" if _fast_pref() else "Normal", 540, func(v):
		var cfg := ConfigFile.new()
		cfg.load(PREFS)
		cfg.set_value("table", "fast", v == "Fast")
		cfg.save(PREFS)
		if _speed > 0.0:
			_speed = 0.5 if v == "Fast" else 1.0)
	var leave := UI.button("Leave game", Vector2(110, 660), Vector2(500, 80), DARK, 28)
	leave.name = "Leave"
	leave.pressed.connect(_leave)
	o.add_child(leave)
	var done := UI.button("Done", Vector2(210, 780), Vector2(300, 90), UI.ACCENT, 32)
	done.name = "Done"
	done.add_theme_color_override("font_color", Color("#1b2038"))
	done.pressed.connect(o.queue_free)
	o.add_child(done)
	return o


## A row of buttons to pick one value ("Sound: On Off").
func _choice(parent: Control, label: String, options: Array, current: String, y: float, pick: Callable) -> void:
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
	var y := 372.0
	if g.sudden_rounds > 0:
		var sd := UI.label("Decided in sudden death (%d extra round%s)" % [g.sudden_rounds, "" if g.sudden_rounds == 1 else "s"], Vector2(60, 334), Vector2(600, 34), 22, DANGER, HORIZONTAL_ALIGNMENT_CENTER)
		o.add_child(sd)
	# Everyone's hand, lowest score first.
	var order: Array = range(g.players())
	order.sort_custom(func(a, b): return DSState.score(g.hands[a])["score"] < DSState.score(g.hands[b])["score"])
	for p in order:
		var sc: Dictionary = DSState.score(g.hands[p])
		var row := _Strip.new()
		row.position = Vector2(56, y)
		row.size = Vector2(608, 160)
		row.who = "You" if p == ME else g.names[p]
		row.counts = DSState.counts(g.hands[p])
		row.result = sc
		row.winner = p in g.winners
		o.add_child(row)
		y += 170
	if _online:   # your record against this person
		HeadToHead.show(o, "dire_straights", _game_id, Vector2(60, 940))
		Rematch.add_to(o, "dire_straights", _game_id, Vector2(60, 1060))
	var again := UI.button("Play again" if not _online else "Your games", Vector2(110, 1064), Vector2(500, 90), UI.ACCENT, 34)
	if _online:   # under the rematch row, beside Menu
		again.position = Vector2(60, 1170)
		again.size = Vector2(290, 70)
	again.name = "Again"
	again.add_theme_color_override("font_color", Color("#1b2038"))
	again.pressed.connect(func(): get_tree().reload_current_scene() if not _online else _leave())
	o.add_child(again)
	var menu := UI.button("Menu", Vector2(210, 1170) if not _online else Vector2(370, 1170), Vector2(300, 70) if not _online else Vector2(290, 70), DARK, 26)
	menu.pressed.connect(func():
		_online = false
		get_tree().change_scene_to_file("res://games/dire_straights/scenes/main.tscn"))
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
	var fresh := false            # just arrived: highlighted green with a NEW tag
	var is_set := false
	var pickable := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	## A phone reports each tap twice (a touch, then a mouse click made from it), which
	## picked a stack and instantly un-picked it. Take one: the click, or the touch when
	## clicks aren't made from touches.
	func _gui_input(e: InputEvent) -> void:
		var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var touch: bool = e is InputEventScreenTouch and e.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)
		if click or touch:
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
		var edge := SET_GOLD if is_set else (UI.ACCENT if selected else (GREEN if fresh else Color("#d9d2c0")))
		draw_style_box(UI.box(Color("#fbf7ee") if not low_ace else Color("#d9d3c4"), 8, edge, 4 if (selected or is_set or fresh) else 1), card)
		if fresh:
			draw_style_box(UI.box(Color(GREEN, 0.0), 10, GREEN, 3), Rect2(-3, 27, w + 6, 106))
			draw_style_box(UI.box(GREEN, 6), Rect2(2, 112, w - 4, 16))
			draw_string(f, Vector2(0, 125), "NEW", HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color.WHITE)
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
	var active := false
	var out := false
	var action := "":
		set(v):
			action = v
			queue_redraw()
	var _face: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var small := size.x < 200
		if role == "":       # an online player: their initial in a circle
			_face = _Initial.new()
			_face.size = Vector2(48, 48) if small else Vector2(70, 70)
			_face.position = Vector2(8, 8) if small else Vector2(8, 15)
			_face.set("who", title)
			add_child(_face)
			return
		var rank := 2
		for r in SSCards.CHARACTERS:
			if SSCards.CHARACTERS[r]["role"] == role:
				rank = r
		_face = DSCardView.portrait(rank, Vector2(48, 48) if small else Vector2(70, 70))
		_face.position = Vector2(8, 8) if small else Vector2(8, 15)
		add_child(_face)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UI.box(Color("#2b2546") if not active else Color("#3d3466"), 16, UI.ACCENT if active else Color(0, 0, 0, 0), 3 if active else 0), r)
		var f := UI.font(900)
		var what := "Out of the running" if out else action
		if size.x < 200:      # three opponents: name beside a small portrait, the move below
			draw_string(f, Vector2(62, 40), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 66, 19, UI.TEXT)
			draw_string(UI.font(700), Vector2(8, 84), what, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 15, DANGER if out else Color("#9fe3c6"))
		else:
			var x := 82.0
			var w := size.x - x - 8
			draw_string(f, Vector2(x, 44), title, HORIZONTAL_ALIGNMENT_LEFT, w, 26 if size.x > 300 else 21, UI.TEXT)
			draw_string(UI.font(700), Vector2(x, 76), what, HORIZONTAL_ALIGNMENT_LEFT, w, 18 if size.x > 300 else 16, DANGER if out else Color("#9fe3c6"))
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
		var clean: bool = result["runs"].is_empty()
		draw_string(f, Vector2(size.x - 220, 36), ("Clean! 0" if clean else "Score %d" % s), HORIZONTAL_ALIGNMENT_RIGHT, 200, 26, GREEN if s == 0 else UI.ACCENT)
		var set: Dictionary = result["set"]
		var set_rank := int(set["rank"]) if not set.is_empty() else -1
		var bw := (size.x - 36) / 14.0
		# Each value: a box, and how many you hold when it's more than one.
		for i in 14:
			var v := i + 1
			var real := 14 if v == 1 else v
			var n := int(counts.get(real, 0))
			var box := Rect2(18 + i * bw, 50, bw - 3, 34)
			var gold := real == set_rank and v != 1
			draw_style_box(UI.box(Color("#fbf7ee") if n > 0 else Color(1, 1, 1, 0.05), 5, SET_GOLD if gold else Color(0, 0, 0, 0), 3 if gold else 0), box)
			if n > 0:
				draw_string(f, box.position + Vector2(0, 24), DSState.rank_short(v), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 17, Color("#1e2233"))
			if n > 1 and v != 1:
				draw_string(UI.font(800), Vector2(box.position.x, 100), "×%d" % n, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 15, SET_GOLD if gold else UI.MUTED)
		# Straights: red with their points, gold "+0" when your set takes care of one.
		for r in result["runs"]:
			var x0 := 18 + (int(r["start"]) - 1) * bw
			var band := Rect2(x0, 106, int(r["len"]) * bw - 3, 20)
			draw_style_box(UI.box(SET_GOLD if r["cancelled"] else DANGER, 5), band)
			draw_string(f, band.position + Vector2(0, 16), "+0" if r["cancelled"] else "+%d" % r["points"], HORIZONTAL_ALIGNMENT_CENTER, band.size.x, 15, Color("#1b2038") if r["cancelled"] else Color.WHITE)
		# One line saying what happened.
		var line := ""
		var col := UI.MUTED
		if clean:
			line = "No straights"
			col = GREEN
		elif set.has("cancels"):
			line = "%s %ss → the %s straight scores 0" % [["", "", "", "Three", "Four"][int(set["count"])], DSState.rank_name(set_rank), _run_text(int(set["cancels"]), int(set["count"]))]
			col = SET_GOLD
		elif not set.is_empty():
			line = "%s %ss, but no %d-card straight for them to wipe out" % [["", "", "", "Three", "Four"][int(set["count"])], DSState.rank_name(set_rank), int(set["count"])]
		draw_string(UI.font(800), Vector2(18, 150), line, HORIZONTAL_ALIGNMENT_LEFT, size.x - 36, 18, col)

	func _run_text(start: int, n: int) -> String:
		var vals: Array = []
		for k in n:
			vals.append(DSState.rank_short(start + k))
		return "-".join(vals)



class _Initial extends Control:
	var who := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size / 2, size.x / 2, Color("#4c8dff"))
		draw_string(UI.font(900), Vector2(0, size.y * 0.68), who.left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(size.x * 0.5), Color.WHITE)
