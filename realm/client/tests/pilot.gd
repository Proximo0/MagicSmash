extends "res://tests/playbot.gd"
## PILOT: one hero of a party, played like a person through the real client (docs/realm/ops.md "Party pilots").
## Built on the playbot (tests/playbot.gd): every input is an event through Input.parse_input_event (the keys
## ShellSettings binds, the mouse moved and clicked over what the screens draw), and it decides only from what the
## screen shows: her own HUD (health, skills, belt), the heroes and monsters in view (positions, the red flash of a
## hit, the faded look of the downed), the warnings monsters draw before they strike, and the field map's marks
## (quiet zones, waystones, curse shrines, cursed chests, named rares, tales). It never calls the server's bot API,
## script_move or a panel's press().
##
## Each pilot is its own client process; they work together the way friends on voice chat do, from fixed roles
## and what each sees: the TANK (the leader) walks the delve, waits for the others and calls a regroup with an emote,
## takes on packs, rares, cursed chests and the curse shrine; DAMAGE stands behind him and shoots what he fights;
## the HEALER keeps the most-hit ally in reach and casts her heals; anyone near a downed ally raises her.
## A person's hands: a decision is acted on 150 to 250 ms after it is made, headings are 8-way keys with a slip
## now and then, and one warning in eight is missed.
##
##   godot --path realm/client -s res://tests/pilot.gd -- --gateway=IP:PORT --dev-cert=PEM --class=N --name=HERO
##       --out=DIR --secs=N [--lead --party=A,B,C | --party=LEADER] [--levels=2] [--gear=2] [--field=1]
##       [--mode=party|trial|solo] [--window=1920x1080] [--record=FILE.wav] [--seed=N] [--lead-class=1]
## (The bare realm-server is no place for a party: its bare clients are not shown each other.)
## Writes DIR/pilot.json (role, the outing's log) and, with --record, the game's own sound as a WAV (its first
## sample's wall time in DIR/record_t0.txt). One line: PILOT ok|FAILED role= class= secs= downs= raised= raises= ...

const REACT_MIN: float = 0.15
const REACT_MAX: float = 0.25
const THINK_EVERY: float = 0.2
const MISS_WARNING: float = 0.125
const SLIP: float = 0.08
## Where each role stands (px): the leader waits when an ally is further than REGROUP_PX, the others keep FOLLOW_PX.
const REGROUP_PX: float = 300.0
const FOLLOW_PX: float = 110.0
const REGROUP_WAIT_S: float = 6.0
const HEAL_REACH_PX: float = 140.0
const RAISE_PX: float = 26.0
const RAISE_GO_PX: float = 700.0
## A warning near her: a point strike within DODGE_POINT_PX of where it lands, a line within DODGE_LINE_PX of it.
const DODGE_POINT_PX: float = 84.0
const DODGE_LINE_PX: float = 34.0
const DODGE_S: float = 0.55
## A boss's warning ring (FieldFx.FX_BOSS): she steps this far past its edge, at her walk (px a second).
const BOSS_STAGE: int = 99
const BOSS_MARGIN_PX: float = 16.0
const WALK_PX_S: float = 60.0
const HIT_MEMORY_S: float = 3.0
## A downed ally is gone to with at most this many monsters within 120 px of her (else SANCTUARY, or fight to her).
const RAISE_CROWD_MAX: int = 12
## The tank goes to raise a downed friend with his pack on him while his health is at least this share.
const TANK_RAISE_HP: float = 0.5
## The neutral ring round every quiet zone (rules 6.1: the zone and 3 cells, 32 px a cell): nobody strikes in it, so
## a fighting spot is pushed out past it, with a margin.
const RING_PX: float = 96.0 + 24.0
## The tank holds a thick pack (at least HOLD_N within 200 px) for HOLD_S, then pushes on along the delve.
const HOLD_N: int = 10
const HOLD_S: float = 5.0
const HOLD_GAP_S: float = 10.0
## Her way round walls (as she reads the map): the terrain's 512 x 512 cells in 2 x 2 blocks, rock and deep water closed.
const TERRAIN_CELLS: int = 512
const NAV_N: int = 256
const ROUTE_FROM_PX: float = 120.0
const REPATH_S: float = 3.0
## THE BESET LANTERN on her map within LANTERN_GO_PX: the leader goes to it and lights it, then holds it, cutting
## down what comes within LANTERN_GUARD_PX of the flame and else standing by it.
const LANTERN_GO_PX: float = 2500.0
## A lone pilot (no party: nobody raises her, nobody holds the line): she drinks earlier, backs into a quiet zone
## (monsters do not walk in) to get her health back, banks her haul at a waystone, takes her gravestone back, and
## goes to the field's rite, camps and gathering nodes, as a careful solo player does.
const SOLO_POTION_UNDER: float = 0.55
const HAVEN_UNDER: float = 0.3
const HAVEN_LEAVE: float = 0.85
const HAVEN_GO_PX: float = 2200.0
const BANK_COIN: int = 1200
const BANK_GO_PX: float = 2200.0
const BANK_STONE_PX: float = 30.0
const RITE_GO_PX: float = 2000.0
const CAMP_GO_PX: float = 1600.0
const NODE_GO_PX: float = 700.0
const NODE_PX: float = 24.0
## Monster bolts (fx SHOT, radius 0) are dodged when their next second's path passes this close.
const SHOT_LINE_PX: float = 22.0
const SHOT_LOOK_TICKS: float = 20.0
const BOSS_BACK_PX: float = 240.0
const DIRECT_HOLD_S: float = 8.0
const DIRECT_CALM_S: float = 5.0
const DIRECT_WIDE_N: int = 14
const LANTERN_GUARD_PX: float = 110.0
## Roles by class (GameNames.CLASSES): NOVICE, KNIGHT, MAGE, ARCHER, PRIEST, PALADIN, HALBERDIER.
const ROLE_OF: Array[String] = ["damage", "tank", "damage", "damage", "healer", "tank", "tank"]
const REACH_OF: Array[float] = [40.0, 60.0, 260.0, 320.0, 90.0, 160.0, 90.0]
## The spell stages (FieldCasts, FieldVolleys, FieldShards) that warn of a strike to come, by shape.
const POINT_STAGES: Array[int] = [1, 2, 5, 11, 13, 14]
const LINE_STAGES: Array[int] = [3, 7, 8, 16, 17, 18, 20, 21, 22, 23]
const EMOTE_KEYS: Array[int] = [KEY_F5, KEY_F6, KEY_F7, KEY_F8]
const HERO_RACES: int = 5

var _cls: int = 1
var _role: String = "tank"
var _lead: bool = false
var _lead_cls: int = 1
var _party_names: PackedStringArray = PackedStringArray()
var _levels: int = 2
## The debug menu's gear row to wear (0 common .. 4 relic; -1 none).
var _gear_rarity: int = 2
var _geared: bool = false
var _want_field: int = 1
## The hardest field a lone pilot walks on to (--climb, default --field: she stays): after an outing with no fall,
## once her level has reached the next field's first level, the gate's next field is hers.
var _climb: int = -1
## --director (the filmed hero): she frames the shot as a streamer does, with the zoom keys (1 close, 2 wide):
## close in the calm (the ground, the water, the beasts), wide for a big pack, a boss, a rite or a lantern.
var _director: bool = false
var _fell_this_outing: bool = false
var _mode: String = "party"
## The leader's first errand: delve (the quiet zones in turn, detours as they come) or shrine (the nearest curse shrine).
var _plan: String = "delve"
## --mode=descent: floors cleared before she climbs THE WAY UP (FieldDescent).
var _floors: int = 2
var _window: Vector2i = Vector2i(960, 540)
var _record: String = ""
var _rec_bus: int = -1
var _team: Team = null
## Frame times in the field (ms), for the frame rate she saw.
var _field_frames: PackedFloat32Array = PackedFloat32Array()
## The log: one row per thing that happened, with wall time (unix s) so the four logs can be merged.
var _log_rows: Array[Dictionary] = []
var _stat: Dictionary = {
	"damage_taken": 0, "healed": 0, "potions": 0, "downs": 0, "raised_by_ally": 0, "raises_given": 0,
	"kills": 0, "skills": {}, "dodges": 0, "missed_warnings": 0, "regroups_called": 0, "hit_by": {},
	"damage_seen": 0, "secs_fighting": 0.0, "secs_low": 0.0, "shrines": 0, "chests": 0, "legs": [],
	"field_secs": 0.0, "kites": 0, "lowest_pct": 100,
	# How deep she got (pilot_bench.sh): falls (not raised in time), seconds down, coin carried at the end and banked,
	# her level, her nearest to a field's heart, the hardest field she stood in, crypt floors cleared.
	"falls": 0, "secs_down": 0.0, "coin_end": 0, "coin_banked": 0, "level_end": 0, "heart_px_min": 99999, "field_max": -1,
	"floors_cleared": 0, "floor_max": 0, "lanterns_held": 0, "lanterns_lost": 0, "banks": 0, "town_trips": 0,
	"shots_dodged": 0, "havens": 0, "rites": 0, "camps": 0, "nodes": 0, "graves_taken": 0}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		var v: String = kv[1] if kv.size() > 1 else ""
		match kv[0]:
			"class":
				_cls = clampi(int(v), 1, ROLE_OF.size() - 1)
			"lead":
				_lead = true
			"lead-class":
				_lead_cls = int(v)
			"party":
				_party_names = v.to_upper().split(",", false)
			"levels":
				_levels = clampi(int(v), 0, 5)
			"gear":
				_gear_rarity = clampi(int(v), -1, 4)
			"field":
				_want_field = clampi(int(v), 0, 5)
			"mode":
				_mode = v
			"plan":
				_plan = v
			"director":
				_director = true
			"climb":
				_climb = clampi(int(v), 0, 5)
			"floors":
				_floors = clampi(int(v), 1, 10)
			"window":
				var wh: PackedStringArray = v.split("x")
				if wh.size() == 2:
					_window = Vector2i(maxi(int(wh[0]), 480), maxi(int(wh[1]), 270))
			"record":
				_record = v
	_role = ROLE_OF[_cls]
	if _climb < 0:
		_climb = _want_field
	super._initialize()


func _wall() -> float:
	return Time.get_unix_time_from_system()


func _row(what: String, extra: Dictionary = {}) -> void:
	var r: Dictionary = {"t": snappedf(_elapsed(), 0.01), "wall": snappedf(_wall(), 0.01), "what": what}
	r.merge(extra)
	_log_rows.append(r)
	print("PILOT_ROW %s %s" % [what, JSON.stringify(extra)])


# ---- the run

func _run() -> void:
	_t0 = Time.get_ticks_msec()
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = _window
		root.position = Vector2i.ZERO
	_start_record()
	# Her DISPLAY settings as a player sets them: fullscreen for a screen-sized window, else the nearest size.
	ShellSettings.fullscreen = _window == DisplayServer.screen_get_size() and DisplayServer.get_name() != "headless"
	_shell = Shell.new()
	_shell.set_gateway(_gateway)
	root.add_child(_shell)
	await process_frame
	_shell.link.lost.connect(func(why: String) -> void:
		_link_lost = true
		_note("gateway link lost: " + why))
	_shell.field_started.connect(func(f: int) -> void:
		_fields += 1
		_field_no = f
		_reached_field = true)
	_shell.field_ended.connect(_on_outing)
	_shell.show_base(TitleScreen.new(), "title")
	if not await _to_town():
		_finish()
		return
	if not await _wait_town():
		_finish()
		return
	await _level_up()
	await _gear_up()
	await _stock_belt(_shell.base as TownScreen)
	if _mode == "trial":
		await _enter_trial()
	elif _mode == "solo" or _mode == "descent":
		await _solo_gate()
	else:
		await _form_party()
	while not _over() and not _link_lost:
		if _shell.in_field:
			await _pilot_field(_shell.field_client as RealmClient)
			if not _over() and _mode == "party":
				await _until(func() -> bool: return _shell.base_name == "town", 30.0)
				await _wait_town()
				await _stock_belt(_shell.base as TownScreen)
				await _form_party()
			elif not _over() and (_mode == "solo" or _mode == "descent"):
				# Home again (a fall, a bank and home, the way up): restock and go back out, as a player would.
				var home: Callable = func() -> bool: return _shell.in_field or (_shell.base is TownScreen and _town_ready(_shell.base as TownScreen))
				if await _until(home, 45.0) and not _shell.in_field:
					stat_town_trip()
					await _wait_town()
					await _stock_belt(_shell.base as TownScreen)
					_choose_field()
					for _try in 3:
						if _shell.in_field or _over():
							break
						await _until(home, 20.0)
						if _shell.base is TownScreen:
							await _solo_gate()
			continue
		await _wait(0.5)
	_finish()


func stat_town_trip() -> void:
	_stat["town_trips"] = int(_stat["town_trips"]) + 1
	_row("town_trip", {"fell": _fell_this_outing})


## The next field once she is strong for it (--climb): no fall last time, and her level at its first level.
func _choose_field() -> void:
	var lv: int = int(_shell.hero.get("level", 1))
	if not _fell_this_outing and _want_field < _climb and lv >= GameNames.FIELD_LEVELS[_want_field + 1].x:
		_want_field += 1
		_row("climb", {"field": _want_field, "level": lv})
	_fell_this_outing = false


## Her hero chosen by class, her name typed on the board (the party knows her by it).
func _heroes() -> bool:
	for attempt in 4:
		if _shell.base_name == "town":
			return true
		await _think()
		if _shell.base_name == "hero_builder":
			var bid: int = _shell.base.get_instance_id()
			await _click("race:%d" % _rng.randi_range(0, RealmClient.RACE_COUNT - 1))
			await _think()
			await _click("class:%d" % _cls)
			await _wait(0.3)
			var nm: String = _name.to_upper() if attempt == 0 else _name.to_upper().left(10) + char(65 + _rng.randi_range(0, 25))
			for ch in nm:
				await _tap(ch.unicode_at(0))
				await _wait(_rng.randf_range(0.05, 0.15))
			await _think()
			await _key_or_click(KEY_ENTER, "create")
			await _until(func() -> bool: return _shell.base_name != "hero_builder" or not is_instance_id_valid(bid) or not (instance_from_id(bid) as HeroBuilderScreen).busy, 40.0)
			await _until(func() -> bool: return _shell.base_name != "hero_builder", 3.0)
		elif _shell.base_name == "hero_list":
			if _shell.heroes.is_empty():
				await _key_or_click(KEY_ENTER, "new")
			else:
				await _click("hero:0")
				await _think()
				await _key_or_click(KEY_ENTER, "enter")
			await _until(func() -> bool: return _shell.base_name != "hero_list", 30.0)
		else:
			return false
		await _until(func() -> bool: return _shell.base_name == "town", 15.0)
	return _shell.base_name == "town"


func _wait_town() -> bool:
	var town: TownScreen = _shell.base as TownScreen
	if town == null:
		return false
	var tid: int = town.get_instance_id()
	var ok: bool = await _until(func() -> bool: return is_instance_id_valid(tid) and _town_ready(instance_from_id(tid) as TownScreen), 25.0)
	while _shell.top() != _shell.base and not _done:
		await _think()
		await _close_panel()
	return ok


## The debug menu (F10 in town on a dev gateway): +10 class levels --levels times, so skill 1 (10) and 2 (15) are hers.
func _level_up() -> void:
	if _levels <= 0 or int(_shell.hero.get("level", 1)) >= 10 * _levels:
		return
	await _think()
	await _tap(KEY_F10)
	if not await _until(func() -> bool: return _shell.panel_of("DebugPanel") != null, 3.0):
		_note("the debug menu did not open")
		return
	for i in _levels:
		await _wait(_rng.randf_range(0.4, 0.9))
		await _click("lv10")
	await _wait(1.0)
	await _close_panel()
	await _until(func() -> bool: return int(_shell.hero.get("level", 1)) > 10, 5.0)
	_row("levelled", {"level": int(_shell.hero.get("level", 1))})


## Gear of her level: the debug menu's RARE row (4 pieces) twice, then the bag: each piece clicked and WEAR IT, where
## the slot is empty or holds something of a lower rarity.
func _gear_up() -> void:
	if _gear_rarity < 0 or _geared:
		return
	_geared = true
	await _think()
	await _tap(KEY_F10)
	if not await _until(func() -> bool: return _shell.panel_of("DebugPanel") != null, 3.0):
		return
	for i in 2:
		await _wait(_rng.randf_range(0.4, 0.9))
		await _click("g%d" % _gear_rarity)
	await _wait(1.5)
	await _close_panel()
	await _think()
	await _key_or_click(ShellSettings.key("bag"), "bag")
	if not await _until(func() -> bool: return _shell.panel_of("BagPanel") != null, 3.0):
		_note("the bag did not open")
		return
	var worn_n: int = 0
	for round_i in 8:
		var best: Dictionary = {}
		var worn: Dictionary = {}
		for it in _shell.items_at(GameNames.PLACE_WORN):
			worn[int(it["slot"])] = int(it["rarity"])
		for it in _shell.items_at(GameNames.PLACE_BAG):
			var sl: int = int(it.get("slot", -1))
			if sl < 0 or sl > 5 or int(it["level"]) > int(_shell.hero.get("level", 1)):
				continue
			if not worn.has(sl) or int(worn[sl]) < int(it["rarity"]):
				best = it
				break
		if best.is_empty():
			break
		await _wait(_rng.randf_range(0.3, 0.7))
		await _click("it:%d" % int(best["id"]))
		await _wait(_rng.randf_range(0.3, 0.6))
		if not await _click("equip"):
			break
		var bid: int = int(best["id"])
		await _until(func() -> bool: return int(_shell.item_by_id(bid).get("place", -1)) == GameNames.PLACE_WORN, 3.0)
		worn_n += 1
	await _close_panel()
	_row("geared", {"worn": worn_n})


## The leader opens THE PARTY, types each friend's name and Enter, waits for them all, then calls the party to the
## field; a friend opens THE PARTY when an invitation comes, clicks JOIN, and FOLLOW when the call comes.
func _form_party() -> void:
	var town: TownScreen = _shell.base as TownScreen
	if town == null:
		return
	if _lead:
		await _open_party()
		var asked: Dictionary = {}
		var t0: float = _elapsed()
		while not _done and _elapsed() - t0 < 240.0:
			var p: Dictionary = _shell.party
			var have: Array[String] = []
			if not p.is_empty():
				for m in p["members"]:
					have.append(String(m["name"]).to_upper())
			var missing: Array[String] = []
			for n in _party_names:
				if not have.has(n):
					missing.append(n)
			if missing.is_empty():
				break
			for n in missing:
				if _elapsed() - float(asked.get(n, -100.0)) > 20.0 and _shell.panel_of("PartyPanel") != null:
					asked[n] = _elapsed()
					for ch in n:
						await _tap(ch.unicode_at(0))
						await _wait(_rng.randf_range(0.04, 0.12))
					await _wait(0.2)
					await _key_or_click(KEY_ENTER, "invite")
					_row("invited", {"who": n})
					await _wait(0.6)
			if _shell.panel_of("PartyPanel") == null:
				await _open_party()
			await _wait(1.0)
		_row("party_formed", {"members": (_shell.party.get("members", []) as Array).size()})
		await _wait(_rng.randf_range(1.5, 3.0))
		if _shell.panel_of("PartyPanel") == null:
			await _open_party()
		await _click("go:%d" % _want_field)
		_row("called", {"field": _want_field})
		await _until(func() -> bool: return _shell.in_field, 30.0)
		return
	# A friend: the invitation, then the call.
	var t1: float = _elapsed()
	while not _done and _elapsed() - t1 < 300.0 and not _shell.in_field:
		var inv: int = -1
		for i in _shell.invites:
			if String(i["kind"]) == "party":
				inv = int(i["id"])
		if inv >= 0 and _shell.party.is_empty():
			await _think()
			if _shell.panel_of("PartyPanel") == null:
				await _open_party()
			await _click("pa:%d" % inv)
			_row("joined")
		elif not _shell.party.is_empty() and _shell.field_call >= 0:
			await _think()
			if _shell.panel_of("PartyPanel") == null:
				await _open_party()
			if await _click("follow"):
				_row("followed", {"field": _shell.field_call})
				await _until(func() -> bool: return _shell.in_field, 30.0)
		await _wait(0.5)


## Alone: the town's gate and the field she was told (--field), clicked on THE GATES.
func _solo_gate() -> void:
	await _visit_station(_shell.base as TownScreen, "gate")
	if not await _until(func() -> bool: return _shell.panel_of("GatePanel") != null, 5.0):
		_note("the gates did not open")
		return
	await _think()
	await _click("field:%d" % _want_field)
	await _until(func() -> bool: return _shell.in_field, 30.0)


func _open_party() -> void:
	if _shell.top() != _shell.base:
		await _close_panel()
	await _think()
	await _click("party")
	await _until(func() -> bool: return _shell.panel_of("PartyPanel") != null, 3.0)


## THE CLASS TRIAL: to the trial's station and its ENTER button (a Button the panel builds: clicked where it shows).
func _enter_trial() -> void:
	var town: TownScreen = _shell.base as TownScreen
	# A person who walked up and saw nothing open walks up and clicks again (a click can land as she still walks).
	var opened: bool = false
	for _try in 3:
		# A panel left open (the merchant's) keeps the town from taking her walk: Esc shuts it, as a person would.
		for _esc in 4:
			if _shell.panels.is_empty():
				break
			var pn: Node = _shell.panels[_shell.panels.size() - 1]
			_note("Esc shuts %s" % (pn.get_script() as Script).resource_path)
			await _tap(KEY_ESCAPE)
			await _wait(0.4)
		await _visit_station(town, "trial")
		if await _until(func() -> bool: return _shell.panel_of("TrialPanel") != null, 5.0):
			opened = true
			break
		_note("the trial did not open, again")
	if not opened:
		_note("the trial did not open")
		return
	var tp: TrialPanel = _shell.panel_of("TrialPanel") as TrialPanel
	var tid: int = tp.get_instance_id()
	await _until(func() -> bool: return is_instance_id_valid(tid) and not (instance_from_id(tid) as TrialPanel).enter_btn.disabled, 10.0)
	await _think()
	if is_instance_valid(tp):
		await _click_control(tp.enter_btn)
		_row("trial_entered")
	await _until(func() -> bool: return _shell.in_field, 30.0)


func _click_control(b: Control) -> void:
	var r: Rect2 = b.get_global_rect()
	var p: Vector2 = r.get_center() + Vector2(_rng.randf_range(-0.3, 0.3) * r.size.x, _rng.randf_range(-0.3, 0.3) * r.size.y)
	await _click_at(root.get_final_transform() * (b.get_canvas_transform() * p))


# ---- the field

func _pilot_field(c: RealmClient) -> void:
	var cid: int = c.get_instance_id()
	if not await _until(func() -> bool: return is_instance_id_valid(cid) and _joined(instance_from_id(cid) as RealmClient), 40.0):
		_note("the field client never joined")
		return
	if DisplayServer.get_name() != "headless" and _window == DisplayServer.screen_get_size():
		# The whole screen, from its corner (a window placed for a smaller size keeps its old corner).
		root.position = Vector2i.ZERO
		if root.mode != Window.MODE_FULLSCREEN:
			root.size = _window
	_team = Team.new()
	_team.p = self
	_team.c = c
	_team.side = float(RealmLink.field_size())
	_team.start()
	var cu: PackedFloat32Array = c._world_info.get("curses", PackedFloat32Array())
	var shrines: Array = []
	for i in range(0, cu.size() - 4, 5):
		shrines.append([int(cu[i]), int(cu[i + 1]), int(Vector2(cu[i], cu[i + 1]).distance_to(_team.at))])
	_row("field_in", {"field": _field_no, "trial": _shell.in_trial, "at": [int(_team.at.x), int(_team.at.y)], "shrines": shrines})
	var last_us: int = Time.get_ticks_usec()
	while is_instance_valid(c) and not _done and not _over() and _shell.in_field and _shell.field_client == c:
		_team.frame()
		await process_frame
		var us: int = Time.get_ticks_usec()
		_field_frames.append((us - last_us) / 1000.0)
		last_us = us
	_release_all()
	_row("field_out", {"secs": snappedf(_team.now() - _team.t_in, 0.1)})
	# Each outing's field time counts (it used to be the last outing's only).
	_team.close()
	_team = null


## Her own ears: the Master bus recorded (the game's sound as she hears it), saved when she stops.
func _start_record() -> void:
	if _record.is_empty():
		return
	_rec_bus = 0
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(_rec_bus, rec)
	rec.set_recording_active(true)
	# Two clocks: the wall's (as this process sees it) and the machine's uptime, which a film's slowed clock
	# (film_party.sh --slow, libfaketime) does not touch: the film script lines the sound up by it.
	var up: String = "0"
	var uf := FileAccess.open("/proc/uptime", FileAccess.READ)
	if uf != null:
		up = uf.get_line().split(" ")[0]
		uf.close()
	var f := FileAccess.open(_out.path_join("record_t0.txt"), FileAccess.WRITE)
	if f != null:
		f.store_string("%.3f\n%s\n" % [_wall(), up])
		f.close()


func _stop_record() -> void:
	if _rec_bus < 0:
		return
	var rec: AudioEffectRecord = AudioServer.get_bus_effect(_rec_bus, AudioServer.get_bus_effect_count(_rec_bus) - 1) as AudioEffectRecord
	if rec == null:
		return
	rec.set_recording_active(false)
	var w: AudioStreamWAV = rec.get_recording()
	if w != null:
		w.save_to_wav(_record)
	_rec_bus = -1


func _finish() -> void:
	if _done:
		return
	_stop_record()
	if _team != null:
		_team.close()
	var p50: float = _pct(_field_frames, 0.5)
	_stat["fps_p50"] = snappedf(1000.0 / p50 if p50 > 0.0 else 0.0, 0.1)
	_stat["frame_ms_p90"] = snappedf(_pct(_field_frames, 0.9), 0.1)
	_stat["display"] = "%s %dx%d" % [DisplayServer.get_name(), root.size.x, root.size.y]
	var out: Dictionary = {"name": _name, "class": GameNames.CLASSES[_cls], "role": _role, "lead": _lead, "mode": _mode,
		"secs": snappedf(_elapsed(), 0.1), "stats": _stat, "rows": _log_rows, "notes": _notes}
	var f := FileAccess.open(_out.path_join("pilot.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("PILOT %s fps_p50=%.1f role=%s class=%s secs=%d downs=%d raised=%d raises=%d taken=%d healed=%d potions=%d kills=%d dodges=%d" % [
		"ok" if _reached_field and not _link_lost else "FAILED", float(_stat["fps_p50"]), _role, GameNames.CLASSES[_cls], roundi(_elapsed()), int(_stat["downs"]),
		int(_stat["raised_by_ally"]), int(_stat["raises_given"]), int(_stat["damage_taken"]), int(_stat["healed"]), int(_stat["potions"]),
		int(_stat["kills"]), int(_stat["dodges"])])
	super._finish()


## The party member in the field: sees, decides every THINK_EVERY s, and acts on it a reaction time later.
class Team extends RefCounted:
	var p: Variant = null
	var c: RealmClient = null
	var side: float = 4096.0
	var t_in: float = 0.0
	var at: Vector2 = Vector2(-1, -1)
	var frac: float = 1.0
	var alive: bool = true
	var hp: int = -1
	var tick: int = -1
	var think_t: float = -1.0
	## What she decided and when her hands will do it.
	var want_move: Vector2i = Vector2i.ZERO
	var want_keys: Dictionary = {}
	## Keys the plan asked for on the way (the regroup wave, the shrine's interact).
	var extra: Dictionary = {}
	var due: Array[Dictionary] = []
	## What she sees.
	var allies: Array[Dictionary] = []
	var lead_at: Vector2 = Vector2(-1, -1)
	var lead_seen_t: float = -100.0
	var lead_dir: Vector2 = Vector2.UP
	var foes: Array[Dictionary] = []
	var warn: Array[Dictionary] = []
	var warn_seen: Dictionary = {}
	var dodge_until: float = -1.0
	var dodge_dir: Vector2 = Vector2.ZERO
	var hits: Dictionary = {}
	## The leader's plan and the delve (as the playbot's: the quiet zones in shrine order, there and back).
	var goal: Vector2 = Vector2(-1, -1)
	var leg: int = 1
	var inward: bool = true
	var leg_t: float = 0.0
	var regroup_t: float = -100.0
	var task: String = "delve"
	var task_at: Vector2 = Vector2(-1, -1)
	var task_t: float = 0.0
	var shrine_wait_t: float = -1.0
	var potion_t: float = -100.0
	var moved_at: Vector2 = Vector2.ZERO
	var moved_t: float = 0.0
	var detour: Vector2 = Vector2.ZERO
	var detour_until: float = 0.0
	var low_t: float = -1.0
	var kiting: bool = false
	var fight_t: float = -1.0
	var last_frame_t: float = 0.0
	var chests_done: Array[Vector2] = []
	var rares_done: Array[Vector2] = []
	var moon_told: bool = false
	## SANCTUARY (or RALLY) is ready: the healer can lift the downed from 200 px, out of the crowd round them.
	var group_raise_ready: bool = false
	var pos_t: float = -100.0
	var grid: AStarGrid2D = null
	var path: PackedVector2Array = PackedVector2Array()
	var path_goal: Vector2 = Vector2(-1, -1)
	var path_t: float = -100.0
	var why: String = ""
	var hold_from: float = -100.0
	var near_now: int = 0
	var boss_told: bool = false
	var boss_up: bool = false
	var boss_read_t: float = -100.0
	## Keys her hands hold down until a decision lets go (the waystone's and the gravestone's holds, a node's work).
	var held: Dictionary = {}
	var haven: bool = false
	var bank_fail_t: float = -100.0
	var stone_t: float = -1.0
	var going_home: bool = false
	var nodes_done: Dictionary = {}
	var camps_done: Array[Vector2] = []
	var rite_counted: Vector2 = Vector2(-1, -1)
	var backing_off: bool = false
	var zoom_key: int = KEY_1
	var zoom_t: float = -100.0
	var calm_since: float = -1.0

	func now() -> float:
		return p._elapsed()

	func start() -> void:
		t_in = now()
		last_frame_t = t_in
		leg_t = t_in
		var i: Dictionary = c._info
		at = Vector2(float(i.get("x", 0)), float(i.get("y", 0)))
		moved_at = at
		_nav_build()
		goal = _leg_goal()

	func close() -> void:
		p._stat["field_secs"] = snappedf(float(p._stat["field_secs"]) + now() - t_in, 0.1)

	func stat_add(k: String, n: float) -> void:
		p._stat[k] = p._stat[k] + n

	# ---- seeing

	func frame() -> void:
		var info: Dictionary = c._info
		if info.is_empty():
			return
		var t: float = now()
		var dt: float = t - last_frame_t
		last_frame_t = t
		at = Vector2(float(info["x"]), float(info["y"]))
		var mh: float = maxf(float(info["max_health"]), 1.0)
		var h: int = int(info["health"])
		frac = h / mh
		var was: bool = alive
		alive = bool(info.get("alive", true))
		if hp >= 0 and was:
			if h < hp:
				stat_add("damage_taken", hp - h)
				_blame(hp - h)
			elif h > hp and alive:
				stat_add("healed", h - hp)
		hp = h
		p._stat["lowest_pct"] = mini(int(p._stat["lowest_pct"]), int(frac * 100.0))
		p._stat["coin_end"] = int(info.get("coin", 0))
		p._stat["level_end"] = maxi(int(p._stat["level_end"]), int(info.get("level", 0)))
		if not p._shell.in_trial and c._world_info.get("descent", PackedFloat32Array()).size() < 19:
			p._stat["field_max"] = maxi(int(p._stat["field_max"]), int(c._world_info.get("field", -1)))
			var hs: Vector2 = _site(1)
			if hs.x >= 0.0:
				p._stat["heart_px_min"] = mini(int(p._stat["heart_px_min"]), int(at.distance_to(hs)))
		if not alive:
			stat_add("secs_down", dt)
		if frac < 0.35 and alive:
			stat_add("secs_low", dt)
		if was and not alive:
			stat_add("downs", 1)
			p._row("down", {"x": int(at.x), "y": int(at.y), "near": _near_kinds(160.0), "allies_up": _allies_up()})
			p._shot("down_%s" % p._name)
		elif not was and alive:
			p._row("up", {"x": int(at.x), "y": int(at.y)})
		var tk: int = c.link.confirmed_tick()
		if tk != tick:
			tick = tk
			_events()
			_see_warnings()
		_world_news()
		if not alive:
			p._release_all()
			due.clear()
			held.clear()
			haven = false
			stone_t = -1.0
			return
		if t - think_t >= THINK_EVERY:
			think_t = t + p._rng.randf_range(-0.04, 0.04)
			_see()
			_decide(info, t)
			if p._director:
				_direct(t)
		_hands(t)

	## The red flash of a hit on a hero she sees: who is taking hits now (a player reads it as health going).
	func _see() -> void:
		allies.clear()
		var buf: PackedFloat32Array = c.link.player_buffer()
		var t: float = now()
		var lead_found: bool = false
		for i in range(0, buf.size() - 15, 16):
			var pos := Vector2(buf[i + 3], buf[i + 7])
			var flags: int = int(roundf(buf[i + 10] * 1024.0))
			var frame: int = int(buf[i + 14]) % 128
			var cls: int = frame / HERO_RACES
			var a: Dictionary = {"at": pos, "cls": cls, "hurt": (flags & 256) != 0, "dead": (flags & 512) != 0}
			var key: String = "%d" % cls
			if bool(a["hurt"]):
				hits[key] = t
			a["hit_t"] = float(hits.get(key, -100.0))
			allies.append(a)
			if cls == p._lead_cls and not p._lead and (not lead_found or pos.distance_to(at) < lead_at.distance_to(at)):
				if lead_at.x >= 0.0 and pos.distance_to(lead_at) > 4.0:
					lead_dir = (pos - lead_at).normalized()
				lead_at = pos
				lead_seen_t = t
				lead_found = true
		foes.clear()
		var mb: PackedFloat32Array = c.link.monster_buffer()
		for i in range(0, mb.size() - 15, 16):
			var m := Vector2(mb[i + 3], mb[i + 7])
			if m.distance_to(at) < 700.0:
				foes.append({"at": m, "kind": int(mb[i + 14]) % 128, "big": absf(mb[i]) > 1.05})

	## The map's closed ground for her routes (built once a field).
	func _nav_build() -> void:
		var tex: Array = c.link.terrain_textures()
		if tex.is_empty():
			return
		var rgba: PackedByteArray = tex[0]
		if rgba.size() < TERRAIN_CELLS * TERRAIN_CELLS * 4:
			return
		grid = AStarGrid2D.new()
		grid.region = Rect2i(0, 0, NAV_N, NAV_N)
		grid.cell_size = Vector2.ONE * side / NAV_N
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.update()
		var k: int = TERRAIN_CELLS / NAV_N
		for y in TERRAIN_CELLS:
			for x in TERRAIN_CELLS:
				var i: int = (y * TERRAIN_CELLS + x) * 4
				if rgba[i] > 127 or rgba[i + 1] > 127:
					grid.set_point_solid(Vector2i(x / k, y / k))

	func _cell(pt: Vector2) -> Vector2i:
		return Vector2i(clampi(int(pt.x / side * NAV_N), 0, NAV_N - 1), clampi(int(pt.y / side * NAV_N), 0, NAV_N - 1))

	## Where to step next on the way to `to`: straight when near or with no map, else the next point of her route.
	func _route(to: Vector2, t: float) -> Vector2:
		if grid == null or to.distance_to(at) < ROUTE_FROM_PX:
			return to
		if path.is_empty() or to.distance_to(path_goal) > 150.0 or t - path_t > REPATH_S:
			path_goal = to
			path_t = t
			path = PackedVector2Array()
			var ids: Array[Vector2i] = grid.get_id_path(_cell(at), _cell(to), true)
			var half: Vector2 = grid.cell_size * 0.5
			for id in ids:
				path.append(Vector2(id) * grid.cell_size + half)
		while path.size() > 1 and path[0].distance_to(at) < 40.0:
			path.remove_at(0)
		if path.is_empty():
			return to
		# A little ahead on the route, so she cuts its corners as a person does.
		var i: int = mini(2, path.size() - 1)
		return path[i] if path[i].distance_to(at) < 260.0 else path[0]

	## A spot out past every neutral ring (pushed straight out from the zone's centre).
	func _out_of_ring(pt: Vector2) -> Vector2:
		var q: PackedFloat32Array = c._world_info.get("quiet", PackedFloat32Array())
		for i in range(0, q.size() - 3, 4):
			var z := Vector2(q[i], q[i + 1])
			var r: float = q[i + 2] + RING_PX
			if pt.distance_to(z) < r:
				var d: Vector2 = (pt - z).normalized() if pt.distance_to(z) > 1.0 else Vector2.UP
				return z + d * r
		return pt

	func _crowd(pt: Vector2, r: float) -> int:
		var n: int = 0
		for f in foes:
			if (f["at"] as Vector2).distance_to(pt) < r:
				n += 1
		return n

	func _allies_up() -> int:
		var n: int = 0
		for a in allies:
			if not bool(a["dead"]):
				n += 1
		return n

	func _near_kinds(r: float) -> Dictionary:
		var d: Dictionary = {}
		for f in foes:
			if (f["at"] as Vector2).distance_to(at) < r:
				var n: String = _kind_name(int(f["kind"]))
				d[n] = int(d.get(n, 0)) + 1
		return d

	func _kind_name(k: int) -> String:
		var n: String = Bestiary.name_of(k)
		return n if not n.is_empty() else "kind %d" % k

	## Who hurt her: a warning that just landed on her, else the nearest monster in reach of a blow.
	func _blame(dmg: int) -> void:
		var by: String = ""
		for w in warn:
			if int(w["left"]) <= 2 and _threat(w, 1.0):
				# A boss's ring and a monster's shot carry no caster kind (the boss is on the HUD; a shot's thrower is
				# often off screen).
				if w.has("shot") or w.has("circle") or not w.has("kind"):
					by = "a monster's bolt" if w.has("shot") else ("a thrown or bursting circle" if w.has("circle") else "the boss's blow")
				else:
					by = "%s (%s)" % [_kind_name(int(w.get("kind", -1))), _stage_name(int(w["stage"]))]
		if by.is_empty():
			var best: float = 90.0
			for f in foes:
				var d: float = (f["at"] as Vector2).distance_to(at)
				if d < best:
					best = d
					by = _kind_name(int(f["kind"]))
		if by.is_empty():
			by = "unseen (a missile or off screen)"
		var hb: Dictionary = p._stat["hit_by"]
		hb[by] = int(hb.get(by, 0)) + dmg

	func _stage_name(s: int) -> String:
		if s in [1, 2]:
			return "acid"
		if s in [3, 4, 7]:
			return "bolt"
		if s in [5, 6]:
			return "rune"
		if s in [8, 9, 10]:
			return "arrows"
		if s in [11, 12]:
			return "axe"
		if s in [13, 14, 15]:
			return "bomb"
		if s == 16:
			return "wisps"
		if s in [17, 18, 19]:
			return "ground fire"
		if s in [20, 21]:
			return "bone shards"
		if s >= 22:
			return "poison bolt"
		return "spell %d" % s

	func _events() -> void:
		var ev: PackedInt32Array = c.link.event_rows()
		var me: int = c.link.hero_id()
		for i in range(0, ev.size() - 7, 8):
			var rank: int = ev[i]
			if rank == 10 and ev[i + 7] == 1:
				stat_add("kills", 1)
			elif rank == 6:
				if ev[i + 1] == me:
					stat_add("raised_by_ally", 1)
					p._row("raised", {"by": ev[i + 2]})
				elif ev[i + 2] == me:
					stat_add("raises_given", 1)
					p._row("raise_given", {"who": ev[i + 1]})
			elif rank == 4 and ev[i + 1] == me:
				stat_add("potions", 1)
			elif rank == 7 and ev[i + 1] == me:
				stat_add("falls", 1)
				p._fell_this_outing = true
				p._row("fallen", {"coin": ev[i + 2], "xp": ev[i + 3]})
			elif rank == 8 and ev[i + 1] == me:
				stat_add("banks", 1)
				stat_add("coin_banked", ev[i + 2])
				p._row("banked", {"coin": ev[i + 2], "waystone": ev[i + 3], "xp": ev[i + 4]})
			elif rank == 0 and ev[i + 1] == me:
				p._row("blessed", {"shrine": ev[i + 2]})
			elif rank == FieldDescent.EV_DESCENT:
				p._row("descent", {"state": ev[i + 2], "floor": ev[i + 3], "n": ev[i + 4], "mine": ev[i + 1] == me})
				p._stat["floor_max"] = maxi(int(p._stat["floor_max"]), ev[i + 3])
				if ev[i + 2] == FieldDescent.CLEARED:
					stat_add("floors_cleared", 1)
			elif rank == FieldLantern.EV_LANTERN:
				p._row("lantern", {"state": ev[i + 2], "hp": ev[i + 3], "wave": ev[i + 4]})
				if ev[i + 2] == FieldLantern.HELD:
					stat_add("lanterns_held", 1)
				elif ev[i + 2] == FieldLantern.LOST:
					stat_add("lanterns_lost", 1)
		var dr: PackedInt32Array = c.link.damage_rows()
		for i in range(0, dr.size() - 3, 4):
			stat_add("damage_seen", dr[i + 2])

	## The warnings drawn this tick: a strike's shape, where it lands and the ticks before it does.
	func _see_warnings() -> void:
		warn.clear()
		var fx: PackedFloat32Array = c.link.fx_rows()
		for i in range(0, fx.size() - 7, 8):
			if int(fx[i]) != 10:
				continue
			var code: int = int(fx[i + 3])
			var stage: int = code % 32
			if not (stage in POINT_STAGES or stage in LINE_STAGES):
				continue
			warn.append({"from": Vector2(fx[i + 1], fx[i + 2]), "to": Vector2(fx[i + 6], fx[i + 7]), "stage": stage, "kind": code / 32, "left": int(fx[i + 4])})
		# Monster shots (fx SHOT): a bolt flying at her (a line along its next second) or a circle about to strike.
		for i in range(0, fx.size() - 7, 8):
			if int(fx[i]) != 7:
				continue
			var sp := Vector2(fx[i + 1], fx[i + 2])
			if sp.distance_to(at) > 400.0:
				continue
			if fx[i + 3] > 0.0:
				warn.append({"from": sp, "to": sp, "stage": BOSS_STAGE, "r": fx[i + 3], "left": int(fx[i + 4]), "id": "c%d:%d" % [int(sp.x / 16.0), int(sp.y / 16.0)], "circle": true})
			else:
				var v := Vector2(fx[i + 5], fx[i + 6])
				if v.length() < 0.5 or v.dot(at - sp) <= 0.0:
					continue
				var tip: Vector2 = sp + v * SHOT_LOOK_TICKS
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(at, sp, tip)
				if at.distance_to(q) < SHOT_LINE_PX:
					warn.append({"from": sp, "to": sp + v * SHOT_LOOK_TICKS / 1.4, "stage": LINE_STAGES[0], "left": int(sp.distance_to(at) / v.length()), "id": "b%d" % int(rad_to_deg(v.angle()) / 10.0), "shot": true})
		# A boss's strike winding up (FieldFx.FX_BOSS): the ring it will strike, drawn at its reach.
		for i in range(0, fx.size() - 7, 8):
			if int(fx[i]) != FieldFx.FX_BOSS or fx[i + 4] >= fx[i + 5]:
				continue
			var bp := Vector2(fx[i + 1], fx[i + 2])
			var shape: int = FieldFx.boss_shape(fx, i)
			if shape == FieldFx.BOSS_SWEEP or shape == FieldFx.BOSS_LANES:
				# A beam or a charge's lane: a line to step off sideways, as a monster's aimed line.
				var tip: Vector2 = bp + Vector2.from_angle(deg_to_rad(fx[i + 7])) * fx[i + 6] / 1.4
				warn.append({"from": bp, "to": tip, "stage": LINE_STAGES[0], "left": int(fx[i + 5] - fx[i + 4])})
			elif shape != FieldFx.BOSS_WALL:
				warn.append({"from": bp, "to": bp, "stage": BOSS_STAGE, "r": fx[i + 6], "left": int(fx[i + 5] - fx[i + 4])})

	func _threat(w: Dictionary, grow: float) -> bool:
		var to: Vector2 = w["to"]
		if w.has("r"):
			return at.distance_to(to) < float(w["r"]) + BOSS_MARGIN_PX * grow
		if int(w["stage"]) in POINT_STAGES:
			return at.distance_to(to) < DODGE_POINT_PX * grow
		var a: Vector2 = w["from"]
		var b: Vector2 = a + (to - a) * 1.4
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(at, a, b)
		return at.distance_to(q) < DODGE_LINE_PX * grow

	## The field's news a player reads on the HUD: the Blood Moon and a boss's rising.
	func _world_news() -> void:
		var w: Dictionary = c._world_info
		if not moon_told and float(w.get("moon", 0.0)) > 0.0:
			moon_told = true
			p._row("blood_moon", {"secs": float(w.get("moon", 0.0))})
		var bd: Variant = w.get("boss", null)
		if not boss_told and bd is Dictionary and not (bd as Dictionary).is_empty():
			boss_told = true
			p._row("boss", {"name": String((bd as Dictionary).get("name", ""))})
		boss_up = bd is Dictionary and not (bd as Dictionary).is_empty()
		# Its bar on the HUD, read every 15 s (how fast she wears it down).
		if boss_up and Time.get_ticks_msec() / 1000.0 - boss_read_t > 15.0:
			boss_read_t = Time.get_ticks_msec() / 1000.0
			var bdd: Dictionary = bd
			p._row("boss_hp", {"pct": int(100.0 * float(bdd.get("health", 0)) / maxf(float(bdd.get("max_health", 1)), 1.0))})

	# ---- deciding

	func _decide(info: Dictionary, t: float) -> void:
		var move: Vector2 = Vector2.ZERO
		var keys: Dictionary = {}
		extra.clear()
		var near_n: int = 0
		var close_n: int = 0
		var nearest: Vector2 = Vector2(-1, -1)
		var nd: float = INF
		for f in foes:
			var d: float = (f["at"] as Vector2).distance_to(at)
			if d < nd:
				nd = d
				nearest = f["at"]
			if d < 200.0:
				near_n += 1
			if d < 80.0:
				close_n += 1
		group_raise_ready = false
		var sk0: PackedInt32Array = info.get("skills", PackedInt32Array())
		for slot in 3:
			if sk0.size() > slot * 4 + 1 and sk0[slot * 4] >= 0 and sk0[slot * 4 + 1] == 0 and String(RealmLink.skill_info(sk0[slot * 4]).get("name", "")) == "SANCTUARY":
				group_raise_ready = true
		if t - pos_t >= 3.0:
			pos_t = t
			p._row("pos", {"x": int(at.x), "y": int(at.y), "hp": int(frac * 100.0), "task": task, "leg": leg, "foes_200": near_n, "foe_d": int(minf(nd, 9999.0)), "seen": allies.size(), "why": why, "dodging": t < dodge_until, "move": [want_move.x, want_move.y]})
		var fighting: bool = nd < REACH_OF[p._cls] + 120.0
		if fighting:
			if fight_t < 0.0:
				fight_t = t
			stat_add("secs_fighting", THINK_EVERY)
		else:
			fight_t = -1.0
		# 1. A warning she has seen long enough to react to: out of it, sideways.
		var threat: Dictionary = {}
		for w in warn:
			if _threat(w, 1.0):
				var id: String = String(w["id"]) if w.has("id") else "%d:%d:%d" % [int(w["stage"]), int((w["to"] as Vector2).x), int((w["to"] as Vector2).y)]
				if not warn_seen.has(id):
					warn_seen[id] = t
					if p._rng.randf() < MISS_WARNING:
						warn_seen[id] = INF
						stat_add("missed_warnings", 1)
				if t - float(warn_seen[id]) >= 0.0:
					threat = w
		if warn_seen.size() > 200:
			warn_seen.clear()
		if not threat.is_empty() and t > dodge_until:
			var to: Vector2 = threat["to"]
			if threat.has("r"):
				# Out of a boss's ring: straight away from its middle, for as long as the way out takes.
				dodge_dir = (at - to).normalized() if at.distance_to(to) > 2.0 else Vector2.from_angle(p._rng.randf() * TAU)
				dodge_until = t + maxf(float(threat["r"]) + BOSS_MARGIN_PX - at.distance_to(to), 0.0) / WALK_PX_S - DODGE_S
			elif int(threat["stage"]) in POINT_STAGES:
				dodge_dir = (at - to).normalized() if at.distance_to(to) > 2.0 else Vector2.from_angle(p._rng.randf() * TAU)
			else:
				var line: Vector2 = (to - (threat["from"] as Vector2)).normalized()
				var side_n: Vector2 = Vector2(-line.y, line.x)
				dodge_dir = side_n if side_n.dot(at - to) >= 0.0 else -side_n
			dodge_until = maxf(dodge_until, t) + DODGE_S
			stat_add("dodges", 1)
			if threat.has("shot") or threat.has("circle"):
				stat_add("shots_dodged", 1)
		# 2. Where her role puts her.
		near_now = near_n
		var target: Vector2 = _role_goal(t, nearest, nd)
		if t < dodge_until:
			move = dodge_dir
		elif target.x >= 0.0 and target.distance_to(at) > 14.0:
			move = _route(target, t) - at
		# Kiting: hurt with a monster on her, she backs off toward the party.
		if frac < 0.4 and close_n > 0 and t >= dodge_until and (p._role != "tank" or (_alone() and not haven)):
			if not kiting:
				kiting = true
				stat_add("kites", 1)
			var away: Vector2 = Vector2.ZERO
			for f in foes:
				var d2: float = (f["at"] as Vector2).distance_to(at)
				if d2 < 140.0:
					away += (at - (f["at"] as Vector2)) / maxf(d2, 8.0)
			var home: Vector2 = _party_middle()
			move = away.normalized() * 1.0 + ((home - at).normalized() * 0.6 if home.x >= 0.0 else Vector2.ZERO)
		else:
			kiting = false
		# Never south through the gate by mistake (a step through it ends the outing).
		var g: Vector2 = _site(0)
		if g.x >= 0.0 and at.distance_to(g) < 220.0:
			move.y = minf(move.y, -0.3)
		want_move = _heading(move)
		# 3. Skills by role, a potion when low.
		_skills(info, keys, nd, near_n, close_n)
		if frac < (SOLO_POTION_UNDER if _alone() else 0.4) and t - potion_t > 4.0:
			var belt: PackedInt32Array = info.get("belt", PackedInt32Array())
			for slot in 3:
				if belt.size() > slot * 3 + 2 and belt[slot * 3] >= 0 and belt[slot * 3 + 1] > 0 and belt[slot * 3 + 2] == 0:
					potion_t = t
					keys["potion%d" % (slot + 1)] = "tap"
					break
		keys.merge(extra)
		want_keys = keys
		due.append({"at": t + p._rng.randf_range(REACT_MIN, REACT_MAX), "move": want_move, "keys": keys})

	## 8-way keys for a heading, with a slip now and then (a hand on a keyboard).
	func _heading(v: Vector2) -> Vector2i:
		if v.length() < 0.01:
			return Vector2i.ZERO
		var a: float = v.angle()
		if p._rng.randf() < SLIP:
			a += PI / 4.0 * (1.0 if p._rng.randf() < 0.5 else -1.0)
		var o: int = int(roundf(a / (PI / 4.0))) % 8
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
		return dirs[(o + 8) % 8]

	func _party_middle() -> Vector2:
		var s: Vector2 = Vector2.ZERO
		var n: int = 0
		for a in allies:
			if not bool(a["dead"]) and (a["at"] as Vector2).distance_to(at) < 600.0:
				s += a["at"]
				n += 1
		return s / n if n > 0 else Vector2(-1, -1)

	## A downed ally she should go to: the nearest within RAISE_GO_PX, unless the healer is closer to her already.
	func _downed() -> Vector2:
		var best: Vector2 = Vector2(-1, -1)
		for a in allies:
			if bool(a["dead"]) and (a["at"] as Vector2).distance_to(at) < RAISE_GO_PX and _crowd(a["at"], 120.0) <= RAISE_CROWD_MAX:
				if best.x < 0.0 or (a["at"] as Vector2).distance_to(at) < best.distance_to(at):
					best = a["at"]
		return best

	func _role_goal(t: float, nearest: Vector2, nd: float) -> Vector2:
		# Anyone: a friend down nearby is raised. The tank goes while he is well (his pack follows him, and monsters
		# leave the downed alone), else only when nothing is on him.
		var down: Vector2 = _downed()
		if down.x >= 0.0 and (p._role != "tank" or nd > 90.0 or frac >= TANK_RAISE_HP):
			if task != "raise":
				task = "raise"
				p._row("going_to_raise", {"x": int(down.x), "y": int(down.y), "role": p._role})
			return down if down.distance_to(at) > RAISE_PX * 0.5 else at
		if task == "raise":
			task = "delve"
		if p._role == "healer" and group_raise_ready:
			for a in allies:
				var da: Vector2 = a["at"]
				if bool(a["dead"]) and da.distance_to(at) < RAISE_GO_PX:
					# In SANCTUARY's reach of her, from the side the party stands on.
					return da + (at - da).normalized() * 150.0 if da.distance_to(at) > 170.0 else at
		if p._lead or p._mode == "trial":
			return _lead_goal(t, nearest, nd)
		# The leader as she sees him; out of sight, where she saw him last; else where the party said it goes.
		var anchor: Vector2 = lead_at if t - lead_seen_t < 6.0 else Vector2(-1, -1)
		if anchor.x < 0.0 and lead_at.x >= 0.0 and t - lead_seen_t < 40.0 and lead_at.distance_to(at) > 150.0:
			anchor = lead_at
		if anchor.x < 0.0:
			anchor = _plan_goal()
		match p._role:
			"healer":
				# The ally taking the most hits (the latest red flash), else the leader; behind them, in reach.
				var worst: Dictionary = {}
				for a in allies:
					if not bool(a["dead"]) and t - float(a["hit_t"]) < HIT_MEMORY_S and (worst.is_empty() or float(a["hit_t"]) > float(worst["hit_t"])):
						worst = a
				var on: Vector2 = worst["at"] if not worst.is_empty() else anchor
				if anchor.distance_to(at) > REGROUP_PX * 0.8 and worst.is_empty():
					return anchor
				var back: Vector2 = (on - nearest).normalized() if nearest.x >= 0.0 else -lead_dir
				var spot: Vector2 = _out_of_ring(on + back * 70.0)
				if spot.distance_to(at) < 40.0 and on.distance_to(at) < HEAL_REACH_PX:
					return at
				return spot
			"damage":
				# Behind the leader, toward what he fights, at her reach from it: she shoots what he shoots.
				var tgt: Vector2 = _lead_target(anchor)
				var slot: float = 1.0 if p._cls == 2 else -1.0
				if tgt.x >= 0.0:
					var dir: Vector2 = (anchor - tgt).normalized() if anchor.distance_to(tgt) > 4.0 else Vector2.DOWN
					var spot2: Vector2 = tgt + dir.rotated(slot * 0.5) * REACH_OF[p._cls] * 0.6
					if nd < 70.0:
						spot2 = at + (at - nearest).normalized() * 80.0
					spot2 = _out_of_ring(spot2)
					return spot2 if spot2.distance_to(at) > 24.0 else at
				var off: Vector2 = -lead_dir * FOLLOW_PX + Vector2(-lead_dir.y, lead_dir.x) * 60.0 * slot
				var fs: Vector2 = _out_of_ring(anchor + off) if nearest.x >= 0.0 and nd < 400.0 else anchor + off
				# Far behind him: straight to him (the way he walked is the clear one).
				if anchor.distance_to(at) > REGROUP_PX * 0.8:
					return anchor
				return fs if fs.distance_to(at) > 30.0 else at
			_:
				# A second tank: beside the leader, into what he fights.
				var tg: Vector2 = _lead_target(anchor)
				if tg.x >= 0.0:
					return _out_of_ring(tg)
				return anchor + Vector2(-lead_dir.y, lead_dir.x) * 70.0
		return anchor

	## What the leader fights: the thickest knot of monsters within his reach of him.
	func _lead_target(anchor: Vector2) -> Vector2:
		var best: Vector2 = Vector2(-1, -1)
		var best_n: int = 0
		for f in foes:
			var m: Vector2 = f["at"]
			if m.distance_to(anchor) > 260.0:
				continue
			var n: int = 0
			for g in foes:
				if (g["at"] as Vector2).distance_to(m) < 90.0:
					n += 3 if bool(g["big"]) else 1
			if n > best_n:
				best_n = n
				best = m
		return best

	## The leader: the delve's next zone; on the way a pack, a cursed chest, a rare or the curse shrine; he waits
	## (and waves: the regroup call) when one of his party is far behind.
	func _lead_goal(t: float, nearest: Vector2, nd: float) -> Vector2:
		if p._mode == "descent":
			var dg: Vector2 = _descent_goal(t)
			if dg.x >= 0.0:
				why = "D1"
				return dg
		# THE CLASS TRIAL is won by killing its warden, and it walks to her at half her pace: once it is up she
		# turns and fights it (at her reach from the biggest foe she sees), instead of walking on and outpacing it.
		if (p._mode == "trial" or p._mode == "descent") and boss_up:
			var big: Vector2 = Vector2(-1, -1)
			# The boss where its bar says it is (the HUD's boss row); else the nearest big figure.
			var bd: Variant = c._world_info.get("boss", null)
			if bd is Dictionary and (bd as Dictionary).has("x"):
				big = Vector2(float((bd as Dictionary)["x"]), float((bd as Dictionary)["y"]))
				if big.distance_to(at) > 900.0:
					big = Vector2(-1, -1)
			for f in foes:
				if big.x < 0.0 and bool(f["big"]):
					big = f["at"]
				elif bool(f["big"]) and big.distance_to(at) > 900.0 and (f["at"] as Vector2).distance_to(at) < big.distance_to(at):
					big = f["at"]
			why = "T1"
			if big.x < 0.0:
				return at
			# Alone and hurt: off the boss (out past its blows) until a draught or her regeneration has her back
			# over 60%; she fights what follows her there. Nobody would raise her at its feet.
			if _alone() and (frac < 0.45 or (backing_off and frac < 0.6)):
				if not backing_off:
					backing_off = true
					p._row("boss_back_off", {"hp": int(frac * 100.0)})
				why = "T2"
				return big + (at - big).normalized() * BOSS_BACK_PX if at.distance_to(big) > 2.0 else at + Vector2(BOSS_BACK_PX, 0)
			backing_off = false
			var reach: float = REACH_OF[p._cls]
			return big + (at - big).normalized() * maxf(reach * 0.8, 30.0)
		if _alone() and p._mode == "solo":
			var sg: Vector2 = _solo_goal(t, nd)
			if sg.x >= 0.0:
				return sg
		var far: bool = false
		var n_seen: int = 0
		for a in allies:
			if (a["at"] as Vector2).distance_to(at) < 900.0:
				n_seen += 1
				if (a["at"] as Vector2).distance_to(at) > REGROUP_PX and not bool(a["dead"]):
					far = true
		var party_n: int = p._party_names.size()
		if p._mode != "trial" and party_n > 0 and n_seen < party_n:
			far = true
		# A wait is at most REGROUP_WAIT_S, then he leads on (they catch up behind him).
		if far and t - regroup_t > REGROUP_WAIT_S and t - regroup_t < REGROUP_WAIT_S + 12.0:
			far = false
		if far and nd > 120.0:
			if t - regroup_t > REGROUP_WAIT_S + 12.0:
				regroup_t = t
				stat_add("regroups_called", 1)
				extra["emote"] = EMOTE_KEYS[p._rng.randi_range(0, EMOTE_KEYS.size() - 1)]
				p._row("regroup", {"seen": n_seen})
			# He stands and waits where he is (walking back to them would undo the way he made).
			why = "L1"
			return at
		# Hurt: back to the healer and the others, with the pack behind him (they fight it there).
		if frac < 0.45 and p._mode != "trial":
			var mid0: Vector2 = _party_middle()
			if mid0.x >= 0.0 and mid0.distance_to(at) > 50.0:
				why = "L2"
				return mid0
		var lg0: Vector2 = _lantern_goal(nearest)
		if lg0.x >= 0.0:
			why = "L8"
			return lg0
		# A thick pack on him: he stands and fights it a few seconds (his party catches up and shoots it), then pushes
		# on; his weapon strikes as he walks, so the delve itself clears the way.
		if near_now >= HOLD_N and frac > 0.5 and t - hold_from > HOLD_S + HOLD_GAP_S:
			hold_from = t
			p._row("hold", {"foes_200": near_now})
		if t - hold_from < HOLD_S and nearest.x >= 0.0:
			var tg: Vector2 = _lead_target(at)
			why = "L3"
			return _out_of_ring(tg if tg.x >= 0.0 else nearest)
		if frac < 0.3:
			var mid2: Vector2 = _party_middle()
			if mid2.x >= 0.0:
				why = "L4"
				return mid2
		# Something worth a detour, once the party is together and well (the shrine plan: at once).
		if task == "delve" and p._plan == "shrine" and int(p._stat["shrines"]) == 0:
			_pick_task(t, true)
		if task == "delve" and frac > 0.75 and t - task_t > 20.0:
			_pick_task(t)
		if task != "delve":
			var tg2: Vector2 = _task_goal(t)
			if tg2.x >= 0.0:
				why = "L5"
				return tg2
		var lg: Vector2 = _leg_goal()
		if lg.x >= 0.0:
			why = "L6"
			return lg
		if goal.x < 0.0 or at.distance_to(goal) < 64.0 or t - leg_t > 40.0:
			leg_t = t
			goal = (at + Vector2.from_angle(p._rng.randf() * TAU) * p._rng.randf_range(500.0, 1200.0)).clamp(Vector2.ONE * side * 0.08, Vector2.ONE * side * 0.92)
		why = "L7"
		return goal

	## THE DESCENT (`descent` in the world's state, as her HUD shows it): in a field, the crypt stair and its key; in the
	## vault while a floor rests, a blessing stone (the first she has not taken), then THE WAY UP and its key once
	## --floors are cleared, else the heart. (-1, -1): nothing of it to do (fight on).
	var _descent_tap_t: float = -10.0
	const DESCENT_STRAY_PX: float = 450.0
	func _descent_goal(t: float) -> Vector2:
		var d: PackedFloat32Array = c._world_info.get("descent", PackedFloat32Array())
		if d.size() >= 3 and int(d[0]) == 0:
			var st := Vector2(d[1], d[2])
			if at.distance_to(st) < FieldDescent.STAIR_PX * 0.6 and t - _descent_tap_t > 1.5:
				_descent_tap_t = t
				extra["interact"] = "tap"
				p._row("stair", {"x": int(st.x), "y": int(st.y)})
			return st
		if d.size() < 19:
			return Vector2(-1, -1)
		# A floor's fight: she fights as she would anywhere (holds, kites), but never strays far from the heart (the
		# stones and the way up stand round it; the arena's far corners are where a lone hero is cornered).
		if int(d[2]) == FieldDescent.PH_FIGHT:
			var heart := Vector2(d[12], d[13]) + Vector2(0, 230)
			if heart.distance_to(at) > DESCENT_STRAY_PX:
				return heart
			return Vector2(-1, -1)
		if int(d[2]) != FieldDescent.PH_REST:
			return Vector2(-1, -1)
		var me: int = c.link.hero_id()
		if me >= 0 and me < 24 and (int(d[9]) >> me) & 1 == 0:
			return Vector2(d[10 + 2 * (me % 3)], d[11 + 2 * (me % 3)])
		if int(d[5]) >= p._floors:
			var up := Vector2(d[16], d[17])
			if at.distance_to(up) < FieldDescent.WAY_UP_PX * 0.6 and t - _descent_tap_t > 1.5:
				_descent_tap_t = t
				extra["interact"] = "tap"
				p._row("way_up", {"cleared": int(d[5]), "hoard": int(d[4])})
			return up
		return Vector2(d[12], d[13]) + Vector2(0, 60)

	## THE BESET LANTERN (its row in the world's state, as her map and HUD show it): set down, its foot, to light it;
	## lit, the foe nearest the flame when one is close to it, else a step from the flame. (-1, -1): none near.
	func _lantern_goal(nearest: Vector2) -> Vector2:
		var l: PackedFloat32Array = c._world_info.get("lantern", PackedFloat32Array())
		if l.size() < 11 or int(l[2]) == 0:
			return Vector2(-1, -1)
		var spot := Vector2(l[0], l[1])
		if spot.distance_to(at) > LANTERN_GO_PX:
			return Vector2(-1, -1)
		if int(l[2]) != 2:
			return spot
		var best: Vector2 = Vector2(-1, -1)
		for f in foes:
			var fa: Vector2 = f["at"]
			if fa.distance_to(spot) < LANTERN_GUARD_PX and (best.x < 0.0 or fa.distance_to(spot) < best.distance_to(spot)):
				best = fa
		if best.x >= 0.0:
			return best
		return spot + Vector2(24, 0) if nearest.x < 0.0 or nearest.distance_to(spot) > LANTERN_GUARD_PX * 2.0 else spot + (nearest - spot).normalized() * 30.0

	## Where the party said it goes (the friends know the plan): the nearest ready curse shrine on the shrine plan,
	## else the delve's next zone.
	func _plan_goal() -> Vector2:
		if p._plan == "shrine":
			var cu: PackedFloat32Array = c._world_info.get("curses", PackedFloat32Array())
			var best: Vector2 = Vector2(-1, -1)
			for i in range(0, cu.size() - 4, 5):
				var s := Vector2(cu[i], cu[i + 1])
				if int(cu[i + 2]) != 2 and (best.x < 0.0 or s.distance_to(at) < best.distance_to(at)):
					best = s
			if best.x >= 0.0:
				return best + Vector2(0, 60)
		return _leg_goal()

	func _pick_task(t: float, shrine_only: bool = false) -> void:
		var w: Dictionary = c._world_info
		task_t = t
		if _alone() and not shrine_only and p._mode == "solo" and _pick_solo_task(w):
			return
		var cu: PackedFloat32Array = w.get("curses", PackedFloat32Array())
		var near_s: Vector2 = Vector2(-1, -1)
		for i in range(0, cu.size() - 4, 5):
			var s := Vector2(cu[i], cu[i + 1])
			if int(cu[i + 2]) == 0 and (near_s.x < 0.0 or s.distance_to(at) < near_s.distance_to(at)):
				near_s = s
		if near_s.x >= 0.0 and (near_s.distance_to(at) < 1400.0 or shrine_only) and int(p._stat["shrines"]) == 0:
			task = "shrine"
			task_at = near_s
			shrine_wait_t = -1.0
			p._row("to_shrine", {"x": int(near_s.x), "y": int(near_s.y), "px": int(near_s.distance_to(at))})
			return
		if shrine_only:
			return
		var ch: PackedFloat32Array = w.get("chests", PackedFloat32Array())
		for i in range(0, ch.size() - 3, 4):
			var s2 := Vector2(ch[i], ch[i + 1])
			if int(ch[i + 2]) == 0 and s2.distance_to(at) < 1000.0 and not chests_done.has(s2):
				task = "chest"
				task_at = s2
				p._row("to_chest", {"x": int(s2.x), "y": int(s2.y)})
				return
		var rr: PackedFloat32Array = w.get("rares", PackedFloat32Array())
		for i in range(0, rr.size() - 6, 7):
			var s3 := Vector2(rr[i], rr[i + 1])
			if s3.distance_to(at) < 1100.0 and not rares_done.has(s3.snapped(Vector2(200, 200))):
				task = "rare"
				task_at = s3
				p._row("to_rare", {"x": int(s3.x), "y": int(s3.y), "level": int(rr[i + 6])})
				return

	func _task_goal(t: float) -> Vector2:
		var w: Dictionary = c._world_info
		if t - task_t > (600.0 if task == "shrine" else 150.0):
			p._row("task_gave_up", {"task": task})
			task = "delve"
			return Vector2(-1, -1)
		if task in ["rite", "camp", "node"]:
			return _solo_task_goal(t, w)
		match task:
			"shrine":
				var cu: PackedFloat32Array = w.get("curses", PackedFloat32Array())
				for i in range(0, cu.size() - 4, 5):
					var s := Vector2(cu[i], cu[i + 1])
					if s.distance_to(task_at) > 8.0:
						continue
					if int(cu[i + 2]) != 0:
						# Taken: the party holds the ground round it while the curse runs.
						if int(cu[i + 2]) == 1 and float(cu[i + 3]) > 1.0:
							return s + Vector2(0, 50)
						p._row("shrine_done")
						task = "delve"
						task_t = t
						return Vector2(-1, -1)
					if at.distance_to(s) > 30.0:
						return s
					# At it: waits for the party to come close, then takes the curse (interact).
					if shrine_wait_t < 0.0:
						shrine_wait_t = t
					var close: int = 0
					for a in allies:
						if (a["at"] as Vector2).distance_to(at) < 300.0 and not bool(a["dead"]):
							close += 1
					if int(p._stat["shrines"]) > 0:
						return at
					if close >= mini(p._party_names.size(), 3) or t - shrine_wait_t > 40.0:
						extra["interact"] = "tap"
						stat_add("shrines", 1)
						p._row("shrine_taken", {"party_close": close})
						return at
					return at
				task = "delve"
			"chest":
				var ch: PackedFloat32Array = w.get("chests", PackedFloat32Array())
				for i in range(0, ch.size() - 3, 4):
					var s2 := Vector2(ch[i], ch[i + 1])
					if s2.distance_to(task_at) > 8.0:
						continue
					if int(ch[i + 2]) == 2:
						chests_done.append(task_at)
						stat_add("chests", 1)
						p._row("chest_done")
						task = "delve"
						return Vector2(-1, -1)
					return s2 + Vector2(0, 30) if at.distance_to(s2) > 40.0 else at
				chests_done.append(task_at)
				task = "delve"
			"rare":
				var rr: PackedFloat32Array = w.get("rares", PackedFloat32Array())
				for i in range(0, rr.size() - 6, 7):
					var s3 := Vector2(rr[i], rr[i + 1])
					if s3.distance_to(task_at) < 300.0:
						task_at = s3
						return s3
				rares_done.append(task_at.snapped(Vector2(200, 200)))
				p._row("rare_gone")
				task = "delve"
		return Vector2(-1, -1)

	# ---- the director (--director): the shot's framing, by the zoom keys a player has

	func _direct(t: float) -> void:
		if near_now == 0:
			if calm_since < 0.0:
				calm_since = t
		else:
			calm_since = -1.0
		var w: Dictionary = c._world_info
		var r: PackedFloat32Array = w.get("rite", PackedFloat32Array())
		var l: PackedFloat32Array = w.get("lantern", PackedFloat32Array())
		var event: bool = (r.size() >= 6 and int(r[2]) == 2 and Vector2(r[0], r[1]).distance_to(at) < 500.0) \
			or (l.size() >= 3 and int(l[2]) == 2 and Vector2(l[0], l[1]).distance_to(at) < 500.0)
		var want: int = zoom_key
		if boss_up or event or near_now >= DIRECT_WIDE_N:
			want = KEY_2
		elif calm_since >= 0.0 and t - calm_since > DIRECT_CALM_S:
			want = KEY_1
		if want == zoom_key or t - zoom_t < DIRECT_HOLD_S:
			return
		zoom_key = want
		zoom_t = t
		p._tap(want)
		p._row("frame", {"zoom": 1 if want == KEY_1 else 2, "foes_200": near_now, "boss": boss_up, "event": event})

	# ---- alone (no party): what a careful solo player does besides fighting

	func _alone() -> bool:
		return p._party_names.is_empty() and p._mode != "trial"

	func _potion_ready(info: Dictionary) -> bool:
		var belt: PackedInt32Array = info.get("belt", PackedInt32Array())
		for slot in 3:
			if belt.size() > slot * 3 + 2 and belt[slot * 3] >= 0 and belt[slot * 3 + 1] > 0 and belt[slot * 3 + 2] == 0:
				return true
		return false

	func _nearest_quiet(r: float) -> Vector2:
		var q: PackedFloat32Array = c._world_info.get("quiet", PackedFloat32Array())
		var best: Vector2 = Vector2(-1, -1)
		for i in range(0, q.size() - 3, 4):
			var z := Vector2(q[i], q[i + 1])
			if z.distance_to(at) < r and (best.x < 0.0 or z.distance_to(at) < best.distance_to(at)):
				best = z
		return best

	func _in_quiet() -> bool:
		var q: PackedFloat32Array = c._world_info.get("quiet", PackedFloat32Array())
		for i in range(0, q.size() - 3, 4):
			if Vector2(q[i], q[i + 1]).distance_to(at) < q[i + 2] * 0.7:
				return true
		return false

	## The seven waystones are sites 2 to 8.
	func _nearest_stone() -> Vector2:
		var best: Vector2 = Vector2(-1, -1)
		for i in range(2, 9):
			var w: Vector2 = _site(i)
			if w.x >= 0.0 and (best.x < 0.0 or w.distance_to(at) < best.distance_to(at)):
				best = w
		return best

	## Before the delve: her gravestone, a quiet zone to heal in, the waystone to bank at (and home, to climb).
	func _solo_goal(t: float, nd: float) -> Vector2:
		var info: Dictionary = c._info
		var field: int = int(c._world_info.get("field", -1))
		# Her gravestone in this field: walk to it and hold interact (rules 7: a steady hold takes it back).
		var g: Dictionary = FieldGrave.mine(info, field)
		if not g.is_empty() and bool(g["here"]) and (nd > 90.0 or frac > 0.6):
			var ga: Vector2 = g["at"]
			why = "S1"
			if ga.distance_to(at) < 26.0:
				extra["interact"] = "hold"
				if not task.begins_with("grave"):
					task = "grave"
					p._row("grave_hold", {"coin": int(g["coin"])})
				return at
			return ga
		if task == "grave":
			task = "delve"
			stat_add("graves_taken", 1)
			p._row("grave_taken")
		# Low with nothing to drink: into the nearest quiet zone (monsters stay out) until she is well again.
		if not haven and frac < HAVEN_UNDER and not _potion_ready(info):
			var z0: Vector2 = _nearest_quiet(HAVEN_GO_PX)
			if z0.x >= 0.0:
				haven = true
				stat_add("havens", 1)
				p._row("haven", {"x": int(z0.x), "y": int(z0.y), "hp": int(frac * 100.0)})
		if haven:
			if frac >= HAVEN_LEAVE:
				haven = false
				p._row("haven_out", {"hp": int(frac * 100.0)})
			else:
				var z: Vector2 = _nearest_quiet(HAVEN_GO_PX)
				if z.x >= 0.0:
					why = "S2"
					return z if not _in_quiet() else at
				haven = false
		# Her haul to the nearest waystone once it is worth it (rules 7: banked, it is never lost to a fall).
		var coin: int = int(info.get("coin", 0))
		if (coin >= BANK_COIN or stone_t >= 0.0 or going_home) and t - bank_fail_t > 30.0 and frac > 0.45:
			var w: Vector2 = _nearest_stone()
			if w.x >= 0.0 and w.distance_to(at) < BANK_GO_PX:
				why = "S3"
				if w.distance_to(at) > BANK_STONE_PX:
					return w
				if stone_t < 0.0:
					stone_t = t
					p._row("bank_hold", {"coin": coin})
				if bool(info.get("banked", false)) and not going_home:
					# Banked. Strong enough for the next field: hold on (a second hold walks her home), else on.
					var lv: int = int(info.get("level", 0))
					if field < p._climb and field + 1 < GameNames.FIELD_LEVELS.size() and lv >= GameNames.FIELD_LEVELS[field + 1].x and frac > 0.7:
						going_home = true
						stone_t = t
						p._row("home_to_climb", {"level": lv})
					else:
						stone_t = -1.0
						return Vector2(-1, -1)
				if t - stone_t > 12.0:
					# Hurt keeps pausing the hold: fight on and try later.
					bank_fail_t = t
					stone_t = -1.0
					going_home = false
					p._row("bank_failed")
					return Vector2(-1, -1)
				extra["interact"] = "hold"
				return at
		return Vector2(-1, -1)

	## The rite (it pays every hero in it), a camp to break, a gathering node in a calm spot. True: one is chosen.
	func _pick_solo_task(w: Dictionary) -> bool:
		var r: PackedFloat32Array = w.get("rite", PackedFloat32Array())
		if r.size() >= 6 and int(r[2]) in [1, 2] and Vector2(r[0], r[1]).distance_to(at) < RITE_GO_PX:
			task = "rite"
			task_at = Vector2(r[0], r[1])
			p._row("to_rite", {"x": int(r[0]), "y": int(r[1]), "state": int(r[2])})
			return true
		var cp: PackedFloat32Array = w.get("camps", PackedFloat32Array())
		for i in range(0, cp.size() - 7, 8):
			var ca := Vector2(cp[i], cp[i + 1])
			if int(cp[i + 2]) in [1, 2] and ca.distance_to(at) < CAMP_GO_PX and not camps_done.has(ca) and int(cp[i + 7]) <= int(c._info.get("level", 0)) + 3:
				task = "camp"
				task_at = ca
				p._row("to_camp", {"x": int(ca.x), "y": int(ca.y), "level": int(cp[i + 7])})
				return true
		if near_now == 0:
			var nn: PackedFloat32Array = w.get("nodes", PackedFloat32Array())
			var best: int = -1
			for i in range(0, nn.size() - 10, 11):
				var na := Vector2(nn[i], nn[i + 1])
				if int(nn[i + 3]) == 0 and int(nn[i + 5]) < 0 and na.distance_to(at) < NODE_GO_PX and now() - float(nodes_done.get(i, -1000.0)) > 200.0:
					if best < 0 or na.distance_to(at) < Vector2(nn[best], nn[best + 1]).distance_to(at):
						best = i
			if best >= 0:
				task = "node"
				task_at = Vector2(nn[best], nn[best + 1])
				p._row("to_node", {"x": int(task_at.x), "y": int(task_at.y), "kind": int(nn[best + 2])})
				return true
		return false

	func _solo_task_goal(t: float, w: Dictionary) -> Vector2:
		if t - task_t > (60.0 if task == "node" else 180.0):
			p._row("task_gave_up", {"task": task})
			task = "delve"
			return Vector2(-1, -1)
		match task:
			"rite":
				var r: PackedFloat32Array = w.get("rite", PackedFloat32Array())
				if r.size() < 6 or not int(r[2]) in [1, 2]:
					p._row("rite_over")
					task = "delve"
					return Vector2(-1, -1)
				var ra := Vector2(r[0], r[1])
				if int(r[2]) == 2 and rite_counted.distance_to(ra) > 1.0:
					rite_counted = ra
					stat_add("rites", 1)
					p._row("rite_begun", {"goal": int(r[5])})
				# Inside the circle, on the thickest knot in it (every death inside counts).
				var tg: Vector2 = Vector2(-1, -1)
				var best_n: int = 0
				for f in foes:
					var m: Vector2 = f["at"]
					if m.distance_to(ra) < 260.0:
						var n: int = _crowd(m, 80.0)
						if n > best_n:
							best_n = n
							tg = m
				return tg if tg.x >= 0.0 and frac > 0.4 else ra
			"camp":
				var cp: PackedFloat32Array = w.get("camps", PackedFloat32Array())
				for i in range(0, cp.size() - 7, 8):
					var ca := Vector2(cp[i], cp[i + 1])
					if ca.distance_to(task_at) > 8.0:
						continue
					var st: int = int(cp[i + 2])
					if st == 2 and cp[i + 5] > 0.0:
						return Vector2(cp[i + 3], cp[i + 4]) if frac > 0.4 else Vector2(-1, -1)
					if st == 1:
						return ca
					# Broken (or gone back to waiting): done.
					if not camps_done.has(task_at):
						camps_done.append(task_at)
						stat_add("camps", 1)
						p._row("camp_done", {"state": st})
					task = "delve"
					return Vector2(-1, -1)
				camps_done.append(task_at)
				task = "delve"
			"node":
				var nn: PackedFloat32Array = w.get("nodes", PackedFloat32Array())
				for i in range(0, nn.size() - 10, 11):
					var na := Vector2(nn[i], nn[i + 1])
					if na.distance_to(task_at) > 4.0:
						continue
					var who: int = int(nn[i + 5])
					if int(nn[i + 3]) != 0 or (who >= 0 and who != c.link.hero_id()):
						nodes_done[i] = now()
						if int(nn[i + 3]) != 0 and who < 0:
							stat_add("nodes", 1)
							p._row("node_done")
						task = "delve"
						return Vector2(-1, -1)
					if near_now > 2:
						# Company: fight it off here, then the node (walking on would bring her back to it later).
						var tk: Vector2 = _lead_target(at)
						return tk if tk.x >= 0.0 else at
					if na.distance_to(at) > NODE_PX:
						return na
					extra["interact"] = "hold"
					return at
				task = "delve"
		return Vector2(-1, -1)

	func _site(i: int) -> Vector2:
		var s: PackedFloat32Array = c._world_info.get("sites", PackedFloat32Array())
		return Vector2(s[i * 2], s[i * 2 + 1]) if s.size() > i * 2 + 1 else Vector2(-1, -1)

	func _leg_goal() -> Vector2:
		var q: PackedFloat32Array = c._world_info.get("quiet", PackedFloat32Array())
		var route: Array[Vector3] = []
		for k in range(1, 8):
			for i in range(0, q.size() - 3, 4):
				if int(q[i + 3]) == k:
					route.append(Vector3(q[i], q[i + 1], q[i + 2]))
		if route.is_empty():
			return Vector2(-1, -1)
		leg = clampi(leg, 1, route.size())
		var z: Vector3 = route[leg - 1]
		if at.x >= 0.0 and at.distance_to(Vector2(z.x, z.y)) < z.z * 0.6:
			var legs: Array = p._stat["legs"]
			legs.append({"leg": leg, "inward": inward, "secs": snappedf(now() - leg_t, 0.1), "at_s": snappedf(now() - t_in, 0.1)})
			p._row("leg", {"leg": leg, "secs": snappedf(now() - leg_t, 0.1)})
			leg_t = now()
			if inward and leg >= route.size():
				inward = false
			elif not inward and leg <= 1:
				inward = true
			leg = mini(leg + 1, route.size()) if inward else maxi(leg - 1, 1)
			z = route[leg - 1]
		return Vector2(z.x, z.y)

	## Skills by role (rules 3): what a person of that class would press, given what she sees.
	func _skills(info: Dictionary, keys: Dictionary, nd: float, near_n: int, close_n: int) -> void:
		var sk: PackedInt32Array = info.get("skills", PackedInt32Array())
		var ally_hit: int = 0
		var ally_close: int = 0
		var ally_down_close: bool = false
		var t: float = now()
		for a in allies:
			var d: float = (a["at"] as Vector2).distance_to(at)
			if d < 200.0:
				if bool(a["dead"]):
					ally_down_close = true
				else:
					ally_close += 1
					if t - float(a["hit_t"]) < 1.5:
						ally_hit += 1
		for slot in 3:
			if sk.size() <= slot * 4 + 1 or sk[slot * 4] < 0 or sk[slot * 4 + 1] > 0:
				continue
			var id: int = sk[slot * 4]
			var nm: String = String(RealmLink.skill_info(id).get("name", "skill %d" % id))
			var use: bool = false
			match nm:
				"CHARGE", "TUMBLE":
					use = (near_n >= 3 and nd < 180.0 and p._role == "tank") or (p._role != "tank" and close_n >= 2 and frac < 0.6)
				"PROVOKE", "RAMPART":
					use = near_n >= 4 and (ally_hit > 0 or frac > 0.6)
				"NOVA", "SWEEP", "FROST RING", "HOLY BURST", "HAMMERFALL":
					use = close_n >= 3 or (near_n >= 5 and nd < 120.0)
				"METEOR", "FIRESTORM", "JUDGMENT", "IMPALE", "VOLLEY", "PIN", "SNARE", "SMITE":
					use = near_n >= 3
				"CONSECRATE", "HALLOWED GROUND", "STAKES":
					use = (ally_close >= 1 and (ally_hit >= 1 or frac < 0.7) and near_n >= 2) or near_n >= 5
				"SANCTUARY", "RALLY":
					use = ally_down_close or (ally_hit >= 2) or (frac < 0.45 and ally_close >= 1)
				"AEGIS", "STAND FAST":
					use = ally_hit >= 2 or ally_down_close
				"PENANCE", "REAP", "PLAGUE":
					use = near_n >= 4
				"SECOND WIND":
					use = frac < 0.5
				_:
					use = near_n >= 3
			if not use and _alone():
				use = _alone_skill(nm, nd, near_n, close_n)
			if use:
				keys[["skill1", "skill2", "ult"][slot]] = "tap"
				var su: Dictionary = p._stat["skills"]
				su[nm] = int(su.get(nm, 0)) + 1

	## Alone, nobody else draws the horde or heals her: her defences early, her strikes on smaller packs and the boss.
	func _alone_skill(nm: String, nd: float, near_n: int, close_n: int) -> bool:
		var boss_near: bool = boss_up and nd < 200.0
		match nm:
			"PROVOKE", "RAMPART", "AEGIS", "STAND FAST":
				return (near_n >= 3 and frac < 0.8) or boss_near
			"SANCTUARY", "RALLY", "SECOND WIND", "CONSECRATE", "HALLOWED GROUND":
				return frac < 0.6
			"CHARGE", "TUMBLE":
				return frac > 0.5 and (boss_near or (near_n >= 3 and nd < 160.0))
		return near_n >= 2 or close_n >= 1 or boss_near

	# ---- the hands, a reaction time behind the eyes

	func _hands(t: float) -> void:
		while not due.is_empty() and float(due[0]["at"]) <= t:
			var d: Dictionary = due.pop_front()
			var mv: Vector2i = d["move"]
			_unstick(t, mv)
			if t < detour_until:
				p._steer(int(signf(detour.x)), int(signf(detour.y)))
			else:
				p._steer(mv.x, mv.y)
			var keys: Dictionary = d["keys"]
			for k in held.keys():
				if String(keys.get(k, "")) != "hold":
					p._release(ShellSettings.key(String(k)))
					held.erase(k)
			for k in keys:
				if String(keys[k]) == "hold":
					if not held.has(k):
						held[k] = true
						p._press(ShellSettings.key(String(k)))
				elif k == "emote":
					p._tap(int(keys[k]))
				else:
					p._tap(ShellSettings.key(String(k)))

	func _unstick(t: float, mv: Vector2i) -> void:
		if mv == Vector2i.ZERO or at.distance_to(moved_at) > 8.0:
			moved_at = at
			moved_t = t
		elif t - moved_t > 2.5:
			detour = Vector2.from_angle(p._rng.randf() * TAU)
			detour_until = t + 1.2
			moved_t = t
			p._unsticks += 1
