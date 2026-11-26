class_name SSRng
extends RefCounted
## A tiny random number generator (mulberry32) that gives the same numbers in the
## app and on the server (server/functions/see-saw/engine.ts has the twin). Two
## players with the same seed get the same cards, places and questions.

const M := 0xFFFFFFFF

var state := 0


func _init(seed_value: int = 0) -> void:
	state = seed_value & M


## 32-bit multiply that keeps the low 32 bits (Math.imul in TypeScript), without overflow.
static func imul(a: int, b: int) -> int:
	a &= M
	b &= M
	var lo := a * (b & 0xFFFF)
	var hi := ((a * (b >> 16)) & 0xFFFF) << 16
	return (lo + hi) & M


## The next whole number from 0 to 4294967295.
func next_u32() -> int:
	state = (state + 0x6D2B79F5) & M
	var t := state
	t = imul(t ^ (t >> 15), t | 1)
	t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M)) & M
	return (t ^ (t >> 14)) & M


func randf() -> float:
	return next_u32() / 4294967296.0


func randi_range(lo: int, hi: int) -> int:
	if hi < lo:
		return lo
	return lo + next_u32() % (hi - lo + 1)


## The seed for one round: the game's seed, the level, which try at that level,
## and whether it's the bonus question (kind 1).
static func round_seed(game_seed: int, level: int, attempt: int, kind: int) -> int:
	var h := game_seed & M
	h = imul(h ^ level, 0x9E3779B1)
	h = imul(h ^ attempt, 0x85EBCA77)
	h = imul(h ^ kind, 0xC2B2AE3D)
	return (h ^ (h >> 16)) & M
