class_name TableRules
extends RefCounted
## The table between runs (job U2): a party that stays seated. On the results screen's second page the table's
## leader takes one of three roads (PLAY AGAIN, THE SANCTUM, QUIT TO TITLE); this says who may press what there, how
## long the first page waits for a seat still choosing her KEEP, what the title opens while the table is held, where
## the seats that wait stand in the Sanctum while player 1 walks, and the key a LAN guest's build must match to join
## (its version and every fixed row width of the snapshot). Pure: the arena, the title, the Sanctum and Net draw it and
## carry it out (docs/systems.md, "The table between runs").

## The roads, in their rows' order (the cursor starts on the first), and their words (the pause menu's QUIT TO TITLE).
const PLAY_AGAIN := 0
const SANCTUM := 1
const TITLE := 2
const ROADS: Array[String] = ["PLAY AGAIN", "THE SANCTUM", "QUIT TO TITLE"]
const FIRST_ROAD := PLAY_AGAIN
## Where a LAN guest's host is between runs (Net.host_where): a road it took, or back at its own lobby.
const IN_LOBBY := 3

## Why the table is held (Net.hold): nothing; PLAY AGAIN (the lobby opens with every seat in and begins at once, so a
## Reading is dealt as before every run); THE SANCTUM (player 1 walks, the others wait, the portal opens the lobby
## with every seat in); a LAN guest waiting in her lobby while her host chooses or walks.
const HOLD_NONE := 0
const HOLD_AGAIN := 1
const HOLD_HUB := 2
const HOLD_GUEST := 3

## What the title opens on (title_opens): its menu, the party broken up as ever; a lone walker's portal (a fresh lobby
## with her in); the lobby with every seat still in; that lobby and its START at once.
const OPEN_MENU := 0
const OPEN_PORTAL := 1
const OPEN_HELD := 2
const OPEN_BEGIN := 3

## The buttons of a results press, as the arena reads the event: confirm (a tap, a click, a fresh arrow key on the first
## page), back, up and down, and `cards`.
const B_NONE := 0
const B_CONFIRM := 1
const B_BACK := 2
const B_UP := 3
const B_DOWN := 4
const B_CARDS := 5

## What a press does (results_press): nothing; turn to the roads' page (it waits while another seat still chooses her
## KEEP: must_wait); a turn waiting goes now, or stays on the first page; the leader goes back to the first page (its
## KEEP boxes); the cursor moves; the leader takes the road under it; a seat that is not the leader asked for a road
## (a note says who chooses); the presser's own card turns (her damage, her reading); a LAN guest leaves the table.
const NONE := 0
const PAGE := 1
const PAGE_NOW := 2
const STAY := 3
const PAGE_BACK := 4
const MOVE_UP := 5
const MOVE_DOWN := 6
const CHOOSE := 7
const NOT_LEADER := 8
const TURN_CARD := 9
const LEAVE_TABLE := 10

## The longest a first-page turn waits for a seat still choosing her KEEP, s. Her box keeps what it shows (each of her
## steps is saved at once: ArenaResultsView.keep_step), so the table never waits on her longer.
const WAIT := 3.0

## Where the seats that wait stand in the Sanctum while player 1 walks, in slot order (Sanctum px, their feet).
const WAITING_SPOTS: Array[Vector2] = [Vector2(200, 210), Vector2(280, 210), Vector2(200, 150)]

## The room a road's words have (the selected band is 32 px wider, its cursor inside it), and a line's (the screen less
## 11 px a side).
const ROAD_ROOM := 96
const LINE_ROOM := 458
## The table's lines: a guest's second page in the roads' place ("P%d" the host's first seat), a guest's lobby while her
## host walks the Sanctum, the Sanctum's word to a seated party, a waiting seat leaving it, the note to a seat that
## asked for a road, and the first page's line while a turn waits (its seconds left).
const GUEST_CHOOSES := "P%d CHOOSES WHERE THE TABLE GOES"
const HOST_IN_SANCTUM := "THE HOST IS IN THE SANCTUM: YOUR SEAT IS KEPT"
const TABLE_WAITS := "THE TABLE WAITS AT THE PORTAL"
const LEAVES_TABLE := "P%d LEAVES THE TABLE"
const NOT_LEADER_NOTE := "P%d CHOOSES WHERE THE TABLE GOES"
const TURN_WAITS := "UNMARKED BOXES KEEP WHAT THEY SHOW  %d"


## What one press on the results screen does. `lead`: the device is this machine's leader (its keyboard, mouse or
## touch, or its first seat's device); `seated`: it plays a seat here; `page` 0 the first page, 1 the roads' page;
## `guest`: a LAN guest's machine (the host chooses the road); `waiting`: a first-page turn is waiting.
static func results_press(button: int, lead: bool, seated: bool, page: int, guest: bool, waiting: bool) -> int:
	if not lead and not seated:
		return NONE
	if page == 0:
		if button == B_CONFIRM:
			return PAGE_NOW if waiting else PAGE
		if button == B_BACK and waiting:
			return STAY
		return NONE
	match button:
		B_CARDS:
			return TURN_CARD if seated else NONE
		B_CONFIRM:
			if guest:
				return NONE
			return CHOOSE if lead else NOT_LEADER
		B_BACK:
			if not lead:
				return NONE
			return LEAVE_TABLE if guest else PAGE_BACK
		B_UP:
			return MOVE_UP if lead and not guest else NONE
		B_DOWN:
			return MOVE_DOWN if lead and not guest else NONE
	return NONE


## Whether a first-page turn waits: `choosing` seats of this machine still show an unmarked KEEP box (a seat's confirm
## marks her own box before it turns the page: ArenaResultsView.keep_input).
static func must_wait(choosing: int) -> bool:
	return choosing > 0


## Whether a turn waiting since `since` goes at `now` (both game over s): once nobody is still choosing, and never
## later than WAIT.
static func turn_due(since: float, now: float, choosing: int) -> bool:
	return not must_wait(choosing) or now - since >= WAIT


## Whole seconds a turn waiting since `since` has left at `now`, for its count-down (0 at the end).
static func wait_left(since: float, now: float) -> int:
	return maxi(0, ceili(WAIT - (now - since)))


## The road `dir` rows on from `road`, round the three.
static func road_after(road: int, dir: int) -> int:
	return wrapi(road + dir, 0, ROADS.size())


## How a road holds the table: PLAY AGAIN and THE SANCTUM keep every seat; QUIT TO TITLE breaks the table up.
static func hold_for(road: int) -> int:
	match road:
		PLAY_AGAIN:
			return HOLD_AGAIN
		SANCTUM:
			return HOLD_HUB
	return HOLD_NONE


## What the title opens on, with the table held for `hold` and the title reached through the Sanctum's portal or not.
## The party is kept only on the table's own ways: PLAY AGAIN, the portal while the table waits, a guest's wait.
static func title_opens(hold: int, via_portal: bool) -> int:
	match hold:
		HOLD_AGAIN:
			return OPEN_BEGIN
		HOLD_HUB:
			return OPEN_HELD if via_portal else OPEN_MENU
		HOLD_GUEST:
			return OPEN_HELD
	return OPEN_PORTAL if via_portal else OPEN_MENU


## The key a LAN guest must match to join: the version, then every row width by its row's key, sorted
## ("0.9.0/e=10,p=85,w=20"). No "|": it rides in the discovery packet too.
static func join_key_of(version: String, widths: Dictionary) -> String:
	var keys: Array = widths.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k: Variant in keys:
		parts.append("%s=%d" % [String(k), int(widths[k])])
	return version + "/" + ",".join(parts)
