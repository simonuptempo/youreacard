extends SceneTree
## Dev holds the Queen of Spades; you climb past 60 in spades mid-turn: she blinks, tapping her steals her.
func check(c, m):
	if not c:
		print("FAIL ", m); quit(1)
func _initialize():
	await process_frame
	var sc = load("res://games/yass_queen/scenes/game.tscn").instantiate()
	root.add_child(sc)
	for i in 10: await process_frame
	var g = sc.g
	g.queens = g.queens.filter(func(q): return q["suit"] != "S")
	g.held[1] = {"id": 900, "rank": 12, "suit": "S"}
	# My hand: 56 spades + junk; the stock top gives two spades.
	var all = []
	for c in g.hands[0] + g.hands[1] + g.stock + g.discard: all.append(c)
	var sp = all.filter(func(c): return c["suit"] == "S")
	sp.sort_custom(func(a, b): return a["rank"] > b["rank"])
	var mine = [sp[0], sp[1], sp[2], sp[4], sp[5]]   # A K J 9 8 = 55
	var draw2 = [sp[3], sp[11]]                      # 10 and 2 -> 67
	var rest = all.filter(func(c): return not c in mine and not c in draw2 and c["suit"] == "H")
	var fill = all.filter(func(c): return not c in mine and not c in draw2 and c["suit"] == "C")
	g.hands[0] = mine + rest.slice(0, 5)
	var others = all.filter(func(c): return not c in g.hands[0] and not c in draw2)
	g.hands[1] = others.slice(0, 10)
	g.stock = others.slice(10) + [draw2[1], draw2[0]]
	g.turn = 0; g.step = "start"; g.used = [[], []]
	sc._refresh()
	await process_frame
	print("start: ", g.points_of(0, "S"), " can_call=", g.can_call(0), " prompt=", sc._prompt.text)
	sc._layer.get_node("Pile").tapped.emit(null)
	for i in 50: await process_frame
	await create_timer(0.3).timeout
	var img0 = root.get_texture().get_image(); img0.save_png("/tmp/burst.png")
	for i in 70: await process_frame
	print("after draw: ", g.points_of(0, "S"), " prompt=", sc._prompt.text, " | ", sc._sub.text)
	check(sc._layer.get_node("SureFrame").visible, "Dev's queen blinks")
	check(sc._cheers == 1, "60+ burst")
	await create_timer(0.3).timeout
	var img = root.get_texture().get_image(); img.save_png("/tmp/steal.png")
	sc._layer.get_node("SureTap").tapped.emit()
	for i in 200: await process_frame
	check(g.phase == "over" and g.winner == 0 and g.how == "lured", "stolen: %s %s" % [g.winner, g.how])
	print("STEAL OK")
	quit()
