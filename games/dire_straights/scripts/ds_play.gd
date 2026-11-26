class_name DSPlay
## How the next Dire Straights game is set up (chosen on its menu).

## The computer characters you can play against: [My Cards role, how carefully they play].
const ROSTER := [
	{"role": "pickpocket", "care": 0.55},   # Pip
	{"role": "illusionist", "care": 0.65},  # Mei
	{"role": "trapper", "care": 0.75},      # Rosa
	{"role": "locksmith", "care": 0.75},    # Kodi
	{"role": "trickster", "care": 0.8},     # Juno
	{"role": "bouncer", "care": 0.85},      # Dev
	{"role": "mastermind", "care": 0.95},   # Amara
]
const LEVELS := {"Easy": -0.25, "Medium": 0.0, "Hard": 0.15}

static var opponents := 1
static var level := "Medium"
## The next game's opponents, picked when the menu opens so its Play button can name them.
static var next: Array = []


## The next game's opponents (picked now if not already, or if the count changed).
static func upcoming(rng: RandomNumberGenerator) -> Array:
	if next.size() != clampi(opponents, 1, 3):
		next = pick_opponents(clampi(opponents, 1, 3), rng)
	return next


## Use the picked opponents for a game (and pick fresh ones next time).
static func take_next(rng: RandomNumberGenerator) -> Array:
	var out := upcoming(rng)
	next = []
	for o in out:
		o["care"] = clampf(float(ROSTER.filter(func(r): return r["role"] == o["role"])[0]["care"]) + float(LEVELS.get(level, 0.0)), 0.2, 1.0)
	return out


## The menu's Play button names: "Kodi" or "Kodi + 2 more".
static func play_label(names: Array) -> String:
	if names.size() == 1:
		return "Play against " + names[0]
	return "Play against %s + %d more" % [names[0], names.size() - 1]


## Pick this game's opponents: [{"role", "care"}], different characters each time.
static func pick_opponents(n: int, rng: RandomNumberGenerator) -> Array:
	var pool := ROSTER.duplicate(true)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var out: Array = pool.slice(0, n)
	for o in out:
		o["care"] = clampf(float(o["care"]) + float(LEVELS.get(level, 0.0)), 0.2, 1.0)
	return out
