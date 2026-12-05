extends Node
## Renders 640x200 ad banners (320x100 on screen, 2x for Retina) from the app's own art.
## Run: godot --path . --resolution 720x1280 res://tools/ads/render_ads.tscn  (writes to $ADS_OUT or /tmp/ads)

const W := 640
const H := 200
var out := ""


func _ready() -> void:
	out = OS.get_environment("ADS_OUT")
	if out == "":
		out = "/tmp/ads"
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().process_frame
	await _shoot("brand", _brand)
	await _shoot("face", _face)
	await _shoot("five_games", _games)
	await _shoot("yass_queen", _yass)
	await _animated()
	print("ADS OK")
	get_tree().quit()


# ------------------------------------------------------------------ helpers

func _vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = Vector2(W, H)
	vp.add_child(bg)
	return vp


func _shoot(name: String, build: Callable) -> void:
	var vp := _vp()
	build.call(vp)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	vp.queue_free()
	await get_tree().process_frame


func _card(parent: Node, rank: int, suit: String, pos: Vector2, rot := 0.0, sz := Vector2(100, 143)) -> Control:
	var c := YQCardView.new()
	c.size = sz
	c.position = pos
	c.pivot_offset = sz / 2
	c.rotation_degrees = rot
	parent.add_child(c)
	c.setup({"id": rank * 10 + suit.length(), "rank": rank, "suit": suit})
	return c


func _text(parent: Node, t: String, pos: Vector2, sz: Vector2, px: int, col: Color, weight := 900, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UI.label(t, pos, sz, px, col, align)
	l.add_theme_font_override("font", UI.font(weight))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _cta(parent: Node, t: String, pos: Vector2, w := 168.0) -> Control:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.ACCENT, 24))
	p.position = pos
	p.size = Vector2(w, 42)
	parent.add_child(p)
	var l := _text(p, t, Vector2.ZERO, p.size, 24, Color("#1b2038"), 900, HORIZONTAL_ALIGNMENT_CENTER)
	return p


## A soft glow behind the cards so they lift off the navy.
func _glow(parent: Node, rect: Rect2, col := Color("#2f3866")) -> void:
	var g := Panel.new()
	g.add_theme_stylebox_override("panel", UI.box(col, int(rect.size.y / 2)))
	g.position = rect.position
	g.size = rect.size
	parent.add_child(g)


# ------------------------------------------------------------------ the banners

const BRAND_FAN := [[11, "S", Vector2(334, 34), -10.0], [12, "D", Vector2(402, 26), -3.0], [13, "C", Vector2(468, 26), 3.0], [14, "H", Vector2(522, 34), 10.0]]


## Logo, "You star in every game", and the four face-card characters.
func _brand(vp: Node) -> void:
	vp.add_child(Art.logo(Vector2(16, 12), Vector2(250, 96)))
	_text(vp, "You star in every game.", Vector2(24, 108), Vector2(300, 32), 23, UI.TEXT, 800)
	_cta(vp, "Play now ›", Vector2(26, 146), 160)

	for s in BRAND_FAN:
		_card(vp, s[0], s[1], s[2], s[3])


## Your face on the cards: the empty "This could be you!" queen front and center.
func _face(vp: Node) -> void:
	_text(vp, "Put your face", Vector2(22, 14), Vector2(340, 46), 38, UI.ACCENT)
	_text(vp, "on the cards.", Vector2(22, 54), Vector2(340, 46), 38, UI.ACCENT)
	_text(vp, "Friends, family, even pets.", Vector2(24, 100), Vector2(340, 34), 22, UI.TEXT, 700)
	_cta(vp, "Make yours ›", Vector2(26, 146), 180)

	_card(vp, 11, "S", Vector2(388, 40), -10)
	_card(vp, 13, "C", Vector2(516, 40), 10)
	var me := _card(vp, 12, "H", Vector2(446, 14), 0, Vector2(120, 172))
	me.z_index = 1


## One app, five games: each game's emblem in a row.
func _games(vp: Node) -> void:
	vp.add_child(Art.logo(Vector2(14, 6), Vector2(200, 84)))
	_text(vp, "5 card games.", Vector2(226, 14), Vector2(400, 40), 34, UI.ACCENT)
	_text(vp, "Play friends or the computer.", Vector2(228, 52), Vector2(400, 32), 22, UI.TEXT, 700)
	var kinds := ["gem_heist", "war_and_piece", "dire_straights", "yass_queen", "see_saw"]
	for i in kinds.size():
		var tile := Panel.new()
		tile.add_theme_stylebox_override("panel", UI.box(Color("#2b3358"), 16, UI.ACCENT, 2))
		tile.position = Vector2(16 + i * 123, 98)
		tile.size = Vector2(114, 88)
		vp.add_child(tile)
		var art := preload("res://scripts/home.gd").GameArt.new()
		art.kind = kinds[i]
		art.position = Vector2(6, 4)
		art.size = Vector2(100, 80)
		tile.add_child(art)


## Yass Queen: the three crowned queens and you.
func _yass(vp: Node) -> void:
	var mark := Control.new()
	mark.size = Vector2(96, 80)
	mark.position = Vector2(16, 14)
	mark.draw.connect(func(): CardGameEmblem.draw_mark(mark, Rect2(Vector2.ZERO, mark.size), "yass_queen"))
	vp.add_child(mark)
	_text(vp, "Yass Queen", Vector2(112, 22), Vector2(240, 52), 38, UI.ACCENT)
	_text(vp, "Win her over.", Vector2(22, 100), Vector2(320, 34), 24, UI.TEXT, 800)
	_cta(vp, "Play now ›", Vector2(26, 146), 160)

	_card(vp, 12, "S", Vector2(370, 34), -10)
	_card(vp, 12, "D", Vector2(430, 26), -3)
	_card(vp, 12, "C", Vector2(490, 26), 3)
	_card(vp, 12, "H", Vector2(522, 34), 10).z_index = 1


# ------------------------------------------------------------------ animated

## The brand banner, dealt in: four face-down cards slide in and flip one by one, then the
## headline and button appear. Frames go to out/anim/; ffmpeg makes the GIF.
func _animated() -> void:
	var dir := out + "/anim"
	DirAccess.make_dir_recursive_absolute(dir)
	var vp := _vp()
	var logo := Art.logo(Vector2(16, 12), Vector2(250, 96))
	vp.add_child(logo)
	var tag := _text(vp, "You star in every game.", Vector2(24, 108), Vector2(300, 32), 23, UI.TEXT, 800)
	var cta := _cta(vp, "Play now ›", Vector2(26, 146), 160)

	var spots := BRAND_FAN
	var cards := []
	for s in spots:
		var c := _card(vp, s[0], s[1], s[2], s[3])
		cards.append(c)
	const FPS := 15
	var total := 54      # 3.6 s, then the GIF loops
	for f in total:
		var t := float(f) / FPS
		logo.modulate.a = clampf(t / 0.4, 0, 1)
		tag.modulate.a = clampf((t - 2.0) / 0.3, 0, 1)
		cta.modulate.a = clampf((t - 2.3) / 0.3, 0, 1)
		var pulse := 1.0 + 0.06 * sin(clampf(t - 2.8, 0, 10) * TAU / 0.8) * float(t > 2.8)
		cta.pivot_offset = cta.size / 2
		cta.scale = Vector2(pulse, pulse)
		for i in cards.size():
			var c: YQCardView = cards[i]
			var start := 0.2 + i * 0.3            # each card slides in...
			var k := clampf((t - start) / 0.35, 0, 1)
			k = 1.0 - pow(1.0 - k, 3)
			var home: Vector2 = spots[i][2]
			c.position = home.lerp(Vector2(700, home.y), 1.0 - k)
			var flip := clampf((t - start - 0.45) / 0.3, 0, 1)   # ...then flips face up
			c.face_down = flip < 0.5
			c.scale = Vector2(absf(cos(flip * PI)) if flip > 0 and flip < 1 else 1.0, 1.0)
			c.visible = t >= start
			c.queue_redraw()
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/f%03d.png" % [dir, f])
	vp.queue_free()
