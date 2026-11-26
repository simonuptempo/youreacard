class_name DSCardView
extends SSCardView
## A Dire Straights card: the same character deck as See Saw (2 to Ace, a character on
## each, personalized in My Cards), with Dire Straights' own card back.

func _draw_back(r: Rect2, rad: int) -> void:
	draw_style_box(UI.box(Color("#3b2a52"), rad, Color("#7e6aa8"), 3), r)   # quiet edge: a glow means "tap here"
	CardGameEmblem.draw_mark(self, Rect2(r.size.x * 0.06, r.size.y * 0.26, r.size.x * 0.88, r.size.y * 0.48), "dire_straights")


## The portrait for a value (painted art, or your face from My Cards) as a control.
static func portrait(rank: int, sz: Vector2) -> Control:
	var role := str(SSCards.CHARACTERS.get(14 if rank == 1 else rank, {}).get("role", ""))
	var face: Dictionary = Profile.slot_face(role)
	var c: Control
	if face.is_empty():
		var tr := TextureRect.new()
		tr.texture = SSCardView.ss_art(role)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c = tr
	else:
		var av := AvatarView.new()
		av.role = role
		av.data = face
		c = av
	c.size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
