class_name YQCardView
extends SSCardView
## A Yass Queen card: the same character deck as See Saw and Dire Straights (2 to Ace,
## a character on each, personalized in My Cards), with a royal back.
## The four Queens each have their own face: the Queen of Hearts is you (an outline
## inviting you to add yourself until you do), and three queens from the other games.

const QUEENS := {"H": "you", "D": "nana", "S": "trickster", "C": "mastermind"}


func _init() -> void:
	if not SSCardView._ss_art.has("nana"):
		SSCardView._ss_art["nana"] = load("res://art/role-you.png")   # Nana Bea, See Saw's queen


## Queens have the crowned back; every other card a plain one, so the draw pile never
## looks like the Queen pile.
func _draw_back(r: Rect2, rad: int) -> void:
	if int(card.get("rank", 0)) == 12:
		draw_style_box(UI.box(Color("#4a1f3d"), rad, Color("#b0779c"), 3), r)
		CardGameEmblem.draw_mark(self, Rect2(r.size.x * 0.06, r.size.y * 0.24, r.size.x * 0.88, r.size.y * 0.52), "yass_queen")
		return
	draw_style_box(UI.box(Color("#2c2f5a"), rad, Color("#8a90c8"), 3), r)
	var inner := r.grow(-r.size.x * 0.1)
	draw_style_box(UI.box(Color(0, 0, 0, 0), maxi(4, rad - 4), Color("#5b62a6"), 2), inner)
	var c := inner.get_center()
	var d := inner.size.x * 0.17
	var red := Color("#e07a8a")
	var pale := Color("#c9cdf0")
	SSCardView.suit_on(self, "S", c + Vector2(-d, -d), d * 0.62, pale)
	SSCardView.suit_on(self, "H", c + Vector2(d, -d), d * 0.62, red)
	SSCardView.suit_on(self, "D", c + Vector2(-d, d), d * 0.62, red)
	SSCardView.suit_on(self, "C", c + Vector2(d, d), d * 0.62, pale)


func role() -> String:
	if not card.is_empty() and int(card.get("rank", 0)) == 12 and not is_counterweight():
		return QUEENS.get(str(card.get("suit", "H")), "you")
	return super.role()


func shown_name() -> String:
	if preview_name != "":
		return preview_name
	match role():
		"nana":
			return "Nana Bea"
		"you":
			if not Profile.is_custom("you"):
				return "This could be you!"
	return super.shown_name()


func _draw_portrait(col: Color) -> void:
	if role() == "you" and not Profile.is_custom("you"):
		_draw_invite(col)
		return
	super._draw_portrait(col)


## The Queen of Hearts before you're on her: a dashed outline with a camera.
func _draw_invite(col: Color) -> void:
	var w := size.x
	var box := _portrait_box()
	var c := box.get_center()
	var r := box.size.x * 0.46
	draw_circle(c, r, Color("#fff7dd"))
	var n := 28
	for i in n:
		if i % 2 == 0:
			draw_arc(c, r, TAU * i / n, TAU * (i + 1) / n, 4, col, maxf(2.0, w * 0.014), true)
	var sil := Color(col, 0.25)
	draw_circle(c + Vector2(0, -r * 0.22), r * 0.32, sil)
	var body := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		body.append(c + Vector2(cos(a) * r * 0.58, r * 0.72 + sin(a) * r * 0.5))
	draw_colored_polygon(body, sil)
	var cam := c + Vector2(0, r * 0.12)
	var cw := r * 0.62
	draw_rect(Rect2(cam + Vector2(-cw * 0.5, -cw * 0.3), Vector2(cw, cw * 0.62)), Color("#2b2233"))
	draw_rect(Rect2(cam + Vector2(-cw * 0.17, -cw * 0.42), Vector2(cw * 0.34, cw * 0.14)), Color("#2b2233"))
	draw_circle(cam + Vector2(0, cw * 0.01), cw * 0.2, Color("#fff7dd"))
	draw_circle(cam + Vector2(0, cw * 0.01), cw * 0.12, Color("#2b2233"))
	var who := shown_name()
	var ns := int(w * 0.11 * minf(1.0, 9.0 / who.length()))
	draw_string(UI.font(900), Vector2(0, box.end.y + w * 0.05 + int(w * 0.11)), who, HORIZONTAL_ALIGNMENT_CENTER, w, ns, col)


## A phone sends a tap twice (a touch, then a click made from it): take only one.
func _gui_input(e: InputEvent) -> void:
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	var touch: bool = e is InputEventScreenTouch and e.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)
	if click or touch:
		tapped.emit(self)
		accept_event()
