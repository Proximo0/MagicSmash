class_name ArenaOvertime
extends RefCounted
## Arena: Overtime on screen and in the profile (WorldOvertime; docs/content_list.md § 49). Once the victory
## countdown has run, the offer stands over the arena on every seat's screen: OVERTIME?, what it is, seat 1's two
## buttons in her own pad's or keys' pictures (Glyphs confirm, back) and a clock running out; seat 1 answers
## (handle_input, on the host) and every seat sees her answer: Overtime's card, or the results. In Overtime each minute's
## banner says its omen (Lore.overtime_line) with the step's numbers and the minutes left under it, never the minute's
## number; a plate beside the run clock counts Overtime's time and steps, and at +10:00 THE TOWER
## HOLDS: a gold card in rays of light over fireworks. The win is booked at EV_BOOKED as a game over would book it
## (ArenaEvents.book_run_once); Overtime's own time and kills are booked at its end (book_overtime) or a quit
## (book_now). Static helpers; `a` is the Arena that owns the state (a.vot: the snapshot's "ot" row; a.ot: the view's
## bookkeeping, {win, paid, pay, held_t, fired, note_t}).

## The offer's panel, how long it takes to drop in, s, and its two buttons (yes left, no right).
const PANEL := Rect2(108, 58, 264, 122)
const DROP := 0.3
const YES_BOX := Rect2(124, 128, 110, 15)
const NO_BOX := Rect2(246, 128, 110, 15)
## "ONLY P1 DECIDES" shows this long after another seat pressed, s.
const NOTE_SECS := 1.6
## The colours: the Archlich's pink (the offer, the card, the plate), the ember of each minute, THE TOWER's gold.
const PINK := Color("ff4df2")
const EMBER := Color("ff6a4d")
const GOLD := Color("ffd94d")
const PALE := Color("fff6d0")
const GREEN := Color("8bff9e")
## The plate beside the run clock: its words' widest form and the steps' pips (one per Overtime minute).
const PLATE_WIDEST := "OVERTIME 00:00"
const PIP_W := 3
## THE TOWER HOLDS: its card's band (high, so the wizards at the screen's middle stand in view under it), its rays,
## and the fireworks round the party under it (bursts a second, their colours).
const HOLD_BAND := Rect2(34, 36, 412, 80)
const RAYS := 14
const RAY_ALPHA := 0.16
const FIREWORKS := 5.0
const FIRE_COLORS: Array[Color] = [Color("ffd94d"), Color("ff4df2"), Color("4dfff0"), Color("8bff9e"), Color("fff6d0")]


## Overtime's state on this screen (WorldOvertime.OT_*): OT_NONE until the snapshot carries the row.
static func state(a: Arena) -> int:
	return int(a.vot[WorldOvertime.F_STATE]) if a.vot.size() >= WorldOvertime.FLOATS else WorldOvertime.OT_NONE


## True while the offer is up (seat 1 decides; the bombs are muted on this machine).
static func offer_up(a: Arena) -> bool:
	return state(a) == WorldOvertime.OT_OFFER and not a.game_over


static func _tune(a: Arena) -> Tuning:
	return a.world.tune if a.world != null else Tuning.shared()


# =========================================================== EVENTS ===

## EV_OVERTIME: a = WorldOvertime.OTE_*, b = the offer's seconds or the step.
static func on_event(a: Arena, ev: Array) -> void:
	var step := int(ev[4])
	match int(ev[3]):
		WorldOvertime.OTE_OFFER:
			a._banner_queue.clear() # the offer is the one thing on screen: a banner up slides away
			a.banner.t = minf(float(a.banner.t), 0.3)
			Sfx.play("bell_toll", -3.0, 0.85)
			Sfx.play("whisper", -6.0)
		WorldOvertime.OTE_NO:
			Sfx.play("page_turn", -4.0)
		WorldOvertime.OTE_BEGIN:
			a.victory = false # the fight is on again: the clock, the step plate, the pause
			a._banner_queue.clear()
			a.banner = {"text": "OVERTIME", "sub": "EVERY MINUTE, ONE STEP HARDER", "t": 3.2, "max": 3.2, "color": PINK,
				"act": "THE WIN IS BOOKED"}
			ArenaFateView.omen_banner(a, Lore.overtime_line(step), ot_omen_line(step, _tune(a)), EMBER) # after the card
			Sfx.play("gong")
			Sfx.play("boss_roar", -5.0, 0.8)
			Sfx.music(ArenaFateView._act_music(a))
			a.screen_flash = Color(PINK, 0.45)
			a._add_shake(6.0)
			for q: Dictionary in a.vp.values():
				a.fx.ring(q.pos as Vector2, 2.0, 34.0, 0.5, PINK, 2.0)
		WorldOvertime.OTE_MINUTE:
			# The minute's omen, never its number (the run minutes' look, ArenaFateView.omen_banner), its line under it.
			ArenaFateView.omen_banner(a, Lore.overtime_line(step), ot_omen_line(step, _tune(a)), EMBER)
			Sfx.play("gong", -3.0, 1.15)
			Sfx.play("wave_start", -4.0)
		WorldOvertime.OTE_HOLDS:
			a.victory = true # the countdown to the results, as at the Archlich's fall
			a.ot["held_t"] = a.time
			a.ot["fired"] = 0
			a._banner_queue.clear()
			a.banner.t = 0.0
			Sfx.play("victory")
			Sfx.play("bell_toll", -2.0)
			Sfx.music("music_title")
			a.screen_flash = Color(GOLD, 0.6)
			a._add_shake(8.0)
			for q: Dictionary in a.vp.values():
				a.fx.level_up(q.pos as Vector2, GOLD)


## The line under an Overtime minute's omen: the step's numbers (Tuning ot_hp_step, ot_horde_step) in the omen's ink,
## then the minutes left in gold (THE LAST MINUTE on the last step).
static func ot_omen_line(step: int, t: Tuning) -> Array:
	var left := int(t.ot_minutes) - step + 1
	var hold := "THE LAST MINUTE" if left <= 1 else "HOLD %d MORE MINUTES" % left
	var foes := "FOES +%d%% HEALTH  -  HORDE +%d%%" % [roundi(t.ot_hp_step * step * 100.0), roundi(t.ot_horde_step * step * 100.0)]
	return [[foes, ArenaFateView.OMEN_INK], [hold, GOLD]]


## EV_BOOKED: Overtime begins and the win is booked now, as a game over would book it (EV_RESULTS came just before).
static func on_booked(a: Arena, ev: Array) -> void:
	a.ot["win"] = {"seconds": float(ev[1]), "kills": int(ev[2]), "score": int(ev[3])}
	ArenaEvents.book_run_once(a, {"score": int(ev[3]), "seconds": float(ev[1]), "kills": int(ev[2]), "liches": int(ev[4]),
		"won": true, "results": a.results})


## EV_GAMEOVER after a booked win (ArenaEvents, before its own booking): the run stays a victory on screen, and
## Overtime's part is booked: its own time and kills from the run's record (EV_RESULTS came just before it), else the
## event's numbers less the win's.
static func on_gameover(a: Arena, ev: Array) -> void:
	var win: Dictionary = a.ot.get("win", {})
	if win.is_empty():
		return
	a.victory = true
	var ot: Dictionary = a.results.overtime if a.results != null else {}
	book_overtime(a, float(ot.get("secs", float(ev[1]) - float(win.seconds))), int(ot.get("kills", int(ev[2]) - int(win.kills))),
		int(ev[3]))


## Overtime's own `secs` and `kills` pay crystals and keep the step's best time (Profile.finish_overtime); `score`, the
## run's final, can raise the best scores. Once; never a second run.
static func book_overtime(a: Arena, secs: float, kills: int, score: int) -> void:
	if (a.ot.get("win", {}) as Dictionary).is_empty() or bool(a.ot.get("paid", false)):
		return
	a.ot["paid"] = true
	var pay := Save.profile.finish_overtime({"seconds": secs, "kills": kills, "seal": a.seal, "score": score,
		"daily": Net.daily})
	a.ot["pay"] = pay
	a.crystals_earned += pay
	G.last_score = maxi(G.last_score, score)
	G.high_score = Save.profile.high_score
	Save.write()


## A quit or the window closing in Overtime (Arena._book_run_now): its part as it stands.
static func book_now(a: Arena) -> void:
	if a.world == null or a.game_over or (a.ot.get("win", {}) as Dictionary).is_empty():
		return
	var ot := WorldOvertime.record_of(a.world)
	book_overtime(a, float(ot.get("secs", 0.0)), int(ot.get("kills", 0)), a.world.total_score())


# ============================================================ INPUT ===

## Seat 1's answer while the offer is up: her confirm says yes, her back says no (a tap on a button says either). Any
## other seat's press shows who decides. True when the press was the offer's.
static func handle_input(a: Arena, event: InputEvent) -> bool:
	if not offer_up(a) or a.paused:
		return false
	var dev := PlayerInput.confirm_device(event)
	var yes := dev != Arena.NO_DEVICE
	var no := not yes and PlayerInput.back_pressed(event)
	if not yes and not no and ((event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
		var at: Vector2 = event.position
		yes = YES_BOX.grow(2).has_point(at)
		no = NO_BOX.grow(2).has_point(at)
		dev = G.DEV_KBM
	if not yes and not no:
		return false
	if not yes:
		dev = Arena._pause_device(event)
	if not a.is_host or a.world == null or not a._may_end_run(dev):
		a.ot["note_t"] = a.time # a guest, or another seat: seat 1 decides
		return true
	if a.world.choose_overtime(yes):
		Sfx.play("menu_select")
		for r: Dictionary in Net.my_slots():
			PlayerInput.swallow_bomb(int(r.device)) # the button that said yes is still down: it is no Nova
	return true


# ========================================================== DRAWING ===

## The HUD's part (ArenaHud._draw_hud, over the banners): the offer, Overtime's plate, THE TOWER HOLDS.
static func draw_hud(a: Arena, ci: CanvasItem, dark: Color) -> void:
	if a.game_over:
		return
	match state(a):
		WorldOvertime.OT_OFFER:
			_draw_offer(a, ci, dark)
		WorldOvertime.OT_ON:
			_draw_plate(a, ci, dark)
		WorldOvertime.OT_HELD:
			_draw_holds(a, ci, dark)


## The offer: a panel drops in over the field; its clock bar drains; seat 1's buttons in her own pictures.
static func _draw_offer(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var total := maxf(_tune(a).ot_offer, 0.1)
	var left := clampf(a.vot[WorldOvertime.F_LEFT], 0.0, total)
	var k := clampf((total - left) / DROP, 0.0, 1.0)
	var drop := pow(1.0 - k, 3.0) * -(PANEL.end.y + 8.0)
	ci.draw_rect(Rect2(Vector2.ZERO, G.SCREEN), Color(0.03, 0.0, 0.08, 0.45 * k))
	var r := PANEL
	r.position.y += drop
	Occult.frame(ci, r, a.time)
	Occult.candle(ci, Vector2(r.position.x - 12, r.end.y), a.time, 0.0, 10)
	Occult.candle(ci, Vector2(r.end.x + 12, r.end.y), a.time, 2.0, 10)
	var y := r.position.y
	PixelFont.draw_centered(ci, "THE ARCHLICH IS DUST.  THE HORDE IS NOT.", 240, y + 8, 1, Color(PINK, 0.9), Occult.INK)
	var title := "OVERTIME?"
	var tw := PixelFont.text_width(title, 3)
	PixelFont.draw(ci, title, Vector2(240 - tw / 2.0 + 2, y + 21), 3, dark)
	PixelFont.draw_gradient(ci, title, Vector2(240 - tw / 2.0, y + 19), 3, Color.WHITE, PINK, a.time * 4.0, 1.0)
	PixelFont.draw_centered(ci, "TEN MORE MINUTES, EACH ONE HARDER", 240, y + 46, 1, Occult.BONE, Occult.INK)
	PixelFont.draw_centered(ci, "YOUR WIN IS ALREADY BOOKED", 240, y + 56, 1, GREEN, Occult.INK)
	var seat := a._first_seat()
	var family := Glyphs.seat_family(seat)
	_draw_button(a, ci, YES_BOX.position + Vector2(0, drop), [&"confirm", "FIGHT ON"], family, true)
	_draw_button(a, ci, NO_BOX.position + Vector2(0, drop), [&"back", "END THE RUN"], family, false)
	# The clock: a bar that drains, ember in its last three seconds.
	var urgent := left <= 3.0
	var bc := EMBER if urgent else PINK
	var bar := Rect2(r.position.x + 24, y + 100, r.size.x - 48, 3)
	ci.draw_rect(bar.grow(1), Occult.INK)
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * left / total, bar.size.y)), bc)
	var who := "P%d DECIDES  %d" % [seat + 1, ceili(left)]
	var wc := G.player_color(seat).lightened(0.35)
	if a.time - float(a.ot.get("note_t", -10.0)) < NOTE_SECS:
		who = "ONLY P%d DECIDES" % (seat + 1)
		wc = Color("ff8a8a")
	elif urgent and int(a.time * 4.0) % 2 == 0:
		wc = Color.WHITE
	PixelFont.draw_centered(ci, who, 240, y + 108, 1, wc, Occult.INK)


## One of the offer's buttons at `at` (its box YES_BOX's size): a plate, the button's picture and its words.
static func _draw_button(a: Arena, ci: CanvasItem, at: Vector2, parts: Array, family: int, lit: bool) -> void:
	var box := Rect2(at, YES_BOX.size)
	if lit:
		Occult.highlight(ci, box, a.time)
	else:
		ci.draw_rect(box, Color(1, 1, 1, 0.05))
		ci.draw_rect(box, Color(Occult.DEEP, 0.8), false, 1.0)
	var words: Array = parts if not G.touch_active else [str(parts[1])]
	Glyphs.draw_hint_centered(ci, box.get_center().x, box.position.y + 4, words, family, GOLD if lit else Occult.DIM,
		Occult.INK)


## Overtime's plate, hung right of the level-and-clock pill (where the lull's would hang): its clock, a pip for each
## step (the current one blinking), and the minute's progress along its foot.
static func _draw_plate(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var t := _tune(a)
	var secs := a.vot[WorldOvertime.F_TIME]
	var step := int(a.vot[WorldOvertime.F_STEP])
	var steps := int(t.ot_minutes)
	var pw := PixelFont.text_width("LV %d" % a.party_level, 1) + 6 + PixelFont.text_width(ArenaFateView._clock(a.run_t), 1) + 8
	var py := 234.0 if a.boss_f > 0.0 else G.SCREEN.y - 13.0
	var lx := floorf(240.0 - pw / 2.0) + pw + 4.0
	var tw := PixelFont.text_width(PLATE_WIDEST, 1)
	var rw := tw + 8 + steps * (PIP_W + 1) + 3
	var into := fmod(secs, 60.0)
	var hot := into > 55.0 # the step is about to climb
	var pulse := 0.5 + 0.5 * sin(a.time * (10.0 if hot else 3.0))
	var c := PINK.lerp(EMBER, pulse) if hot else PINK
	ci.draw_rect(Rect2(lx - 1, py - 1, rw + 2, 14), Color(c, 0.3 + 0.3 * pulse))
	ci.draw_rect(Rect2(lx, py, rw, 12), Color(dark, 0.95))
	PixelFont.draw(ci, "OVERTIME " + ArenaFateView._clock(secs), Vector2(lx + 4, py + 3), 1, c, dark)
	var px := lx + 4 + tw + 4
	for i: int in range(steps):
		var pc := Color(Occult.DEEP, 0.8)
		if i < step - 1:
			pc = c
		elif i == step - 1:
			pc = c if int(a.time * 3.0) % 2 == 0 else Color.WHITE
		ci.draw_rect(Rect2(px + i * (PIP_W + 1), py + 3, PIP_W, 6), pc)
	ci.draw_rect(Rect2(lx + 1, py + 11, (rw - 2) * into / 60.0, 1), c)


## THE TOWER HOLDS: rays of gold behind a framed card, its words at the largest size, fireworks over the party.
static func _draw_holds(a: Arena, ci: CanvasItem, dark: Color) -> void:
	var held := float(a.ot.get("held_t", a.time))
	if held > a.time:
		held = a.time # an older arena's clock
	var k := a.time - held
	var alpha := clampf(k / 0.35, 0.0, 1.0)
	_fireworks(a, k)
	var mid := HOLD_BAND.get_center()
	for i: int in range(RAYS):
		var ang := a.time * 0.35 + TAU * i / RAYS
		var e := mid + Vector2.from_angle(ang) * 320.0
		var side := Vector2.from_angle(ang + PI / 2.0) * 16.0
		ci.draw_colored_polygon(PackedVector2Array([mid, e + side, e - side]), Color(GOLD, RAY_ALPHA * alpha))
	ci.draw_rect(Rect2(0, HOLD_BAND.position.y - 7, G.SCREEN.x, HOLD_BAND.size.y + 14), Color(0.02, 0.0, 0.05, 0.62 * alpha))
	if alpha < 0.99:
		return
	Occult.frame(ci, HOLD_BAND, a.time)
	Occult.candle(ci, Vector2(HOLD_BAND.position.x + 14, HOLD_BAND.end.y - 4), a.time, 0.0, 9)
	Occult.candle(ci, Vector2(HOLD_BAND.end.x - 14, HOLD_BAND.end.y - 4), a.time, 3.0, 9)
	var t := _tune(a)
	PixelFont.draw_centered(ci, "OVERTIME  %s  -  %s" % [ArenaFateView._clock(t.ot_minutes * 60.0), Seals.title(a.seal)], 240,
		HOLD_BAND.position.y + 8, 1, Color(GOLD, 0.9), Occult.INK)
	var title := "THE TOWER HOLDS"
	var tw := PixelFont.text_width(title, 4)
	var at := Vector2(240 - tw / 2.0, HOLD_BAND.position.y + 22)
	PixelFont.draw(ci, title, at + Vector2(2, 2), 4, dark)
	PixelFont.draw_gradient(ci, title, at, 4, Color.WHITE, GOLD, a.time * 3.0, 1.0)
	PixelFont.draw_centered(ci, "THE HORDE IS BROKEN.  THE WIZARDS STAND.", 240, HOLD_BAND.position.y + 60, 1, PALE,
		Occult.INK)


## Fireworks while THE TOWER HOLDS: FIREWORKS bursts a second in view under the card, round the party, in turn's
## colours, each a star of sparks that falls, a flash and a ring.
static func _fireworks(a: Arena, k: float) -> void:
	var due := int(k * FIREWORKS) + 1
	var fired := int(a.ot.get("fired", 0))
	while fired < due:
		fired += 1
		var p := a.cam + Vector2(a._fx_rng.randf_range(40.0, 440.0), a._fx_rng.randf_range(HOLD_BAND.end.y + 22.0, G.SCREEN.y - 24.0))
		var col: Color = FIRE_COLORS[fired % FIRE_COLORS.size()]
		a.fx.burst(p, 36, 150.0, 1.1, 2.0, Color.WHITE, col, true, 60.0, true)
		a.fx.flash(p, 22.0, col, 0.2)
		a.fx.ring(p, 2.0, 34.0, 0.5, col, 1.0)
		Sfx.play("explode", -12.0, a._fx_rng.randf_range(1.4, 1.8), 0.08)
	a.ot["fired"] = fired


# ========================================================== RESULTS ===

## The results' title when THE TOWER HELD ("" otherwise: the title stays its own).
static func results_title(a: Arena) -> String:
	if a.results != null and bool(a.results.overtime.get("held", false)):
		return "THE TOWER HOLDS"
	return ""


## The results' line under the title after Overtime: the win's time and Overtime's ("" when none was played).
static func results_sub(a: Arena) -> String:
	var win: Dictionary = a.ot.get("win", {})
	if win.is_empty():
		return ""
	var secs := a.run_t - float(win.seconds)
	if a.results != null and a.results.overtime.has("secs"):
		secs = float(a.results.overtime.secs)
	return "WON AT %s  +  OVERTIME %s    TEAM SCORE %07d" % [ArenaFateView._clock(float(win.seconds)), ArenaFateView._clock(secs),
		a.final_score]


## What the pay line adds: Overtime's crystals, the Daily Draw's first of the day.
static func pay_words(a: Arena) -> String:
	var out := ""
	if int(a.ot.get("pay", 0)) > 0:
		out += "  OVERTIME +%d" % int(a.ot.pay)
	if float(Save.profile.last_pay.get("daily", 1.0)) > 1.0:
		out += "  DAILY X%s" % Seals.mul_text(Daily.FIRST_PAY)
	return out
