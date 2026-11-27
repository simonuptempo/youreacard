extends SceneTree
## A real phone tap (touch, plus the mouse click made from it) picks a stack and shows its button.
func _initialize(): run.call_deferred()
func run():
	var pr = root.get_node("Profile")
	pr.birth_year = 1990; pr.onboarded = true; pr.launch_checked = true
	change_scene_to_file("res://games/dire_straights/scenes/game.tscn")
	await create_timer(0.4).timeout
	var sc = current_scene
	sc._speed = 0.0
	sc._layer.get_node("Pile").tapped.emit(null)
	await process_frame
	var r := int(sc.g.hands[0][0]["rank"])
	var col: Control = sc._hand.get_node("Col%d" % r)
	var at := col.get_global_rect().get_center()
	var t := InputEventScreenTouch.new(); t.position = at; t.pressed = true; t.index = 0
	Input.parse_input_event(t)
	await process_frame; await process_frame
	var t2 := InputEventScreenTouch.new(); t2.position = at; t2.pressed = false; t2.index = 0
	Input.parse_input_event(t2)
	await process_frame; await process_frame
	var ok: bool = sc._selected == r and sc._hand.get_node_or_null("ActionPop") != null
	print("TOUCH TAP OK" if ok else "FAIL: tap picked %d, wanted %d" % [sc._selected, r])
	quit(0 if ok else 1)
