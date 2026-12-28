class_name Shell
extends Node
## Everything outside the field: the title, the login, the hero list and builder, the town with its stations, the
## sheet, the bag and the settings, and the hand-off to the field client (a ticket) and back (the outing's result).
## One Shell owns the gateway connection (GwLink), what the screens share (account, heroes, the chosen hero, her
## inventory, the town's roster) and the stack of screens: one base screen and the panels over it.
##   godot --path realm/client [-- --gateway=host:port] [--dev=NAME] [--dev-cert=PEM | --plain]
## The gateway connection is TLS, checked against Godot's trusted roots; a dev build (only) may trust one
## certificate file instead (--dev-cert, e.g. the gateway's DB.dev-cert.pem) or speak plain TCP (--plain, for a
## --dev-login gateway). See GwLink.
## The field is the RealmClient scene node added while a hero is out; the shell's canvas is 960 x 540, the field's
## 480 x 270, switched with the window's content scale.

signal screen_changed(name: String)
signal field_started(field: int)
signal field_ended(outing: Dictionary)
signal data_changed
## The social state changed (a chat line, a party or guild update, an invitation): panels repaint by themselves.
signal social_changed
## The hand-to-hand trade changed (a reply or a push): the trade table repaints by itself.
signal trade_changed

const SHELL_SIZE: Vector2i = Vector2i(960, 540)
const FIELD_SIZE: Vector2i = Vector2i(480, 270)
## Where F12 puts screenshots.
const SHOT_DIR: String = "user://screenshots"
const DEFAULT_GATEWAY: String = "127.0.0.1:7700"

var link: GwLink = GwLink.new()
var layer: CanvasLayer = CanvasLayer.new()
var gateway_host: String = "127.0.0.1"
var gateway_port: int = 7700
## The name the gateway's certificate is checked against when it is not the host dialed (a tunnel: ServerCfg).
var gateway_name: String = ""

var account: int = 0
var dev_name: String = ""
var heroes: Array[Dictionary] = []
var hero: Dictionary = {}
## The hero's things: {"items": [...], "stacks": [[place, kind, count], ...]}, and what her worn gear adds as her
## sheet counts it: "gear" (points of the six attributes) and "bonus" (each bonus in its own unit).
var inv: Dictionary = {"items": [], "stacks": [], "gear": [], "bonus": []}
var town: Dictionary = {}
## Homes and the shared places (job H1): where she is as [kind, arg] (HomeMap: [0, 0] the plaza), the plots of the
## street she stands in, and her campfire rest ({} until asked).
var place: Array = [0, 0]
var street_plots: Array[Dictionary] = []
var rest: Dictionary = {}
## The house she stands in (the gateway's House reply: owner, rule, items by cell, guestbook), {} elsewhere.
var house: Dictionary = {}
var last_outing: Dictionary = {}
## Living together (job T1): kept up to date by the social pushes whether or not a panel is open.
const CHAT_KEEP: int = 120
var chat_lines: Array[Dictionary] = []
var party: Dictionary = {}
var guild: Dictionary = {}
var friends: Array[Dictionary] = []
var ignores: Array[Dictionary] = []
## Invitations waiting: {"kind": "party" | "guild" | "friend", "id": inviter hero / guild / account, "name": who, "what": text}.
var invites: Array[Dictionary] = []
## The trade she is in (the server's TRADE view; {} when none) and an invitation to one that waits for her answer.
var trade: Dictionary = {}
var trade_invite: Dictionary = {}
## A field the party's leader called us to (-1: none).
var field_call: int = -1
## Duels in the training yard (pvp.md): a challenge waiting for her answer {"from", "name"} ({} none), the duel she
## is in {"duel", "foe", "name"} ({} none) and the last result {"won", "draw", "name"}.
var duel_offer: Dictionary = {}
var duel: Dictionary = {}
var duel_result: Dictionary = {}
## THE CLASS TRIAL as the gateway last told it (WorldWire K_TRIAL; {} until asked), and whether the field she is
## in now is the trial.
var trial: Dictionary = {}
## Her bounty board, as the world board or a push last told it (WorldWire.K_BOUNTIES).
var bounties: Dictionary = {}
## Her gravestone as the gateway last told it (WorldWire.K_GRAVE; {} until told), and when it was told (ms), so the
## time it has left counts down here (`grave_secs`).
var grave: Dictionary = {}
var grave_at_ms: int = 0
var in_trial: bool = false
## Back in town from a field's crypt stair: she goes straight on down into THE DESCENT.
var _descend_next: bool = false
## The Outing push's code for a hero who went down a crypt stair (server `Leave::Stair`).
const LEFT_STAIR: int = 8

var base: UiScreen = null
var panels: Array[UiScreen] = []
var base_name: String = ""
var field_client: Node = null
var in_field: bool = false
## The two waits round an outing (Shell.field_busy): the gateway is asked for a ticket; the town loads after it.
var _asking_ticket: bool = false
var _coming_back: bool = false
var _now: float = 0.0
## Where the field client's UDP goes when a ticket names no host: the gateway's own address.
var field_flags: Array[String] = []
## The idle timeout's client half: HERE on her input, the server's warning over everything (IdleWatch).
var idle: IdleWatch = null


func _ready() -> void:
	ShellSettings.load_file()
	ShellSettings.apply(get_window())
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		if kv[0] == "plain":
			link.plain = true
		elif kv[0] == "dev-cert" and kv.size() > 1:
			link.dev_cert = kv[1]
	add_child(link)
	layer.layer = 10
	add_child(layer)
	link.pushed.connect(_on_push)
	link.lost.connect(_on_lost)
	idle = IdleWatch.new(self)
	add_child(idle)
	use_shell_canvas()
	RenderingServer.set_default_clear_color(UiKit.BLACK)


func _process(delta: float) -> void:
	_now += delta


func use_shell_canvas() -> void:
	var w: Window = get_window()
	w.content_scale_size = SHELL_SIZE
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func use_field_canvas() -> void:
	var w: Window = get_window()
	w.content_scale_size = FIELD_SIZE
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER


## `name`: the certificate's name when `addr` is a tunnel to the server ("" : the host in `addr`).
func set_gateway(addr: String, name: String = "") -> void:
	gateway_name = name
	var hp: PackedStringArray = addr.split(":")
	gateway_host = hp[0]
	if hp.size() > 1:
		gateway_port = int(hp[1])


# ---- screens

func top() -> UiScreen:
	return panels[panels.size() - 1] if not panels.is_empty() else base


## Replaces the base screen (and drops every panel).
func show_base(s: UiScreen, name: String) -> UiScreen:
	for p in panels:
		p.queue_free()
	panels.clear()
	if base != null:
		base.queue_free()
	base = s
	base_name = name
	# The town has its own music; every screen before it shares the title's.
	Music.play("town" if name == "town" else "title")
	Music.ambience("town" if name == "town" else "")
	s.shell = self
	layer.add_child(s)
	screen_changed.emit(name)
	return s


## Puts a panel over the base screen; it closes itself with `close()` (its `closed` signal).
func open_panel(p: UiScreen) -> UiScreen:
	p.shell = self
	Sfx.play("chest" if p is BankPanel else "ui_open")
	panels.append(p)
	layer.add_child(p)
	p.closed.connect(_panel_closed.bind(p))
	screen_changed.emit(p.get_script().get_global_name())
	return p


func _panel_closed(p: UiScreen) -> void:
	panels.erase(p)
	p.queue_free()


func close_panels() -> void:
	for p in panels.duplicate():
		_panel_closed(p)


func panel_of(cls_name: String) -> UiScreen:
	for p in panels:
		if p.get_script().get_global_name() == cls_name:
			return p
	return null


## F12 saves a screenshot to user://screenshots (in town and in the field); F11 toggles fullscreen. Both before the
## screens and the field see the key.
func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if (e as InputEventKey).keycode == KEY_F12:
		get_viewport().set_input_as_handled()
		screenshot()
	elif (e as InputEventKey).keycode == KEY_F11:
		get_viewport().set_input_as_handled()
		ShellSettings.fullscreen = not ShellSettings.fullscreen
		ShellSettings.apply(get_window())
		ShellSettings.save_file()


## Saves what is on screen as user://screenshots/hh_<date>_<time>.png and says where. Returns the file's path ("" on
## failure).
func screenshot() -> String:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var stamp: String = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var path: String = "%s/hh_%s_%03d.png" % [SHOT_DIR, stamp, Time.get_ticks_msec() % 1000]
	if img == null or img.save_png(path) != OK:
		_tell("THE SCREENSHOT COULD NOT BE SAVED", true)
		return ""
	Sfx.play("ui_click")
	# The field's line is short (its canvas is 480 px): the file's name only; the town shows the whole path.
	_tell("SCREENSHOT SAVED: " + (path.get_file() if in_field else ProjectSettings.globalize_path(path)), false)
	return path


func _tell(line: String, bad: bool) -> void:
	if in_field and field_client != null and field_client.has_method("warn"):
		field_client.warn(line)
	elif top() != null:
		top().say(line, bad)


func _unhandled_input(e: InputEvent) -> void:
	if in_field:
		# Esc in the field is the field client's own menu (RESUME, the sound bars, FLEE).
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var t: UiScreen = top()
		if t != null and t.handle_key(e):
			get_viewport().set_input_as_handled()


# ---- calls

## A request whose failure is shown to the player: returns the reply (R_ERR or R_LOST included).
func act(req: Array, ok_text: String = "") -> Dictionary:
	var r: Dictionary = await link.call_req(req)
	var t: UiScreen = top()
	if int(r["t"]) == GwWire.R_ERR or int(r["t"]) == GwWire.R_LOST:
		if t != null:
			t.say(error_text(r), true)
	elif not ok_text.is_empty() and t != null:
		t.say(ok_text)
	return r


static func error_text(r: Dictionary) -> String:
	var m: String = String(r.get("msg", "")).to_upper()
	if int(r["t"]) == GwWire.R_LOST:
		return "THE REALM IS NOT ANSWERING"
	match int(r.get("code", 0)):
		GwWire.E_NAME_TAKEN:
			return "THAT NAME IS TAKEN"
		GwWire.E_BAD_NAME:
			return "A NAME IS 3 TO 16 LETTERS, DIGITS, ' AND -, FIRST A LETTER"
		GwWire.E_FULL:
			if m.contains("NOT OPEN"):
				return "THAT BANK TAB IS NOT YET YOURS"
			return "NO ROOM: " + m
		GwWire.E_REFUSED:
			if m.contains("CHEAT"):
				return m
			return "THE REALM FORBIDS IT: A SELF-FOUND OR LOCKED HERO MAY NOT TRADE"
		GwWire.E_NOT_YOURS:
			return "THAT IS NOT YOURS TO GIVE"
		GwWire.E_BAD_REQUEST, GwWire.E_MISSING, GwWire.E_INVALID:
			return m if not m.is_empty() else "THE REQUEST WAS REFUSED"
		GwWire.E_INSUFFICIENT:
			return "YOU CANNOT AFFORD IT"
		GwWire.E_BUSY:
			return "SHE IS ALREADY SOMEWHERE"
		GwWire.E_DISABLED:
			if m.contains("PASSWORD"):
				return m
			return "THE REALM IS NOT LETTING ANYONE IN"
		GwWire.E_NO_FIELD:
			return "THAT FIELD IS CLOSED"
		GwWire.E_MUTED:
			return "YOU ARE SILENCED"
		GwWire.E_SLOW_DOWN:
			if m.contains("TOO MANY TRIES"):
				return m.replace("TOO MANY TRIES;", "TOO MANY TRIES:")
			return "SLOW DOWN"
		GwWire.E_WRONG_PASSWORD:
			return "WRONG PASSWORD"
		GwWire.E_INVITE_NEEDED:
			if m.contains("NOT VALID"):
				return "THAT INVITE CODE IS NOT VALID"
			return "A NEW ACCOUNT NEEDS AN INVITE CODE"
		GwWire.E_BAD_PASSWORD:
			return "A PASSWORD IS 8 TO 128 CHARACTERS"
	return m if not m.is_empty() else "SOMETHING WENT WRONG"


func connect_gateway() -> bool:
	if link.connected:
		return true
	return await link.open(gateway_host, gateway_port, gateway_name)


## Logs in and shows the hero list. Returns "" or the problem. With a password it is the friends server's login
## (a new account also gives an invite code); with none, the dev login of local play.
func login(name: String, password: String = "", invite: String = "") -> String:
	if not await connect_gateway():
		# A refused certificate says so; it never falls back to plain text.
		if not link.last_error.is_empty():
			return link.last_error.to_upper()
		return "CANNOT REACH %s:%d" % [gateway_host, gateway_port]
	var req: Array = GwWire.login_dev(name) if password.is_empty() else GwWire.login_password(name, password, invite)
	var r: Dictionary = await link.call_req(req)
	if int(r["t"]) != GwWire.R_LOGIN:
		return error_text(r)
	account = int(r["account"])
	dev_name = name
	var err: String = await refresh_heroes()
	if not err.is_empty():
		return err
	# A new account has nothing to choose from: the builder opens at once (its way back is the hero list).
	if heroes.is_empty():
		show_base(HeroBuilderScreen.new(), "hero_builder")
		return ""
	show_base(HeroListScreen.new(), "hero_list")
	return ""


func refresh_heroes() -> String:
	var r: Dictionary = await link.call_req(GwWire.plain(GwWire.T_LIST_HEROES))
	if int(r["t"]) != GwWire.R_HEROES:
		return error_text(r)
	heroes.clear()
	for h in r["heroes"]:
		heroes.append(h)
	# Keep the chosen hero's numbers fresh.
	if not hero.is_empty():
		var id: int = int(hero["id"])
		hero = {}
		for h in heroes:
			if int(h["id"]) == id:
				hero = h
	data_changed.emit()
	return ""


func refresh_inventory() -> void:
	if hero.is_empty():
		return
	var r: Dictionary = await link.call_req(GwWire.hero_only(GwWire.T_INVENTORY, int(hero["id"])))
	if int(r["t"]) == GwWire.R_INVENTORY:
		inv = {"items": r["items"], "stacks": r["stacks"], "gear": r["gear"], "bonus": r["bonus"]}
	data_changed.emit()


## Refreshes the hero's numbers and her things after a change.
func refresh_all() -> void:
	await refresh_heroes()
	await refresh_inventory()


func hero_id() -> int:
	return int(hero.get("id", 0))


func create_hero(name: String, race: int, cls: int, look: int) -> String:
	var r: Dictionary = await link.call_req(GwWire.create_hero(name, race, cls, look, false))
	if int(r["t"]) != GwWire.R_HERO_CREATED:
		return error_text(r)
	var err: String = await refresh_heroes()
	for h in heroes:
		if int(h["id"]) == int(r["hero"]):
			hero = h
	return err


## What the hero carries: a stack's count at a place (1 bag, 3 bank), 0 when none.
func stack_count(place: int, kind: int) -> int:
	for s in inv["stacks"]:
		if int(s[0]) == place and int(s[1]) == kind:
			return int(s[2])
	return 0


func coin() -> int:
	return stack_count(GameNames.PLACE_BAG, GameNames.KIND_COIN)


func items_at(place: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in inv["items"]:
		if int(it["place"]) == place:
			out.append(it)
	return out


func stacks_at(place: int) -> Array[Array]:
	var out: Array[Array] = []
	for s in inv["stacks"]:
		if int(s[0]) == place:
			out.append(s)
	return out


func item_by_id(id: int) -> Dictionary:
	for it in inv["items"]:
		if int(it["id"]) == id:
			return it
	return {}


## Points of an attribute (0 POWER to 5 LUCK) her worn gear adds: its lines, the smith's plus, gems and cards.
func gear_points(attribute: int) -> int:
	var g: Array = inv.get("gear", [])
	return int(g[attribute]) if attribute >= 0 and attribute < g.size() else 0


## A bonus (0 CRIT CHANCE to 10 GATHER LUCK) her worn gear adds, in the bonus's own unit and before its cap.
func gear_bonus(bonus: int) -> int:
	var g: Array = inv.get("bonus", [])
	return int(g[bonus]) if bonus >= 0 and bonus < g.size() else 0


# ---- the town

## Enters the town with the chosen hero and shows it.
func enter_town() -> String:
	if hero.is_empty():
		return "NO HERO CHOSEN"
	var r: Dictionary = await link.call_req(GwWire.hero_only(GwWire.T_ENTER_TOWN, hero_id()))
	if int(r["t"]) != GwWire.R_TOWN:
		return error_text(r)
	town = r
	place = [0, 0]
	street_plots = []
	rest = {}
	house = {}
	await refresh_inventory()
	await refresh_social()
	await refresh_grave()
	await refresh_kills()
	var s := TownScreen.new()
	show_base(s, "town")
	return ""


## Asks the gateway whether a gravestone of hers stands (after a login she may have one from before).
func refresh_grave() -> void:
	var g: Dictionary = await link.call_req(WorldWire.grave(hero_id()))
	if int(g.get("t", -1)) == WorldWire.R_WORLD and int(g.get("k", -1)) == WorldWire.K_GRAVE:
		set_grave(g)


## Asks the gateway for her bestiary (Bestiary.take: it replaces what the field counted, the outing's flushes
## being in it).
func refresh_kills() -> void:
	var of: int = hero_id()
	var k: Dictionary = await link.call_req(WorldWire.kills(of))
	if int(k.get("t", -1)) == WorldWire.R_WORLD and int(k.get("k", -1)) == WorldWire.K_KILLS and int(k["hero"]) == hero_id():
		Bestiary.take(of, k["rows"])


func set_grave(g: Dictionary) -> void:
	grave = g
	grave_at_ms = Time.get_ticks_msec()
	data_changed.emit()


## Seconds her gravestone still stands (0: none stands, or its time is up).
func grave_secs() -> int:
	if grave.is_empty() or int(grave.get("hero", 0)) != hero_id():
		return 0
	return maxi(int(grave.get("left", 0)) - (Time.get_ticks_msec() - grave_at_ms) / 1000, 0)


## Her gravestone in three lines for a panel (none when no stone stands): where it stands, what it holds (the
## coin is her haul's and her bag's together) and how long she has.
func grave_lines() -> PackedStringArray:
	var secs: int = grave_secs()
	if secs <= 0:
		return PackedStringArray()
	return grave_words(grave, secs, ShellSettings.key_label(ShellSettings.key("interact")))


static func grave_words(g: Dictionary, secs: int, key: String) -> PackedStringArray:
	var f: int = int(g.get("field", 0))
	var where: String = GameNames.FIELDS[f] if f >= 0 and f < GameNames.FIELDS.size() else "THE FIELDS"
	return PackedStringArray(["YOUR GRAVESTONE STANDS IN %s" % where,
		"IT HOLDS %s" % FieldGrave.holds(int(g.get("coin", 0)) + int(g.get("bag_coin", 0)), int(g.get("xp", 0))),
		"HOLD %s AT IT WITHIN %s, OR IT IS GONE" % [key, FieldGrave.clock(float(secs))]])


## Walks her to another place (a door, the places list): the gateway moves her to that place's room and the town
## screen is drawn again for it. Returns "" or the problem (shown on the screen too).
func go_place(kind: int, arg: int) -> String:
	var r: Dictionary = await act(HomeWire.go(hero_id(), kind, arg))
	if int(r["t"]) != GwWire.R_TOWN:
		return error_text(r)
	town = r
	place = [kind, arg]
	street_plots = []
	house = {}
	if kind == HomeMap.HOUSE:
		await refresh_house()
	if kind == HomeMap.STREET:
		var s: Dictionary = await link.call_req(HomeWire.with_u32(HomeWire.Q_STREET, hero_id(), arg))
		if int(s["t"]) == HomeWire.R_HOME and int(s.get("k", -1)) == HomeWire.K_STREET:
			street_plots = s["plots"]
	show_base(TownScreen.new(), "town")
	return ""


## Reads the house she stands in again (after a placement, a rule, a guestbook line).
func refresh_house() -> void:
	var h: Dictionary = await link.call_req(HomeWire.hero_only(HomeWire.Q_HOUSE, hero_id()))
	if int(h["t"]) == HomeWire.R_HOME and int(h.get("k", -1)) == HomeWire.K_HOUSE:
		house = h
	data_changed.emit()


## Leaves the town room (the gateway frees the hero) and returns to the hero list.
func leave_town() -> void:
	# A duellist who leaves the town forfeits (pvp.md); the gateway no longer reaches her there, so she is told here.
	var forfeit: Dictionary = {}
	if not duel.is_empty():
		forfeit = {"won": false, "draw": false, "name": String(duel["name"])}
	await link.call_req(GwWire.plain(GwWire.T_LEAVE_TOWN))
	town = {}
	reset_social()
	duel_result = forfeit
	await refresh_heroes()
	show_base(HeroListScreen.new(), "hero_list")
	if not forfeit.is_empty():
		base.say("YOU LEFT THE TOWN AND FORFEIT THE DUEL WITH %s" % String(forfeit["name"]).to_upper(), true)


func logout() -> void:
	link.close()
	reset_social()
	account = 0
	heroes.clear()
	hero = {}
	show_base(TitleScreen.new(), "title")


func _on_push(msg: Dictionary) -> void:
	var t: int = int(msg["t"])
	if t == GwWire.P_OUTING:
		_on_outing(msg)
		return
	if t == GwWire.P_SOCIAL:
		_on_social(msg)
		return
	if t == HomeWire.P_HOME:
		_on_home(msg)
		return
	if t == EconWire.P_ECON:
		_on_econ(msg)
		return
	if t == WorldWire.P_WORLD:
		_on_world(msg)
		return
	if t == StableWire.P_STABLE:
		_on_stable(msg)
		return
	if t == LifeWire.P_LIFE:
		idle.on_push(msg)
		return
	if base is TownScreen:
		(base as TownScreen).on_push(msg)


## A beast came to her stable (a drop, a bestiary milestone): told in its rarity's colour, wherever she is.
func _on_stable(msg: Dictionary) -> void:
	var r: Dictionary = BeastArt.beast_row(int(msg.get("beast", 0)))
	if r.is_empty():
		return
	var line: String = "%s %s CAME TO YOUR STABLE" % [GameNames.RARITIES[clampi(int(r["rarity"]), 0, GameNames.PRISMATIC)], String(r["name"])]
	if in_field and field_client != null and field_client.has_method("warn"):
		field_client.warn(line, int(r["rarity"]) >= GameNames.PRISMATIC)
	elif top() != null:
		top().say(line)


# ---- the economy and the world (pushes)

## Records the trade the server shows her ({} clears it). A finished trade moved things: read them again.
func set_trade(v: Dictionary) -> void:
	trade = v
	if not v.is_empty() and not trade_invite.is_empty() and int(trade_invite["session"]) == int(v["session"]):
		trade_invite = {}
	trade_changed.emit()
	if not v.is_empty() and int(v["state"]) == EconWire.TS_DONE:
		await refresh_all()


func _on_econ(m: Dictionary) -> void:
	var t: UiScreen = top()
	match int(m.get("k", -1)):
		EconWire.K_TRADE:
			set_trade(m)
		EconWire.K_NOTICE:
			match int(m["nkind"]):
				EconWire.N_INVITED:
					trade_invite = {"session": int(m["a"]), "name": String(m["text"])}
					trade_changed.emit()
					if t != null:
						t.say("%s ASKS YOU TO THE TRADE TABLE" % String(m["text"]).to_upper())
					if base is TownScreen and t == base and panel_of("TradePanel") == null:
						open_panel(TradePanel.new())
				EconWire.N_SOLD:
					if t != null:
						t.say("YOUR LISTING SOLD: %s COIN IN YOUR HAND" % GameNames.commas(int(m["b"])))
					refresh_inventory()
				EconWire.N_EXPIRED:
					if t != null:
						t.say("A LISTING RAN OUT: IT WAITS ON YOUR SHELF AT THE POST")
					refresh_inventory()
				EconWire.N_LETTER:
					if t != null:
						t.say("A LETTER FROM %s" % String(m["text"]).to_upper())
				EconWire.N_LETTER_RETURNED:
					if t != null:
						t.say("A LETTER OF YOURS CAME BACK")
					refresh_inventory()


func _on_world(m: Dictionary) -> void:
	var t: UiScreen = top()
	if int(m.get("k", -1)) == WorldWire.K_GRAVE:
		# In the field her own client tells her (the field's events); in town the gateway's word is the only one.
		set_grave(m)
		if int(m["why"]) == WorldWire.GRAVE_LOST and not in_field and t != null:
			t.say("YOUR GRAVESTONE CRUMBLED: ALL IT HELD IS GONE", true)
			refresh_inventory()
		return
	if int(m.get("k", -1)) == WorldWire.K_TRIAL:
		trial = m
		if bool(m["passed"]) and in_field and field_client != null and field_client.has_method("warn"):
			field_client.warn("THE CLASS TRIAL IS PASSED: THE TRAINER WILL GIVE YOU A JOB AT LEVEL %d" % int(m["job_level"]))
		data_changed.emit()
		return
	if int(m.get("k", -1)) == WorldWire.K_FOUND:
		if in_field and field_client != null and field_client.has_method("found"):
			field_client.found(int(m["rarity"]), int(m["gear_slot"]), int(m["count"]))
		return
	if int(m.get("k", -1)) == WorldWire.K_FEAT:
		var line: String = feat_line(m)
		# A PRISMATIC find is told in its own colours, wherever she is.
		var prismatic: bool = int(m["fkind"]) == WorldWire.FEAT_PRISMATIC
		if in_field and field_client != null and field_client.has_method("warn"):
			field_client.warn(line, prismatic)
		elif t != null:
			t.say(line, false, prismatic)
		if prismatic:
			Sfx.play("rare")
		elif int(m["fkind"]) == WorldWire.FEAT_BLOOD_MOON and not in_field:
			Sfx.play("blood_moon")
		return
	if int(m.get("k", -1)) == WorldWire.K_BOUNTIES:
		bounties = m
		if field_client != null:
			field_client.set("bounties", m)
		var ch: int = int(m["changed"])
		if ch < (m["rows"] as Array).size():
			var line: String = bounty_said(m)
			if in_field and field_client != null and field_client.has_method("warn"):
				field_client.warn(line)
			elif t != null:
				t.say(line)
		data_changed.emit()
		return
	if int(m.get("k", -1)) == WorldWire.K_SKILL:
		var sline: String = GameNames.skill_line(int(m["skill"]), int(m["level"]))
		Sfx.play("skill_up")
		if in_field and field_client != null and field_client.has_method("warn"):
			field_client.warn(sline)
		elif t != null:
			t.say(sline)
		return
	if t == null or int(m.get("k", -1)) != WorldWire.K_NEWS:
		return
	var f: int = int(m["field"])
	var fname: String = GameNames.FIELDS[f] if f < GameNames.FIELDS.size() else "THE FIELDS"
	var mins: int = int(m["in_ticks"]) / (20 * 60)
	if int(m["nkind"]) == 2:
		t.say("THE PALE RIDER RIDES IN %s IN %d MINUTES" % [fname, mins])
	else:
		t.say("A BOSS RISES IN %s IN %d MINUTES" % [fname, mins])


## The line told when a bounty moves: how far, or done and what it paid.
static func bounty_said(m: Dictionary) -> String:
	var row: Array = (m["rows"] as Array)[int(m["changed"])]
	if int(row[1]) >= int(row[2]):
		var j: int = int(row[0])
		var what: String = WorldWire.BOUNTY_JOBS[j] if j >= 0 and j < WorldWire.BOUNTY_JOBS.size() else "A BOUNTY"
		return "BOUNTY DONE: %s  +%s COIN  +%s XP" % [what, GameNames.commas(int(m["coin"])), GameNames.commas(int(m["xp"]))]
	return "BOUNTY: " + WorldWire.bounty_line(row)


## Told to the whole realm when the realm's kills raise a Blood Moon (rules 6, omens).
const MOON_LINE := "THE REALM'S SLAUGHTER RAISES A BLOOD MOON: MORE AND HARDER FOES IN EVERY FIELD, AND BETTER FINDS"


## A feat told to the realm, as one line: who led it, how many shared it, what and where.
static func feat_line(m: Dictionary) -> String:
	var f: int = int(m["field"])
	var where: String = GameNames.FIELDS[f] if f < GameNames.FIELDS.size() else "THE FIELDS"
	var who: String = String(m["name"]).to_upper()
	if int(m["fkind"]) == WorldWire.FEAT_BLOOD_MOON:
		return MOON_LINE
	if int(m["fkind"]) == WorldWire.FEAT_PRISMATIC:
		return "%s FOUND A PRISMATIC %s IN %s" % [who, GameNames.base_name(int(m["heroes"])), where]
	var others: int = int(m["heroes"]) - 1
	if others == 1:
		who += " AND ONE OTHER"
	elif others > 1:
		who += " AND %d OTHERS" % others
	match int(m["fkind"]):
		WorldWire.FEAT_RARE:
			return "%s SLEW A NAMED RARE IN %s" % [who, where]
		WorldWire.FEAT_RITE:
			return "%s WON A RITE IN %s" % [who, where]
		WorldWire.FEAT_LANTERN:
			return "%s HELD A LANTERN AGAINST BROTHER MOTH IN %s" % [who, where]
		_:
			return "%s BROKE A CAMP IN %s" % [who, where]


# ---- homes

func _on_home(m: Dictionary) -> void:
	if int(m.get("k", -1)) != HomeWire.K_NOTICE:
		return
	var t: UiScreen = top()
	if t == null:
		return
	match int(m["nkind"]):
		0:
			t.say("%s CAME INTO YOUR HOUSE" % String(m["text"]).to_upper())
		1:
			t.say("%s SIGNED YOUR GUESTBOOK" % String(m["text"]).to_upper())


# ---- living together

func reset_social() -> void:
	chat_lines.clear()
	party = {}
	guild = {}
	friends.clear()
	ignores.clear()
	invites.clear()
	trade = {}
	trade_invite = {}
	field_call = -1
	duel_offer = {}
	duel = {}
	duel_result = {}
	social_changed.emit()


## Reads her party, guild, friends and requests again.
func refresh_social() -> void:
	var h: int = hero_id()
	var p: Dictionary = await link.call_req(GwWire.soc_hero(GwWire.T_SOC_PARTY_INFO, h))
	if int(p["t"]) == GwWire.R_SOCIAL and int(p.get("k", -1)) == 0:
		party = p["party"]
	var g: Dictionary = await link.call_req(GwWire.soc_hero(GwWire.T_SOC_GUILD_INFO, h))
	if int(g["t"]) == GwWire.R_SOCIAL and int(g.get("k", -1)) == 1:
		guild = g["guild"]
	var l: Dictionary = await link.call_req(GwWire.soc_hero(GwWire.T_SOC_LISTS, h))
	if int(l["t"]) == GwWire.R_SOCIAL and int(l.get("k", -1)) == 4:
		friends = l["friends"]
		ignores = l["ignores"]
		invites = invites.filter(func(i: Dictionary) -> bool: return String(i["kind"]) != "friend")
		for q in l["pending"]:
			invites.append({"kind": "friend", "id": int(q["account"]), "name": String(q["name"]), "what": "FRIEND REQUEST"})
	social_changed.emit()


func _add_invite(kind: String, id: int, name: String, what: String) -> void:
	invites = invites.filter(func(i: Dictionary) -> bool: return not (String(i["kind"]) == kind and int(i["id"]) == id))
	invites.append({"kind": kind, "id": id, "name": name, "what": what})


func remove_invite(kind: String, id: int) -> void:
	invites = invites.filter(func(i: Dictionary) -> bool: return not (String(i["kind"]) == kind and int(i["id"]) == id))
	social_changed.emit()


func _on_social(m: Dictionary) -> void:
	match int(m.get("k", -1)):
		0:
			chat_lines.append({"chan": int(m["chan"]), "from": String(m["from"]), "to": String(m["to"]), "text": String(m["text"])})
			if chat_lines.size() > CHAT_KEEP:
				chat_lines.pop_front()
		1:
			_add_invite("party", int(m["inviter"]), String(m["name"]), "INVITES YOU TO A PARTY")
		2:
			party = m["party"]
		3:
			field_call = int(m["field"])
			var t: UiScreen = top()
			if t != null:
				t.say("YOUR PARTY GOES TO " + GameNames.FIELDS[clampi(field_call, 0, GameNames.FIELDS.size() - 1)])
		4:
			_add_invite("guild", int(m["guild"]), String(m["from"]), "INVITES YOU TO " + String(m["guild_name"]))
		5:
			refresh_social()
			return
		6:
			_add_invite("friend", int(m["from"]), String(m["name"]), "FRIEND REQUEST")
		7:
			for f in friends:
				if int(f["account"]) == int(m["account"]):
					f["online"] = bool(m["online"])
					f["place"] = int(m["place"])
			if not friends.any(func(f: Dictionary) -> bool: return int(f["account"]) == int(m["account"])):
				friends.append({"account": int(m["account"]), "name": String(m["name"]), "online": bool(m["online"]), "place": int(m["place"])})
		8:
			var t2: UiScreen = top()
			if t2 != null:
				t2.say(String(m["text"]).to_upper(), true)
		12, 13, 14, 15:
			_on_duel(m)
	social_changed.emit()


## The duel pushes: a challenge (the answer prompt opens over the town), a refusal, the start and the result.
func _on_duel(m: Dictionary) -> void:
	var t: UiScreen = top()
	match int(m["k"]):
		12:
			duel_offer = {"from": int(m["from"]), "name": String(m["name"])}
			if t != null:
				t.say("%s CHALLENGES YOU TO A DUEL" % String(m["name"]).to_upper())
			if base is TownScreen and t == base and panel_of("DuelPanel") == null:
				open_panel(DuelPanel.new())
		13:
			if t != null:
				t.say("%s WILL NOT DUEL YOU" % String(m["name"]).to_upper(), true)
		14:
			duel_offer = {}
			duel_result = {}
			duel = {"duel": int(m["duel"]), "foe": int(m["foe"]), "name": String(m["name"])}
			# The fight is steered with the town's walking keys: the panels step aside.
			if base is TownScreen:
				close_panels()
			var t3: UiScreen = top()
			if t3 != null:
				t3.say("THE DUEL WITH %s BEGINS: WALK TO CLOSE IN, YOUR WEAPON SWINGS BY ITSELF" % String(m["name"]).to_upper())
		15:
			var foe: String = String(duel.get("name", "YOUR FOE"))
			var won: bool = int(m["winner"]) == hero_id() and not bool(m["draw"])
			duel_result = {"won": won, "draw": bool(m["draw"]), "name": foe}
			duel = {}
			if t != null:
				t.say(duel_result_text(duel_result))


static func duel_result_text(r: Dictionary) -> String:
	if r.is_empty():
		return ""
	if bool(r["draw"]):
		return "THE DUEL WITH %s IS A DRAW" % String(r["name"]).to_upper()
	return ("YOU WON THE DUEL WITH %s" if bool(r["won"]) else "YOU LOST THE DUEL WITH %s") % String(r["name"]).to_upper()


## A social request: errors are shown, then what she sees of the social state is read again.
func social(req: Array, ok_text: String = "") -> Dictionary:
	var r: Dictionary = await act(req, ok_text)
	await refresh_social()
	return r


func _on_lost(_why: String) -> void:
	in_trial = false
	if in_field:
		_close_field()
	var idled: bool = idle != null and idle.logged_out
	if idled:
		idle.logged_out = false
	if base_name != "title" and base_name != "login":
		show_base(TitleScreen.new(), "title")
		(base as UiScreen).say("LOGGED OUT AFTER 30 MINUTES WITHOUT A KEY PRESSED" if idled else "THE REALM WENT SILENT", true)


# ---- the field

## Asks for a ticket for a field and hands over to the field client. Returns "" or the problem.
func go_field(field: int) -> String:
	# One way in at a time: a second ENTER (a held key, two clicks) while the ticket is asked for, the field is
	# loading or she is still on her way back would load a field twice or over the town's own load.
	if field_busy():
		return ""
	_asking_ticket = true
	var r: Dictionary = await link.call_req(GwWire.field_ticket(hero_id(), field))
	_asking_ticket = false
	if int(r["t"]) != GwWire.R_TICKET:
		return error_text(r)
	close_panels()
	town = {}
	in_trial = false
	var host: String = String(r["host"])
	if host.is_empty():
		host = gateway_host
	_open_field(host, int(r["port"]), int(r["ticket"]), r["key"] as PackedByteArray, field)
	return ""


## Enters THE CLASS TRIAL (a vault for her alone, no key) and hands over to the field client. Returns "" or the
## refusal in words.
func go_trial() -> String:
	if field_busy():
		return ""
	_asking_ticket = true
	var r: Dictionary = await link.call_req(WorldWire.vault_open(hero_id(), WorldWire.TRIAL_VAULT, 0))
	_asking_ticket = false
	if int(r["t"]) != WorldWire.R_WORLD or int(r.get("k", -1)) != WorldWire.K_VAULT:
		return error_text(r)
	close_panels()
	town = {}
	var host: String = String(r["host"])
	if host.is_empty():
		host = gateway_host
	in_trial = true
	_open_field(host, int(r["port"]), int(r["ticket"]), r["key"] as PackedByteArray, 0)
	return ""


## Enters THE DESCENT (a vault of floors, no key; a party-mate already below is joined) and hands over to the field
## client. Returns "" or the refusal in words.
func go_descent() -> String:
	if field_busy():
		return ""
	_asking_ticket = true
	var r: Dictionary = await link.call_req(WorldWire.vault_open(hero_id(), WorldWire.DESCENT_VAULT, 0))
	_asking_ticket = false
	if int(r["t"]) != WorldWire.R_WORLD or int(r.get("k", -1)) != WorldWire.K_VAULT:
		return error_text(r)
	close_panels()
	town = {}
	var host: String = String(r["host"])
	if host.is_empty():
		host = gateway_host
	_open_field(host, int(r["port"]), int(r["ticket"]), r["key"] as PackedByteArray, 4)
	(field_client as RealmClient).entering_descent = true
	return ""


## Reads THE CLASS TRIAL for her (requirements, passed, the job's price) into `trial`.
func refresh_trial() -> Dictionary:
	var r: Dictionary = await link.call_req(WorldWire.trial(hero_id()))
	if int(r["t"]) == WorldWire.R_WORLD and int(r.get("k", -1)) == WorldWire.K_TRIAL:
		trial = r
		data_changed.emit()
	return r


## True while a way into a field or back out of one is under way (a ticket asked for, the field open, or the town
## loading after it): nothing may start another.
func field_busy() -> bool:
	return _asking_ticket or in_field or _coming_back


func _open_field(host: String, port: int, ticket: int, key: PackedByteArray, field: int) -> void:
	layer.visible = false
	if base != null:
		base.queue_free()
		base = null
	use_field_canvas()
	var c := RealmClient.new()
	c.embedded = true
	c.ticket_host = host
	c.ticket_port = port
	c.ticket = ticket
	c.ticket_key = key
	c.entering_field = field
	c.hero_name = String(hero.get("name", ""))
	c.chosen_class = int(hero.get("class", -1))
	c.fled.connect(leave_field_now)
	field_client = c
	in_field = true
	add_child(c)
	field_started.emit(field)
	_bounties_to_field()


## Her bounties into the field's HUD: asked once if the board was never opened, so the list shows from the gate.
func _bounties_to_field() -> void:
	if bounties.is_empty():
		var q: Dictionary = await link.call_req(WorldWire.bounties(hero_id()))
		if int(q.get("t", -1)) == WorldWire.R_WORLD and int(q.get("k", -1)) == WorldWire.K_BOUNTIES:
			bounties = q
	if field_client != null:
		field_client.set("bounties", bounties)


## Disconnects from the field (FLEE): the host buries all she carries where she stands (rules 7) and the gateway
## pushes her gravestone and the outing's result.
func leave_field_now() -> void:
	if field_client != null:
		field_client.link.close()


func _close_field() -> void:
	if field_client != null:
		field_client.link.close()
		field_client.queue_free()
		field_client = null
	in_field = false
	use_shell_canvas()
	layer.visible = true


func _on_outing(msg: Dictionary) -> void:
	# 255: she is still there; the host told what she banked at a waystone. Only another value ends the outing.
	if int(msg.get("left", 255)) == 255:
		return
	last_outing = msg
	if not in_field:
		return
	# 8: she went down a field's crypt stair (the host's `Leave::Stair`); her client may not have seen the stair's event yet.
	_descend_next = int(msg.get("left", 255)) == LEFT_STAIR or (field_client != null and bool(field_client.get("descending")))
	_close_field()
	field_ended.emit(msg)
	_back_from_field()


func _back_from_field() -> void:
	_coming_back = true
	await refresh_heroes()
	var err: String = await enter_town()
	_coming_back = false
	if not err.is_empty():
		show_base(HeroListScreen.new(), "hero_list")
		base.say(err, true)
		return
	if _descend_next:
		_descend_next = false
		var derr: String = await go_descent()
		if derr.is_empty():
			return
		base.say(derr, true)
	var o: Dictionary = last_outing
	base.say("BACK FROM THE FIELD: %s COIN, %s XP%s" % [GameNames.commas(int(o["coin"])), GameNames.commas(int(o["xp"])), ", LEVEL UP!" if int(o["levels"]) > 0 else ""])
	if in_trial:
		# Back from THE CLASS TRIAL: its station shows how it went.
		in_trial = false
		var tp := TrialPanel.new()
		tp.back_from = o
		open_panel(tp)
		return
	var s := OutingPanel.new()
	s.outing = o
	open_panel(s)
