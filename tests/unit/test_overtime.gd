extends TestCase
## Overtime (`overtime`, docs/content_list.md § 49; WorldOvertime): offered once the run is won when the host's profile
## holds THE LAST LICH; seat 1 decides. The win is booked first (EV_RESULTS, EV_BOOKED), so a fall in Overtime loses
## nothing. The horde returns at act III's mix with an elite every ot_elite_every s and no boss, one ladder step harder
## each minute (ot_hp_step, ot_horde_step); at ot_minutes THE TOWER HOLDS and the run ends. Time and kills go on
## paying crystals; the best time at each step is kept on the profile (Profile.finish_overtime, ot_best).

const DT := 1.0 / 60.0
## The horde these worlds hold: a minute of Overtime at the full cap is a sim's work (sim_horde horde_overtime_4p),
## and no rule below hangs on the horde's size.
const SMALL_HORDE := 12.0


## A run at the Archlich's minute with `slots` invulnerable wizards; Overtime open when `open`. Its own Tuning: the
## tests below change enemy_cap, and the shared one must stay as every other test reads it.
func _ot_world(open: bool, slots: Array = [0, 1]) -> World:
	var w := World.new(slots, 3, Tuning.new())
	w.tune.enemy_cap = SMALL_HORDE
	w.phase = World.PH_FIGHT
	w.wave_time = w.tune.run_minutes * 60.0 + 42.0
	w.wave = w.final_minute()
	w._final_called = true
	w.ot_open = open
	for p: World.Player in w.players.values():
		p.invuln = 99999.0
	return w


## The Archlich slain by seat 0; returns the events of that kill.
func _slay(w: World) -> Array:
	var arch: World.Enemy = w.spawn_enemy(World.LICH, 0, Vector2(240, 120))
	w._make_final(arch)
	w.take_events()
	w._kill_enemy(arch, 0)
	return w.take_events()


## Steps the whole World for `secs` with no input; returns the events in order.
func _ot_step(w: World, secs: float) -> Array:
	var evs: Array = []
	for _i: int in int(round(secs / DT)):
		w.step(DT, {})
		evs.append_array(w.take_events())
	return evs


func _codes(evs: Array) -> Array:
	return evs.map(func(ev: Array) -> int: return int(ev[0]))


func _ot_events(evs: Array, what: int) -> Array:
	return evs.filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_OVERTIME and int(ev[3]) == what)


func test_no_offer_while_overtime_is_closed() -> void:
	var w := _ot_world(false)
	_slay(w)
	var evs := _ot_step(w, w.tune.victory_delay + 0.2)
	assert_true(_codes(evs).has(World.EV_GAMEOVER), "the run ends as it always did")
	assert_false(_codes(evs).has(World.EV_OVERTIME))
	assert_false(w.snapshot().has("ot"), "no Overtime row in the snapshot")


func test_the_offer_waits_for_seat_one() -> void:
	var w := _ot_world(true)
	_slay(w)
	var evs := _ot_step(w, w.tune.victory_delay + 0.2)
	assert_eq(_ot_events(evs, WorldOvertime.OTE_OFFER).size(), 1, "the victory banner offers Overtime")
	assert_eq(w.ot_state, WorldOvertime.OT_OFFER)
	evs = _ot_step(w, w.tune.ot_offer - 1.0)
	assert_false(_codes(evs).has(World.EV_GAMEOVER), "the offer holds the end")
	var row: PackedFloat32Array = w.snapshot()["ot"]
	assert_eq(int(row[WorldOvertime.F_STATE]), WorldOvertime.OT_OFFER, "every seat sees the offer")
	assert_true(row[WorldOvertime.F_LEFT] > 0.0 and row[WorldOvertime.F_LEFT] < 1.5, "and its clock")
	assert_eq(w.wave_time, w.tune.run_minutes * 60.0 + 42.0, "the clock stands while she decides")


func test_the_offer_runs_out_and_the_run_ends() -> void:
	var w := _ot_world(true)
	_slay(w)
	var evs := _ot_step(w, w.tune.victory_delay + w.tune.ot_offer + 0.3)
	assert_eq(_ot_events(evs, WorldOvertime.OTE_NO).size(), 1)
	assert_true(_codes(evs).has(World.EV_GAMEOVER))
	assert_eq(w.ot_state, WorldOvertime.OT_DECLINED)


func test_seat_one_says_no() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	assert_true(w.choose_overtime(false))
	assert_false(w.choose_overtime(true), "a choice is final")
	var evs := _ot_step(w, 0.1)
	assert_true(_codes(evs).has(World.EV_GAMEOVER), "the run ends at once")
	assert_false(_codes(evs).has(World.EV_BOOKED))


func test_the_win_is_booked_before_overtime_starts() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	assert_true(w.choose_overtime(true))
	var evs := w.take_events()
	var codes := _codes(evs)
	var res := codes.find(World.EV_RESULTS)
	var booked := codes.find(World.EV_BOOKED)
	var begin := codes.find(World.EV_OVERTIME)
	assert_true(res >= 0 and booked == res + 1 and begin > booked, "the record, the booking, then Overtime: %s" % [codes])
	var rec := Results.from_dict(evs[res][3])
	var moments: Array = rec.moments.map(func(m: Array) -> int: return int(m[1]))
	assert_true(moments.has(Results.M_ARCHLICH), "the booked record holds the win")
	assert_eq(float(evs[booked][1]), w.wave_time, "the run's time at the win")
	assert_eq(int(evs[booked][2]), w.total_kills())
	assert_eq(int(evs[booked][3]), w.total_score())
	assert_eq(int(evs[booked][4]), w.liches_slain)
	assert_eq(int(evs[begin][3]), WorldOvertime.OTE_BEGIN)
	assert_eq(int(evs[begin][4]), 1, "the first minute is step 1")
	assert_eq(w.ot_state, WorldOvertime.OT_ON)
	assert_false(w.won, "the fight is on again")
	assert_eq(w.record.used("overtime"), 0, "credited only where it acts (its horde, its steps)")


func test_each_minute_is_one_step_harder() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	var hp1 := WorldWaves._hp_scale(w)
	assert_eq(WorldOvertime.hp_mul(w), 1.0 + w.tune.ot_hp_step)
	assert_eq(WorldOvertime.horde_mul(w), 1.0 + w.tune.ot_horde_step)
	var evs := _ot_step(w, 60.5)
	var minute := _ot_events(evs, WorldOvertime.OTE_MINUTE)
	assert_eq(minute.size(), 1, "a minute banner at +1:00")
	assert_eq(int(minute[0][4]), 2)
	assert_eq(w.ot_step, 2)
	assert_near(WorldWaves._hp_scale(w) / hp1, (1.0 + 2.0 * w.tune.ot_hp_step) / (1.0 + w.tune.ot_hp_step), 0.0001,
		"+ot_hp_step enemy health a step")
	assert_eq(WorldOvertime.horde_mul(w), 1.0 + 2.0 * w.tune.ot_horde_step)
	assert_eq(w.wave, w.final_minute(), "the minutes stand: no new act, omen or boss")


## The coverage robot's row: "overtime" is credited where it acts, each group its horde sends and each step it climbs.
func test_overtime_is_credited_where_its_horde_returns_and_each_step() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	assert_eq(w.record.used("overtime"), 0)
	w.tune.enemy_cap = 0 # the cap holds the horde: only the step can credit
	_ot_step(w, 60.5)
	assert_eq(w.record.used("overtime"), 1, "the +1:00 step")
	w.tune.enemy_cap = 30
	_ot_step(w, 5.0)
	assert_true(w.record.used("overtime") > 1, "the horde returns: its groups")


func test_the_horde_is_act_three_with_an_elite_every_twenty_seconds_and_no_boss() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	w.tune.enemy_cap = 30
	var evs := _ot_step(w, w.tune.ot_elite_every * 3.0 + 0.5)
	var elites := evs.filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_ELITE).size()
	assert_eq(elites, 3, "an elite every ot_elite_every s")
	assert_false(_codes(evs).has(World.EV_BOSS), "no boss")
	assert_false(_codes(evs).has(World.EV_WAVE), "no new minute of the run")
	assert_true(w.boss == null)
	var plain := 0
	for e: World.Enemy in w.enemies:
		if not e.elite:
			plain += 1
			assert_true(Bestiary.horde_row(e.type).size() > 0, "a horde kind")
	assert_true(plain > 0, "the horde returns")
	assert_eq(Lore.act_of(w.wave - 1), 2, "act III's mix")


## The run's Reading still rules in Overtime, whose horde is its own (WorldWaves._overtime_horde): SEVEN OF SWORDS
## brings its elites twice as often, TEN OF SWORDS's foes join its groups.
func test_the_run_s_reading_rules_overtime_s_horde() -> void:
	var w := _ot_world(true)
	w.apply_reading("r_swords_7")
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	w.tune.enemy_cap = 30
	var used := w.record.used("r_swords_7")
	var evs := _ot_step(w, w.tune.ot_elite_every * 1.5 + 0.5)
	var elites := evs.filter(func(ev: Array) -> bool: return int(ev[0]) == World.EV_ELITE).size()
	assert_eq(elites, 3, "SEVEN OF SWORDS: an elite every ot_elite_every / 2 s")
	assert_eq(w.record.used("r_swords_7") - used, 3, "credited at each")
	var t := _ot_world(true)
	t.apply_reading("r_swords_10")
	t.tune.reading_swords_share = 1.0 # every roll offers its foes
	_slay(t)
	_ot_step(t, t.tune.victory_delay + 0.2)
	t.choose_overtime(true)
	t.take_events()
	t.tune.enemy_cap = 30
	_ot_step(t, 5.0)
	var swords := 0
	for e: World.Enemy in t.enemies:
		swords += 1 if e.type == Bestiary.SWORDS else 0
	for s: Dictionary in t.spawn_queue:
		swords += 1 if int(s.type) == Bestiary.SWORDS else 0
	assert_true(swords > 0, "TEN OF SWORDS: its foes in Overtime's groups")


func test_ten_minutes_end_with_the_tower_holds() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	w.tune.enemy_cap = 8
	w.ot_time = w.tune.ot_minutes * 60.0 - 0.5
	var evs := _ot_step(w, 1.0)
	assert_eq(_ot_events(evs, WorldOvertime.OTE_HOLDS).size(), 1, "THE TOWER HOLDS")
	assert_eq(w.ot_state, WorldOvertime.OT_HELD)
	assert_true(w.won)
	assert_eq(w.enemies.size(), 0, "the field clears")
	assert_false(_codes(evs).has(World.EV_GAMEOVER), "the banner stands a while")
	evs = _ot_step(w, w.tune.ot_hold + 0.2)
	var codes := _codes(evs)
	assert_true(codes.has(World.EV_GAMEOVER))
	var rec := Results.from_dict(evs[codes.find(World.EV_RESULTS)][3])
	assert_true(bool(rec.overtime.get("held", false)))
	assert_near(float(rec.overtime.get("secs", 0.0)), w.tune.ot_minutes * 60.0, 0.1)
	assert_eq(int(rec.overtime.get("step", 0)), int(w.tune.ot_minutes))


func test_a_fall_in_overtime_ends_the_run_and_keeps_the_win() -> void:
	var w := _ot_world(true, [0])
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	w.take_events()
	_ot_step(w, 30.0)
	var p: World.Player = w.players[0]
	p.invuln = 0.0
	p.lives = 1
	w.hurt_player(p, 99)
	var evs := _ot_step(w, 0.5)
	assert_true(_codes(evs).has(World.EV_GAMEOVER), "Overtime ends with the party")
	var rec := Results.from_dict(evs[_codes(evs).find(World.EV_RESULTS)][3])
	assert_false(bool(rec.overtime.get("held", true)))
	assert_near(float(rec.overtime.get("secs", 0.0)), 30.0, 0.6)


func test_the_snapshot_carries_overtime_to_the_guests() -> void:
	var w := _ot_world(true)
	_slay(w)
	_ot_step(w, w.tune.victory_delay + 0.2)
	w.choose_overtime(true)
	_ot_step(w, 75.0)
	var row: PackedFloat32Array = w.snapshot()["ot"]
	assert_eq(row.size(), WorldOvertime.FLOATS)
	assert_eq(int(row[WorldOvertime.F_STATE]), WorldOvertime.OT_ON, "her choice")
	assert_near(row[WorldOvertime.F_TIME], 75.0, 0.1)
	assert_eq(int(row[WorldOvertime.F_STEP]), 2)


## --overtime and the coverage robot: a fresh run staged straight into Overtime after a booked win.
func test_staging_starts_overtime_after_a_booked_win() -> void:
	var w := World.new([0, 1], 9)
	w.take_events()
	WorldOvertime.stage(w, 55.0)
	var codes := _codes(w.take_events())
	assert_true(codes.has(World.EV_RESULTS) and codes.has(World.EV_BOOKED) and codes.has(World.EV_OVERTIME))
	assert_eq(w.ot_state, WorldOvertime.OT_ON)
	assert_eq(w.ot_time, 55.0)
	assert_eq(w.wave, w.final_minute())
	var evs := _ot_step(w, 8.0)
	assert_eq(_ot_events(evs, WorldOvertime.OTE_MINUTE).size(), 1, "the +1:00 banner")


## --overtime=offer: a fresh run staged as just won; the offer opens once its short victory has run.
func test_staging_the_offer_opens_it_after_a_short_victory() -> void:
	var w := World.new([0], 9)
	w.take_events()
	WorldOvertime.stage_offer(w)
	assert_true(_codes(w.take_events()).has(World.EV_VICTORY), "the arena sees the win")
	assert_true(w.won)
	var evs := _ot_step(w, w.phase_t + WorldOvertime.STAGED_VICTORY + 0.2) # the doors open, then the short victory
	assert_eq(_ot_events(evs, WorldOvertime.OTE_OFFER).size(), 1)
	assert_eq(w.ot_state, WorldOvertime.OT_OFFER)
	assert_false(_codes(evs).has(World.EV_BOOKED), "nothing is booked before her yes")


## The lobby's step row (title.gd LOBBY_SEAL_ROW) holds Overtime's best after the step's name: the plate's form the
## row picks (ot_best_form: OVERTIME 10:00, OT 10:00, or the hourglass and 10:00 at the least) fits beside the longest
## rule and the multiplier with OT_BEST_GAP each side of the rule (a best there means the step was won: its prize is
## paid). WIZARD's row has room for the whole word; SEAL II's long rule takes the hourglass.
func test_the_step_row_holds_the_overtime_best() -> void:
	var title: GDScript = load("res://game/ui/title.gd")
	var box: Rect2 = title.LOBBY_SEAL_ROW
	var gap := int(title.OT_BEST_GAP)
	var best := Tuning.shared().ot_minutes * 60.0
	var forms := {}
	for level: int in range(Seals.MIN, Seals.MAX + 1):
		var t := Seals.row(level, true, 0)
		var x := 4 + int(title.STEP_ICON) + 3 + PixelFont.text_width(t[0], 1)
		var room := int(box.size.x) - 4 - PixelFont.text_width(t[2], 1) - PixelFont.text_width(t[1], 1)
		var form := int(title.ot_best_form(best, x, room))
		forms[level] = form
		var need := x + int(title.OT_PLATE_GAP) + int(title.ot_plate_width(form, best)) + gap + PixelFont.text_width(t[1], 1) \
			+ gap + PixelFont.text_width(t[2], 1) + 4
		assert_true(need <= int(box.size.x), "%s row with its best is %d px wide" % [Seals.title(level), need])
	assert_eq(forms[0], 0, "WIZARD: OVERTIME 10:00")
	assert_eq(title.ot_best_words(0, best), "OVERTIME 10:00")
	assert_eq(forms[3], (title.OT_BEST_FORMS as Array).size() - 1, "SEAL II: the hourglass and the clock")
	assert_eq(title.ot_best_words(forms[3], best), "10:00")


func test_the_profile_keeps_the_best_overtime_time_at_each_step() -> void:
	var p := Profile.new()
	var c0 := p.crystals
	var paid := p.finish_overtime({"seconds": 451.0, "kills": 900, "seal": 3, "score": 500})
	assert_eq(paid, int(451.0 / Profile.CRYSTAL_SECONDS) + 900 / Profile.CRYSTAL_KILLS, "time and kills pay crystals")
	assert_eq(p.crystals, c0 + paid)
	assert_eq(p.overtime_best(3), 451.0)
	assert_eq(p.runs, 0, "Overtime is no new run")
	assert_eq(p.kills_total, 900)
	p.finish_overtime({"seconds": 200.0, "kills": 10, "seal": 3})
	assert_eq(p.overtime_best(3), 451.0, "the best is kept")
	p.finish_overtime({"seconds": 90.0, "kills": 10, "seal": 0})
	assert_eq(p.overtime_best(0), 90.0)
	assert_eq(p.overtime_best(5), 0.0)
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	assert_eq(back.overtime_best(3), 451.0, "a save round trip")
	assert_eq(back.overtime_best(0), 90.0)
	assert_true(Profile.from_dict({"ot_best": {"3": []}}) == null, "a damaged best is damage")


func test_the_profile_opens_overtime_with_the_last_lich() -> void:
	var p := Profile.new()
	assert_false(bool(p.bonuses().get("overtime", true)), "closed on a new profile")
	p.deeds["ARCHLICH"] = true
	assert_true(bool(p.bonuses().get("overtime", false)), "THE LAST LICH opens it")
	var w := World.new([0], 3)
	w.apply_meta(p.bonuses())
	assert_true(w.ot_open)


## The arena books the win at EV_BOOKED and Overtime's own pay at the end, never a second run.
func test_the_arena_books_the_win_then_overtime() -> void:
	var was: Profile = Save.profile
	var was_run: Dictionary = G.last_run
	Save.profile = Profile.new()
	var a := Arena.new()
	a.world = World.new([0], 3)
	a.seal = 2
	a.victory = true
	ArenaOvertime.on_booked(a, [World.EV_BOOKED, 960.0, 500, 12345, 3])
	assert_true(a.run_booked)
	assert_eq(Save.profile.runs, 1)
	assert_eq(Save.profile.wins, 1, "the win is booked")
	assert_eq(G.last_run.result, "win")
	var c0 := Save.profile.crystals
	var e0 := a.crystals_earned
	ArenaOvertime.book_overtime(a, 451.0, 900, 23456)
	assert_eq(Save.profile.runs, 1, "no second run")
	assert_eq(Save.profile.wins, 1)
	var pay := int(451.0 / Profile.CRYSTAL_SECONDS) + 900 / Profile.CRYSTAL_KILLS
	assert_eq(Save.profile.crystals, c0 + pay)
	assert_eq(a.crystals_earned, e0 + pay, "the results screen counts it")
	assert_eq(Save.profile.overtime_best(2), 451.0)
	assert_eq(Save.profile.high_score, 23456)
	ArenaOvertime.book_overtime(a, 2000.0, 5000, 99999)
	assert_eq(Save.profile.crystals, c0 + pay, "once")
	assert_false(Save.write(), "a scripted run never writes")
	Save.profile = was
	G.last_run = was_run
	a.root.free()
	a.free()


# ------------------------------------------------------------ the omens --

## Plays nothing while a test arena lives (test_minute_banner's way); _free_arena gives the sounds back.
var _sounds := {}


func _arena() -> Arena:
	if _sounds.is_empty():
		_sounds = Sfx._streams
		Sfx._streams = {}
	var a := Arena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.hud = Node2D.new()
	a.time = 10.0
	var w := PackedFloat32Array()
	w.resize(World.W_FLOATS)
	w[World.W_READING] = -1
	a.vw = w
	return a


func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if is_instance_valid(v) and v is Node and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
	if not _sounds.is_empty():
		Sfx._streams = _sounds
		_sounds = {}


## Whether every character of `s` is one the pixel font draws.
func _font_has(s: String) -> bool:
	for ch: String in s:
		if ch != " " and not PixelFont.GLYPHS.has(ch):
			return false
	return true


## The omen of each Overtime step (Lore.overtime_line), step 1 first; past the ladder's ends the nearest one.
func test_each_overtime_step_has_its_omen() -> void:
	var want: Array[String] = ["THE HORDE RETURNS", "THE COMET WILL NOT SET", "THE DEAD KEEP COMING",
		"MORVANE'S ASHES STIR", "THE CANDLES BURN BLACK", "THE BELLS TOLL ON THEIR OWN", "THE STAIR RUNS WITH WAX",
		"THE STARS FALL LIKE ASH", "THE WALLS BEGIN TO CRACK", "HOLD UNTIL DAWN"]
	assert_eq(Lore.OVERTIME_LINES, want)
	assert_eq(Lore.OVERTIME_LINES.size(), int(Tuning.new().ot_minutes), "one omen a minute")
	for step: int in range(1, want.size() + 1):
		assert_eq(Lore.overtime_line(step), want[step - 1], "step %d" % step)
		assert_true(_font_has(Lore.overtime_line(step)), Lore.overtime_line(step))
	assert_eq(Lore.overtime_line(0), want[0])
	assert_eq(Lore.overtime_line(11), want[9])


## Under the omen: the step's numbers (Tuning ot_hp_step, ot_horde_step) in the omen's ink, then the minutes left in
## gold; the tenth says THE LAST MINUTE.
func test_the_omen_line_says_the_step_s_numbers_and_the_minutes_left() -> void:
	var t := Tuning.new()
	assert_eq(ArenaOvertime.ot_omen_line(2, t), [["FOES +16% HEALTH  -  HORDE +10%", ArenaFateView.OMEN_INK],
		["HOLD 9 MORE MINUTES", ArenaOvertime.GOLD]])
	assert_eq(ArenaOvertime.ot_omen_line(1, t), [["FOES +8% HEALTH  -  HORDE +5%", ArenaFateView.OMEN_INK],
		["HOLD 10 MORE MINUTES", ArenaOvertime.GOLD]])
	assert_eq(ArenaOvertime.ot_omen_line(9, t)[1], ["HOLD 2 MORE MINUTES", ArenaOvertime.GOLD])
	assert_eq(ArenaOvertime.ot_omen_line(10, t), [["FOES +80% HEALTH  -  HORDE +50%", ArenaFateView.OMEN_INK],
		["THE LAST MINUTE", ArenaOvertime.GOLD]])


## Curtis (4 Dec): a new minute of Overtime says its omen, never its number: the minute banners' look
## (ArenaFateView.omen_banner: the omen at 2x in ember over its line), waiting for a banner up. Every step's fits the
## band with the run minutes' margin.
func test_an_overtime_minute_says_its_omen_not_its_number() -> void:
	var a := _arena()
	ArenaOvertime.on_event(a, [World.EV_OVERTIME, 0.0, 0.0, WorldOvertime.OTE_MINUTE, 2])
	assert_eq(a.banner.text, "THE COMET WILL NOT SET", "the omen is the title")
	assert_true(a.banner.has("foes"), "an omen banner (ArenaFateView._draw_omen)")
	assert_eq(a.banner.line, ArenaOvertime.ot_omen_line(2, Tuning.shared()))
	assert_eq(a.banner.color, ArenaOvertime.EMBER)
	assert_eq(a.banner.t, ArenaFateView.MINUTE_SECS)
	for d: String in "0123456789":
		assert_false(String(a.banner.text).contains(d), "no number in the title")
	assert_false(String(a.banner.text).contains("STEP"))
	ArenaFateView._banner(a, "RESPITE", "", Color.GREEN, 3.0)
	ArenaOvertime.on_event(a, [World.EV_OVERTIME, 0.0, 0.0, WorldOvertime.OTE_MINUTE, 3])
	assert_eq(a.banner.text, "RESPITE", "never cut short")
	assert_eq(String(a._banner_queue[0].text), "THE DEAD KEEP COMING", "the omen comes next")
	_free_arena(a)
	for step: int in range(1, int(Tuning.shared().ot_minutes) + 1):
		var b := {"text": Lore.overtime_line(step), "line": ArenaOvertime.ot_omen_line(step, Tuning.shared()), "foes": []}
		var width := ArenaFateView.omen_width(b)
		assert_true(width <= 480.0 - 2.0 * ArenaFateView.OMEN_MARGIN, "step %d fits: %.0f px" % [step, width])


## Overtime begins: OVERTIME's card (THE WIN IS BOOKED), then the step's omen after it; the card does not say the
## omen first. A staged Overtime (--overtime=SECONDS) begins at its own step and says that step's omen.
func test_overtime_begins_with_its_card_then_the_first_omen() -> void:
	var a := _arena()
	ArenaOvertime.on_event(a, [World.EV_OVERTIME, 0.0, 0.0, WorldOvertime.OTE_BEGIN, 1])
	assert_eq(a.banner.text, "OVERTIME")
	assert_eq(a.banner.act, "THE WIN IS BOOKED")
	assert_false(String(a.banner.sub).contains(Lore.overtime_line(1)), "the omen is not said twice")
	assert_eq(a._banner_queue.size(), 1)
	assert_eq(String(a._banner_queue[0].text), "THE HORDE RETURNS")
	assert_eq(a._banner_queue[0].line, ArenaOvertime.ot_omen_line(1, Tuning.shared()))
	_free_arena(a)
	var w := World.new([0, 1], 9)
	w.take_events()
	WorldOvertime.stage(w, 130.0)
	var begin := _ot_events(w.take_events(), WorldOvertime.OTE_BEGIN)
	assert_eq(begin.size(), 1)
	assert_eq(int(begin[0][4]), 3, "the staged step")
	assert_eq(w.ot_step, 3)
	assert_near(w.ot_time, 130.0, 0.001)
