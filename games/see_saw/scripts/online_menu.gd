extends Control
## Challenge a Friend: sign in, make a challenge code (or enter a friend's), play the run,
## and see who did better. Both players get the same cards, places and questions; the
## server replays each run to check the score. Sign-in screens adapted from War and Piece
## (the same accounts, the shared Online autoload); See Saw's own server function (SSOnline).

const POLL := 3.0

var _body: Control
var _status: Label
var _flow := 0          # bumps whenever the screen changes, so old polling loops stop
var _overlay: Control
var _f_email: LineEdit
var _f_pw: LineEdit
var _f_first: LineEdit
var _f_code: LineEdit
var _signup := false
var _code := ""


func _ready() -> void:
	theme = UI.make_theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# The shared age screen comes first (asked once for all the games).
	if not AgeGate.known():
		AgeGate.require(self, "Online challenges", func(): get_tree().reload_current_scene(), func(): get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn"), true)
		return
	var back := Button.new()
	back.position = Vector2(20, 24)
	back.size = Vector2(68, 68)
	back.add_theme_stylebox_override("normal", UI.box(Color("#2f3866"), 34))
	back.add_theme_stylebox_override("hover", UI.box(Color("#3a4580"), 34))
	back.pressed.connect(_back)
	back.add_child(Icon.make("back", Vector2(16, 16), Vector2(36, 36)))
	add_child(back)
	add_child(UI.label("Challenge a Friend", Vector2(0, 30), Vector2(720, 56), 40, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	_body = Control.new()
	_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE  # don't cover the back arrow
	add_child(_body)
	_status = UI.label("", Vector2(40, 1190), Vector2(640, 70), 20, Color("#ff9f8f"), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_status)
	if SSPlay.submit_code != "" and Online.signed_in():
		_send_run(SSPlay.submit_code)
	elif Online.signed_in():
		_show_home()
	else:
		_show_signin()


func _back() -> void:
	_flow += 1
	Online.cancel_sign_in()
	get_tree().change_scene_to_file("res://games/see_saw/scenes/main.tscn")


# ------------------------------------------------------------------ helpers

func _reset() -> int:
	_flow += 1
	_close_overlay()
	for c in _body.get_children():
		c.queue_free()
	_status.text = ""
	return _flow


func _add(n: Control) -> Control:
	_body.add_child(n)
	return n


func _text(t: String, y: float, fs := 24, color := UI.TEXT, h := 40.0) -> Label:
	return _add(UI.label(t, Vector2(50, y), Vector2(620, h), fs, color, HORIZONTAL_ALIGNMENT_CENTER))


func _button(t: String, y: float, color: Color, cb: Callable, h := 80.0, fs := 28, font_color := Color.WHITE) -> Button:
	var b := UI.button(t, Vector2(110, y), Vector2(500, h), color, fs)
	b.add_theme_color_override("font_color", font_color)
	b.add_theme_color_override("font_hover_color", font_color)
	b.pressed.connect(cb)
	_add(b)
	return b


func _field(placeholder: String, y: float, secret := false, value := "") -> LineEdit:
	var e := LineEdit.new()
	e.position = Vector2(110, y)
	e.size = Vector2(500, 70)
	e.placeholder_text = placeholder
	e.text = value
	e.secret = secret
	e.add_theme_font_size_override("font_size", 28)
	e.add_theme_stylebox_override("normal", UI.box(Color("#f4f1ea"), 12))
	e.add_theme_stylebox_override("focus", UI.box(Color("#ffffff"), 12, UI.ACCENT, 3))
	e.add_theme_color_override("font_color", Color("#1b2038"))
	e.add_theme_color_override("font_placeholder_color", Color("#8a8fa8"))
	_add(e)
	return e


func _busy(on: bool, text := "") -> void:
	for c in _body.get_children():
		if c is Button:
			c.disabled = on
	if text != "":
		_status.add_theme_color_override("font_color", UI.MUTED)
		_status.text = text


func _error(t: String) -> void:
	_busy(false)
	_status.add_theme_color_override("font_color", Color("#ff9f8f"))
	_status.text = t


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _close_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


# ------------------------------------------------------------------ sign in

func _show_signin() -> void:
	if AgeGate.kid():
		_show_kid_signin()
		return
	_reset()
	_text("Challenge friends and family: you each play the same cards, then see who did better.", 120, 24, UI.TEXT, 70)
	_text("Opponents see your first name. Your photos and voice recordings stay on this phone. Already play Gem Heist or War and Piece? Use the same sign-in.", 176, 20, UI.MUTED, 60)
	_button("Continue with Apple", 270, Color("#000000"), _oauth.bind("apple"))
	_button("Continue with Google", 366, Color("#ffffff"), _oauth.bind("google"), 80, 28, Color("#1f1f1f"))
	_button("Continue with Facebook", 462, Color("#1877f2"), _oauth.bind("facebook"))
	_button("Use email", 558, Color("#3a4166"), _show_email.bind(false))
	_add(UI.panel(Vector2(110, 676), Vector2(500, 2), Color("#3a4166"), 1))
	_text("Got a challenge code from a friend?", 700, 24)
	_button("Join a challenge", 750, UI.ACCENT, _show_join, 80, 28, Color("#1b2038"))
	_text("No account needed to take a friend's challenge.", 840, 18, UI.MUTED)


# ------------------------------------------------------------------ under 13

## The nickname this phone plays under (picked once, can be re-rolled before signing in).
func _kid_nickname() -> String:
	if not Nicknames.valid(Profile.nickname):
		Profile.nickname = Nicknames.random()
		Profile.save_profile()
	return Profile.nickname


func _show_kid_signin() -> void:
	_reset()
	_text("Play with friends and family", 130, 30, UI.ACCENT)
	_text("You'll play online with a nickname. Your name, photos and voice stay on this phone.", 180, 20, UI.MUTED, 60)
	_text("Your nickname", 286, 22, UI.MUTED)
	var nick := _text(_kid_nickname(), 322, 44, UI.TEXT, 64)
	nick.add_theme_font_override("font", UI.font(900))
	_button("New nickname", 404, Color("#3a4166"), func():
		Profile.nickname = Nicknames.random()
		Profile.save_profile()
		nick.text = Profile.nickname, 64, 22)
	_button("Start playing", 520, UI.ACCENT, _kid_start, 84, 30, Color("#1b2038"))
	_add(UI.panel(Vector2(110, 650), Vector2(500, 2), Color("#3a4166"), 1))
	_text("Got a challenge code from a friend?", 674, 24)
	_button("Join a challenge", 724, Color("#4c8dff"), _show_join, 80, 28)
	_text("You can play friends who share a code with you. There's no chat.", 820, 18, UI.MUTED, 60)


func _kid_start() -> void:
	_busy(true, "Getting ready…")
	var err := await Online.sign_in_guest(_kid_nickname())
	if err != "":
		_error(err)
		return
	_show_home()


func _oauth(provider: String) -> void:
	var flow := _reset()
	_text("Finish signing in in your browser,", 300, 28)
	_text("then come back here.", 344, 28)
	_button("Cancel", 460, Color("#3a4166"), _cancel_oauth)
	var err := await Online.sign_in_with(provider)
	if flow != _flow:
		return
	if err == "":
		_show_home()
	elif err != "CANCELLED":
		_show_signin()
		_error(err)


func _cancel_oauth() -> void:
	Online.cancel_sign_in()
	_show_signin()


func _show_email(signup: bool) -> void:
	_reset()
	_text("Create your account" if signup else "Sign in with email", 140, 30, UI.ACCENT)
	_signup = signup
	var y := 210.0
	_f_first = null
	if signup:
		_f_first = _field("First name", y, false, Profile.display_name)
		_f_first.max_length = 16
		y += 90
	_f_email = _field("Email", y)
	_f_email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	_f_pw = _field("Password (6+ characters)", y + 90, true)
	_button("Create account" if signup else "Sign in", y + 200, UI.ACCENT, _submit_email, 80, 28, Color("#1b2038"))
	_button("I'm new: create an account" if not signup else "I already have an account", y + 300, Color("#3a4166"), _show_email.bind(not signup), 70, 22)
	_button("Back", y + 390, Color("#2f3866"), _show_signin, 70, 22)


func _submit_email() -> void:
	_busy(true, "One moment…")
	var err := ""
	if _signup:
		err = await Online.sign_up_email(_f_email.text, _f_pw.text, _f_first.text)
	else:
		err = await Online.sign_in_email(_f_email.text, _f_pw.text)
	if err == "CONFIRM":
		_show_email(false)
		_status.add_theme_color_override("font_color", UI.MUTED)
		_status.text = "Check your email and tap the link, then sign in here."
	elif err != "":
		_error(err)
	else:
		_show_home()


# ------------------------------------------------------------------ home

func _show_home() -> void:
	var flow := _reset()
	await Online.refresh_profile()
	if flow != _flow:
		return
	if Online.signed_in() and not Online.kid_session_ok():
		await Online.sign_out()
		if flow != _flow:
			return
	if not Online.signed_in():
		_show_signin()
		return
	if Online.name_or("") == "" and Profile.display_name != "" and not AgeGate.kid():
		await Online.set_display_name(Profile.display_name)
	_text("Hi, %s!" % Online.name_or("there"), 110, 32, UI.TEXT, 48)
	_button("Challenge a friend", 180, UI.ACCENT, _show_create, 84, 30, Color("#1b2038"))
	_button("Join with a code", 280, Color("#4c8dff"), _show_join, 76)
	_text("You each play the same cards, places and questions. Highest score wins.", 370, 20, UI.MUTED, 60)
	_text("YOUR CHALLENGES", 450, 20, UI.MUTED, 30)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	var scroll := ScrollContainer.new()
	UI.touch_scroll(scroll)
	scroll.position = Vector2(60, 488)
	scroll.size = Vector2(600, 600)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.custom_minimum_size = Vector2(600, 0)
	scroll.add_child(list)
	_add(scroll)
	var loading := UI.label("Loading…", Vector2.ZERO, Vector2(600, 40), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	list.add_child(loading)
	if Online.is_guest() and not AgeGate.kid():
		_text("Playing as a guest. Sign in later to keep your challenges.", 1100, 18, UI.MUTED, 60)
	var r := await SSOnline.call_fn(Online, "my_challenges")
	if flow != _flow:
		return
	loading.queue_free()
	if not r["ok"]:
		_error(r["error"])
		return
	var items: Array = r["data"].get("challenges", [])
	if items.is_empty():
		list.add_child(UI.label("No challenges yet. Challenge a friend!", Vector2.ZERO, Vector2(600, 60), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	for ch in items:
		var who: String = str(ch["opponent"]) if ch["opponent"] != null else "Waiting for a friend"
		var color := Color("#2f3866")
		if not ch["me"]["done"]:
			color = Color("#4a3d14")    # your turn to play
		var b := UI.button("%s   ·   %s" % [who, _status_line(ch)], Vector2.ZERO, Vector2(600, 72), color, 23)
		b.custom_minimum_size = Vector2(600, 72)
		b.pressed.connect(_show_challenge.bind(str(ch["code"])))
		list.add_child(b)


## One line for a challenge in the list.
func _status_line(ch: Dictionary) -> String:
	if ch["result"] == "won": return "You won!"
	if ch["result"] == "lost": return "They won"
	if ch["result"] == "tie": return "A tie!"
	if not ch["me"]["done"]:
		return "Your turn to play" if not ch["me"]["started"] else "Finish your run"
	return "Waiting for them to play"


func _name_value() -> String:
	if AgeGate.kid():
		return Online.name_or(_kid_nickname()) if Online.signed_in() else _kid_nickname()
	return Online.name_or(Profile.display_name)


func _name_field(y: float) -> void:
	if AgeGate.kid():
		# Under 13: a nickname from our list, never typed.
		_f_first = _field("Nickname", y, false, _name_value())
		_f_first.editable = false
	else:
		_f_first = _field("Your first name", y, false, _name_value())
		_f_first.max_length = 16


# ------------------------------------------------------------------ make a challenge

func _show_create() -> void:
	if _name_value().strip_edges() == "":
		_reset()
		_text("Challenge a friend", 130, 32, UI.ACCENT)
		_text("What name should your friend see?", 200, 22, UI.MUTED)
		_name_field(250)
		_button("Make my challenge", 360, UI.ACCENT, func():
			if _f_first.text.strip_edges() == "":
				_error("Please enter your first name.")
				return
			await Online.set_display_name(_f_first.text.strip_edges())
			_create(_f_first.text.strip_edges()), 80, 28, Color("#1b2038"))
		_button("Back", 460, Color("#3a4166"), _show_home, 70, 22)
		return
	_create(_name_value())


func _create(name: String) -> void:
	var flow := _reset()
	_text("Challenge a friend", 130, 32, UI.ACCENT)
	_busy(true, "Making your code…")
	var r := await SSOnline.call_fn(Online, "create_challenge", {"name": name})
	if flow != _flow:
		return
	if not r["ok"]:
		_show_home()
		_error(r["error"])
		return
	_show_challenge(str(r["data"]["code"]), r["data"])


func _copy_code() -> void:
	DisplayServer.clipboard_set("Can you beat me at See Saw? Open You're a Card, tap See Saw, then Challenge, then Join with a code, and enter %s" % _code)
	_status.add_theme_color_override("font_color", UI.MUTED)
	_status.text = "Copied. Paste it into a text to your friend."


# ------------------------------------------------------------------ one challenge

func _show_challenge(code: String, data: Dictionary = {}) -> void:
	var flow := _reset()
	_code = code
	if data.is_empty():
		_busy(true, "Loading…")
		var r := await SSOnline.call_fn(Online, "challenge", {"code": code})
		if flow != _flow:
			return
		if not r["ok"]:
			_show_home()
			_error(r["error"])
			return
		_busy(false)
		_status.text = ""
		data = r["data"]
	var me: Dictionary = data["me"]
	var them: Dictionary = data["them"]
	var who: String = str(data["opponent"]) if data["opponent"] != null else ""
	_text("Challenge code", 110, 22, UI.MUTED)
	var big := _text(" ".join(code.split("")), 140, 64, UI.ACCENT, 84)
	big.add_theme_constant_override("outline_size", 0)
	var y := 240.0
	if who == "":
		_button("Copy code to send", y, Color("#4c8dff"), _copy_code, 70, 24)
		_text("Tell your friend: open See Saw, tap Challenge, then Join with a code.", y + 82, 21, UI.TEXT, 60)
		y += 160
	else:
		_text("vs %s" % who, y, 34, UI.TEXT, 50)
		y += 70
	# The result, once you've both played.
	if data["result"] != null:
		var banner: String = {"won": "You won!", "lost": "%s won!" % who, "tie": "It's a tie!"}[data["result"]]
		var col := Color("#3fb56b") if data["result"] == "won" else (UI.ACCENT if data["result"] == "tie" else Color("#ff9f8f"))
		var head := _text(banner, y, 52, col, 70)
		head.add_theme_font_override("font", UI.font(900))
		y += 90
	_add(UI.panel(Vector2(60, y), Vector2(600, 300), UI.PANEL, 20))
	_score_row("You", me, y + 30)
	_score_row(who if who != "" else "Your friend", them, y + 160, me["done"])
	y += 330
	if not me["done"]:
		var resuming: bool = not SSPlay.saved_moves(code).is_empty() or me["started"]
		_button("Continue your run" if resuming else "Play your run", y, UI.ACCENT, _play.bind(code), 90, 32, Color("#1b2038"))
		_text("One run each, the same cards for both of you. Find a quiet moment!", y + 100, 20, UI.MUTED, 60)
	_button("All challenges", 1080, Color("#3a4166"), _show_home, 70, 22)


func _score_row(label: String, run: Dictionary, y: float, reveal := true) -> void:
	_add(UI.label(label, Vector2(90, y), Vector2(540, 44), 30, UI.TEXT))
	var line := ""
	if run["done"] and run["points"] != null:
		line = "%d points · %d level%s cleared" % [int(run["points"]), int(run["cleared"]), "" if int(run["cleared"]) == 1 else "s"]
	elif run["done"]:
		line = "Played! Play yours to see their score." if not reveal else "Played"
	elif run.get("started", false):
		line = "Playing…"
	else:
		line = "Hasn't played yet"
	_add(UI.label(line, Vector2(90, y + 48), Vector2(540, 40), 24, UI.ACCENT if run["done"] else UI.MUTED))


func _play(code: String) -> void:
	_busy(true, "Getting your cards ready…")
	var r := await SSOnline.call_fn(Online, "start_run", {"code": code})
	if not r["ok"]:
		_error(r["error"])
		return
	SSPlay.online(code, int(r["data"]["seed"]))
	_flow += 1
	get_tree().change_scene_to_file("res://games/see_saw/scenes/game.tscn")


## A finished run (or one you ended): the server replays the moves to check the score.
func _send_run(code: String) -> void:
	var flow := _reset()
	_text("Sending your score…", 300, 30, UI.ACCENT)
	var r := await SSOnline.call_fn(Online, "submit_run", {"code": code, "moves": SSPlay.saved_moves(code)})
	if flow != _flow:
		return
	if not r["ok"]:
		_text("That didn't go through.", 360, 24, UI.TEXT)
		_button("Try again", 440, UI.ACCENT, _send_run.bind(code), 80, 28, Color("#1b2038"))
		_button("All challenges", 540, Color("#3a4166"), _show_home, 70, 22)
		_error(r["error"])
		return
	SSPlay.submit_code = ""
	SSPlay.clear_moves(code)
	_show_challenge(code, r["data"])


# ------------------------------------------------------------------ join with a code

func _show_join() -> void:
	_reset()
	_text("Join a challenge", 130, 32, UI.ACCENT)
	_text("Enter the code your friend sent you.", 190, 22, UI.MUTED)
	_f_code = _field("Challenge code", 250)
	_f_code.max_length = 8
	_f_code.text_changed.connect(_upper_code)
	_name_field(340)
	_button("Join", 450, UI.ACCENT, _submit_join, 80, 30, Color("#1b2038"))
	_button("Back", 550, Color("#3a4166"), (_show_home if Online.signed_in() else _show_signin), 70, 22)


func _upper_code(t: String) -> void:
	var up := t.to_upper()
	if up != t:
		_f_code.text = up
		_f_code.caret_column = up.length()


func _submit_join() -> void:
	var code := _f_code.text.strip_edges().to_upper()
	var first_name := _f_first.text.strip_edges()
	if code.length() < 6:
		_error("Codes are 6 letters and numbers.")
		return
	if first_name == "":
		_error("Please enter your first name.")
		return
	_busy(true, "Joining…")
	if not Online.signed_in():
		var err := await Online.sign_in_guest(first_name)
		if err != "":
			_error(err)
			return
	var r := await SSOnline.call_fn(Online, "join_challenge", {"code": code, "name": first_name})
	if not r["ok"]:
		_error(r["error"])
		return
	if Profile.display_name == "" and not AgeGate.kid():
		Profile.display_name = first_name
		Profile.save_profile()
	_show_challenge(str(r["data"]["code"]), r["data"])
