class_name SeeSaw
extends RefCounted
## The rules engine for See Saw. No UI in here, so tests can play whole games.
##
## Levels come in pairs: a new number of cards with plenty of time, then the same
## number with less time (see LEVELS). Answer every question right to move up.
## The first miss on a level is free: new cards, same level. Every later miss on
## that level costs a life. Lose all your lives and the game is over. Your score
## is accumulated points minus counterweight purchases.
##
## Phases: "ready" (about to show a level), "show" (cards face up),
## "ask" (answering), "between" (round finished, see last_result), "over".

const START_LIVES := 3
## [cards, seconds, questions] for Levels 1-12. Later levels: see level_spec().
const LEVELS := [
	[1, 2, 1], [1, 2, 2],
	[2, 6, 1], [2, 6, 2],
	[3, 10, 2], [3, 8, 2],
	[4, 15, 2], [4, 12, 2],
	[5, 18, 3], [5, 15, 3],
	[6, 25, 3], [6, 20, 3],
]
const MAX_CARDS := 10
## Clearing Level 5, Level 8, and Level 10 and every one after earns Lou's counterweight.
const COUNTERWEIGHT_LEVELS := [5, 8]
const COUNTERWEIGHT_FROM := 10
## After clearing Level 6, 8, 10…, a bonus question about the level just before it.
const BONUS_FROM := 6

var points := 0
var streak := 0
var best_streak := 0
var history := {}
var bonus_level := 0
var bonus_pending := false
var bonus_active := false
const RESTORE_COST := 250

var rng := RandomNumberGenerator.new()
var level := 1
var lives := START_LIVES
var phase := "ready"
var cards: Array = []          # the cards shown this round, in order
var questions: Array = []
var q_index := 0
var rounds_played := 0
var missed_this_level := false   # the first miss on a level is free
## After a round: {"cleared": bool, "question": q, "picked": int} (picked = -1 if cleared)
var last_result := {}


func setup(seed_value: int, start_level := 1) -> SeeSaw:
	points = 0
	streak = 0
	best_streak = 0
	history = {}
	bonus_level = 0
	bonus_pending = false
	bonus_active = false
	rounds_played = 0
	missed_this_level = false
	rng.seed = seed_value
	level = start_level
	lives = START_LIVES
	phase = "ready"
	return self


## [cards, seconds, questions] for a level. After Level 12 the pairs go on:
## 7 cards (30s, then 25s), 8 cards (35s, 30s)… up to 10 cards; after that the
## clock shrinks by 2 seconds a level, down to 25 seconds.
static func level_spec(lv: int) -> Array:
	if lv <= LEVELS.size():
		return LEVELS[maxi(lv, 1) - 1]
	var n := 7 + (lv - 13) / 2
	if n <= MAX_CARDS:
		var first := 5 * n - 5
		return [n, first if (lv - 13) % 2 == 0 else first - 5, 3]
	var last_lv := 13 + (MAX_CARDS - 7) * 2 + 1   # second level with 10 cards
	return [MAX_CARDS, maxi(25, (5 * MAX_CARDS - 10) - 2 * (lv - last_lv)), 3]


static func questions_for(lv: int) -> int:
	return int(level_spec(lv)[2])


static func earns_counterweight(lv: int) -> bool:
	return lv in COUNTERWEIGHT_LEVELS or lv >= COUNTERWEIGHT_FROM


func cards_for_level(lv: int) -> int:
	return int(level_spec(lv)[0])


func show_seconds() -> float:
	return float(level_spec(level)[1])


## Deal this level's cards face up.
func start_round() -> void:
	assert(phase == "ready" or phase == "between")
	var deck := SSCards.build_deck()
	SSQuestions._shuffle(deck, rng)
	cards = deck.slice(0, cards_for_level(level))
	questions = SSQuestions.make_round(cards, level, rng, questions_for(level))
	q_index = 0
	last_result = {}
	rounds_played += 1
	phase = "show"


## Time's up: hide the cards and start asking.
func hide_cards() -> void:
	assert(phase == "show")
	phase = "ask"


func question() -> Dictionary:
	return questions[q_index] if phase == "ask" else {}


## Answer the current question. Returns {"correct", "answer", "round_over", "cleared", "game_over"}.
func answer(i: int) -> Dictionary:
	assert(phase == "ask")
	var q: Dictionary = questions[q_index]
	var ok := i == int(q["answer"])
	var res := {"correct": ok, "answer": q["answer"], "round_over": false, "cleared": false, "game_over": false}
	var earned := 0
	if ok:
		streak += 1
		best_streak = maxi(best_streak, streak)
		earned = 50 if bonus_active else level * 10
		if streak % 5 == 0: earned += 100
	else:
		streak = 0
	res["streak_bonus"] = ok and streak % 5 == 0
	res["bonus"] = bonus_active
	if bonus_active:
		points += earned
		res["points"] = earned
		res["round_over"] = true
		last_result = {"cleared": true, "bonus": true, "correct": ok, "question": q, "picked": i}
		bonus_active = false
		phase = "between"
		return res
	if ok:
		q_index += 1
		if q_index >= questions.size():
			res["round_over"] = true
			res["cleared"] = true
			last_result = {"cleared": true, "question": q, "picked": -1}
			earned += 50
			history[level] = cards.duplicate(true)
			missed_this_level = false
			# Lou's counterweight: an extra life.
			if earns_counterweight(level):
				lives += 1
				res["counterweight"] = true
				last_result["counterweight"] = true
			bonus_pending = level >= BONUS_FROM and level % 2 == 0 and history.has(level - 1)
			if bonus_pending: bonus_level = level - 1
			level += 1
			phase = "between"
	else:
		res["round_over"] = true
		last_result = {"cleared": false, "question": q, "picked": i}
		if not missed_this_level:
			# The first miss on a level is free: new cards, same level, no life lost.
			missed_this_level = true
			res["free_miss"] = true
			last_result["free_miss"] = true
			phase = "between"
			points += earned
			res["points"] = earned
			return res
		lives -= 1
		if lives <= 0:
			res["game_over"] = true
			phase = "over"
		else:
			phase = "between"
	points += earned
	res["points"] = earned
	return res


func next_round() -> void:
	assert(phase == "between")
	if bonus_pending:
		bonus_pending = false
		bonus_active = true
		cards = history[bonus_level].duplicate(true)
		questions = SSQuestions.make_round(cards, bonus_level, rng, 1)
		q_index = 0
		phase = "ask"
	else:
		phase = "ready"


func can_restore() -> bool:
	return lives < START_LIVES and points >= RESTORE_COST and phase in ["ready", "over"]


func restore_counterweight() -> bool:
	if not can_restore(): return false
	points -= RESTORE_COST
	lives += 1
	if phase == "over": phase = "ready"
	return true


## Current spendable points, also the final score when the player ends the run.
func score() -> int:
	return points
