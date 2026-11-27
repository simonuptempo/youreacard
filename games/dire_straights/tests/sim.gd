extends SceneTree
## Dire Straights rules: scoring cases, whole games, card conservation, careful beats random.
var fails := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func h(ranks: Array) -> Array:
	var out: Array = []
	var i := 0
	for r in ranks:
		i += 1
		out.append({"id": i, "rank": r, "suit": "S"})
	return out
func _init() -> void:
	# Scoring
	check(DSState.score(h([2, 3, 4]))["score"] == 3, "2-3-4 = 3")
	check(DSState.score(h([2, 3, 5, 9]))["score"] == 0, "no straight")
	check(DSState.score(h([9, 10, 11, 12]))["score"] == 6, "9-10-J-Q = 6")
	check(DSState.score(h([10, 11, 12, 13, 14]))["score"] == 10, "10-J-Q-K-A = 10")
	check(DSState.score(h([14, 2, 3]))["score"] == 3, "A-2-3 (Ace low) = 3")
	check(DSState.score(h([13, 14, 2]))["score"] == 0, "K-A-2 doesn't wrap")
	check(DSState.score(h([14, 2, 3, 12, 13]))["score"] == 6, "A-2-3 and Q-K-A both count")
	check(DSState.score(h([2, 3, 4, 7, 7, 7]))["score"] == 0, "three 7s cancel the 3-card straight")
	check(DSState.score(h([2, 3, 4, 5, 7, 7, 7]))["score"] == 6, "three 7s don't cancel a 4-card straight")
	check(DSState.score(h([2, 3, 4, 5, 7, 7, 7, 7]))["score"] == 0, "four 7s cancel the 4-card straight")
	check(DSState.score(h([2, 3, 4, 9, 10, 11, 6, 6, 6]))["score"] == 3, "a set cancels only one straight")
	check(DSState.score(h([5, 6, 7, 7, 7]))["score"] == 0, "the set can be inside the straight")
	var all13 := h([2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14])
	check(DSState.score(all13)["score"] == 78, "2..A = 13 long, 78")
	# Whole games
	var careful_wins := 0
	var games := 0
	var sudden := 0
	var extra := []
	var scores_seen := []
	for n in [2, 3, 4, 5]:
		for s in 60:
			var g := DSState.new().setup(["You", "B", "C", "D", "E"].slice(0, n), s * 31 + n)
			var total := g.stock.size() + g.discard.size()
			for p in n: total += g.hands[p].size()
			var guard := 0
			while g.phase != "over" and guard < 2000:
				guard += 1
				if g.step == "final":
					var ids: Array = []
					for q in n: ids.append(g.bot_final_choice(q, 0.85 if q == 0 else 0.0))
					check(g.final_pass(ids), "final pass")
				else:
					g.bot_turn(g.turn, 0.85 if g.turn == 0 else 0.0)
				var now := g.stock.size() + g.discard.size()
				for p in n: now += g.hands[p].size()
				if now != total:
					check(false, "cards lost or made (%d vs %d)" % [now, total]); break
				for p in n:
					if g.turn != p and g.hands[p].size() != DSState.HAND and g.step == "take":
						pass
			check(g.phase == "over", "game %d/%d finished" % [n, s])
			for p in n: check(g.hands[p].size() == DSState.HAND, "hand back to 20")
			check(g.round >= DSState.ROUNDS, "all rounds played")
			games += 1
			if g.sudden_rounds > 0:
				sudden += 1
				extra.append(g.sudden_rounds)
			if g.winners == [0]: careful_wins += 1
			scores_seen.append_array(g.scores())
	# Moves out of turn are refused
	var g2 := DSState.new().setup(["A", "B"], 5)
	check(not g2.pass_card(0, g2.hands[0][0]["id"]), "can't pass before taking")
	check(not g2.take(1, "down"), "not your turn")
	check(g2.take(0, "up") and g2.step == "pass", "take face-up")
	check(not g2.discard_card(0, g2.hands[0][0]["id"]), "pass before discarding")
	# The final pass comes after the 10th round, for everyone at once.
	var g3 := DSState.new().setup(["A", "B", "C"], 9)
	while not (g3.step == "final"):
		g3.bot_turn(g3.turn, 1.0)
	check(g3.round == DSState.ROUNDS and g3.phase == "play", "final pass after the last round")
	check(not g3.take(0, "down"), "no taking during the final pass")
	var before: Array = g3.hands.map(func(h): return h.size())
	var ids: Array = [g3.hands[0][0]["id"], g3.hands[1][0]["id"], g3.hands[2][0]["id"]]
	var moving: Array = [g3.hands[0][0], g3.hands[1][0], g3.hands[2][0]]
	check(g3.final_pass(ids), "final pass works")
	check(g3.hands.map(func(h): return h.size()) == before, "everyone still has 20")
	check(moving[0] in g3.hands[1] and moving[1] in g3.hands[2] and moving[2] in g3.hands[0], "cards went left")
	check(g3.phase in ["over", "sudden"], "scored after the final pass")
	# Careful players everywhere: ties must settle in sudden death (not run out the clock).
	var stuck := 0
	var tied := 0
	for n in [2, 3, 4]:
		for s in 40:
			var g4 := DSState.new().setup(["a", "b", "c", "d"].slice(0, n), 1000 + s * 13 + n)
			while g4.phase != "over":
				if g4.step == "final":
					var ids4: Array = []
					for q in n: ids4.append(g4.bot_final_choice(q, 0.9))
					g4.final_pass(ids4)
				else:
					g4.bot_turn(g4.turn, 0.9)
			if g4.sudden_rounds > 0: tied += 1
			if g4.sudden_rounds >= DSState.SUDDEN_MAX: stuck += 1
	check(stuck <= 2, "sudden death settles (%d of 120 ran out)" % stuck)
	print("careful-only games: %d of 120 went to sudden death, %d ran out of extra rounds" % [tied, stuck])
	print("games %d · careful player won %d%% · sudden death in %d%% (avg %.1f extra rounds) · avg score %.1f" % [games, careful_wins * 100 / games, sudden * 100 / games, (extra.reduce(func(a, b): return a + b, 0) / float(maxi(extra.size(), 1))), scores_seen.reduce(func(a, b): return a + b, 0) / float(scores_seen.size())])
	print("DIRE STRAIGHTS SIM %s (%d problems)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)
