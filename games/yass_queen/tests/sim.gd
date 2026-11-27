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
					total += g.hands[p].size() + g.lands[p].size() + (0 if g.held[p].is_empty() else 1)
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
	print("YASS QUEEN SIM OK (%d problems)" % problems if problems == 0 else "FAIL: %d problems" % problems)
	quit(0 if problems == 0 else 1)
