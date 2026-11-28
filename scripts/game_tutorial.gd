class_name GameTutorial
extends Control
## Player-paced "How to Play" for the You're a Card games, laid out like Gem Heist's:
## numbered steps, a progress bar, a heading, and an animated scene for each step that
## holds until Next. Replay restarts the current step's animation.
##
## A game's tutorial extends this, fills in the fields below in _init, and builds each
## step's scene in _build_step(i), adding nodes to `stage` (720 x 850, at y 300).

static var start_at := 0      # open on this step (e.g. back from My Cards)

var accent := Color("#d9b77b")
var game_name := ""           # "War and Piece"
var steps: Array = []         # [[title, subtitle], ...]
var bg_color := UI.BG
var panel_color := Color("#303956")
var menu_scene := ""          # where Close (and Done) go
var play_scene := ""          # the last step's Play button starts a game here

var stage: Control
var _step := 0
var _title: Label
var _sub: Label
var _count: Label
var _progress: Panel
var _back: Button
var _next: Button
var _play: Button
var _animations: Array[Tween] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var felt := Art.table_bg()
	felt.modulate = Color(0.3,0.35,0.38,0.25)
	add_child(felt)
	add_child(UI.panel(Vector2(0,0),Vector2(720,140),Color(0.04,0.07,0.1,0.6),0))
	add_child(UI.panel(Vector2(0,1150),Vector2(720,130),Color("#111e28"),0))
	add_child(UI.panel(Vector2(30,1150),Vector2(660,1),Color("#43505a"),0))
	add_child(UI.label(game_name, Vector2(30, 24), Vector2(460, 40), 27, UI.TEXT))
	var replay := Button.new()
	replay.name = "Replay"
	replay.position = Vector2(500, 20)
	replay.size = Vector2(62, 54)
	replay.tooltip_text = "Replay animation"
	replay.add_theme_stylebox_override("normal", UI.box(panel_color, 14))
	replay.add_theme_stylebox_override("hover", UI.box(panel_color.lightened(0.1), 14))
	replay.add_theme_stylebox_override("pressed", UI.box(panel_color.darkened(0.1), 14))
	replay.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := Icon.make("replay", Vector2(13, 9), Vector2(36, 36))
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	replay.add_child(ic)
	replay.pressed.connect(func(): show_step(_step))
	add_child(replay)
	var close := UI.button("Close", Vector2(574, 20), Vector2(116, 54), panel_color, 22)
	close.name = "Close"
	close.pressed.connect(_exit)
	add_child(close)
	_count = UI.label("", Vector2(30, 76), Vector2(400, 36), 20, UI.MUTED)
	add_child(_count)
	add_child(UI.panel(Vector2(30, 126), Vector2(660, 3), panel_color, 3))
	_progress = UI.panel(Vector2(30, 126), Vector2(1, 3), accent, 3)
	add_child(_progress)
	_title = UI.label("", Vector2(30, 150), Vector2(660, 76), 38, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_title.add_theme_font_override("font", UI.font(700))
	_sub = UI.label("", Vector2(40, 222), Vector2(640, 70), 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_sub.add_theme_font_override("font",UI.font(500))
	add_child(_sub)
	stage = Control.new()
	stage.name = "Stage"
	stage.position = Vector2(0, 300)
	stage.size = Vector2(720, 850)
	stage.clip_contents = true
	add_child(stage)
	_back = UI.button("Back", Vector2(44, 1170), Vector2(200, 76), panel_color, 26)
	_back.name = "BackStep"
	_back.pressed.connect(func(): show_step(_step - 1))
	add_child(_back)
	_next = UI.button("Next", Vector2(264, 1170), Vector2(412, 76), UI.ACCENT, 28)
	_next.name = "Next"
	_next.add_theme_color_override("font_color", Color("#1b2038"))
	_next.pressed.connect(_advance)
	add_child(_next)
	_play = UI.button("Play", Vector2(260, 1170), Vector2(200, 76), UI.ACCENT, 26)
	_play.name = "Play"
	_play.add_theme_color_override("font_color", Color("#1b2038"))
	_play.pressed.connect(func():
		_stop()
		get_tree().change_scene_to_file(play_scene))
	add_child(_play)
	for button in [_back,_next,_play,close]:
		var primary: bool=button in [_next,_play]
		button.add_theme_stylebox_override("normal",UI.box(accent if primary else Color("#263742"),10))
		button.add_theme_stylebox_override("hover",UI.box(accent.lightened(.08) if primary else Color("#354954"),10))
		button.add_theme_stylebox_override("pressed",UI.box(accent.darkened(.1) if primary else Color("#1c2b35"),10))
	show_step(start_at)
	start_at = 0


func step_index() -> int:
	return _step


func show_step(index: int) -> void:
	_step = clampi(index, 0, steps.size() - 1)
	_stop()
	for c in stage.get_children():
		stage.remove_child(c)
		c.queue_free()
	_title.text = str(steps[_step][0]).capitalize()
	_sub.text = steps[_step][1]
	_title.add_theme_font_size_override("font_size", 32 if _title.text.length() > 24 else 38)
	_count.text = "HOW TO PLAY  /  %02d OF %02d" % [_step + 1, steps.size()]
	_progress.size.x = 660.0 * float(_step + 1) / steps.size()
	_back.disabled = _step == 0
	var last := _step == steps.size() - 1
	_play.visible = last and play_scene != ""
	_next.position.x = 476 if _play.visible else 264
	_next.size.x = 200 if _play.visible else 412
	_next.text = "Done" if last else "Next"
	pop(_title)
	pop(_sub, 0.15)
	var surface := UI.panel(Vector2(12,0),Vector2(696,846),Color(0.03,0.065,0.09,0.5),20)
	surface.add_theme_stylebox_override("panel",UI.box(Color(0.03,0.065,0.09,0.5),20,Color(accent,0.22),1))
	surface.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(surface)
	_build_step(_step)


## Override: build step i's scene in `stage`.
func _build_step(_i: int) -> void:
	pass


func _advance() -> void:
	if _step == steps.size() - 1:
		_exit()
	else:
		show_step(_step + 1)


func _exit() -> void:
	_stop()
	get_tree().change_scene_to_file(menu_scene)


func _stop() -> void:
	for tw in _animations:
		if tw.is_valid():
			tw.kill()
	_animations.clear()


func _exit_tree() -> void:
	_stop()


# ------------------------------------------------------------------ helpers for the steps

func tween() -> Tween:
	var tw := create_tween()
	_animations.append(tw)
	return tw


## Fade and grow a node in after `delay`.
func pop(node: Control, delay := 0.0) -> Control:
	node.pivot_offset = node.size / 2.0
	node.scale = Vector2(0.97, 0.97)
	node.modulate.a = 0.0
	var tw := tween()
	tw.tween_interval(delay)
	tw.tween_property(node, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "modulate:a", 1.0, 0.25)
	return node


## Slide a node to `to` after `delay`.
func move(node: Control, to: Vector2, delay := 0.5, dur := 0.6) -> Tween:
	var tw := tween()
	tw.tween_interval(delay)
	tw.tween_property(node, "position", to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	return tw


## Turn a card view over after `delay` (face up, or face down with down = true).
func flip(view: Control, c: Dictionary, delay := 0.5, down := false) -> void:
	view.pivot_offset = view.size / 2.0
	var tw := tween()
	tw.tween_interval(delay)
	tw.tween_property(view, "scale:x", 0.0, 0.14)
	tw.tween_callback(func(): view.setup(c, down))
	tw.tween_property(view, "scale:x", 1.0, 0.14)


func fade_in(node: CanvasItem, delay := 0.0, dur := 0.25) -> void:
	node.modulate.a = 0.0
	var tw := tween()
	tw.tween_interval(delay)
	tw.tween_property(node, "modulate:a", 1.0, dur)


func label(text: String, pos: Vector2, sz: Vector2, fs := 24, color := UI.TEXT, align := HORIZONTAL_ALIGNMENT_CENTER, parent: Node = null) -> Label:
	var l := UI.label(text, pos, sz, fs, color, align)
	l.add_theme_font_override("font",UI.font(500))
	(parent if parent else stage).add_child(l)
	if parent==null and sz.x>=560 and sz.y>=70 and pos.y>=290:
		var note:=UI.panel(Vector2(-8,-8),sz+Vector2(16,16),Color(0.12,0.18,0.22,0.82),10)
		note.show_behind_parent=true
		note.mouse_filter=Control.MOUSE_FILTER_IGNORE
		l.add_child(note)
	return l


func bold(text: String, pos: Vector2, sz: Vector2, fs := 26, color := UI.ACCENT, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := label(text, pos, sz, fs, color, align)
	l.add_theme_font_override("font", UI.font(700))
	return l


func box(pos: Vector2, sz: Vector2, color := Color(0, 0, 0, 0)) -> Panel:
	var p := UI.panel(pos, sz, panel_color if color.a == 0 else color.darkened(0.3), 12)
	stage.add_child(p)
	return p


## A card view of the given class (WarCardView, SSCardView, DSCardView, YQCardView).
func card(view_class, c: Dictionary, pos: Vector2, sz: Vector2, down := false) -> Control:
	var v = view_class.new()
	v.position = pos
	v.size = sz
	stage.add_child(v)
	v.setup(c, down)
	var shadow:=UI.panel(Vector2(3,7),sz,Color(0,0,0,0.3),8)
	shadow.show_behind_parent=true
	shadow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	v.add_child(shadow)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func c(rank: int, suit: String) -> Dictionary:
	return {"id": rank * 10 + "SHDC".find(suit), "rank": rank, "suit": suit}


## A colored bar with text (a straight's points, a meter, a tag).
func bar(text: String, pos: Vector2, sz: Vector2, color: Color, text_color := Color.WHITE, fs := 20) -> Panel:
	var p := UI.panel(pos, sz, color.darkened(0.65), 8)
	p.add_theme_stylebox_override("panel",UI.box(color.darkened(0.65),8,Color(color,0.7),1))
	stage.add_child(p)
	var l := UI.label(text, Vector2.ZERO, sz, fs, Color("#f0e9dd") if text_color.get_luminance()<0.3 else text_color, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", UI.font(700))
	p.add_child(l)
	return p


## The personalize step: a big card, a line, and a button into My Cards (back to this step).
func personalize(view_class, c: Dictionary, slot: String, game_id: String, line: String, tutorial_scene: String) -> void:
	var v := card(view_class, c, Vector2(220, 20), Vector2(280, 392))
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v.tapped.connect(func(_x): _edit(slot, game_id, tutorial_scene))
	pop(v)
	pop(label(line, Vector2(40, 440), Vector2(640, 100), 26), 0.3)
	var b := UI.button("Personalize my cards", Vector2(160, 560), Vector2(400, 70), UI.ACCENT, 26)
	b.name = "Personalize"
	b.add_theme_color_override("font_color", Color("#1b2038"))
	b.pressed.connect(func(): _edit(slot, game_id, tutorial_scene))
	stage.add_child(b)
	pop(b, 0.5)
	v.pivot_offset = v.size / 2.0
	var pulse := tween().set_loops()
	pulse.tween_interval(1.4)
	pulse.tween_property(v, "scale", Vector2(1.04, 1.04), 0.35).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(v, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)


func _edit(slot: String, game_id: String, tutorial_scene: String) -> void:
	_stop()
	GameTutorial.start_at = _step
	Profile.edit_slot = slot
	Profile.voice_game = game_id
	Profile.creator_return = tutorial_scene
	Profile.go("my_cards")


class Route extends Control:
	var points := PackedVector2Array()
	var ink := Color("#8aa7ac")
	func _draw() -> void:
		if points.size()<2: return
		draw_polyline(points,ink,2.0,true)
		var end:=points[-1]
		var direction: Vector2=(end-points[-2]).normalized()
		var normal:=Vector2(-direction.y,direction.x)
		draw_colored_polygon(PackedVector2Array([end,end-direction*12+normal*6,end-direction*12-normal*6]),ink)

func route(points: PackedVector2Array) -> void:
	var line:=Route.new()
	line.points=points
	line.ink=Color(accent,0.6)
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(line)
