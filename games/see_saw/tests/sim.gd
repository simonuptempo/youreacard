extends SceneTree
## Rules + question checks, no UI:
##  1. Thousands of generated questions: options are all different, and exactly one
##     option is right when judged from the shown cards (SSQuestions.is_correct).
##  2. A perfect player never loses a life; a random player always ends the game.
##  3. Same seed, same game.

var fails := 0


func check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		if fails < 30:
			push_error(msg)


func _init() -> void:
	var kinds := {}
	var rng := SSRng.new(42)
	var total := 0
	for i in 6000:
		var n := 1 + (i % 16)
		var deck := SSCards.build_deck()
		SSQuestions._shuffle(deck, rng)
		var cards := deck.slice(0, n)
		for q in SSQuestions.make_round(cards, n, rng, 3):
			total += 1
			kinds[q["kind"]] = kinds.get(q["kind"], 0) + 1
			var opts: Array = q["options"]
			check(opts.size() >= 2 and opts.size() == q["labels"].size(), "option count %s" % q)
			var seen := {}
			for l in q["labels"]:
				check(not seen.has(l), "duplicate option %s in %s" % [l, q["text"]])
				seen[l] = true
			var right := 0
			for j in opts.size():
				if SSQuestions.is_correct(q, cards, opts[j]):
					right += 1
					check(j == q["answer"], "answer index wrong: %s" % q["text"])
			check(right == 1, "%d right answers for '%s' cards=%s labels=%s" % [right, q["text"], cards.map(SSCards.card_name), q["labels"]])
			check(q["text"].length() < 60, "long text " + q["text"])
	print("questions checked: %d  by kind: %s" % [total, kinds])

	# Perfect player: climbs and never loses a life.
	var g := SeeSaw.new().setup(7)
	while g.level <= 20:
		if g.bonus_active:
			g.answer(g.question()["answer"])
			g.next_round()
		g.start_round()
		check(g.cards.size() == g.cards_for_level(g.level), "card count")
		check(g.questions.size() == SSQuestions.questions_for_level(g.level), "question count at level %d" % g.level)
		g.hide_cards()
		while g.phase == "ask":
			g.answer(g.question()["answer"])
		g.next_round()
	# Levels 5, 8 and 10..20 each earn Lou's counterweight (+1 life).
	check(g.lives == 3 + 2 + (20 - SeeSaw.COUNTERWEIGHT_FROM + 1), "perfect player lost a life (or missed a counterweight)")

	# The level table.
	var want := {1: [1, 2, 1], 2: [1, 2, 2], 3: [2, 6, 1], 4: [2, 6, 2], 5: [3, 10, 2], 6: [3, 8, 2], 7: [4, 15, 2], 8: [4, 12, 2], 9: [5, 18, 3], 10: [5, 15, 3], 11: [6, 25, 3], 12: [6, 20, 3], 13: [7, 30, 3], 14: [7, 25, 3], 19: [10, 45, 3], 20: [10, 40, 3], 21: [10, 38, 3], 40: [10, 25, 3]}
	for lv in want:
		check(SeeSaw.level_spec(lv) == want[lv], "level %d spec %s" % [lv, SeeSaw.level_spec(lv)])
	var cw := []
	for lv in range(1, 15):
		if SeeSaw.earns_counterweight(lv): cw.append(lv)
	check(cw == [5, 8, 10, 11, 12, 13, 14], "counterweight levels %s" % [cw])

	# Every miss costs a life.
	var f := SeeSaw.new().setup(3)
	f.start_round(); f.hide_cards()
	f.answer((int(f.question()["answer"]) + 1) % f.question()["options"].size())
	check(f.lives == 2 and f.level == 1, "a miss costs a life: lives %d" % f.lives)

	# No "Who was on the card?" before Level 7.
	var rq := SSRng.new(11)
	var early := 0
	var later := 0
	for i in 3000:
		var lv := 1 + i % 10
		var deck := SSCards.build_deck()
		SSQuestions._shuffle(deck, rq)
		for q in SSQuestions.make_round(deck.slice(0, SeeSaw.level_spec(lv)[0]), lv, rq, SeeSaw.questions_for(lv)):
			if q["kind"] == "character":
				if lv < 7: early += 1
				else: later += 1
	check(early == 0 and later > 0, "character questions: %d before Level 7, %d after" % [early, later])
	print("character questions wait for Level 7 (%d asked on Levels 7-10)" % later)
	print("perfect player reached level %d with %d lives" % [g.level, g.lives])

	# Random player: game always ends, lives never negative.
	var scores: Array = []
	for s in 500:
		var r := SeeSaw.new().setup(s)
		var safety := 0
		while r.phase != "over" and safety < 1000:
			safety += 1
			if r.phase in ["ready", "between"]:
				if r.phase == "between":
					r.next_round()
				if r.phase == "ready":
					r.start_round()
					r.hide_cards()
			var q := r.question()
			r.answer(randi_range(0, q["options"].size() - 1))
		check(r.phase == "over" and r.lives == 0, "random game %d didn't end" % s)
		scores.append(r.score())
	print("random player: avg points %.2f, max %d" % [scores.reduce(func(a, b): return a + b) / float(scores.size()), scores.max()])

	# Determinism
	var a := SeeSaw.new().setup(99, 5)
	var b := SeeSaw.new().setup(99, 5)
	a.start_round(); b.start_round()
	check(str(a.cards) == str(b.cards) and str(a.questions) == str(b.questions), "not deterministic")

	# Same seed, same (level, try): identical cards and questions, whatever came before.
	var p1 := SeeSaw.new().setup(777)
	var p2 := SeeSaw.new().setup(777)
	p1.start_round(); p1.hide_cards()
	while p1.phase == "ask": p1.answer(p1.question()["answer"])      # P1 clears Level 1
	p2.start_round(); p2.hide_cards()
	p2.answer((int(p2.question()["answer"]) + 1) % p2.question()["options"].size())   # P2 misses
	p2.next_round(); p2.start_round()                                 # P2's 2nd try at Level 1
	p1.next_round(); p1.start_round()                                 # P1's 1st try at Level 2
	var p1b := SeeSaw.new().setup(777)
	for k in 2:
		p1b.start_round(); p1b.hide_cards()
		p1b.answer((int(p1b.question()["answer"]) + 1) % p1b.question()["options"].size())
		p1b.next_round()
	p1b.start_round()                                                 # 3rd try at Level 1
	check(str(p2.cards) != str(p1b.cards), "2nd and 3rd tries should differ")
	var p2c := SeeSaw.new().setup(777)
	p2c.start_round(); p2c.hide_cards()
	p2c.answer((int(p2c.question()["answer"]) + 1) % p2c.question()["options"].size())
	p2c.next_round(); p2c.start_round()
	check(str(p2.cards) == str(p2c.cards) and str(p2.questions) == str(p2c.questions), "same try, same cards")

	# Replay rebuilds any game exactly from its moves (with counterweight purchases).
	var replays := 0
	for s2 in 300:
		var live := SeeSaw.new().setup(5000 + s2)
		var guard := 0
		while guard < 400:
			guard += 1
			if live.phase == "over":
				if live.can_restore() and randf() < 0.7: live.restore_counterweight()
				else: break
			if live.phase == "between": live.next_round()
			if live.phase == "ready":
				if live.can_restore() and randf() < 0.3: live.restore_counterweight()
				live.start_round(); live.hide_cards()
			var q2 := live.question()
			live.answer(q2["answer"] if randf() < 0.85 else randi_range(0, q2["options"].size() - 1))
		var again := SeeSaw.replay(5000 + s2, JSON.parse_string(JSON.stringify(live.moves)))
		if again == null:
			check(false, "replay %d rejected" % s2)
			continue
		check(again.points == live.points and again.level == live.level and again.lives == live.lives and again.phase == live.phase, "replay %d differs" % s2)
		replays += 1
	check(SeeSaw.replay(1, [0]) == null, "answer before cards rejected")
	check(SeeSaw.replay(1, ["S", 9]) == null, "bad answer index rejected")
	check(SeeSaw.replay(1, ["R"]) == null, "buying at full weights rejected")
	check(SeeSaw.replay(1, ["S", "S"]) == null, "dealing twice rejected")
	print("replays matched: %d" % replays)

	print("SIM %s (%d problems)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)
