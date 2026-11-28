class_name ReadingTable
extends RefCounted
## The Reading at the table before a run (docs/content_list.md § 42): a hand dealt from the run's seed, one vote per
## seat, a count-down that abstains the silent, the kept card's turn, and THE READER'S FAVOUR's second deal
## (§ 45). Pure state: the lobby draws it and sends its to_dict to guests; Readings holds the rows and the vote's rule.

## The seat's pick before it has voted, and the phases.
const NO_VOTE := -1
## An apprentice has no hands: she abstains from the first moment.
const ABSTAIN := -2
const VOTING := 0
const TURNING := 1
const DONE := 2
## A seat that has not voted in this long abstains; the kept card turns over for this long before the table closes.
const VOTE_SECONDS := 15.0
const TURN_SECONDS := 1.3
## Cards dealt: the table's hand, and the favour's second deal at level 1 and at level 2.
const HAND := 3
const FAVOUR_HAND: Array[int] = [3, 4]

var hand: Array[String] = []
var votes: Array[int] = []
var seats := 1
var left := VOTE_SECONDS
var phase := VOTING
var kept := -1
var turn_t := 0.0
var favour_level := 0
var favour_used := false
var unbuilt: Array[String] = Readings.UNBUILT ## rows never dealt (tests pass an empty list)
var open: Dictionary = {}
var rng := RandomNumberGenerator.new()


## A table dealt from `seed_value`: `open` is Profile.opened(), `seats` every seat (an apprentice counts).
static func make(seed_value: int, open_keys: Dictionary, seat_count: int, favour: int = 0,
		shelf: Array[String] = Readings.UNBUILT) -> ReadingTable:
	var t := ReadingTable.new()
	t.unbuilt = shelf
	t.rng.seed = seed_value
	t.open = open_keys
	t.seats = maxi(1, seat_count)
	t.favour_level = clampi(favour, 0, FAVOUR_HAND.size())
	t._deal(HAND)
	if t.hand.is_empty():
		t.phase = DONE
	return t


func _deal(n: int) -> void:
	hand = Readings.deal(rng, open, seats, n, unbuilt)
	var gone: Array[int] = []
	for i: int in range(votes.size()):
		if votes[i] == ABSTAIN:
			gone.append(i)
	votes.clear()
	for i: int in range(seats):
		votes.append(ABSTAIN if gone.has(i) else NO_VOTE)
	left = VOTE_SECONDS


## The key the table kept, "" while it has not or when nothing could be dealt.
func key() -> String:
	return hand[kept] if kept >= 0 and kept < hand.size() else ""


func empty() -> bool:
	return hand.is_empty()


func voted(seat: int) -> bool:
	return seat >= 0 and seat < votes.size() and votes[seat] != NO_VOTE


## Seat `seat` votes for hand index `idx`; a vote is final. False when it is not taken.
func vote(seat: int, idx: int) -> bool:
	if phase != VOTING or seat < 0 or seat >= seats or idx < 0 or idx >= hand.size() or voted(seat):
		return false
	votes[seat] = idx
	return true


## Seat `seat` abstains for good (an apprentice).
func abstain(seat: int) -> void:
	if seat >= 0 and seat < votes.size():
		votes[seat] = ABSTAIN


## A guest's clock between two sends: the count-down and the turn run on, the phase only follows the host.
func glide(delta: float) -> void:
	if phase == VOTING:
		left = maxf(left - delta, 0.0)
	elif phase == TURNING:
		turn_t = minf(turn_t + delta, TURN_SECONDS)


## The favour may be called once a run, by any seat, while voting.
func can_favour() -> bool:
	return phase == VOTING and favour_level > 0 and not favour_used


func favour() -> bool:
	if not can_favour():
		return false
	favour_used = true
	_deal(FAVOUR_HAND[favour_level - 1])
	return true


## Whole seconds on the count-down, for the words.
func seconds_left() -> int:
	return ceili(maxf(left, 0.0))


## The turn's progress, 0..1.
func turn_k() -> float:
	return clampf(turn_t / TURN_SECONDS, 0.0, 1.0)


func step(delta: float) -> void:
	if phase == VOTING:
		left -= delta
		var all := true
		for i: int in range(seats):
			all = all and voted(i)
		if all or left <= 0.0:
			left = maxf(left, 0.0)
			kept = Readings.vote(votes, seats)
			phase = TURNING
			turn_t = 0.0
	elif phase == TURNING:
		turn_t += delta
		if turn_t >= TURN_SECONDS:
			phase = DONE


func to_dict() -> Dictionary:
	return {"hand": hand.duplicate(), "votes": votes.duplicate(), "left": left, "phase": phase, "kept": kept,
		"turn": turn_t, "seats": seats, "fl": favour_level, "fu": favour_used}


## A guest's copy of the host's table (the host runs the clock; the guest only draws).
static func from_dict(d: Dictionary) -> ReadingTable:
	var t := ReadingTable.new()
	for k: Variant in d.get("hand", []):
		t.hand.append(str(k))
	for v: Variant in d.get("votes", []):
		t.votes.append(int(v))
	t.left = float(d.get("left", 0.0))
	t.phase = int(d.get("phase", DONE))
	t.kept = int(d.get("kept", -1))
	t.turn_t = float(d.get("turn", 0.0))
	t.seats = int(d.get("seats", 1))
	t.favour_level = int(d.get("fl", 0))
	t.favour_used = bool(d.get("fu", false))
	return t
