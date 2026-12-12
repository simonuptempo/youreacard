extends Control
## The Yass Queen table: you (seat 0) against 1-3 computer characters.
## Your turn: draw two, give any one card to an opponent, discard down to 10.
## With 60+ points in a suit you can call a queen instead. The right queen wins.
## A queen someone keeps sits face up in front of them (yours: "Your queen", by the piles).
## Every step is guided: a blinking frame around what to tap and a prompt saying what to do.

const DARK := Color("#2f3866")
const GREEN := Color("#3fb56b")
const DANGER := Color("#e5483d")
const GOLD := Color("#ffc83d")
const PINK := Color("#ff7aa8")
const ME := 0
const DRAW_RECT := Rect2(24, 268, 132, 185)
const QUEEN_RECT := Rect2(170, 268, 132, 185)
const COURT_POS := Vector2(316, 268)
const COURT_W := 236.0
const MINE_RECT := Rect2(564, 268, 132, 185)   # your queen, face up
const METER_Y := 560.0
const COL_Y := 660.0
const COL_W := 170.0
const CARD := Vector2(156, 218)
const STACK := 46.0
const PREFS := "user://yq_preferences.cfg"

var g: YQState
var bots: Array = []          # per seat: {"role", "care"} (seat 0 = you: {})
var _layer: Control
var _cols: Control            # your cards, one column per suit
var _chips: Array = []
var _prompt: Label
var _sub: Label
var _top: Label
var _selected := -1           # the id of the card picked (to give or discard)
var _new_ids: Array = []      # cards you just drew (highlighted NEW)
var _from := {}               # id -> who gave it to you (since your last draw)
var _busy := false            # the computer is playing
var _animating := false
var _speed := 1.0
# Online (YQOnline.game_id set when opening the table)
const POLL := 2.5
var _online := false
var _game_id := ""
var _move_count := 0
var _seen := 0                # events already shown
var _polling := false
var _ready_seen: Array = []   # your suits at 60+ last time we looked (to cheer when one crosses)
var _ready_init := false
var _cheers := 0              # how many 60+ bursts have played (for tests)


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#221830")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if YQOnline.game_id != "":
		_online = true
		_game_id = YQOnline.game_id
		YQOnline.game_id = ""
		var loading := UI.label("Loading your game…", Vector2(0, 560), Vector2(720, 80), 32, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		add_child(loading)
		var r := await YQOnline.call_fn(Online, "state", {"game_id": _game_id})
		loading.queue_free()
		if not r["ok"]:
			_fatal(r["error"])
			return
		_adopt(r["data"])
		_seen = g.events.size()
		bots = [{}, {"role": "", "care": 0.0}]
	else:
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
	back.pressed.connect(_leave)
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
	if _online:
		if g.phase == "over":
			_show_results()
		_poll_loop()


func _leave() -> void:
	_online = false     # stops polling
	get_tree().change_scene_to_file("res://games/yass_queen/scenes/online.tscn" if _game_id != "" else "res://games/yass_queen/scenes/main.tscn")


func _fatal(text: String) -> void:
	add_child(UI.label(text, Vector2(40, 520), Vector2(640, 120), 28, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var b := UI.button("Back", Vector2(210, 680), Vector2(300, 80), DARK, 28)
	b.pressed.connect(_leave)
	add_child(b)


# ------------------------------------------------------------------ online

## Take the server's view of the game (you are player 0 in it).
func _adopt(data: Dictionary) -> void:
	g = YQState.from_view(data["view"])
	_move_count = int(data.get("move_count", 0))


## Send one of your moves; the server's answer becomes the table. False if refused.
func _remote(m: Dictionary) -> bool:
	_animating = true
	var r := await YQOnline.call_fn(Online, "act", {"game_id": _game_id, "move": m})
	_animating = false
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
	var r := await YQOnline.call_fn(Online, "state", {"game_id": _game_id})
	if not r["ok"] or not is_inside_tree():
		return
	if int(r["data"].get("move_count", 0)) == _move_count and not force:
		return
	var view := YQState.from_view(r["data"]["view"])
	var fresh: Array = view.events.slice(_seen)
	_busy = true
	await _replay(fresh)
	_adopt(r["data"])
	_seen = g.events.size()
	_busy = false
	_refresh()
	if g.phase == "over":
		_show_results()


## Show the other player's moves with the same animations as the computer players.
func _replay(events: Array) -> void:
	var chip: _Chip = _chips[0]
	for e in events:
		if e["p"] != 1 and e["t"] != "crowned":
			continue
		match e["t"]:
			"draw":
				chip.action = "drew two"
				Sfx.play("draw")
				_fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT, _chip_rect(1), true, true, false)
				await _fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT.grow(-6), _chip_rect(1), true, true, true, 0.5)
			"gift":
				var c: Dictionary = e["card"]
				chip.action = "gave you a card"
				Sfx.play("card_play")
				await _fly(c, _chip_rect(1), _col_rect(c["suit"]), true, false)
				_from[int(c["id"])] = g.names[1]
				_say("%s gave you the %s of %s." % [g.names[1], YQState.rank_name(c["rank"]), YQState.suit_name(c["suit"])])
			"discard":
				var d: Dictionary = e["card"]
				chip.action = "discarded"
				await _fly(d, _chip_rect(1), Rect2(DRAW_RECT.position + Vector2(30, 40), Vector2(70, 98)), false, false)
			"crowned":
				var qc: Dictionary = e["queen"]
				var by := int(e["p"])
				_say("%s reached %d in %s!" % ["You" if by == ME else g.names[by], YQState.TARGET, YQState.suit_name(qc["suit"])])
				await _reveal(qc, MINE_RECT if by == ME else _chip_rect(by), false)
			"wrong", "drawn", "summoned", "lured":
				var q: Dictionary = e["queen"]
				chip.action = "called a queen (%d+)" % YQState.TARGET
				var from := QUEEN_RECT
				if e["t"] == "summoned":
					from = Rect2(COURT_POS + Vector2(8, 28), Vector2(92, 128))
				elif e["t"] == "lured":
					from = MINE_RECT
				_say("%s calls a queen…" % g.names[1])
				await _reveal(q, from, e["t"] in ["wrong", "drawn"])
				if e["t"] == "wrong":
					chip.action = "drew a queen"
					await _seat_queen(q, 1, e.get("replaced", {}))
		await _wait(0.12)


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
		chip.title = g.names[i + 1]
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
	court.size = Vector2(COURT_W, 185)
	court.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(court)
	var slot := Panel.new()
	slot.position = MINE_RECT.position
	slot.size = MINE_RECT.size
	slot.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.04), 12, Color(GOLD, 0.35), 2))
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(slot)
	var mine := YQCardView.new()
	mine.name = "MyQueen"
	mine.position = MINE_RECT.position
	mine.size = MINE_RECT.size
	mine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(mine)
	var safe := Panel.new()
	safe.name = "QueenSafe"
	safe.position = Vector2(MINE_RECT.position.x - 16, MINE_RECT.end.y - 56)
	safe.size = Vector2(MINE_RECT.size.x + 26, 72)
	safe.add_theme_stylebox_override("panel", UI.box(Color("#2b2546", 0.94), 10, GOLD, 2))
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.visible = false
	_layer.add_child(safe)
	var safe_l := UI.label("", Vector2(4, 2), Vector2(safe.size.x - 8, 68), 14, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	safe_l.name = "Text"
	safe_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	safe_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	safe_l.add_theme_font_override("font", UI.font(800))
	safe.add_child(safe_l)
	var centers := [DRAW_RECT.get_center().x, QUEEN_RECT.get_center().x, COURT_POS.x + COURT_W / 2, MINE_RECT.get_center().x]
	for k in 4:
		var l := UI.label("", Vector2(centers[k] - 90, 458), Vector2(180, 28), 19, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = ["PileLabel", "QueenLabel", "CourtLabel", "MineLabel"][k]
		_layer.add_child(l)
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
	# A queen you can claim right now (steal, summon or crown): she blinks gold, tap her.
	var sf := _blinking_frame("SureFrame", Vector2.ZERO, Vector2(10, 10))
	sf.add_theme_stylebox_override("panel", UI.box(Color(GOLD, 0.10), 18, GOLD, 5))
	_layer.add_child(sf)
	var st := _TapArea.new()
	st.name = "SureTap"
	st.visible = false
	st.tapped.connect(_call)
	_layer.add_child(st)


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
		chip.queen = g.held[p]
		chip.pickable = _my_turn() and g.step == "give"
		chip.queue_redraw()
	(_layer.get_node("PileLabel") as Label).text = "Draw pile"
	(_layer.get_node("QueenLabel") as Label).text = "Queen pile (%d)" % g.queens.size()
	(_layer.get_node("QueenPile") as Control).visible = not g.queens.is_empty()
	(_layer.get_node("CourtLabel") as Label).text = "The Court" if not g.court.is_empty() else "The Court (empty)"
	var mq: YQCardView = _layer.get_node("MyQueen")
	mq.visible = not g.held[ME].is_empty()
	if mq.visible:
		mq.setup(g.held[ME])
	(_layer.get_node("MineLabel") as Label).text = "" if mq.visible else "Your queen (none)"
	# How safe she is: a rival needs 60+ in her suit and more than you.
	var safe: Control = _layer.get_node("QueenSafe")
	safe.visible = mq.visible
	if mq.visible:
		var qs: String = g.held[ME]["suit"]
		var mine_pts := g.points_of(ME, qs)
		(safe.get_node("Text") as Label).text = ("Safe unless someone with %d+ passes your %d in %s" % [YQState.TARGET, mine_pts, YQState.suit_name(qs)]) if mine_pts > 0 else ("Safe unless someone reaches %d in %s" % [YQState.TARGET, YQState.suit_name(qs)])
	_sync_court()
	_sync_frames()
	_sync_prompt()
	_sync_cols()
	_cheer_new_sixties()


## A suit just crossed 60: the meter bursts gold so you can't miss it.
func _cheer_new_sixties() -> void:
	var now: Array = g.ready_suits(ME) if g.phase == "play" else []
	if not _ready_init:
		_ready_init = true
		_ready_seen = now
		return
	for s2 in now:
		if s2 in _ready_seen:
			continue
		Sfx.play("set_complete")
		_cheers += 1
		var i := YQState.SUITS.find(s2)
		var burst := UI.label("%d+!" % YQState.TARGET, Vector2(24.0 + i * COL_W, METER_Y + 10), Vector2(COL_W - 8, 64), 48, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		burst.name = "Burst" + s2
		burst.add_theme_font_override("font", UI.font(900))
		burst.add_theme_color_override("font_outline_color", Color("#1b1430"))
		burst.add_theme_constant_override("outline_size", 10)
		burst.pivot_offset = burst.size / 2
		burst.scale = Vector2(0.4, 0.4)
		add_child(burst)
		var t := burst.create_tween()
		t.tween_property(burst, "scale", Vector2(1.25, 1.25), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(burst, "scale", Vector2.ONE, 0.15)
		t.tween_interval(1.4)
		t.tween_property(burst, "modulate:a", 0.0, 0.5)
		t.tween_callback(burst.queue_free)
	_ready_seen = now


func _sync_court() -> void:
	var court: Control = _layer.get_node("Court")
	for c in court.get_children():
		court.remove_child(c)
		c.queue_free()
	var n := g.court.size()
	var step := 0.0 if n <= 1 else minf(100.0, (COURT_W - 92.0) / (n - 1))
	for i in n:
		var v := YQCardView.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.size = Vector2(92, 128)
		v.position = Vector2(i * step + (COURT_W - 92 - step * (n - 1)) / 2.0, 28)
		court.add_child(v)
		v.setup(g.court[i])


func _sync_frames() -> void:
	var mine := _my_turn()
	var calling := mine and g.can_call(ME)      # any time in your turn, even mid-turn
	var sure: Array = g._sure_win(ME) if calling else []
	(_layer.get_node("DrawFrame") as Control).visible = mine and g.step == "start" and not calling
	(_layer.get_node("QueenFrame") as Control).visible = calling and sure.is_empty()
	var sf: Control = _layer.get_node("SureFrame")
	var st: Control = _layer.get_node("SureTap")
	sf.visible = not sure.is_empty()
	st.visible = sf.visible
	if sf.visible:
		var r := _sure_rect(sure)
		sf.position = r.position - Vector2(8, 8)
		sf.size = r.size + Vector2(16, 16)
		st.position = r.position
		st.size = r.size
	(_layer.get_node("ChipFrame") as Control).visible = false
	(_layer.get_node("HandFrame") as Control).visible = mine and g.step in ["give", "discard"] and sure.is_empty()
	for i in _chips.size():
		var chip: _Chip = _chips[i]
		var steal := not sure.is_empty() and str(sure[0]) == "lured" and int(sure[2]) == i + 1
		if chip.steal != steal:
			chip.steal = steal
			chip.queue_redraw()


## Where the queen you can claim sits: a rival's land, the Court, or your own spot.
func _sure_rect(sure: Array) -> Rect2:
	match str(sure[0]):
		"lured":
			var chip: _Chip = _chips[int(sure[2]) - 1]
			return Rect2(chip.position, chip.size)
		"summoned":
			return Rect2(COURT_POS, Vector2(COURT_W, 185))
	return MINE_RECT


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
			var r0: Array = g.ready_suits(ME)
			_sub.text = ("You have %d+ in %s: call a queen on your turn." % [YQState.TARGET, YQState.suit_name(r0[0])]) if not r0.is_empty() else ""
		return
	var sure: Array = g._sure_win(ME) if g.can_call(ME) else []
	if not sure.is_empty():
		var sn := YQState.suit_name(sure[1])
		_prompt.add_theme_color_override("font_color", GOLD)
		match str(sure[0]):
			"lured":
				var j := int(sure[2])
				_prompt.text = "Steal %s's Queen of %s!" % [g.names[j], sn]
				var theirs := "" if _online else " %d" % g.points_of(j, sure[1])
				_sub.text = "Your %d in %s beats %s's%s. Tap her to win!" % [g.points_of(ME, sure[1]), sn, g.names[j], theirs]
			"summoned":
				_prompt.text = "Summon the Queen of %s!" % sn
				_sub.text = "She's waiting in the Court and you have %d in %s. Tap her to win!" % [g.points_of(ME, sure[1]), sn]
			"crowned":
				_prompt.text = "Crown your Queen of %s!" % sn
				_sub.text = "You have %d in her suit. Tap her to win!" % g.points_of(ME, sure[1])
		return
	if g.can_call(ME) and g.step != "start":
		# Crossed 60 mid-turn: you can call right now, then carry on.
		var ready2: Array = g.ready_suits(ME)
		_prompt.text = "%d+ in %s! Tap the Queen pile to call a queen" % [YQState.TARGET, YQState.suit_name(ready2[0]) if not ready2.is_empty() else ""]
		_sub.text = "Or keep going: " + ("give one card to an opponent." if g.step == "give" else "discard down to 10.")
		return
	match g.step:
		"start":
			if g.can_call(ME):
				var ready: Array = g.ready_suits(ME)
				_prompt.text = "%d+ in %s! Tap the Queen pile to call a queen" % [YQState.TARGET, YQState.suit_name(ready[0])]
				_sub.text = _call_hint()
			else:
				_prompt.text = "Step 1: Draw two cards"
				_sub.text = "Get to %d points in a suit, then call her queen." % YQState.TARGET
				var spent: Array = g.ready_suits(ME).filter(func(x): return x in g.used[ME])
				var blocked := _blocked_hint()
				if blocked != "":
					_sub.text = blocked
				elif not spent.is_empty():
					_sub.text = "%s already had its draw. Reach %d in a suit you haven't drawn with yet." % [YQState.suit_name(spent[0]), YQState.TARGET]
		"give":
			_prompt.text = "Step 2: Give one card to an opponent" if g.players() > 2 else "Step 2: Give one card to %s" % g.names[1]
			_sub.text = "Any card from your hand (no returns). It goes into their hand." if not g.gifts[ME].is_empty() else "Any card from your hand. It goes into their hand."
		"discard":
			var n := g.to_discard(ME)
			_prompt.text = "Step 3: Discard %s" % ("one card" if n == 1 else "%d cards" % n)
			_sub.text = "Down to 10 cards."


## You're at 60+ in a suit whose queen a rival holds, but they have more: say what it takes.
func _blocked_hint() -> String:
	for j in range(1, g.players()):
		if g.held[j].is_empty():
			continue
		var qs: String = g.held[j]["suit"]
		var mine := g.points_of(ME, qs)
		if mine >= YQState.TARGET:
			if _online:
				return "%s has more %s than your %d, so she stays put. Keep climbing!" % [g.names[j], YQState.suit_name(qs), mine]
			return "%s has %d in %s, more than your %d. Pass them to steal her!" % [g.names[j], g.points_of(j, qs), YQState.suit_name(qs), mine]
	return ""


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
	var picking := _my_turn() and g.step in ["give", "discard"]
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
		m.used = suit in g.used[ME]
		_cols.add_child(m)
		var all: Array = g.hands[ME].filter(func(c): return c["suit"] == suit)
		all.sort_custom(func(a, b): return int(a["rank"]) > int(b["rank"]))
		var step := STACK if all.size() <= 10 else (1260.0 - COL_Y - CARD.y) / maxf(1.0, all.size() - 1)
		for k in all.size():
			var c: Dictionary = all[k]
			var id := int(c["id"])
			var v := YQCardView.new()
			v.name = "Card%d" % id
			v.position = Vector2(x + 3, COL_Y + k * step)
			v.size = CARD
			_cols.add_child(v)
			v.setup(c)
			v.selected = id == _selected and picking
			v.glow = id in _new_ids or _from.has(id)
			if id in _new_ids or _from.has(id):
				var tag := _Tag.new()
				tag.text = "NEW" if id in _new_ids else "FROM " + str(_from[id]).to_upper()
				tag.color = GREEN if id in _new_ids else PINK
				var tw := 52.0 if id in _new_ids else minf(CARD.x - 10, 40.0 + tag.text.length() * 8.0)
				tag.position = Vector2(CARD.x - tw - 6, 4)
				tag.size = Vector2(tw, 20)
				v.add_child(tag)
			v.tapped.connect(func(_v): _pick(id))
	_action_pop(picking)


## The buttons by the picked card: "Give to Mei" (one per opponent) or "Discard".
func _action_pop(picking: bool) -> void:
	if not picking or _selected < 0:
		return
	var v: Control = _cols.get_node_or_null("Card%d" % _selected)
	if v == null:
		return
	var labels: Array = []
	if g.step == "give":
		for p in range(1, g.players()):
			if g.can_give(ME, p, _selected):
				labels.append(["Give to %s" % g.names[p], p])
		if labels.is_empty():
			# No returns: the card they just gave you can't go straight back.
			var no := UI.label("No returns! %s just gave you this one." % g.names[int(g.gifts[ME].get(_selected, 1))], Vector2(clampf(v.position.x + CARD.x / 2 - 150, 10, 410), minf(v.position.y + 58, 1200)), Vector2(300, 64), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			no.name = "NoReturn"
			no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			no.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var bg := Panel.new()
			bg.add_theme_stylebox_override("panel", UI.box(Color("#5a2a3a"), 12, PINK, 2))
			bg.position = no.position - Vector2(6, 4)
			bg.size = no.size + Vector2(12, 8)
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cols.add_child(bg)
			_cols.add_child(no)
			return
	else:
		labels.append(["Discard", -1])
	var h := 60.0
	var w := 220.0
	var top := minf(v.position.y + 58, 1272 - labels.size() * (h + 8))
	for i in labels.size():
		var b := UI.button(labels[i][0], Vector2(clampf(v.position.x + CARD.x / 2 - w / 2, 10, 710 - w), top + i * (h + 8)), Vector2(w, h), UI.ACCENT, 24)
		b.name = "GivePop%d" % labels[i][1] if g.step == "give" else "DiscardPop"
		b.add_theme_font_override("font", UI.font(900))
		b.add_theme_color_override("font_color", Color("#1b2038"))
		var to: int = labels[i][1]
		if to > 0:
			b.pressed.connect(_give_to.bind(to))
		else:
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
	return Rect2(COURT_POS + Vector2(COURT_W / 2 - 46, 28), Vector2(92, 128))


# ------------------------------------------------------------------ your moves

func _draw_cards() -> void:
	if not _my_turn() or g.step != "start":
		return
	if _online:
		if not await _remote({"t": "draw"}):
			_refresh()
			return
		_seen = g.events.size()
		if g.phase == "over":
			_refresh()
			_show_results()
			return
	elif not g.draw_two(ME):
		_refresh()
		if g.phase == "over":
			_show_results()
		return
	Sfx.play("draw")
	_from = {}
	_new_ids = g.drawn.map(func(c): return int(c["id"]))
	var cards: Array = g.drawn.duplicate()
	_animating = true
	_sync_frames()
	for k in 2:
		_fly(cards[k], DRAW_RECT, _col_rect(cards[k]["suit"]), true, false, false, 0.5 + k * 0.12)
	if _speed > 0.0:
		await get_tree().create_timer(0.62 * _speed).timeout
	_animating = false
	_refresh()
	if g.phase == "over":
		await _crowned_finish()


func _pick(id: int) -> void:
	if not _my_turn() or not g.step in ["give", "discard"]:
		return
	_selected = -1 if _selected == id else id
	Sfx.play("tap")
	_sync_cols()


func _give_to(p: int) -> void:
	if not _my_turn() or g.step != "give" or _selected < 0 or not g.can_give(ME, p, _selected):
		return
	var v: Control = _cols.get_node_or_null("Card%d" % _selected)
	var from := Rect2(v.position, v.size) if v else DRAW_RECT
	var c := g._card(ME, _selected)
	if _online:
		if not await _remote({"t": "give", "id": _selected}):
			_refresh()
			return
		_seen = g.events.size()
	else:
		g.give(ME, p, _selected)
	_selected = -1
	Sfx.play("card_play")
	_animating = true
	_refresh()
	await _fly(c, from, _chip_rect(p), false, true)
	_animating = false
	_say("You gave %s the %s of %s." % [g.names[p], YQState.rank_name(c["rank"]), YQState.suit_name(c["suit"])])
	_refresh()
	if g.phase == "over":
		await _crowned_finish()
		return
	if g.turn != ME:
		_end_my_turn()


func _discard() -> void:
	if not _my_turn() or g.step != "discard" or _selected < 0:
		return
	var v: Control = _cols.get_node_or_null("Card%d" % _selected)
	var from := Rect2(v.position, v.size) if v else DRAW_RECT
	var card := g._card(ME, _selected)
	if _online:
		if not await _remote({"t": "discard", "id": _selected}):
			_refresh()
			return
		_seen = g.events.size()
	else:
		g.discard_card(ME, _selected)
	_selected = -1
	Sfx.play("card_play")
	_animating = true
	_refresh()
	await _fly(card, from, Rect2(DRAW_RECT.position + Vector2(30, 40), Vector2(70, 98)), false, false)
	_animating = false
	_refresh()
	if g.phase == "over":
		await _crowned_finish()
		return
	if g.turn != ME:
		_end_my_turn()


func _end_my_turn() -> void:
	_new_ids = []
	_refresh()
	if not _online:      # online, the other player's moves arrive by polling
		_run_bots()


func _call() -> void:
	if not _my_turn() or not g.can_call(ME):
		return
	_selected = -1
	_new_ids = []
	_from = {}
	var r: Dictionary
	if _online:
		if not await _remote({"t": "call"}):
			_refresh()
			return
		_seen = g.events.size()
		var e: Dictionary = g.events[-1]
		r = {"result": "wrong" if e["t"] == "wrong" else "win", "queen": e["queen"], "how": "" if e["t"] == "wrong" else e["t"], "from": int(e.get("from", -1)), "replaced": e.get("replaced", {})}
	else:
		r = g.call_queen(ME)
	Sfx.play("draw")
	_animating = true
	_refresh()
	var how: String = r["how"]
	var from := QUEEN_RECT
	if how == "summoned":
		from = Rect2(COURT_POS + Vector2(8, 28), Vector2(92, 128))
	elif how == "lured":
		from = _chip_rect(int(r["from"]))
	elif how == "crowned":
		from = MINE_RECT
	await _reveal(r["queen"], from, how == "" or how == "drawn")
	if r["result"] == "win":
		_animating = false
		_refresh()
		_show_results()
		return
	var q: Dictionary = r["queen"]
	_say("Not a match, but the Queen of %s is yours now. Reach %d in %s and she rules!" % [YQState.suit_name(q["suit"]), YQState.TARGET, YQState.suit_name(q["suit"])])
	await _seat_queen(q, ME, r.get("replaced", {}))
	_animating = false
	_refresh()       # calling doesn't end your turn: carry on


## The queen grows into the middle of the table (flipping if she was face down).
func _reveal(q: Dictionary, from: Rect2, face_down: bool) -> void:
	var to := Rect2(255, 250, 210, 294)
	await _fly(q, from, to, face_down, false, true, 0.7, 0.9)


## A queen who didn't match moves in with whoever drew her; the one she replaces goes to the Court.
func _seat_queen(q: Dictionary, p: int, replaced) -> void:
	var mid := Rect2(255, 250, 210, 294)
	var home := MINE_RECT if p == ME else _chip_rect(p)
	Sfx.play("card_play")
	if replaced is Dictionary and not replaced.is_empty():
		_fly(replaced, home, _court_rect(), false, false, false)
	await _fly(q, mid, home, false, false)


## Someone's own queen's suit reached 60: she rules, game over.
func _crowned_finish() -> void:
	var w := g.winner
	if g.how == "crowned" and w >= 0:
		_animating = true
		var q: Dictionary = g.held[w]
		_say("%s reached %d in %s!" % ["You" if w == ME else g.names[w], YQState.TARGET, YQState.suit_name(q["suit"])])
		Sfx.play("grand")
		await _reveal(q, MINE_RECT if w == ME else _chip_rect(w), false)
		_animating = false
	_refresh()
	_show_results()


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
			chip.action = "called a queen (%d+)" % YQState.TARGET
			_refresh()
			var how: String = r["how"]
			var from := QUEEN_RECT
			if how == "summoned":
				from = Rect2(COURT_POS + Vector2(8, 28), Vector2(92, 128))
			elif how == "lured":
				from = MINE_RECT if int(r["from"]) == ME else _chip_rect(int(r["from"]))
			var why: Array = g.ready_suits(p)
			_say("%s has %d+ in %s and calls a queen…" % [g.names[p], YQState.TARGET, YQState.suit_name(why[0])] if not why.is_empty() else "%s calls a queen…" % g.names[p])
			await _reveal(r["queen"], from, how == "" or how == "drawn")
			if r["result"] == "win":
				_busy = false
				_refresh()
				_show_results()
				return
			var q: Dictionary = r["queen"]
			chip.action = "drew a queen"
			_say("The Queen of %s wasn't the one, but she's %s's queen now." % [YQState.suit_name(q["suit"]), g.names[p]])
			await _seat_queen(q, p, r.get("replaced", {}))
			_refresh()
			continue
		if g.step == "start":
			if not g.draw_two(p):
				break
			Sfx.play("draw")
			chip.action = "drew two"
			_refresh()
			_fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT, _chip_rect(p), true, true, false)
			await _fly({"id": -1, "rank": 2, "suit": "S"}, DRAW_RECT.grow(-6), _chip_rect(p), true, true, true, 0.5)
			if g.phase == "over":
				break
			if g.can_call(p):
				continue      # crossed 60 with the draw: call right away
		if g.step != "give":
			continue
		var gv: Array = g.bot_give(p, care)
		var to: int = gv[0]
		var c := g._card(p, gv[1])
		g.give(p, to, gv[1])
		chip.action = "gave %s a card" % ("you" if to == ME else g.names[to])
		Sfx.play("card_play")
		if to == ME:
			await _fly(c, _chip_rect(p), _col_rect(c["suit"]), true, false)
			_from[int(c["id"])] = g.names[p]
			_say("%s gave you the %s of %s." % [g.names[p], YQState.rank_name(c["rank"]), YQState.suit_name(c["suit"])])
		else:
			await _fly(c, _chip_rect(p), _chip_rect(to), true, true)
			_say("%s gave %s a card." % [g.names[p], g.names[to]])
		if g.phase == "over":
			break
		var n := 0
		while g.phase == "play" and g.step == "discard" and g.turn == p:
			g.discard_card(p, g.bot_discard(p, care))
			n += 1
		if n > 0:
			chip.action += ", discarded %d" % n
		_refresh()
	_busy = false
	_refresh()
	if g.phase == "over":
		await _crowned_finish()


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
			line = "%s reached %d in %s, and the Queen of %s rules!" % [who, YQState.TARGET, suit, suit]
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
	if _online:   # your record against this person
		HeadToHead.show(o, "yass_queen", _game_id, Vector2(60, 940))
		Rematch.add_to(o, "yass_queen", _game_id, Vector2(60, 1060))
	var again := UI.button("Play again" if not _online else "Your games", Vector2(110, 1064), Vector2(500, 90), UI.ACCENT, 34)
	if _online:   # under the rematch row, beside Menu
		again.position = Vector2(60, 1170)
		again.size = Vector2(290, 70)
	again.name = "Again"
	again.add_theme_color_override("font_color", Color("#1b2038"))
	again.pressed.connect(func(): get_tree().reload_current_scene() if not _online else _leave())
	o.add_child(again)
	var menu := UI.button("Menu", Vector2(210, 1170) if not _online else Vector2(370, 1170), Vector2(300, 70) if not _online else Vector2(290, 70), DARK, 26)
	menu.name = "Menu"
	menu.pressed.connect(func():
		_online = false
		get_tree().change_scene_to_file("res://games/yass_queen/scenes/main.tscn"))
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
	leave.pressed.connect(_leave)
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

## An opponent: portrait, name, their moves (newest at the bottom; drag to scroll back), and their
## land (queen face up for all to see).
class _Chip extends Control:
	signal tapped
	const MAX_MOVES := 40
	var role := ""
	var title := ""
	var action := "":
		set(v):
			if v == "":
				return
			# "drew two" then "drew two, discarded 1": the same move, finished
			if not moves.is_empty() and action != "" and v.begins_with(action):
				moves[-1] = v
			else:
				moves.append(v)
				if moves.size() > MAX_MOVES:
					moves.pop_front()
			action = v
			_show_moves(true)
	var moves: Array[String] = []
	var active := false
	var pickable := false
	var steal := false       # you can steal their queen right now
	var queen := {}
	var _face: Control
	var _clip: Control       # the moves, clipped to the card
	var _log: Label
	var _press := Vector2.INF
	var _dragged := false

	func _big() -> bool:
		return size.x > 400

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_clip = Control.new()
		_clip.name = "Moves"
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_clip)
		_log = Label.new()
		_log.name = "MovesText"
		_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_log.add_theme_font_override("font", UI.font(700))
		_log.add_theme_font_size_override("font_size", 24 if _big() else (21 if size.x > 300 else 17))
		_log.add_theme_color_override("font_color", Color("#9fe3c6"))
		_log.add_theme_constant_override("line_spacing", -2)
		_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.add_child(_log)
		_layout()
		resized.connect(_layout)
		if role == "":       # an online player: their initial in a circle
			_face = _Initial.new()
			_face.size = Vector2(52, 52)
			_face.position = Vector2(8, 8)
			_face.set("who", title)
			add_child(_face)
			return
		var rank := 2
		for r in SSCards.CHARACTERS:
			if SSCards.CHARACTERS[r]["role"] == role:
				rank = r
		_face = DSCardView.portrait(rank, Vector2(52, 52))
		_face.position = Vector2(8, 8)
		add_child(_face)

	func _layout() -> void:
		if _clip == null:
			return
		var top := 54.0 if _big() else 42.0
		_clip.position = Vector2(68, top)
		_clip.size = Vector2(maxf(size.x - 76, 20), maxf(size.y - top - 6, 20))
		_log.size = Vector2(_clip.size.x, 0)
		_show_moves(true)

	## Newest move at the bottom; `to_end` jumps there (a new move), otherwise keep the scroll.
	func _show_moves(to_end := false) -> void:
		if _log == null:
			return
		_log.text = "\n".join(moves.map(func(m): return "• " + m))
		_log.reset_size()
		_log.size.x = _clip.size.x
		var h := _log.get_minimum_size().y
		var lo := minf(0.0, _clip.size.y - h)
		_log.position.y = lo if to_end else clampf(_log.position.y, lo, 0.0)
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		# Tap gives them a card; drag up/down scrolls back through their moves.
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press = e.position
				_dragged = false
			elif _press != Vector2.INF:
				if not _dragged:
					tapped.emit()
				_press = Vector2.INF
			accept_event()
		elif e is InputEventMouseMotion and _press != Vector2.INF:
			if not _dragged and e.position.distance_to(_press) > 12:
				_dragged = true
			if _dragged:
				_log.position.y += e.relative.y
				_show_moves()
			accept_event()

	func _process(_d: float) -> void:
		if _clip:
			_clip.visible = not steal

	func _draw() -> void:
		var edge := UI.ACCENT if (active or pickable) else Color(0, 0, 0, 0)
		draw_style_box(UI.box(Color("#3a2c4f") if pickable else Color("#2b2546"), 16, edge, 3 if (active or pickable) else 0), Rect2(Vector2.ZERO, size))
		var f := UI.font(900)
		var big := _big()
		var caption := ("Queen of " + YQState.suit_name(queen["suit"])) if not queen.is_empty() else ""
		var cap_w := 0.0
		if big and caption != "":
			cap_w = UI.font(800).get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_string(UI.font(800), Vector2(size.x - 12 - cap_w, 38), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
		draw_string(f, Vector2(68, 40 if big else 32), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 80 - cap_w, 33 if big else (26 if size.x > 300 else 22), UI.TEXT)
		# Their queen, face up for all to see.
		if not queen.is_empty():
			var r := Rect2(8, 70, 40, 58)
			draw_style_box(UI.box(Color("#fbf7ee"), 6, GOLD, 3), r)
			var col := Color("#c8343e") if YQState.color(queen["suit"]) == "R" else Color("#1e2233")
			draw_string(f, Vector2(r.position.x, r.position.y + 25), "Q", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 19, col)
			SSCardView.suit_on(self, queen["suit"], Vector2(r.position.x + 20, r.position.y + 42), 8, col)
			if steal:
				var big_t := 30 if big else 20
				draw_string(f, Vector2(size.x * 0.42, 88), "TAP TO STEAL HER!", HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.56, big_t, GOLD)


## One suit: its symbol, your points, and a bar toward 60.
class _Meter extends Control:
	var suit := "S"
	var points := 0
	var building := false
	var queen := false
	var used := false         # this suit already had its draw from the Queen pile

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var done := points >= YQState.TARGET
		var edge := GOLD if (building or done) else Color(0, 0, 0, 0)
		draw_style_box(UI.box(Color("#3d3157") if done else Color("#2b2546"), 14, edge, 4 if done else (3 if building else 0)), Rect2(Vector2.ZERO, size))
		var col := Color("#e5483d") if YQState.color(suit) == "R" else Color("#eae6f2")
		SSCardView.suit_on(self, suit, Vector2(24, 30), 13, col)
		draw_string(UI.font(900), Vector2(44, 44), str(points), HORIZONTAL_ALIGNMENT_LEFT, 80, 32, GOLD if done else UI.TEXT)
		draw_string(UI.font(700), Vector2(size.x - 52, 42), "/%d" % YQState.TARGET, HORIZONTAL_ALIGNMENT_RIGHT, 44, 16, UI.MUTED)
		var bar := Rect2(10, 58, size.x - 20, 16)
		draw_style_box(UI.box(Color(1, 1, 1, 0.08), 8), bar)
		var fill := clampf(float(points) / YQState.TARGET, 0.0, 1.0)
		if fill > 0:
			draw_style_box(UI.box(GOLD if done else Color("#9b7fd6"), 8), Rect2(bar.position, Vector2(maxf(16, bar.size.x * fill), bar.size.y)))
		if queen:
			draw_string(UI.font(900), Vector2(0, 86), "YOUR QUEEN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, GOLD)
		elif used:
			draw_string(UI.font(900), Vector2(0, 86), "DRAW USED", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, UI.MUTED)


## An invisible tap target laid over a queen you can claim.
class _TapArea extends Control:
	signal tapped

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			tapped.emit()
			accept_event()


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



class _Initial extends Control:
	var who := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size / 2, size.x / 2, Color("#4c8dff"))
		draw_string(UI.font(900), Vector2(0, size.y * 0.68), who.left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(size.x * 0.5), Color.WHITE)
