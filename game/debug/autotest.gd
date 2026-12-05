extends Node
## Developer harness: `godot --path . -- --autotest[=wave]` plays the game
## with a bot and saves screenshots to user://shots. Not used in normal play. The film flags --timeline, --draw= and
## --quit-after-end= (AutotestFilm, tools/film.sh) ride on it: nothing happens unless one is given.

var t := 0.0
var shots := []
## --timeline: one TL line (AutotestFilm.tl_line) on every 5th second of World.time, on every change of boss, bosses
## slain, fates, phase or win, and on every frame the hit-stop slowed; the line of the game over is the last. Meant
## for --fixed-fps 60 (without it the frame delta follows the wall clock and the slowed lines mean nothing).
var timeline := false
var _tl_next := 0.0
var _tl_key := ""
var _tl_done := false
## --draw=A-B[,C-D...] (World.time seconds) or --draw=none: once the arena shows a run it is visible only inside those
## windows (and always once the run is over), and the render loop is off while it is hidden (a movie pass writes the
## same flat picture each hidden frame, quickly). A bad value is told once and plays as none.
var draw_given := false
var draw_windows: Array = []
var _hidden_frames := 0
## --quit-after-end=SECONDS: the run ends as --quit ends it once the arena's results clock (game_over_t) reaches SECONDS.
var quit_after_end := -1.0
var out_dir := ""
var start_wave := 1
var _chest_shot := false
var _chest_spin_shot := false
var _card_shot := false
var _card_drop_shot := false
var _team_shot := false
var _arch_seen := 0.0
var _arch_shot := false
var _victory_shot := false
var _act_shot := false
var end_at := -1.0 # --end=SECONDS[:win] ends the run then (as a win with :win) to capture the results screen
var end_win := false
var perf := false # --perf: once the horde is big, time 300 frames per system and print a table, then quit
var _perf_frames: Array = []
var perf_hide := "" # --perf-hide=name hides one arena layer (decal_layer, ent_layer, hud, fx...) while measuring
var _perf_draws := 0
var _perf_peak := 0
const PERF_FRAMES := 300
const PERF_ENEMIES := 180
var seats := false # --seats: two apprentices join the lobby
var wizard_steps := 0 # --wizard=N steps the first player N wizards to the right in the lobby
var class_pick := -1 # --class=archer: every human seat's roster row takes that class (class icon shots)
var class_level_pick := 0 # --class_level=5: every seated hero's class level for the run, and the --heroes sheet's hero's
## --second[=SECONDS] (with --class= and --class_level=): once slot 0's run is SECOND_STAGE_AT s old (or SECONDS: a
## later staging meets the run's own crowd), the state her skill's second effect needs is staged as the coverage
## family stages it (tests/bot/cover/second.gd), with a nova charge in hand: SANCTUARY's other seat fallen
## SECOND_FALLEN px away; NOVA's mage at her persona's nova hearts; VOLLEY's archer in SECOND_VOLLEY_RINGS of foes, so
## each arrow behind her meets several; PROVOKE's and AEGIS's teammate SECOND_MATE px from her (what either level
## casts for); the others, and NOVA, a ring of SECOND_RING foes too tough for one blast.
## second_<key>_a.._e.png are taken SECOND_SHOTS s after the effect is next credited (Results.used_by),
## second_<key>_stage_a.._c.png SECOND_STAGE_SHOTS s after the staging, second_<key>_first_a/_b.png SECOND_FIRST_SHOTS s
## after the run's first (its name over her, whenever her bot first brings it), second_<key>_shield.png while an AEGIS shield
## has its last moments (a level 5 one swells, about to burst). Below class level 5 the same staging films the plain
## skill: second_<skill key>_a.._e.png after her next charge is spent (AEGIS: when that shield ends). Each waits for a
## frame drawn in the blink's shown phase (_second_frame_shown), so no hero unhurt after a hit is blinked out of it.
var second_film := false
var second_stage_at := SECOND_STAGE_AT
var class2_pick := -1 # --class2=priest: the second seat's roster row takes that class instead (one of each on film)
## --class_up (with --class_level=N): at the game over each human seat's hero is booked in memory as reaching class
## level N this run, so the results show it (a scripted run writes no save), named as CLASS_UP_NAMES says.
## --class_up=K books only the first K seats (one plate beside the other seats' KEEP boxes on film).
var class_up := false
var class_up_seats := -1
var _class_up_done := false
var _second_staged := false
var _second_staged_t := -1.0
var _second_first_t := -1.0
var _second_base := 0
var _second_at := -1.0
var _second_shots := {}
const SECOND_STAGE_AT := 1.5
const SECOND_RING := 8
const SECOND_RING_R := 46.0
## The mage's ring is closer: on film she must be cornered before she slips out through a gap.
const SECOND_NOVA_R := 24.0
const SECOND_RING_HP := 60.0
const SECOND_FALLEN := 260.0
const SECOND_VOLLEY_RINGS := [30.0, 48.0, 66.0]
## PROVOKE, AEGIS: how far from her her teammate stands in the ring, px (a level 4 knight provokes foes near a mate).
const SECOND_MATE := 24.0
const SECOND_VOLLEY_N := 10
const SECOND_SHOTS := [0.05, 0.15, 0.3, 0.6, 1.0]
const SECOND_STAGE_SHOTS := [0.4, 1.0, 2.0]
const SECOND_FIRST_SHOTS := [0.15, 0.5]
## --class_up's heroes are named as the --heroes shots' heroes of their class (the sheet's hero is the results' hero).
const CLASS_UP_NAMES := ["HESPER", "GRAKK", "ISOLDE", "BRUNA", "ASHEN"]
var sockets_given: Array[String] = [] # --sockets=bloat,coffin: the --class hero wears these monster cards (Cards keys)
var album_sel := -1 # --album-sel=N: the album shot opens on card N (every card found)
var novas_given := 0 # --novas=N: every wizard starts the run with N nova charges (skill mark shots)
var sheet_hero := 0 # --sheet=N: the --heroes shots end on the sheet of the Nth hero (0 mage, 1 knight, 2 archer, 3 priest)
var seat_heroes := false # --seat-heroes: the seats hold their heroes (Net.force_heroes), the guests their presets
var players := 2 # --players=N local players (keyboard plus pads 0..N-2), 1 to 4
var _results_shot := false
var _damage_shot := false
var _damage_shot_at := -1.0
var quit_at := 60.0
var _quit_override := -1.0
var net := ""
## Level-up shots: levelup.png (the first open tray), tab.png (a tab, tray closed, its wizard alive so the head
## marker shows), tray.png (two trays open at once, or one with more draws waiting behind it), lull.png (a lull
## 3.6 s in, its banner up), lull_end.png (the lull over, "THE HORDE RETURNS" up). Each keys on what the arena
## shows, held for LEVEL_SHOT_AFTER seconds.
var _level_seen := {"levelup": 0.0, "tab": 0.0, "tray": 0.0, "lull": 0.0, "lull_end": 0.0, "arrival": 0.0}
var _level_shots := {}
const LEVEL_SHOT_AFTER := {"levelup": 0.4, "tab": 0.75, "tray": 0.4, "lull": 3.6, "lull_end": 0.5, "arrival": 0.9} # tab: its marker
var give: Array[int] = [] # --give=e_lodestar,priestess: every wizard holds these cards from the first second (art shots)
var relics_given: Array = [] # --relic=mjolnir[@tier],raven: every wizard holds these relics from the start (CL § 55)
var hand: Array[int] = [] # --hand=quick,magnet,nova: every wizard's offered cards are replaced by these (art shots)
var _hand_offer := {}
var lull_hold := false # --lull: keeps the post-Lich lull running (art shots of the big hand)
var pick_hold := 0.0 # --pick-hold=SECONDS: the bot in slot 0 holds its pick that long
## --fall=SECONDS (2+ players): at that run time slot 1 falls; fallen.png shows her spirit with its clock running,
## fallen_call.png her call's ping, then slot 0 is held in her circle and fallen_ritual.png shows the circle about
## half filled (HUD: DOWN). --fall=turn (with --boss=lich,2): she falls as THE ARCHLICH's ascension has
## FALL_TURN_LEFT s to run, so THE NINTH PAGE right after it raises her (gift_ninth_*.png show the fallen rise).
var fall_at := -1.0
var fall_turn := false
const FALL_TURN_LEFT := 0.8
## --fate=ID[,ID...] (Gamble.TEAM_OUTCOMES ids): from 10 s of run time on, every 12 s slot 0 is dealt the next of
## these fates as if it had paid the team shrine; fate_<id>.png shows each card face up, fate_hud.png the HUD
## 4 s after the last one landed (sealed novas, no potions).
var fates_forced: Array[int] = []
var _fate_next := 10.0
var _fate_shots := {}
var _fate_hud_at := -1.0
var _fall_step := 0
var _fall_t := 0.0
## --hazard=SECONDS: at that run time a fire disc, a flame line and a SAFE disc are laid near the party (Hazards,
## warning HAZARD_WARN s) and one of each reserved bestiary kind stands in a ring around it; hazard_warn.png is
## taken halfway through the warning, hazard_hot.png just after the rows turn hot.
var hazard_at := -1.0
var _hazard_shots := {}
const HAZARD_WARN := 2.0
## --kinds=bloat,coffin[@SECONDS[@RING]]: from that run time (default KINDS_AT) two of each named Bestiary kind stand in a
## ring KINDS_RING px round the party, KINDS_HP x as tough, again every KINDS_EVERY s. Shots key on what they do:
## kinds_ring.png once they stand, kinds_<key>_<state>.png the first time a kind is in each state 1..3 (not the guard,
## whose state is its facing), kinds_row<kind>_warn.png / _hot.png the first time each hazard kind warns (past 40%)
## or burns; kinds_mid.png 5 s and kinds_late.png KINDS_LATE s in.
var kinds_shown: Array[int] = []
var kinds_at := -1.0
var kinds_ring := 95.0 # --kinds=...@SECONDS@RING: the ring's radius, px (a wide one puts arrowed kinds off screen)
var _kinds_shots := {}
var _kinds_next := -1.0
var _kinds_seen := {} # shot key -> frames its condition has held
const KINDS_HOLD := 10 # frames a condition holds before its shot (the arena draws a snapshot behind the World)
const KINDS_AT := 4.0
## --credits: where in the roll the middle picture is taken (0 = start, 1 = end): inside the engine's licence list.
const CREDITS_LIST_AT := 0.5
const KINDS_RING := 95.0
const KINDS_HP := 3.0
const KINDS_EVERY := 12.0
const KINDS_LATE := 20.0
## --boss=chandelier|ghostwriter|lich[,PHASE[,WAIT]]: the run starts just before that boss's minute (the Lich: the
## Archlich at the final minute); with PHASE (0, 1, 2) its health is held inside that phase, from WAIT s after it is
## in (0: at once; a wait lets the phase turn mid-fight, its gift with it). Each attack step it
## starts is shot BOSS_SHOT_AFTER s in (<boss>_<step>_warn.png) and once one of its rows is hot (<boss>_<step>_hot.png).
const BOSS_KEYS := {"chandelier": Bestiary.CHANDELIER, "ghostwriter": Bestiary.GHOSTWRITER, "lich": Bestiary.LICH}
const BOSS_SHOT_AFTER := 0.45
var boss_key := ""
var boss_phase := -1
var boss_wait := 0.0
var _boss_in := 0.0
## The boss phase gifts (ArenaGifts): gift_<moment>_fly.png once a gift is halfway to its wizard, gift_<moment>_land.png
## just after one lands (moment: wheel, page, ninth; --boss=chandelier,1 / ghostwriter,1 / lich,2 bring them).
const GIFT_LAND_AFTER := 0.05
var _gift_shots := {}
## --hearts=N: every wizard starts the run with N hearts (a potion's heal shows in the HUD).
var hearts_given := 0
## --overtime[=SECONDS|offer]: the run starts in Overtime after a booked win, SECONDS in (WorldOvertime.stage), or just
## won with the offer to come (offer: WorldOvertime.stage_offer; seat 1 says yes OT_YES_AFTER s into it). Shots key
## on what shows: ot_offer.png (the panel down), ot_card.png (OVERTIME's card), ot_omen_<step>.png (each step's omen
## banner, Lore.overtime_line), ot_plate.png (the plate by the clock), ot_holds.png (THE TOWER HOLDS), ot_results.png
## (its results).
var ot_mode := ""
var _ot_shots := {}
var _ot_on := 0.0
const OT_YES_AFTER := 4.0
const OT_PLATE_AFTER := 4.0
const OT_CLEAR := 0.4
var _ot_clear := 0.0
## --daily=yyyy-mm-dd: that day's Daily Draw (Daily: its seed and Reading). The lobby's step row with an Overtime best
## on it (lobby_step_ot.png) and on the Daily Draw with a day's best (daily_lobby.png: the profile in memory, never
## saved), its table (daily_table_down.png, daily_table_up.png), then the run it starts.
var daily_key := ""
## --deeds-held=all,-EVO_LODESTAR,LEVEL_5: the in-memory profile holds these deeds ("all" every one, "-API" not that
## one) and the roads its evolution deeds prove, so a picture's run earns only the rest (_hold_deeds; never saved).
var deeds_held: Array[String] = []
var _boss_step := ""
## The satchel (docs/content_list.md § 46), filmed. --satchel=focus@3,elixir,novas,tome,keepsake:ward/ward@2: each
## human seat's roster row holds a hero (her own, else a human mage) with those pockets (a kept piece as key@tier, a
## provision by its key) and that keepsake, the lists by seat ("/"; the last one for the rest), so the run packs them
## before its first step as a real run does; satchel_<kind>.png shows each box SATCHEL_SHOT_AFTER s up (and
## satchel_<kind>_p<n>.png another seat's), keepsake_glint.png a worn keepsake's twinkle at its brightest. --hurt=SECONDS:
## at that run time slot 0 takes a hit worth all her hearts (an ELIXIR stands her up): elixir.png and elixir_after.png.
## --keep=focus@3,swift@1/ward@2: as the run ends each local seat (the lists by seat, the last one for the rest) found
## those pieces (tier 4: an ULTRA RARE piece, a keepsake) and books them as Save.finish_run would (in memory: a scripted
## run writes nothing); every seat but seat 0 marks her box KEPT at KEEP_FILM_OTHERS; results.png shows the boxes, then
## seat 0 makes the presses of --keep-steps=R,L,K (R right, L left, K her confirm, U her back; default R,R,K) one a
## KEEP_FILM_EVERY s, results_keep_<n>.png after each; the damage page waits for them.
## --shop: the Sanctum's shop (game/ui/shop.gd) over the room, her hero with points spent: shop_stats.png (crystals to
## spare), shop_max.png (WARDED ROBES at its last level), shop_gated.png (THE SATCHEL waiting for a Seal), shop_bought.png
## (the ELIXIR flown into her pocket), shop_refused.png (the NOVA FLASK with no pocket free), shop_slate.png (A CLEAN SLATE
## bought), then the satchel page (shop_satchel.png: sockets, a kept piece, a provision, a keepsake). --shop-video is the
## same steps spaced out for a film.
var satchel_seats: Array = [] # per seat: {"pockets": [...], "keepsake": ""}
var _satchel_shots := {}
const SATCHEL_SHOT_AFTER := 1.3
var hurt_at := -1.0
var _hurt_step := 0
var _hurt_t := 0.0
var keep_finds: Array = []
var keep_steps: Array[String] = ["R", "R", "K"]
var _keep_step := 0
var _keep_done := 0
var shop_film := false
var shop_video := false
var _boss_step_t := 0.0
var _boss_shots := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest="):
			start_wave = int(a.split("=")[1])
		# --tune=field:value,field:value sets live Tuning for this run (for example elite_interval:8 to see chests).
		if a.begins_with("--tune="):
			for kv: String in a.substr(7).split(","):
				var parts := kv.split(":")
				if parts.size() == 2:
					Tuning.shared().set_value(parts[0], float(parts[1]))
		# --seal=N plays the run at difficulty N, -1 (easy) to 9 (Net.seal; World.apply_seal).
		if a.begins_with("--seal="):
			Net.set_seal(int(a.substr(7)))
		# --reading=<key> plays the run under that Reading (Net.reading; World.apply_reading), as the table's vote would.
		if a.begins_with("--reading="):
			Net.reading = a.substr(10)
		if a.begins_with("--end="):
			var spec := a.substr(6).split(":")
			end_at = float(spec[0])
			end_win = spec.size() > 1 and spec[1] == "win"
			quit_at = maxf(quit_at, end_at + 8.0)
		# --quit=SECONDS stops the run early (art and UI loops that only need the first shots).
		if a.begins_with("--quit="):
			_quit_override = float(a.substr(7))
		if a.begins_with("--wizard="):
			wizard_steps = int(a.substr(9))
		if a.begins_with("--fall="):
			fall_turn = a == "--fall=turn"
			fall_at = -1.0 if fall_turn else float(a.substr(7))
		if a.begins_with("--boss="):
			var spec := a.substr(7).split(",")
			boss_key = spec[0]
			boss_phase = int(spec[1]) if spec.size() > 1 else -1
			boss_wait = float(spec[2]) if spec.size() > 2 else 0.0
			var sched := Bosses.schedule_from(Tuning.shared())
			for row: Array in sched:
				if int(row[1]) == int(BOSS_KEYS.get(boss_key, -1)) and (boss_key != "lich" or row[2]):
					start_wave = int(float(row[0]) / 60.0)
					break
		if a.begins_with("--hazard="):
			hazard_at = float(a.substr(9))
		if a.begins_with("--kinds="):
			var spec := a.substr(8).split("@")
			kinds_at = float(spec[1]) if spec.size() > 1 else KINDS_AT
			kinds_ring = float(spec[2]) if spec.size() > 2 else KINDS_RING
			for k: String in spec[0].split(","):
				for i: int in range(Bestiary.count()):
					if Bestiary.KINDS[i][Bestiary.K_KEY] == k:
						kinds_shown.append(i)
		if a.begins_with("--fate="):
			for f: String in a.substr(7).split(","):
				fates_forced.append(clampi(int(f), 0, Gamble.TEAM_OUTCOMES.size() - 1))
		if a == "--lull":
			lull_hold = true
		if a.begins_with("--relic="):
			relics_given = WorldRelics.from_flag(a.substr(8))
		if a.begins_with("--give="):
			for k: String in a.substr(7).split(","):
				for i: int in range(Upgrades.count()):
					if Upgrades.key(i) == k:
						give.append(i)
		if a.begins_with("--hand="):
			for k: String in a.substr(7).split(","):
				for i: int in range(Upgrades.count()):
					if Upgrades.key(i) == k:
						hand.append(i)
		if a.begins_with("--pick-hold="):
			pick_hold = float(a.substr(12))
		if a.begins_with("--players="):
			players = clampi(int(a.substr(10)), 1, 4)
		if a.begins_with("--perf-hide="):
			perf_hide = a.substr(12)
		if a == "--perf":
			perf = true
			quit_at = 240.0
		if a == "--passive":
			PlayerInput.bot_passive = true
		if a.begins_with("--net="):
			net = a.split("=")[1]
		if a.begins_with("--class="):
			class_pick = Classes.index_of(a.split("=")[1])
		if a.begins_with("--class_level="):
			class_level_pick = clampi(int(a.split("=")[1]), 1, Hero.MAX_LEVEL)
		if a == "--second" or a.begins_with("--second="):
			second_film = true
			second_stage_at = float(a.split("=")[1]) if a.contains("=") else SECOND_STAGE_AT
		if a.begins_with("--class2="):
			class2_pick = Classes.index_of(a.split("=")[1])
		if a == "--class_up" or a.begins_with("--class_up="):
			class_up = true
			class_up_seats = int(a.split("=")[1]) if a.contains("=") else -1
		if a.begins_with("--sockets="):
			sockets_given.assign(a.substr(10).split(",", false))
		if a.begins_with("--album-sel="):
			album_sel = int(a.substr(12))
		if a.begins_with("--novas="):
			novas_given = int(a.split("=")[1])
		if a.begins_with("--satchel="):
			for seat_list: String in a.substr(10).split("/"):
				var seat := {"pockets": [], "keepsake": ""}
				for item: String in seat_list.split(",", false):
					if item.begins_with("keepsake:"):
						seat.keepsake = item.substr(9)
					elif item.contains("@"):
						(seat.pockets as Array).append({"kind": Hero.POCKET_ARMOR, "key": item.get_slice("@", 0),
							"tier": int(item.get_slice("@", 1))})
					else:
						(seat.pockets as Array).append({"kind": Hero.POCKET_PROV, "key": item, "tier": Loot.COMMON})
				satchel_seats.append(seat)
		if a.begins_with("--keep-steps="):
			keep_steps.assign(a.substr(13).split(",", false))
		if a == "--shop" or a == "--shop-video":
			shop_film = true
			shop_video = a == "--shop-video"
		if a.begins_with("--hurt="):
			hurt_at = float(a.substr(7))
		if a.begins_with("--keep=") and not a.begins_with("--keep-steps="):
			for seat_list: String in a.substr(7).split("/"):
				var finds: Array = []
				for item: String in seat_list.split(","):
					finds.append([Loot.index_of(item.get_slice("@", 0)), int(item.get_slice("@", 1))])
				keep_finds.append(finds)
		if a.begins_with("--hearts="):
			hearts_given = maxi(1, int(a.split("=")[1]))
		if a == "--overtime" or a.begins_with("--overtime="):
			ot_mode = a.substr(11) if a.begins_with("--overtime=") else "0"
		if a.begins_with("--daily="):
			daily_key = a.substr(8)
		if a.begins_with("--deeds-held="):
			deeds_held.assign(a.substr(13).split(",", false))
			_hold_deeds(deeds_held)
		if a.begins_with("--sheet="):
			sheet_hero = int(a.split("=")[1])
		if a.begins_with("--out="):
			out_dir = a.split("=")[1]
		if a == "--timeline":
			timeline = true
		if a.begins_with("--draw="):
			var draw_err := AutotestFilm.windows_error(a.substr(7))
			if not draw_err.is_empty():
				printerr("autotest: bad --draw=%s: %s" % [a.substr(7), draw_err])
			draw_given = true
			draw_windows = AutotestFilm.parse_windows(a.substr(7))
		if a.begins_with("--quit-after-end="):
			quit_after_end = AutotestFilm.parse_after_end(a.substr(17))
			if quit_after_end < 0.0:
				printerr("autotest: bad --quit-after-end=%s: seconds, digits with at most one '.'" % a.substr(17))
		if a.begins_with("--art="): # a folder searched first for pictures, laid out like assets/art (art shots)
			Art.drop_root = a.split("=")[1].rstrip("/") + "/"
			Art.forget()
	if out_dir.is_empty():
		out_dir = OS.get_user_data_dir() + "/shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	shots = [[1.2, "title_intro"], [4.0, "title_menu"], [4.5, "@lobby"], [5.0, "lobby"], [5.5, "@play"],
		[7.0, "game_wave_banner"], [12.0, "game_a"], [16.0, "game_b"], [22.0, "game_c"], [28.0, "game_d"],
		[36.0, "game_e"], [44.0, "game_f"], [52.0, "game_g"], [58.0, "game_h"]]
	if Daily.is_key(daily_key):
		shots = [[1.2, "title_intro"], [4.0, "title_menu"], [4.5, "@lobby"], [4.55, "@ot_row"], [4.8, "lobby_step_ot"],
			[4.85, "@daily_row"], [5.2, "daily_lobby"], [5.5, "@daily_begin"], [5.85, "daily_table_down"], [8.6, "daily_table_up"],
			[14.0, "game_a"], [22.0, "game_b"], [30.0, "game_c"], [40.0, "game_d"], [52.0, "game_e"]]
	# --seat-heroes: the seats hold their heroes as in a real run (a scripted run seats none otherwise).
	seat_heroes = "--seat-heroes" in OS.get_cmdline_user_args()
	if seat_heroes:
		Net.force_heroes = true
	# --sanctum: walk into the Sanctum from the title, shoot the room, then the opened alcove, then stop.
	if "--sanctum" in OS.get_cmdline_user_args():
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [4.5, "sanctum"], [4.6, "@alcove"], [5.6, "sanctum_alcove"]]
		quit_at = 6.0
	if shop_film:
		var gap := 1.6 if shop_video else 0.9
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [3.6, "@shop_open"], [3.6 + gap, "shop_stats"]]
		var steps := ["@shop_max", "shop_max", "@shop_gate", "shop_gated", "@shop_buy", "shop_bought", "@shop_refuse", "shop_refused",
			"@shop_slate", "shop_slate", "@shop_satchel", "shop_satchel"]
		if shop_video: # a walk along the shelves first, with the cursor's sounds
			steps = ["@shop_r", "@shop_r", "@shop_r", "@shop_d", "@shop_r", "@shop_d", "@shop_u", "@shop_u"] + steps
		var at := 3.6 + gap
		for k: int in range(steps.size()):
			at += gap * (0.45 if steps[k].begins_with("@") else 1.0)
			shots.append([at, steps[k]])
		quit_at = at + 0.6
	# --deeds: the Sanctum's lectern and the Book of Deeds, at the top of the list and scrolled down, then the last page
	# (CL § 50's deeds) on an earned one that opened a card and a locked one that opens one. --deeds-video walks down
	# that page a deed at a time.
	if "--deeds" in OS.get_cmdline_user_args():
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [3.1, "@deeds_near"], [3.4, "deeds_sanctum"], [3.5, "@deeds_book"],
			[4.0, "deeds_book"], [4.1, "@deeds_scroll"], [4.6, "deeds_book_scrolled"], [4.7, "@deeds_new"],
			[5.2, "deeds_book_new"], [5.3, "@deeds_down"], [5.8, "deeds_book_locked"]]
		quit_at = 6.4
	if "--deeds-video" in OS.get_cmdline_user_args():
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [3.1, "@deeds_near"], [3.5, "@deeds_book"], [4.6, "@deeds_new"]]
		for k: int in range(DeedsBook.VISIBLE - 2):
			shots.append([6.2 + k * 0.9, "@deeds_down"])
		quit_at = 6.2 + DeedsBook.VISIBLE * 0.9
	# --talk: the Sanctum's talkers (shopkeeper, card reader, Morvane after a loss), then --talk-lull: Morvane in a lull.
	if "--talk" in OS.get_cmdline_user_args():
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [3.5, "@talk_shop"], [4.0, "talk_shopkeeper"], [4.1, "@talk_reader"],
			[4.6, "talk_card_reader"], [4.7, "@talk_morvane"], [5.2, "talk_morvane_loss"]]
		quit_at = 5.6
	# --heroes: the Sanctum's mirror: the hero roster, the builder on each step (a mage, so SCHOOL shows), then a sheet.
	if "--heroes" in OS.get_cmdline_user_args():
		shots = [[1.2, "title_intro"], [3.0, "@sanctum"], [3.1, "@heroes_near"], [3.4, "heroes_sanctum"], [3.5, "@heroes_roster"], [4.0, "heroes_roster"],
			[4.1, "@heroes_race"], [4.5, "heroes_builder_race"], [4.6, "@heroes_class"], [5.0, "heroes_builder_class"],
			[5.1, "@heroes_school"], [5.5, "heroes_builder_school"], [5.6, "@heroes_name"], [6.2, "heroes_builder_name"],
			[6.3, "@heroes_confirm"], [6.8, "heroes_builder_confirm"], [6.9, "@heroes_sheet"], [7.4, "heroes_sheet"]]
		quit_at = 7.8
	if "--talk-lull" in OS.get_cmdline_user_args():
		shots = [[4.5, "@lobby"], [5.5, "@play"], [8.0, "@talk_lull"], [9.5, "talk_lull"]]
		quit_at = 10.0
	# --seats: the lobby with one human and two apprentices (seats_lobby), then the run they play (seats_run_*).
	if "--seats" in OS.get_cmdline_user_args():
		players = 1
		seats = true
		shots = [[1.2, "title_intro"], [4.5, "@lobby"], [5.0, "seats_lobby"], [5.5, "@play"], [9.0, "seats_run_a"],
			[24.0, "seats_run_b"], [40.0, "seats_run_c"]]
		quit_at = 41.0
	# --eclipse: click the moon and the castle window on the title, shoot the blood moon and the ghost.
	if "--eclipse" in OS.get_cmdline_user_args():
		shots = [[3.0, "@eclipse"], [5.2, "title_eclipse"]]
		quit_at = 5.6
	# --options: open the options on the title and shoot them, then stop.
	if "--options" in OS.get_cmdline_user_args():
		shots = [[3.0, "@options"], [3.4, "options"]]
		quit_at = 3.8
	# --credits: open the credits on the title and shoot the roll at its start, in the licence list and at its end.
	if "--credits" in OS.get_cmdline_user_args():
		shots = [[3.0, "@credits"], [3.4, "credits"], [3.5, "@credits_list"], [3.9, "credits_licences"],
			[4.0, "@credits_end"], [4.4, "credits_end"]]
		quit_at = 4.8
	# --album: open the card album on the title (with a few cards found, in memory only) and shoot it.
	if "--album" in OS.get_cmdline_user_args() and album_sel >= 0: # --album-sel=N: every card found, the cursor walks on
		shots = [[3.0, "@album"], [3.3, "album"], [4.4, "@album_to_23"], [5.4, "@album_to_28"], [5.7, "album_boss"],
			[6.6, "@album_to_29"], [7.8, "@album_to_26"], [8.8, "@album_to_7"]]
		quit_at = 9.4
	elif "--album" in OS.get_cmdline_user_args():
		shots.insert(2, [4.1, "@album"])
		shots.insert(3, [4.35, "album"])
		shots.insert(4, [4.4, "@menu"])

func _process(delta: float) -> void:
	# A LAN host waits for the client to join before starting the clock again.
	if net == "host" and not shots.is_empty() and shots[0][1] == "@play" and Net.roster.size() < 2:
		return
	t += delta
	if perf:
		_perf_tick()
	var cur = G.main.current if G.main else null
	if cur and "world" in cur and cur.world and (timeline or draw_given):
		var fw: World = cur.world
		if draw_given: # hide the arena outside the --draw windows; the render loop stays off while it is hidden
			var shown := AutotestFilm.drawn(draw_windows, fw.time, "game_over" in cur and cur.game_over)
			if cur is CanvasItem and cur.visible != shown:
				cur.visible = shown
				_hidden_frames = 0
			_hidden_frames = 0 if shown else _hidden_frames + 1
			RenderingServer.render_loop_enabled = AutotestFilm.render_on(shown, _hidden_frames)
		var tl_key := AutotestFilm.tl_key(fw)
		var tl_grid := fw.time >= _tl_next
		if tl_grid:
			_tl_next = AutotestFilm.tl_next_at(fw.time)
		if timeline and not _tl_done and (tl_grid or tl_key != _tl_key or AutotestFilm.slowed(delta)):
			_tl_key = tl_key
			print(AutotestFilm.tl_line(t, Engine.get_process_frames() + AutotestFilm.MOVIE_FRAME_OFFSET, fw))
			_tl_done = fw.phase == World.PH_GAMEOVER
	if lull_hold and cur and "world" in cur and cur.world:
		cur.world.lull_left = 20.0
		for lp: World.Player in cur.world.players.values():
			if lp.choices.is_empty() and lp.pending < 1:
				lp.pending = 1
	if not hand.is_empty() and cur and "world" in cur and cur.world:
		for p: World.Player in cur.world.players.values():
			if not p.choices.is_empty() and _hand_offer.get(p.slot, -1) != p.offer:
				_hand_offer[p.slot] = p.offer
				# Only the listed cards she can still take: a maxed card, or one the slots refuse, would be picked,
				# refused and dealt again on every step, and the tray would stay open for the rest of the run.
				var can: Array[int] = []
				for c: int in hand:
					if Upgrades.available(p.upgrades, c, cur.world.slot_cap(), p.banned):
						can.append(c)
				if not can.is_empty():
					p.choices = can
	# State-keyed shots of the level-up cards and the lull (_level_shot below).
	if cur and "lull_left" in cur:
		_level_shot("levelup", delta, _any_tray(cur, false), false)
		_level_shot("tab", delta, _any_tab(cur), false)
		_level_shot("tray", delta, _any_tray(cur, true), false)
		_level_shot("lull", delta, cur.lull_left > 0.0, false)
		_level_shot("arrival", delta, ArenaFateView._arrival_rect(cur).position.x < 400.0 and ArenaFateView._arrival_rect(cur).size.x > 0.0, false)
		_level_shot("lull_end", delta, cur.banner.t > 0.0 and cur.banner.text == "THE HORDE RETURNS", false)
	if not relics_given.is_empty() and cur and "_reveals" in cur:
		_relic_shots(cur) # the relics' stills (CL § 55)
	# State-keyed shot: the first chest reel halfway through its spin (the names rolling).
	if not _chest_spin_shot and cur and "_reveals" in cur:
		for r: Dictionary in cur._reveals:
			if r.t > cur.REEL_SPIN * 0.5 and r.t < cur.REEL_SPIN:
				_chest_spin_shot = true
				get_viewport().get_texture().get_image().save_png("%s/chest_spin.png" % out_dir)
				print("shot chest_spin")
				break
	# State-keyed shot: the first chest reel, just after it stops on the item.
	if not _chest_shot and cur and "_reveals" in cur:
		for r: Dictionary in cur._reveals:
			if r.t > cur.REEL_SPIN + 0.15:
				_chest_shot = true
				get_viewport().get_texture().get_image().save_png("%s/chest.png" % out_dir)
				print("shot chest")
				break
	# State-keyed shots: a card or rare chest lying on the floor, then the card's notice under the HUD a second in
	# (a card run at once: --tune=card_run_chance:1,card_run_urn:0,loot_moment_from:0,loot_moment_to:0.01).
	if not _card_drop_shot and cur and "vk" in cur:
		for k: Array in cur.vk:
			if int(k[0]) >= World.PK_CARD:
				_card_drop_shot = true
				get_viewport().get_texture().get_image().save_png("%s/card_drop.png" % out_dir)
				print("shot card_drop")
				break
	if not sockets_given.is_empty() and cur and "world" in cur and cur.world: # a card film: the first wizard walks onto the card
		for k: World.Pickup in cur.world.pickups:
			if k.kind == World.PK_CARD and cur.world.players.has(0):
				(cur.world.players[0] as World.Player).pos = k.pos
	if not _card_shot and cur and "_cards" in cur and not cur._cards.is_empty() and cur._cards[0].t > 1.0:
		_card_shot = true
		get_viewport().get_texture().get_image().save_png("%s/card.png" % out_dir)
		print("shot card")
	# State-keyed shot: the team shrine's reel halfway through its spin, the clip moment.
	if cur and "world" in cur and cur.world:
		_fate_tick(cur)
	if not _team_shot and cur and "_bets" in cur:
		for b: Dictionary in cur._bets:
			if b.kind == Gamble.TEAM and b.t > b.spin * 0.5:
				_team_shot = true
				get_viewport().get_texture().get_image().save_png("%s/team_shrine.png" % out_dir)
				print("shot team_shrine")
				break
	# State-keyed shots: the Archlich a moment after it appears (--autotest=15), and the victory screen.
	if not _arch_shot and cur and "boss_final" in cur and cur.boss_final and not cur._anyone_picking():
		_arch_seen += delta
		if _arch_seen > 1.5:
			_arch_shot = true
			get_viewport().get_texture().get_image().save_png("%s/archlich.png" % out_dir)
			print("shot archlich")
	if not _victory_shot and cur and "victory" in cur and cur.victory and cur.game_over and cur.game_over_t > 1.2:
		_victory_shot = true
		get_viewport().get_texture().get_image().save_png("%s/victory.png" % out_dir)
		print("shot victory")
	# State-keyed shot: the backdrop halfway through its fade to the next act (--autotest=5 crosses into act II).
	if not _act_shot and cur and "_act_fade" in cur and cur._act_fade >= 1.0:
		_act_shot = true
		get_viewport().get_texture().get_image().save_png("%s/act_fade.png" % out_dir)
		print("shot act_fade")
	if end_at > 0.0 and t >= end_at and cur and "world" in cur and cur.world and cur.world.phase != World.PH_GAMEOVER \
			and not cur.world.is_picking():
		end_at = -1.0
		if end_win:
			cur.world.won = true
			cur.world.emit(World.EV_VICTORY, 240, 140, 0, 0)
		cur.world._end_run()
	if fall_at > 0.0 and cur and "world" in cur and cur.world:
		_fall_tick(cur)
	if second_film and cur and "world" in cur and cur.world:
		_second_film_tick(cur.world)
	if hurt_at > 0.0 and cur and "world" in cur and cur.world:
		_hurt_tick(cur)
	if cur and "vp" in cur and not cur.game_over:
		_satchel_shot_tick(cur)
	if not keep_finds.is_empty() and cur and "results" in cur and cur.game_over:
		_keep_tick(cur)
	if hazard_at > 0.0 and cur and "world" in cur and cur.world:
		_hazard_tick(cur.world)
	if kinds_at > 0.0 and cur and "world" in cur and cur.world:
		_kinds_tick(cur.world)
	if not boss_key.is_empty() and cur and "world" in cur and cur.world:
		_boss_tick(cur.world, delta)
	if cur and "vot" in cur:
		_gift_tick(cur)
		if ot_mode != "":
			_ot_tick(cur, delta)
	if perf and _perf_frames.size() >= PERF_FRAMES:
		return
	if class_up and not _class_up_done and cur and "results" in cur and cur.game_over:
		_class_up_done = true
		_class_up_stage()
	if not _results_shot and cur and "results" in cur and cur.game_over and cur.game_over_t > 3.4:
		_results_shot = true
		get_viewport().get_texture().get_image().save_png("%s/results.png" % out_dir)
		print("shot results")
	if _results_shot and not _damage_shot and cur and "results_page" in cur and cur.game_over \
			and cur.game_over_t > (3.6 if keep_finds.is_empty() else KEEP_FILM_STEP + KEEP_FILM_EVERY * (keep_steps.size() + 1)):
		cur.results_page = ArenaResultsView.DMG_PAGE # the damage page, as the fire press leaves the first
		_damage_shot = true
		_damage_shot_at = t + 0.2
	if _damage_shot and _damage_shot_at > 0.0 and t >= _damage_shot_at:
		_damage_shot_at = -1.0
		get_viewport().get_texture().get_image().save_png("%s/results_damage.png" % out_dir)
		print("shot results_damage")
	while not shots.is_empty() and t >= shots[0][0]:
		var s = shots.pop_front()
		var name: String = s[1]
		if name == "@eclipse":
			var tt = G.main.current
			tt.state = tt.S.MAIN
			tt._title_secret(tt.MOON)
			tt._title_secret(tt.TOP_WINDOW.get_center())
		elif name == "@sanctum":
			G.local_devices = [G.DEV_KBM]
			G.goto_sanctum()
		elif name == "@alcove":
			var view = G.main.current
			view.room.crack_open = true
			view.room.pos = Vector2(404, 48)
			view.room.facing = Vector2.RIGHT
			view.room.in_alcove = true
			view.room._break_pot(0)
			view.room._break_pot(1)
		elif name == "@talk_shop" or name == "@talk_reader" or name == "@talk_morvane":
			var tv = G.main.current
			tv.message_t = 0.0
			tv.dlg.active = false
			for sp: int in range(3):
				Save.profile.first_time(Profile.first_key(sp)) # the shots show the run-based lines, not the first visit's
			if name == "@talk_shop":
				tv._talk(Talk.SHOPKEEPER, {"result": "loss", "act": 1, "seal": 0})
			elif name == "@talk_reader":
				tv._talk(Talk.CARD_READER, {"act": 1, "seal": 0})
			else:
				tv._talk(Talk.MORVANE, {"result": "loss", "seal": 0})
			tv.dlg.finish()
		elif name.begins_with("@deeds_"):
			_deeds_step(name)
		elif name.begins_with("@shop_"):
			_shop_step(name)
		elif name.begins_with("@heroes_"):
			_heroes_step(name)
		elif name == "@talk_lull":
			var ta = G.main.current
			ta.act = 1
			ArenaTalk.start(ta)
		elif name == "@album":
			for i: int in ([0, 1, 4, 5, 7, 8, 10] if album_sel < 0 else range(Cards.count())):
				Save.profile.add_card(i)
			Save.profile.add_card(5)
			Save.profile.socket_card(5)
			Save.profile.socket_card(4)
			if album_sel >= 0: # the new cards in the sockets
				Save.profile.socket_card(20)
				Save.profile.socket_card(29)
				Save.profile.socket_card(28)
			var album_title = G.main.current
			album_title.album.open()
			album_title.album.sel = 5 if album_sel < 0 else album_sel
			album_title.state = album_title.S.CARDS
		elif name.begins_with("@album_to_"):
			var album_now = G.main.current.album
			album_now.sel = int(name.substr(10))
			Sfx.play("menu_move")
		elif name.begins_with("@credits"):
			var credits_title = G.main.current
			if name == "@credits":
				credits_title.credits.open()
				credits_title.credits.scroll_to(-CreditsView.LEAD_IN)  # the opening view, held still for the picture
				credits_title.state = credits_title.S.CREDITS
			else:
				var end: float = credits_title.credits.max_scroll()
				credits_title.credits.scroll_to(end if name == "@credits_end" else end * CREDITS_LIST_AT)
		elif name == "@options":
			var options_title = G.main.current
			options_title.options.open()
			options_title.options.sel = Settings.R_CRASH
			options_title.state = options_title.S.OPTIONS
		elif name == "@menu":
			G.main.current.state = G.main.current.S.MAIN
		elif name == "@ot_row" or name == "@daily_row" or name == "@daily_begin":
			_daily_step(name)
		elif name == "@lobby":
			G.local_devices = [G.DEV_KBM]
			var title = G.main.current
			if net == "host":
				Net.host_game()
				title.state = 2
			elif net == "join":
				Net.join_game("127.0.0.1")
				title.state = 4
			else:
				Net.start_offline()
				for d in players - 1:
					Net.add_local_device(d)
				title.state = 2
			for _i in wizard_steps:
				Net.cycle_wizard(G.DEV_KBM, 1)
			if class_pick >= 0:
				for e: Dictionary in Net.roster:
					var c := class2_pick if class2_pick >= 0 and int(e.get("slot", 0)) == 1 else class_pick
					e["cls"] = c
					var hero := Hero.make(Races.HUMAN, c, 0, "TESTER")
					for k: String in sockets_given:
						hero.sockets[Cards.socket(Cards.index_of(k))] = k
					e["hero"] = hero.to_dict()
			if not satchel_seats.is_empty():
				_pack_rows()
			if seats:
				Net.add_apprentice()
				Net.add_apprentice()
			if class_level_pick > 0: # every seat that is a hero (a saved one, --class's, an apprentice's class) at that level
				for e: Dictionary in Net.roster:
					var hd: Variant = e.get("hero", {})
					if hd is Dictionary and not (hd as Dictionary).is_empty():
						hd["level"] = class_level_pick
					if (hd is Dictionary and not (hd as Dictionary).is_empty()) or int(e.get("cls_level", 0)) > 0:
						e["cls_level"] = class_level_pick
		elif name == "@play":
			PlayerInput.bot = true
			if net == "join":
				continue
			Net.begin_game()
			await get_tree().process_frame
			var arena = G.main.current
			arena.autotest_pick_hold = pick_hold
			if arena.world and not give.is_empty():
				for q: World.Player in arena.world.players.values():
					for idx: int in give:
						WorldGrants.give(arena.world, q, idx)
			if arena.world and not relics_given.is_empty():
				WorldRelics.give_all(arena.world, relics_given)
			if arena.world and novas_given > 0:
				for q: World.Player in arena.world.players.values():
					q.bombs = novas_given
			if arena.world and hearts_given > 0:
				for q: World.Player in arena.world.players.values():
					q.hp = mini(hearts_given, q.max_hp)
			if arena.world and ot_mode == "offer":
				WorldOvertime.stage_offer(arena.world)
			elif arena.world and ot_mode != "":
				WorldOvertime.stage(arena.world, float(ot_mode))
			if arena.world and start_wave > 1:
				# Jump the run clock to just before the start_wave:00 mark (5 brings the Lich); the horde announces
				# the new minute itself.
				arena.world.wave = start_wave
				arena.world.wave_time = start_wave * 60.0 - 0.5
		else:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [out_dir, name])
			print("shot ", name, " fps=", Engine.get_frames_per_second(),
				" particles=", (G.main.current.fx.parts.size() if "fx" in G.main.current else 0))
	var stop := _quit_override if _quit_override > 0.0 else quit_at
	var run_ended: bool = quit_after_end >= 0.0 and cur != null and "game_over_t" in cur \
		and AutotestFilm.quit_due(quit_after_end, cur.game_over, cur.game_over_t)
	if (t > stop - 0.3 or run_ended) and cur and "lull_left" in cur:
		# Time fallback: a card shot whose state never came is taken anyway, marked as such, so a run always says why.
		for k: String in _level_seen.keys():
			_level_shot(k, 0.0, true, true)
	if t > stop or run_ended:
		get_tree().quit()


## Takes the shot `name` once `seen` has held for LEVEL_SHOT_AFTER[name] seconds in a row (or at once as a fallback).
func _level_shot(name: String, delta: float, seen: bool, fallback: bool) -> void:
	if _level_shots.has(name):
		return
	_level_seen[name] = float(_level_seen[name]) + delta if seen else 0.0
	if not fallback and float(_level_seen[name]) < float(LEVEL_SHOT_AFTER[name]):
		return
	_level_shots[name] = true
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot %s%s" % [name, " (fallback: the state never showed)" if fallback else ""])


## True while some wizard's tray is open and fully face up (with `more`: two such trays, or one with more draws
## waiting behind its hand).
func _any_tray(cur: Node, more: bool) -> bool:
	if cur.game_over or cur.paused:
		return false
	var open := 0
	for slot: int in cur.vp.keys():
		if cur._tray_shown(slot) and cur._tray_turn(slot, (cur.vp[slot].choices as Array).size() - 1) >= 1.0:
			if not more or cur._draws(slot) > 1:
				return true
			open += 1
	return more and open >= 2


## True while some living wizard's tab shows (draws waiting, tray closed), so its head marker is up too.
func _any_tab(cur: Node) -> bool:
	if cur.game_over or cur.paused:
		return false
	for slot: int in cur.vp.keys():
		if cur._draws(slot) > 0 and not cur._tray_shown(slot) and cur.vp[slot].alive:
			return true
	return false


## Waits for a big horde, then books PERF_FRAMES frames: wall frame time, each system's script time (PerfMeter)
## and draw calls. Prints one PERF line per system and quits.
func _perf_tick() -> void:
	var cur = G.main.current if G.main else null
	if cur == null or not ("world" in cur) or cur.world == null:
		return
	var n: int = cur.world.enemies.size()
	if not PerfMeter.on:
		if n >= PERF_ENEMIES or t > quit_at - 20.0:
			PerfMeter.reset()
			PerfMeter.on = true
			if perf_hide != "" and perf_hide in cur:
				(cur.get(perf_hide) as CanvasItem).visible = false
			_perf_frames.clear()
		return
	_perf_frames.append(Time.get_ticks_usec())
	_perf_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_perf_peak = maxi(_perf_peak, n)
	if _perf_frames.size() < PERF_FRAMES:
		return
	PerfMeter.on = false
	var gaps: Array = []
	for i in range(1, _perf_frames.size()):
		gaps.append(float(_perf_frames[i] - _perf_frames[i - 1]) / 1000.0)
	gaps.sort()
	var f := float(gaps.size())
	print("PERF frames=%d enemies_peak=%d particles=%d draw_calls=%.0f frame_ms p50=%.1f p95=%.1f" % [
		PERF_FRAMES, _perf_peak, cur.fx.parts.size(), float(_perf_draws) / PERF_FRAMES, gaps[int(f * 0.5)], gaps[int(f * 0.95)]])
	var names: Array = PerfMeter.acc.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return PerfMeter.acc[a] > PerfMeter.acc[b])
	var total := 0.0
	for k: String in names:
		var ms: float = float(PerfMeter.acc[k]) / 1000.0 / PERF_FRAMES
		total += ms
		print("PERF %-14s %6.2f ms/frame" % [k, ms])
	print("PERF %-14s %6.2f ms/frame" % ["total_script", total])
	get_tree().quit()


## --fall: slot 1 falls at fall_at s of run time and calls for help at once (as her nova would); shots of the call's
## ping, of her spirit (clock running) and of a ritual about half done. Bots may raise her before the last one.
func _fall_tick(cur: Node) -> void:
	var w: World = cur.world
	if not w.players.has(1) or w.players.size() < 2:
		return
	var p: World.Player = w.players[1]
	match _fall_step:
		0:
			if w.wave_time >= fall_at and p.alive and not w.is_picking():
				p.invuln = 0.0
				w.hurt_player(p, 99)
				if p.down:
					w.emit(World.EV_CALL, p.pos.x, p.pos.y, p.slot, 0)
					_fall_step = 1
					_fall_t = t
		1:
			if t - _fall_t > 0.3:
				_fall_shot("fallen_call")
				_fall_step = 2
		2:
			if t - _fall_t > 0.8:
				_fall_shot("fallen")
				_fall_step = 3
		3:
			if not p.down:
				print("fallen_ritual: she rose before the shot")
				_fall_step = 4
				return
			var q: World.Player = w.players[0]
			q.pos = p.pos + Vector2(4, 3)
			q.invuln = maxf(q.invuln, 0.5)
			if p.revive >= 0.45:
				_fall_shot("fallen_ritual")
				_fall_step = 4


func _fall_shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("shot ", name)


## --second: stages slot 0's second effect once, then takes its shots (see second_film).
func _second_film_tick(w: World) -> void:
	if not w.players.has(0):
		return
	var p: World.Player = w.players[0]
	var lv5 := Classes.has_second(p.cls_level)
	var key := Classes.second_key(p.skill) if lv5 else Classes.skill_key(p.skill)
	if lv5 and _second_first_t < 0.0 and w.record.used_by(p.slot, key) > 0:
		_second_first_t = t # the run's first: its name rises over her
	var shown := _second_frame_shown()
	for i: int in range(SECOND_FIRST_SHOTS.size()):
		var fname := "second_%s_first_%s" % [key, "ab"[i]]
		if shown and _second_first_t >= 0.0 and not _second_shots.has(fname) and t - _second_first_t >= float(SECOND_FIRST_SHOTS[i]):
			_second_shots[fname] = true
			_fall_shot(fname)
	if not _second_staged:
		if w.wave_time >= second_stage_at and p.alive and not w.is_picking():
			_second_staged = true
			_second_staged_t = t
			_second_film_stage(w, p)
			_second_base = w.record.used_by(p.slot, key) if lv5 else p.bombs
		return
	for i: int in range(SECOND_STAGE_SHOTS.size()):
		var sname := "second_%s_stage_%s" % [key, "abc"[i]]
		if shown and not _second_shots.has(sname) and t - _second_staged_t >= float(SECOND_STAGE_SHOTS[i]):
			_second_shots[sname] = true
			_fall_shot(sname)
	var safe := Classes.skill_value(Classes.SK_AEGIS, "safe")
	var shield_left := p.aegis_t if lv5 else (p.invuln if _second_at > 0.0 else 0.0)
	if shown and p.skill == Classes.SK_AEGIS and not _second_shots.has("shield") and shield_left > 0.0 \
			and shield_left < ArenaDrawSkills.AEGIS_SWELL * 0.5:
		_second_shots["shield"] = true
		_fall_shot("second_%s_shield" % key)
	if _second_at < 0.0:
		if (w.record.used_by(p.slot, key) > _second_base) if lv5 else (p.bombs < _second_base):
			# AEGIS below level 5: its moment is the shield's end, when a level 5 one bursts.
			_second_at = t + (safe if p.skill == Classes.SK_AEGIS and not lv5 else 0.0)
		return
	for i: int in range(SECOND_SHOTS.size()):
		var name := "second_%s_%s" % [key, "abcde"[i]]
		if shown and not _second_shots.has(name) and t - _second_at >= float(SECOND_SHOTS[i]):
			_second_shots[name] = true
			_fall_shot(name)


## True when the frame the viewport holds was drawn in the blink's shown phase (ArenaDrawWorld._draw_player skips a
## hero unhurt after a hit on the even 20ths of the arena's time). This node runs before the arena each frame, so the
## arena's time read here is the one that frame was drawn with.
func _second_frame_shown() -> bool:
	var cur = G.main.current if G.main else null
	return cur != null and "time" in cur and int(float(cur.time) * 20.0) % 2 == 1


## The state slot 0's second effect needs (as tests/bot/cover/second.gd deals it), and a nova charge to use it.
func _second_film_stage(w: World, p: World.Player) -> void:
	p.bombs = maxi(p.bombs, 1)
	if p.skill == Classes.SK_SANCTUARY:
		var away := SECOND_FALLEN if p.pos.x < G.ARENA.get_center().x else -SECOND_FALLEN
		for q: World.Player in w.players.values():
			if q != p and q.alive:
				q.pos = (p.pos + Vector2(away, 0)).clamp(G.ARENA.position + Vector2(5, 6), G.ARENA.end - Vector2(5, 2))
				WorldPlayers._fall(w, q)
				return
		return
	if p.skill == Classes.SK_PROVOKE or p.skill == Classes.SK_AEGIS: # her teammate at her side in the ring, to cover
		for q: World.Player in w.players.values():
			if q != p and q.alive:
				q.pos = (p.pos + Vector2(SECOND_MATE, 0)).clamp(G.ARENA.position + Vector2(5, 6), G.ARENA.end - Vector2(5, 2))
				break
	var rings: Array = [SECOND_RING_R]
	var n := SECOND_RING
	if p.skill == Classes.SK_NOVA:
		var persona := SmashBot.persona_from_name(Flags.get_arg("persona", "casual"))
		p.hp = mini(p.hp, int(SmashBot.PERSONAS[maxi(0, persona)].nova_hp))
		rings = [SECOND_NOVA_R]
	elif p.skill == Classes.SK_VOLLEY:
		rings = SECOND_VOLLEY_RINGS
		n = SECOND_VOLLEY_N
	for ri: int in range(rings.size()):
		for i: int in range(n):
			var at := p.pos + Vector2.from_angle((i + 0.5 * ri) * TAU / n) * float(rings[ri])
			var e := w.spawn_enemy(World.GOBLIN, 0, at.clamp(G.ARENA.position + Vector2(5, 6), G.ARENA.end - Vector2(5, 2)))
			e.hp = SECOND_RING_HP
			e.maxhp = SECOND_RING_HP


## --class_up: books each human seat's hero in memory as reaching --class_level this run, for the results (the run is
## scripted: nothing is saved). The hero keeps her seat's name and class.
func _class_up_stage() -> void:
	var prof: Profile = Save.profile
	prof.last_hero_levels = {}
	for r: Dictionary in Net.my_slots():
		if class_up_seats >= 0 and prof.last_hero_levels.size() >= class_up_seats:
			break
		var hd: Dictionary = r.get("hero", {})
		var h := Hero.from_dict(hd) if not hd.is_empty() else Hero.make(Races.HUMAN, int(r.get("cls", 0)))
		h.name = String(CLASS_UP_NAMES[clampi(h.cls, 0, CLASS_UP_NAMES.size() - 1)])
		h.level = class_level_pick
		prof.heroes.append(h)
		Net.seat_heroes[int(r.device)] = prof.heroes.size() - 1
		prof.last_hero_levels[prof.heroes.size() - 1] = 1


## --fate: deals the forced fates and takes their shots (see fates_forced).
func _fate_tick(cur: Node) -> void:
	var w: World = cur.world
	if not fates_forced.is_empty() and w.phase == World.PH_FIGHT and w.wave_time >= _fate_next:
		_fate_next = w.wave_time + 12.0
		var id: int = fates_forced.pop_front()
		var at := w.party_center()
		WorldShrines._queue_gamble(w, {"t": w.wave_time + w.tune.team_reel, "slot": 0, "kind": Gamble.TEAM, "outcome": id, "stake": 0, "pos": at})
		w.emit(World.EV_SHRINE, at.x, at.y, 0, Gamble.TEAM * 16 + id)
		if fates_forced.is_empty():
			_fate_hud_at = w.wave_time + w.tune.team_reel + 4.0
	for b: Dictionary in cur._bets:
		var key := "fate_%d" % int(b.outcome)
		if b.kind == Gamble.TEAM and b.t > b.spin + 0.6 and not _fate_shots.has(key):
			_fate_shots[key] = true
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, key])
			print("shot ", key)
	if _fate_hud_at > 0.0 and w.wave_time >= _fate_hud_at:
		_fate_hud_at = -1.0
		get_viewport().get_texture().get_image().save_png("%s/fate_hud.png" % out_dir)
		print("shot fate_hud")


## --hazard: lays the rows and the stand-ins once, then takes the two shots (see hazard_at).
func _hazard_tick(w: World) -> void:
	if w.phase != World.PH_FIGHT:
		return
	if not _hazard_shots.has("laid") and w.wave_time >= hazard_at:
		_hazard_shots["laid"] = w.wave_time
		var c := w.party_center()
		w.add_hazard(Hazards.FIRE, c + Vector2(-45, 10), c + Vector2(-45, 10), 22.0, HAZARD_WARN, 3.0, -1, 0, true)
		w.add_hazard(Hazards.FLAME, c + Vector2(20, -50), c + Vector2(90, 30), 6.0, HAZARD_WARN, 3.0, -1, 0, true)
		w.add_hazard(Hazards.SAFE, c + Vector2(60, 50), c + Vector2(60, 50), 28.0, HAZARD_WARN, 0.6, -1, 0, true)
		for t: int in range(Bestiary.BLOAT, Bestiary.count()):
			var at := c + Vector2.from_angle(TAU * (t - Bestiary.BLOAT) / (Bestiary.count() - Bestiary.BLOAT)) * 95.0
			if not Bestiary.has_flag(t, Bestiary.F_BOSS):
				var e := w.spawn_enemy(t, 0, at)
				e.hp = 9999.0
				e.maxhp = 9999.0
	if not _hazard_shots.has("laid"):
		return
	var since: float = w.wave_time - float(_hazard_shots["laid"])
	if since >= HAZARD_WARN * 0.5 and not _hazard_shots.has("warn"):
		_hazard_shots["warn"] = true
		_fall_shot("hazard_warn")
	if since >= HAZARD_WARN + 0.25 and not _hazard_shots.has("hot"):
		_hazard_shots["hot"] = true
		_fall_shot("hazard_hot")


## --kinds: rings the named kinds round the party and takes their shots (see kinds_shown).
func _kinds_tick(w: World) -> void:
	if w.phase != World.PH_FIGHT or w.is_picking():
		return
	if w.wave_time >= kinds_at and (_kinds_next < 0.0 or w.wave_time >= _kinds_next):
		_kinds_next = w.wave_time + KINDS_EVERY
		var c := w.party_center()
		var n := kinds_shown.size() * 2
		for i: int in range(n):
			var e := w.spawn_enemy(kinds_shown[i % kinds_shown.size()], 0, c + Vector2.from_angle(TAU * i / n + 0.3) * kinds_ring)
			e.hp *= KINDS_HP
			e.maxhp = e.hp
		if not _kinds_shots.has("start"):
			_kinds_shots["start"] = w.wave_time
	if not _kinds_shots.has("start"):
		return
	var since: float = w.wave_time - float(_kinds_shots["start"])
	var keyed: Array = [["kinds_ring", since >= 0.5], ["kinds_mid", since >= 5.0], ["kinds_late", since >= KINDS_LATE]]
	for e: World.Enemy in w.enemies:
		var st: int = e.state % KindsLibrary.HOUND_SLOT_STEP if e.type == Bestiary.HOUND else e.state
		if e.type in kinds_shown and e.type != Bestiary.GUARD and st > 0 and st < 4 and since >= 0.3:
			keyed.append(["kinds_%s_%d" % [Bestiary.KINDS[e.type][Bestiary.K_KEY], st], true])
	for h: Hazards.Hazard in w.hazards:
		keyed.append(["kinds_row%d_%s" % [h.kind, "warn" if h.warn > 0.0 else "hot"], h.warn < h.warn0 * 0.6 if h.warn > 0.0 else h.hot > 0.0])
	var seen := {}
	for shot: Array in keyed:
		if shot[1] and not _kinds_shots.has(shot[0]) and not seen.has(shot[0]):
			seen[shot[0]] = true
			_kinds_seen[shot[0]] = int(_kinds_seen.get(shot[0], 0)) + 1
			if _kinds_seen[shot[0]] >= KINDS_HOLD:
				_kinds_shots[shot[0]] = true
				_fall_shot(shot[0])


## --boss: holds the boss's health inside the asked phase and shoots each attack step's warning and hot rows.
func _boss_tick(w: World, delta: float) -> void:
	var e: World.Enemy = w.boss
	if e == null or e.dead or e.entering or w.phase != World.PH_FIGHT:
		return
	_boss_in += delta
	if fall_turn and e.final and int(e.enter_dir.y) == 1 and e.turn > 0.0 and e.turn < FALL_TURN_LEFT:
		fall_turn = false
		fall_at = maxf(w.wave_time, 0.01) # _fall_tick drops slot 1 now: THE NINTH PAGE comes a moment later
	if boss_phase >= 0 and _boss_in >= boss_wait:
		var lines: Array = [1.0, 0.75, 0.35, 0.0] if e.final else [1.0, Bosses.PHASE_AT, 0.0]
		var hi: float = lines[mini(boss_phase, lines.size() - 2)]
		var lo: float = lines[mini(boss_phase, lines.size() - 2) + 1]
		var f := e.hp / e.maxhp
		if f > hi - 0.01 or f < lo + 0.02:
			e.hp = e.maxhp * (lo + 0.6 * (hi - lo))
	var step := "%d" % e.state
	if e.type == Bestiary.GHOSTWRITER and BossGhostwriter.word_of(w.boss_arg) != BossGhostwriter.WORD_NONE:
		step = BossGhostwriter.WORDS[BossGhostwriter.word_of(w.boss_arg)].to_lower() + ("_%d" % e.state)
	if step != _boss_step:
		_boss_step = step
		_boss_step_t = 0.0
	_boss_step_t += delta
	var name := "%s_%s" % [boss_key, step]
	if _boss_step_t >= BOSS_SHOT_AFTER and not _boss_shots.has(name + "_warn"):
		var warning := false
		for h: Hazards.Hazard in w.hazards:
			warning = warning or (h.owner == e.id and h.warn > 0.0)
		if warning:
			_boss_shots[name + "_warn"] = true
			_fall_shot(name + "_warn")
	if not _boss_shots.has(name + "_hot"):
		for h: Hazards.Hazard in w.hazards:
			if h.owner == e.id and h.fired and h.hot > 0.0 and h.kind != Hazards.LANE:
				_boss_shots[name + "_hot"] = true
				_fall_shot(name + "_hot")
				break


## The gift shots (see GIFT_LAND_AFTER): halfway through a flight, and just after a landing, once per moment.
func _gift_tick(cur: Node) -> void:
	for f: Dictionary in ArenaGifts.flights:
		var k := (float(cur.time) - float(f.t0)) / float(f.life)
		var fly := "gift_%s_fly" % Bosses.GIFT_KEYS[int(f.moment)].trim_prefix("gift_")
		if k >= 0.5 and k < 0.8 and not _gift_shots.has(fly):
			_gift_shots[fly] = true
			_fall_shot(fly)
	var land: Dictionary = ArenaGifts.last_land
	var moment := int(land.moment)
	if moment >= 0 and float(cur.time) - float(land.t) >= GIFT_LAND_AFTER:
		var name := "gift_%s_land" % Bosses.GIFT_KEYS[moment].trim_prefix("gift_")
		if not _gift_shots.has(name):
			_gift_shots[name] = true
			_fall_shot(name)


## The Overtime shots (see ot_mode), each once, as its state shows; with --overtime=offer seat 1 says yes.
func _ot_tick(cur: Node, delta: float) -> void:
	var st := ArenaOvertime.state(cur)
	if st == WorldOvertime.OT_OFFER and cur.world:
		var into: float = cur.world.tune.ot_offer - float(cur.vot[WorldOvertime.F_LEFT])
		if into > 1.0:
			_ot_shot("ot_offer")
		if ot_mode == "offer" and into > OT_YES_AFTER:
			cur.world.choose_overtime(true)
	var b: Dictionary = cur.banner
	if float(b.t) > 0.0 and str(b.act) == "THE WIN IS BOOKED" and float(b.max) - float(b.t) > 0.8:
		_ot_shot("ot_card")
	if float(b.t) > 0.0 and b.has("foes") and Lore.OVERTIME_LINES.has(str(b.text)) and float(b.max) - float(b.t) > 0.7:
		_ot_shot("ot_omen_%d" % (Lore.OVERTIME_LINES.find(str(b.text)) + 1))
	_ot_on = _ot_on + delta if st == WorldOvertime.OT_ON and float(b.t) <= 0.0 else 0.0
	if _ot_on > OT_PLATE_AFTER:
		_ot_shot("ot_plate")
	# THE TOWER HOLDS once its card has stood a while with no level-up tray over it for OT_CLEAR s (a bot opens and
	# closes hers in a few frames), or as the card is about to go.
	var held: float = float(cur.time) - float(cur.ot.get("held_t", cur.time))
	_ot_clear = _ot_clear + delta if st == WorldOvertime.OT_HELD and not cur._local_tray_open() else 0.0
	if st == WorldOvertime.OT_HELD and held > 1.4 and (_ot_clear > OT_CLEAR or held > cur.world.tune.ot_hold - 0.4):
		_ot_shot("ot_holds")
	if cur.game_over and cur.game_over_t > 3.4 and not (cur.ot.get("win", {}) as Dictionary).is_empty():
		_ot_shot("ot_results")


func _ot_shot(name: String) -> void:
	if not _ot_shots.has(name):
		_ot_shots[name] = true
		_fall_shot(name)


## One setup step of the --daily shots: the profile in memory opens the Daily Draw (THE LAST LICH) and holds an
## Overtime best at WIZARD and a best score for the day (never saved: scripted runs write nothing); the step row
## steps onto the Daily Draw; START begins it through its table, the bots playing the run.
func _daily_step(name: String) -> void:
	var title = G.main.current
	var prof: Profile = Save.profile
	match name:
		"@ot_row":
			prof.deeds["ARCHLICH"] = true
			prof.ot_best[str(Seals.MIN + 1)] = 372.0
			prof.daily_day = daily_key
			prof.daily_day_best = 48210
			prof.daily_best = 61375
			title.seal_focus = true
		"@daily_row":
			title.seal_view = Seals.MIN
			title._step_seal(-1)
		"@daily_begin":
			PlayerInput.bot = true
			title._begin()


## One setup step of the --deeds shots: a profile with some deeds earned (never saved: scripted runs write nothing).
func _deeds_step(name: String) -> void:
	var view = G.main.current
	var prof: Profile = Save.profile
	match name:
		"@deeds_near":
			view.room.pos = Sanctum.THINGS[Sanctum.DEEDS][1] + Vector2(10, 12)
		"@deeds_book":
			for api: String in ["ARCHLICH", "SOLO_WIN", "TEN_MINUTES", "EVOLVE", "WIN_MAGE", "WIN_HUMAN", "EVO_FIRE", "WIN_SEAL_8",
					"KILLS_1K"]:
				prof.deeds[api] = true
			view.deeds_book.open(prof)
			view.deeds_book.sel = 4
			view.deeds_open = true
		"@deeds_scroll":
			view.deeds_book._select(34)
		"@deeds_new": # the last page: § 50's deeds, four of them earned, THE FIRST PAGE selected
			for api: String in ["LEVEL_5", "EVO_LODESTAR", "TWO_ROADS", "OVERTIME"]:
				prof.deeds[api] = true
			view.deeds_book.top = DeedsBook.count() - DeedsBook.VISIBLE
			view.deeds_book.sel = Achievements.api_names().find("LEVEL_5")
		"@deeds_down": # the next deed, as the down key moves it (THE TOWER REMEMBERS after THE FIRST PAGE)
			view.deeds_book._select(view.deeds_book.sel + 1)
			Sfx.play("menu_move")


## --deeds-held: the in-memory profile (a scripted run never writes it) holds the named deeds, "all" for every one and
## "-API" taking one out, the roads its evolution deeds prove (Profile.evos_taken), and the runs they tell of (a win
## with THE LAST LICH, five runs lost with THE TOWER REMEMBERS), as a later run's profile would.
func _hold_deeds(names: Array[String]) -> void:
	var held := {}
	for n: String in names:
		if n == "all":
			for api: Variant in Achievements.api_names():
				held[str(api)] = true
		elif n.begins_with("-"):
			held.erase(n.substr(1))
		else:
			held[n] = true
	var prof: Profile = Save.profile
	for api: String in held:
		prof.deeds[api] = true
	for k: String in Achievements.evolutions_of_deeds(prof.deeds):
		prof.evos_taken[k] = true
	prof.wins = maxi(prof.wins, 1 if held.has("ARCHLICH") else 0)
	prof.runs = maxi(prof.runs, prof.wins + (Achievements.RUNS_LOST if held.has("FALLS_5") else 0))


## One setup step of the --heroes shots: a few heroes in the profile (never saved: scripted runs write nothing), the
## roster open over the Sanctum, then the builder on each step and a sheet.
func _heroes_step(name: String) -> void:
	var view = G.main.current
	var prof: Profile = Save.profile
	var ro: HeroRoster = view.roster
	var b: HeroBuilder = ro.builder
	match name:
		"@heroes_near":
			view.room.pos = Sanctum.THINGS[Sanctum.MIRROR][1] + Vector2(10, 10)
		"@heroes_roster":
			prof.heroes = [Hero.make(Races.HUMAN, Classes.MAGE, 1, "HESPER"), Hero.make(Races.ORC, Classes.KNIGHT, 0, "GRAKK"),
				Hero.make(Races.ELF, Classes.ARCHER, 0, "ISOLDE"), Hero.make(Races.DWARF, Classes.PRIEST, 0, "BRUNA")]
			prof.heroes[0].add_xp(900)
			prof.heroes[1].add_xp(250)
			prof.hero = 0
			prof.runs = 14
			prof.wins = 3
			for i: int in [0, 4, 5]:
				prof.add_card(i)
			ro.open(prof, G.DEV_KBM)
			ro.sel = 1
			view.roster_open = true
		"@heroes_race":
			ro.do_action(HeroRoster.A_NEW)
			b.sel = Races.ORC
		"@heroes_class":
			b.choose(Races.ORC)
			b.sel = Classes.PALADIN
		"@heroes_school":
			b.choose(Classes.MAGE)
			b.sel = 1
		"@heroes_name":
			b.choose(1)
			b.ouija.text = "ASHEN"
			b.ouija.row = 2
			b.ouija.col = 4
		"@heroes_confirm":
			b.submit_name()
		"@heroes_sheet":
			b.active = false
			if class_level_pick > 0:
				prof.heroes[sheet_hero].level = class_level_pick
			if class_pick >= 0: # --class= with --heroes: the sheet's hero is of that class (the presets hold no paladin)
				prof.heroes[sheet_hero].cls = class_pick
			for c: int in [29, 20, 28]: # THE GHOST WRITER, THE POWDER KEG, THE CHANDELIER
				prof.heroes[sheet_hero].sockets[Cards.socket(c)] = Cards.key(c)
			ro.sheet.open(prof, sheet_hero)
			ro.sheet.sel = 2



## --satchel: each human row of the roster holds a hero with her seat's filmed pockets and keepsake (Net._fill_hero
## cleans it, as the lobby's rows are), so World.apply_hero packs them before the first step.
func _pack_rows() -> void:
	var n := 0
	for e: Dictionary in Net.roster:
		if bool(e.get("ai", false)):
			continue
		var seat: Dictionary = satchel_seats[mini(n, satchel_seats.size() - 1)]
		n += 1
		var hd: Variant = e.get("hero", {})
		var h := Hero.from_dict(hd) if hd is Dictionary and not (hd as Dictionary).is_empty() \
			else Hero.make(Races.HUMAN, Classes.MAGE, 0, "TESTER")
		h.pockets = (seat.pockets as Array).duplicate(true)
		h.keepsake = String(seat.keepsake)
		Net._fill_hero(e, h.to_dict())


## satchel_<kind>.png: the first box of each kind SATCHEL_SHOT_AFTER s up (satchel_<kind>_p<n>.png when it is another
## seat's than the first of its kind); keepsake_glint.png: a worn keepsake's first twinkle at its brightest, once the
## boxes are done.
func _satchel_shot_tick(cur: Node) -> void:
	var names := {WorldSatchel.SHOW_KEEPSAKE: "keepsake", WorldSatchel.SHOW_KEEP: "keep", WorldSatchel.SHOW_ELIXIR_PACKED: "elixir_packed",
		WorldSatchel.SHOW_FLASK: "flask", WorldSatchel.SHOW_BOOK: "book"}
	var boxes: Array = cur.get_meta(ArenaDrawSatchel.META_BOXES, [])
	for b: Dictionary in boxes:
		var kind: String = names.get(int(b.what), "")
		var age: float = cur.time - float(b.at)
		if kind == "" or float(b.at) < 0.0 or age < SATCHEL_SHOT_AFTER or age >= ArenaDrawSatchel.BOX_T:
			continue
		var slot := int(b.slot)
		if int((cur.vp.get(slot, {}) as Dictionary).get("keep", -1)) >= 0 and not _glint_bright(cur, slot):
			continue # a keepsake's wearer: wait for a twinkle at its brightest (one comes every GLINT_LIFE s)
		var shot := kind
		if _satchel_shots.has(kind):
			if int(_satchel_shots[kind]) == slot:
				continue
			shot = "%s_p%d" % [kind, slot + 1]
		if _satchel_shots.has(shot):
			continue
		_satchel_shots[shot] = slot
		_fall_shot("satchel_" + shot)
	if _satchel_shots.has("glint") or not boxes.is_empty() or cur._anyone_picking() or not cur.fx.texts.is_empty():
		return
	for p: Dictionary in cur.vp.values():
		if int(p.get("keep", -1)) < 0 or not bool(p.alive):
			continue
		if _glint_bright(cur, int(p.slot)):
			_satchel_shots["glint"] = true
			_fall_shot("keepsake_glint")
			return


## True while one of seat `slot`'s keepsake twinkles is near its brightest: they take turns, one GLINT_LIFE s each
## (ArenaDrawSatchel.glint), so one is every GLINT_LIFE s.
func _glint_bright(cur: Node, slot: int) -> bool:
	var turn := fposmod(cur.time / ArenaDrawSatchel.GLINT_EVERY + slot * 0.37, 1.0) * ArenaDrawSatchel.GLINT_SPOTS.size()
	var k := fposmod(turn, 1.0)
	return k > 0.4 and k < 0.6


## --hurt: slot 0 takes a hit worth all her hearts at that run time; the shots follow it.
func _hurt_tick(cur: Node) -> void:
	var w: World = cur.world
	if not w.players.has(0):
		return
	var p: World.Player = w.players[0]
	match _hurt_step:
		0:
			if w.wave_time >= hurt_at and p.alive and not w.is_picking():
				p.invuln = 0.0
				w.hurt_player(p, maxi(p.hp, 1))
				if w.record.used("prov_elixir") > 0 or p.down or not p.alive: # a ward's shrug is tried again
					_hurt_step = 1
					_hurt_t = t
		1:
			if t - _hurt_t > 0.3:
				_fall_shot("elixir")
				_hurt_step = 2
		2:
			if t - _hurt_t > 1.2:
				_fall_shot("elixir_after")
				_hurt_step = 3


## The KEEP film's steps: books the finds as the run ends, every seat but seat 0 marks hers KEPT, then seat 0 makes
## the presses of keep_steps one a KEEP_FILM_EVERY s from KEEP_FILM_STEP, results_keep_<n>.png KEEP_FILM_SHOT s after
## each.
const KEEP_FILM_OTHERS := 2.6
const KEEP_FILM_STEP := 3.5
const KEEP_FILM_EVERY := 0.6
const KEEP_FILM_SHOT := 0.45

func _keep_tick(cur: Node) -> void:
	if _keep_step == 0:
		if cur.results == null:
			return
		var prof: Profile = Save.profile
		var seats := {}
		var n := 0
		for r: Dictionary in Net.my_slots():
			var slot := int(r.slot)
			while prof.heroes.size() <= n:
				prof.heroes.append(Hero.new())
			seats[slot] = n
			for f: Array in keep_finds[mini(n, keep_finds.size() - 1)]:
				cur.results.add_find(slot, int(f[0]), int(f[1]))
			n += 1
		prof._book_satchel(cur.results, seats)
		_keep_step = 1
		return
	if _keep_step == 1:
		if cur.game_over_t > KEEP_FILM_OTHERS:
			for slot: Variant in Save.profile.last_keep:
				if int(slot) != 0:
					ArenaResultsView.keep_mark(cur, int(slot), true)
			_keep_step = 2
		return
	var i := _keep_done
	if i >= keep_steps.size():
		return
	var at := KEEP_FILM_STEP + KEEP_FILM_EVERY * i
	if _keep_step == 2 and cur.game_over_t > at:
		match keep_steps[i]:
			"R":
				ArenaResultsView.keep_step(cur, 0, 1)
			"L":
				ArenaResultsView.keep_step(cur, 0, -1)
			"K":
				ArenaResultsView.keep_mark(cur, 0, true)
			"U":
				ArenaResultsView.keep_mark(cur, 0, false)
		_keep_step = 3
	elif _keep_step == 3 and cur.game_over_t > at + KEEP_FILM_SHOT:
		_fall_shot("results_keep_%d" % (i + 1))
		_keep_done += 1
		_keep_step = 2


## --shop: one step of the film (see --shop above), in the Sanctum.
func _shop_step(name: String) -> void:
	var view = G.main.current
	var prof: Profile = Save.profile
	var sh: Shop = view.shop
	var things := Shop.things()
	var pick := func(key: String, kind: String = Shop.K_META) -> void:
		for i: int in range(things.size()):
			if things[i].key == key and things[i].kind == kind:
				sh.sel = i
	match name:
		"@shop_open":
			prof.crystals = 640
			prof.seal_best = 0
			prof.unlocks = {"might": 2, "wisdom": 1, "novas": 1, "satchel": 1, "redraw": 1}
			var h := Hero.make(Races.ELF, Classes.MAGE, 0, "ELOWEN")
			h.add_xp(600)
			h.spend_point(Loot.ST_MIGHT)
			h.spend_point(Loot.ST_MIGHT)
			h.spend_point(Loot.ST_FOCUS)
			prof.heroes = [h]
			prof.hero = 0
			view.shop.open(prof)
			view.shop_open = true
			pick.call("might")
		"@shop_r", "@shop_d", "@shop_u":
			sh.move(1 if name == "@shop_r" else 0, 1 if name == "@shop_d" else (-1 if name == "@shop_u" else 0))
			Sfx.play("menu_move")
		"@shop_max":
			prof.unlocks["vigor"] = 2
			pick.call("vigor")
		"@shop_gate":
			pick.call("satchel")
		"@shop_buy":
			pick.call("elixir", Shop.K_PROV)
			sh.press()
		"@shop_refuse":
			prof.give_pocket(0, {"kind": Hero.POCKET_PROV, "key": "tome", "tier": Loot.COMMON}) # her second pocket
			pick.call("novas", Shop.K_PROV)
			sh.press()
		"@shop_slate":
			pick.call("respec")
			sh.press()
		"@shop_satchel":
			view.shop_open = false
			prof.unlocks["satchel"] = 2
			var h: Hero = prof.heroes[0]
			for c: int in [23, 22, 26]: # THE FIRESTARTER (painted), THE SHIELD-BEARER, THE FALLEN STAR
				prof.add_card(c)
				h.sockets[Cards.socket(c)] = Cards.key(c)
			prof.give_pocket(0, {"kind": Hero.POCKET_ARMOR, "key": "ward", "tier": Loot.LEGENDARY})
			prof.give_pocket(0, {"kind": Hero.POCKET_PROV, "key": "elixir", "tier": Loot.COMMON})
			prof.keepsakes = ["swift", "focus"]
			prof.wear_keepsake(0, "swift")
			view.roster.open(prof, G.DEV_KBM)
			view.roster_open = true
			view.roster.satchel.open(prof, 0)
			view.roster.satchel.sel = Cards.SOCKETS + prof.pocket_count()


## --relic films (CL § 55): relic_<key>.png the first time past RELIC_SHOT_FROM s of the arena (the horde in) its
## relic's look is at its height with no plate up (ArenaRelicView.look_up), relic_plate.png as the first plate has been
## up RELIC_PLATE_AFTER s, relic_reel.png RELIC_REEL_AFTER s after a chest's reel stopped on a relic; RELIC_PAUSE_AT s
## before the film quits the run pauses and relic_pause.png shows what each wizard holds, RELIC_PAUSE_SHOT s later.
const RELIC_SHOT_FROM := 10.0
const RELIC_PAUSE_AT := 1.2
const RELIC_PAUSE_SHOT := 0.4
const RELIC_PLATE_AFTER := 0.35
const RELIC_REEL_AFTER := 0.25
var _relic_shot := {}


func _relic_shots(cur: Node) -> void:
	var n := ArenaRelicView.of(cur)
	if n == null:
		return
	var due: Array[String] = []
	for r: int in range(Loot.RELIC_COUNT):
		var key := "relic_" + Loot.item_key(Loot.relic_index(r))
		if not _relic_shot.has(key) and cur.time >= RELIC_SHOT_FROM and n.look_up(r):
			due.append(key)
	for pl: ArenaRelicView.RvPlate in n.plates:
		if not _relic_shot.has("relic_plate") and n.plate_shown(pl) and pl.age >= RELIC_PLATE_AFTER:
			due.append("relic_plate")
	for rv: Dictionary in cur._reveals:
		if not _relic_shot.has("relic_reel") and Loot.relic_of(int(rv.item)) >= 0 and float(rv.t) >= cur.REEL_SPIN + RELIC_REEL_AFTER:
			due.append("relic_reel")
	var stop := _quit_override if _quit_override > 0.0 else quit_at
	if not _relic_shot.has("pause_at") and t >= stop - RELIC_PAUSE_AT and not cur.game_over:
		_relic_shot["pause_at"] = t
		if not cur.paused:
			cur._toggle_pause()
	if _relic_shot.has("pause_at") and not _relic_shot.has("relic_pause") and t >= float(_relic_shot["pause_at"]) + RELIC_PAUSE_SHOT:
		due.append("relic_pause")
	if due.is_empty():
		return
	var img := get_viewport().get_texture().get_image()
	for name: String in due:
		_relic_shot[name] = true
		img.save_png("%s/%s.png" % [out_dir, name])
		print("shot ", name)
