extends TestCase
## ArenaFateView: the chest reel over a wizard who opens a chest (`_draw_reveals`).


func test_a_spinning_reel_is_as_wide_as_the_longest_item_name() -> void:
	var widest := 0.0
	var longest := ""
	for i in Loot.count():
		var w := PixelFont.text_width(Loot.item_name(i), 1)
		if w > widest:
			widest = w
			longest = Loot.item_name(i)
	assert_eq(ArenaFateView._widest_item_name(), widest, "the spinning box fits %s" % longest)
	assert_true(ArenaFateView._widest_item_name() > PixelFont.text_width("ELIXIR", 1), "wider than a short name")


func test_the_reel_rolls_through_names_at_a_readable_rate() -> void:
	assert_true(ArenaFateView.REEL_NAME_RATE >= 4.0 and ArenaFateView.REEL_NAME_RATE <= 14.0,
		"a few names a second: slower than the tier names' 14, fast enough to read as a spin")
