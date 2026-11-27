class_name YQState
extends RefCounted
## Yass Queen rules (no UI). Seat 0 is you.
##
## Everyone holds 10 cards. The Queens wait face down in their own pile.
## Your turn: either DRAW (two cards, keep one, give the other to an opponent, where it
## sits face up in their land for good, then discard down to 10), or, once you have
## TARGET points in a suit, CALL A QUEEN.
## Points in a suit: the values of your cards in that suit (2-10, J 11, K 13, A 14),
## minus 1 for every card of the other color. Your hand and your land both count.
## Calling: your queen (if you hold her) is crowned, or one waiting in the Court is
## summoned, or one in a rival's land is lured away (you have more points in her suit),
## or you draw from the Queen pile. The right queen wins. A wrong one you keep (one at a
## time) or release to the Court.

const HAND := 10
const TARGET := 60
const SUITS := ["S", "H", "D", "C"]

var names: Array = []
var hands: Array = []        # per player: [{id, rank, suit}]
var lands: Array = []        # gifts, face up, can't be discarded
var held: Array = []         # per player: the queen in their land, or {}
var queens: Array = []       # the face-down Queen pile (last = top)
var court: Array = []        # released queens, face up
var stock: Array = []
var discard: Array = []
var drawn: Array = []        # the two cards being chosen from
var gift := {}               # the card waiting to be given
var pending := {}            # a wrong queen waiting for "keep or release"
var turn := 0
var turns := 0
var step := "start"          # start, keep, give, discard, queen
var phase := "play"          # play, over
var winner := -1
var how := ""                # crowned, summoned, lured, drawn, most points
var events: Array = []
var rng := RandomNumberGenerator.new()


func setup(player_names: Array, seed := 0) -> YQState:
	names = player_names.duplicate()
	rng.seed = seed if seed != 0 else randi()
	var decks := decks_for(players())
	var id := 0
	for d in decks:
		for suit in SUITS:
			for rank in range(2, 15):
				var c := {"id": id, "rank": rank, "suit": suit}
				id += 1
				if rank == 12:
					queens.append(c)
				else:
					stock.append(c)
	_shuffle(stock)
	_shuffle(queens)
	for p in players():
		hands.append([])
		lands.append([])
		held.append({})
	for i in HAND:
		for p in players():
			hands[p].append(stock.pop_back())
	return self


func players() -> int:
	return names.size()


## Two decks for four players, so the draw pile lasts.
static func decks_for(n: int) -> int:
	return 1 if n <= 1 else 2


static func color(suit: String) -> String:
	return "R" if suit in ["H", "D"] else "B"


static func suit_name(suit: String) -> String:
	return {"S": "Spades", "H": "Hearts", "D": "Diamonds", "C": "Clubs"}[suit]


static func rank_name(rank: int) -> String:
	return {11: "Jack", 12: "Queen", 13: "King", 14: "Ace"}.get(rank, str(rank))


static func rank_short(rank: int) -> String:
	return {11: "J", 12: "Q", 13: "K", 14: "A"}.get(rank, str(rank))


## Points in a suit for a set of cards.
static func points(cards: Array, suit: String) -> int:
	var total := 0
	for c in cards:
		if c["suit"] == suit:
			total += int(c["rank"])
		elif color(c["suit"]) != color(suit):
			total -= 1
	return total


func points_of(p: int, suit: String) -> int:
	return points(hands[p] + lands[p], suit)


func best_suit(p: int) -> String:
	var best := "S"
	for s in SUITS:
		if points_of(p, s) > points_of(p, best):
			best = s
	return best


## The suit a player is building: their queen's, or their best.
func target(p: int) -> String:
	return str(held[p]["suit"]) if not held[p].is_empty() else best_suit(p)


func ready_suits(p: int) -> Array:
	return SUITS.filter(func(s): return points_of(p, s) >= TARGET)


## Can this player call a queen now (60+ in a suit, and a queen to be had)?
func can_call(p: int) -> bool:
	if phase != "play" or turn != p or step != "start":
		return false
	var ready := ready_suits(p)
	if ready.is_empty():
		return false
	return not queens.is_empty() or not _sure_win(p).is_empty()


## A queen this player can claim outright: [where, suit, from] or [].
func _sure_win(p: int) -> Array:
	var ready := ready_suits(p)
	if not held[p].is_empty() and held[p]["suit"] in ready:
		return ["crowned", held[p]["suit"], p]
	for q in court:
		if q["suit"] in ready:
			return ["summoned", q["suit"], -1]
	for j in players():
		if j != p and not held[j].is_empty() and held[j]["suit"] in ready and points_of(p, held[j]["suit"]) > points_of(j, held[j]["suit"]):
			return ["lured", held[j]["suit"], j]
	return []


## Call a queen. Returns {"result": "win"/"wrong", "queen": card, "how", "from"}.
func call_queen(p: int) -> Dictionary:
	if not can_call(p):
		return {}
	var sure := _sure_win(p)
	if not sure.is_empty():
		var q: Dictionary
		match sure[0]:
			"crowned":
				q = held[p]
			"summoned":
				for c in court:
					if c["suit"] == sure[1]:
						q = c
						break
				court.erase(q)
			"lured":
				q = held[sure[2]]
				held[sure[2]] = {}
		if sure[0] != "crowned":
			if not held[p].is_empty():
				court.append(held[p])
			held[p] = q
		_win(p, sure[0])
		events.append({"t": sure[0], "p": p, "queen": q, "from": sure[2]})
		return {"result": "win", "queen": q, "how": sure[0], "from": sure[2]}
	var q2: Dictionary = queens.pop_back()
	if q2["suit"] in ready_suits(p):
		if not held[p].is_empty():
			court.append(held[p])
		held[p] = q2
		_win(p, "drawn")
		events.append({"t": "drawn", "p": p, "queen": q2})
		return {"result": "win", "queen": q2, "how": "drawn", "from": -1}
	pending = q2
	step = "queen"
	events.append({"t": "wrong", "p": p, "queen": q2})
	return {"result": "wrong", "queen": q2, "how": "", "from": -1}


## After a wrong queen: keep her (any queen you had goes to the Court) or release her.
func queen_choice(p: int, keep: bool) -> void:
	if step != "queen" or turn != p:
		return
	if keep:
		if not held[p].is_empty():
			court.append(held[p])
		held[p] = pending
	else:
		court.append(pending)
	events.append({"t": "kept" if keep else "released", "p": p, "queen": pending})
	pending = {}
	_end_turn()


## Draw two cards to choose from.
func draw_two(p: int) -> bool:
	if phase != "play" or turn != p or step != "start":
		return false
	if stock.size() < 2:
		stock.append_array(discard)
		discard = []
		_shuffle(stock)
	if stock.size() < 2:
		_end_by_points()
		return false
	drawn = [stock.pop_back(), stock.pop_back()]
	step = "keep"
	return true


func keep(p: int, index: int) -> void:
	if step != "keep" or turn != p:
		return
	hands[p].append(drawn[index])
	gift = drawn[1 - index]
	drawn = []
	step = "give"


func give(p: int, to: int) -> void:
	if step != "give" or turn != p or to == p:
		return
	lands[to].append(gift)
	events.append({"t": "gift", "p": p, "to": to, "card": gift})
	gift = {}
	if hands[p].size() > HAND:
		step = "discard"
	else:
		_end_turn()


func discard_card(p: int, id: int) -> void:
	if step != "discard" or turn != p:
		return
	for c in hands[p]:
		if int(c["id"]) == id:
			hands[p].erase(c)
			discard.append(c)
			events.append({"t": "discard", "p": p, "card": c})
			_end_turn()
			return


func _end_turn() -> void:
	turns += 1
	step = "start"
	turn = (turn + 1) % players()


func _win(p: int, why: String) -> void:
	phase = "over"
	winner = p
	how = why


## Out of cards (rare): the most points in a single suit wins.
func _end_by_points() -> void:
	var best := 0
	for p in players():
		if points_of(p, best_suit(p)) > points_of(best, best_suit(best)):
			best = p
	_win(best, "most points")


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# ------------------------------------------------------------------ computer players

## Which of the two drawn cards to keep.
func bot_keep(p: int, care: float) -> int:
	if rng.randf() > care:
		return rng.randi_range(0, 1)
	var t := target(p)
	var a := points(hands[p] + lands[p] + [drawn[0]], t)
	var b := points(hands[p] + lands[p] + [drawn[1]], t)
	if a == b:
		return 0 if int(drawn[0]["rank"]) >= int(drawn[1]["rank"]) else 1
	return 0 if a > b else 1


## Who gets the gift: whoever it helps least (and, among those, the leader).
func bot_give(p: int, care: float) -> int:
	var others: Array = range(players()).filter(func(j): return j != p)
	if rng.randf() > care:
		return others[rng.randi_range(0, others.size() - 1)]
	var best: int = others[0]
	var best_key := INF
	for j in others:
		var t := target(j)
		var helps := points(hands[j] + lands[j] + [gift], t) - points_of(j, t)
		var key := helps * 100.0 - points_of(j, t)
		if key < best_key:
			best_key = key
			best = j
	return best


## The card to throw away: the one that costs the least in the suit being built.
func bot_discard(p: int, care: float) -> int:
	if rng.randf() > care:
		return int(hands[p][rng.randi_range(0, hands[p].size() - 1)]["id"])
	var t := target(p)
	var best: Dictionary = hands[p][0]
	var best_key := INF
	for c in hands[p]:
		var key: float
		if c["suit"] == t:
			key = 1000 + int(c["rank"])
		elif color(c["suit"]) != color(t):
			key = int(c["rank"]) - 100        # the other color costs a point: out first
		else:
			key = int(c["rank"])
		if key < best_key:
			best_key = key
			best = c
	return int(best["id"])


## Keep a wrong queen if her suit is nearly as strong as the one being built.
func bot_keep_queen(p: int, care: float) -> bool:
	if rng.randf() > care:
		return rng.randf() < 0.5
	var mine := points_of(p, target(p)) if held[p].is_empty() else points_of(p, held[p]["suit"])
	return points_of(p, pending["suit"]) >= mine - 12


## A whole computer turn. Returns the moves made.
func bot_turn(p: int, care: float) -> Array:
	var moves: Array = []
	if can_call(p):
		var r := call_queen(p)
		moves.append({"t": "call", "r": r})
		if r.get("result") == "wrong":
			var k := bot_keep_queen(p, care)
			queen_choice(p, k)
			moves.append({"t": "queen_choice", "keep": k})
		return moves
	if not draw_two(p):
		return moves
	keep(p, bot_keep(p, care))
	var to := bot_give(p, care)
	give(p, to)
	moves.append({"t": "give", "to": to})
	if step == "discard":
		discard_card(p, bot_discard(p, care))
	return moves
