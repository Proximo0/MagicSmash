extends SceneTree
## The shell against a real realm-gateway: title -> dev login -> new hero (the builder) -> town (walk, chat) -> bank
## deposit -> smith salvage (and upgrade, reroll) -> merchants -> jeweller (socket, combine) -> trainer -> sheet and
## bag -> settings -> a field gate (ticket) -> the field client -> out of the gate -> back in town -> gems, four
## sockets, a PRISMATIC weapon and the stat sheet's four pages (on the test server's cheats). Every click is a
## press of a registered button, as a mouse makes it. Needs a gateway started with --dev-login --dev-grant:
##   godot --path realm/client -s res://tests/shell_test.gd -- --gateway=127.0.0.1:PORT [--shots=DIR]
## With a display (xvfb-run is enough) every screen is saved as a PNG in DIR. Prints one SHELL_TEST line.

var _problems: Array[String] = []
var _checks: int = 0
var _shots_dir: String = ""
var _shots: int = 0
var _done: bool = false
var _shell: Shell = null
var _gateway: String = "127.0.0.1:7700"
## The friends server's invite code (a gateway with --invite-file holding it); empty skips the password sign-in.
var _invite: String = ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv[0] == "gateway" and kv.size() > 1:
			_gateway = kv[1]
		elif kv[0] == "shots" and kv.size() > 1:
			_shots_dir = kv[1]
		elif kv[0] == "invite" and kv.size() > 1:
			_invite = kv[1]
	ShellSettings.persist = false
	# The realm's feat lines (a world push the gateway sends when a rare falls, a rite is won, a camp breaks).
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_RITE, "field": 2, "heroes": 3, "name": "Vesper"}) == "VESPER AND 2 OTHERS WON A RITE IN THE MOON MARSH", "a rite's feat line")
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_LANTERN, "field": 4, "heroes": 1, "name": "Wren"}) == "WREN HELD A LANTERN AGAINST BROTHER MOTH IN THE TOWER", "a lantern's feat line")
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_CAMP, "field": 0, "heroes": 1, "name": "Ash"}) == "ASH BROKE A CAMP IN THE FOOL'S ROAD", "a camp's feat line")
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_RARE, "field": 5, "heroes": 2, "name": "Ro"}) == "RO AND ONE OTHER SLEW A NAMED RARE IN THE WORLD'S EDGE", "a rare's feat line")
	_check(Shell.feat_line({"fkind": WorldWire.FEAT_PRISMATIC, "field": 4, "heroes": 42, "name": "Vesper"}) == "VESPER FOUND A PRISMATIC GILDED STAFF IN THE TOWER", "a prismatic find's line names the item: " + Shell.feat_line({"fkind": WorldWire.FEAT_PRISMATIC, "field": 4, "heroes": 42, "name": "Vesper"}))
	_run()


func _check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_problems.append(what)
		print("  FAILED: ", what)


## False (and the run ends with a FAILED line naming why) when the outing ended by itself: `last_outing.left` is
## 0 gate, 1 waystone, 2 disconnect (the host's 5 s silence timeout), 3 kicked, 4 shutdown, 5 vault, 6 host lost,
## 7 ticket unused; an empty last_outing with the shell back means the gateway link was lost.
## `client` is untyped: a freed node passed to a typed Node argument is a script error that hangs the test (24 Nov, a busy station).
func _field_alive(client: Variant, when: String) -> bool:
	if is_instance_valid(client) and _shell.in_field and _shell.field_client == client:
		return true
	_check(false, "the outing ended by itself %s: last_outing=%s in_field=%s base=%s" % [when, str(_shell.last_outing), str(_shell.in_field), _shell.base_name])
	_finish()
	return false


## A script error inside _run would leave the test hanging until check_client's 480 s timeout: end it sooner.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > 470000 and not _done:
		_check(false, "the shell test ran past 470 s (stuck after an error?)")
		_finish()
	return false


func _finish() -> void:
	if _done:
		return
	_done = true
	var ok: bool = _problems.is_empty()
	print("SHELL_TEST %s checks=%d shots=%d%s" % ["ok" if ok else "FAILED", _checks, _shots, "" if ok else " problems=\"%s\"" % "; ".join(_problems)])
	quit(0 if ok else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 30 s: the gateway answers in milliseconds on an idle PC, but a busy station (ubuntu: three lanes and the playtest
## server on four cores) has taken more than 10 s for a bank deposit, a guild founding, a house rent (24-25 Nov).
## Moves the real mouse (window coordinates, as the OS sends them) over a button of the top screen: true when the
## screen's own input saw it there.
## A point on the great hall's roof (world px): 40 px north of the foot of its front wall.
func hall_roof() -> Vector2:
	for th in Village.data()["things"]:
		if String(th[0]) == "hearth":
			return Vector2(float(th[1]), float(th[2]) - 40.0)
	return Vector2.ZERO


func _mouse_reaches(id: String) -> bool:
	var t: UiScreen = _shell.top()
	for h in t._hits:
		if h["id"] == id:
			var p: Vector2 = root.get_final_transform() * (t.get_global_transform_with_canvas() * (h["rect"] as Rect2).get_center())
			var m := InputEventMouseMotion.new()
			m.position = p
			m.global_position = p
			Input.parse_input_event(m)
			await _frames(3)
			return t.hover_id == id
	return false


func _until(cond: Callable, secs: float = 30.0) -> bool:
	var t0: int = Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > secs * 1000.0:
			return false
		await process_frame
	return true


func _shot(name: String) -> void:
	if _shots_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await _frames(2)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_shots_dir, name])
	_shots += 1


## Presses a button of the top screen by id (waits a few frames for it to be drawn first). `sh` is the shell whose
## screen is pressed (the second player's, for the trade and the post), the main one by default.
func _press(id: String, sh: Shell = null) -> bool:
	var sc: Shell = sh if sh != null else _shell
	# One frame first: a button's enabled state is as of the last draw.
	await process_frame
	for i in 200:
		var t: UiScreen = sc.top()
		if t != null and t.get("busy") == true:
			await process_frame
			continue
		if t != null and t.has_hit(id):
			return t.press(id)
		await process_frame
	var top: UiScreen = sc.top()
	_check(false, "button %s is on the screen %s (top: %s, busy %s, has: %s)" % [id, sc.base_name, top.get_script().get_global_name() if top != null else "none", str(top.get("busy")) if top != null else "-", ",".join(top.hit_ids()) if top != null else ""])
	return false


func _type(board: OuijaBoard, word: String) -> void:
	for c in word:
		await _press("ouija:" + c)
		await process_frame


func _unit() -> void:
	# The social wire (job T1): a talk request is tag 0x40 with hero, channel, name and text; a notice push reads.
	var talk: Array = GwWire.soc_talk(5, GwWire.CHAN_TOWN, "", "hi")
	_check(int(talk[0]) == 0x40 and (talk[1] as PackedByteArray).size() == 8 + 1 + 2 + 0 + 2 + 2, "a talk request is built as the gateway reads it")
	var note: Dictionary = GwWire.decode(GwWire.P_SOCIAL, PackedByteArray([8, 1, 0, 120]))
	_check(int(note["k"]) == 8 and String(note["text"]) == "x", "a notice push is read")
	_check(int(GwWire.decode(GwWire.P_SOCIAL, PackedByteArray([8, 1, 0, 120, 9]))["t"]) == GwWire.R_ERR, "a push with a trailing byte is refused")
	# The wire: a login frame is len, type, tag, then a string.
	var req: Array = GwWire.login_dev("ann")
	var f: PackedByteArray = GwWire.frame(int(req[0]), 7, req[1])
	_check(f.size() == 4 + 5 + 2 + 3 and f.decode_u32(0) == 10 and f[4] == GwWire.T_LOGIN_DEV and f.decode_u32(5) == 7 and f.decode_u16(9) == 3, "a login frame is len, type, tag, string")
	var ok: Dictionary = GwWire.decode(GwWire.R_OK, PackedByteArray())
	_check(int(ok["t"]) == GwWire.R_OK, "an OK reply reads")
	_check(int(GwWire.decode(0x77, PackedByteArray())["t"]) == GwWire.R_ERR, "an unknown reply is refused")
	var b := StreamPeerBuffer.new()
	b.put_u16(3)
	b.put_data("abc".to_utf8_buffer())
	b.put_u16(1)
	_check(int(GwWire.decode(GwWire.P_TOWN_DEPART, PackedByteArray([1, 0, 9]))["t"]) == GwWire.R_ERR, "a trailing byte is refused")
	_check(GwWire.decode(GwWire.P_TOWN_DEPART, PackedByteArray([5, 0]))["id"] == 5, "a depart push reads")
	# The homes' wire (job H1): a Where reply reads, and the cell and plot arithmetic matches the gateway's.
	var hb := StreamPeerBuffer.new()
	hb.big_endian = false
	hb.put_u8(HomeWire.K_WHERE)
	hb.put_u8(HomeMap.HOUSE)
	hb.put_u32(9)
	var hd: Dictionary = GwWire.decode(HomeWire.R_HOME, hb.data_array)
	_check(int(hd["k"]) == HomeWire.K_WHERE and int(hd["kind"]) == HomeMap.HOUSE and int(hd["arg"]) == 9, "a homes reply decodes")
	_check(HomeWire.go(7, HomeMap.STREET, 3)[0] == HomeWire.T_HOME and (HomeWire.go(7, HomeMap.STREET, 3)[1] as PackedByteArray).size() == 1 + 8 + 1 + 4, "a Go request is sub, hero, kind, arg")
	_check(HomeMap.cell_of(1, 2, 3) == 132 and HomeMap.street_of(HomeMap.plot_id(2, 5)) == 2 and HomeMap.cell_px(0) == Vector2(1832, 1832), "cells and plots count as the gateway does")
	_check(HomeMap.FURNITURE.size() == 26 and GameNames.base_name(9000) == "CHAIR" and GameNames.base_name(9107).begins_with("PLAQUE"), "furniture and plaques have names")

	# Names and prices.
	_check(GameNames.base_name(0) == "PILGRIM'S DIRK" and GameNames.base_name(521) == "BOG RING" and GameNames.base_name(999) == "BASE 999", "a base has a name")
	_check(GameNames.stack_name(2001) == "CHIPPED RUBY" and GameNames.stack_name(2063) == "SKULL" and GameNames.stack_name(1000) == "EMBERS" and GameNames.stack_name(1) == "COIN", "stack names")
	# The stat sheet's names are the core's, and every row says what it does.
	var sheet_rows: Array = RealmLink.stat_rows()
	var named: bool = sheet_rows.size() == 6 + GameNames.BONUSES
	for i in sheet_rows.size():
		var srow: Dictionary = sheet_rows[i]
		named = named and String(srow["note"]).length() > 20 and (i >= 6 or String(srow["name"]) == GameNames.STATS[i])
	_check(named and GameNames.bonus_name(GameNames.B_COOLDOWN) == "COOLDOWN" and GameNames.bonus_name(GameNames.B_GATHER_LUCK) == "GATHER LUCK", "the six attributes and the eleven bonuses are named as the core names them")
	_check(GameNames.stat_note(0) == "Each point adds 2% to all damage she deals." and String(RealmLink.attribute_now(4, 75)) == "takes 60% less damage", "an attribute says what a point does and what hers comes to")
	_check(String(RealmLink.gather_note(0, 2)).contains("%d%% more from each" % GameNames.GATHER_YIELD_PCT) and GameNames.gather_more(51, 50) == 200, "a gathering level's yield is the core's, and GATHER YIELD grows it")
	# Gems: the names and what each adds are the core's; a gem adds by the piece it sits in.
	var gems_ok: bool = true
	for g in GameNames.GEMS.size():
		for q in range(1, GameNames.GEM_QUALITIES.size() + 1):
			var gk: int = GameNames.gem_kind(g, q)
			var gi: Dictionary = RealmLink.gem_info(gk)
			gems_ok = gems_ok and String(gi.get("name", "")) == GameNames.stack_name(gk) and (gi["lines"] as PackedStringArray).size() == 3 and UiArt.has_file("stack_gem_%s_%d" % [GameNames.GEMS[g].to_lower(), q])
	_check(gems_ok, "every gem of the seven kinds and five qualities has the core's name, three lines and its own picture")
	_check(GameNames.socket_text(GameNames.gem_kind(0, 3), 0) == "+7 POWER" and GameNames.socket_text(GameNames.gem_kind(0, 3), 2) == "+15% THORNS" and GameNames.socket_text(GameNames.gem_kind(0, 3), 5) == "+10% ELITE DAMAGE", "a ruby adds POWER in a weapon, THORNS in armour and ELITE DAMAGE in a charm")
	_check(GameNames.socket_adds(GameNames.gem_kind(1, 3), 5) == [1, GameNames.B_GATHER_SPEED, 10] and GameNames.socket_level(GameNames.gem_kind(1, 5)) == 40 and GameNames.socket_level(5003) == 1, "a gem's numbers and the item level its quality asks for")
	_check(GameNames.socket_cap(0, 60) == 4 and GameNames.socket_cap(0, 9) == 1 and GameNames.socket_cap(5, 60) == 2 and GameNames.socket_cap(2, 25) == 3, "a weapon and a body piece open up to four sockets by item level, the rest two")
	var prism_item := {"base": 42, "plus": 0, "rarity": GameNames.PRISMATIC, "gear_slot": 0, "level": 60, "lines": [[0, 48], [1, 48]], "sockets": 2, "socketed": [GameNames.gem_kind(0, 5), 0]}
	var prism_lines: Array[Array] = GameNames.item_lines(prism_item)
	_check(prism_lines.size() == 7 and int(prism_lines[0][3]) == GameNames.LINE_PRISMATIC and String(prism_lines[1][0]) == "ITEM LEVEL 60  PRISMATIC  WEAPON" and String(prism_lines[2][0]) == "+5 POWER  +3 VITALITY" and String(prism_lines[5][0]) == "PERFECT RUBY  +14 POWER" and int(prism_lines[6][3]) == GameNames.LINE_EMPTY, "an item's tooltip names its rarity, what its kind adds (a STAFF: POWER and VITALITY) and what each gem adds in it: %s" % str(prism_lines))
	_check(GameNames.rarity_colour(GameNames.PRISMATIC, 0.0) != GameNames.rarity_colour(GameNames.PRISMATIC, 1.0) and GameNames.rarity_colour(4, 0.0) == GameNames.rarity_colour(4, 1.0), "only the prismatic colour turns with time")
	_check(MerchantPanel.pays_for_stack(GameNames.gem_kind(3, 1)) == 20 and MerchantPanel.pays_for_stack(GameNames.gem_kind(3, 5)) == 5000 and MerchantPanel.pays_for({"level": 60, "rarity": 5, "plus": 0}) == 46250, "the merchant's prices for gems and for a prismatic item")
	var bm: Dictionary = {"rows": [[4, 2, 4], [0, 1, 1], [7, 0, 8]], "coin": 450, "xp": 1200, "changed": 0}
	_check(Shell.bounty_said(bm) == "BOUNTY: MINE FOUR EMBER VEINS  2/4", "a bounty's progress is told: %s" % Shell.bounty_said(bm))
	bm["changed"] = 1
	_check(Shell.bounty_said(bm) == "BOUNTY DONE: BREAK A CAMP  +450 COIN  +1,200 XP", "a bounty done is told with its pay")
	_check(WorldWire.BOUNTY_JOBS.size() == 8, "eight bounty jobs, as the gateway's")
	_check(PlacesPanel.words_kind("go:4:0", 0) == HomeMap.YARD and PlacesPanel.words_kind("", HomeMap.TAVERN) == HomeMap.TAVERN and PlacesPanel.WORDS.size() == 7, "the places list tells what each place holds")
	# The first town's village (tools/town/plan.py, baked): its stations and doors stand on open ground joined to
	# the green where she arrives, the houses and the river are walls, and every stretch the townsfolk walk is open.
	var plaza: Array[Dictionary] = HomeMap.stations_for([HomeMap.PLAZA, 0])
	_check(Village.built() and plaza.size() == 21 and TownMap.station("to_tavern", plaza)["go"] == [HomeMap.TAVERN, 0] and not TownMap.station("bank", plaza).has("go"), "the village is baked: sixteen stations and five doors that lead on")
	var joined: bool = Village.open_at(Village.arrive())
	for s in plaza:
		var way: PackedVector2Array = Village.route(Village.arrive(), s["at"])
		if not Village.open_at(s["at"]) or way.is_empty() or way[way.size() - 1].distance_to(s["at"]) > 8.0:
			joined = false
	_check(joined, "she can walk from where she arrives to every station and door of the village")
	var hall: Vector2 = TownMap.station("gate", plaza)["at"]
	for th in Village.data()["things"]:
		if String(th[0]) == "hearth":
			hall = Vector2(float(th[1]), float(th[2]))
	_check(not Village.open_at(hall + Vector2(0, -20)) and Village.steer(hall + Vector2(0, 14), 7) == 0 and Village.steer(hall + Vector2(0, 14), 8) == 1 and Village.steer(Village.arrive(), 3) == 3, "the hall is a wall: north into it stops her, north-east slides her east along it, the green is free")
	var dry: int = 0
	for rp in Village.data()["river"]:
		if Village.open_at(Village.pt(rp)):
			dry += 1
	var bridge: Array = Village.data()["decks"][0]
	_check(dry == 1 and Village.open_at(Vector2((float(bridge[0]) + float(bridge[2])) / 2.0, (float(bridge[1]) + float(bridge[3])) / 2.0)), "the river is a wall along its run but where the bridge crosses it (%d open)" % dry)
	_check(Village.steer(Vector2(-50, -50), 5) == 5, "a hero somehow inside a wall may always walk out")
	var fires: Array = Village.data()["sit_fires"]
	_check(fires.size() == HomeMap.fires_of(HomeMap.PLAZA).size() and Village.pt(fires[0]) == HomeMap.fires_of(HomeMap.PLAZA)[0] and Village.pt(fires[1]) == HomeMap.fires_of(HomeMap.PLAZA)[1], "the fires she may sit at are the plan's: the hall's hearth and the fire by the water")
	var clear: bool = TownFolk.count() >= 4
	for i in TownFolk.count():
		for leg in TownFolk.legs(i):
			if not Village.sees(leg[0], leg[1]):
				clear = false
	_check(clear, "every stretch the townsfolk walk runs over open ground: none goes through a house, the hall or the river")
	# They cross the green, but none stops where a hero arrives and first looks: before the hall's fire.
	var crowded: Array[String] = []
	for i in TownFolk.count():
		for node in TownFolk.round_of(i):
			if TownFolk.stop_at(String(node)).distance_to(Village.arrive()) < float(Village.data()["folk_clear"]):
				crowded.append("%s at %s" % [TownFolk.name_of(i), node])
	_check(float(Village.data()["folk_clear"]) >= TownScreen.HERO_BOX and crowded.is_empty(), "no townsperson stops on the spot where a hero arrives: %s" % str(crowded))
	var first: Array = TownFolk.pose(0, 0.0)
	_check(first[0] == TownFolk.stop_at(String(TownFolk.round_of(0)[0])) and not bool(first[2]) and bool(TownFolk.pose(0, TownFolk.stop_s(0) + 1.0)[2]), "the townsfolk stop at a place, then walk on")
	_check(OS.get_user_data_dir().ends_with("horde-and-hearth"), "saves and settings go to the game's own folder: " + OS.get_user_data_dir())
	_check(GameNames.commas(1234567) == "1,234,567" and GameNames.commas(12) == "12", "thousands are grouped")
	_check(GameNames.gather_level(0) == 1 and GameNames.gather_level(99) == 1 and GameNames.gather_level(100) == 2 and GameNames.gather_level(260) == 3 and GameNames.gather_level(1 << 40) == 99 and GameNames.skill_line(0, 5).begins_with("MINING LEVEL 5"), "gathering levels follow core's curve")
	var it := {"level": 30, "rarity": 0, "plus": 0}
	_check(GameNames.salvage_embers(it) == 4 and GameNames.upgrade_cost(it) == [12, 120] and GameNames.reroll_cost({"level": 30, "rarity": 4, "plus": 0})[1] == 4500, "prices match economy.md's table")
	_check(GameNames.class_skills(1, GameNames.NO_JOB, 25).size() == 3 and GameNames.skill_rank(30, 10) == 3, "skills and ranks")
	var knight: Array = GameNames.class_skills(1, GameNames.NO_JOB, 25, 2)
	_check(String(knight[0][0]) == GameNames.skill_name(2) and String(knight[1][0]) == GameNames.skill_name(23) and String(knight[1][5]) == GameNames.skill_name(1), "the second choice takes its slot")
	var pick_req: Array = GwWire.choose_skill(7, 1, true)
	var pick_bytes: PackedByteArray = pick_req[1]
	_check(int(pick_req[0]) == 0x20 and pick_bytes.size() == 10 and pick_bytes[8] == 1 and pick_bytes[9] == 1, "choose skill on the wire")
	# Monster cards: the 42 kinds, the 8 bosses, then the night kinds; no number moved when those came.
	_check(GameNames.monster_card_name(0) == "CARD OF PLAGUE RAT" and GameNames.monster_card_name(41) == "CARD OF UNMADE", "a field kind's card is its number")
	_check(GameNames.monster_card_name(42) == "CARD OF THE HARVESTER" and GameNames.monster_card_name(49) == "CARD OF DEATH, THE PALE RIDER", "the bosses' cards are 42 to 49")
	_check(GameNames.monster_card_name(50) == "CARD OF WEREWOLF" and GameNames.monster_card_name(51) == "CARD OF GHOST" and GameNames.monster_card_name(52) == "CARD OF VAMPIRE", "the night kinds' cards come after them")
	_check(GameNames.monster_card_name(53) == "CARD OF SKELETON ARCHER" and GameNames.monster_card_name(58) == "CARD OF ASH COLOSSUS", "the bands' cards come after the night kinds'")
	_check(GameNames.monster_card_name(59) == "CARD OF BONE WRAITH" and GameNames.monster_card_name(60) == "CARD OF PLAGUE DOCTOR", "the second bands' cards come last (15 Dec 2026)")
	_check(GameNames.monster_card_name(61) == "CARD OF 61" and GameNames.stack_name(5050) == "CARD OF WEREWOLF", "a card no kind has is its number")
	# What a socketed card gives is the loot crate's rule (its table in economy.md): werewolf swift 5, ghost ward 7,
	# vampire vigor 11, and a boss's card is still a boss's (THE HARVESTER might 16, DEATH fortune 36).
	_check(GameNames.card_points(5050) == [2, 5] and GameNames.card_points(5051) == [4, 7] and GameNames.card_points(5052) == [3, 11], "the night kinds' cards: %s %s %s" % [GameNames.card_points(5050), GameNames.card_points(5051), GameNames.card_points(5052)])
	_check(GameNames.card_points(5042) == [0, 16] and GameNames.card_points(5049) == [5, 36] and GameNames.card_points(5041) == [3, 13], "the bosses' cards and the last field kind's are as before")
	_check(GameNames.card_points(5053) == [0, 3] and GameNames.card_points(5058) == [3, 13], "the bands' cards: %s %s" % [GameNames.card_points(5053), GameNames.card_points(5058)])
	_check(GameNames.card_points(5059) == [4, 9] and GameNames.card_points(5060) == [0, 7], "the second bands' cards: ward 9, might 7: %s %s" % [GameNames.card_points(5059), GameNames.card_points(5060)])
	_check(GameNames.card_points(5061) == [0, 0], "no such card gives nothing")
	# The ouija board.
	var o := OuijaBoard.new()
	o.upper = true
	o.max_len = 5
	for c in "ab1'-xyz":
		o.type_char(c)
	_check(o.text == "AB1'-", "the board types capitals up to its length: " + o.text)
	o.erase()
	_check(o.text == "AB1'", "NO erases")
	# Settings: a key given to a second action is swapped, never shared.
	ShellSettings.load_file()
	var a1: int = ShellSettings.key("skill1")
	var a2: int = ShellSettings.key("skill2")
	ShellSettings.rebind("skill1", a2)
	_check(ShellSettings.key("skill1") == a2 and ShellSettings.key("skill2") == a1, "rebinding swaps")
	ShellSettings.reset_keys()
	_check(ShellSettings.key("skill1") == a1, "keys reset")


func _run() -> void:
	_unit()
	_shell = Shell.new()
	_shell.set_gateway(_gateway)
	root.add_child(_shell)
	await _frames(2)
	_shell.show_base(TitleScreen.new(), "title")
	await _frames(3)
	await _shot("01_title")
	_check(_shell.base_name == "title", "starts at the title")
	# The title is the first town at night from across its river: the painted scene is there, the horde walks the
	# hills, the view drifts and the fires flicker (a still picture would fail the last two).
	var title: TitleScreen = _shell.top() as TitleScreen
	_check(title != null and title.has_scene() and title.horde_count() >= 40, "the title shows the town at night and the horde on its hills (%d walk them)" % (title.horde_count() if title != null else 0))
	if title != null:
		var view0: float = title.view_x
		var fire_lo: float = title.fire_k
		var fire_hi: float = title.fire_k
		for _i in 40:
			await _frames(1)
			fire_lo = minf(fire_lo, title.fire_k)
			fire_hi = maxf(fire_hi, title.fire_k)
		_check(title.view_x != view0 and fire_hi - fire_lo > 0.02 and fire_lo > 0.6 and fire_hi < 1.1, "the title's view drifts and its fires flicker (view %.2f to %.2f, fire %.2f to %.2f)" % [view0, title.view_x, fire_lo, fire_hi])
	# A real mouse, through the window: every title button lights under the pointer (25 Nov: the screens were
	# 480 x 270 Controls drawing 960 x 540, so only the top-left quarter took clicks).
	for id in ["enter", "settings", "quit"]:
		_check(await _mouse_reaches(id), "the mouse reaches the title's '%s' button" % id)
	# The keyboard walks the same menu: Down picks the first button, Down again the one below, Enter presses it,
	# Esc goes back.
	_shell.top().hover_id = ""
	_shell._unhandled_input(_key(KEY_DOWN))
	_check(_shell.top().hover_id == "enter", "Down picks the title's first button (%s)" % _shell.top().hover_id)
	_shell._unhandled_input(_key(KEY_DOWN))
	_check(_shell.top().hover_id in ["settings", "quit"], "Down moves to a button below (%s)" % _shell.top().hover_id)
	_shell._unhandled_input(_key(KEY_LEFT))
	_check(_shell.top().hover_id == "settings", "Left moves to settings (%s)" % _shell.top().hover_id)
	_shell._unhandled_input(_key(KEY_ENTER))
	await _frames(2)
	_check(_shell.panel_of("SettingsPanel") != null, "Enter presses the picked button (settings open)")
	_shell._unhandled_input(_key(KEY_ESCAPE))
	await _frames(2)
	_check(_shell.panel_of("SettingsPanel") == null, "Esc goes back (settings close)")
	await _press("credits")
	await _frames(2)
	var cp: CreditsPanel = _shell.panel_of("CreditsPanel")
	_check(cp != null and cp.lines.size() > 200, "credits and licences open from the title")
	if cp != null:
		var all: String = " ".join(cp.lines.map(func(l: Array) -> String: return String(l[0])))
		_check(all.contains("GODOT ENGINE") and all.contains("Juan Linietsky") and all.contains("MPL-2.0") and all.contains("SIL Open Font License"), "the engine's licence, the Rust parts and the fonts' licences are all there")
		cp.wheel_body(1)
		_check(cp.scroll_of("lines") == 3, "the wheel scrolls the credits")
	await _shot("01b_credits")
	await _press("close")
	await _frames(2)
	var shot_path: String = await _shell.screenshot()
	_check(not shot_path.is_empty() and FileAccess.file_exists(shot_path), "F12's screenshot is saved (%s)" % shot_path)
	if not shot_path.is_empty():
		DirAccess.remove_absolute(shot_path)
	await _press("settings")
	await _frames(2)
	await _shot("02_settings")
	_check(_shell.panel_of("SettingsPanel") != null, "settings open over the title")
	var title_set: SettingsPanel = _shell.panel_of("SettingsPanel") as SettingsPanel
	_check(title_set.where() == "title" and title_set.has_hit("flee") and title_set.has_hit("heroes") and not await _press("flee") and not await _press("heroes") and not await _press("logout"), "before the login LEAVE TOWN, LOG OUT and FLEE are there and grey")
	for ti in SettingsPanel.TABS.size():
		await _press("tab:%d" % ti)
		await _frames(2)
		await _shot("02_settings_%s" % SettingsPanel.TABS[ti].to_lower())
	await _press("tab:%d" % SettingsPanel.TAB_KEYS)
	await _press("key:skill1")
	_shell.top().on_key(_key(KEY_Q))
	_check(ShellSettings.key("skill1") == KEY_Q, "a key is rebound from the screen")
	ShellSettings.reset_keys()
	var vs: bool = ShellSettings.vsync
	await _press("tab:%d" % SettingsPanel.TAB_DISPLAY)
	await _press("vsync")
	_check(ShellSettings.vsync != vs, "V-SYNC toggles from the screen")
	await _press("vsync")
	_check(await _mouse_reaches("close"), "the mouse reaches a panel's X (it is not under the panel's swallow)")
	await _press("close")
	await _frames(2)
	_check(_shell.panel_of("SettingsPanel") == null, "settings close")

	# Login: spell a name on the board.
	await _press("enter")
	await _frames(3)
	_check(_shell.base_name == "login", "ENTER goes to the login")
	var login: LoginScreen = _shell.base as LoginScreen
	_check(login.has_hit("field:name") and login.has_hit("field:pass") and login.has_hit("field:invite"), "the sign-in has name, password and invite fields")
	if not _invite.is_empty():
		await _friends_login()
		login = _shell.base as LoginScreen
	_check(login != null and login.focus == "name" and login.value("pass").is_empty(), "the sign-in starts on the name with no password")
	login.board.text = ""
	await _type(login.board, "SHELLTEST")
	await _shot("03_login")
	_check(login.board.text == "SHELLTEST", "the board spelled the name")
	await _press("ouija:yes")
	_check(await _until(func() -> bool: return _shell.base_name == "hero_builder"), "a new account's login opens the builder")
	await _frames(3)
	_check(_shell.account > 0 and _shell.heroes.is_empty(), "a new account has no heroes")
	await _shot("04_heroes_empty")

	# The builder: a themed name and a knight are already chosen; ESC goes back to the empty hero list, whose empty
	# card opens it again.
	var builder: HeroBuilderScreen = _shell.base as HeroBuilderScreen
	_check(builder.board.text.length() >= 3 and builder.cls == 1 and builder.race == 0, "the builder starts with a name and a class chosen")
	builder.on_key(_key(KEY_ESCAPE))
	await _frames(3)
	_check(_shell.base_name == "hero_list", "ESC leaves the builder for the hero list")
	await _press("new")
	await _frames(3)
	_check(_shell.base_name == "hero_builder", "an empty card opens the builder")
	builder = _shell.base as HeroBuilderScreen
	# Her look (no marks: what she chooses here is what tells her from another elf knight). A choice she has not
	# touched follows her race and class; one she set stays hers.
	var human_hair: int = builder.look[HeroLooks.HAIR_COLOUR]
	await _press("look:%d:1" % HeroLooks.FIRST)
	await _press("race:1")
	await _press("class:1")
	var own: PackedInt32Array = RealmLooks.fields(1, 1, 0)
	_check(builder.look[HeroLooks.HAIR_COLOUR] == own[HeroLooks.HAIR_COLOUR] and own[HeroLooks.HAIR_COLOUR] != human_hair, "an untouched choice follows her race (an elf's own hair)")
	_check(builder.look[HeroLooks.FIRST] == posmod(RealmLooks.fields(0, 1, 0)[HeroLooks.FIRST] + 1, builder.choices(HeroLooks.FIRST)), "a choice she set stays hers")
	_check(builder.applies(HeroLooks.BARE_HEAD) and not builder.applies(HeroLooks.HAIR) and not builder.applies(HeroLooks.FACE), "a knight has a helm to wear or leave off, and under it neither hair nor face is hers to choose")
	await _press("look:%d:1" % HeroLooks.BARE_HEAD)
	_check(builder.look[HeroLooks.BARE_HEAD] == 1 and builder.applies(HeroLooks.HAIR) and builder.applies(HeroLooks.FACE), "with her helm off her hair and face show")
	await _press("look:%d:1" % HeroLooks.HAIR)
	await _press("look:%d:-1" % HeroLooks.HAIR_COLOUR)
	await _press("look:%d:1" % HeroLooks.SKIN)
	await _press("look:%d:1" % HeroLooks.FACE)
	await _press("look:%d:1" % HeroLooks.CLOAK)
	await _press("look:%d:1" % HeroLooks.CLOAK_COLOUR)
	_check(builder.look[HeroLooks.HAIR] == own[HeroLooks.HAIR] + 1 and builder.look[HeroLooks.SKIN] == 1 and builder.look[HeroLooks.FACE] == 1, "each arrow steps its choice")
	await _press("roll")
	var rolled: PackedInt32Array = builder.look.duplicate()
	_check(RealmLooks.pack(rolled) > 0 and builder.touched.size() == 9, "RANDOM rolls a whole look the tables hold")
	await _press("look:%d:1" % HeroLooks.SECOND)
	var wanted: int = builder.look_value()
	_check(builder.race == 1 and builder.cls == 1 and wanted > 0 and wanted != RealmLooks.own(1, 1), "race, class and look are chosen")
	builder.board.text = ""
	await _press("create")
	_check(_shell.heroes.is_empty(), "no hero without a name")
	await _type(builder.board, "MIRA")
	await _shot("05_builder")
	await _press("create")
	_check(await _until(func() -> bool: return _shell.base_name == "town" and _shell.heroes.size() == 1), "the hero is made and walks straight into town")
	await _frames(3)
	await _press("leave")
	_check(await _until(func() -> bool: return _shell.base_name == "hero_list"), "HEROES brings the hero list up")
	await _frames(3)
	_check(String(_shell.hero.get("name", "")) == "MIRA" and int(_shell.hero["race"]) == 1 and int(_shell.hero["class"]) == 1, "she is an elf knight called MIRA")
	_check(int(_shell.hero["look"]) & 0xFFFFFFFF == wanted and RealmLooks.shown(1, 1, wanted) == wanted, "her look is kept as she chose it")
	await _shot("06_heroes")

	# Into the town.
	await _press("enter")
	_check(await _until(func() -> bool: return _shell.base_name == "town"), "ENTER TOWN walks her in")
	await _frames(3)
	var town: TownScreen = _shell.base as TownScreen
	_check(town.me >= 0 and town.members.has(town.me), "she is a member of the room")
	# The kit's three pieces: she starts in them (the MCP playtest, 15 Dec 2026), one whose slot is taken in the bag.
	var kit_worn: Array[Dictionary] = _shell.items_at(GameNames.PLACE_WORN)
	_check(_shell.coin() == 6500 and kit_worn.size() >= 1 and kit_worn.size() + _shell.items_at(GameNames.PLACE_BAG).size() == 3, "the dev grant gave coin and three items, worn from the start (%d worn)" % kit_worn.size())
	# Taken off, they are in her bag for the stations below.
	for it in kit_worn:
		await _shell.act(GwWire.hero_item(GwWire.T_UNEQUIP, _shell.hero_id(), int(it["id"])))
	await _shell.refresh_inventory()
	_check(_shell.items_at(GameNames.PLACE_WORN).is_empty() and _shell.items_at(GameNames.PLACE_BAG).size() == 3, "the kit taken off is in her bag")
	_check(await _until(func() -> bool: return town.snapshots >= 3), "snapshots arrive")
	var p0: Vector2 = town.shown(town.me)
	_shell.link.send_only(GwWire.town_input(1))
	await _until(func() -> bool: return town.shown(town.me).x > p0.x + 20.0, 5.0)
	_shell.link.send_only(GwWire.town_input(0))
	_check(town.shown(town.me).x > p0.x + 20.0, "walking east moves her on the snapshots: %s -> %s" % [p0, town.shown(town.me)])
	# The baked light can be read back (a name's plate darkens by it where a fire would drown the name).
	var hall_fire := Vector2(float(Village.data()["sit_fires"][0][0]), float(Village.data()["sit_fires"][0][1]))
	_check(town._village.light_at(hall_fire) > 0.85 and is_zero_approx(town._village.light_at(Vector2.ZERO)), "the light is strong at the hall's fire and none outside the village: %.2f, %.2f" % [town._village.light_at(hall_fire), town._village.light_at(Vector2.ZERO)])
	# A click on the village's open ground walks her there by itself (the click's place on the screen is turned back
	# into the world's), and she stops when she is there.
	var green: Vector2 = Village.arrive() + Vector2(-40.0, 24.0)
	town.on_click_empty(town.w2s(green))
	_check(town.walking_by_click(), "a click on open ground starts her walking")
	var there: bool = await _until(func() -> bool: return town.shown(town.me).distance_to(green) < 16.0 and not town.walking_by_click(), 12.0)
	_check(there, "the click walks her to that spot on the green and she stops there (she is at %s, the spot is %s)" % [town.shown(town.me), green])
	# A click on a roof is a click on the nearest ground she can stand on: never a walk into the wall.
	town.on_click_empty(town.w2s(hall_roof()))
	_check(town.walking_by_click() and Village.open_at(town._walk_pt), "a click on the hall's roof sends her to open ground beside it")
	town._stop_walk()
	await town.send_chat("hello town")
	_check(await _until(func() -> bool: return town.chat_log.size() > 0), "her chat line comes back from the room")
	_check(town.chat_log.size() > 0 and String(town.chat_log[0]["text"]) == "hello town", "the chat line is what she said")
	_check(TownEmotes.frame("wave", 1.0, 8) == 12 % 8 and TownEmotes.frame("kneel", 7.9, 6) == 5 and TownEmotes.frame("bow", 0.1, 8) == 0, "an emote strip loops or plays once as the core counts it")
	_check(TownEmotes.frame("bow", 2.45, 8) == 7, "a bow plays to its end")
	_check(TownEmotes.parse(" /WAVE! ") == "wave" and TownEmotes.parse("/t hi") == "" and TownEmotes.parse("wave") == "" and TownEmotes.line("mira", "bow") == "* MIRA BOWS", "emotes are read from the say line")
	await town.send_chat("/dance")
	_check(await _until(func() -> bool: return town.emote_of(town.me) == "dance"), "an emote comes back from the room and she dances")
	_check(String(town.chat_log[-1]["text"]).ends_with("DANCES") and bool(town.chat_log[-1].get("emote", false)), "the room reads the emote as a line of its own")
	await _frames(20)
	await _shot("07d_emote")
	# Living together (job T1): the chat, party and guild panels over the town. She talks on the town channel, founds a
	# guild, posts to its board and sees an empty party.
	await _press("social")
	_check(_shell.panel_of("ChatPanel") != null, "CHAT opens over the town")
	var chat: ChatPanel = _shell.panel_of("ChatPanel") as ChatPanel
	chat.send("/t hello realm")
	_check(await _until(func() -> bool: return _shell.chat_lines.size() > 0 and String(_shell.chat_lines[0]["text"]) == "hello realm"), "her line comes back on the town channel")
	chat.send("/w NOBODYHERE hi")
	_check(await _until(func() -> bool: return _shell.top() != null and _shell.top().toast_until > _shell.top().time and _shell.top().toast_bad), "a whisper to no one is refused and shown")
	await _shot("07a_chat")
	await _press("close")
	await _press("party")
	await _frames(3)
	_check(_shell.panel_of("PartyPanel") != null and _shell.party.is_empty() and _shell.top().has_hit("invite"), "the party panel opens, empty, with an invite box")
	await _shot("07b_party")
	await _press("close")
	await _press("guild")
	var gp: GuildPanel = _shell.panel_of("GuildPanel") as GuildPanel
	_check(gp != null and _shell.guild.is_empty(), "the guild panel opens with no guild")
	gp.text = "PALE COURT"
	await _press("create")
	# 30 s: on a busy station (ubuntu 25 Nov, three lanes) the gateway took longer than 10 s to answer the create.
	_check(await _until(func() -> bool: return not _shell.guild.is_empty(), 30.0), "she founds a guild")
	_check(String(_shell.guild.get("name", "")) == "PALE COURT" and int(_shell.guild["my_rank"]) == 0, "she is its leader")
	gp.text = "who has a lantern"
	await _press("send")
	_check(await _until(func() -> bool: return not _shell.guild.is_empty() and _shell.guild["board"].size() == 1), "her post is on the board")
	await _shot("07c_guild")
	await _press("close")
	_shell.reset_social()
	_check(_shell.guild.is_empty() and _shell.chat_lines.is_empty(), "leaving clears the social state")
	await _shell.refresh_social()
	_check(not _shell.guild.is_empty(), "and the gateway still has her guild")
	# Stand her at the bank: the room is the server's, so the stations are about where she is; walk west-north-west.
	await _shot("07_town")
	for spot in [["plaza", Village.arrive() + Vector2(0, -60)], ["bank", TownMap.station("bank")["at"] + Vector2(-40, -30)], ["trainer", TownMap.station("trainer")["at"] + Vector2(40, -20)], ["smith", TownMap.station("smith")["at"] + Vector2(-60, -20)], ["gates", TownMap.station("gate")["at"] + Vector2(0, 20)], ["river", Village.arrive() + Vector2(-40, 250)], ["meadow", Village.arrive() + Vector2(40, 360)]]:
		town.look_at = spot[1]
		await _frames(3)
		await _shot("07_town_" + String(spot[0]))
	town.look_at = Vector2(-1, -1)
	# At the hall's hearth, by where she came in: its prompt stands over her name, never on it (Curtis, 15 Dec).
	var hearth: Vector2 = TownMap.station("hearth")["at"]
	town.on_click_empty(town.w2s(hearth + Vector2(0, 26)))
	_check(await _until(func() -> bool: return not town.walking_by_click() and town.shown(town.me).distance_to(hearth) < 38.0, 15.0), "she walks to the hearth: %s" % town.shown(town.me))
	await _frames(4)
	_check(town.hint_plate.size.x > 0.0 and not town.hint_plate.intersects(town.my_label_rect()), "the hearth's prompt and her name do not overlap: %s %s" % [town.hint_plate, town.my_label_rect()])
	await _shot("07_town_hearth_prompt")

	# Bank: deposit coin and an item.
	await town.open_station("bank")
	await _frames(3)
	_check(_shell.panel_of("BankPanel") != null, "the bank panel opens")
	await _press("bstk:1")
	await _press("qty:10")
	await _press("move")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_BANK, 1) == 10), "10 coin are in the bank")
	_check(_shell.coin() == 6490, "and 6490 are in the bag")
	var bank: BankPanel = _shell.panel_of("BankPanel") as BankPanel
	var common: Dictionary = {}
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["rarity"]) == 0:
			common = it
	await _press("bagit:%d" % int(common["id"]))
	await _press("move")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BANK).size() == 1), "an item is in the bank: " + _shell.top().toast_text)
	await _frames(2)
	await _shot("08_bank")
	await _press("bankit:%d" % int(_shell.items_at(GameNames.PLACE_BANK)[0]["id"]))
	await _press("move")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BANK).is_empty() and _shell.items_at(GameNames.PLACE_BAG).size() == 3), "and she can take it out again: " + _shell.top().toast_text)
	await _bank_tabs(bank, common)
	await _press("close")
	await _frames(2)

	# Homes and the shared places (job H1): the places list takes her to the first street, she rents the last plot,
	# knocks, crafts a chair from the dev kit's linen and places it on the grid; then back to the plaza.
	var coin_h: int = _shell.coin()
	await _press("places")
	_check(_shell.panel_of("PlacesPanel") != null, "PLACES opens over the town")
	await _frames(3)
	await _shot("23_places")
	await _press("go:%d:1" % HomeMap.STREET)
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.STREET, 1] and _shell.base is TownScreen), "she walks to the first street")
	# The street's members reply comes from the server: on a busy box it can land a few frames after the walk.
	_check(await _until(func() -> bool: return _shell.town.has("members") and (_shell.base as TownScreen).stations.size() == 2 + HomeMap.PLOTS_PER_STREET), "the street's doors are stations")
	_check(Village.current() == "street" and HomeMap.door_at(23) == Village.pt(Village.data()["doors"][23]), "the street is its own baked room, its doors the plan's")
	await _shot("24_street")
	await _press("street")
	var street: StreetPanel = _shell.panel_of("StreetPanel") as StreetPanel
	_check(street != null and await _until(func() -> bool: return street.plots.size() == 24), "the street map shows 24 plots")
	await _press("plot:23")
	await _frames(2)
	await _shot("25_street_map")
	await _press("rent:1")
	_check(await _until(func() -> bool: return _shell.coin() == coin_h - 280), "a week's rent of the back plot is 280 coin from her bag")
	_check(await _until(func() -> bool: return street.mine == HomeMap.plot_id(1, 23)), "the house is hers on the street board")
	await _press("visit")
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.HOUSE, 23] and bool(_shell.house.get("mine", false))), "she walks into her house")
	await _frames(3)
	await _press("house")
	var housep: HousePanel = _shell.panel_of("HousePanel") as HousePanel
	_check(housep != null and await _until(func() -> bool: return housep.recipes.size() == 34), "the house screen has the carpenter's 34 pieces")
	await _press("craft:0")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).any(func(i: Dictionary) -> bool: return int(i["base"]) == HomeMap.FURNITURE_BASE)), "the carpenter made a chair")
	var chair: int = 0
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["base"]) == HomeMap.FURNITURE_BASE:
			chair = int(it["id"])
	_check(GameNames.item_name(_shell.item_by_id(chair)) == "CHAIR", "it is named a chair")
	await _press("bag:%d" % chair)
	await _press("cell:0:4:4")
	_check(await _until(func() -> bool: return _shell.house.get("items", []).size() == 1), "she placed the chair on the grid")
	var placed: Dictionary = _shell.house["items"][0]
	_check(int(placed["id"]) == chair and int(placed["slot"]) == HomeMap.cell_of(0, 4, 4) and int(placed["place"]) == 7, "the same item is now in the house, at cell 44")
	_check(_shell.item_by_id(chair).is_empty() or int(_shell.item_by_id(chair)["place"]) != GameNames.PLACE_BAG, "and it is no longer in her bag")
	await _press("pickup")
	await _press("cell:0:4:4")
	await _press("pickup")
	_check(await _until(func() -> bool: return _shell.house.get("items", []).is_empty() and _shell.items_at(GameNames.PLACE_BAG).any(func(i: Dictionary) -> bool: return int(i["id"]) == chair)), "picking it up puts the same item back in her bag")
	await _press("bag:%d" % chair)
	await _press("cell:0:3:8")
	_check(await _until(func() -> bool: return _shell.house.get("items", []).size() == 1 and _shell.items_at(GameNames.PLACE_BAG).size() == 3), "the chair stays in the house, her bag is as it was")
	# The carpenter's coin pieces: a straw bed for coin alone, placed beside the chair.
	await _press("tab:%d" % HousePanel.COIN_TAB)
	_check(await _until(func() -> bool: return housep.pieces.size() == 10), "the carpenter sells 10 plain pieces for coin")
	var coin_b: int = _shell.coin()
	await _press("buy:1")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).any(func(i: Dictionary) -> bool: return int(i["base"]) == HomeMap.FURNITURE_BASE + 1)), "she bought a straw bed")
	_check(_shell.coin() == coin_b - 900, "for 900 coin (%d)" % (coin_b - _shell.coin()))
	var bed: int = 0
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["base"]) == HomeMap.FURNITURE_BASE + 1:
			bed = int(it["id"])
	await _press("bag:%d" % bed)
	await _press("cell:0:6:8")
	_check(await _until(func() -> bool: return _shell.house.get("items", []).size() == 2), "the bed is in the house")
	await _press("tab:0")
	await _frames(3)
	await _shot("26_house")
	# The strongbox: a thing from her bag goes in, is safe there, and comes back.
	await _press("sec:1")
	_check(await _until(func() -> bool: return housep.chest.has("items")), "her strongbox opens, empty")
	var kept: Dictionary = _shell.items_at(GameNames.PLACE_BAG)[0]
	await _press("stow:%d" % int(kept["id"]))
	_check(await _until(func() -> bool: return housep.chest.get("items", []).size() == 1 and int(housep.chest["items"][0]["id"]) == int(kept["id"])), "the thing is in her strongbox")
	_check(not _shell.items_at(GameNames.PLACE_BAG).any(func(i: Dictionary) -> bool: return int(i["id"]) == int(kept["id"])), "and no longer in her bag")
	await _frames(3)
	await _shot("26b_house_strongbox")
	await _press("take:%d" % int(kept["id"]))
	_check(await _until(func() -> bool: return housep.chest.get("items", []).is_empty() and _shell.items_at(GameNames.PLACE_BAG).any(func(i: Dictionary) -> bool: return int(i["id"]) == int(kept["id"]))), "taken back, the same thing")
	await _press("sec:2")
	await _frames(2)
	await _shot("26c_house_trophies")
	await _press("sec:3")
	await _frames(2)
	await _shot("26c_house_door")
	await _press("sec:0")
	await _press("close")
	await _frames(4)
	await _shot("26d_house_room")
	await _build_mode(chair)
	# The market square: a baked room out of doors, its stalls a station.
	await _press("places")
	await _press("go:%d:0" % HomeMap.MARKET)
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.MARKET, 0] and _shell.base is TownScreen), "she walks to the market square")
	_check(Village.current() == "market" and TownMap.station("stalls", (_shell.base as TownScreen).stations).size() > 0, "the market square is its own baked room, with its stalls")
	await _frames(3)
	await _shot("24b_market")
	await _press("places")
	await _press("go:%d:0" % HomeMap.YARD)
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.YARD, 0]), "she walks to the training yard")
	_check(Village.current() == "yard" and TownMap.station("trainer", (_shell.base as TownScreen).stations).size() > 0, "the yard is its own baked room, with a trainer")
	await _frames(3)
	await _shot("27_yard_room")
	await (_shell.base as TownScreen).open_station("dummy")
	var yard: YardPanel = _shell.panel_of("YardPanel") as YardPanel
	_check(yard != null, "the dummy opens")
	await _press("strike")
	_check(await _until(func() -> bool: return int(yard.last.get("damage", 0)) > 0 and int(yard.last.get("dps", 0)) > 0), "a blow on the dummy reports damage and a rate")
	await _frames(3)
	await _shot("27_yard")
	await _press("close")
	await _tavern_and_hall()
	await _press("places")
	await _press("go:%d:0" % HomeMap.PLAZA)
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.PLAZA, 0] and _shell.base is TownScreen), "and back to the plaza")
	town = _shell.base as TownScreen
	await _frames(3)
	await _economy()

	# Smith.
	await town.open_station("smith")
	await _frames(3)
	var embers0: int = _shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)
	var smith: SmithPanel = _shell.panel_of("SmithPanel") as SmithPanel
	_check(smith != null, "the smith opens")
	var uncommon: Dictionary = {}
	var rare: Dictionary = {}
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["rarity"]) == 1:
			uncommon = it
		elif int(it["rarity"]) == 2:
			rare = it
	await _press("it:%d" % int(uncommon["id"]))
	await _shot("09_smith")
	var expect: int = GameNames.salvage_embers(uncommon)
	await _press("do")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS) == embers0 + expect), "salvage gave %d embers" % expect)
	_check(_shell.items_at(GameNames.PLACE_BAG).size() == 2, "the salvaged item is gone")
	await _press("tab:1")
	await _press("it:%d" % int(rare["id"]))
	await _press("do")
	_check(await _until(func() -> bool: return smith.last_result.ends_with("NOW +1")), "an upgrade made the rare +1: " + smith.last_result)
	_check(int(_shell.item_by_id(smith.sel_item).get("plus", 0)) == 1, "the item reads +1 afterwards")
	await _press("tab:2")
	await _frames(2)
	await _shot("10_smith_reroll")
	await _press("do")
	_check(await _until(func() -> bool: return smith.last_result.ends_with("NEW LINES")), "a reroll gives new lines")
	await _press("close")
	await _frames(2)

	# Merchants (the economy's merchant of her field: potions, embers and gear, selling, buying back, the belt).
	await town.open_station("merchants")
	var merch: MerchantPanel = _shell.panel_of("MerchantPanel") as MerchantPanel
	_check(await _until(func() -> bool: return merch.offers.size() == 13), "the merchant lists six potions, embers and six pieces of gear")
	await _frames(3)
	var coin0: int = _shell.coin()
	var draught: int = int(merch.offers[0]["price"])
	await _press("buy:0:5")
	_check(await _until(func() -> bool: return _shell.coin() == coin0 - 5 * draught and _shell.stack_count(GameNames.PLACE_BAG, 100) == 7), "five healing draughts bought for %d" % (5 * draught))
	_check(await _until(func() -> bool: return int(merch.offers[0]["left"]) == 15), "his stock of draughts for today is 5 less")
	var embers_m: int = _shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS)
	await _press("buy:6:1")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS) == embers_m + 1), "an ember bought")
	await _shot("12_merchants")
	await _press("tab:1")
	var sellable: Dictionary = {}
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["rarity"]) == 0:
			sellable = it
	await _press("it:%d" % int(sellable["id"]))
	await _shot("13_merchants_sell")
	var coin1: int = _shell.coin()
	await _press("sell")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 1), "the common item is sold")
	_check(_shell.coin() == coin1 + MerchantPanel.pays_for(sellable), "for a quarter of its value (%d)" % (_shell.coin() - coin1))
	await _press("stk:%d" % GameNames.KIND_EMBERS)
	var coin2: int = _shell.coin()
	await _press("sellstk:1")
	_check(await _until(func() -> bool: return _shell.coin() == coin2 + MerchantPanel.EMBER_SELL and _shell.stack_count(GameNames.PLACE_BAG, GameNames.KIND_EMBERS) == embers_m), "an ember sold back by the piece")
	await _press("tab:2")
	_check(await _until(func() -> bool: return merch.buybacks.size() == 1), "what she sold can be bought back")
	await _frames(2)
	await _shot("13b_merchants_buyback")
	await _press("tab:3")
	await _press("slot:1")
	await _press("pot:100")
	_check(await _until(func() -> bool: return int(_shell.hero["belt"][1]) == 100), "the belt holds the draught in slot 2")
	await _shot("14_merchants_belt")
	_check(Sfx.inst != null and int(Sfx.inst.started.get("anvil", 0)) > 0 and int(Sfx.inst.started.get("coins", 0)) > 0, "the smith's work rings on the anvil and the merchants count coins (%s)" % [Sfx.inst.started if Sfx.inst != null else {}])
	await _press("close")
	await _frames(2)

	# The jeweller (where the card reader's tent stood): a gem set in a socket, three combined into one.
	await town.open_station("jeweller")
	await _frames(3)
	var jeweller: JewellerPanel = _shell.panel_of("JewellerPanel") as JewellerPanel
	_check(jeweller != null and jeweller.title == "THE JEWELLER", "the jeweller opens")
	# The smith's reroll made the rare item anew (a new id): find it in the bag again.
	for it in _shell.items_at(GameNames.PLACE_BAG):
		if int(it["rarity"]) == 2:
			rare = it
	await _press("it:%d" % int(rare["id"]))
	await _press("gem:%d" % GameNames.gem_kind(0, 1))
	await _press("fill:0")
	_check(await _until(func() -> bool: return int(_shell.item_by_id(jeweller.sel_item)["socketed"][0]) == GameNames.gem_kind(0, 1)), "a gem is set in the socket: " + _shell.top().toast_text)
	_check(jeweller.last_result.begins_with("SET IN: CHIPPED RUBY, %s" % GameNames.socket_text(GameNames.gem_kind(0, 1), int(rare["gear_slot"]))), "the jeweller says what the gem adds in this piece: " + jeweller.last_result)
	await _shot("11_jeweller_socket")
	await _press("tab:1")
	await _frames(2)
	await _shot("15_jeweller_combine")
	await _press("combine:0:1")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_BAG, GameNames.gem_kind(0, 2)) == 1), "three chipped rubies combine into one flawed ruby")
	_check(Sfx.inst != null and int(Sfx.inst.started.get("card", 0)) > 0, "the jeweller's work has its own sound")
	await _press("close")
	await _frames(2)

	# Trainer, sheet, bag.
	await town.open_station("trainer")
	await _frames(3)
	_check(await _until(func() -> bool: return not _shell.trial.is_empty()), "the trainer reads THE CLASS TRIAL for the job's terms")
	await _frames(2)
	await _shot("16_trainer")
	_check(_shell.panel_of("TrainerPanel") != null, "the trainer opens")
	_check(int(_shell.hero.get("job", -1)) == GameNames.NO_JOB and int(_shell.hero.get("class", 0)) != 0, "a new hero has a class and no job, so the trainer shows the job's terms: job %d class %d" % [int(_shell.hero.get("job", -1)), int(_shell.hero.get("class", 0))])
	await _press("close")
	await _frames(2)
	# THE CLASS TRIAL's station: what it asks, where she stands, and ENTER waits for class level 10.
	await town.open_station("trial")
	var trial: TrialPanel = _shell.panel_of("TrialPanel") as TrialPanel
	_check(trial != null, "the class trial's station opens")
	_check(await _until(func() -> bool: return not _shell.trial.is_empty() and not trial.busy), "it reads the trial for her")
	_check(int(_shell.trial["level"]) == 10 and not bool(_shell.trial["passed"]), "the trial asks class level 10 and she has not passed it")
	_check(trial.level_label.text == "YOU ARE LEVEL 1: COME BACK AT LEVEL 10" and trial.enter_btn.disabled, "a level-1 hero is told to come back at 10: " + trial.level_label.text)
	_check(trial.job_label.text.contains("THE TRAINER ASKS") and trial.job_label.text.contains("COIN"), "the job's price is shown: " + trial.job_label.text)
	var refused: Dictionary = await _shell.act(WorldWire.vault_open(_shell.hero_id(), WorldWire.TRIAL_VAULT, 0))
	_check(Shell.error_text(refused).contains("FROM CLASS LEVEL 10"), "the gateway refuses her in words too: " + Shell.error_text(refused))
	await _frames(2)
	await _shot("16b_trial")
	await _press("close")
	await _frames(2)
	town.open_sheet()
	await _frames(3)
	await _shot("17_sheet")
	var sheet: SheetPanel = _shell.panel_of("SheetPanel") as SheetPanel
	_check(sheet != null and sheet.has_hit("tab:%d" % SheetPanel.T_GATHERING), "the sheet opens on its attributes, with a page each for bonuses, skills and gathering")
	await _press("close")
	town.open_bag()
	await _frames(3)
	var bag: BagPanel = _shell.panel_of("BagPanel") as BagPanel
	var worn_item: Dictionary = _shell.items_at(GameNames.PLACE_BAG)[0]
	await bag.equip(int(worn_item["id"]))
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_WORN).size() == 1), "an item is worn")
	await _frames(2)
	await _shot("18_bag")
	await _press("close")
	await _frames(2)
	# One settings panel in town and in the field: it opens on the tab last looked at (DISPLAY, from the title), the
	# same tabs and buttons in both, FLEE grey here.
	var town_set: SettingsPanel = _shell.open_panel(SettingsPanel.new()) as SettingsPanel
	await _frames(3)
	_check(town_set.where() == "town" and town_set.tab == SettingsPanel.TAB_DISPLAY, "the town's settings open on the tab last looked at")
	await _press("tab:%d" % SettingsPanel.TAB_SOUND)
	await _frames(3)
	var town_ids: PackedStringArray = town_set.hit_ids()
	_check(not await _press("flee") and town_set.applies("heroes") and town_set.applies("logout"), "in town FLEE is grey; LEAVE TOWN and LOG OUT are not")
	await _shot("19_settings_in_town")
	await _press("resume")
	await _frames(2)
	# The debug menu (job D1): F10 in a test build; this gateway runs --dev-grant, so the server serves the cheat.
	var f10 := InputEventKey.new()
	f10.pressed = true
	f10.keycode = KEY_F10
	f10.physical_keycode = KEY_F10
	town.on_key(f10)
	await _frames(3)
	_check(_shell.panel_of("DebugPanel") != null, "F10 opens the debug menu in a test build")
	var coin_before: int = _shell.coin()
	await _press("c10k")
	_check(await _until(func() -> bool: return _shell.coin() == coin_before + 10000), "the debug menu's coin cheat is served by a test server")
	# A class level: its point is spent on the sheet over the field below (rules 2).
	var unspent_before: int = int(_shell.hero.get("unspent", 0))
	await _press("lv1")
	_check(await _until(func() -> bool: return int(_shell.hero.get("unspent", 0)) == unspent_before + 1), "the debug menu's class level brings a point")
	await _frames(3)
	await _shot("19b_debug")
	await _press("close")
	await _frames(2)

	await _life(town)
	await _stable(town)

	# The field gate.
	await town.open_station("gate")
	await _frames(3)
	await _shot("20_gates")
	await _press("field:0")
	_check(await _until(func() -> bool: return _shell.in_field and _shell.field_client != null), "a ticket hands her to the field client")
	var client: Node = _shell.field_client
	# The test runs with --shots for its own screenshots: the field must not read it as the bare client's scripted bot.
	_check(not bool(client.get("_bot")) and str(client.get("_shots_dir")).is_empty(), "the shell's field is played by her keys, not the scripted bot")
	var joined: bool = await _until(func() -> bool: return not is_instance_valid(client) or int(client.link.counters().get("ticks_applied", 0)) > 40, 20.0)
	_check(joined and is_instance_valid(client), "the field client joined with the ticket and ran 40 ticks")
	# Checked right after joining, before idling: the screens are hidden while the outing lasts.
	_check(not _shell.layer.visible or not _shell.in_field, "the shell's screens are hidden in the field")
	if not _field_alive(client, "after joining"):
		return
	await _frames(20)
	if not _field_alive(client, "while idling 20 frames"):
		return
	await _shot("21_field")
	# A second way in while she is out is ignored (the double load of 12 Dec 2026).
	_check(_shell.field_busy() and await _shell.go_field(0) == "" and _shell.field_client == client, "a second ENTER while the field is open loads nothing")
	# Esc opens the settings over the field, the town's own panel, and never leaves by itself (25 Nov, the playbot:
	# one Esc lost half the haul; since 12 Dec fleeing is a death, and FLEE asks twice: see _flee).
	_tap_key(KEY_ESCAPE)
	await _frames(3)
	var field_set: SettingsPanel = client._settings
	_check(_shell.in_field and _shell.field_client == client and field_set != null, "Esc in the field opens the settings and does not leave")
	if field_set == null:
		_finish()
		return
	_check(field_set.where() == "field" and field_set.tab == SettingsPanel.TAB_SOUND, "the field's settings open on the tab the town's was left on")
	_check(field_set.hit_ids() == town_ids, "the field's settings hold the town's rows and buttons, one for one")
	_check(field_set.applies("flee") and not field_set.press("heroes") and not field_set.press("logout"), "in the field FLEE is alive; LEAVE TOWN and LOG OUT are grey")
	_check(field_set.get_global_transform_with_canvas().get_scale().is_equal_approx(Vector2(0.5, 0.5)), "the panel is drawn at half size: the town's 960 x 540 in the field's 480 x 270")
	var music0: float = ShellSettings.music
	_check(field_set.press("step:music:-1") and is_equal_approx(ShellSettings.music, clampf(snappedf(music0 - 0.1, 0.05), 0.0, 1.0)), "the field's MUSIC bar turns the music down")
	# The mouse reaches a button of the half-size panel where it is drawn.
	var sp_at: Vector2 = root.get_final_transform() * (field_set.get_global_transform_with_canvas() * (field_set._hit_by_id("tab:0")["rect"] as Rect2).get_center())
	var mm := InputEventMouseMotion.new()
	mm.position = sp_at
	mm.global_position = sp_at
	Input.parse_input_event(mm)
	await _frames(3)
	_check(field_set.hover_id == "tab:0", "the mouse reaches the field's settings (%s)" % field_set.hover_id)
	await _shot("21b_field_settings")
	ShellSettings.music = music0
	field_set.press("tab:%d" % SettingsPanel.TAB_GAME)
	await _frames(2)
	_check(field_set.press("zoom:4") and int(client.get("_zoom")) == 6, "FIELD ZOOM in the settings moves the field's camera at once")
	await _shot("21c_field_settings_game")
	field_set.press("zoom:0")
	_tap_key(KEY_ESCAPE)
	await _frames(3)
	_check(not client.settings_open() and _shell.in_field, "Esc again shuts the settings and she is still in the field")
	if not _field_alive(client, "during the field shot"):
		return
	await _field_sheet(client)
	if not _field_alive(client, "after the sheet over the field"):
		return
	_check(not _shell.layer.visible, "the shell's screens are hidden in the field")
	_check(int(client.link.counters().get("hash_checks_failed", 0)) == 0, "no hash check failed in the field")
	# Zoom: the wheel and - step out past the keys' furthest (4), + and the wheel step in again.
	_tap_key(KEY_3)
	await _frames(2)
	_check(int(client.get("_zoom")) == 4, "3 is the keys' furthest zoom")
	_tap_key(KEY_MINUS)
	await _frames(2)
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(2)
	_check(int(client.get("_zoom")) == 8, "- and the wheel zoom out to 6 and 8 (%d)" % int(client.get("_zoom")))
	await _frames(20)
	await _shot("21d_field_zoom_8")
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _frames(2)
	_check(int(client.get("_zoom")) == 6, "the wheel zooms in again")
	# The field map: the wheel and + - zoom it instead while it is open, a drag slides it.
	_tap_key(KEY_M)
	await _frames(3)
	var fmap: FieldMap = client._map
	_check(fmap.visible and is_equal_approx(fmap.zoom, 1.0), "M opens the field map on the whole field")
	_tap_key(KEY_EQUAL)
	await _frames(2)
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _frames(2)
	_check(is_equal_approx(fmap.zoom, 4.0) and int(client.get("_zoom")) == 6, "+ and the wheel zoom the open map, not the field")
	await _frames(10)
	await _shot("21e_field_map_zoom_4")
	var mc: Vector2 = fmap.centre
	fmap.pan_px(Vector2(-12, 0))
	_check(not fmap.follows and fmap.centre.x < mc.x, "a drag slides the map")
	_tap_key(KEY_M)
	await _frames(2)
	_tap_key(KEY_1)
	await _frames(2)
	_check(not fmap.visible and int(client.get("_zoom")) == 1, "M shuts the map; 1 is the closest zoom")
	# The gate (the double load of 12 Dec 2026): south at the gate does not leave; it asks. First away from it,
	# as she may have appeared inside its ring, where her yes is not taken.
	client.script_move = 7
	_check(await _until(func() -> bool: return not _shell.in_field or bool(client.get("_gate_armed")), 20.0) and _shell.in_field, "a few steps north and she is clear of the gate")
	client.script_move = 3
	_check(await _until(func() -> bool: return not _shell.in_field or bool(client.get("_gate_asking")), 30.0) and _shell.in_field, "walking south to the gate, the gate asks")
	await _frames(40)
	_check(_shell.in_field and _shell.field_client == client and bool(client.get("_gate_asking")), "holding south at the gate does not leave")
	await _shot("21f_gate_asks")
	await _until(func() -> bool: return client.can_leave(client._now()), 5.0)
	_tap_key(KEY_F)
	_check(await _until(func() -> bool: return not _shell.in_field, 60.0), "her yes (the interact key) and south end the outing by the gate")
	_check(int(_shell.last_outing.get("left", 9)) == 0, "she left by the gate: %s" % str(_shell.last_outing))
	_check(_shell.field_busy() and await _shell.go_field(0) == "" and not _shell.in_field, "ENTER while the town loads after an outing loads nothing")
	_check(await _until(func() -> bool: return _shell.base_name == "town" and _shell.panel_of("OutingPanel") != null, 15.0), "she is back in town with her outing shown")
	await _frames(3)
	await _shot("22_back_in_town")
	_check(_shell.layer.visible and _shell.hero_id() != 0, "the shell is back")
	await _press("close")
	await _frames(2)
	if not await _flee():
		_finish()
		return
	await _gems()
	await _debug_top()
	await _press("leave")
	_check(await _until(func() -> bool: return _shell.base_name == "hero_list"), "she can go back to the hero list")
	_finish()



## The life skills in the village (docs/realm/life.md): the debug kit's fish, ore and essence through the hearth,
## The stable master's: the COMMON beasts sold for coin, a mount and a pet chosen, nothing rarer for sale; in town
## the mount comes while she stands, the snapshot shows her in the saddle and her pet at her heel.
func _stable(town: TownScreen) -> void:
	var plaza: Array[Dictionary] = HomeMap.stations_for([HomeMap.PLAZA, 0])
	_check(not TownMap.station("stable", plaza).is_empty() and TownScreen.STATION_PANELS.has("stable"), "the village has the stable")
	var no_mount: Dictionary = await _shell.link.call_req(StableWire.ride(_shell.hero_id()))
	_check(int(no_mount["t"]) == GwWire.R_ERR, "with no mount, the ride key is refused")
	await town.open_station("stable")
	var stable: StablePanel = _shell.panel_of("StablePanel") as StablePanel
	_check(stable != null and stable.at_station and stable.title == "THE STABLE MASTER", "the stable master's panel opens")
	_check(await _until(func() -> bool: return not stable.st.is_empty()), "it reads her stable")
	_check((stable.st["owned"] as Array).is_empty(), "a new account's stable is empty")
	var coin0: int = _shell.coin()
	var pony: Dictionary = BeastArt.mount_row(1)
	await _press("b:%d" % int(pony["beast"]))
	await _press("buy")
	_check(await _until(func() -> bool: return stable.owns(int(pony["beast"]))), "the PIT PONY is bought")
	await _shell.refresh_all()
	_check(_shell.coin() == coin0 - int(pony["n"]), "for its price (%d)" % (coin0 - _shell.coin()))
	var cat: Dictionary = BeastArt.pet_row(1)
	await _press("b:%d" % int(cat["beast"]))
	await _press("buy")
	_check(await _until(func() -> bool: return stable.owns(int(cat["beast"]))), "and the BARN CAT")
	await _press("use")
	_check(await _until(func() -> bool: return int(stable.st["pet"]) == 1), "the cat walks with her")
	await _press("b:%d" % int(pony["beast"]))
	await _press("use")
	_check(await _until(func() -> bool: return int(stable.st["mount"]) == 1), "the pony is her mount")
	var elite: Dictionary = await _shell.link.call_req(StableWire.buy(_shell.hero_id(), int(BeastArt.mount_row(2)["beast"])))
	_check(int(elite["t"]) == GwWire.R_ERR, "the stable master does not sell an elite's mount")
	await _press("b:%d" % int(BeastArt.mount_row(6)["beast"]))
	await _frames(3)
	await _shot("52_stable")
	await _press("close")
	await _frames(2)
	await town.ride()
	var riding := func() -> bool:
		var m: Dictionary = town.members.get(town.me, {})
		return int(m.get("beasts", 0)) & 0xFF == 1 and int(m.get("beasts", 0)) >> 8 == 1
	_check(await _until(riding, 10.0), "in town her pony comes and the snapshot has her in the saddle, the cat at her heel")
	await _frames(20)
	await _shot("53_town_riding")
	await town.ride()
	_check(await _until(func() -> bool: return int(town.members.get(town.me, {}).get("beasts", 0)) & 0xFF == 0, 10.0), "the ride key again: she is down")


## The life skills in the village (docs/realm/life.md): the debug kit's fish, ore and essence through the hearth,
## the furnace and its anvil, the binding stone and the jetty, each a panel that asks the gateway.
func _life(town: TownScreen) -> void:
	var plaza: Array[Dictionary] = HomeMap.stations_for([HomeMap.PLAZA, 0])
	for sid in ["jetty", "hearth", "forge", "altar"]:
		_check(not TownMap.station(sid, plaza).is_empty() and TownScreen.STATION_PANELS.has(sid), "the village has the station %s" % sid)
	var kit: Dictionary = await _shell.link.call_req(GwWire.cheat(_shell.hero_id(), GwWire.CHEAT_LIFE_KIT, 0))
	_check(int(kit["t"]) == GwWire.R_CHEAT, "a test server serves the life kit")
	await _shell.refresh_all()
	var bag: int = GameNames.PLACE_BAG
	_check(GameNames.stack_name(LifeNames.raw_fish_kind(0)) == "RAW MUD LOACH" and GameNames.stack_name(LifeNames.cooked_kind(2)) == "COOKED DITCH CARP" and GameNames.stack_name(LifeNames.ore_kind(0)) == "DULL COPPER ORE" and GameNames.stack_name(LifeNames.bar_kind(1)) == "HANGMAN'S TIN BAR" and GameNames.stack_name(LifeNames.essence_kind()) == "ESSENCE OF THE DEAD" and GameNames.stack_name(LifeNames.bound_kind(0)) == "RUNE OF FLIGHT", "the life goods are named from the core's tables")
	_check(UiArt.has_file("stack_" + LifeNames.icon_name(LifeNames.raw_fish_kind(13))) and UiArt.has_file("stack_" + LifeNames.icon_name(LifeNames.cooked_kind(0))) and UiArt.has_file("stack_" + LifeNames.icon_name(LifeNames.bar_kind(5))) and UiArt.has_file("stack_" + LifeNames.icon_name(LifeNames.bound_kind(3))) and LifeNames.icon_name(GameNames.KIND_EMBERS) == "", "and each wears its own picture")

	# The skills page, from the town's own button.
	await _press("life")
	var page: SkillsPanel = _shell.panel_of("SkillsPanel") as SkillsPanel
	_check(page != null and await _until(func() -> bool: return page.have_xp), "SKILLS opens HEARTHCRAFT, the seven crafts")
	await _frames(2)
	await _shot("12a_life_skills")
	await _press("close")
	await _frames(2)

	# The hearth: the loach cooks (some may burn), the carp too; the perch asks COOKING 5.
	await town.open_station("hearth")
	var cook: CookPanel = _shell.panel_of("CookPanel") as CookPanel
	_check(cook != null and await _until(func() -> bool: return cook.have_xp), "the hearth opens and knows her skills")
	await _press("fish:1")
	await _frames(2)
	_check(not cook.has_hit("cook:1"), "RIVER PERCH asks COOKING 5: no button cooks it at level 1")
	await _press("fish:0")
	await _frames(2)
	await _shot("12b_hearth")
	var raw0: int = _shell.stack_count(bag, LifeNames.raw_fish_kind(0))
	await _press("cook:all")
	_check(await _until(func() -> bool: return cook.result.begins_with("COOKED")), "the hearth answers: %s%s" % [cook.result, cook.toast_text])
	var cooked: int = _shell.stack_count(bag, LifeNames.cooked_kind(0))
	_check(raw0 == 8 and _shell.stack_count(bag, LifeNames.raw_fish_kind(0)) == 0 and cooked <= raw0 and cook.xp[LifeNames.COOKING] == cooked * int(LifeNames.fish(0)["xp"]), "eight loach went on the fire, %d came off cooked, each worth its XP (%s)" % [cooked, cook.result])
	await _shot("12c_hearth_cooked")
	await _press("close")
	await _frames(2)

	# The furnace: twelve copper bars from twenty-four ore, then a weapon from four of them.
	await town.open_station("forge")
	var forge: ForgePanel = _shell.panel_of("ForgePanel") as ForgePanel
	_check(forge != null and await _until(func() -> bool: return forge.have_xp), "the furnace opens")
	await _press("metal:1")
	await _frames(2)
	_check(not forge.has_hit("smelt:1"), "HANGMAN'S TIN asks SMITHING 10")
	await _press("metal:0")
	await _frames(2)
	await _shot("12d_furnace_smelt")
	await _press("smelt:all")
	# The bag is fresh before the panel has read the reply: wait for both.
	_check(await _until(func() -> bool: return _shell.stack_count(bag, LifeNames.bar_kind(0)) == 12 and not forge.result.is_empty()), "twenty-four ore smelt into twelve bars: %s%s" % [forge.result, forge.toast_text])
	_check(_shell.stack_count(bag, LifeNames.ore_kind(0)) == 0 and forge.result.begins_with("SMELTED 12 DULL COPPER BARS"), "the ore is gone and the furnace says so: %s" % forge.result)
	await _press("tab:%d" % ForgePanel.T_FORGE)
	await _press("piece:2")
	await _frames(2)
	_check(not forge.has_hit("forge") or not forge._hit_by_id("forge").get("enabled", true), "a body piece asks more SMITHING than she has")
	await _press("piece:0")
	await _frames(2)
	await _shot("12e_furnace_forge")
	var items0: int = _shell.items_at(bag).size()
	var coin0: int = _shell.coin()
	await _press("forge")
	_check(await _until(func() -> bool: return forge.last_item != 0 and not _shell.item_by_id(forge.last_item).is_empty()), "the anvil makes a piece: %s%s" % [forge.result, forge.toast_text])
	var made: Dictionary = _shell.item_by_id(forge.last_item)
	_check(not made.is_empty() and int(made["gear_slot"]) == 0 and int(made["rarity"]) >= 1 and int(made["base"]) == forge.base_of(0) and int(made["level"]) == forge.item_level(), "it is the weapon of her class, UNCOMMON or better, of her level: %s" % str(made))
	_check(_shell.items_at(bag).size() == items0 + 1 and _shell.stack_count(bag, LifeNames.bar_kind(0)) == 12 - LifeNames.forge_bars(0) and _shell.coin() == coin0 - LifeNames.forge_coin(forge.item_level()), "it took its bars and its coin")
	_check(forge.level_of(LifeNames.SMITHING) == 2, "twelve bars and a weapon made her SMITHING 2 (%d XP)" % forge.xp[LifeNames.SMITHING])
	await _frames(2)
	await _shot("12f_furnace_made")
	await _press("close")
	await _frames(2)

	# The binding stone: sixteen essence bind four runes of flight; the rune of stone asks RUNECRAFT 20.
	await town.open_station("altar")
	var bind: BindPanel = _shell.panel_of("BindPanel") as BindPanel
	_check(bind != null and await _until(func() -> bool: return bind.have_xp), "the binding stone opens")
	await _press("rune:1")
	await _frames(2)
	_check(not bind.has_hit("bind:1"), "RUNE OF STONE asks RUNECRAFT 20")
	await _press("rune:0")
	await _frames(2)
	await _shot("12g_binding_stone")
	await _press("bind:all")
	_check(await _until(func() -> bool: return _shell.stack_count(bag, LifeNames.bound_kind(0)) == 4 and not bind.result.is_empty()), "sixteen essence bind four runes of flight: %s%s" % [bind.result, bind.toast_text])
	_check(_shell.stack_count(bag, LifeNames.essence_kind()) == 0 and bind.level_of(LifeNames.RUNECRAFT) == 2, "the essence is spent and her RUNECRAFT rose")
	await _press("close")
	await _frames(2)

	# The jetty (rules 6, fishing): a cast, the wait, the bite struck in time, the reel played out, a fish; a strike
	# too soon and a bite let go are misses, and after two in a row she reels in and waits.
	await town.open_station("jetty")
	var fish: FishPanel = _shell.panel_of("FishPanel") as FishPanel
	_check(fish != null and await _until(func() -> bool: return fish.have_xp), "the jetty opens")
	var loach0: int = _shell.stack_count(bag, LifeNames.raw_fish_kind(0)) + _shell.stack_count(bag, LifeNames.raw_fish_kind(1))
	await _press("cast")
	_check(await _until(func() -> bool: return fish.line == FishPanel.Line.WAIT, 10.0), "her line goes out")
	await _frames(20)
	await _shot("12h_jetty")
	# Struck at once, as the STRIKE button does (a press through the mouse takes frames a busy box may not have
	# inside the one-second window). A box so busy that one frame outlasts the window misses honestly: she tries
	# again, up to four bites.
	var hooked: bool = false
	for _attempt in 4:
		if not fish.fishing:
			await _press("cast")
		if not await _until(func() -> bool: return fish.line == FishPanel.Line.BITE, 15.0):
			break
		_check(fish.has_hit("cast"), "STRIKE is on the panel")
		fish.press_body("cast")
		await _until(func() -> bool: return fish.line == FishPanel.Line.REEL or fish.line == FishPanel.Line.NONE or fish.line == FishPanel.Line.WAIT, 5.0)
		if fish.line == FishPanel.Line.REEL:
			hooked = true
			break
	_check(hooked, "struck in time: a fish is on and the reel begins: %s" % str(fish.notes))
	fish.steady = true
	_check(await _until(func() -> bool: return fish.steps >= 40, 5.0), "the reel runs")
	await _shot("12h3_jetty_reel")
	_check(await _until(func() -> bool: return fish.caught > 0, 25.0), "a reel played out lands the fish: %s" % str(fish.notes))
	fish.steady = false
	_check(await _until(func() -> bool: return _shell.stack_count(bag, LifeNames.raw_fish_kind(0)) + _shell.stack_count(bag, LifeNames.raw_fish_kind(1)) == loach0 + fish.caught, 5.0) and fish.xp[LifeNames.FISHING] > 0, "it is in her bag and taught her FISHING")
	await _shot("12i_jetty_caught")
	# She casts again by herself; a strike before the bite scares the fish off.
	_check(await _until(func() -> bool: return fish.line == FishPanel.Line.WAIT, 10.0), "she casts again by herself after a catch")
	await _press("cast")
	_check(await _until(func() -> bool: return fish.misses == 1, 5.0) and String(fish.notes.back()[0]).begins_with("TOO SOON"), "too soon: %s" % str(fish.notes))
	# The next bite is let go: two misses in a row and the line goes slack; she waits for you.
	_check(await _until(func() -> bool: return fish.line == FishPanel.Line.BITE, 15.0), "the next fish bites")
	_check(fish.notes_at_cast == fish.notes.size(), "the miss before this cast is not shown under the line now out: %d of %d" % [fish.notes_at_cast, fish.notes.size()])
	await _shot("12h2_jetty_bite")
	_check(await _until(func() -> bool: return not fish.fishing, 20.0), "a bite let go: she stops after two misses")
	_check(fish.misses >= 2 and fish.line == FishPanel.Line.NONE and String(fish.notes.back()[0]).begins_with("THE LINE WENT SLACK"), "the line went slack: %s" % str(fish.notes))
	await _frames(3)
	await _shot("12j_jetty_slack")
	await _press("close")
	await _frames(2)

	# The merchant buys what she made, and the belt takes a cooked fish or a rune.
	_check(MerchantPanel.pays_for_stack(LifeNames.bar_kind(0)) == LifeNames.sell_price(LifeNames.bar_kind(0)) and LifeNames.sell_price(LifeNames.bar_kind(0)) > 0 and MerchantPanel.pays_for_stack(LifeNames.bound_kind(0)) == 0, "the merchant buys bars by the piece, never a bound rune")
	var belt: Array = (_shell.hero.get("belt", [0, 0, 0]) as Array).duplicate()
	belt[2] = LifeNames.bound_kind(0)
	var set_r: Dictionary = await _shell.link.call_req(GwWire.set_belt(_shell.hero_id(), belt))
	_check(int(set_r["t"]) != GwWire.R_ERR, "a bound rune goes on the belt: %s" % str(set_r))
	await _shell.refresh_all()

## Gems, sockets and a PRISMATIC item (rules section 9) and the stat sheet's pages (section 2), on the test server's
## cheats: she is raised to level 60 and given gems of every kind and a PRISMATIC weapon, which the whole realm is
## told of in its own colours; the jeweller sets four gems in it; she wears it; and the sheet's totals are the
## gateway's own, equal to what the tooltips say her gear adds.
func _gems() -> void:
	var hero: int = _shell.hero_id()
	var town: TownScreen = _shell.base as TownScreen
	_check(town != null and _shell.top() == town, "she stands in town with no screen open")
	for c in [[GwWire.CHEAT_LEVELS, 60], [GwWire.CHEAT_COIN, 1000000], [GwWire.CHEAT_GEMS, (1 << 8) | 3], [GwWire.CHEAT_GEMS, (3 << 8) | 3], [GwWire.CHEAT_GEMS, (5 << 8) | 3]]:
		var r: Dictionary = await _shell.act(GwWire.cheat(hero, int(c[0]), int(c[1])))
		_check(int(r["t"]) == GwWire.R_CHEAT, "the test server serves cheat %d: %s" % [int(c[0]), Shell.error_text(r)])
	# The debug menu's own button gives the weapon; the realm's line comes back to her too, in the turning colours.
	await _shell.refresh_all()
	_shell.open_panel(DebugPanel.new())
	await _frames(3)
	await _press("prismw")
	_check(await _until(func() -> bool: return not _bag_of(_shell, GameNames.PRISMATIC).is_empty()), "the PRISMATIC weapon is in her bag")
	var prism: Dictionary = _bag_of(_shell, GameNames.PRISMATIC)
	var said: String = "%s FOUND A PRISMATIC %s IN THE WORLD'S EDGE" % [String(_shell.hero["name"]).to_upper(), GameNames.base_name(int(prism["base"]))]
	_check(await _until(func() -> bool: return _shell.top().toast_prismatic and _shell.top().toast_text == said, 10.0), "the realm is told who found what, in the prismatic colours: '%s'" % _shell.top().toast_text)
	await _shot("41_prismatic_found")
	await _press("close")
	_check(int(_shell.hero["level"]) == 60 and (prism["lines"] as Array).size() == 6 and int(prism["sockets"]) == 4 and int(prism["gear_slot"]) == 0 and int(prism["level"]) == 60, "a PRISMATIC weapon of level 60 holds all six attributes and four sockets: %s" % str(prism))
	# The bag: its cell turns through the colours and the tooltip says PRISMATIC. A second find, of a body piece,
	# comes while the bag is open: the realm's line is said over whatever screen she is in.
	await _hush()
	town.open_bag()
	await _frames(3)
	var second: Dictionary = await _shell.act(GwWire.cheat(hero, GwWire.CHEAT_PRISMATIC, 3))
	_check(int(second["t"]) == GwWire.R_CHEAT, "the test server gives a PRISMATIC body piece: %s" % Shell.error_text(second))
	await _shell.refresh_all()
	_check(await _until(func() -> bool: return _shell.top().toast_prismatic and _shell.top().toast_text.contains("FOUND A PRISMATIC"), 10.0), "the realm's line is said over the open bag: '%s'" % _shell.top().toast_text)
	var body_found: Array = _shell.items_at(GameNames.PLACE_BAG).filter(func(it: Dictionary) -> bool: return int(it["rarity"]) == GameNames.PRISMATIC and int(it["gear_slot"]) == 2)
	_check(body_found.size() == 1 and int(body_found[0]["sockets"]) == 4 and (body_found[0]["lines"] as Array).size() == 6, "a PRISMATIC body piece of level 60 has six attributes and four sockets")
	_check(await _mouse_reaches("it:%d" % int(prism["id"])), "the mouse rests on the weapon in the bag")
	await _shot("42_bag_prismatic")
	await _press("close")
	await _frames(2)
	# The smith will not draw a PRISMATIC item's lines again.
	await town.open_station("smith")
	await _press("it:%d" % int(prism["id"]))
	await _press("tab:2")
	await _frames(3)
	_check(not _shell.top().has_hit("do"), "the smith offers no reroll of a PRISMATIC item")
	var no_reroll: Dictionary = await _shell.act(GwWire.hero_item(GwWire.T_REROLL, hero, int(prism["id"])))
	_check(int(no_reroll["t"]) == GwWire.R_ERR, "and the gateway refuses one")
	await _press("close")
	await _frames(2)
	# The jeweller: four gems of four kinds in its four sockets, each saying what it adds in a weapon.
	await town.open_station("jeweller")
	await _frames(3)
	var jeweller: JewellerPanel = _shell.panel_of("JewellerPanel") as JewellerPanel
	await _press("it:%d" % int(prism["id"]))
	var set_in: Array[int] = [GameNames.gem_kind(0, 5), GameNames.gem_kind(2, 5), GameNames.gem_kind(6, 5), GameNames.gem_kind(1, 3)]
	for i in set_in.size():
		await _press("gem:%d" % set_in[i])
		await _press("fill:%d" % i)
		_check(await _until(func() -> bool: return int(_shell.item_by_id(int(prism["id"]))["socketed"][i]) == set_in[i]), "socket %d takes %s: %s" % [i + 1, GameNames.stack_name(set_in[i]), jeweller.toast_text])
	_check(await _mouse_reaches("gem:%d" % GameNames.gem_kind(4, 5)), "the mouse rests on a gem she carries")
	await _shot("43_jeweller_four_sockets")
	await _press("tab:1")
	await _frames(3)
	await _shot("44_jeweller_combine")
	await _press("close")
	await _frames(2)
	# A gem's quality asks for an item level: a PERFECT gem is refused in a piece of level 1, in words.
	var low: Dictionary = await _shell.act(GwWire.cheat(hero, GwWire.CHEAT_KIT, 0))
	_check(int(low["t"]) == GwWire.R_CHEAT, "the test kit gives a rare of level 1")
	await _shell.refresh_all()
	var rare: Dictionary = _bag_of(_shell, 2)
	var too_fine: Dictionary = await _shell.act(GwWire.socket(hero, int(rare["id"]), 0, GameNames.gem_kind(3, 5)))
	_check(int(too_fine["t"]) == GwWire.R_ERR and int(_shell.item_by_id(int(rare["id"]))["socketed"][0]) == 0, "a PERFECT gem does not fit gear of item level 1: " + Shell.error_text(too_fine))
	# The merchant buys gems by quality.
	await town.open_station("merchants")
	var merch: MerchantPanel = _shell.panel_of("MerchantPanel") as MerchantPanel
	_check(await _until(func() -> bool: return not merch.offers.is_empty()), "the merchant sets out his wares")
	await _press("tab:1")
	var coin0: int = _shell.coin()
	var chipped: int = GameNames.gem_kind(5, 1)
	_check(await _wheel_to(merch, "stk:%d" % chipped), "the wheel turns his list of what he buys to her chipped amber")
	await _press("stk:%d" % chipped)
	await _press("sellstk:1")
	_check(await _until(func() -> bool: return _shell.coin() == coin0 + MerchantPanel.pays_for_stack(chipped)), "the merchant pays %d coin for a chipped amber: %s" % [MerchantPanel.pays_for_stack(chipped), merch.last_result])
	await _press("close")
	await _frames(2)
	# She wears it: the sheet's totals are the gateway's, and they are what the tooltip's lines add up to.
	town.open_bag()
	await _frames(3)
	var bag: BagPanel = _shell.panel_of("BagPanel") as BagPanel
	await bag.equip(int(prism["id"]))
	_check(await _until(func() -> bool: return int(_shell.item_by_id(int(prism["id"])).get("place", 0)) == GameNames.PLACE_WORN), "she wears the PRISMATIC weapon")
	await _frames(3)
	_check(await _mouse_reaches("wornit:%d" % int(prism["id"])), "the mouse rests on it where it is worn")
	await _hush()
	await _shot("45_bag_worn_prismatic")
	await _press("close")
	await _frames(2)
	# Everything she wears counts: the weapon and the level 1 piece (with its chipped ruby) she put on before.
	var points: Array[int] = [0, 0, 0, 0, 0, 0]
	var bonus: Array[int] = []
	bonus.resize(GameNames.BONUSES)
	bonus.fill(0)
	for worn in _shell.items_at(GameNames.PLACE_WORN):
		for l in worn["lines"]:
			points[int(l[0])] += int(l[1]) * (100 + 3 * int(worn.get("plus", 0))) / 100
		for k in worn["socketed"]:
			if int(k) == 0:
				continue
			var adds: Array = GameNames.socket_adds(int(k), int(worn["gear_slot"]))
			if int(adds[0]) == 0:
				points[int(adds[1])] += int(adds[2])
			else:
				bonus[int(adds[1])] += int(adds[2])
	var same: bool = _shell.items_at(GameNames.PLACE_WORN).size() == 2
	for i in 6:
		same = same and _shell.gear_points(i) == points[i]
	for b in GameNames.BONUSES:
		same = same and _shell.gear_bonus(b) == bonus[b]
	_check(same and points[0] > points[2] and bonus[0] == 6 and bonus[1] == 10, "the sheet's gear totals are the gateway's and equal what the tooltip says (points %s gateway %s; bonus %s gateway %s)" % [str(points), str(_shell.inv["gear"]), str(bonus), str(_shell.inv["bonus"])])
	town.open_sheet()
	await _frames(3)
	var sheet: SheetPanel = _shell.panel_of("SheetPanel") as SheetPanel
	_check(sheet.attribute_total(_shell.hero, 0) == int(_shell.hero["stats"][0]) + int((GameNames.RACE_BONUS[int(_shell.hero["race"])] as Array)[0]) + points[0], "POWER's total is her points, her race's gift and her gear")
	await _mouse_reaches("tab:%d" % SheetPanel.T_ATTRIBUTES)
	await _hush()
	await _shot("46_sheet_attributes")
	# Her points are spent here, anywhere in town (Curtis, December): + sets them aside, UNDO drops them, CONFIRM
	# spends them on the server, which checks each.
	var unspent0: int = int(_shell.hero.get("unspent", 0))
	var power0: int = int(_shell.hero["stats"][0])
	_check(unspent0 >= 3 and sheet.has_hit("add:0") and not sheet.has_hit("confirm"), "with %d points to spend the sheet has + on her attributes and nothing to confirm yet" % unspent0)
	await _press("add:0")
	await _press("add:0")
	await _press("add:2")
	await _frames(2)
	_check(sheet.pending_total() == 3 and sheet.points_left(_shell.hero) == unspent0 - 3 and sheet.has_hit("confirm") and sheet.has_hit("sub:0"), "three points set aside, CONFIRM and - shown")
	await _hush()
	await _shot("46c_sheet_points_set_aside")
	await _press("undo")
	await _frames(2)
	_check(sheet.pending_total() == 0 and int(_shell.hero["unspent"]) == unspent0 and int(_shell.hero["stats"][0]) == power0, "UNDO spends nothing")
	await _press("add:0")
	await _press("add:0")
	await _press("confirm")
	_check(await _until(func() -> bool: return not sheet.busy and sheet.pending_total() == 0 and int(_shell.hero["stats"][0]) == power0 + 2 and int(_shell.hero["unspent"]) == unspent0 - 2), "CONFIRM spends them and nothing is left set aside: %s" % sheet.last_result)
	_check(await _mouse_reaches("wornit:%d" % int(prism["id"])), "the mouse rests on her weapon on the sheet")
	await _shot("46b_sheet_worn_tip")
	for page in [[SheetPanel.T_BONUSES, "47_sheet_bonuses"], [SheetPanel.T_SKILLS, "48_sheet_skills"], [SheetPanel.T_GATHERING, "49_sheet_gathering"]]:
		await _press("tab:%d" % int(page[0]))
		await _mouse_reaches("tab:%d" % int(page[0]))
		await _hush()
		await _shot(String(page[1]))
	await _press("close")
	await _frames(2)
	# The trainer says what a point and a skill do when the mouse rests on them.
	await town.open_station("trainer")
	await _frames(3)
	await _hush()
	_check(await _mouse_reaches("stat:0"), "the mouse rests on POWER at the trainer")
	await _shot("50_trainer_stat_tip")
	_check(await _mouse_reaches("skill:0"), "and on her first skill")
	await _shot("51_trainer_skill_tip")
	await _press("close")
	await _frames(2)


## The debug menu's WALK FAST and MAX HERO (Curtis, December): the test server serves both; MAX HERO leaves her a
## level 60 of her class's job in six PRISMATIC pieces, every socket holding a PERFECT gem, no point left to spend.
func _debug_top() -> void:
	var town: TownScreen = _shell.base as TownScreen
	_shell.open_panel(DebugPanel.new())
	await _frames(3)
	await _press("walk1")
	_check(await _until(func() -> bool: return DebugPanel.walk_fast and (_shell.top() as DebugPanel).last.contains("four times")), "WALK FAST is on")
	await _press("maxhero")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_WORN).size() == 6 and int(_shell.hero.get("job", GameNames.NO_JOB)) != GameNames.NO_JOB), "MAX HERO: six pieces worn and a job")
	var all_prism: bool = true
	for it in _shell.items_at(GameNames.PLACE_WORN):
		all_prism = all_prism and int(it["rarity"]) == GameNames.PRISMATIC and int(it["level"]) == 60
	_check(all_prism and int(_shell.hero["level"]) == 60 and int(_shell.hero.get("unspent", 0)) == 0, "every piece is PRISMATIC of level 60, every point spent")
	await _hush()
	await _shot("60_debug_max_hero")
	await _press("walk0")
	_check(await _until(func() -> bool: return not DebugPanel.walk_fast), "WALK FAST is off again")
	await _press("close")
	await _frames(2)
	town.open_sheet()
	await _frames(3)
	await _hush()
	await _shot("61_sheet_max_hero")
	await _press("close")
	await _frames(2)


## A second outing that ends with FLEE (rules 7): the settings' FLEE says what it costs and asks twice, she dies
## where she stands, and the town says where her gravestone stands and how long she has. False when the outing ended
## by itself.
func _flee() -> bool:
	# A stone from a fall on the first outing (rare: she only walks to the gate) would be joined on its own clock.
	var stood: bool = _shell.grave_secs() > 0
	# The town's screen is built anew each time she comes back from a field: the one from before is freed.
	var town: TownScreen = _shell.base as TownScreen
	_check(town != null, "she stands in the town before the second outing")
	if town == null:
		return false
	await town.open_station("gate")
	await _frames(3)
	await _press("field:0")
	_check(await _until(func() -> bool: return _shell.in_field and _shell.field_client != null), "a second ticket hands her to the field")
	var client: Node = _shell.field_client
	var joined: bool = await _until(func() -> bool: return not is_instance_valid(client) or int(client.link.counters().get("ticks_applied", 0)) > 40, 20.0)
	_check(joined and is_instance_valid(client), "she is in the field again")
	if not _field_alive(client, "before fleeing"):
		return false
	# A PRISMATIC find is told in the field too, in the turning colours (the test server's cheat finds her a charm).
	var found: Dictionary = await _shell.act(GwWire.cheat(_shell.hero_id(), GwWire.CHEAT_PRISMATIC, 6))
	_check(int(found["t"]) == GwWire.R_CHEAT, "the test server finds her a PRISMATIC charm in the field")
	_check(await _until(func() -> bool: return client._hud.notice_prismatic and client._hud.notice.contains("FOUND A PRISMATIC"), 10.0), "the field tells of a PRISMATIC find in its own colours: '%s'" % client._hud.notice)
	await _shot("22a_field_prismatic_found")
	if not _field_alive(client, "after the prismatic line"):
		return false
	_tap_key(KEY_ESCAPE)
	await _frames(3)
	var field_set: SettingsPanel = client._settings
	_check(field_set != null and field_set.applies("flee") and field_set.stones, "Esc opens the settings: FLEE is alive, and a field raises gravestones")
	if field_set == null:
		return false
	# The mouse on FLEE: what it costs stands over the buttons, in the grey line's place.
	var flee_at: Vector2 = root.get_final_transform() * (field_set.get_global_transform_with_canvas() * (field_set._hit_by_id("flee")["rect"] as Rect2).get_center())
	var mm := InputEventMouseMotion.new()
	mm.position = flee_at
	mm.global_position = flee_at
	Input.parse_input_event(mm)
	await _frames(3)
	_check(field_set.hover_id == "flee" and field_set.cost_lines().size() == 2 and field_set.cost_lines()[0].begins_with("FLEEING IS DYING WHERE YOU STAND"), "the mouse on FLEE: it says what fleeing costs (%s)" % str(field_set.cost_lines()))
	await _shot("22a_field_settings_flee")
	_check(field_set.press("flee") and field_set.armed == "flee" and client.settings_open() and _shell.in_field, "the first press on FLEE asks again and does not leave")
	await _frames(3)
	await _shot("22a_field_settings_flee_again")
	# QUIT GAME in a field is fleeing too: its first press only asks (the second would end the test's own game).
	_check(field_set.press("quit") and field_set.armed == "quit" and client.settings_open() and _shell.in_field and field_set.cost_lines()[0].begins_with("QUITTING HERE IS FLEEING"), "QUIT GAME in a field asks again and says it is fleeing")
	await _frames(3)
	await _shot("22a_field_settings_quit_again")
	_check(field_set.press("flee") and field_set.armed == "flee" and _shell.in_field, "FLEE after it starts its own question over")
	field_set.press("flee")
	_check(await _until(func() -> bool: return not _shell.in_field, 60.0), "the second press on FLEE flees")
	_check(int(_shell.last_outing.get("left", 9)) == 2 and int(_shell.last_outing.get("coin", -1)) == 0, "she fled and banked nothing: %s" % str(_shell.last_outing))
	_check(await _until(func() -> bool: return _shell.base_name == "town" and _shell.panel_of("OutingPanel") != null, 15.0), "she is back in town with her outing shown")
	_check(await _until(func() -> bool: return _shell.grave_secs() > 0, 10.0), "the town knows her gravestone stands")
	var lines: PackedStringArray = _shell.grave_lines()
	_check(lines.size() == 3 and lines[0] == "YOUR GRAVESTONE STANDS IN %s" % GameNames.FIELDS[0] and (stood or _shell.grave_secs() > 14 * 60), "it stands in the field she fled, for fifteen minutes: %s" % str(lines))
	await _frames(3)
	await _shot("22b_fled_back_in_town")
	await _press("close")
	await _frames(2)
	town = _shell.base as TownScreen
	_check(town != null, "she stands in the town after fleeing")
	if town == null:
		return false
	await town.open_station("gate")
	await _frames(3)
	await _shot("22c_gates_gravestone")
	await _press("close")
	await _frames(2)
	return true


# ---- the bank's tabs, the market, the post, the trade table and the world board (screens built from Controls)

## A bag item of a rarity (the dev kit gives one of each of the first three).
func _bag_of(sh: Shell, rarity: int) -> Dictionary:
	for it in sh.items_at(GameNames.PLACE_BAG):
		if int(it["rarity"]) == rarity:
			return it
	return {}


## True when a control inside `panel` holds the keyboard focus (so the screen can be worked without a mouse).
func _focused_in(panel: Control) -> bool:
	var f: Control = panel.get_viewport().gui_get_focus_owner()
	return f != null and panel.is_ancestor_of(f)


## Build mode in her own house: a click takes up the chair, R turns it a quarter, a click on an empty cell sets it
## down there; the turn is the server's and shows in the house's view.
func _build_mode(chair: int) -> void:
	var town: TownScreen = _shell.base as TownScreen
	await _press("build")
	_check(town.build, "BUILD puts her house in build mode")
	var from: int = HomeMap.cell_of(0, 3, 8)
	var to: int = HomeMap.cell_of(0, 4, 7)
	await HomeBuild.click(town, town.w2s(HomeMap.cell_px(from)))
	_check(town.build_pick == chair and town.build_house, "a click on the chair takes it up")
	await _press("b:turn")
	_check(await _until(func() -> bool: return int((_shell.house.get("turns", {}) as Dictionary).get(chair, 0)) == 1), "turned a quarter, and the house keeps the turn")
	await _frames(3)
	await _shot("26e_house_build")
	await HomeBuild.click(town, town.w2s(HomeMap.cell_px(to)))
	_check(await _until(func() -> bool: return _shell.house.get("items", []).any(func(i: Dictionary) -> bool: return int(i["id"]) == chair and int(i["slot"]) == to)), "set down on another cell: the same chair")
	_check(int((_shell.house.get("turns", {}) as Dictionary).get(chair, 0)) == 1, "still turned")
	await _press("b:done")
	_check(not town.build, "DONE leaves build mode")


## The tavern (food for RESTED, the talk, the tales) and the guild hall: rooms of their own, baked like the village.
func _tavern_and_hall() -> void:
	await _press("places")
	await _press("go:%d:0" % HomeMap.TAVERN)
	_check(await _until(func() -> bool: return _shell.place == [HomeMap.TAVERN, 0] and _shell.base is TownScreen), "she walks into the tavern")
	_check(Village.current() == "tavern", "the tavern is its baked room")
	await _frames(3)
	await _shot("27a_tavern_room")
	await (_shell.base as TownScreen).open_station("bar")
	var tav: TavernPanel = _shell.panel_of("TavernPanel") as TavernPanel
	_check(tav != null and await _until(func() -> bool: return tav.dishes.size() == 3), "the barkeep has three dishes")
	var coin_t: int = _shell.coin()
	await _press("eat:0")
	_check(await _until(func() -> bool: return int(_shell.rest.get("rested_ms", 0)) > 0 and _shell.coin() == coin_t - int(tav.dishes[0]["coin"])), "a meal is paid for and leaves her rested")
	await _frames(2)
	await _shot("27b_tavern_food")
	await _press("page:2")
	_check(await _until(func() -> bool: return tav.tales().size() == 2), "the storyteller has two tales tonight")
	await _frames(2)
	await _shot("27c_tavern_tales")
	await _press("close")
	await _press("places")
	await _press("go:%d:0" % HomeMap.GUILD_HALL)
	_check(await _until(func() -> bool: return _shell.place[0] == HomeMap.GUILD_HALL and _shell.base is TownScreen), "she walks into her guild's hall")
	_check(Village.current() == "hall", "the hall is its baked room")
	await _frames(3)
	await _shot("27d_guild_hall")
	await (_shell.base as TownScreen).open_station("guild")
	_check(_shell.panel_of("GuildPanel") != null, "the guild board opens the guild")
	await _press("close")


func _bank_tabs(bank: BankPanel, item: Dictionary) -> void:
	_check(_focused_in(bank), "the bank has keyboard focus on a control")
	# The gateway says how many tabs the account owns: one, the other seven locked, the second for 3,000 coin.
	_check(await _until(func() -> bool: return bank.tab_price > 0), "the bank reads the account's tabs")
	_check(bank.tabs_owned == 1 and bank.tabs_max == 8 and bank.tab_bar.tab_count == 8, "one tab owned of eight: %d of %d" % [bank.tabs_owned, bank.tabs_max])
	_check(bank.tab_bar.is_tab_disabled(1) and not bank.tab_bar.is_tab_disabled(0), "tab 2 is locked")
	_check(bank.buy_btn.text == "BUY TAB 2: 3,000 COIN", "the buy button names the price: " + bank.buy_btn.text)
	await _frames(2)
	await _shot("28a_bank_tab_locked")
	var coin0: int = _shell.coin()
	await _press("buy_tab")
	_check(await _until(func() -> bool: return bank.tabs_owned == 2), "tab 2 is bought: " + bank.toast_text)
	_check(await _until(func() -> bool: return _shell.coin() == coin0 - 3000), "for 3,000 coin from her bag (%d)" % _shell.coin())
	_check(not bank.tab_bar.is_tab_disabled(1) and bank.tab_bar.is_tab_disabled(2), "tab 2 opens, tab 3 stays locked")
	_check(bank.buy_btn.text == "BUY TAB 3: 12,000 COIN", "the next tab is dearer: " + bank.buy_btn.text)
	await _press("buy_tab")
	_check(await _until(func() -> bool: return bank.toast_text.contains("COSTS 12,000 COIN")), "a tab she cannot pay for is refused in words: " + bank.toast_text)
	_check(bank.tabs_owned == 2 and _shell.coin() == coin0 - 3000, "and nothing is bought")
	await _press("tab:1")
	_check(bank.tab == 1, "tab two is chosen")
	await _press("bagit:%d" % int(item["id"]))
	await _press("move")
	_check(await _until(func() -> bool: var b: Array[Dictionary] = _shell.items_at(GameNames.PLACE_BANK); return b.size() == 1 and int(b[0]["tab"]) == 1), "an item goes into tab 2: " + bank.toast_text)
	await _press("tab:0")
	_check(bank.bank_items.item_count == 0, "tab 1 does not list it")
	await _press("tab:1")
	_check(bank.bank_items.item_count == 1, "tab 2 lists it")
	await _frames(2)
	await _shot("28_bank_tabs")
	await _press("bankit:%d" % int(item["id"]))
	await _press("move")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BANK).is_empty() and _shell.items_at(GameNames.PLACE_BAG).size() == 3), "and she takes it out of tab 2 again")


## The friends server's sign-in (a gateway with --invite-file): a new name with a password is told it needs an
## invite code, signs in with one, signs out, is refused a wrong password and signs in with the right one with no
## code. Ends on a fresh sign-in screen, signed out.
func _friends_login() -> void:
	var login: LoginScreen = _shell.base as LoginScreen
	login.board.text = ""
	await _type(login.board, "FRIENDTEST")
	await _press("field:pass")
	_check(login.focus == "pass" and login.board.mask and login.value("name") == "FRIENDTEST", "a click picks the password field; the name is kept")
	await _type(login.board, "OPEN-SESAME-7")
	_check(login.board.shown() == "*************" and login.value("pass") == "OPEN-SESAME-7", "the password is drawn as stars")
	await _shot("03a_login_password")
	await _press("go")
	_check(await _until(func() -> bool: return not login.busy and login.toast_text.contains("INVITE")), "a new name with no code is told it needs an invite: " + login.toast_text)
	await _shot("03b_login_invite_needed")
	login.on_key(_key(KEY_TAB))
	_check(login.focus == "invite" and not login.board.mask, "TAB goes on to the invite code")
	await _type(login.board, _invite)
	await _shot("03c_login_invite")
	await _press("go")
	var opened: bool = await _until(func() -> bool: return _shell.base_name == "hero_builder")
	_check(opened, "with the code a new friend's account opens the builder: " + (login.toast_text if is_instance_valid(login) else ""))
	var friend: int = _shell.account
	_check(friend > 0 and _shell.heroes.is_empty(), "the friend has a new account")
	_shell.logout()
	await _frames(3)
	await _press("enter")
	_check(await _until(func() -> bool: return _shell.base_name == "login"), "signed out, ENTER goes back to the sign-in")
	await _frames(3)
	login = _shell.base as LoginScreen
	login.board.text = ""
	await _type(login.board, "FRIENDTEST")
	await _press("field:pass")
	await _type(login.board, "WRONG-PASS-1")
	await _press("go")
	_check(await _until(func() -> bool: return not login.busy and login.toast_text == "WRONG PASSWORD"), "a wrong password says so: " + login.toast_text)
	await _shot("03d_login_wrong_password")
	login.board.text = ""
	await _type(login.board, "OPEN-SESAME-7")
	await _press("go")
	_check(await _until(func() -> bool: return _shell.base_name == "hero_builder" and _shell.account == friend), "the right password with no code signs her in again")
	_shell.logout()
	await _frames(3)
	await _press("enter")
	_check(await _until(func() -> bool: return _shell.base_name == "login"), "signed out, ENTER goes back to the sign-in")
	await _frames(3)


## A second player in the same town (hidden: only the first shell draws).
func _mate() -> Shell:
	var m := Shell.new()
	m.set_gateway(_gateway)
	root.add_child(m)
	await _frames(2)
	m.layer.visible = false
	var err: String = await m.login("SHELLMATE")
	if err.is_empty():
		err = await m.create_hero("MATEHERO", 1, 1, 0)
	if err.is_empty():
		err = await m.enter_town()
	if not err.is_empty():
		print("  mate: ", err)
		return null
	await _frames(3)
	return m


func _economy() -> void:
	var town: TownScreen = _shell.base as TownScreen
	var mate: Shell = await _mate()
	_check(mate != null and mate.hero_id() != 0 and mate.base is TownScreen, "a second hero stands in the same town")
	if mate == null:
		return
	var mname: String = String(mate.hero["name"])
	var pname: String = String(_shell.hero["name"])
	var mtown: TownScreen = mate.base as TownScreen
	# The mate starts in her kit too: taken off, its three pieces are in her bag for the counts below.
	for it in mate.items_at(GameNames.PLACE_WORN):
		await mate.act(GwWire.hero_item(GwWire.T_UNEQUIP, mate.hero_id(), int(it["id"])))
	await mate.refresh_inventory()
	_check(mate.items_at(GameNames.PLACE_WORN).is_empty() and mate.items_at(GameNames.PLACE_BAG).size() == 3, "the mate's kit taken off is in her bag")

	# The market: she lists the common item; the mate buys it, lists it again; she buys it back.
	await town.open_station("market")
	await _frames(3)
	var mk: MarketPanel = _shell.panel_of("MarketPanel") as MarketPanel
	_check(mk != null, "the market opens at its station")
	_check(_focused_in(mk), "the market has keyboard focus on a control")
	var common: Dictionary = _bag_of(_shell, 0)
	var cid: int = int(common["id"])
	await _press("tab:1")
	var coin_a: int = _shell.coin()
	await _press("sellit:%d" % cid)
	mk.price_box.value = 40
	await _frames(2)
	await _shot("29_market_sell")
	await _press("list")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 2), "the listed item left her bag: " + mk.toast_text)
	var fee: int = coin_a - _shell.coin()
	# The note changes when the listing's reply is handled, which can be a frame after the bag's push: wait for it.
	# (Before the text rework the idle note also held "FEE", so this passed without the reply.)
	var told: bool = await _until(func() -> bool: return mk.sell_note.text.contains("FEE"))
	_check(fee >= 1 and fee < 40 and told, "the house took a fee, and the screen says so (%d)" % fee)
	await _press("tab:2")
	_check(await _until(func() -> bool: return mk.mine.size() == 1 and mk.mine_tree.get_root().get_child_count() == 1), "MINE shows her one listing")
	await _frames(2)
	await _shot("30_market_mine")
	await _press("tab:0")
	_check(await _until(func() -> bool: return mk.listings.size() == 1 and bool(mk.listings[0]["mine"])), "BROWSE shows it marked as hers")
	await _press("row:%d" % int(mk.listings[0]["id"]))
	_check(mk.buy_btn.disabled, "she may not buy her own listing")

	await mtown.open_station("market")
	await _frames(3)
	var mm: MarketPanel = mate.panel_of("MarketPanel") as MarketPanel
	_check(mm != null and await _until(func() -> bool: return mm.listings.size() == 1), "the mate sees the listing")
	var mcoin: int = mate.coin()
	await _press("row:%d" % int(mm.listings[0]["id"]), mate)
	await _press("buy", mate)
	_check(await _until(func() -> bool: return mate.coin() == mcoin - 40 and mate.items_at(GameNames.PLACE_BAG).size() == 4), "the mate paid 40 and holds the item: " + mm.toast_text)
	_check(await _until(func() -> bool: return _shell.coin() == coin_a - fee + 37), "she is paid 37, the tax of 3 is the house's (%d)" % _shell.coin())
	_check(_shell.top().toast_text.begins_with("YOUR LISTING SOLD") or mk.toast_text.begins_with("YOUR LISTING SOLD"), "she is told it sold: " + mk.toast_text)
	await _press("tab:1", mate)
	await _press("sellit:%d" % cid, mate)
	mm.price_box.value = 30
	await _press("list", mate)
	_check(await _until(func() -> bool: return mate.items_at(GameNames.PLACE_BAG).size() == 3), "the mate lists it again")
	await _press("close", mate)
	await _press("search")
	_check(await _until(func() -> bool: return mk.listings.size() == 1 and String(mk.listings[0]["seller"]) == mname), "she finds the mate's listing")
	await _frames(2)
	await _shot("31_market_browse")
	var coin_b: int = _shell.coin()
	await _press("row:%d" % int(mk.listings[0]["id"]))
	await _press("buy")
	_check(await _until(func() -> bool: return _shell.coin() == coin_b - 30 and _shell.items_at(GameNames.PLACE_BAG).size() == 3), "she buys it back for 30")
	# A thing taken down goes to the shelf at the post.
	var unc: Dictionary = _bag_of(_shell, 1)
	await _press("tab:1")
	await _press("sellit:%d" % int(unc["id"]))
	mk.price_box.value = 25
	await _press("list")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 2), "she lists the uncommon one")
	mk.mine.clear()
	await _press("tab:2")
	_check(await _until(func() -> bool: return mk.mine.size() == 1), "MINE shows it")
	await _press("mine:%d" % int(mk.mine[0]["id"]))
	await _press("cancel")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_MAIL).size() == 1), "taking it down sends it to her shelf at the post")
	# A price the server refuses is said in words.
	await _press("tab:1")
	await _press("sellit:%d" % int(_bag_of(_shell, 0)["id"]))
	mk.price_box.value = 90000000
	await _press("list")
	_check(await _until(func() -> bool: return mk.toast_text.contains("MORE THAN THE MARKET ALLOWS")), "a price over the cap is refused in words: " + mk.toast_text)
	await _press("close")

	# The post: she takes the shelf, writes, the mate reads, pays cash on delivery, refuses; she recalls one.
	await town.open_station("post")
	await _frames(3)
	var po: PostPanel = _shell.panel_of("PostPanel") as PostPanel
	_check(po != null and _focused_in(po), "the post opens with keyboard focus on a control")
	await _press("tab:3")
	await _frames(2)
	await _shot("32_post_shelf")
	await _press("shelfit:%d" % int(unc["id"]))
	await _press("shelf_take")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 3 and _shell.items_at(GameNames.PLACE_MAIL).is_empty()), "she takes the taken-down thing back into her bag")
	await _press("tab:1")
	po.to_edit.text = mname
	po.text_edit.text = "Take the key. The crypt did not want me."
	var rare: Dictionary = _bag_of(_shell, 2)
	await _press("att:%d" % int(rare["id"]))
	await _frames(2)
	await _shot("33_post_write")
	await _press("send")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 2 and po.write_note.text.begins_with("SENT")), "the letter goes with its rare item: " + po.toast_text)
	await mtown.open_station("post")
	await _frames(3)
	var mp: PostPanel = mate.panel_of("PostPanel") as PostPanel
	_check(mp != null and await _until(func() -> bool: return mp.inbox.size() == 1), "the mate's inbox holds the letter")
	await _press("in:%d" % int(mp.inbox[0]["id"]), mate)
	_check(mp.in_text.text.contains(pname.to_upper()) and mp.in_text.text.contains("The crypt"), "the mate reads who it is from and what it says")
	await _press("take", mate)
	_check(await _until(func() -> bool: return mate.items_at(GameNames.PLACE_BAG).size() == 4 and mp.inbox.is_empty()), "the mate takes the item out of the letter: " + mp.toast_text)
	await _press("tab:1", mate)
	mp.to_edit.text = pname
	mp.text_edit.text = "Then buy it back."
	mp.cod_box.value = 10
	await _press("att:%d" % int(rare["id"]), mate)
	await _press("send", mate)
	_check(await _until(func() -> bool: return mate.items_at(GameNames.PLACE_BAG).size() == 3), "the mate sends it back asking 10 coin")
	await _press("close", mate)
	await _press("tab:0")
	_check(await _until(func() -> bool: return po.inbox.size() == 1), "her inbox holds the answer")
	await _press("in:%d" % int(po.inbox[0]["id"]))
	_check(po.in_text.text.contains("YOU PAY 10 COIN") and po.take_btn.text.contains("PAY 10"), "it says what opening it costs")
	await _frames(2)
	await _shot("34_post_inbox")
	var coin_c: int = _shell.coin()
	await _press("take")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 3 and _shell.coin() == coin_c - 10), "she pays 10 and has the item back")
	# A letter refused comes back; a letter recalled too.
	await _press("tab:1")
	po.to_edit.text = mname
	po.text_edit.text = "A gift."
	await _press("att:%d" % int(_bag_of(_shell, 0)["id"]))
	await _press("send")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 2), "she posts a gift")
	await mtown.open_station("post")
	await _frames(3)
	mp = mate.panel_of("PostPanel") as PostPanel
	_check(await _until(func() -> bool: return mp.inbox.size() == 1), "the gift reaches the mate")
	await _press("in:%d" % int(mp.inbox[0]["id"]), mate)
	await _press("refuse", mate)
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_MAIL).size() == 1), "the mate refuses it and it comes back to her shelf")
	await _press("close", mate)
	await _press("tab:3")
	await _press("shelfit:%d" % int(_shell.items_at(GameNames.PLACE_MAIL)[0]["id"]))
	await _press("shelf_take")
	_check(await _until(func() -> bool: return _shell.items_at(GameNames.PLACE_BAG).size() == 3), "she takes it from the shelf")
	await _press("tab:1")
	po.to_edit.text = mname
	po.text_edit.text = "A little coin."
	po.coin_box.value = 5
	await _press("send")
	_check(await _until(func() -> bool: return po.write_note.text.begins_with("SENT")), "a letter of coin goes")
	await _press("tab:2")
	_check(await _until(func() -> bool: return po.outbox.size() == 1), "SENT lists it")
	await _press("out:%d" % int(po.outbox[0]["id"]))
	await _press("recall")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_MAIL, GameNames.KIND_COIN) == 5), "she recalls it: the coin waits on her shelf")
	await _press("tab:3")
	await _press("shelfstk:%d" % GameNames.KIND_COIN)
	await _press("shelf_take")
	_check(await _until(func() -> bool: return _shell.stack_count(GameNames.PLACE_MAIL, GameNames.KIND_COIN) == 0), "and takes it")
	await _press("tab:1")
	po.to_edit.text = "NOBODYNAMEDTHIS"
	po.text_edit.text = "x"
	po.coin_box.value = 1
	await _press("send")
	_check(await _until(func() -> bool: return po.toast_text.contains("NO HERO NAMED")), "a letter to nobody is refused in words: " + po.toast_text)
	await _press("close")

	# The trade table: she invites the mate, who is shown the invitation and sits; each lays things down; both confirm.
	await town.open_station("trade")
	await _frames(3)
	var tp: TradePanel = _shell.panel_of("TradePanel") as TradePanel
	_check(tp != null and _focused_in(tp), "the trade table opens with keyboard focus on a control")
	tp.name_edit.text = mname
	await _press("invite")
	_check(await _until(func() -> bool: return _shell.trade.get("state", -1) == EconWire.TS_INVITED), "the invitation goes out: " + tp.toast_text)
	_check(await _until(func() -> bool: return mate.panel_of("TradePanel") != null and not mate.trade_invite.is_empty()), "the mate is shown the invitation at once")
	var mt: TradePanel = mate.panel_of("TradePanel") as TradePanel
	_check(mt.status.text.contains(pname.to_upper()), "it names who asks")
	await _press("accept", mate)
	_check(await _until(func() -> bool: return _shell.trade.get("state", -1) == EconWire.TS_OPEN and mate.trade.get("state", -1) == EconWire.TS_OPEN), "both sit at an open table")
	var gave: Dictionary = _bag_of(_shell, 0)
	var got: Dictionary = _bag_of(mate, 0)
	var coin_d: int = _shell.coin()
	var mcoin_d: int = mate.coin()
	await _press("bag:%d" % int(gave["id"]))
	tp.coin_box.value = 10
	await _press("offer")
	_check(await _until(func() -> bool: return (mate.trade.get("their_items", []) as Array).size() == 1), "her offer shows on the mate's side of the table")
	await _press("bag:%d" % int(got["id"]), mate)
	mt.coin_box.value = 25
	await _press("offer", mate)
	_check(await _until(func() -> bool: return (_shell.trade.get("their_items", []) as Array).size() == 1 and (_shell.trade.get("their_stacks", []) as Array).size() == 1), "and the mate's on hers")
	await _frames(2)
	await _shot("36_trade_table")
	# The server hears no confirm in the first 1.5 s after a change: say so in words. On a busy PC the press can land
	# after the 1.5 s (the panel is still busy refreshing her own offer), and then the confirm is rightly taken.
	await _press("confirm")
	_check(await _until(func() -> bool: return tp.toast_text.contains("A MOMENT AGO") or bool(_shell.trade.get("my_ok", false))), "a confirm too soon is refused in words: " + tp.toast_text)
	if not bool(_shell.trade.get("my_ok", false)):
		await create_timer(1.8).timeout
		await _press("confirm")
	_check(await _until(func() -> bool: return bool(_shell.trade.get("my_ok", false))), "she confirms the offers she sees")
	await _press("confirm", mate)
	_check(await _until(func() -> bool: return _shell.trade.get("state", -1) == EconWire.TS_DONE and mate.trade.get("state", -1) == EconWire.TS_DONE, 15.0), "the trade is done on both sides: " + mt.toast_text)
	_check(await _until(func() -> bool: return _shell.coin() == coin_d + 25 - 10 and mate.coin() == mcoin_d - 25 + 10), "the coin crossed over, 25 to her and 10 to him")
	_check(await _until(func() -> bool: return not _shell.item_by_id(int(got["id"])).is_empty() and _shell.item_by_id(int(gave["id"])).is_empty()), "she holds his item and not hers")
	_check(tp.status.text.begins_with("THE TRADE IS DONE"), "the table says it is done")
	await _press("close", mate)
	await _press("close")
	# A trade called off leaves everything where it was.
	await town.open_station("trade")
	await _frames(3)
	tp = _shell.panel_of("TradePanel") as TradePanel
	tp.name_edit.text = "NOBODYNAMEDTHIS"
	await _press("invite")
	_check(await _until(func() -> bool: return tp.toast_text.contains("NO HERO NAMED"), 30.0), "inviting no one is refused in words: " + tp.toast_text)
	await _press("close")

	# The world board.
	await town.open_station("board")
	await _frames(3)
	var bp: BoardPanel = _shell.panel_of("BoardPanel") as BoardPanel
	_check(bp != null and await _until(func() -> bool: return not bp.board.is_empty()), "the world board reads the realm's board")
	_check(bp.tree.get_root().get_child_count() == 6 and bp.world_label.text.begins_with("THE PALE RIDER COMES TO"), "six fields and the world boss's ride: " + bp.world_label.text)
	_check(_focused_in(bp), "the board has keyboard focus on a control")
	await _frames(2)
	await _shot("37_world_board")
	# Esc and the controller's B are the same action: it closes the board.
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	_check(await _until(func() -> bool: return _shell.panel_of("BoardPanel") == null, 3.0), "the cancel action closes the board")
	await _duels(mate, pname, mname)
	mate.link.close()
	mate.queue_free()
	await _frames(2)


## Duels in the training yard (pvp.md): the mate challenges her by name and she is asked at once over the town; she
## refuses and he is told. Then she challenges him from the heroes standing near her, he accepts, the duel begins for
## both (the town shows it), and his leaving the town forfeits it: both are told she won.
func _duels(mate: Shell, pname: String, mname: String) -> void:
	_check(_shell.top() is TownScreen and mate.top() is TownScreen, "both stand in the plaza with no screen open")
	mate.open_panel(DuelPanel.new())
	await _frames(2)
	var md: DuelPanel = mate.panel_of("DuelPanel") as DuelPanel
	md.name_edit.text = pname
	await _press("challenge", mate)
	_check(await _until(func() -> bool: return String(_shell.duel_offer.get("name", "")) == mname), "she is challenged: %s" % str(_shell.duel_offer))
	_check(await _until(func() -> bool: return _shell.panel_of("DuelPanel") != null), "the duel ring opens over her town with the challenge")
	var dp: DuelPanel = _shell.panel_of("DuelPanel") as DuelPanel
	_check(dp.offer_label.text == "%s CHALLENGES YOU TO A DUEL" % mname.to_upper() and not dp.accept_btn.disabled and not dp.refuse_btn.disabled, "it names him, with ACCEPT and REFUSE: " + dp.offer_label.text)
	await _frames(2)
	await _shot("38_duel_challenged")
	await _press("refuse")
	_check(await _until(func() -> bool: return md.toast_text.contains("WILL NOT DUEL YOU")), "he is told she refused: " + md.toast_text)
	_check(await _until(func() -> bool: return _shell.duel_offer.is_empty() and dp.accept_btn.disabled), "the challenge is answered")
	await _press("close", mate)
	# Her turn: from the heroes near her.
	_check(await _until(func() -> bool: return dp.has_hit("near:" + mname)), "he is in the list of heroes near her")
	await _press("near:" + mname)
	_check(await _until(func() -> bool: return String(mate.duel_offer.get("name", "")) == pname), "he is asked at once: " + str(mate.duel_offer))
	_check(await _until(func() -> bool: return mate.panel_of("DuelPanel") != null), "his duel ring opens by itself")
	await _press("accept", mate)
	_check(await _until(func() -> bool: return not _shell.duel.is_empty() and not mate.duel.is_empty()), "the duel begins for both")
	_check(String(_shell.duel["name"]) == mname and _shell.top() is TownScreen, "she fights him from the town, her screens set aside")
	await _frames(3)
	await _shot("39_duel_on")
	mate.leave_town()
	_check(await _until(func() -> bool: return not _shell.duel_result.is_empty(), 15.0), "the duel ends when he leaves the town")
	_check(bool(_shell.duel_result["won"]) and not bool(_shell.duel_result["draw"]) and _shell.duel.is_empty(), "she won: he forfeits by leaving")
	_check(Shell.duel_result_text(_shell.duel_result) == "YOU WON THE DUEL WITH %s" % mname.to_upper(), "the result in words: " + Shell.duel_result_text(_shell.duel_result))
	_check(await _until(func() -> bool: return not mate.duel_result.is_empty() and not bool(mate.duel_result["won"])), "and he is told he lost")
	_shell.open_panel(DuelPanel.new())
	await _frames(3)
	await _shot("40_duel_result")
	await _press("close")


## Turns a panel's list (as the wheel does) until a row shows; false when it never does.
## Ends the town's own toast under an open panel, so a picture of the panel shows the panel's words alone.
func _hush() -> void:
	(_shell.base as UiScreen).toast_until = 0.0
	await _frames(2)


func _wheel_to(panel: PanelBase, id: String) -> bool:
	for i in 60:
		await _frames(2)
		if panel.has_hit(id):
			return true
		panel.wheel_body(1)
	return false


## One key pressed and let go, through the input queue.

## Rules 2, the hero sheet over the field (Curtis, 15 Dec 2026: points spent any time she levels up): H opens it
## over the fight, its points are the field's own, + and CONFIRM spend one there and then (her copy of the field
## shows it at once, with no hash check failing), and H shuts it again.
func _field_sheet(client: Node) -> void:
	var view: Dictionary = client.sheet_view()
	var unspent0: int = int(view.get("unspent", -1))
	var points0: Array = Array(view.get("points", []))
	_check(unspent0 >= 1 and points0.size() == 6, "her field knows her points (%d to spend, %s spent)" % [unspent0, str(points0)])
	_tap_key(ShellSettings.key("sheet"))
	await _frames(3)
	var sheet: SheetPanel = client.get("_sheet") as SheetPanel
	_check(sheet != null and _shell.in_field, "H opens the hero sheet over the field and she stays there")
	if sheet == null:
		return
	if unspent0 < 1:
		client.close_sheet()
		return
	_check(int(sheet.sheet_hero()["unspent"]) == unspent0 and sheet.has_hit("add:1"), "the sheet over the field spends the field's points, + on her attributes")
	_check(sheet.press("add:1"), "+ on an attribute over the field")
	await _frames(2)
	_check(sheet.has_hit("confirm") and sheet.press("confirm"), "CONFIRM over the field")
	var landed: bool = await _until(func() -> bool: return is_instance_valid(client) and int(Array(client.sheet_view().get("points", [0, 0]))[1]) == int(points0[1]) + 1, 10.0)
	_check(landed and int(client.sheet_view()["unspent"]) == unspent0 - 1, "her copy of the field took the point at once (%s)" % str(client.sheet_view().get("points", [])))
	_check(int(client.link.counters().get("hash_checks_failed", 0)) == 0, "no hash check failed through the spend")
	await _frames(4)
	await _hush()
	await _shot("21a_field_sheet")
	_tap_key(ShellSettings.key("sheet"))
	await _frames(3)
	_check(client.get("_sheet") == null and _shell.in_field, "H again shuts the sheet over the field")

func _tap_key(code: int) -> void:
	for down in [true, false]:
		var e: InputEventKey = _key(code)
		e.pressed = down
		Input.parse_input_event(e)


## One notch of the mouse wheel over the middle of the window.
func _wheel(button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	e.position = Vector2(root.size) / 2.0
	e.global_position = e.position
	Input.parse_input_event(e)


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code as Key
	e.physical_keycode = code as Key
	return e
