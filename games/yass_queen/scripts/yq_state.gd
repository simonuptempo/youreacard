class_name YQState
extends RefCounted
## Yass Queen rules (no UI). Seat 0 is you.
##
## Everyone holds 10 cards. The Queens wait face down in their own pile.
## Your turn: DRAW two cards into your hand, give any one card to an opponent, then
## discard down to 10. Whenever you have TARGET points in a suit during your turn (even
## right after drawing), you can CALL A QUEEN; a wrong one doesn't end your turn.
## Points in a suit: the values of your cards in that suit (2-10, J 11, K 13, A 14),
## minus 1 for every card of the other color.
## Each climb past 60 in a suit earns one draw from the Queen pile; to draw again, reach 60
## in another suit (or drop below 60 in that one and climb back).
## Calling: your queen (if you hold her) is crowned, or one waiting in the Court is
## summoned, or one in a rival's land is lured away (you have more points in her suit),
## or you draw from the Queen pile. The right queen wins. A wrong one you keep (one at a
## time) or release to the Court.

const HAND := 10
const TARGET := 60
const SUITS := ["S", "H", "D", "C"]

var names: Array = []
var hands: Array = []        # per player: [{id, rank, suit}]
var held: Array = []         # per player: the queen in their land, or {}
var used: Array = []         # per player: suits already used to draw a queen (until they dip below 60)
var queens: Array = []       # the face-down Queen pile (last = top)
var court: Array = []        # released queens, face up
var stock: Array = []
var discard: Array = []
var drawn: Array = []        # the two cards just drawn (for the table to show)
var pending := {}            # a wrong queen waiting for "keep or release"
var resume := "start"        # the step a turn goes back to after a wrong queen
var turn := 0
var turns := 0
var step := "start"          # start, give, discard, queen
var phase := "play"          # play, over
var winner := -1
var how := ""                # crowned, summoned, lured, drawn, most points
var events: Array = []
var rng := RandomNumberGenerator.new()
# Online: the server says whether you can call (only it can see the other hand).
var remote_can_call := -1          # -1 local game, 0/1 from the server
var remote_sure: Array = []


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
		held.append({})
		used.append([])
	for i in HAND:
		for p in players():
			hands[p].append(stock.pop_back())
	return self


func players() -> int:
	return names.size()


## An online game as the server shows it to you (you are player 0; the other hand and
## the piles are hidden). Only for showing the table: moves go to the server.
static func from_view(v: Dictionary) -> YQState:
	var g := YQState.new()
	var card := func(c) -> Dictionary:
		return {"id": int(c.get("id", 0)), "rank": int(c.get("rank", 0)), "suit": str(c.get("suit", ""))} if typeof(c) == TYPE_DICTIONARY and not c.is_empty() else {}
	var cards := func(a) -> Array:
		return (a if typeof(a) == TYPE_ARRAY else []).map(func(c): return card.call(c))
	g.names = v.get("names", [])
	for h in v.get("hands", []):
		g.hands.append(cards.call(h))
	g.held = v.get("held", []).map(func(q): return card.call(q))
	g.used = [v.get("used", []).map(func(x): return str(x))]
	for p in range(1, g.names.size()):
		g.used.append([])
	for i in int(v.get("queens_count", 0)):
		g.queens.append({"id": -100 - i, "rank": 12, "suit": ""})
	g.court = cards.call(v.get("court", []))
	g.drawn = cards.call(v.get("drawn", []))
	g.pending = card.call(v.get("pending", {}))
	g.resume = str(v.get("resume", "start"))
	g.turn = int(v.get("turn", 0))
	g.turns = int(v.get("turns", 0))
	g.step = str(v.get("step", "start"))
	g.phase = str(v.get("phase", "play"))
	g.winner = int(v.get("winner", -1))
	g.how = str(v.get("how", ""))
	g.events = []
	for e in v.get("events", []):
		var ev := {"t": str(e.get("t", "")), "p": int(e.get("p", -1))}
		if e.has("to"): ev["to"] = int(e["to"])
		if e.has("from"): ev["from"] = int(e["from"])
		if e.has("card"): ev["card"] = card.call(e["card"])
		if e.has("queen"): ev["queen"] = card.call(e["queen"])
		if e.has("cards"): ev["cards"] = cards.call(e["cards"])
		g.events.append(ev)
	g.remote_can_call = 1 if bool(v.get("can_call", false)) else 0
	var sure: Array = v.get("sure", [])
	g.remote_sure = [] if sure.is_empty() else [str(sure[0]), str(sure[1]), int(sure[2])]
	return g


## One deck (so one of each Queen) for 2-4 players.
static func decks_for(_n: int) -> int:
	return 1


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
	return points(hands[p], suit)


func best_suit(p: int) -> String:
	var best := "S"
	for s in SUITS:
		if points_of(p, s) > points_of(p, best):
			best = s
	return best


## The suit a player is building: their queen's, or their best one not yet used for a draw.
func target(p: int) -> String:
	if not held[p].is_empty():
		return str(held[p]["suit"])
	var best := ""
	for s2 in SUITS:
		if s2 in used[p]:
			continue
		if best == "" or points_of(p, s2) > points_of(p, best):
			best = s2
	return best if best != "" else best_suit(p)


func ready_suits(p: int) -> Array:
	return SUITS.filter(func(s): return points_of(p, s) >= TARGET)


## Suits at 60+ that haven't been used for a draw yet: each climb past 60 earns one draw.
func fresh_suits(p: int) -> Array:
	return ready_suits(p).filter(func(s): return not s in used[p])


## A suit that drops below 60 can be used again once it climbs back.
func _recharge(p: int) -> void:
	used[p] = used[p].filter(func(s): return points_of(p, s) >= TARGET)


## Can this player call a queen now (60+ in a suit, and a queen to be had)?
func can_call(p: int) -> bool:
	if phase != "play" or turn != p or not step in ["start", "give", "discard"]:
		return false
	if remote_can_call >= 0 and p == 0:
		return remote_can_call == 1
	if not _sure_win(p).is_empty():
		return true
	return not queens.is_empty() and not fresh_suits(p).is_empty()


## A queen this player can claim outright: [where, suit, from] or [].
func _sure_win(p: int) -> Array:
	if remote_can_call >= 0 and p == 0:
		return remote_sure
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
	for s3 in fresh_suits(p):
		used[p].append(s3)
	if q2["suit"] in ready_suits(p):
		if not held[p].is_empty():
			court.append(held[p])
		held[p] = q2
		_win(p, "drawn")
		events.append({"t": "drawn", "p": p, "queen": q2})
		return {"result": "win", "queen": q2, "how": "drawn", "from": -1}
	pending = q2
	resume = step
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
	step = resume       # calling doesn't end your turn: carry on where you were


## Draw two cards into your hand.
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
	hands[p].append_array(drawn)
	_recharge(p)
	step = "give"
	return true


## Give any card from your hand to an opponent (it goes into their hand).
func give(p: int, to: int, id: int) -> void:
	if step != "give" or turn != p or to == p or to < 0 or to >= players():
		return
	var c := _card(p, id)
	if c.is_empty():
		return
	hands[p].erase(c)
	hands[to].append(c)
	_recharge(p)
	_recharge(to)
	events.append({"t": "gift", "p": p, "to": to, "card": c})
	_after_change(p)


## Discard one card; you keep discarding until you're down to 10.
func discard_card(p: int, id: int) -> void:
	if step != "discard" or turn != p:
		return
	var c := _card(p, id)
	if c.is_empty():
		return
	hands[p].erase(c)
	discard.append(c)
	_recharge(p)
	events.append({"t": "discard", "p": p, "card": c})
	_after_change(p)


## How many more cards this player has to discard.
func to_discard(p: int) -> int:
	return maxi(0, hands[p].size() - HAND)


func _after_change(p: int) -> void:
	if hands[p].size() > HAND:
		step = "discard"
	else:
		drawn = []
		_end_turn()


func _card(p: int, id: int) -> Dictionary:
	for c in hands[p]:
		if int(c["id"]) == id:
			return c
	return {}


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

## What a card is worth to a player building `t`: the more it helps, the higher.
static func worth(c: Dictionary, t: String) -> int:
	if c["suit"] == t:
		return 100 + int(c["rank"])
	if color(c["suit"]) != color(t):
		return -1
	return 0


## The gift: [who gets it, which card]. A card I don't need, to whoever it helps least.
func bot_give(p: int, care: float) -> Array:
	var others: Array = range(players()).filter(func(j): return j != p)
	if rng.randf() > care:
		return [others[rng.randi_range(0, others.size() - 1)], int(hands[p][rng.randi_range(0, hands[p].size() - 1)]["id"])]
	var t := target(p)
	var best := [others[0], int(hands[p][0]["id"])]
	var best_key := INF
	for c in hands[p]:
		var mine := worth(c, t)
		if mine >= 100:
			continue          # never give away my own suit
		for j in others:
			var theirs := worth(c, target(j))
			var key := float(theirs) * 3.0 + float(mine) - float(points_of(j, target(j))) * 0.01 - int(c["rank"]) * 0.001
			if key < best_key:
				best_key = key
				best = [j, int(c["id"])]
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
		# keep a strong second suit as a fallback (a wrong queen might want it)
		if c["suit"] != t and c["suit"] == _second_suit(p):
			key += 20
		if key < best_key:
			best_key = key
			best = c
	return int(best["id"])


func _second_suit(p: int) -> String:
	var t := target(p)
	var best := ""
	for s2 in SUITS:
		if s2 != t and (best == "" or points_of(p, s2) > points_of(p, best)):
			best = s2
	return best


## Keep a wrong queen if her suit is nearly as strong as the one being built.
func bot_keep_queen(p: int, care: float) -> bool:
	if rng.randf() > care:
		return rng.randf() < 0.5
	# Her suit becomes the plan if it's about as strong as my best unused suit.
	var mine := points_of(p, target(p)) if held[p].is_empty() else points_of(p, held[p]["suit"])
	return points_of(p, pending["suit"]) >= mine - 6


## A whole computer turn. Returns the moves made.
func bot_turn(p: int, care: float) -> Array:
	var moves: Array = []
	var guard := 0
	while phase == "play" and turn == p and guard < 20:
		guard += 1
		if can_call(p):
			var r := call_queen(p)
			moves.append({"t": "call", "r": r})
			if r.get("result") == "wrong":
				var k := bot_keep_queen(p, care)
				queen_choice(p, k)
				moves.append({"t": "queen_choice", "keep": k})
			continue
		if step == "start":
			if not draw_two(p):
				return moves
		elif step == "give":
			var gv := bot_give(p, care)
			give(p, gv[0], gv[1])
			moves.append({"t": "give", "to": gv[0], "id": gv[1]})
		elif step == "discard":
			discard_card(p, bot_discard(p, care))
	return moves
