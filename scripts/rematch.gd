class_name Rematch
extends Panel
## "Rematch?" on an online game's results screen. Either player asks; the other gets
## "Ben wants a rematch!" with Yes / No (here if they're still on this screen, or in Your games
## and a notification if not). A yes starts a new game straight away, no code, with the loser of
## this one going first. It counts in your record against each other like any other game.

const POLL := 3.0

var game := ""        # gem_heist, war_and_piece, dire_straights, yass_queen
var game_id := ""     # the game that just finished
var _them := "them"
var _state := ""
var _busy := false
var _poll := 0.0
var _line: Label
var _buttons: Array[Button] = []


static func add_to(parent: Control, game_key: String, finished_id: String, pos: Vector2, width := 600.0) -> Rematch:
	if finished_id == "":
		return null
	var r := Rematch.new()
	r.name = "Rematch"
	r.game = game_key
	r.game_id = finished_id
	r.position = pos
	r.size = Vector2(width, 96)
	r.add_theme_stylebox_override("panel", UI.box(Color("#262c4d"), 18, Color(1, 1, 1, 0.12), 2))
	parent.add_child(r)
	return r


func _ready() -> void:
	_line = UI.label("", Vector2(16, 6), Vector2(size.x - 32, 34), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_line.name = "RematchText"
	_line.add_theme_font_override("font", UI.font(800))
	add_child(_line)
	_show("none")
	_refresh()


func _process(delta: float) -> void:
	_poll += delta
	if _poll >= POLL and not _busy:
		_poll = 0.0
		_refresh()


func _call(action: String, payload: Dictionary) -> Dictionary:
	match game:
		"war_and_piece": return await WarOnline.call_fn(Online, action, payload)
		"dire_straights": return await DSOnline.call_fn(Online, action, payload)
		"yass_queen": return await YQOnline.call_fn(Online, action, payload)
	return await Online.call_fn(action, payload)


func _refresh() -> void:
	_busy = true
	var r := await _call("rematch_status", {"game_id": game_id})
	_busy = false
	if not is_inside_tree() or not r["ok"]:
		return
	_apply(r["data"])


func _apply(d: Dictionary) -> void:
	var name_changed := str(d.get("name", _them)) != _them
	_them = str(d.get("name", _them))
	var st := str(d.get("status", "none"))
	if st == "accepted" and d.get("game_id") != null:
		_open(str(d["game_id"]))
		return
	if st != _state or name_changed:
		_show(st)


## One row of text and the buttons that go with it.
func _show(st: String) -> void:
	_state = st
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	match st:
		"asked_by_me", "starting":
			_line.text = "Asked %s for a rematch…" % _them if st == "asked_by_me" else "Starting the rematch…"
			if st == "asked_by_me":
				_button("Take it back", Color("#3a4166"), UI.TEXT, _cancel)
		"asked_by_them":
			_line.text = "%s wants a rematch!" % _them
			_button("Yes", Color("#3cb97a"), Color("#10231a"), _answer.bind(true))
			_button("No", Color("#3a4166"), UI.TEXT, _answer.bind(false))
		"declined":
			_line.text = "%s said not now." % _them
			_button("Ask again", UI.ACCENT, Color("#1b2038"), _ask)
		_:
			_line.text = "Play %s again?" % _them
			_button("Rematch?", UI.ACCENT, Color("#1b2038"), _ask)
	var w := 200.0
	var gap := 16.0
	var x := (size.x - (_buttons.size() * w + (_buttons.size() - 1) * gap)) / 2.0
	for b in _buttons:
		b.position = Vector2(x, 42)
		x += w + gap


func _button(text: String, color: Color, font: Color, cb: Callable) -> void:
	var b := UI.button(text, Vector2.ZERO, Vector2(200, 46), color, 21)
	b.name = "Rematch" + text.replace(" ", "").replace("?", "")
	b.add_theme_color_override("font_color", font)
	b.pressed.connect(cb)
	add_child(b)
	_buttons.append(b)


func _act(action: String, payload: Dictionary) -> void:
	_busy = true
	for b in _buttons:
		b.disabled = true
	payload["game_id"] = game_id
	var r := await _call(action, payload)
	_busy = false
	if not is_inside_tree():
		return
	if not r["ok"]:
		_line.text = str(r["error"])
		for b in _buttons:
			b.disabled = false
		return
	_apply(r["data"])
	_refresh()


func _ask() -> void:
	_act("rematch", {})


func _answer(yes: bool) -> void:
	_act("rematch_answer", {"accept": yes})


func _cancel() -> void:
	_act("rematch_cancel", {})


## The new game: off to its table (this scene again, with the new game).
func _open(id: String) -> void:
	set_process(false)
	match game:
		"war_and_piece": WarOnline.game_id = id
		"dire_straights": DSOnline.game_id = id
		"yass_queen": YQOnline.game_id = id
		_: Online.game_id = id
	get_tree().change_scene_to_file(Push.GAMES[game][1])
