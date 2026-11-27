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


## A suit at 60+ earns one draw; drawing again needs another suit, or a dip and a climb back.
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
	g.queen_choice(0, false)
	g.turn = 0
	if g.can_call(0): bad += 1; print("FAIL: the same climb shouldn't allow a second draw")
	g.hands[0] = hearts.call([14, 13, 11, 2, 3])      # dip to 43
	g._recharge(0)
	g.hands[0] = hearts.call([14, 13, 11, 10, 9, 2, 3, 4, 5, 6])      # and back to 77
	g._recharge(0)
	if not g.can_call(0): bad += 1; print("FAIL: dipping below 60 and climbing back should allow a draw")
	return bad
