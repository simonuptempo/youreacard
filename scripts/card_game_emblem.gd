class_name CardGameEmblem
extends Control
## Small, scalable character-card mark shared by menus, tiles and card backs.
static var _textures := {}
var kind := "war_and_piece"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	draw_mark(self, Rect2(Vector2.ZERO, size), kind)

static func draw_mark(ci: CanvasItem, rect: Rect2, game: String) -> void:
	var sc := minf(rect.size.x / 180.0, rect.size.y / 150.0)
	var origin := rect.get_center() - Vector2(90, 75) * sc
	if game == "dire_straights":
		_draw_dire_straights(ci, origin, sc)
		return
	if game == "yass_queen":
		_draw_yass_queen(ci, origin, sc)
		return
	if game == "see_saw":
		ci.draw_set_transform(origin, 0, Vector2.ONE * sc)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(75, 144), Vector2(90, 116), Vector2(105, 144)]), Color("#3cb371"))
		ci.draw_line(Vector2(15, 121), Vector2(165, 104), Color("#78d9cb"), 8, true)
	for i in 2:
		var at := Vector2(57 + i * 65, 69 - i * 8)
		ci.draw_set_transform(origin + at * sc, -0.16 if i == 0 else 0.16, Vector2.ONE * sc)
		ci.draw_style_box(UI.box(Color("#fbf7ee"), 10, Color("#ffc83d"), 3), Rect2(-37, -53, 74, 106))
		var role := "boss" if i == 0 else "trickster"
		if not _textures.has(role):
			_textures[role] = load("res://art/role-%s.png" % role)
		var tex: Texture2D = _textures[role]
		if tex:
			ci.draw_texture_rect(tex, Rect2(-31, -31, 62, 62), false)
		ci.draw_string(UI.font(900), Vector2(-29, -34), "K" if i == 0 else "Q", HORIZONTAL_ALIGNMENT_LEFT, 60, 17, Color("#c8343e"))
		if game == "war_and_piece":
			# Crown and peace symbol: a legible mark even without a wordmark.
			if i == 0:
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-12, 44), Vector2(-16, 32), Vector2(-5, 37), Vector2(0, 28), Vector2(5, 37), Vector2(16, 32), Vector2(12, 44)]), Color("#c8343e"))
			else:
				ci.draw_arc(Vector2(0, 38), 10, 0, TAU, 32, Color("#278878"), 2, true)
				ci.draw_line(Vector2(0, 28), Vector2(0, 48), Color("#278878"), 2, true)
				ci.draw_line(Vector2(0, 38), Vector2(-7, 45), Color("#278878"), 2, true)
				ci.draw_line(Vector2(0, 38), Vector2(7, 45), Color("#278878"), 2, true)
	ci.draw_set_transform(Vector2.ZERO)


## Dire Straights: a straight (6-7-8-9-10) tumbling from top left to bottom right.
static func _draw_dire_straights(ci: CanvasItem, origin: Vector2, sc: float) -> void:
	var ranks := ["6", "7", "8", "9", "10"]
	var roles := ["bill5", "trickster", "illusionist", "trapper", "locksmith"]
	var reds := [false, true, false, true, false]
	for i in 5:
		var at := Vector2(30 + i * 30, 38 + i * 19)
		ci.draw_set_transform(origin + at * sc, -0.16 + i * 0.1, Vector2.ONE * sc)
		ci.draw_style_box(UI.box(Color(0, 0, 0, 0.28), 8), Rect2(-24, -32, 52, 72))
		ci.draw_style_box(UI.box(Color("#fbf7ee"), 8, Color("#ffc83d"), 3), Rect2(-27, -36, 54, 74))
		var role: String = roles[i]
		if not _textures.has(role):
			_textures[role] = Art.loot("loot5") if role == "bill5" else load("res://art/role-%s.png" % role)
		var tex: Texture2D = _textures[role]
		if tex:
			ci.draw_texture_rect(tex, Rect2(-20, -16, 40, 40), false)
		ci.draw_string(UI.font(900), Vector2(-24, -19), ranks[i], HORIZONTAL_ALIGNMENT_LEFT, 40, 16, Color("#c8343e") if reds[i] else Color("#1e2233"))
	ci.draw_set_transform(Vector2.ZERO)


## Yass Queen: the Queen of Hearts rising, lifted by two red supporters, crown above her.
static func _draw_yass_queen(ci: CanvasItem, origin: Vector2, sc: float) -> void:
	var red := Color("#c8343e")
	# Her supporters, fanned behind her and lifting her up.
	var sup := [["9", "trapper", Vector2(48, 104), -0.42], ["10", "locksmith", Vector2(132, 104), 0.42]]
	for s in sup:
		ci.draw_set_transform(origin + (s[2] as Vector2) * sc, s[3], Vector2.ONE * sc)
		ci.draw_style_box(UI.box(Color(0, 0, 0, 0.28), 8), Rect2(-22, -29, 48, 66))
		ci.draw_style_box(UI.box(Color("#fbf7ee"), 8, Color("#d9d2c0"), 2), Rect2(-25, -33, 50, 68))
		var tex := _tex(s[1])
		if tex:
			ci.draw_texture_rect(tex, Rect2(-18, -14, 36, 36), false)
		ci.draw_string(UI.font(900), Vector2(-22, -16), s[0], HORIZONTAL_ALIGNMENT_LEFT, 40, 15, red)
	# The Queen, standing tall in a gold frame.
	ci.draw_set_transform(origin + Vector2(90, 94) * sc, 0, Vector2.ONE * sc)
	ci.draw_style_box(UI.box(Color(0, 0, 0, 0.3), 10), Rect2(-31, -41, 68, 92))
	ci.draw_style_box(UI.box(Color("#fbf7ee"), 10, Color("#ffc83d"), 4), Rect2(-35, -46, 70, 96))
	var q := _tex("you")
	if q:
		ci.draw_texture_rect(q, Rect2(-28, -22, 56, 56), false)
	ci.draw_string(UI.font(900), Vector2(-30, -26), "Q", HORIZONTAL_ALIGNMENT_LEFT, 30, 19, red)
	_heart(ci, Vector2(0, 42), 5.5, red)
	# Her crown, settling onto the card.
	var crown := _tex("crown")
	if crown:
		ci.draw_set_transform(origin + Vector2(94, 27) * sc, 0.08, Vector2.ONE * sc)
		ci.draw_texture_rect(crown, Rect2(-36, -36, 72, 72), false)
	# A little sparkle.
	ci.draw_set_transform(origin, 0, Vector2.ONE * sc)
	for st in [[Vector2(30, 34), 7.0], [Vector2(152, 28), 9.0], [Vector2(160, 62), 5.0]]:
		_sparkle(ci, st[0], st[1], Color("#ffd75e"))
	ci.draw_set_transform(Vector2.ZERO)


static func _tex(role: String) -> Texture2D:
	if not _textures.has(role):
		_textures[role] = load("res://art/treasure-crown.png") if role == "crown" else load("res://art/role-%s.png" % role)
	return _textures[role]


static func _heart(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c + Vector2(-r * 0.5, -r * 0.2), r * 0.56, col)
	ci.draw_circle(c + Vector2(r * 0.5, -r * 0.2), r * 0.56, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.04, 0), c + Vector2(r * 1.04, 0), c + Vector2(0, r * 1.1)]), col)


static func _sparkle(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		var a := k * TAU / 8.0 - PI / 2
		pts.append(c + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.28))
	ci.draw_colored_polygon(pts, col)
