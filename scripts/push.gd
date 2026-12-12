extends Node
## Turn notifications (autoload "Push"). Only games against a person ever reach the server, so
## only those notify. Under-13 players are never asked (and the server refuses their phones).
##  • ask(parent): our own friendly question first, once, then the iPhone's permission prompt
##  • keeps this phone's token on the server, and the app icon's number up to date
##  • a tapped notification opens that game
## Everywhere but an iPhone (the editor, the web) it quietly does nothing.

const FN := "/functions/v1/push"
const SAVE := "user://push.cfg"

var native: Object = null
var token := ""
var asked := false
var muted := false   # turned off in Settings: this phone stays quiet until turned back on
var _badge_busy := false

## Where a tapped notification sends you: the game's table scene (its online id is set below).
const GAMES := {
	"gem_heist": ["Online", "res://scenes/game.tscn"],
	"war_and_piece": ["WarOnline", "res://games/war_and_piece/scenes/game.tscn"],
	"dire_straights": ["DSOnline", "res://games/dire_straights/scenes/game.tscn"],
	"yass_queen": ["YQOnline", "res://games/yass_queen/scenes/game.tscn"],
}


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		asked = bool(cfg.get_value("push", "asked", false))
		token = str(cfg.get_value("push", "token", ""))
		muted = bool(cfg.get_value("push", "muted", false))
	if not Engine.has_singleton("NativePush"):
		return
	native = Engine.get_singleton("NativePush")
	native.token_ready.connect(_on_token)
	native.token_failed.connect(_on_token_failed)
	native.opened.connect(func(_info): _open_tapped.call_deferred())
	await get_tree().process_frame
	_wake()


func available() -> bool:
	return native != null and native.is_available() and not AgeGate.kid()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and native != null:
		_wake()


## On launch and whenever the app comes back: refresh the token (no prompt), the icon number,
## and follow a notification that was tapped.
func _wake() -> void:
	if not available() or not Online.signed_in() or muted:
		return
	native.register_if_allowed()
	refresh_badge()
	_open_tapped()


## The friendly question, once: shown on Play Online when you have a game or invite going.
func ask(parent: Node) -> void:
	if asked or not available() or not Online.signed_in():
		return
	asked = true
	_save()
	var shade := ColorRect.new()
	shade.name = "PushAsk"
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(shade)
	var box := Panel.new()
	box.add_theme_stylebox_override("panel", UI.box(Color("#262c4d"), 26, UI.ACCENT, 3))
	box.position = Vector2(60, 400)
	box.size = Vector2(600, 420)
	shade.add_child(box)
	var t := UI.label("Know when it's your turn?", Vector2(30, 34), Vector2(540, 50), 34, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", UI.font(900))
	box.add_child(t)
	var b := UI.label("We'll let you know when a friend makes a move or wants to join your game, and show how many games are waiting on you on the app icon.", Vector2(40, 100), Vector2(520, 150), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(b)
	var yes := UI.button("Yes, let me know", Vector2(70, 262), Vector2(460, 70), UI.ACCENT, 28)
	yes.name = "PushYes"
	yes.add_theme_color_override("font_color", Color("#1b2038"))
	yes.pressed.connect(func():
		shade.queue_free()
		native.request_permission())
	box.add_child(yes)
	var no := UI.button("Not now", Vector2(170, 344), Vector2(260, 52), Color("#3a4166"), 22)
	no.name = "PushNo"
	no.pressed.connect(shade.queue_free)
	box.add_child(no)


## What the phone says about notifications for this app:
## "not_determined" (never asked), "denied", "authorized" (or "provisional"/"ephemeral"), "unavailable".
func status() -> String:
	if not available():
		return "unavailable"
	native.check_status()
	return str(await native.status)


## The Settings switch. Never asked → the iPhone's prompt; turned off in iPhone Settings → open
## this app's page there; already allowed → just start getting them again.
func turn_on() -> String:
	muted = false
	asked = true
	_save()
	var s := await status()
	match s:
		"not_determined":
			native.request_permission()
		"denied":
			OS.shell_open("app-settings:")
		"unavailable":
			pass
		_:
			native.register_if_allowed()
			refresh_badge()
	return s


func turn_off() -> void:
	muted = true
	_save()
	await forget()


## The iPhone wouldn't give us a token (e.g. a signing problem): tell the server's log, so it
## can be fixed, and keep the reason for Settings.
var failure := ""
func _on_token_failed(reason: String) -> void:
	failure = reason
	if Online.signed_in():
		_call("failed", {"reason": reason.left(300)})


func _on_token(hex: String) -> void:
	if hex == "" or not Online.signed_in() or muted:
		return
	var r := await _call("register", {"token": hex})
	if r["ok"]:
		failure = ""
		token = hex
		_save()
		if r["data"].get("badge") != null:
			native.set_badge(int(r["data"]["badge"]))


## The number on the app icon: games waiting on you.
func refresh_badge() -> void:
	if not available() or not Online.signed_in():
		return
	if _badge_busy:
		_badge_again = true
		return
	_badge_busy = true
	var r := await _call("badge")
	_badge_busy = false
	if r["ok"]:
		native.set_badge(int(r["data"].get("badge", 0)))
	if _badge_again:
		_badge_again = false
		refresh_badge()


var _badge_again := false
var _soon: SceneTreeTimer


## After a move in an online game: once the moves settle (a turn is often several), update the
## icon number, so it drops as soon as you've played your turn, not the next time you open the app.
func soon_badge() -> void:
	if not available():
		return
	var t := get_tree().create_timer(1.5)
	_soon = t
	await t.timeout
	if _soon == t:
		refresh_badge()


## Signing out: this phone stops getting that account's notifications.
func forget() -> void:
	if token != "" and Online.signed_in():
		await _call("unregister", {"token": token})
	token = ""
	_save()
	if native != null:
		native.set_badge(0)


func _open_tapped() -> void:
	if native == null:
		return
	var info: Dictionary = native.take_opened()
	var game := str(info.get("game", ""))
	var id := str(info.get("game_id", ""))
	if not GAMES.has(game) or id == "" or not Online.signed_in() or not Profile.onboarded:
		return
	open_game(game, id)


## Open one online game (game: a GAMES key) at its table.
func open_game(game: String, id: String) -> void:
	if not GAMES.has(game) or id == "":
		return
	match game:
		"gem_heist":
			Online.game_id = id
		"war_and_piece":
			WarOnline.game_id = id
		"dire_straights":
			DSOnline.game_id = id
		"yass_queen":
			YQOnline.game_id = id
	get_tree().change_scene_to_file(GAMES[game][1])


func _call(action: String, payload: Dictionary = {}) -> Dictionary:
	await Online._ensure_fresh()
	var body := payload.duplicate()
	body["action"] = action
	var r: Dictionary = await Online._http(HTTPClient.METHOD_POST, FN, body)
	if r["status"] == 401 and await Online._refresh():
		r = await Online._http(HTTPClient.METHOD_POST, FN, body)
	return r


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("push", "asked", asked)
	cfg.set_value("push", "token", token)
	cfg.set_value("push", "muted", muted)
	cfg.save(SAVE)
