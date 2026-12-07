class_name HeadToHead
extends RefCounted
## Your record against the person you just played (online games only), for the results screen:
##   YOU VS CHARLOTTE
##   Yass Queen: You 3 – 2 Charlotte
##   All games: You 7 – 4 Charlotte      (only when you've played each other in other games too)
## Worked out on the server from every finished game between you two.

const NAMES := {"gem_heist": "Gem Heist", "war_and_piece": "War and Piece", "dire_straights": "Dire Straights", "yass_queen": "Yass Queen"}


static func show(parent: Control, game: String, game_id: String, pos: Vector2, width := 600.0) -> void:
	if game_id == "":
		return
	var box := Panel.new()
	box.name = "HeadToHead"
	box.add_theme_stylebox_override("panel", UI.box(Color("#262c4d"), 18, Color(1, 1, 1, 0.12), 2))
	box.position = pos
	box.size = Vector2(width, 86)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	parent.add_child(box)
	var r: Dictionary = await InvitesOnline.call_fn(Online, "record", {"game": game, "game_id": game_id})
	if not is_instance_valid(box):
		return
	if not r["ok"] or r["data"] == null:
		box.queue_free()
		return
	var d: Dictionary = r["data"]
	var them := str(d.get("opponent", "them"))
	var head := UI.label("YOUR RECORD VS %s" % them.to_upper(), Vector2(0, 6), Vector2(width, 24), 17, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	head.add_theme_font_override("font", UI.font(800))
	box.add_child(head)
	var line := UI.label("%s: %s" % [NAMES.get(game, game), line_for(d.get("game", {}), them)], Vector2(0, 30), Vector2(width, 32), 25, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	line.name = "GameRecord"
	line.add_theme_font_override("font", UI.font(900))
	box.add_child(line)
	var g: Dictionary = d.get("game", {})
	var a: Dictionary = d.get("all", {})
	if _total(a) > _total(g):
		box.size.y = 112
		var all := UI.label("All games: %s" % line_for(a, them), Vector2(0, 66), Vector2(width, 30), 21, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
		all.name = "AllRecord"
		all.add_theme_font_override("font", UI.font(800))
		box.add_child(all)
	box.create_tween().tween_property(box, "modulate:a", 1.0, 0.4)


## "You 3 – 2 Charlotte", plus draws when there are any.
static func line_for(t: Dictionary, them: String) -> String:
	var s := "You %d – %d %s" % [int(t.get("w", 0)), int(t.get("l", 0)), them]
	var d := int(t.get("d", 0))
	if d > 0:
		s += " (%d draw%s)" % [d, "" if d == 1 else "s"]
	return s


static func _total(t: Dictionary) -> int:
	return int(t.get("w", 0)) + int(t.get("l", 0)) + int(t.get("d", 0))
