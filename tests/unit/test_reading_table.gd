extends TestCase
## ReadingTable: the deal, the vote, the count-down, the turn and THE READER'S FAVOUR (game/logic/reading_table.gd).

const ALL: Array[String] = []


func _open() -> Dictionary:
	var o := {}
	for row: Array in Readings.ROWS:
		o[row[Readings.KEY]] = true
	return o


## The hand is dealt from the seed, three different open cards (all sixteen are dealt once the shelf is empty).
func _table(seed_value: int, seats: int, favour: int = 0) -> ReadingTable:
	return ReadingTable.make(seed_value, _open(), seats, favour, ALL)


func test_a_table_with_nothing_built_open_has_no_reading() -> void:
	var t := ReadingTable.make(1, {}, 2)
	assert_true(t.empty())
	assert_eq(t.phase, ReadingTable.DONE)
	assert_eq(t.key(), "")


func test_only_open_built_rows_are_dealt() -> void:
	var shelf: Array[String] = ["r_pent_1"] # every row is built now: a shelf of one stands for Readings.UNBUILT
	var t := ReadingTable.make(1, {"r_cups_1": true, "r_pent_1": true}, 1, 0, shelf)
	assert_eq(t.hand, ["r_cups_1"] as Array[String], "r_pent_1 is on the shelf, so only one card is dealt")


func test_the_hand_is_three_different_cards_from_the_seed() -> void:
	var a := _open_hand(7)
	assert_eq(a.size(), 3)
	assert_eq(a, _open_hand(7))
	assert_true(a != _open_hand(8))
	assert_eq(a[0] == a[1] or a[1] == a[2] or a[0] == a[2], false)


func _open_hand(seed_value: int) -> Array[String]:
	return _table(seed_value, 2).hand


func test_a_party_card_is_dealt_only_to_two_seats() -> void:
	var o := {"r_cups_2": true}
	assert_false(ReadingTable.make(1, o, 1, 0, ALL).hand.has("r_cups_2"))
	assert_true(ReadingTable.make(1, o, 2, 0, ALL).hand.has("r_cups_2"))


func test_votes_are_final_and_the_vote_rule_picks() -> void:
	var t := ReadingTable.make(3, {"r_cups_1": true}, 2)
	assert_true(t.vote(0, 0))
	assert_false(t.vote(0, 0), "a vote is final")
	assert_false(t.vote(5, 0), "no such seat")
	assert_false(t.vote(1, 9), "no such card")
	assert_eq(t.phase, ReadingTable.VOTING)
	assert_true(t.vote(1, 0))
	t.step(0.1)
	assert_eq(t.phase, ReadingTable.TURNING, "every seat has voted: it turns at once")
	assert_eq(t.key(), "r_cups_1")


func test_silence_abstains_after_fifteen_seconds_and_seat_one_breaks_a_tie() -> void:
	var t := ReadingTable.make(3, {"r_cups_1": true}, 3)
	t.hand = ["r_cups_1", "r_wands_1", "r_swords_1"] as Array[String]
	assert_true(t.vote(1, 2))
	assert_true(t.vote(0, 1))
	t.step(ReadingTable.VOTE_SECONDS - 1.0)
	assert_eq(t.phase, ReadingTable.VOTING)
	assert_eq(t.seconds_left(), 1)
	t.step(1.0)
	assert_eq(t.phase, ReadingTable.TURNING)
	assert_eq(t.key(), "r_wands_1", "1 against 1: seat 1's card")


func test_nobody_voting_keeps_the_first_card() -> void:
	var t := ReadingTable.make(3, {"r_cups_1": true}, 2)
	t.step(ReadingTable.VOTE_SECONDS + 0.1)
	assert_eq(t.kept, 0)


func test_the_turn_ends_the_table() -> void:
	var t := ReadingTable.make(3, {"r_cups_1": true}, 1)
	t.vote(0, 0)
	t.step(0.1)
	t.step(ReadingTable.TURN_SECONDS * 0.5)
	assert_eq(t.phase, ReadingTable.TURNING)
	assert_true(t.turn_k() > 0.4 and t.turn_k() < 1.0)
	t.step(ReadingTable.TURN_SECONDS)
	assert_eq(t.phase, ReadingTable.DONE)


func test_the_favour_deals_again_once_and_level_two_deals_four() -> void:
	var t := _table(5, 2, 0)
	assert_false(t.can_favour(), "not bought")
	for level: int in [1, 2]:
		var f := _table(5, 2, level)
		var before := f.hand.duplicate()
		f.vote(0, 0)
		assert_true(f.favour())
		assert_true(f.votes.all(func(v: int) -> bool: return v == ReadingTable.NO_VOTE), "the votes are cleared")
		assert_eq(f.left, ReadingTable.VOTE_SECONDS)
		assert_false(f.favour(), "once a run")
		assert_eq(f.hand.size(), ReadingTable.FAVOUR_HAND[level - 1])
		assert_eq(before.size(), ReadingTable.HAND)


func test_a_guest_copy_matches() -> void:
	var t := _table(5, 2, 1)
	t.vote(1, 0)
	var g := ReadingTable.from_dict(t.to_dict())
	assert_eq(g.hand, t.hand)
	assert_eq(g.votes, t.votes)
	assert_eq(g.phase, t.phase)
	assert_eq(g.seats, 2)


func test_an_apprentice_abstains_and_keeps_abstaining_after_the_favour() -> void:
	var t := _table(5, 2, 1)
	t.abstain(1)
	assert_true(t.voted(1))
	assert_true(t.vote(0, 1))
	t.step(0.1)
	assert_eq(t.phase, ReadingTable.TURNING, "the only human voted: nobody is waited for")
	assert_eq(t.kept, 1)
	var f := _table(5, 2, 1)
	f.abstain(1)
	assert_true(f.favour())
	assert_true(f.voted(1))
	assert_false(f.voted(0))


func test_a_guest_clock_runs_without_deciding() -> void:
	var g := ReadingTable.from_dict(_table(5, 2).to_dict())
	g.glide(4.0)
	assert_eq(g.seconds_left(), 11)
	g.glide(30.0)
	assert_eq(g.phase, ReadingTable.VOTING, "only the host closes the vote")
	assert_eq(g.left, 0.0)


func test_a_card_says_its_suit_and_number() -> void:
	assert_eq(ReadingCard.suit_of("r_pent_9"), "pent")
	assert_eq(ReadingCard.number_of("r_pent_9"), 9)
	assert_eq(ReadingCard.number_text("r_wands_1"), "A")
	assert_eq(ReadingCard.label_of("r_swords_10"), ["TEN", "SWORDS"] as Array[String])
	for row: Array in Readings.ROWS:
		var key: String = row[Readings.KEY]
		assert_true((row[Readings.NAME] as String).length() <= Readings.WORD_WIDTH, key + " name fits the card")
		var lines := ReadingCard.words_of(key)
		assert_true(lines.size() <= Readings.WORD_LINES)
		for line: String in lines:
			assert_true(line.length() <= Readings.WORD_WIDTH, key + " words fit")
