class_name SSPlay
## How the next See Saw game is played; set by the menu (or the online screen) just
## before opening the game scene.
##   "solo":   one player, best score saved on this device.
##   "pass":   two players on one device, one level per turn, same seed (same cards).
##   "online": a challenge run; the server has the seed and checks the moves.

static var mode := "solo"
static var names: Array = []          # pass: the two players' names
static var online_code := ""          # online: the challenge code
static var online_seed := 0
static var submit_code := ""          # online: a finished run waiting to be sent


static func solo() -> void:
	mode = "solo"


static func pass_and_play(first: String, second: String) -> void:
	mode = "pass"
	names = [first, second]


static func online(code: String, seed_value: int) -> void:
	mode = "online"
	online_code = code
	online_seed = seed_value


# ------------------------------------------------------------------ online run, saved as you go

const RUN_PATH := "user://see_saw_online.cfg"


## The moves of an unfinished online run on this device ([] if none), so a run picks up
## where it left off (with no second look at the same cards).
static func saved_moves(code: String) -> Array:
	var cf := ConfigFile.new()
	if cf.load(RUN_PATH) != OK:
		return []
	return cf.get_value("runs", code, [])


static func save_moves(code: String, moves: Array) -> void:
	var cf := ConfigFile.new()
	cf.load(RUN_PATH)
	cf.set_value("runs", code, moves)
	cf.save(RUN_PATH)


static func clear_moves(code: String) -> void:
	var cf := ConfigFile.new()
	if cf.load(RUN_PATH) != OK:
		return
	if cf.has_section_key("runs", code):
		cf.erase_section_key("runs", code)
	cf.save(RUN_PATH)
