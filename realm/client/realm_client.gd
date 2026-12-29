class_name RealmClient
extends Node2D
## HORDE & HEARTH's realm client: a lockstep player. The native module (RealmLink, realm/godot) holds the
## socket and the whole field, simulated from every player's inputs with the server's hash checked; this
## script sends the player's input 20 times a second, draws the predicted hero at once and the horde gliding
## between the 20 ticks a second, and shows the HUD.
## The simulation runs on a worker thread inside the module: this script draws the newest finished frame, so
## a slow tick never stalls a frame. The field's pieces are in field/: FieldArt (pictures by file name, with
## stand-ins), FieldHud, FieldFx (skills and effects), FieldWorld, FieldSound.
## godot --path realm/client -- [--server=127.0.0.1:7777] [--class=0..4] [--race=0..3] [--zoom=N] [--bot]
##   [--window=1440x810] [--shots=DIR --secs=N [--zooms=1,2,4] [--emote=wave]] [--debug=0|1] [--mute] [--air=0] [--mini=0] [--fake=tide,boss,rite,moon,storm,souls,curse,shrine,camp,gather,enter,fall,grave,menu,map,gate,bounty,levelup,splats,casts,arms,night,tale,bands,volleys,shards]
##   [--bars=1|0|all] (monster health bars: the hurt and the ranked near her, none, or every drawn monster (bench))
## A scripted run (--shots) plays as the bot, records each zoom (--zooms, by default 1, 2, 4 and --zoom) for
## --secs seconds, saves DIR/zoom<N>.png and DIR/stats.json, prints one CLIENT_FRAMES line and quits (exit 1
## if it never joined or a hash check failed). --zoom=8 at 1440x810 shows 3 840 x 2 160 px of the field: a
## whole rally's horde.
## Keys: arrows or WASD move; Space skill 1, E skill 2, R the ultimate (held); F interact (hold to bank);
## 4 5 6 potions; 1 / 2 / 3 zoom 1 / 2 / 4; F3 the numbers; Esc quits.

## The shell's hand-off (realm/client/ui/shell.gd): a field joined with a gateway ticket instead of a class and race.
## `embedded` skips the window and quits: Esc emits `escaped` and the shell decides. `script_move` (0..8) overrides
## the keys, for a scripted walk to the gate; -1 leaves them alone. `warn(text)` shows a line on the HUD.
signal escaped
## FLEE chosen in the field's settings: the shell leaves the field now (rules 7: she dies where she stands, and all
## she carries stays at her gravestone there).
signal fled

const TICK_S: float = 0.05
## Screen shake's reach at full trauma (field px) and the seconds full trauma takes to die away.
const SHAKE_PX: float = 3.0
const SHAKE_DECAY_S: float = 1.6
## The HELLO's class 0..5 joins as KNIGHT..HALBERDIER (the core's classes 1..6; 0 is the NOVICE).
const CLASS_COUNT: int = 6
const RACE_COUNT: int = 5
## Button bits of RealmLink.send_input.
const BTN_SKILL1: int = 1
const BTN_SKILL2: int = 2
const BTN_ULT: int = 4
const BTN_INTERACT: int = 8
const BTN_POTION_SHIFT: int = 4
## The BLOOD MARK's rite (rules section 14): held with interact at a waystone; the mark key sends both.
const BTN_MARK: int = 128
## Bits 8 to 11: an emote 1..8 (TownEmotes.NAMES' order), one press.
const BTN_EMOTE_SHIFT: int = 8
## Bit 12: the ride button (summon her mount, or get down; RealmLink BTN_RIDE).
const BTN_RIDE: int = 1 << 12
## The neutral ring's hint is said at most once in this many seconds (`_ring_hint`).
const RING_HINT_GAP_S: float = 12.0
## The class line waits this long after a level-up, while the level's words rise over her (`class_line`).
const LATER_WARN_S: float = 2.5
## The HUD's bounties fade for this long after a blow on her (FieldHud.fighting).
const FIGHT_FADE_S: float = 3.0
## The banner's colours when a boss rises and when it is slain (FieldHud.show_banner).
const BANNER_RISE: Color = Color(1.0, 0.38, 0.3)
const BANNER_SLAIN: Color = Color(1.0, 0.82, 0.4)
## Where she stands by the quiet zones (`ring_place`).
const PLACE_SAFE: int = 0
const PLACE_RING: int = 1
const PLACE_OPEN: int = 2
## Within this many px of a waystone the rite and banking can be held (realm/core WAYSTONE_PX).
const WAYSTONE_PX: float = 48.0
## The rite's outcomes (realm/core pvp.rs MARK_*), the Mark event's `a`.
const EV_MARK: int = 17
const EV_FALLEN: int = 7
## Her gravestone (rules 7): `a` 1 taken back or 2 lost, `b` the coin and `c` the class XP it held.
const EV_GRAVE: int = 27
const GRAVE_TAKEN: int = 1
const GRAVE_LOST: int = 2
const MARK_WORDS: Array[String] = ["", "YOU TAKE THE BLOOD MARK: HEROES WHO CARRY IT CAN STRIKE YOU", "YOU PUT THE BLOOD MARK DOWN",
	"THE BLOOD MARK IS FROM CLASS LEVEL 20", "YOU STRUCK A HERO: THE MARK STAYS FOR TEN MINUTES AFTER", "THIS REALM MARKS YOU FOR GOOD", "THE REALM MARKS YOU"]
const KEY_ZOOMS: Array[int] = [1, 2, 4]
## The emote keys in the field, one per TownEmotes.NAMES.
const EMOTE_KEYS: Array[int] = [KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12]
## The gate's guard (the double load of 12 Dec 2026: the town's gates stood on the plaza's south rim then, so she
## came into the field still holding "down", and the core ends an outing on one step south within 48 px of the gate,
## about a second's walk from where she appears; the village's gatehouse is in its north wall, the guard stays). A step south inside this ring is not sent until she has said she
## leaves: the core's 48 px and as much again, for the up to four inputs one long frame sends.
const GATE_GUARD_PX: float = 96.0
## The ring cannot be answered this soon after she appears, and a yes lasts this long.
const GATE_COOLDOWN_S: float = 2.0
const GATE_YES_S: float = 4.0
## The move codes with a step south in them, and what is left of each without it (SE -> E, S -> none, SW -> W).
const SOUTH_MOVES: Dictionary = {2: 1, 3: 0, 4: 5}
const MAX_ZOOM: int = 32
## The project's base size: zoom 1 shows this much of the field.
const BASE: Vector2 = Vector2(480, 270)
## The read rectangle reaches this far (px) past the screen, for figures walking in before the next tick.
const READ_MARGIN_PX: float = 96.0
## Input ticks owed after a long frame are all sent, up to this many; beyond it they are forgiven.
const INPUT_CATCH_UP: int = 4
const HUD_EVERY_S: float = 0.25
const SETTLE_S: float = 1.5
## A scripted run starts recording once this many ticks have been applied (or after JOIN_MAX_S).
const JOIN_TICKS: int = 40
const JOIN_MAX_S: float = 30.0
## A correction bigger than this (px) is a teleport (a fall, a respawn): the hero snaps instead of gliding.
const SNAP_PX: float = 48.0
const BG: Color = Color(0.055, 0.05, 0.075)
## The bot drinks the first potion under this share of health, at most every BOT_POTION_GAP_S.
const BOT_POTION_UNDER: float = 0.5
const BOT_POTION_GAP_S: float = 4.0

var link: RealmLink = RealmLink.new()
var embedded: bool = false
## The field the shell sent her to (-1 not known), for the way-in screen.
var entering_field: int = -1
## She is going down into THE DESCENT (the shell's `go_descent`): the way-in screen names it, not its arena.
var entering_descent: bool = false
## Her name, cut over her gravestone (the shell's; the bare client has none).
var hero_name: String = ""
## The class she chose (GameNames.CLASSES 1..6, the shell's saved hero; -1 not known). Below class level 10 the rules
## make her a NOVICE (realm/core hero.rs), but she is drawn in the look she made and the HUD names her class, as
## the town and the sheet do (28 Dec: she picked a KNIGHT and the field showed a bare novice).
var chosen_class: int = -1
var ticket_host: String = ""
var ticket_port: int = 0
var ticket: int = 0
## The ticket's 16-byte secret (FIELD_TICKET's "key"), sent in the HELLO.
var ticket_key: PackedByteArray = PackedByteArray()
var script_move: int = -1
## The buttons a script holds (BTN_SKILL1 and the like), as a player's held keys; -1 leaves the keyboard alone.
var script_buttons: int = -1
var _warn_text: String = ""
var _warn_until: float = 0.0
var _warn_prismatic: bool = false

var _host: String = "127.0.0.1"
var _port: int = 7777
var _hero_class: int = 0
var _race: int = 0
var _bot: bool = false
## --fake=ride: when she began calling her mount, and how long she stands for it (the summon is 30 ticks).
var _ride_from: float = -1.0
const RIDE_CALL_S: float = 2.5
var _zoom: int = 1
var _extra_zoom: int = 0
var _shot_zooms: Array[int] = []
var _window: Vector2i = Vector2i(1440, 810)
var _shots_dir: String = ""
var _secs: float = 6.0
## --emote=NAME (a scripted run): the bot stands and does this emote again each time it ends, and the run saves
## four pictures of it a quarter second apart (emote1..4.png) with the strip frames the core gave.
var _emote_flag: String = ""
var _emote_walk_until: float = -1.0
const EMOTE_WALK_S: float = 2.5
## The numbers panel (F3, or --debug=1): off in normal play.
var _debug: bool = false
var _mute: bool = false
## Monster health bars: "1" (the hurt and the ranked near her, the default), "0" none, "all" one on every drawn
## monster (the bench's worst case: the bar pass over the whole horde).
var _bars: String = "1"
var _fake: PackedStringArray = PackedStringArray()
var _fake_rite_at: Vector2 = Vector2.INF
## A far bell: the fields it is heard in, the wait between tolls (s), the next (the first comes a minute in).
const FAR_BELL_FIELDS: Array[int] = [0, 1, 3]
## --fake=storm: a flash this often (s).
const FAKE_STORM_S: float = 4.0
const FAR_BELL_S: Vector2 = Vector2(110.0, 230.0)
var _far_bell_at: float = 60.0
## --fake=moon: the moon's line has been told.
var _fake_moon_told: bool = false
var _fake_levelled_at: float = 0.0

var _world: Node2D = Node2D.new()
var _camera: Camera2D = Camera2D.new()
## Screen shake: trauma 0..1 from heavy blows and big kills, decaying; the camera's offset is trauma squared
## times SHAKE_PX (field px) times ShellSettings.shake, on screen only (the simulation never shakes).
var _trauma: float = 0.0
## The hit-stop (FieldFeel, shared with the sound's runs): while it holds, the figures keep the blend they had and
## she and the camera keep their place; the effects and the HUD run on.
var _stop_blend: float = 0.0
var _stop_hero: Vector2 = Vector2.ZERO
## The coin her haul held at the last frame (-1: not read yet): a rise is a pickup, heard as a climbing run.
var _last_coin: int = -1
var _soil: FieldGround = FieldGround.new()
## The stains the dead leave on the ground (--splats=0 and the settings' STAINS switch turn them off).
var _splats: FieldSplats = FieldSplats.new()
var _splats_flag: bool = true
var _fake_splats: int = 0
var _ground: RealmLayer = RealmLayer.new()
var _sites: FieldWorld = FieldWorld.new()
## The figures' 1-texel edge (`--outline=0` turns it off).
var _outline: bool = true
var _map: FieldMap = FieldMap.new()
## The corner map under the coin box (`--mini=0` hides it).
var _mini: FieldMini = FieldMini.new()
var _mini_on: bool = true
var _props: FieldProps = FieldProps.new()
## The glades (rules 6, peaceful places): what stands and lives in them, under the figures and over them.
var _glade: FieldGlade = FieldGlade.new()
var _glade_over: FieldGlade = FieldGlade.new()
## True while she stands in one: its bed plays in place of the field's.
var _in_glade: bool = false
## The glades she has walked into this outing (by index): each greets her once.
var _glades_seen: Dictionary = {}
## The vale's teaching stones (rules 6, the vale; the first field only) and whether she is in it now.
var _vale: FieldVale = FieldVale.new()
var _in_vale: bool = false
var _fx_under: FieldFx = FieldFx.new()
var _fx_over: FieldFx = FieldFx.new()
## The boss up now, by name (for its banner when it falls).
var _boss_name: String = ""
var _hero: RealmLayer = RealmLayer.new()
var _monsters: RealmBatch
var _players: HeroBatch
## The stable's mounts and pets of the heroes in view (her own pet too; her own mount is _hero's).
var _mounts: FieldBeasts = FieldBeasts.new()
var _beast_rows: PackedFloat32Array = PackedFloat32Array()
var _beast_t: float = 0.0
var _hud: FieldHud = FieldHud.new()
## The story encounters' card (rules 6, things to find).
var _tale: FieldTale = FieldTale.new()
## The settings panel (the shell's own SettingsPanel, on a layer at half size so its 960 x 540 fits the field's
## 480 x 270 canvas), or null while it is shut. Esc opens it; the field goes on under it.
var _settings: SettingsPanel = null
var _settings_layer: CanvasLayer = CanvasLayer.new()
## The bestiary over the field (B), on the settings' layer; null while shut.
var _beasts: BestiaryPanel = null
## The hero sheet over the field (H, rules 2): her points are spent here as in town, and take hold at once.
var _sheet: SheetPanel = null
## The points she could spend at the last frame (they rise when she banks a level), to tell her once.
var _last_unspent: int = -1
## The gate's guard: true once she has stood outside the ring since she appeared, when she appeared, whether a step
## south is being held back now (the HUD asks), and until when her yes lets it through.
var _gate_armed: bool = false
var _gate_since: float = -1.0
var _gate_asking: bool = false
var _gate_yes_until: float = -1.0
## True when --zoom chose the zoom (a station's run): the saved one is not read.
var _zoom_flag: bool = false
## --air=0 hides the weather whatever the settings say.
var _air_flag: bool = true
## Today's bounties, from the shell (its K_BOUNTIES), for the HUD's list.
var bounties: Dictionary = {}
## The field's mist, motes and vignette over the world (`--air=0` or the WEATHER setting off hides it).
var _air: FieldAir = FieldAir.new()
var _sound: FieldSound = FieldSound.new()
## The hour and the weather (FieldSky, round 5): `--day-s=N` a day N s long, `--hour=H` the clock at hour H now (dev
## and filming; -1 the real clock). The figure rows of the last frame (heroes, monsters) for the lamps and FieldWild.
var _sky_day_s: float = -1.0
var _sky_hour: float = -1.0
## `--look=dx,dy` (filming): the camera this far from her.
var _look: Vector2 = Vector2.ZERO
var _hero_rows: PackedFloat32Array = PackedFloat32Array()
var _clock: FieldClock = FieldClock.new()
## The wild life (FieldWild): frogs, reeds, pads, fish, rabbits, deer, sparrows under the figures; flocks and bats over.
var _wild: FieldWild = FieldWild.new()
var _wild_over: FieldWild = FieldWild.new()
## The nature sounds (FieldNature, round 6): rain, wind, the brook, crickets, and the frogs, birds and owls.
var _nature: FieldNature = FieldNature.new()
## New wild-life cells the corner map's deer may work out a frame (FieldWild.deer_near).
const MINI_DEER_CELLS: int = 40
## And how often the deer are looked for again (s).
const MINI_DEER_EVERY_S: float = 0.25
var _mini_deer_t: float = 0.0
var _mons_rows: PackedFloat32Array = PackedFloat32Array()
var _art: Dictionary = {}

var _t0_us: int = 0
var _input_acc: float = 0.0
var _move: int = 0
var _buttons: int = 0
## The neutral ring's hint (rules 6.1: nobody strikes in it): the skill keys held last frame, whether she stood in the
## ring then, and when the hint was last said.
var _ring_keys: int = 0
var _ring_was: int = 0
var _ring_said: float = -100.0
## A line for the HUD's notice held until `_later_at` (the class line, after the level-up's own words).
var _later_text: String = ""
var _later_at: float = 0.0
## Presses that are sent once: potions (bits).
var _potion_latch: int = 0
## An emote to send (1..8, TownEmotes.NAMES' order; 0 none): one press, in the buttons' bits 8 to 11.
var _emote_latch: int = 0
var _bot_potion_at: float = -100.0
var _hero_ready: bool = false
var _hero_from: Vector2 = Vector2.ZERO
var _hero_to: Vector2 = Vector2.ZERO
var _hero_t: float = 0.0
var _pose_version: int = -1
var _fill_t: float = 0.0
var _hud_t: float = 0.0
var _info: Dictionary = {}
var _world_info: Dictionary = {}
## She stepped down a field's crypt stair (FieldDescent.STAIR): the shell takes her into THE DESCENT from the town.
var descending: bool = false
## THE DESCENT's floor whose banner she has seen (0 none): one she came into after its event still gets it.
var _descent_floor_shown: int = 0
var _last_health: int = 0
var _last_cd: PackedInt32Array = PackedInt32Array([0, 0, 0])
var _last_alive: bool = true
## Her class level at the last frame (0 not read yet), for the level-up's light and sound.
var _last_level: int = 0
var _was_tide: bool = false
var _was_boss: bool = false
## The named rares she has seen while they are up (by name), and how near one must come to be "seen" (px).
var _rares_seen: Dictionary = {}
const RARE_SPOT_PX: float = 520.0
## --fake=splats stamps this many deaths round her.
const FAKE_SPLATS: int = 240
var _boss_low: bool = false
var _told_portal: bool = false
var _hero_key: String = ""
var _debug_text: String = ""

# Per-frame measurements: poll (taking the newest frame), the drawing reads (the buffers, on frames after a
# tick), and the whole of _process.
var _poll_ms: float = 0.0
var _read_ms: float = 0.0
var _script_ms: float = 0.0
var _fps: float = 0.0
var _rec: bool = false
var _rec_frames: PackedFloat32Array = PackedFloat32Array()
var _rec_poll: PackedFloat32Array = PackedFloat32Array()
var _rec_read: PackedFloat32Array = PackedFloat32Array()
var _rec_script: PackedFloat32Array = PackedFloat32Array()
var _rec_monsters: PackedInt32Array = PackedInt32Array()
var _rec_players: PackedInt32Array = PackedInt32Array()
var _rec_fx: PackedInt32Array = PackedInt32Array()
## The renderer's own time a frame (RenderingServer's measured render time of the window's viewport: on the CPU, and
## on the card by its timer queries), for the bench: the frame time can hide it behind other limits.
var _rec_render_cpu: PackedFloat32Array = PackedFloat32Array()
var _rec_render_gpu: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	_parse_args()
	FieldSky.set_dev(_sky_day_s, _sky_hour)
	if not embedded:
		get_window().size = _window
	RenderingServer.set_default_clear_color(BG)
	_t0_us = Time.get_ticks_usec()
	add_child(_splats)
	add_child(_world)
	_world.add_child(_soil)
	_ground.is_ground = true
	_world.add_child(_ground)
	_world.add_child(_props)
	_world.add_child(_wild)
	_world.add_child(_glade)
	_world.add_child(_vale)
	_world.add_child(_sites)
	_fx_under.under_figures = true
	_fx_under.z_index = 0
	_world.add_child(_fx_under)
	var kinds: Array[Dictionary] = FieldArt.monster_entries()
	var atlas: Array[Dictionary] = kinds.duplicate()
	atlas.append_array(FieldArt.boss_entries(kinds))
	_monsters = RealmBatch.new(_world, atlas, 1, false, true, true)
	_monsters.set_bars(_bars != "0", _bars == "all")
	var heroes: Array[Dictionary] = FieldArt.hero_entries()
	_players = HeroBatch.new(_world, 2)
	# Over the other heroes (HeroBatch draws on z 2), so a rider sits in her saddle; under her own figure.
	_mounts.z_index = 3
	_world.add_child(_mounts)
	link.set_ride_lifts(BeastArt.lifts())
	_art = {"monsters": FieldArt.art_summary(kinds), "heroes": FieldArt.art_summary(heroes)}
	_hero.is_ground = false
	_hero.z_index = 3
	_hero.hero_entry = FieldArt.hero_entry(_hero_class + 1, _race)
	_hero.hero_name = hero_name
	_world.add_child(_hero)
	# Over her and the other figures, under the effects: the trees she stands behind.
	_glade_over.over = true
	_glade_over.under = _glade
	_glade_over.z_index = 3
	_world.add_child(_glade_over)
	_wild_over.over = true
	_world.add_child(_wild_over)
	_world.add_child(_nature)
	_fx_over.z_index = 4
	_world.add_child(_fx_over)
	_world.add_child(_camera)
	_camera.make_current()
	_sound.muted = _mute
	_nature.muted = _mute
	if _mute and Sfx.inst != null:
		Sfx.inst.silent = true
	if _mute and Music.inst != null:
		Music.inst.silent = true
	Music.play(Music.field_track(int(link.world().get("field", 0))))
	Music.ambience(Music.field_ambience(int(link.world().get("field", 0))))
	add_child(_sound)
	_build_hud()
	if embedded:
		var ok: bool = link.connect_with_ticket(ticket_host, ticket_port, (ticket >> 32) & 0xFFFFFFFF, ticket & 0xFFFFFFFF, ticket_key)
		if not ok:
			push_error("cannot open the field at %s:%d" % [ticket_host, ticket_port])
	elif not link.connect_to_host(_host, _port, _hero_class, _race):
		push_error("cannot open %s:%d" % [_host, _port])
	_apply_zoom(_zoom)
	if not _shots_dir.is_empty():
		_scripted()


## The bare client's flags. Embedded, the command line is the shell's (shell_test.gd runs with --shots for its own
## screenshots): only the view flags count, or --shots would make the shell's field the scripted bot, wandering
## south through the gate (24 Nov, a busy station: the outing ended by the gate while the test idled).
const EMBEDDED_FLAGS: PackedStringArray = ["zoom", "debug", "mute", "bars", "air", "mini", "splats", "day-s", "hour", "weather"]


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		var v: String = kv[1] if kv.size() > 1 else ""
		if embedded and not EMBEDDED_FLAGS.has(kv[0]):
			continue
		match kv[0]:
			"server":
				var hp := v.split(":")
				_host = hp[0]
				if hp.size() > 1:
					_port = int(hp[1])
			"day-s":
				_sky_day_s = float(v)
			"hour":
				_sky_hour = float(v)
			"weather":
				FieldSky.force_weather(v)
			"look":
				var lk: PackedStringArray = v.split(",")
				if lk.size() == 2:
					_look = Vector2(float(lk[0]), float(lk[1]))
			"class":
				_hero_class = clampi(int(v), 0, CLASS_COUNT - 1)
			"race":
				_race = clampi(int(v), 0, RACE_COUNT - 1)
			"name":
				hero_name = v.to_upper().left(16)
			"zoom":
				_zoom = clampi(int(v), 1, MAX_ZOOM)
				_zoom_flag = true
				_extra_zoom = _zoom if not KEY_ZOOMS.has(_zoom) else 0
			"zooms":
				for z in v.split(","):
					_shot_zooms.append(clampi(int(z), 1, MAX_ZOOM))
			"bot":
				_bot = true
			"window":
				var wh := v.split("x")
				if wh.size() == 2:
					_window = Vector2i(maxi(int(wh[0]), 480), maxi(int(wh[1]), 270))
			"shots":
				_shots_dir = v
			"secs":
				_secs = maxf(float(v), 1.0)
			"emote":
				_emote_flag = v.to_lower() if TownEmotes.NAMES.has(v.to_lower()) else ""
			"debug":
				_debug = v != "0"
			"mute":
				_mute = true
			"bars":
				_bars = v
			"outline":
				_outline = v != "0"
			"air":
				_air_flag = v != "0"
				_air.visible = _air_flag
			"mini":
				_mini_on = v != "0"
			"splats":
				_splats_flag = v != "0"
			"fake":
				_fake = v.split(",")
			"map":
				# The field map open from the start (for screenshots).
				_map.visible = true


func _build_hud() -> void:
	# The air first, so the HUD's layer draws over it.
	var air_layer := CanvasLayer.new()
	add_child(air_layer)
	if not ShellSettings.weather:
		_air.visible = false
	air_layer.add_child(_air)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud.show_debug = _debug
	_ground.show_grid = _debug
	_hud.fake_tide = _fake.has("tide")
	_hud.fake_boss = _fake.has("boss")
	layer.add_child(_hud)
	layer.add_child(_clock)
	layer.add_child(_tale)
	_mini.map = _map
	layer.add_child(_mini)
	layer.add_child(_map)
	# Over the HUD and the map; half size: one shell px is half a field canvas px, as in town.
	_settings_layer.layer = 4
	_settings_layer.scale = BASE / Vector2(UiKit.W, UiKit.H)
	add_child(_settings_layer)
	# Her own zoom from the last outing (the shell's field only: a station's run keeps its flags).
	if embedded and not _zoom_flag:
		_zoom = ShellSettings.nearest_zoom(ShellSettings.zoom)
	if _fake.has("menu"):
		# The settings open with FLEE picked from the start (for screenshots of what fleeing costs).
		open_settings().pick("flee")
	if _fake.has("map"):
		# The field map open from the start (for screenshots of its marks).
		_map.visible = true


func _now() -> float:
	return (Time.get_ticks_usec() - _t0_us) / 1000000.0


func _apply_zoom(z: int) -> void:
	_zoom = z
	_camera.zoom = Vector2.ONE / float(z)
	var smooth: bool = _screen_px_per_field_px() < 1.0
	_monsters.set_smooth(smooth)
	_monsters.set_outline(_outline)


func _screen_px_per_field_px() -> float:
	return get_viewport().get_final_transform().x.x / float(_zoom)


## The zoom a key, the wheel or the settings screen asks for; kept for the next outing.
func set_zoom(z: int) -> void:
	z = clampi(z, 1, MAX_ZOOM)
	if z == _zoom:
		return
	_apply_zoom(z)
	ShellSettings.zoom = ShellSettings.nearest_zoom(z)
	if embedded and _shots_dir.is_empty():
		ShellSettings.save_file()


## One step further out (`dir` 1) or closer (-1): the field map's while it is open, else the field's.
func zoom_step(dir: int) -> void:
	if _map.visible:
		_map.zoom_by(dir)
	else:
		set_zoom(ShellSettings.zoom_step(_zoom, dir))


func _canvas_point(p: Vector2) -> Vector2:
	# The HUD is drawn in the 480 x 270 canvas; a click is in the window.
	return get_viewport().get_final_transform().affine_inverse() * p


func _unhandled_input(e: InputEvent) -> void:
	if settings_open():
		_settings_input(e)
		return
	if _beasts != null:
		if e is InputEventKey and e.pressed and not e.echo:
			_beasts.handle_key(e)
			get_viewport().set_input_as_handled()
		return
	if _sheet != null:
		if e is InputEventKey and e.pressed and not e.echo:
			if ShellSettings.matches("sheet", e):
				close_sheet()
			else:
				_sheet.handle_key(e)
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		# Potions are the settings screen's keys (4 5 6 by default).
		for i in 3:
			if e.physical_keycode == ShellSettings.key("potion%d" % (i + 1)):
				_potion_latch |= 1 << i
		if e.physical_keycode == ShellSettings.key("map"):
			_map.visible = not _map.visible
			_map.reset_view()
		if e.keycode == KEY_B:
			open_bestiary()
		if ShellSettings.matches("sheet", e) and embedded and get_parent() is Shell:
			open_sheet()
		if e.physical_keycode == ShellSettings.key("interact") and _gate_asking:
			confirm_leave()
		match e.physical_keycode:
			KEY_1:
				set_zoom(KEY_ZOOMS[0])
			KEY_2:
				set_zoom(KEY_ZOOMS[1])
			KEY_3:
				set_zoom(KEY_ZOOMS[2])
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_step(1)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				zoom_step(-1)
			KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12:
				# The emotes, F5 to F12 in TownEmotes.NAMES' order (WAVE .. WEEP), as /wave .. /weep in town.
				emote(TownEmotes.NAMES[EMOTE_KEYS.find(e.physical_keycode)])
			KEY_F3:
				_debug = not _debug
				_hud.show_debug = _debug
				_ground.show_grid = _debug
			KEY_ESCAPE:
				if _map.visible:
					_map.visible = false
				else:
					open_settings()
				get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# The wheel away from her zooms in, toward her zooms out: the map under the pointer, else the field.
		var dir: int = -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		if _map.visible:
			_map.zoom_by(dir, _canvas_point(e.position))
		else:
			zoom_step(dir)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT and _map.visible:
		_map.reset_view()
	elif e is InputEventMouseMotion and _map.visible and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		# A drag moves the map under the pointer (the motion is in window px).
		_map.pan_px(-e.relative / get_viewport().get_final_transform().x.x)


func settings_open() -> bool:
	return _settings != null


## Opens the settings over the field (Esc): the same panel as the town's, its FLEE alive and the town's buttons grey.
func open_settings() -> SettingsPanel:
	if _settings != null:
		return _settings
	var p := SettingsPanel.new()
	p.field = self
	p.stones = graves_here()
	if embedded and get_parent() is Shell:
		p.shell = get_parent()
	p.closed.connect(close_settings)
	_settings = p
	_settings_layer.add_child(p)
	Sfx.play("ui_open")
	return p


## Opens the bestiary over the field (B): she keeps fighting under it, as under the settings.
func open_bestiary() -> BestiaryPanel:
	if _beasts != null:
		return _beasts
	var p := BestiaryPanel.new()
	if embedded and get_parent() is Shell:
		p.shell = get_parent()
	p.closed.connect(close_bestiary)
	_beasts = p
	_settings_layer.add_child(p)
	Sfx.play("ui_open")
	return p


## Opens the hero sheet over the field (H): she keeps fighting under it. Its points are the field's own (`sheet_view`),
## and CONFIRM spends them through the gateway, which hands them to her copy of the field.
func open_sheet() -> SheetPanel:
	if _sheet != null:
		return _sheet
	var p := SheetPanel.new()
	p.shell = get_parent()
	p.field = self
	p.closed.connect(close_sheet)
	_sheet = p
	_settings_layer.add_child(p)
	Sfx.play("ui_open")
	return p


func close_sheet() -> void:
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null


## Her stat points as the field has them (rules 2): `points` (6, spent), `field_stats` (6), `unspent` (hers to
## spend now) and `unspent_carried` (more once she banks); empty before she joins.
func sheet_view() -> Dictionary:
	return _info


func close_bestiary() -> void:
	if _beasts != null:
		_beasts.queue_free()
		_beasts = null


## Items a kill dropped for her (the gateway's WorldWire.K_FOUND, through the shell): the best one's rarity is
## heard (a PRISMATIC piece has its own fanfare) and said over her, with how many came.
func found(rarity: int, gear_slot: int, count: int) -> void:
	if rarity >= GameNames.PRISMATIC:
		_sound.hook("found_prismatic")
		hit_stop(FieldFeel.STOP_BOSS_S)
	elif rarity >= 3:
		_sound.hook("found_epic")
	elif rarity >= 1:
		_sound.hook("found_magic")
	else:
		_sound.hook("pickup")
	if not _hero_ready:
		return
	var what: String = "%s %s" % [GameNames.RARITIES[clampi(rarity, 0, GameNames.RARITIES.size() - 1)], GameNames.SLOTS[clampi(gear_slot, 0, GameNames.SLOTS.size() - 1)]]
	if count > 1:
		what += "  +%d MORE" % (count - 1)
	var col: Color = GameNames.rarity_colour(rarity, _now()) if rarity < GameNames.PRISMATIC else GameNames.prismatic_colour(_now())
	_fx_over.say(_hero_at(_now()) + Vector2(0, -52), what, col, rarity >= 2)


## Are gravestones raised where she is (rules 7)? In a field, yes; a vault and the duel yard have none
## (`RealmLink.world().graves_here`; a field until the world's first word).
func graves_here() -> bool:
	return bool(_world_info.get("graves_here", true))


func close_settings() -> void:
	if _settings == null:
		return
	_settings.queue_free()
	_settings = null
	# The feel's switches count at once.
	_air.visible = ShellSettings.weather and _air_flag


## Every key is the settings panel's while it is open (its buttons take the mouse themselves).
func _settings_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		_settings.handle_key(e)
		get_viewport().set_input_as_handled()


## Leaves the field now: the shell closes the link (the host buries all she carries where she stands); alone, the
## client quits.
func flee() -> void:
	if embedded:
		fled.emit()
		return
	_quit(0)


func _quit(code: int) -> void:
	if embedded:
		escaped.emit()
		return
	link.close()
	get_tree().quit(code)


## Her own rite's outcome, in words on the HUD; her own fall, on its screen; her gravestone taken back or lost; her
## story encounter's turns (FieldTale's card).
func _mark_events(ev: PackedInt32Array) -> void:
	var me: int = link.hero_id()
	for i in range(0, ev.size() - 7, 8):
		if ev[i] == EV_MARK and ev[i + 1] == me:
			var state: int = ev[i + 2]
			if state > 0 and state < MARK_WORDS.size():
				warn(MARK_WORDS[state])
		elif ev[i] == EV_FALLEN and ev[i + 1] == me:
			_hud.fallen_at = Time.get_ticks_msec() / 1000.0
			_hud.fallen_coin = ev[i + 2]
			_hud.fallen_xp = ev[i + 3]
			_hud.fallen_banked = int(_info.get("waystone", 7)) if bool(_info.get("banked", false)) else 7
		elif ev[i] == FieldTale.EV_TALE and ev[i + 1] == me:
			var snd: String = _tale.on_event(ev, i)
			if not snd.is_empty():
				_sound.hook(snd)
		elif ev[i] == FieldLantern.EV_LANTERN:
			_lantern_event(ev[i + 2], ev[i + 1], Vector2(ev[i + 5], ev[i + 6]))
		elif ev[i] == FieldDescent.EV_DESCENT:
			_descent_event(ev[i + 2], ev[i + 3], ev[i + 4], ev[i + 1] == me, ev[i + 1] < 0)
		elif ev[i] == EV_GRAVE and ev[i + 1] == me:
			warn(grave_said(ev[i + 2], ev[i + 3], ev[i + 4]))
			_sound.hook("bank" if ev[i + 2] == GRAVE_TAKEN else "down")


## THE DESCENT's turns: the party's (a floor, cleared, won, lost) as banners; her own blessing as a notice; her own
## step down a field's stair marks her for the descent (the shell takes her down once she is back in town).
func _descent_event(state: int, floor_n: int, n: int, mine: bool, party: bool) -> void:
	if state == FieldDescent.STAIR:
		if mine:
			descending = true
			warn("YOU GO DOWN THE CRYPT STAIR INTO THE DESCENT")
			_sound.hook("lantern_post")
		return
	if state == FieldDescent.BOON and mine:
		warn("BLESSING: %s: %s" % [FieldDescent.boon_name(n), FieldDescent.boon_gift(n)])
		_sound.hook("bank")
		return
	if not party:
		return
	if state == FieldDescent.FLOOR:
		_descent_floor_shown = floor_n
	if state == FieldDescent.CANDLE:
		_sites.candle_t = float(Time.get_ticks_msec()) / 1000.0
	var b: PackedStringArray = FieldDescent.banner(state, floor_n)
	if not b[0].is_empty():
		_hud.show_banner(b[0], BANNER_RISE if state == FieldDescent.LOST else BANNER_SLAIN, b[1])
	var snd: String = FieldDescent.sound(state)
	if not snd.is_empty():
		_sound.hook(snd)


## THE BESET LANTERN's turns, for a hero within FieldLantern.POINT_PX of it: the banner (with Brother Moth's words in
## this field) and the sound; a wave's war drums only near it.
func _lantern_event(state: int, field: int, at: Vector2) -> void:
	if not _hero_ready or _hero_at(_now()).distance_to(at) > FieldLantern.POINT_PX:
		return
	if state == FieldLantern.HELD or state == FieldLantern.LOST or state == FieldLantern.DARK:
		_sites.lantern_after = PackedFloat32Array([at.x, at.y, state, float(Time.get_ticks_msec()) / 1000.0])
	var b: PackedStringArray = FieldLantern.banner(state, field)
	if not b[0].is_empty():
		var col: Color = BANNER_SLAIN if state == FieldLantern.HELD or state == FieldLantern.MOTH_FLED else (BANNER_RISE if state != FieldLantern.POST_EV else FieldLantern.FLAME)
		_hud.show_banner(b[0], col, b[1])
	var snd: String = FieldLantern.sound(state)
	if snd == "camp_alarm" and _hero_at(_now()).distance_to(at) > FieldLantern.NEAR_PX * 2.0:
		return
	if not snd.is_empty():
		_sound.hook("camp_alarm_far" if snd == "camp_alarm" else snd)


## The line told when her gravestone is taken back or its time runs out.
static func grave_said(state: int, coin: int, xp: int) -> String:
	if state == GRAVE_TAKEN:
		return "YOU TOOK BACK %s" % FieldGrave.holds(coin, xp)
	return "YOUR GRAVESTONE CRUMBLED. LOST FOR GOOD: %s" % FieldGrave.holds(coin, xp)


## A line on the HUD for a few seconds (the shell's warning before leaving by Esc).
## A line across the top of the field for four seconds; a PRISMATIC find's stays eight, in its own colours.
func warn(text: String, prismatic: bool = false) -> void:
	_warn_text = text
	_warn_prismatic = prismatic
	_warn_until = _now() + (8.0 if prismatic else 4.0)


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var now := _now()
	var applied: int = link.poll()
	var t1 := Time.get_ticks_usec()
	_follow_pose(now)
	_send_input(now, delta)
	var t2 := Time.get_ticks_usec()
	var hero := _hero_at(now)
	if _sound.feel.stopped(now):
		hero = _stop_hero
	_set_view(hero)
	if applied > 0:
		_on_frame()
		_fill_t = now
	var t3 := Time.get_ticks_usec()
	_poll_ms = (t1 - t0) / 1000.0
	_read_ms = (t3 - t2) / 1000.0
	var blend: float = clampf((now - _fill_t) / TICK_S, 0.0, 1.0)
	if _sound.feel.stopped(now):
		blend = _stop_blend
	_monsters.set_blend(blend)
	_players.set_blend(blend)
	_place(hero)
	_glade_step(delta, hero)
	if _air.visible:
		_air.set_field(int(_world_info.get("field", 0)))
		_air.step(delta, Rect2(_camera.position - BASE * float(_zoom) / 2.0, BASE * float(_zoom)), bool(_world_info.get("tide", false)),
			float(_world_info.get("moon", 0.0)) > 0.0)
		# Screenshots (--fake=storm): a lightning flash every few seconds.
		if _fake.has("storm") and fmod(now, FAKE_STORM_S) < delta:
			_air.flash_now()
		if _air.take_thunder():
			_sound.hook("thunder")
	_sky_step(hero)
	_shake_step(delta)
	_script_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if delta > 0.0:
		_fps = lerpf(_fps, 1.0 / delta, 0.05)
	if now - _hud_t >= HUD_EVERY_S:
		_hud_t = now
		_debug_text = _debug_lines()
	_hud.notice = _warn_text if _now() < _warn_until else ""
	_hud.notice_prismatic = _warn_prismatic
	_hud.bounties = bounties if not _fake.has("bounty") else {"rows": [[0, 1, 1], [4, 2, 4], [3, 0, 2]]}
	_hud.fighting = Time.get_ticks_msec() / 1000.0 - _hero.hit_at < FIGHT_FADE_S
	_hud.hero_at = hero
	_hud.vale_lesson = FieldVale.lesson_near(_world_info.get("vale", PackedFloat32Array()), hero) if _hero_ready else -1
	_hud.me = link.hero_id()
	_hud.chosen_class = chosen()
	_hud.others_in_view = _players.count if _players != null else 0
	_hud.entering_field = entering_field
	_hud.entering_descent = entering_descent
	_hud.near_stone = stone_near(_world_info.get("sites", PackedFloat32Array()), hero) if not _info.is_empty() else -1
	_hud.rite_held = (_buttons & BTN_MARK) != 0
	_hud.gate_asking = _gate_asking
	_hud.gate_ready = can_leave(now)
	_hud.gate_yes = now < _gate_yes_until
	if _fake.has("gate"):
		# Screenshots: the gate's question (with `grave`, her stone stands off and the question says it stays).
		_hud.gate_asking = true
		_hud.gate_ready = true
	# Screenshots: the way-in screen (no hero yet) and the fall's screen.
	if _fake.has("fall"):
		_hud.fallen_at = Time.get_ticks_msec() / 1000.0 - 1.0
		_hud.fallen_coin = 312
		_hud.fallen_xp = 1240
	if _settings != null:
		_settings.stones = graves_here()
	_hud.set_state({} if _fake.has("enter") else _info, _world_info, _debug_text)
	if _rec:
		_rec_frames.append(delta * 1000.0)
		_rec_poll.append(_poll_ms)
		_rec_read.append(_read_ms)
		_rec_script.append(_script_ms)
		_rec_monsters.append(_monsters.count)
		_rec_players.append(_players.count)
		_rec_fx.append(_fx_over.drawn_items)
		var vp: RID = get_viewport().get_viewport_rid()
		_rec_render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
		_rec_render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))


## New ticks arrived: every figure on screen from the module's frame, the effects, the events, the HUD numbers.
func _on_frame() -> void:
	_info = link.hero_view()
	_world_info = link.world()
	_soil.set_field(int(_world_info.get("field", -1)), float(RealmLink.field_size()))
	var th: int = int(_world_info.get("terrain_hash", 0))
	if th != _soil.cells_hash:
		_soil.set_cells(link.terrain_textures(), th)
	var mons: PackedFloat32Array = link.monster_buffer()
	if _fake.has("night") and _hero_ready:
		# Screenshots: the night kinds by her, walking in place (a pair of werewolves, three ghosts, a vampire).
		mons.append_array(FieldArt.night_card(_hero_at(_now())))
	if _fake.has("bands") and _hero_ready:
		# Screenshots: the bands by her, walking in place.
		mons.append_array(FieldVolleys.band_card(_hero_at(_now())))
	if _fake.has("shards") and _hero_ready:
		# Screenshots: the bone wraiths and plague doctors by her, walking in place.
		mons.append_array(FieldShards.band_card(_hero_at(_now())))
	# The bars: the barred monsters near her (the game), or every drawn monster (--bars=all, the bench's worst case).
	var barred: PackedFloat32Array = mons.duplicate() if _bars == "all" else link.bar_buffer()
	_monsters.fill(mons)
	_monsters.fill_bars(barred)
	_hero_rows = link.player_buffer()
	_players.fill(_hero_rows)
	_mons_rows = mons
	_beast_rows = link.beast_rows()
	var rows: PackedFloat32Array = link.fx_rows()
	if _fake.has("casts") and _hero_ready:
		# Screenshots: every monster attack round her at once.
		rows.append_array(FieldCasts.card(_hero_at(_now())))
	if _fake.has("bosses") and _hero_ready:
		# Screenshots: every boss blow round her at once, winding up and striking.
		rows.append_array(FieldFx.boss_card(_hero_at(_now()), _now()))
	if _fake.has("volleys") and _hero_ready:
		# Screenshots: every missile of the bands round her at once.
		rows.append_array(FieldVolleys.card(_hero_at(_now())))
	if _fake.has("shards") and _hero_ready:
		# And their missiles: shards raised and flung, poison aimed, loosed and biting.
		rows.append_array(FieldShards.card(_hero_at(_now())))
	if _fake.has("arms") and _hero_ready:
		# And every hero attack, each beginning again in its turn.
		rows.append_array(FieldArms.card(_hero_at(_now()), int(_world_info.get("tick", 0))))
	var ev: PackedInt32Array = link.event_rows()
	if _fake.has("souls") and _hero_ready and int(_world_info.get("tick", 0)) % 20 == 0:
		# Screenshots: a soul rises beside her every second, an elite's, a champion's or a named rare's in turn.
		var turn: int = int(_world_info.get("tick", 0)) / 20 % 3
		_fx_over._add(FieldFlourish.soul_item(_hero_at(_now()) + Vector2(30 - 30 * turn, -10), [1, 2, 10][turn], turn == 2, Time.get_ticks_usec() / 1000000.0))
	var me_at: Vector2 = _hero_at(_now()) if _hero_ready else Vector2.INF
	_fx_under.my_at = me_at
	_fx_over.my_at = me_at
	_fx_under.ingest(rows)
	_fx_over.my_id = link.hero_id()
	_fx_over.field = int(_world_info.get("field", 0))
	_fx_over.sites = _world_info.get("sites", PackedFloat32Array())
	_fx_over.ingest(rows)
	_fx_over.events(ev)
	_splats.kills(ev)
	Bestiary.count_events(ev)
	var dmg: PackedInt32Array = link.damage_rows()
	if _fake.has("feel"):
		_fake_feel(dmg)
	if ShellSettings.numbers:
		_fx_over.damage(dmg)
	_shake_from(ev)
	hit_stop(maxf(FieldFeel.stop_of_events(ev), FieldFeel.stop_of_damage(dmg)))
	_sound.from_events(ev, link.hero_id())
	_sound.from_damage(dmg)
	_sound.from_rows(rows, int(_world_info.get("tick", 0)))
	_sound.from_night(link.night_seen())
	if not _fake.has("casts") and not _fake.has("volleys"):
		_splats.spells(rows, int(_world_info.get("tick", 0)))
	_world_sounds()
	_mark_events(ev)
	if not _info.is_empty():
		var hp: int = int(_info["health"])
		var now_s: float = Time.get_ticks_msec() / 1000.0
		if hp < _last_health:
			_sound.hook("hit")
			_hero.hit_at = now_s
			# A blow of more than a twelfth of her health shakes the screen, harder the bigger it was.
			var maxh: float = maxf(float(_info.get("max_health", 1)), 1.0)
			var part: float = float(_last_health - hp) / maxh
			if part > 1.0 / 12.0:
				_trauma = minf(_trauma + part * 1.5, 1.0)
			if part > 1.0 / 8.0:
				hit_stop(FieldFeel.STOP_HURT_S)
		var cds: PackedInt32Array = _info["skills"]
		for slot in 3:
			var cd: int = cds[slot * 4 + 1]
			if cd > _last_cd[slot]:
				_hero.atk_at = now_s
			_last_cd[slot] = cd
		var alive: bool = bool(_info.get("alive", true))
		if _last_alive and not alive:
			_hero.died_at = now_s
			Music.sting("death")
		_last_alive = alive
		_last_health = hp
		# Coin into her haul is picked up; a fall or a bank empties it, which is not a pickup.
		var coin: int = int(_info.get("coin", 0))
		if _last_coin >= 0 and coin > _last_coin:
			_sound.hook("pickup")
		_last_coin = coin
		if _sound.streak_mark > 0:
			_fx_over.say(_hero_at(_now()) + Vector2(0, -40), "%d KILL STREAK" % _sound.streak_mark, Color(1.0, 0.62, 0.22), true)
			_sound.streak_mark = 0
		var lvl: int = int(_info.get("level", 0))
		# Screenshots: a level-up every 1.5 s.
		if _fake.has("levelup") and _last_level > 0 and _now() - _fake_levelled_at > 1.5:
			_fake_levelled_at = _now()
			lvl = _last_level + 1
		if _last_level > 0 and lvl > _last_level:
			_fx_over.level_up(_hero_at(_now()), lvl)
			# A level she carries: its point is hers once she banks it (rules 2), then the sheet (H) spends it here.
			_fx_over.say(_hero_at(_now()) + Vector2(0, -16), "+1 POINT ONCE BANKED AT A WAYSTONE", Color(0.72, 0.9, 0.62), true)
			var becomes: String = class_line(int(_info.get("class", 0)), chosen(), _last_level, lvl)
			if not becomes.is_empty():
				# The big step (28 Dec): her class's skills come with the next field she enters, once it is banked.
				# Said once the level's own words over her have risen away, not over them.
				_later_text = becomes
				_later_at = _now() + LATER_WARN_S
			Sfx.play("level_up")
		_last_level = maxi(lvl, _last_level) if _fake.has("levelup") else lvl
		# Banked: the points of the levels she carried are hers to spend now, on the sheet over the field.
		var unspent: int = int(_info.get("unspent", 0))
		if _last_unspent >= 0 and unspent > _last_unspent:
			var words: String = ("%d POINT" if unspent == 1 else "%d POINTS") % unspent + " TO SPEND: [%s] THE HERO SHEET" % ShellSettings.key_label(ShellSettings.key("sheet"))
			_fx_over.say(_hero_at(_now()) + Vector2(0, -28), words, Color(1.0, 0.85, 0.45), true)
		_last_unspent = unspent
	if (_fake.has("grave") or _fake.has("fall")) and not _info.is_empty() and not _world_info.is_empty() and _hero_ready:
		# Screenshots: her gravestone beside her with 14 minutes left (it follows her, so the prompt shows), or, for
		# the fall's screen and the gate's question, 620 px north-east of where she is; and another hero's stone near.
		var gh: Vector2 = _hero_at(_now()).round()
		var gp: Vector2 = gh + (Vector2(30, 14) if _fake.has("grave") and not _fake.has("gate") else Vector2(440, -440))
		_info["grave_left"] = maxi(int((862.0 - _now()) * 20.0), 1)
		_info["grave_field"] = int(_world_info.get("field", 0))
		_info["grave_x"] = gp.x
		_info["grave_y"] = gp.y
		_info["grave_coin"] = 312
		_info["grave_xp"] = 1240
		_info["grave_hold"] = 0
		_world_info["graves"] = PackedFloat32Array([gh.x - 96.0, gh.y + 34.0, 300.0])
		if hero_name.is_empty():
			hero_name = "ISOLDE"
	if _fake.has("tide") and not _world_info.is_empty():
		_world_info["tide"] = true
	if _fake.has("rite") and not _world_info.is_empty() and _hero_ready and (_world_info.get("rite", PackedFloat32Array()) as PackedFloat32Array).is_empty():
		# Screenshots: a running rite round the hero, two thirds won.
		if _fake_rite_at == Vector2.INF:
			_fake_rite_at = _hero_at(_now()) + Vector2(60, -90)
		_world_info["rite"] = PackedFloat32Array([_fake_rite_at.x, _fake_rite_at.y, 2, 41, 103, 150])
	if _fake.has("moon") and not _world_info.is_empty():
		# Screenshots: a Blood Moon two minutes and fifty seconds from setting, told as the realm hears it.
		_world_info["moon"] = maxf(170.0 - _now(), 1.0)
		if _hero_ready and (not _fake_moon_told or _warn_until < _now()):
			_fake_moon_told = true
			warn(Shell.MOON_LINE)
	if (_fake.has("curse") or _fake.has("shrine")) and not _world_info.is_empty() and _hero_ready:
		# Screenshots: `curse`, she bears a curse a shrine beside her gave (its pillar stands, her countdown runs);
		# `shrine`, a resting shrine at her feet with the line that says what taking it does, a sleeping one beyond.
		var sp: Vector2 = (_hero_at(_now()) + (Vector2(70, -30) if _fake.has("curse") else Vector2(22, -6))).round()
		if _fake.has("curse"):
			var left: float = maxf(97.0 - _now(), 1.0)
			_world_info["curses"] = PackedFloat32Array([sp.x, sp.y, FieldCurses.CURSING, left, float(link.hero_id())])
			_world_info["curse_left"] = left
		else:
			_world_info["curses"] = PackedFloat32Array([sp.x, sp.y, FieldCurses.READY, 0, -1, sp.x + 190, sp.y + 60, FieldCurses.ASLEEP, 200, -1])
	if _fake.has("tale") and not _world_info.is_empty() and _hero_ready:
		# Screenshots: her own story encounter met where she stands (THE DYING PILGRIM, read), and another's farther off.
		if _fake_rite_at == Vector2.INF:
			_fake_rite_at = _hero_at(_now()) + Vector2(36, -34)
		var tp: Vector2 = _fake_rite_at
		_world_info["tales"] = PackedFloat32Array([tp.x, tp.y, 0, FieldTale.MET, link.hero_id(), 40, tp.x - 170, tp.y + 90, 2, FieldTale.WAITS, 9999, 60])
		_tale.fake_read()
	if _fake.has("camp") and not _world_info.is_empty() and _hero_ready:
		# Screenshots: an awake camp beside the hero, its captain at two thirds.
		if _fake_rite_at == Vector2.INF:
			_fake_rite_at = _hero_at(_now()) + Vector2(-40, -60)
		var cp: Vector2 = _fake_rite_at
		_world_info["camps"] = PackedFloat32Array([cp.x, cp.y, 2, cp.x + 50, cp.y + 30, 2000, 3000, 12])
	if (_fake.has("fish") or _fake.has("bite")) and not _world_info.is_empty() and _hero_ready:
		# Screenshots: she reels a fish at a fishing spot under her (the reel's gauge by the HUD's line), or the
		# bite has just come (`bite`); the spot's water lies east, a second spot beside it.
		var fg: Vector2 = _hero_at(_now()).round()
		var fme: float = float(link.hero_id())
		var line: float = float(FieldNodes.LINE_BITTEN if _fake.has("bite") else FieldNodes.LINE_REEL)
		var zone: float = 0.5 + 0.25 * sin(_now() * 0.9)
		_world_info["nodes"] = PackedFloat32Array([fg.x, fg.y + 4, 3, 0, 0, fme, line, zone + 0.06 * sin(_now() * 2.3), zone, 0.12, 0.62,
			fg.x + 116, fg.y + 4, 3, 0, 0, -1, 0, 0, 0, 0, 0])
	if _fake.has("gather") and not _world_info.is_empty() and _hero_ready:
		# Screenshots: a vein she is working (three fifths done) under her (it follows her), a seam, nightshade and a spent vein near.
		var g: Vector2 = _hero_at(_now()).round()
		var me: float = float(link.hero_id())
		_world_info["nodes"] = PackedFloat32Array([g.x, g.y + 6, 0, 0, 0.6, me, 0, 0, 0, 0, 0,
			g.x - 70, g.y - 30, 1, 0, 0, -1, 0, 0, 0, 0, 0, g.x + 70, g.y - 26, 2, 0, 0, -1, 0, 0, 0, 0, 0,
			g.x + 20, g.y + 70, 0, 1, 0, -1, 0, 0, 0, 0, 0, g.x - 60, g.y + 60, 2, 1, 0, -1, 0, 0, 0, 0, 0])


## The tide's horn when a tide starts, a roar when a boss appears, its death knell when it goes down, the
## surge music while either is there, and the
## portal sound when the hero first stands in the field.
func _world_sounds() -> void:
	if _world_info.is_empty():
		return
	var tide: bool = bool(_world_info.get("tide", false))
	if tide and not _was_tide:
		_sound.hook("tide")
	_was_tide = tide
	var boss: Dictionary = _world_info.get("boss", {})
	if not boss.is_empty():
		if not _was_boss:
			_sound.hook("boss")
			_trauma = minf(_trauma + 0.5, 1.0)
			_hud.show_banner("%s rises" % UiKit.title_case(String(boss["name"])), BANNER_RISE)
		_boss_low = int(boss["health"]) * 20 < int(boss["max_health"])
		_boss_name = String(boss["name"])
	elif _was_boss and _boss_low:
		_sound.hook("boss_down")
		_hud.show_banner("%s is slain" % UiKit.title_case(_boss_name), BANNER_SLAIN)
	_was_boss = not boss.is_empty()
	# The surge: a tide or a boss takes the field's music over, and gives it back when it is gone.
	Music.play("boss" if tide or _was_boss else Music.field_track(int(_world_info.get("field", 0))))
	# Now and then a bell far off, on the open roads and hills (not in a vault or the tower).
	if _hero_ready and _now() >= _far_bell_at:
		_far_bell_at = _now() + randf_range(FAR_BELL_S.x, FAR_BELL_S.y)
		if int(_world_info.get("field", -1)) in FAR_BELL_FIELDS and _world_info.get("vault", PackedFloat32Array()).is_empty():
			_sound.hook("far_bell")
	if not _told_portal and _hero_ready:
		_told_portal = true
		_sound.hook("portal")
	# A named rare's stab the first time it comes within RARE_SPOT_PX of her (once a rare, while it is up).
	var rares: PackedFloat32Array = _world_info.get("rares", PackedFloat32Array())
	var names: PackedStringArray = _world_info.get("rare_names", PackedStringArray())
	var up: Dictionary = {}
	var me: Vector2 = _hero_at(_now())
	for k in range(0, rares.size() - 6, 7):
		var key: String = names[k / 7] if k / 7 < names.size() else str(k)
		up[key] = true
		if not _rares_seen.has(key) and _hero_ready and me.distance_to(Vector2(rares[k], rares[k + 1])) <= RARE_SPOT_PX:
			_rares_seen[key] = true
			_sound.hook("rare_spot")
	for key in _rares_seen.keys():
		if not up.has(key):
			_rares_seen.erase(key)


## The rectangle the worker should build draw buffers for: the screen around the hero and a margin.
func _set_view(hero: Vector2) -> void:
	var half: Vector2 = BASE * float(_zoom) / 2.0 + Vector2.ONE * READ_MARGIN_PX
	link.set_view(Rect2i(Vector2i(hero - half), Vector2i(half * 2.0)))


## A new target for the hero's glide whenever the worker predicted another step or corrected one.
func _follow_pose(now: float) -> void:
	var v: int = link.shown_version()
	if v == _pose_version:
		return
	_pose_version = v
	if not _hero_ready:
		if not link.is_joined() or link.hero_id() < 0:
			return
		_hero_ready = true
		_hero_from = link.shown_position()
		_hero_to = _hero_from
		_hero_t = now
		return
	var cur := _hero_at(now)
	var to: Vector2 = link.shown_position()
	_hero_from = to if cur.distance_to(to) > SNAP_PX else cur
	_hero_to = to
	_hero_t = now


## Sends one input per 50 ms of play (several after a long frame, so the server never runs out of them).
func _send_input(now: float, delta: float) -> void:
	_input_acc = minf(_input_acc + delta, TICK_S * INPUT_CATCH_UP)
	if _input_acc < TICK_S:
		return
	_read_keys(now)
	while _input_acc >= TICK_S:
		_input_acc -= TICK_S
		link.send_input(_move, _buttons | (_potion_latch << BTN_POTION_SHIFT) | (_emote_latch << BTN_EMOTE_SHIFT))
		# A potion or an emote is one press: sent with the first input only.
		_potion_latch = 0
		_emote_latch = 0


## Does an emote in the field ("wave" .. "weep", TownEmotes.NAMES): the next input asks the core for it, and every
## player near sees it. Unknown names do nothing. Returns whether it was one.
func emote(name: String) -> bool:
	var k: int = TownEmotes.NAMES.find(name)
	if k < 0:
		return false
	_emote_latch = k + 1
	return true


## The hero between the last two predictions, over one input tick.
func _hero_at(now: float) -> Vector2:
	if not _hero_ready:
		return Vector2(RealmLink.field_size(), RealmLink.field_size()) / 2.0
	return _hero_from.lerp(_hero_to, clampf((now - _hero_t) / TICK_S, 0.0, 1.0))


func _read_keys(now: float) -> void:
	if _bot and not _emote_flag.is_empty():
		# She stands and does her emote again whenever it has ended. She first walks south out of the waystone's
		# ring, where its stones would hide her.
		if _emote_walk_until < 0.0:
			_emote_walk_until = now + EMOTE_WALK_S
		_move = 3 if now < _emote_walk_until else 0
		_buttons = 0
		_bot_choices(now)
		if _move == 0 and not _info.is_empty() and int(_info.get("emote", 0)) == 0:
			emote(_emote_flag)
	elif _bot and _fake.has("still"):
		# Screenshots of a place: she stands where the server set her down (its --entry).
		_bot_choices(now)
		_move = 0
		_buttons = 0
	elif _bot and _fake.has("ride"):
		# Screenshots of the stable: she stands and calls her mount (a server with --beasts gives her one), then
		# wanders in the saddle with no skill (a skill would put her on foot).
		if _ride_from < 0.0:
			_ride_from = now
		var since: float = now - _ride_from
		_move = 0 if since < RIDE_CALL_S else 1 + (int(now / 3.0) * 3) % 8
		_buttons = BTN_RIDE if since > 0.3 and since < 0.6 else 0
		_bot_choices(now)
	elif _bot:
		# A slow wander: eight headings, each held a few seconds; every skill whenever it is ready, a healing
		# potion when hurt.
		_move = 1 + (int(now / 3.0) * 3) % 8
		_buttons = BTN_SKILL1 | BTN_SKILL2 | BTN_ULT
		_bot_choices(now)
	elif settings_open():
		# The field goes on; her own keys belong to the settings.
		_move = 0
		_buttons = 0
	else:
		var dx: int = int(ShellSettings.held("right")) - int(ShellSettings.held("left"))
		var dy: int = int(ShellSettings.held("down")) - int(ShellSettings.held("up"))
		if _map.visible and Input.is_physical_key_pressed(KEY_SHIFT):
			# Shift and the move keys slide the open map; she stands.
			_map.pan_px(Vector2(dx, dy) * FieldMap.KEY_PAN_PX)
			dx = 0
			dy = 0
		_move = _dir_code(dx, dy)
		_buttons = held_buttons(func(a: String) -> bool: return ShellSettings.held(a))
	if script_move >= 0:
		_move = script_move
	if script_buttons >= 0:
		_buttons = script_buttons
	_move = _gate_guard(_move, now)
	_ring_hint(now)
	if not _later_text.is_empty() and now >= _later_at:
		warn(_later_text)
		_later_text = ""
	if _move in [4, 5, 6]:
		_hero.hero_flip = true
	elif _move in [1, 2, 8]:
		_hero.hero_flip = false


## The gate's guard on this frame's move: a step south inside the gate's ring goes through only after her yes
## (`confirm_leave`: the interact key while the HUD asks). Else that step is dropped (she can still slide east or
## west) and the HUD asks. The yes can be given only once she has stood outside the ring since she appeared and
## GATE_COOLDOWN_S has passed, so a key held from the town can never carry her back out.
func _gate_guard(move: int, now: float) -> int:
	var sites: PackedFloat32Array = _world_info.get("sites", PackedFloat32Array())
	if not _hero_ready or sites.size() < 2:
		# No hero yet (the way-in screen): nothing south goes out, whatever is held.
		_gate_asking = false
		return gate_move(move, true, false)
	if _gate_since < 0.0:
		_gate_since = now
	var inside: bool = Vector2(sites[0], sites[1]).distance_to(_hero_to) <= GATE_GUARD_PX
	if not inside:
		_gate_armed = true
		_gate_yes_until = -1.0
	var yes: bool = now < _gate_yes_until
	var out: int = gate_move(move, inside, yes)
	_gate_asking = inside and out != move
	return out


## What the gate's guard lets through of a move: everything outside the ring or after her yes, else the move
## without its step south.
static func gate_move(move: int, inside: bool, yes: bool) -> int:
	if inside and not yes and SOUTH_MOVES.has(move):
		return int(SOUTH_MOVES[move])
	return move


## Can her yes be taken now? Only once she has stood outside the ring since she appeared, and not in the first
## GATE_COOLDOWN_S of the outing.
func can_leave(now: float) -> bool:
	return _gate_armed and _gate_since >= 0.0 and now - _gate_since >= GATE_COOLDOWN_S


## Is her own gravestone within reach (rules 7)? There the interact key takes back what she left, and the gate
## does not ask until it has (the HUD shows the stone's line in the question's place).
func by_grave() -> bool:
	return FieldGrave.near(FieldGrave.mine(_info, int(_world_info.get("field", -1))), _hud.hero_at)


## Her yes to the HUD's question at the gate: the next GATE_YES_S a step south goes through and the core lets her
## out. False (and a line why) when it is too soon; false beside her own gravestone, where the key is the stone's.
func confirm_leave() -> bool:
	var now: float = _now()
	if by_grave():
		return false
	if not can_leave(now):
		warn("STEP AWAY FROM THE GATE FIRST: YOU HAVE ONLY JUST COME THROUGH")
		return false
	_gate_yes_until = now + GATE_YES_S
	return true


## The button bits of the actions `held` says are down (a Callable taking an action name): the rite's key holds
## interact and the mark together, which is what the core asks at a waystone.
static func held_buttons(held: Callable) -> int:
	var b: int = (BTN_SKILL1 if held.call("skill1") else 0) \
		| (BTN_SKILL2 if held.call("skill2") else 0) \
		| (BTN_ULT if held.call("ult") else 0) \
		| (BTN_INTERACT if held.call("interact") else 0)
	if held.call("mark"):
		b |= BTN_INTERACT | BTN_MARK
	if held.call("ride"):
		b |= BTN_RIDE
	return b


## The nearest waystone within WAYSTONE_PX of `at` (0..6), or -1. `sites` is the world's px pairs: the gate, the
## heart, then the seven waystones.
static func stone_near(sites: PackedFloat32Array, at: Vector2) -> int:
	for i in 7:
		var k: int = (2 + i) * 2
		if k + 1 < sites.size() and Vector2(sites[k], sites[k + 1]).distance_to(at) <= WAYSTONE_PX:
			return i
	return -1


func _bot_choices(now: float) -> void:
	if _info.is_empty():
		return
	var frac: float = float(_info["health"]) / maxf(float(_info["max_health"]), 1.0)
	if frac < BOT_POTION_UNDER and now - _bot_potion_at > BOT_POTION_GAP_S:
		var belt: PackedInt32Array = _info["belt"]
		for slot in 3:
			if belt[slot * 3] == 0 and belt[slot * 3 + 1] > 0 and belt[slot * 3 + 2] == 0:
				_potion_latch |= 1 << slot
				_bot_potion_at = now
				break


## Direction 0..8 from a step of -1, 0, 1 each way: 1 E, 2 SE, 3 S, 4 SW, 5 W, 6 NW, 7 N, 8 NE.
static func _dir_code(dx: int, dy: int) -> int:
	const TABLE: Array[int] = [6, 7, 8, 5, 0, 1, 4, 3, 2]
	return TABLE[(dy + 1) * 3 + dx + 1]


## Screenshots (--fake=feel): every third damage number her crit, a find of each rarity and a kill streak in turn
## every two seconds. With `bestiary`, the bestiary open over the field with a count for every kind.
func _fake_feel(dmg: PackedInt32Array) -> void:
	for i in dmg.size() / 4:
		if i % 3 == 0:
			dmg[i * 4 + 3] |= 8
	if _now() - _fake_levelled_at > 2.0 and _hero_ready:
		_fake_levelled_at = _now()
		var turn: int = int(_now() / 2.0) % 4
		if turn == 3:
			_fx_over.say(_hero_at(_now()) + Vector2(0, -40), "100 KILL STREAK", Color(1.0, 0.62, 0.22), true)
		else:
			found([1, 3, 5][turn], turn * 2, turn + 1)
	if _fake.has("bestiary") and _beasts == null and _hero_ready:
		var rows: Array = []
		for k in RealmLink.kind_count():
			if k % 5 != 4:
				rows.append([k, [3, 27, 140, 1200, 56, 9, 4800][k % 7]])
		Bestiary.take(-1, rows)
		open_bestiary().picked = 3


## A hit-stop of `secs` (0 none), when the settings allow it and FieldFeel's ration grants it: the figures hold the
## place they were last shown at and she holds hers. True when it began or grew.
func hit_stop(secs: float) -> bool:
	if secs <= 0.0 or not ShellSettings.hit_stop:
		return false
	var now: float = _now()
	var was: bool = _sound.feel.stopped(now)
	if not _sound.feel.ask_stop(now, secs):
		return false
	if not was:
		# Asked as a tick's frame is applied: blend 0 of the new frame is where the figures stood a moment ago.
		_stop_blend = 0.0
		_stop_hero = _hero_at(now)
	return true


## Trauma from this tick's kills: an elite or champion near her a little, a boss a lot.
func _shake_from(ev: PackedInt32Array) -> void:
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		if ev[o] != FieldFx.EV_KILL:
			continue
		var flags: int = ev[o + 4]
		if flags & 4:
			_trauma = minf(_trauma + 0.8, 1.0)
		elif flags & (FieldFx.ELITE | FieldFx.CHAMPION):
			_trauma = minf(_trauma + 0.18, 1.0)


func _shake_step(delta: float) -> void:
	_trauma = maxf(_trauma - delta / SHAKE_DECAY_S, 0.0)
	var amp: float = _trauma * _trauma * SHAKE_PX * ShellSettings.shake
	if amp <= 0.01:
		_camera.offset = Vector2.ZERO
		return
	var t: float = Time.get_ticks_msec() / 1000.0
	# Smooth noise from three sines, so it rattles rather than teleports.
	_camera.offset = Vector2(sin(t * 47.0) + 0.5 * sin(t * 83.0), cos(t * 53.0) + 0.5 * sin(t * 71.0)) * amp / 1.5


## The glades' creatures move; a flock that rises is heard; in a glade its own bed plays in place of the field's.
func _glade_step(delta: float, hero: Vector2) -> void:
	if _glade.step(delta) > 0:
		_sound.hook("wings")
	var here: int = FieldGlade.glade_at(_glade.glades, hero) if _hero_ready else -1
	if (here >= 0) != _in_glade:
		_in_glade = here >= 0
		Music.ambience("glade" if _in_glade else Music.field_ambience(int(_world_info.get("field", 0))))
		# The first time she walks into each glade of an outing, it says what it is.
		if _in_glade and not _glades_seen.has(here):
			_glades_seen[here] = true
			_fx_over.say(hero + Vector2(0.0, -64.0), "A QUIET GLADE", Color(0.7, 0.95, 0.72), true)
			_fx_over.say(hero + Vector2(0.0, -50.0), "NOTHING HUNTS HERE", Color(0.62, 0.8, 0.66), true)
	# The vale greets her as she walks in from the gate, and says it again when she comes back to it.
	var vale_now: bool = _hero_ready and FieldVale.inside(_vale.vale, hero)
	if vale_now and not _in_vale:
		_fx_over.say(hero + Vector2(0.0, -64.0), "THE VALE", Color(0.78, 0.95, 0.7), true)
		_fx_over.say(hero + Vector2(0.0, -50.0), "ITS BEASTS ARE SLOW: READ THE STONES", Color(0.66, 0.84, 0.66), true)
	_in_vale = vale_now


func _place(hero: Vector2) -> void:
	var s: float = _screen_px_per_field_px()
	# Whole screen pixels, so the pixel art does not shimmer as the camera glides.
	_camera.position = ((hero + _look) * s).round() / s
	var half: Vector2 = BASE * float(_zoom) / 2.0
	var view := Rect2(_camera.position - half, half * 2.0)
	_ground.view = view
	_ground.px_scale = s
	_soil.set_scale_px(s)
	_place_splats(hero)
	_ground.queue_redraw()
	_props.view = view
	_props.field = int(_world_info.get("field", 0))
	_props.side = float(RealmLink.field_size())
	_props.sites = _world_info.get("sites", PackedFloat32Array())
	_props.glades = _world_info.get("glades", PackedFloat32Array())
	_props.queue_redraw()
	_glade.set_glades(_props.glades, _props.field)
	_vale.vale = _world_info.get("vale", PackedFloat32Array())
	_vale.view = view
	_vale.hero_at = hero
	_vale.queue_redraw()
	for layer: FieldGlade in [_glade, _glade_over]:
		layer.view = view
		layer.hero_at = hero
		layer.queue_redraw()
	_sites.view = view
	_sites.px_scale = s
	_sites.sites = _world_info.get("sites", PackedFloat32Array())
	_sites.quiet = _world_info.get("quiet", PackedFloat32Array())
	_sites.chests = _world_info.get("chests", PackedFloat32Array())
	_sites.curses = _world_info.get("curses", PackedFloat32Array())
	_sites.rite = _world_info.get("rite", PackedFloat32Array())
	_sites.lantern = _world_info.get("lantern", PackedFloat32Array())
	_sites.descent = _world_info.get("descent", PackedFloat32Array())
	if _sites.descent.size() >= 3 and int(_sites.descent[0]) == 1 and int(_sites.descent[1]) > _descent_floor_shown:
		_descent_floor_shown = int(_sites.descent[1])
		var fb: PackedStringArray = FieldDescent.banner(FieldDescent.FLOOR, _descent_floor_shown)
		_hud.show_banner(fb[0], BANNER_SLAIN, fb[1])
		_sound.hook(FieldDescent.sound(FieldDescent.FLOOR))
	_sites.camps = _world_info.get("camps", PackedFloat32Array())
	_sites.nodes = _world_info.get("nodes", PackedFloat32Array())
	_sites.field = int(_world_info.get("field", 0))
	_sites.rares = _world_info.get("rares", PackedFloat32Array())
	_sites.rare_names = _world_info.get("rare_names", PackedStringArray())
	_sites.tide = bool(_world_info.get("tide", false))
	_sites.banked_at = int(_info.get("waystone", 7)) if bool(_info.get("banked", false)) else -1
	var grave: Dictionary = FieldGrave.mine(_info, int(_world_info.get("field", -1)))
	_sites.grave = grave
	_sites.graves = _world_info.get("graves", PackedFloat32Array())
	_sites.hero_name = hero_name.to_upper()
	_sites.tales = _world_info.get("tales", PackedFloat32Array())
	_sites.hero_id = link.hero_id()
	_tale.world = _world_info
	_tale.me = link.hero_id()
	_tale.hero_at = hero
	_tale.key_name = OS.get_keycode_string(ShellSettings.key("interact"))
	_tale.queue_redraw()
	_map.hero_id = link.hero_id()
	_mini.hero_id = link.hero_id()
	var mh: int = int(_world_info.get("terrain_hash", 0))
	# The corner map waits for the terrain's hash; the big map asks as it always did.
	if (_map.visible or (_mini_on and mh != 0)) and _map.needs_terrain(mh):
		_map.set_terrain(link.terrain_map(), mh, int(_world_info.get("field", 0)))
	_sites.ground_rgb = _map.cells
	_mini.visible = _mini_on and not _map.visible
	if _mini.visible:
		_mini.world = _world_info
		_mini.hero_at = hero
		_mini.banked_at = _sites.banked_at
		_mini.grave = grave
		_mini_deer_t -= get_process_delta_time()
		if _mini_deer_t <= 0.0:
			_mini_deer_t = MINI_DEER_EVERY_S
			_mini.deer = _wild.deer_near(hero, FieldMini.DEER_PX, MINI_DEER_CELLS)
		_mini.queue_redraw()
	if _map.visible:
		_map.world = _world_info
		_map.hero_at = hero
		_map.banked_at = _sites.banked_at
		_map.grave = grave
		_map.queue_redraw()
	_sites.queue_redraw()
	_fx_under.px_scale = s
	_fx_over.px_scale = s
	_hero.hero_pos = hero
	_sound.listener = hero
	_hero.px_scale = s
	_hero.hero_alive = bool(_info.get("alive", true))
	_hero.hero_moving = _move != 0
	# Her emote, as the field has it (everyone sees the same: it went through the core).
	_hero.hero_emote = int(_info.get("emote", 0))
	_hero.hero_emote_frame = int(_info.get("emote_frame", 0))
	# Her mount (the core's ride state) and everyone's beasts in view.
	_hero.hero_mount = int(_info.get("mount", 0))
	_hero.hero_ride = int(_info.get("ride", 0))
	_hero.hero_summon = 1.0 - float(_info.get("ride_ticks", 0)) / BeastArt.SUMMON_TICKS if _hero.hero_ride == 1 else 1.0
	_hero.hero_race = int(_info.get("race", 0))
	var bt: float = Time.get_ticks_msec() / 1000.0
	_mounts.me = link.hero_id()
	_mounts.me_at = hero
	_mounts.me_left = _hero.hero_flip
	_mounts.fill(_beast_rows, clampf(bt - _beast_t, 0.0, 0.25))
	_beast_t = bt
	if not _info.is_empty():
		# Her pictures, composed in her look once (and again when her class changes).
		var cls: int = look_class(int(_info["class"]), chosen())
		var key: String = "%d:%d:%d" % [cls, int(_info["race"]), int(_info.get("look", 0))]
		if key != _hero_key:
			_hero_key = key
			_hero.hero_entry = FieldArt.hero_entry(cls, int(_info["race"]), int(_info.get("look", 0)))
	_hero.hero_name = hero_name
	_hero.visible = _hero_ready
	_hero.queue_redraw()


## The stains' square follows the camera and the ground reads its texture; off, the ground shows none and the old
## ones are gone when it comes back on.
func _place_splats(hero: Vector2) -> void:
	var on: bool = _splats_flag and ShellSettings.stains
	if on != _splats.enabled:
		_splats.enabled = on
		_splats.wipe_all()
	if not _hero_ready:
		return
	_splats.follow(_camera.position)
	_soil.set_splats(_splats.get_texture() if on else null, _splats.centre, FieldSplats.SPAN_PX)
	if on and _fake.has("splats") and _fake_splats < FAKE_SPLATS:
		# Screenshots: a fight's worth of deaths round her, a few a frame, with an elite and a champion among them.
		for k in 6:
			_fake_splats += 1
			var h: int = hash(_fake_splats)
			var far: float = 30.0 + 250.0 * sqrt(float(h & 1023) / 1023.0)
			var a: float = float((h >> 10) & 1023) / 1023.0 * TAU
			var flags: int = FieldSplats.CHAMPION if _fake_splats == 40 else (FieldSplats.ELITE if _fake_splats % 37 == 0 else 0)
			_splats.kill(hero + Vector2(cos(a), sin(a) * 0.6) * far, (h >> 20) % maxi(RealmLink.kind_count(), 1), flags)


func _debug_lines() -> String:
	var c: Dictionary = link.counters()
	var l: Array[String] = []
	if not link.is_joined():
		l.append("%s %s:%d" % ["DOWNLOADING THE FIELD FROM" if link.is_welcomed() else "CONNECTING TO", _host, _port])
	var h: String = String.num_uint64(link.confirmed_hash(), 16).lpad(16, "0").left(8)
	l.append("TICK %d  HASH %s" % [link.confirmed_tick(), h])
	l.append("PLAYERS %d  MONSTERS %d" % [link.player_count(), link.monster_count()])
	l.append("DRAWN %d  MONSTERS DRAWN %d" % [_monsters.count + _players.count + int(_hero_ready), _monsters.count])
	l.append("NET IN %.1f KB/S  OUT %.2f KB/S" % [float(c.get("bytes_in_per_sec", 0.0)) / 1000.0, float(c.get("bytes_out_per_sec", 0.0)) / 1000.0])
	l.append("HASH CHECKS OK %d  FAILED %d" % [int(c.get("hash_checks_passed", 0)), int(c.get("hash_checks_failed", 0))])
	l.append("SIM (WORKER) %.2f MS/TICK  BUILD %.2f" % [float(c.get("sim_ms_per_tick", 0.0)), float(c.get("frame_build_ms", 0.0))])
	l.append("TAKE %.2f  READ %.2f  SCRIPT %.2f MS" % [_poll_ms, _read_ms, _script_ms])
	l.append("FPS %d  ZOOM %d  STAINS %d" % [roundi(_fps), _zoom, _splats.stamped])
	return "\n".join(l)


# ---- the scripted run ----

func _scripted() -> void:
	_bot = true
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	var t_wait: float = _now()
	while int(link.counters().get("ticks_applied", 0)) < JOIN_TICKS and _now() - t_wait < JOIN_MAX_S:
		await get_tree().process_frame
	var out := {
		"server": "%s:%d" % [_host, _port],
		"renderer": RenderingServer.get_video_adapter_name(),
		"window": "%dx%d" % [_window.x, _window.y],
		"art": _art,
		"zooms": {},
	}
	var zooms: Array[int] = _shot_zooms.duplicate()
	if zooms.is_empty():
		zooms = KEY_ZOOMS.duplicate()
		if _extra_zoom > 0:
			zooms.append(_extra_zoom)
	var worst_p99: float = 0.0
	var mean_ms: float = 0.0
	var gpu_ms: float = 0.0
	var drawn: int = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for z in zooms:
		_apply_zoom(z)
		await get_tree().create_timer(SETTLE_S).timeout
		var before: Dictionary = link.counters()
		_rec_frames.clear()
		_rec_poll.clear()
		_rec_read.clear()
		_rec_script.clear()
		_rec_monsters.clear()
		_rec_players.clear()
		_rec_fx.clear()
		_rec_render_cpu.clear()
		_rec_render_gpu.clear()
		var t_rec: float = _now()
		var cpu0: float = cpu_ms()
		_rec = true
		await get_tree().create_timer(_secs).timeout
		_rec = false
		var cpu_frame: float = (cpu_ms() - cpu0) / maxf(float(_rec_frames.size()), 1.0)
		var dur: float = _now() - t_rec
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/zoom%d.png" % [_shots_dir, z])
		var sm: Dictionary = _summary(dur, before, link.counters())
		sm["cpu_ms_per_frame"] = snappedf(cpu_frame, 0.01)
		sm["bars_drawn_last"] = _monsters.bar_count
		out["zooms"][str(z)] = sm
		worst_p99 = maxf(worst_p99, float(sm.get("frame_ms_p99", 0.0)))
		mean_ms = _mean(_rec_frames)
		gpu_ms = _mean(_rec_render_gpu)
		drawn = int(sm.get("monsters_drawn_mean", 0))
	if not _emote_flag.is_empty():
		out["emote_frames"] = await _emote_shots()
	var c: Dictionary = link.counters()
	for k in ["join_tick", "join_bytes", "ticks_applied", "hash_checks_passed", "hash_checks_failed", "stall_ms_max", "mispredicts", "predictions_checked", "bad_datagrams"]:
		out[k] = c.get(k, 0)
	out["players_in_field"] = link.player_count()
	out["monsters_in_field"] = link.monster_count()
	out["sounds_played"] = _sound.played
	out["nature_played"] = _nature.played
	out["nature_gains"] = _nature.gains
	var f := FileAccess.open(_shots_dir.path_join("stats.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	var ok: bool = link.is_joined() and int(c.get("hash_checks_failed", 1)) == 0 and int(c.get("hash_checks_passed", 0)) > 0
	print("CLIENT_FRAMES %s zooms=%s mean_ms=%.2f p99_ms=%.2f monsters_drawn=%d renderer=\"%s\" bars=%s render_gpu_ms=%.2f" % ["ok" if ok else "FAILED", ",".join(PackedStringArray(zooms.map(func(x: int) -> String: return str(x)))), mean_ms, worst_p99, drawn, out["renderer"], _bars, gpu_ms])
	_quit(0 if ok else 1)


## Four pictures of her emote a quarter second apart, and the strip frame the core gave at each (they differ
## when the strip plays). Printed as CLIENT_EMOTE.
func _emote_shots() -> Array[int]:
	var frames: Array[int] = []
	var t0: float = _now()
	while int(_info.get("emote", 0)) == 0 and _now() - t0 < JOIN_MAX_S:
		await get_tree().process_frame
	for k in 4:
		await RenderingServer.frame_post_draw
		frames.append(int(_info.get("emote_frame", -1)) if int(_info.get("emote", 0)) > 0 else -1)
		get_viewport().get_texture().get_image().save_png("%s/emote%d.png" % [_shots_dir, k + 1])
		await get_tree().create_timer(0.25).timeout
	print("CLIENT_EMOTE %s frames=%s" % [_emote_flag, ",".join(PackedStringArray(frames.map(func(x: int) -> String: return str(x))))])
	return frames


func _summary(dur: float, before: Dictionary, after: Dictionary) -> Dictionary:
	var n: int = _rec_frames.size()
	if n == 0:
		return {"frames": 0}
	var sorted := _rec_frames.duplicate()
	sorted.sort()
	var worst: int = maxi(1, n / 100)
	var worst_sum: float = 0.0
	for i in worst:
		worst_sum += sorted[n - 1 - i]
	return {
		"frames": n,
		"seconds": snappedf(dur, 0.01),
		"fps_mean": snappedf(n / dur, 0.1),
		"fps_slowest_1pct": snappedf(1000.0 / (worst_sum / worst), 0.1),
		"frame_ms_mean": snappedf(_mean(_rec_frames), 0.01),
		"frame_ms_median": snappedf(sorted[n / 2], 0.01),
		"frame_ms_p99": snappedf(sorted[mini(n - 1, n * 99 / 100)], 0.01),
		"poll_ms_mean": snappedf(_mean(_rec_poll), 0.001),
		"read_ms_mean": snappedf(_mean(_rec_read), 0.001),
		"read_ms_p99": snappedf(_p99(_rec_read), 0.001),
		"script_ms_mean": snappedf(_mean(_rec_script), 0.001),
		"script_ms_p99": snappedf(_p99(_rec_script), 0.001),
		"render_cpu_ms_mean": snappedf(_mean(_rec_render_cpu), 0.001),
		"render_gpu_ms_mean": snappedf(_mean(_rec_render_gpu), 0.001),
		"render_gpu_ms_p99": snappedf(_p99(_rec_render_gpu), 0.001),
		"monsters_drawn_mean": roundi(_mean_i(_rec_monsters)),
		"monsters_drawn_max": _max_i(_rec_monsters),
		"players_drawn_mean": roundi(_mean_i(_rec_players)),
		"effects_alive_mean": roundi(_mean_i(_rec_fx)),
		"sim_ms_per_tick": snappedf(float(after.get("sim_ms_per_tick", 0.0)), 0.01),
		"frame_build_ms": snappedf(float(after.get("frame_build_ms", 0.0)), 0.01),
		"bytes_in_per_sec": roundi(float(after.get("bytes_in_per_sec", 0.0))),
		"bytes_out_per_sec": roundi(float(after.get("bytes_out_per_sec", 0.0))),
		"ticks_applied": int(after.get("ticks_applied", 0)) - int(before.get("ticks_applied", 0)),
		"hash_checks_passed": int(after.get("hash_checks_passed", 0)) - int(before.get("hash_checks_passed", 0)),
		"hash_checks_failed": int(after.get("hash_checks_failed", 0)) - int(before.get("hash_checks_failed", 0)),
	}


## This process's CPU time so far (ms, user + system, every thread: the software renderer's and the worker's
## too), from /proc/self/stat (Linux, 100 ticks a second). On a machine shared with other work the wall-clock frame
## swings with the load; the CPU a frame costs does not. 0 where there is no /proc.
static func cpu_ms() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var line: String = f.get_line()
	var rest: PackedStringArray = line.substr(line.rfind(")") + 2).split(" ")
	if rest.size() < 13:
		return 0.0
	return (float(rest[11]) + float(rest[12])) * 10.0


func _mean(a: PackedFloat32Array) -> float:
	var s: float = 0.0
	for v in a:
		s += v
	return s / maxf(a.size(), 1.0)


func _mean_i(a: PackedInt32Array) -> float:
	var s: float = 0.0
	for v in a:
		s += v
	return s / maxf(a.size(), 1.0)


func _max_i(a: PackedInt32Array) -> int:
	var m: int = 0
	for v in a:
		m = maxi(m, v)
	return m


func _p99(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return s[mini(s.size() - 1, s.size() * 99 / 100)]


## The class she chose: the shell's, or the bare client's --class (0..5 is KNIGHT..HALBERDIER).
func chosen() -> int:
	if chosen_class > 0:
		return chosen_class
	return -1 if embedded else _hero_class + 1


## The class her pictures are drawn in: the one she chose while the rules still make her a NOVICE (class 0).
static func look_class(rules_class: int, chosen_cls: int) -> int:
	return chosen_cls if rules_class == 0 and chosen_cls > 0 else rules_class


## Where `at` stands by the quiet zones (`quiet`: x, y, radius, shrine per zone): SAFE inside one, RING in the neutral
## ring past its edge (within FieldWorld.NEUTRAL_PX; nobody strikes there, realm/core ward.rs), else OPEN.
static func ring_place(quiet: PackedFloat32Array, at: Vector2) -> int:
	var place: int = PLACE_OPEN
	for i in range(0, quiet.size() - 3, 4):
		var d: float = at.distance_to(Vector2(quiet[i], quiet[i + 1]))
		if d <= quiet[i + 2]:
			return PLACE_SAFE
		if d <= quiet[i + 2] + FieldWorld.NEUTRAL_PX:
			place = PLACE_RING
	return place


## The ring's hint (28 Dec: a skill pressed in the neutral ring did nothing and said nothing): a skill key pressed
## there, or a step into the ring from the open field with monsters about, says why for a few seconds, at most once
## in RING_HINT_GAP_S. Walking out of a safe place through the ring says nothing.
func _ring_hint(now: float) -> void:
	var keys: int = _buttons & (BTN_SKILL1 | BTN_SKILL2 | BTN_ULT)
	var pressed: bool = keys & ~_ring_keys != 0
	_ring_keys = keys
	var place: int = ring_place(_world_info.get("quiet", PackedFloat32Array()), _hud.hero_at) if _hero_ready and bool(_info.get("alive", false)) else PLACE_SAFE
	var stepped_in: bool = place == PLACE_RING and _ring_was == PLACE_OPEN and _monsters != null and _monsters.count > 0
	_ring_was = place
	if place == PLACE_RING and (pressed or stepped_in) and now - _ring_said >= RING_HINT_GAP_S:
		_ring_said = now
		warn("NO ONE STRIKES THIS CLOSE TO A SAFE PLACE: STEP OUT TO FIGHT")


## The line when a NOVICE (the rules' class 0) reaches the level her chosen class opens at, from `from` to `to`:
## the field counts the level she came in with, so her class's skills are hers from the next field she enters, once
## she has banked it. "" for any other level-up.
static func class_line(rules_class: int, chosen_cls: int, from: int, to: int) -> String:
	if rules_class != 0 or chosen_cls <= 0 or from >= GameNames.SKILL1_LEVEL or to < GameNames.SKILL1_LEVEL:
		return ""
	return "LEVEL %d: BANK AT A WAYSTONE, AND YOU ENTER YOUR NEXT FIELD AS A %s" % [GameNames.SKILL1_LEVEL, GameNames.class_name_of(chosen_cls)]


## The hour and the weather each frame (FieldSky): the air's dark, pools, tints and weather, the ground's stars,
## grass and pocked water. The heroes in view carry lamps (hers first).
func _sky_step(hero: Vector2) -> void:
	var view := Rect2(_camera.position - BASE * float(_zoom) / 2.0, BASE * float(_zoom))
	var t: float = FieldSky.now_s()
	var u: float = FieldSky.day_at(t)
	var f: int = int(_world_info.get("field", 0))
	var wx: PackedFloat32Array = FieldSky.weather(f, t)
	var lamps := PackedVector2Array([hero])
	var n: int = _hero_rows.size() / HeroBatch.STRIDE
	for i in n:
		var p := Vector2(_hero_rows[i * HeroBatch.STRIDE + 3], _hero_rows[i * HeroBatch.STRIDE + 7])
		if lamps.size() >= 6:
			break
		if not view.grow(40.0).has_point(p):
			continue
		var near: bool = false
		for q in lamps:
			near = near or q.distance_to(p) < 24.0
		if not near:
			lamps.append(p)
	if _air.visible:
		_air.set_sky(u, wx, lamps, view)
	_soil.set_sky(FieldSky.dark(u), wx[2], wx[0])
	_clock.field = f
	for w: FieldWild in [_wild, _wild_over]:
		w.field = f
		w.view = view
		w.hero = hero
		w.ground_rgb = _map.cells
		w.mons = _mons_rows
		w.heroes = _hero_rows
		w.wind = wx[2]
		w.dark = FieldSky.dark(u)
		w.day_u = u
		w.queue_redraw()
	var heard: Array = _wild.take_sounds()
	_nature.step(get_process_delta_time(), f, u, wx, view.get_center(), heard[0], heard[1], _hud.fighting)
