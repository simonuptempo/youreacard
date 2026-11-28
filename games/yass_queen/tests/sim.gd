extends SceneTree
## Yass Queen balance: many computer games at 2-4 players. Prints turns per player,
## how games are won, and checks no card is lost.
var fails := 0
func _initialize():
	var problems := 0
	for n in [2, 3, 4]:
		var lens: Array = []
		var hows := {}
		var careful_wins := 0
		var games := 300
		for k in games:
			var names: Array = []
			for i in n:
				names.append("P%d" % i)
			var g: YQState = YQState.new().setup(names, 1000 + k)
			var cares: Array = []
			for i in n:
				cares.append(0.95 if i == 0 else 0.6)
			var guard := 0
			while g.phase == "play" and guard < 2000:
				g.bot_turn(g.turn, cares[g.turn])
				guard += 1
				var total: int = g.stock.size() + g.discard.size() + g.queens.size() + g.court.size()
				for p in n:
					total += g.hands[p].size() + (0 if g.held[p].is_empty() else 1)
				if total != YQState.decks_for(n) * 52 and g.phase == "play":
					problems += 1
			if guard >= 2000:
				problems += 1
			lens.append(float(g.turns) / n)
			hows[g.how] = hows.get(g.how, 0) + 1
			if g.winner == 0:
				careful_wins += 1
		lens.sort()
		print("%d players: turns each median %.1f, p90 %.1f | careful player wins %d%% | %s" % [n, lens[lens.size() / 2], lens[int(lens.size() * 0.9)], careful_wins * 100 / games, hows])
	problems += _one_draw_per_climb()
	print("YASS QUEEN SIM OK (%d problems)" % problems if problems == 0 else "FAIL: %d problems" % problems)
	quit(0 if problems == 0 else 1)


## A suit at 60+ earns one draw per game; a dip and a climb back doesn't earn another.
func _one_draw_per_climb() -> int:
	var bad := 0
	var g: YQState = YQState.new().setup(["A", "B"], 77)
	var hearts := func(ranks: Array) -> Array:
		var out: Array = []
		for i in ranks.size():
			out.append({"id": 900 + i, "rank": ranks[i], "suit": "H"})
		return out
	g.hands[0] = hearts.call([14, 13, 11, 10, 9, 2, 3, 4, 5, 6])      # 77 in Hearts
	for q in g.queens:
		if q["suit"] == "H":
			g.queens.erase(q)
			g.queens.push_front(q)       # the Queen of Hearts at the bottom
			break
	if not g.can_call(0): bad += 1; print("FAIL: 60+ should allow a call")
	var r := g.call_queen(0)
	if r.get("result") != "wrong": bad += 1; print("FAIL: expected a wrong queen")
	if g.held[0].is_empty(): bad += 1; print("FAIL: a wrong queen should be yours automatically")
	g.turn = 0
	if g.can_call(0): bad += 1; print("FAIL: the same climb shouldn't allow a second draw")
	g.hands[0] = hearts.call([14, 13, 11, 2, 3])      # dip to 43
	g.hands[0] = hearts.call([14, 13, 11, 10, 9, 2, 3, 4, 5, 6])      # and back to 77
	if g.can_call(0): bad += 1; print("FAIL: dipping below 60 and climbing back shouldn't allow another draw")
	# Reaching 60 in your own queen's suit wins at once (here: by drawing).
	var g2: YQState = YQState.new().setup(["A", "B"], 5)
	g2.held[0] = {"id": 950, "rank": 12, "suit": "S"}
	var sp := func(ranks: Array) -> Array:
		var out: Array = []
		for i in ranks.size():
			out.append({"id": 960 + i, "rank": ranks[i], "suit": "S"})
		return out
	g2.hands[0] = sp.call([14, 13, 11, 10, 2, 3, 4]) + [{"id": 990, "rank": 2, "suit": "D"}, {"id": 991, "rank": 3, "suit": "D"}, {"id": 992, "rank": 4, "suit": "D"}]   # 54 in Spades
	g2.stock.append({"id": 993, "rank": 9, "suit": "S"})
	g2.stock.append({"id": 994, "rank": 5, "suit": "C"})
	g2.turn = 0
	g2.draw_two(0)
	if not (g2.phase == "over" and g2.winner == 0 and g2.how == "crowned"): bad += 1; print("FAIL: 60 in your queen's suit should win at once: %s %s %s (%d)" % [g2.phase, g2.winner, g2.how, g2.points_of(0, "S")])
	# ...even on someone else's turn, when they hand you the card.
	var g3: YQState = YQState.new().setup(["A", "B"], 6)
	g3.held[0] = {"id": 950, "rank": 12, "suit": "S"}
	g3.hands[0] = sp.call([14, 13, 11, 10, 2, 3, 4]) + [{"id": 990, "rank": 2, "suit": "D"}, {"id": 991, "rank": 3, "suit": "D"}, {"id": 992, "rank": 4, "suit": "D"}]
	g3.hands[1].append({"id": 995, "rank": 9, "suit": "S"})
	g3.turn = 1
	g3.step = "give"
	g3.give(1, 0, 995)
	if not (g3.phase == "over" and g3.winner == 0 and g3.how == "crowned"): bad += 1; print("FAIL: a gift into your queen's suit should crown you at once")
	# No returns: the card you were just given can't go straight back.
	var g4: YQState = YQState.new().setup(["A", "B"], 9)
	g4.draw_two(0)
	var gift := int(g4.hands[0][0]["id"])
	g4.give(0, 1, gift)
	while g4.step == "discard":
		g4.discard_card(0, int(g4.hands[0][0]["id"]))
	g4.draw_two(1)
	if g4.can_give(1, 0, gift): bad += 1; print("FAIL: the gift shouldn't be returnable")
	g4.give(1, 0, gift)
	if g4.step != "give" or g4._card(1, gift).is_empty(): bad += 1; print("FAIL: a return should be refused")
	if g4.bot_give(1, 1.0)[1] == gift or g4.bot_give(1, 0.0)[1] == gift: bad += 1; print("FAIL: the computer tried a return")
	return bad
