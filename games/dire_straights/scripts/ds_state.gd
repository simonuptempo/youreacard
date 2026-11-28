class_name DSState
extends RefCounted
## The rules of Dire Straights. No UI in here, so tests can play whole games.
##
## Everyone starts with 20 cards. On your turn: TAKE the top face-down card or the top
## face-up card, PASS one card face down to the player on your left, then DISCARD one
## card face up. After 7 rounds comes the FINAL PASS (everyone passes one card left at
## the same time, so everyone ends up holding a card they didn't choose), then everyone
## reveals and scores their straights: three or
## more values in a row (suits don't matter; an Ace is low or high, never both ends).
## Your best 3- or 4-of-a-kind cancels one straight of the same length. Lowest score
## wins. A tie goes to sudden death: another round (and final pass), and only the tied
## players can win.
##
## A card is {"id", "rank": 2..14, "suit"}; See Saw's characters are on the ranks.

const HAND := 20
const ROUNDS := 7
const SUDDEN_MAX := 10                    # extra rounds before a tie is shared
## Points for a straight of each length (it grows faster than the length).
const POINTS := {3: 3, 4: 6, 5: 10, 6: 15, 7: 21, 8: 28, 9: 36, 10: 45, 11: 55, 12: 66, 13: 78, 14: 91}
const STEPS := ["take", "pass", "discard"]   # then "final" (everyone at once) at a round's end

var names: Array = []
var hands: Array = []          # one Array of cards per player
var stock: Array = []          # face-down pile (the end of the array is the top)
var discard: Array = []        # face-up pile (the end is the top)
var round := 1
var turn := 0                  # whose turn it is
var step := "take"
var phase := "play"            # "play", "sudden" (tie-break rounds), "over"
var contenders: Array = []     # who can still win (everyone until a tie)
var winners: Array = []        # set when the game is over
var sudden_rounds := 0
var events: Array = []         # {"p", "text", "kind", "card"} for the table to show
var rng := RandomNumberGenerator.new()
var next_id := 1


## Decks for this many players: enough cards for 20 each, every round and sudden death.
static func decks_for(players: int) -> int:
	return ceili(float(HAND * players + (ROUNDS + SUDDEN_MAX) * players + 1) / 52.0)


func setup(player_names: Array, seed_value: int) -> DSState:
	names = player_names.duplicate()
	rng.seed = seed_value
	stock = []
	for d in decks_for(names.size()):
		for s in ["S", "H", "D", "C"]:
			for r in range(2, 15):
				stock.append({"id": next_id, "rank": r, "suit": s})
				next_id += 1
	_shuffle(stock)
	hands = []
	for p in names.size():
		hands.append([])
		for i in HAND:
			hands[p].append(stock.pop_back())
	discard = [stock.pop_back()]
	round = 1
	turn = 0
	step = "take"
	phase = "play"
	contenders = range(names.size())
	winners = []
	sudden_rounds = 0
	events = []
	return self


func players() -> int:
	return names.size()


## An online game as the server shows it to you (you are player 0; the other hand is
## hidden until the end). Only for showing the table: moves go to the server.
static func from_view(v: Dictionary) -> DSState:
	var g := DSState.new()
	var card := func(c) -> Dictionary:
		return {"id": int(c.get("id", 0)), "rank": int(c.get("rank", 0)), "suit": str(c.get("suit", ""))} if typeof(c) == TYPE_DICTIONARY and not c.is_empty() else {}
	g.names = v.get("names", [])
	g.hands = []
	for h in v.get("hands", []):
		g.hands.append(h.map(func(c): return card.call(c)))
	g.discard = v.get("discard", []).map(func(c): return card.call(c))
	g.round = int(v.get("round", 1))
	g.turn = int(v.get("turn", 0))
	g.step = str(v.get("step", "take"))
	g.phase = str(v.get("phase", "play"))
	g.contenders = v.get("contenders", []).map(func(x): return int(x))
	g.winners = v.get("winners", []).map(func(x): return int(x))
	g.sudden_rounds = int(v.get("sudden_rounds", 0))
	g.events = []
	for e in v.get("events", []):
		g.events.append({"p": int(e.get("p", -1)), "text": str(e.get("text", "")), "kind": str(e.get("kind", "")), "card": card.call(e.get("card", {})), "round": int(e.get("round", 1))})
	return g


func left_of(p: int) -> int:
	return (p + 1) % players()


func top_discard() -> Dictionary:
	return discard[-1] if not discard.is_empty() else {}


# ------------------------------------------------------------------ moves

## Take the top face-down ("down") or face-up ("up") card.
func take(p: int, from: String) -> bool:
	if phase == "over" or p != turn or step != "take":
		return false
	var c: Dictionary
	if from == "up":
		if discard.is_empty():
			return false
		c = discard.pop_back()
	else:
		if stock.is_empty():
			_refill_stock()
		if stock.is_empty():
			return false
		c = stock.pop_back()
	hands[p].append(c)
	_event(p, "took the face-up %s" % rank_name(c["rank"]) if from == "up" else "took a card from the pile", "take_" + from, c if from == "up" else {})
	step = "pass"
	return true


## Pass a card (by id) face down to the player on your left.
func pass_card(p: int, card_id: int) -> bool:
	if phase == "over" or p != turn or step != "pass":
		return false
	var c := _remove(p, card_id)
	if c.is_empty():
		return false
	hands[left_of(p)].append(c)
	_event(p, "passed a card to %s" % names[left_of(p)], "pass", c)
	step = "discard"
	return true


## Discard a card (by id) face up. Ends the turn.
func discard_card(p: int, card_id: int) -> bool:
	if phase == "over" or p != turn or step != "discard":
		return false
	var c := _remove(p, card_id)
	if c.is_empty():
		return false
	discard.append(c)
	_event(p, "discarded a %s" % rank_name(c["rank"]), "discard", c)
	step = "take"
	turn = left_of(turn)
	if turn == 0:
		if phase == "play" and round < ROUNDS:
			round += 1
		else:
			step = "final"
	return true


## The final pass: everyone passes one card (ids[p]) to the left at the same time,
## then hands are scored.
func final_pass(ids: Array) -> bool:
	if phase == "over" or step != "final" or ids.size() != players():
		return false
	var outgoing: Array = []
	for p in players():
		var c := _find(p, int(ids[p]))
		if c.is_empty():
			return false
		outgoing.append(c)
	for p in players():
		hands[p].erase(outgoing[p])
	for p in players():
		hands[left_of(p)].append(outgoing[p])
		_event(p, "passed a card to %s" % names[left_of(p)], "final", outgoing[p])
	step = "take"
	turn = 0
	_end_round()
	return true


## A computer player's pick for the final pass.
func bot_final_choice(p: int, care: float) -> int:
	return bot_pick(p, care)


func _find(p: int, card_id: int) -> Dictionary:
	for c in hands[p]:
		if int(c["id"]) == card_id:
			return c
	return {}


func _end_round() -> void:
	if phase == "sudden":
		sudden_rounds += 1
	# Score: the lowest among those who can still win.
	var best := 1 << 30
	for p in contenders:
		best = mini(best, score(hands[p])["score"])
	var tied: Array = contenders.filter(func(p): return score(hands[p])["score"] == best)
	if tied.size() == 1 or sudden_rounds >= SUDDEN_MAX:
		contenders = tied
		winners = tied
		phase = "over"
		_event(-1, "Game over", "over")
		return
	contenders = tied
	phase = "sudden"
	round += 1
	_event(-1, "Sudden death! %s tied." % " and ".join(tied.map(func(p): return names[p])), "sudden")


func _remove(p: int, card_id: int) -> Dictionary:
	for i in hands[p].size():
		if int(hands[p][i]["id"]) == card_id:
			return hands[p].pop_at(i)
	return {}


func _refill_stock() -> void:
	# Never needed with enough decks, but just in case: reshuffle all but the top discard.
	if discard.size() <= 1:
		return
	var top: Dictionary = discard.pop_back()
	stock = discard
	discard = [top]
	_shuffle(stock)


func _event(p: int, text: String, kind: String, card: Dictionary = {}) -> void:
	events.append({"p": p, "text": text, "kind": kind, "card": card, "round": round})


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# ------------------------------------------------------------------ scoring

static func rank_name(r: int) -> String:
	match r:
		11: return "Jack"
		12: return "Queen"
		13: return "King"
		14: return "Ace"
	return str(r)


static func rank_short(r: int) -> String:
	match r:
		1, 14: return "A"
		11: return "J"
		12: return "Q"
		13: return "K"
	return str(r)


## How many of each value a hand holds (2..14).
static func counts(hand: Array) -> Dictionary:
	var c := {}
	for card in hand:
		var r := int(card["rank"])
		c[r] = int(c.get(r, 0)) + 1
	return c


## A hand's straights and score:
## {"score", "runs": [{"start", "len", "points", "cancelled"}], "set": {"rank", "count"} or {}}
## "start" is the first value of the run (1 = Ace low). Runs are the longest stretches of
## 3+ values in a row; an Ace low run (A-2-3) and an Ace high run (Q-K-A) can both count.
static func score(hand: Array) -> Dictionary:
	var c := counts(hand)
	var have := {}
	for r in c:
		have[r] = true
	if have.has(14):
		have[1] = true                 # Ace counts low too
	var runs: Array = []
	var v := 1
	while v <= 14:
		if have.has(v):
			var start := v
			while have.has(v):
				v += 1
			var n := v - start
			if n >= 3:
				runs.append({"start": start, "len": n, "points": int(POINTS[mini(n, 14)]), "cancelled": false})
		else:
			v += 1
	# An Ace can't be both ends of one straight: A-2 … K-A is impossible with 13 values,
	# but a run 1..14 would use the Ace twice. Trim it to 2..A.
	for r in runs:
		if r["start"] == 1 and r["len"] == 14:
			r["start"] = 2
			r["len"] = 13
			r["points"] = POINTS[13]
	# Your best set: the biggest 3- or 4-of-a-kind (5+ counts as 4).
	var set := {}
	for r in c:
		if c[r] >= 3:
			var n := mini(int(c[r]), 4)
			if set.is_empty() or n > int(set["count"]) or (n == int(set["count"]) and r > int(set["rank"])):
				set = {"rank": r, "count": n}
	if not set.is_empty():
		for r in runs:
			if r["len"] == set["count"] and not r["cancelled"]:
				r["cancelled"] = true
				set["cancels"] = r["start"]
				break
	var total := 0
	for r in runs:
		if not r["cancelled"]:
			total += int(r["points"])
	return {"score": total, "runs": runs, "set": set}


func scores() -> Array:
	var out: Array = []
	for h in hands:
		out.append(score(h)["score"])
	return out


# ------------------------------------------------------------------ the computer

## A computer player's whole turn. `care` 0..1: how often it makes the careful choice.
## Returns the moves it made, in order: [{"t": "take"/"pass"/"discard", ...}].
func bot_turn(p: int, care: float) -> Array:
	var moves: Array = []
	var from := bot_take_choice(p, care)
	take(p, from)
	moves.append({"t": "take", "from": from})
	var pass_id := bot_pick(p, care)
	pass_card(p, pass_id)
	moves.append({"t": "pass", "id": pass_id})
	var discard_id := bot_pick(p, care)
	discard_card(p, discard_id)
	moves.append({"t": "discard", "id": discard_id})
	return moves


## Where a computer player takes from: "up" if the face-up card would help, else "down".
func bot_take_choice(p: int, care: float) -> String:
	var up := top_discard()
	if not up.is_empty() and rng.randf() < care:
		var with_up: Array = hands[p].duplicate()
		with_up.append(up)
		if best_removal(with_up)["score"] < score(hands[p])["score"]:
			return "up"
	return "down"


## The card a computer player gives up (to pass or discard).
func bot_pick(p: int, care: float) -> int:
	if rng.randf() < care:
		return int(best_removal(hands[p])["id"])
	return int(hands[p][rng.randi_range(0, hands[p].size() - 1)]["id"])


## The card whose removal leaves the lowest score (if several are equally safe: a value you hold the most of).
static func best_removal(hand: Array) -> Dictionary:
	var best := {}
	var c := counts(hand)
	var tried := {}
	for card in hand:
		var r := int(card["rank"])
		if tried.has(r):
			continue
		tried[r] = true
		var rest := hand.duplicate()
		rest.erase(card)
		var s: int = score(rest)["score"]
		var better := best.is_empty() or s < int(best["score"])
		if not better and s == int(best["score"]):
			# Equally safe? Give up a value you hold several of. (Keeping lone values
			# makes everyone's passes predictable and lets clean hands stay clean forever.)
			better = c[r] > int(c[int(best["rank"])])
		if better:
			best = {"score": s, "id": int(card["id"]), "rank": r}
	return best
