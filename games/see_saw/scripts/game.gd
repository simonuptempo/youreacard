extends Control
## The See Saw table: get ready -> look at the cards -> answer questions -> next level.

const GREEN := Color("#3fb56b")
const WRONG := Color("#e0525d")
const BONUS := Color("#b58cff")                # memory bonus: its own color, never Level gold
const DARK := Color("#2f3866")
const SHOW_RECT := Rect2(24, 196, 672, 880)    # cards while you look at them
const ASK_RECT := Rect2(24, 196, 672, 300)     # the same cards, face down, while you answer
const TAG_H := 30.0                            # space for the 1st/2nd/3rd tag under each card

var g: SeeSaw
var _layer: Control        # everything that changes between steps
var _level_lbl: Label
var _hearts: BalanceMeter
var _score_lbl: Label
var _answer_locked := false
var _bar_bg: Panel
var _bar: Panel
var _secs: Label
var _views: Array = []     # SSCardView for the round's cards
var _opts: Array = []      # option controls for the current question
var _left := 0.0           # seconds left to look
var _token := 0            # bumps whenever a step is taken, cancelling stale timers
var _over: Control
var new_best := false
# Pass-and-play: both players' games (same seed), whose turn it is, turns each has had.
var players: Array = []
var _turn := 0
var _turns := [0, 0]


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	g = SeeSaw.new()
	var s := OS.get_environment("SEESAW_SEED")
	var lv := OS.get_environment("SEESAW_LEVEL")
	var seed_value := int(s) if s != "" else randi()
	match SSPlay.mode:
		"pass":
			players = [SeeSaw.new().setup(seed_value), SeeSaw.new().setup(seed_value)]
			g = players[0]
		"online":
			# Pick up an unfinished run where it left off (the same cards are never dealt twice).
			var resumed := SeeSaw.replay(SSPlay.online_seed, SSPlay.saved_moves(SSPlay.online_code))
			g = resumed if resumed != null else SeeSaw.new().setup(SSPlay.online_seed)
		_:
			g.setup(seed_value, int(lv) if lv != "" else 1)
	var back := UI.button("‹", Vector2(16, 36), Vector2(64, 64), DARK, 40)
	back.name = "Back"
	back.pressed.connect(_leave)
	add_child(back)
	_level_lbl = UI.label("", Vector2(100, 36), Vector2(360, 64), 38, UI.ACCENT)
	_level_lbl.add_theme_font_override("font", UI.font(900))
	add_child(_level_lbl)
	_hearts = BalanceMeter.new()
	_hearts.position = Vector2(490, 12)
	_hearts.size = Vector2(214, 104)
	add_child(_hearts)
	_score_lbl = UI.label("", Vector2(100, 95), Vector2(390, 40), 23, UI.TEXT)
	add_child(_score_lbl)
	_bar_bg = UI.panel(Vector2(24, 156), Vector2(600, 18), Color(0, 0, 0, 0.3), 9)
	add_child(_bar_bg)
	_bar = UI.panel(Vector2(24, 156), Vector2(600, 18), UI.ACCENT, 9)
	add_child(_bar)
	_secs = UI.label("", Vector2(632, 140), Vector2(72, 50), 30, UI.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	_secs.add_theme_font_override("font", UI.font(900))
	add_child(_secs)
	match SSPlay.mode:
		"pass":
			_hearts.avatar.visible = false   # two players share this phone: no single face
			_handoff(0)
		"online":
			_resume()
		_:
			_build_ready()


func _leave() -> void:
	match SSPlay.mode:
		"pass":
			get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn")
		"online":
			if g.moves.is_empty():
				get_tree().change_scene_to_file("res://games/see_saw/scenes/online.tscn")
			else:
				_confirm_end_run()
		_:
			SSBest.submit(g.score())
			get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn")


## Online: every move is saved on this phone as it happens.
func _saved() -> void:
	if SSPlay.mode == "online":
		SSPlay.save_moves(SSPlay.online_code, g.moves)


## Online: open the run wherever its saved moves left it.
func _resume() -> void:
	match g.phase:
		"ask":
			if g.bonus_active: _bonus_intro()
			else: _build_question()
		"between": _advance()
		"over": _game_over()
		_: _build_ready()


func _process(delta: float) -> void:
	if g.phase != "show":
		return
	_left -= delta
	var total := g.show_seconds()
	_bar.size.x = 600.0 * clampf(_left / total, 0.0, 1.0)
	_secs.text = str(ceili(maxf(_left, 0.0)))
	if _left <= 0.0:
		_time_up()


func _sync_top() -> void:
	# Still the bonus while its answer is on screen.
	var bonus: bool = g.bonus_active or (g.phase == "between" and g.last_result.get("bonus", false))
	_level_lbl.text = "Memory bonus" if bonus else "Level %d" % g.level
	_level_lbl.add_theme_font_size_override("font_size", 32)
	_level_lbl.add_theme_color_override("font_color", BONUS if bonus else UI.ACCENT)
	_score_lbl.text = "%d points · Streak %d" % [g.points, g.streak]
	if SSPlay.mode == "pass":
		_score_lbl.text = "%s · %d points" % [SSPlay.names[_turn], g.points]
	_hearts.lives = g.lives
	var showing := g.phase == "show"
	_bar_bg.visible = showing
	_bar.visible = showing
	_secs.visible = showing


func _new_layer() -> Control:
	if _layer:
		_layer.queue_free()
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_views.clear()
	_opts.clear()
	_token += 1
	return _layer


func _later(sec: float, f: Callable) -> void:
	var t := _token
	get_tree().create_timer(sec).timeout.connect(func():
		if t == _token and is_instance_valid(self):
			f.call())


func _txt(text: String, pos: Vector2, sz: Vector2, fs: int, col := UI.TEXT, weight := 800, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UI.label(text, pos, sz, fs, col, align)
	l.add_theme_font_override("font", UI.font(weight))
	_layer.add_child(l)
	return l


func _btn(text: String, pos: Vector2, sz: Vector2, col := UI.ACCENT, fs := 34) -> Button:
	var b := UI.button(text, pos, sz, col, fs)
	b.add_theme_font_override("font", UI.font(800))
	_layer.add_child(b)
	return b


# ------------------------------------------------------------------ steps

## Get ready: the level's cards wait face down until you tap Go.
func _build_ready() -> void:
	_new_layer()
	_sync_top()
	var n := g.cards_for_level(g.level)
	var backs: Array = []
	for i in n:
		backs.append({"id": i, "rank": 2, "suit": "S"})
	_lay_out(backs, SHOW_RECT.grow_individual(0, -120, 0, -160), true, false)
	_txt("Level %d" % g.level, Vector2(20, 150), Vector2(680, 70), 52, UI.ACCENT, 900)
	var what := "%d card%s · %d second%s" % [n, "" if n == 1 else "s", int(g.show_seconds()), "" if g.show_seconds() == 1.0 else "s"]
	_txt(what, Vector2(20, 220), Vector2(680, 50), 30, UI.MUTED, 700)
	var tip := "Remember the card!" if n == 1 else "Remember every card, and where it was."
	if g.rounds_played > 0 and not g.last_result.get("cleared", true):
		tip = "New cards. You've got this."
	_txt(tip, Vector2(40, 930), Vector2(640, 50), 28, UI.TEXT, 700)
	var go := _btn("Go!", Vector2(160, 1020), Vector2(400, 110), UI.ACCENT, 44)
	go.pressed.connect(_go)
	if g.lives < SeeSaw.START_LIVES:
		var restore := _btn("Restore a weight · 250 points", Vector2(100, 1150), Vector2(520, 72), DARK, 25)
		restore.add_theme_color_override("font_color", UI.TEXT)
		restore.disabled = not g.can_restore()
		restore.pressed.connect(func():
			if g.restore_counterweight():
				_saved()
				_build_ready())


## Flip the cards face up and start the clock.
func _go() -> void:
	if g.phase != "ready":
		return
	g.start_round()
	_saved()
	Sfx.play("draw")
	_new_layer()
	_left = g.show_seconds()
	_sync_top()
	_lay_out(g.cards, SHOW_RECT, false, true)
	for v in _views:
		_flip_in(v)


func _time_up() -> void:
	if g.phase != "show":
		return
	g.hide_cards()
	Sfx.play("card_play")
	_build_question()


func _build_question() -> void:
	_answer_locked = false
	_new_layer()
	_sync_top()
	if g.bonus_active:
		# A purple frame: these are an earlier level's cards, not this level's.
		var frame := UI.panel(Vector2(14, 188), Vector2(692, 316), Color(BONUS, 0.16), 18)
		frame.add_theme_stylebox_override("panel", UI.box(Color(BONUS, 0.16), 18, BONUS, 3))
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(frame)
	_lay_out(g.cards, ASK_RECT, true, true)
	var q := g.question()
	if q["style"] == "character":
		q["labels"] = q["options"].map(func(rank): return Profile.face_name(SSCards.CHARACTERS[rank]["role"]))
	var text: String = q["text"]
	if g.bonus_active:
		_txt("MEMORY BONUS · LEVEL %d'S CARDS" % g.bonus_level, Vector2(20, 506), Vector2(680, 38), 26, BONUS, 900)
		text = "On Level %d, %s" % [g.bonus_level, text.left(1).to_lower() + text.substr(1)]
	else:
		var count := "Question %d of %d" % [g.q_index + 1, g.questions.size()]
		if q.has("high"):
			count += " · Ace is highest"
		_txt(count, Vector2(20, 504), Vector2(680, 38), 24, UI.MUTED, 700)
	var fit := _fit_question(text)
	_txt(fit[0], Vector2(20, 536), Vector2(680, 136), fit[1], UI.TEXT, 900)
	_build_options(q)


## The question as big as it can be (easy to read on a small phone): one line at 42 or
## more if it fits, otherwise two even lines ("How many Diamonds / were there?").
## Returns [text to show, font size].
func _fit_question(text: String) -> Array:
	var probe := Label.new()
	probe.visible = false
	probe.add_theme_font_override("font", UI.font(900))
	add_child(probe)
	var fits := func(t: String, fs: int) -> bool:
		probe.add_theme_font_size_override("font_size", fs)
		for line in t.split("\n"):
			probe.text = line
			if probe.get_minimum_size().x > 660:
				return false
		return true
	var out := [text, 34]
	var done := false
	for fs in [56, 52, 48, 44, 42]:
		if fits.call(text, fs):
			out = [text, fs]
			done = true
			break
	if not done:
		# Break at the space nearest the middle, so both lines are about the same length.
		var words := text.split(" ")
		var best := text
		var best_gap := 1 << 30
		for i in range(1, words.size()):
			var a := " ".join(words.slice(0, i))
			var b := " ".join(words.slice(i))
			var gap := absi(a.length() - b.length())
			if gap < best_gap:
				best_gap = gap
				best = a + "\n" + b
		out = [best, 34]
		for fs in [44, 42, 40, 38, 36]:
			if fits.call(best, fs):
				out = [best, fs]
				break
	probe.queue_free()
	return out


func _question_size(text: String) -> int:
	return int(_fit_question(text)[1])


func _build_options(q: Dictionary) -> void:
	var opts: Array = q["options"]
	var n := opts.size()
	var top := 690.0
	match q["style"]:
		"card":
			var w := 150.0
			var gap := 20.0
			var x0 := 360.0 - (n * w + (n - 1) * gap) / 2.0
			for i in n:
				var v := SSCardView.new()
				v.position = Vector2(x0 + i * (w + gap), top + 20)
				v.size = Vector2(w, w * 1.4)
				v.setup(opts[i])
				v.tapped.connect(func(_v): _pick(i))
				_layer.add_child(v)
				_opts.append(v)
		_:
			var rects := _option_rects(n, q["style"], top)
			for i in n:
				var b := _btn("", rects[i].position, rects[i].size, DARK, 40)
				b.add_theme_color_override("font_color", Color.WHITE)
				b.pressed.connect(func(): _pick(i))
				_dress_option(b, q, i)
				_opts.append(b)


func _option_rects(n: int, style: String, top: float) -> Array:
	var out: Array = []
	if n <= 2:
		for i in n:
			out.append(Rect2(40 + i * 330, top + 40, 310, 200))
		return out
	var h := 220.0 if style in ["suit", "character"] else 170.0
	for i in n:
		out.append(Rect2(40 + (i % 2) * 330, top + (i / 2) * (h + 20), 310, h))
	return out


## What goes on an option button: a suit shape, a character portrait, or text.
func _dress_option(b: Button, q: Dictionary, i: int) -> void:
	var lab: String = q["labels"][i]
	var val = q["options"][i]
	var sz := b.size
	match q["style"]:
		"suit":
			var icon := SuitIcon.new()
			icon.suit = val
			icon.position = Vector2(sz.x / 2 - 50, 26)
			icon.size = Vector2(100, 100)
			b.add_child(icon)
			_on_button(b, lab, Vector2(0, sz.y - 70), Vector2(sz.x, 56), 30)
		"character":
			var role: String = SSCards.CHARACTERS[val]["role"]
			var face: Dictionary = Profile.slot_face(role)
			var portrait: Control
			if face.is_empty():
				var tr := TextureRect.new()
				tr.texture = SSCardView.ss_art(role)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				portrait = tr
			else:
				var avatar := AvatarView.new()
				avatar.role = role
				avatar.data = face
				portrait = avatar
			portrait.position = Vector2(sz.x / 2 - 70, 12)
			portrait.size = Vector2(140, 140)
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(portrait)
			_on_button(b, Profile.face_name(role), Vector2(0, sz.y - 62), Vector2(sz.x, 52), 28)

		"color":
			var icon := SuitIcon.new()
			icon.pair = ["H", "D"] if val == "red" else ["S", "C"]
			icon.position = Vector2(sz.x / 2 - 60, 30)
			icon.size = Vector2(120, 80)
			b.add_child(icon)
			_on_button(b, lab, Vector2(0, sz.y - 74), Vector2(sz.x, 56), 36)
		_:
			b.text = lab


func _on_button(b: Button, text: String, pos: Vector2, sz: Vector2, fs: int) -> void:
	var l := UI.label(text, pos, sz, fs, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", UI.font(800))
	b.add_child(l)


func _pick(i: int) -> void:
	if g.phase != "ask" or _answer_locked:
		return
	_answer_locked = true
	var q := g.question()
	var res := g.answer(i)
	_saved()
	_token += 1
	_mark(i, int(res["answer"]))
	_sync_top()
	Sfx.play("set_complete" if res["cleared"] else ("tap" if res["correct"] else "lose"))
	if res.get("bonus", false):
		for v in _views:
			v.face_down = false
			v.queue_redraw()
		_txt(("Bonus! +%d points" % res["points"]) if res["correct"] else "No points this time. Your weights are safe!", Vector2(20, 1132), Vector2(680, 50), 27, GREEN if res["correct"] else UI.TEXT)
		var next := _btn(_next_label("On to Level %d" % g.level), Vector2(160, 1186), Vector2(400, 80), UI.ACCENT, 30)
		next.pressed.connect(_advance)
	elif res["correct"] and not res["round_over"]:
		_txt("+%d points%s" % [res["points"], " · Streak bonus!" if res["streak_bonus"] else ""], Vector2(20, 1170), Vector2(680, 60), 40, GREEN, 900)
		_later(0.7, _build_question)
	elif res["cleared"] and res.get("counterweight", false):
		_show_counterweight(res["points"])
	elif res["cleared"]:
		_txt("Level cleared! +%d points" % res["points"], Vector2(20, 1170), Vector2(680, 60), 40, GREEN, 900)
		_later(1.1, _advance)
	else:
		# Wrong: show the cards again so you can see what you missed.
		for v in _views:
			v.face_down = false
			v.queue_redraw()
		if q["kind"] in ["nth_card", "nth_suit", "nth_rank", "nth_color", "character"]:
			_views[q["pos"]].glow = true
		elif q["kind"] == "where":
			for v in _views:
				if SSCards.same(v.card, q["card"]):
					v.glow = true
		_txt("Not quite. " + SSQuestions.reveal(q), Vector2(20, 1132), Vector2(680, 50), 28, WRONG, 800)
		var label := "You landed · Continue" if res["game_over"] else _next_label("Try Level %d again" % g.level)
		var b := _btn(label, Vector2(160, 1186), Vector2(400, 80), UI.ACCENT, 30)
		b.pressed.connect(_advance)


## Before a memory bonus: get your head back to the earlier level, so the question isn't
## answered on reflex about the cards you just saw.
func _bonus_intro() -> void:
	_new_layer()
	_sync_top()
	var bg := ColorRect.new()
	bg.color = Color("#241c3d")
	bg.position = Vector2(0, 140)
	bg.size = Vector2(720, 1140)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(bg)
	_txt("Memory bonus!", Vector2(20, 170), Vector2(680, 70), 54, BONUS, 900)
	_txt("Think back to", Vector2(20, 250), Vector2(680, 50), 32, UI.TEXT, 700)
	_txt("Level %d" % g.bonus_level, Vector2(20, 300), Vector2(680, 100), 84, BONUS, 900)
	var n: int = g.cards.size()
	_txt("Not the cards you just saw: the %d card%s from Level %d." % [n, "" if n == 1 else "s", g.bonus_level], Vector2(60, 410), Vector2(600, 80), 26, UI.TEXT, 700)
	var frame := UI.panel(Vector2(60, 510), Vector2(600, 330), Color(BONUS, 0.16), 18)
	frame.add_theme_stylebox_override("panel", UI.box(Color(BONUS, 0.16), 18, BONUS, 3))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(frame)
	_lay_out(g.cards, Rect2(76, 526, 568, 298), true, true)
	_txt("One question · +50 if you're right · no weight at risk", Vector2(40, 870), Vector2(640, 44), 24, UI.MUTED, 700)
	var go := _btn("I remember, ask me!", Vector2(110, 960), Vector2(500, 110), BONUS, 34)
	go.name = "BonusGo"
	go.add_theme_color_override("font_color", Color("#1b2038"))
	go.pressed.connect(_build_question)


## Clearing Level 5, 8, or 10 and beyond: Lou's counterweight lands on your side of the seesaw.
func _show_counterweight(earned: int) -> void:
	var o := Control.new()
	o.name = "Counterweight"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	_layer.add_child(o)
	var title := UI.label("Level cleared! +%d points" % earned, Vector2(20, 200), Vector2(680, 60), 40, GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_font_override("font", UI.font(900))
	o.add_child(title)
	var v := SSCardView.new()
	v.size = Vector2(260, 364)
	v.position = Vector2(230, 290)
	v.pivot_offset = v.size / 2
	v.setup(SSCards.COUNTERWEIGHT.duplicate())
	v.glow = true
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(v)
	v.scale = Vector2(0.4, 0.4)
	var pop := v.create_tween()
	pop.tween_property(v, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var who := Profile.face_name(str(SSCards.COUNTERWEIGHT["role"]))
	var line := UI.label("You earned %s's counterweight!\nIt goes on your seesaw: one extra life." % who, Vector2(40, 690), Vector2(640, 100), 30, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	line.add_theme_font_override("font", UI.font(800))
	o.add_child(line)
	Sfx.play("grand")
	var next := UI.button(_next_label("On to Level %d" % g.level), Vector2(160, 830), Vector2(400, 100), UI.ACCENT, 34)
	next.name = "Next"
	next.add_theme_font_override("font", UI.font(800))
	next.pressed.connect(_advance)
	o.add_child(next)


## After a round: next level (or the same one again), or game over.
func _advance() -> void:
	if g.phase == "over":
		_game_over()
	elif g.phase == "between":
		var bonus_next := g.bonus_pending
		g.next_round()
		if g.bonus_active: _bonus_intro()
		elif SSPlay.mode == "pass" and not bonus_next: _end_turn()
		else: _build_ready()


## Pass-and-play: after a round the phone goes to the other player (a memory bonus
## stays with the player who earned it).
func _next_label(solo_text: String) -> String:
	if SSPlay.mode != "pass" or g.bonus_pending:
		return solo_text
	if _game_ends_after_turn():
		return "See who won"
	return "Pass to %s" % SSPlay.names[1 - _turn]


## Equal turns: the game ends once both have landed, or once one has landed and the
## other has had the same number of turns.
func _game_ends_after_turn() -> bool:
	var turns := _turns.duplicate()
	turns[_turn] += 1
	var out0: bool = players[0].phase == "over"
	var out1: bool = players[1].phase == "over"
	return (out0 and out1) or (turns[0] == turns[1] and (out0 or out1))


func _end_turn() -> void:
	var ends := _game_ends_after_turn()
	_turns[_turn] += 1
	if ends:
		_pass_results()
	else:
		_handoff(1 - _turn)


## A blank screen between turns: nothing from the last turn shows, just the race.
func _handoff(who: int) -> void:
	_new_layer()
	var cover := ColorRect.new()
	cover.color = UI.BG
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(cover)
	var first: bool = _turns[0] == 0 and _turns[1] == 0
	_txt("Pass to" if not first else "First up", Vector2(20, 150), Vector2(680, 50), 32, UI.MUTED, 700)
	_txt(SSPlay.names[who], Vector2(20, 200), Vector2(680, 100), 72, UI.ACCENT, 900)
	_txt("%s, no peeking!" % SSPlay.names[1 - who], Vector2(20, 310), Vector2(680, 50), 30, UI.TEXT, 700)
	_race_board(Vector2(60, 420))
	var go := _btn("I'm %s · Go!" % SSPlay.names[who], Vector2(110, 960), Vector2(500, 110), UI.ACCENT, 36)
	go.pressed.connect(func():
		_turn = who
		g = players[who]
		_build_ready())
	var quit := _btn("Quit game", Vector2(210, 1110), Vector2(300, 70), DARK, 24)
	quit.add_theme_color_override("font_color", UI.TEXT)
	quit.pressed.connect(_leave)


## Both players: level, counterweights, points.
func _race_board(at: Vector2) -> void:
	_layer.add_child(UI.panel(at, Vector2(600, 400), UI.PANEL, 22))
	for i in 2:
		var p: SeeSaw = players[i]
		var y := at.y + 30 + i * 180
		_txt(SSPlay.names[i], Vector2(at.x + 30, y), Vector2(540, 50), 36, UI.TEXT, 900, HORIZONTAL_ALIGNMENT_LEFT)
		var state := "Landed" if p.phase == "over" else "Level %d" % p.level
		_txt("%s · %d points" % [state, p.points], Vector2(at.x + 30, y + 54), Vector2(540, 40), 26, UI.MUTED if p.phase == "over" else UI.ACCENT, 800, HORIZONTAL_ALIGNMENT_LEFT)
		for k in p.lives:
			_layer.add_child(UI.panel(Vector2(at.x + 32 + k * 34, y + 106), Vector2(26, 26), UI.ACCENT if k < 3 else Color("#ff9f43"), 5))
		if p.lives == 0:
			_txt("No counterweights left", Vector2(at.x + 30, y + 100), Vector2(540, 36), 22, WRONG, 700, HORIZONTAL_ALIGNMENT_LEFT)


func _pass_winner() -> int:
	var a: SeeSaw = players[0]
	var b: SeeSaw = players[1]
	if a.phase == "over" and b.phase != "over": return 1
	if b.phase == "over" and a.phase != "over": return 0
	if a.points != b.points: return 0 if a.points > b.points else 1
	if a.level != b.level: return 0 if a.level > b.level else 1
	return -1


func _pass_results() -> void:
	_new_layer()
	_sync_top()
	var cover := ColorRect.new()
	cover.color = UI.BG
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(cover)
	var w := _pass_winner()
	Sfx.play("grand")
	_txt("It's a tie!" if w < 0 else "%s wins!" % SSPlay.names[w], Vector2(20, 140), Vector2(680, 100), 64, UI.ACCENT, 900)
	var why := ""
	if players[0].phase == "over" and players[1].phase == "over":
		why = "You both landed in the same round, so points decide." if w >= 0 else "Same round, same points, same level!"
	elif w >= 0:
		why = "%s stayed in the air longer." % SSPlay.names[w]
	_txt(why, Vector2(40, 250), Vector2(640, 90), 28, UI.TEXT, 700)
	_race_board(Vector2(60, 370))
	var again := _btn("Rematch", Vector2(160, 900), Vector2(400, 104), UI.ACCENT, 38)
	again.pressed.connect(func(): get_tree().reload_current_scene())
	var menu := _btn("Menu", Vector2(160, 1020), Vector2(400, 84), DARK, 32)
	menu.add_theme_color_override("font_color", Color.WHITE)
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn"))


## Pass-and-play: this player landed. Buy a counterweight back, or hand over the phone.
func _pass_landed() -> void:
	_new_layer()
	_sync_top()
	_layer.add_child(UI.panel(Vector2(40, 220), Vector2(640, 760), UI.PANEL, 24))
	_txt("%s landed!" % SSPlay.names[_turn], Vector2(40, 260), Vector2(640, 80), 52, UI.ACCENT, 900)
	_txt("%d points · %d level%s cleared" % [g.points, g.level - 1, "" if g.level == 2 else "s"], Vector2(40, 360), Vector2(640, 50), 30, UI.TEXT, 700)
	var other: SeeSaw = players[1 - _turn]
	var note := "If %s lands in their matching turn, points decide. If not, %s wins." % [SSPlay.names[1 - _turn], SSPlay.names[1 - _turn]]
	if other.phase == "over":
		note = "You both landed, so points decide."
	_txt(note, Vector2(70, 430), Vector2(580, 120), 26, UI.MUTED, 700)
	if g.can_restore():
		var restore := _btn("Back up! · Spend 250 points", Vector2(80, 600), Vector2(560, 84), GREEN, 28)
		restore.pressed.connect(func():
			if g.restore_counterweight(): _end_turn())
	var pass_on := _btn(_next_label(""), Vector2(160, 760), Vector2(400, 104), UI.ACCENT, 34)
	pass_on.pressed.connect(_end_turn)


func _mark(picked: int, right: int) -> void:
	for j in _opts.size():
		var o: Control = _opts[j]
		var col := Color(0, 0, 0, 0)
		if j == right:
			col = GREEN
		elif j == picked:
			col = WRONG
		if o is SSCardView:
			o.ring = col
			o.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if col.a == 0:
				o.dimmed = true
		elif o is Button:
			o.disabled = true
			var fill := col if col.a > 0 else Color("#262c4a")
			o.add_theme_stylebox_override("disabled", UI.box(fill, 14))
			o.add_theme_color_override("font_disabled_color", Color.WHITE if col.a > 0 else UI.MUTED)


# ------------------------------------------------------------------ layout

## Lay cards out in rows, as big as they fit, numbered 1st, 2nd, 3rd... in reading order.
func _lay_out(cards: Array, area: Rect2, down: bool, tags: bool) -> void:
	var n := cards.size()
	var best_w := 0.0
	var best_cols := 1
	var gap := 14.0
	for cols in range(1, n + 1):
		var rows := ceili(float(n) / cols)
		var w := (area.size.x - gap * (cols - 1)) / cols
		var h_room := (area.size.y - gap * (rows - 1) - (TAG_H if tags else 0.0) * rows) / rows
		w = minf(w, h_room / 1.4)
		w = minf(w, 300.0)
		if w > best_w + 0.5:
			best_w = w
			best_cols = cols
	var w := floorf(best_w)
	var h := floorf(w * 1.4)
	var rows := ceili(float(n) / best_cols)
	var row_h := h + (TAG_H if tags else 0.0)
	var total_h := rows * row_h + (rows - 1) * gap
	var y0 := area.position.y + (area.size.y - total_h) / 2.0
	for i in n:
		var r := i / best_cols
		var in_row := mini(best_cols, n - r * best_cols)
		var row_w := in_row * w + (in_row - 1) * gap
		var x := area.position.x + (area.size.x - row_w) / 2.0 + (i % best_cols) * (w + gap)
		var y := y0 + r * (row_h + gap)
		var v := SSCardView.new()
		v.position = Vector2(x, y)
		v.size = Vector2(w, h)
		v.setup(cards[i], down)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.pivot_offset = v.size / 2
		_layer.add_child(v)
		_views.append(v)
		if tags and n > 1:
			_txt(SSCards.ordinal(i + 1), Vector2(x - 10, y + h + 2), Vector2(w + 20, TAG_H - 2), clampi(int(w * 0.16), 16, 24), UI.MUTED, 800)


func _flip_in(v: Control) -> void:
	v.scale = Vector2(0.05, 1)
	var t := create_tween()
	t.tween_property(v, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ game over

func _game_over() -> void:
	if SSPlay.mode == "pass":
		_pass_landed()
		return
	if SSPlay.mode == "online":
		_online_over()
		return
	_new_layer()
	_sync_top()
	var score := g.score()
	new_best = score > SSBest.get_best()
	var best := SSBest.get_best()
	_over = _layer
	_layer.add_child(UI.panel(Vector2(40, 220), Vector2(640, 840), UI.PANEL, 24))
	_txt("You landed!", Vector2(40, 260), Vector2(640, 80), 56, UI.ACCENT, 900)
	_txt("Your score", Vector2(40, 380), Vector2(640, 50), 32, UI.MUTED, 700)
	_txt("%d" % score, Vector2(40, 430), Vector2(640, 130), 96, UI.TEXT, 900)
	var cleared := g.level - 1
	_txt("%d level%s cleared" % [cleared, "" if cleared == 1 else "s"], Vector2(40, 560), Vector2(640, 44), 28, UI.MUTED, 700)
	if new_best:
		Sfx.play("grand")
	var who := "Nice memory, %s!" % Profile.display_name if Profile.display_name != "" else "Nice memory!"
	_txt(who, Vector2(40, 710), Vector2(640, 50), 28, UI.TEXT, 700)
	if new_best:
		_txt("New best!", Vector2(40, 640), Vector2(640, 70), 46, GREEN, 900)
	else:
		_txt("Best: %d points" % maxi(best, score), Vector2(40, 640), Vector2(640, 70), 36, UI.ACCENT, 800)
	if g.can_restore():
		var restore := _btn("Back up! · Spend 250 points", Vector2(80, 790), Vector2(560, 84), GREEN, 28)
		restore.pressed.connect(func():
			if g.restore_counterweight():
				_over = null
				_build_ready())
	var again := _btn("Play again", Vector2(160, 900), Vector2(400, 104), UI.ACCENT, 38)
	again.pressed.connect(func():
		SSBest.submit(g.score())
		get_tree().reload_current_scene())
	var menu := _btn("Menu", Vector2(160, 1020), Vector2(400, 84), DARK, 32)
	menu.add_theme_color_override("font_color", Color.WHITE)
	menu.pressed.connect(func():
		SSBest.submit(g.score())
		get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn"))


# ------------------------------------------------------------------ online run

func _online_over() -> void:
	_new_layer()
	_sync_top()
	_layer.add_child(UI.panel(Vector2(40, 220), Vector2(640, 840), UI.PANEL, 24))
	_txt("You landed!", Vector2(40, 260), Vector2(640, 80), 56, UI.ACCENT, 900)
	_txt("Your score", Vector2(40, 380), Vector2(640, 50), 32, UI.MUTED, 700)
	_txt("%d" % g.score(), Vector2(40, 430), Vector2(640, 130), 96, UI.TEXT, 900)
	var cleared := g.level - 1
	_txt("%d level%s cleared" % [cleared, "" if cleared == 1 else "s"], Vector2(40, 560), Vector2(640, 44), 28, UI.MUTED, 700)
	_txt("Finish to send your score and see who won.", Vector2(60, 630), Vector2(600, 80), 26, UI.TEXT, 700)
	if g.can_restore():
		var restore := _btn("Back up! · Spend 250 points", Vector2(80, 760), Vector2(560, 84), GREEN, 28)
		restore.pressed.connect(func():
			if g.restore_counterweight():
				_saved()
				_build_ready())
	var finish := _btn("Finish and see results", Vector2(110, 900), Vector2(500, 104), UI.ACCENT, 32)
	finish.pressed.connect(_finish_run)


func _confirm_end_run() -> void:
	var o := Control.new()
	o.name = "EndRun"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	o.add_child(UI.panel(Vector2(60, 400), Vector2(600, 440), UI.PANEL, 22))
	var t := UI.label("End your run now?", Vector2(80, 440), Vector2(560, 60), 38, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	o.add_child(t)
	o.add_child(UI.label("Your score so far (%d points) is what counts. You can't play this challenge again." % g.score(), Vector2(90, 510), Vector2(540, 120), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var end := UI.button("End run and send score", Vector2(110, 650), Vector2(500, 80), WRONG, 28)
	end.pressed.connect(_finish_run)
	o.add_child(end)
	var keep := UI.button("Keep playing", Vector2(110, 746), Vector2(500, 70), DARK, 26)
	keep.pressed.connect(o.queue_free)
	o.add_child(keep)
	add_child(o)


## The online screen sends the saved moves; the server replays them to check the score.
func _finish_run() -> void:
	SSPlay.save_moves(SSPlay.online_code, g.moves)
	SSPlay.submit_code = SSPlay.online_code
	get_tree().change_scene_to_file("res://games/see_saw/scenes/online.tscn")


# ------------------------------------------------------------------ little drawings

## Counterweights keep the player's side of the seesaw in the air.
class BalanceMeter extends Control:
	var displayed := 3.0
	var avatar: AvatarView
	var motion: Tween
	var lives := 3:
		set(v):
			lives = v
			if not is_inside_tree(): return
			if motion: motion.kill()
			motion = create_tween()
			motion.tween_method(_set_balance, displayed, float(v), 0.45).set_trans(Tween.TRANS_SINE)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar = AvatarView.new()
		avatar.role = Profile.me_slot
		avatar.data = Profile.face_or_default(Profile.me_slot)
		avatar.size = Vector2(34, 34)
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(avatar)
		_set_balance(float(lives))

	func _set_balance(value: float) -> void:
		displayed = value
		if is_instance_valid(avatar): avatar.position = Vector2(12, 61 - clampf(displayed - 1.5, -1.5, 2.5) * 15 - 34)
		queue_redraw()

	func _draw() -> void:
		var tilt := clampf(displayed - 1.5, -1.5, 2.5) * 15
		draw_line(Vector2(4, 92), Vector2(210, 92), Color("#778294"), 2)
		draw_colored_polygon(PackedVector2Array([Vector2(107, 57), Vector2(87, 91), Vector2(127, 91)]), Color("#3fb56b"))
		draw_line(Vector2(24, 61 - tilt), Vector2(190, 61 + tilt), Color("#7cdbca"), 7, true)
		for i in lives:
			# Rows of four; earned counterweights (past the first three) are counterweight gold.
			var x := 151 + (i % 4) * 15
			var y := 61 + tilt * (float(x - 107) / 83.0) - 13 - int(i / 4) * 13
			draw_style_box(UI.box(UI.ACCENT if i < 3 else Color("#ff9f43"), 3), Rect2(x, y, 12, 12))


## A big suit shape (or a red/black pair) for option buttons.
class SuitIcon extends Control:
	var suit := "S"
	var pair: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var paper := Color("#fbf7ee")
		if pair.is_empty():
			draw_circle(size / 2, size.x * 0.5, paper)
			var col := SSCardView.RED if suit in SSCards.RED else SSCardView.BLACK
			SSCardView.suit_on(self, suit, size / 2, size.x * 0.3, col)
		else:
			var col := SSCardView.RED if pair[0] in SSCards.RED else SSCardView.BLACK
			for k in 2:
				var c := Vector2(size.x * (0.27 + 0.46 * k), size.y / 2)
				draw_circle(c, size.y * 0.5, paper)
				SSCardView.suit_on(self, pair[k], c, size.y * 0.3, col)
