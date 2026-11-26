extends SceneTree
## Writes rounds and replayed games for the server's parity test (server/test/parity.ts).
func _initialize() -> void:
	var rounds: Array = []
	for i in 2500:
		var seed_value := 1000003 * i + 17
		var level := 1 + i % 22
		var attempt := 1 + (i / 22) % 3
		var rng := SSRng.new(SSRng.round_seed(seed_value, level, attempt, i % 2))
		var deck := SSCards.build_deck()
		SSQuestions._shuffle(deck, rng)
		var cards := deck.slice(0, SeeSaw.level_spec(level)[0])
		rounds.append({"seed": seed_value, "level": level, "attempt": attempt, "kind": i % 2, "cards": cards,
			"questions": SSQuestions.make_round(cards, level, rng, SeeSaw.questions_for(level))})
	var games: Array = []
	for s in 400:
		var g := SeeSaw.new().setup(s * 7919 + 3)
		var guard := 0
		while guard < 500:
			guard += 1
			if g.phase == "over":
				if g.can_restore() and randf() < 0.6: g.restore_counterweight()
				else: break
			if g.phase == "between": g.next_round()
			if g.phase == "ready":
				if g.can_restore() and randf() < 0.3: g.restore_counterweight()
				g.start_round(); g.hide_cards()
			var q: Dictionary = g.question()
			g.answer(q["answer"] if randf() < 0.88 else randi_range(0, q["options"].size() - 1))
		games.append({"seed": g.game_seed, "moves": g.moves, "points": g.points, "level": g.level, "lives": g.lives, "phase": g.phase})
	var rngs: Array = []
	var r := SSRng.new(123456789)
	for i in 2000:
		rngs.append(r.next_u32())
	var f := FileAccess.open(OS.get_environment("OUT_JSON"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"rounds": rounds, "games": games, "rng": rngs, "round_seed": SSRng.round_seed(4000000000, 13, 2, 1)}))
	f.close()
	print("dumped %d rounds, %d games" % [rounds.size(), games.size()])
	quit()
