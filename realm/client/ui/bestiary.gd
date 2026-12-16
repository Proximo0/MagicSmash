class_name Bestiary
extends RefCounted
## The bestiary: how many of each monster kind she has slain, and what she has learned of each. Every kind of the
## core's table is listed (RealmLink.kind_count / kind_info), so a kind added to the table shows up here by itself.
## What she has slain is kept by the gateway (store schema 14, `WorldWire.kills`): `stored` is its last word, asked
## for in town, and `session` what her field client counted since (kills that credit her, the event row's last int),
## so the panel is right in the field too. A new word from the gateway replaces both (it has the outing's flushes).
##
## Pages open as she slays more: at 1 the kind's name and home, at PAGE_HABITS (10) its ways, at PAGE_NUMBERS
## (100) its numbers (at its first level), at PAGE_LORE (1000) the old word on it (a line of its own, or one from its field for a kind
## with none yet).

const PAGE_HABITS: int = 10
const PAGE_NUMBERS: int = 100
const PAGE_LORE: int = 1000
const PAGES: Array[int] = [1, PAGE_HABITS, PAGE_NUMBERS, PAGE_LORE]

## The behaviour bits (realm/core tables kinds.rs) and what each says of a kind (docs/realm/rules.md, behaviours).
const HABITS: Array = [
	[1 << 0, "It follows you wherever you go and strikes when it touches you."],
	[1 << 1, "They are born eight at a time: where there is one, the rest are near."],
	[1 << 2, "Close in, it sprints at twice its pace for a second, then has to rest."],
	[1 << 3, "Nothing pushes it, stuns it or slows it."],
	[1 << 4, "It turns a guard to you: blows from the front do a third less."],
	[1 << 5, "It bursts when it dies, a moment later, for twice its bite. Step back."],
	[1 << 6, "Slain, it opens into four smaller things."],
	[1 << 7, "It stops at a distance and throws slow bolts."],
	[1 << 8, "It stands far off and lobs a circle that lands a second later."],
	[1 << 9, "It leaps over the front rank onto whoever stands weakest."],
	[1 << 10, "Its howl drives the monsters near it a fifth faster."],
	[1 << 11, "It mends the monsters about it, a little every two seconds."],
	[1 << 12, "Its wail drags at your feet: within a few steps you move a fifth slower."],
	[1 << 13, "It heals itself with every wound it gives."],
]
const SPELLS: Array[String] = ["", "acid", "bolts", "runes"]

## The old word on each kind, by its name in the core's table (a kind with none takes its field's).
const LORE: Dictionary = {
	"plague rat": "The road's first plague came in a cart of grain. The rats remember the way back.",
	"carrion crow": "Crows came to the gibbets before the hangmen left. They have never been fed so well.",
	"scarecrow": "A farmer dressed it in his dead son's coat. It walked off the field the night he was buried.",
	"bloated pilgrim": "They took the waters at the shrine of the swollen saint. All of them, every drop.",
	"penitent": "They whip themselves for sins they no longer remember, and take yours in payment.",
	"gravedigger": "He dug for the parish forty years. Now he fills the holes he makes himself.",
	"hanged man": "The wood was a gallows before it was a wood. The rope outlasted the tree.",
	"noose spider": "It weaves its web from hangmen's knots and waits for something to drop.",
	"wood wolf": "Wolves that ate from the gallows grew long in the leg and short of mercy.",
	"wisp": "A lantern carried by no one, burning something that is not oil.",
	"wood witch": "She buried her runes under the oaks. The oaks grew around them and turned.",
	"bark wight": "A woodcutter who slept against the wrong tree, and woke as part of it.",
	"lumberer": "The hanged wood's biggest dead, stitched with roots. It drops what it carried.",
	"drowned": "The marsh took a village in one night. The village still walks the causeway.",
	"leech": "Every leech in the marsh is one mouth of the same hunger.",
	"eel knight": "An order sworn to guard the causeway. They kept the oath under the water.",
	"marsh light": "Follow it and you reach the deep pools. No one has followed it back.",
	"toadstone": "A jewel grows in its skull. Witches pay well, and ask no questions.",
	"bog hag": "She sews the drowned back together with reed and spite.",
	"corpse barge": "It ferried the dead to the isle for burial, until the isle filled up.",
	"goat cultist": "They climb to the peaks to hear the prophet. What they hear changes them.",
	"flagellant": "Pain brings them closer to the summit, they say. They run to meet it.",
	"rune carver": "He cut the prophet's words into the cliffs. Each cut cost him a finger.",
	"cliff harpy": "Nests of bones line the high ledges. Not all of the bones are goats'.",
	"bone piper": "Its pipe is made of a shin. The tune makes the dead walk faster.",
	"frost revenant": "Climbers who died short of the top, still climbing, still cold.",
	"stone anchorite": "A hermit walled himself in to pray. The wall answered.",
	"shard": "A splinter of the tower's great window, still showing what it saw.",
	"cinderling": "Sparks from the tower's furnace that learned to want more fuel.",
	"hound": "The tower's keepers bred them to hunt thieves. They now hunt everyone.",
	"bloat": "A servant who ate from the tower's kitchen after the fall. Keep your distance.",
	"censor": "It swings incense that burns the eyes, and reads out your crimes.",
	"guard": "The tower's watch never stood down. Their shields bear a crest no one remembers.",
	"swords": "Blades that hung in the tower's hall. They tired of hanging.",
	"coffin": "The tower buried its dead standing up. The coffins grew restless.",
	"ash legionary": "The last legion marched to the world's edge and kept marching into the ash.",
	"pit hound": "Bred in the pits beyond the edge, they hunt by the smell of fear.",
	"hollow angel": "Its wings are the shape of a promise. There is nothing inside them.",
	"void eye": "It looked over the edge of the world, and something looked back through it.",
	"blood priest": "He prays to whatever lies past the edge. It answers in blood.",
	"flesh choir": "Many throats, one hymn. Its song is the sound of the edge eating.",
	"the unmade": "What the world's edge leaves of a legion when it is done with it.",
	"werewolf": "By day a woodsman of the hanged wood. He does not remember the nights.",
	"ghost": "The marsh keeps its dead close. On some nights it lets them up for air.",
	"vampire": "A lord of the tower who would not die with it. He is still hungry.",
	"skeleton archer": "The road's old watch still keeps its posts. Their bows outlived the strings, so they strung them again with gut.",
	"brigand": "They robbed the travellers of the hanged wood until the hangmen came. Now they rob the hangmen's ghosts.",
	"bog reaver": "Raiders came up the marsh in long boats. The boats sank. The raiders kept coming.",
	"goblin sapper": "They tunnel the peaks for powder and gold. What they cannot carry home, they blow up.",
	"lantern monk": "The tower's monks kept a light in every window. Their lanterns still look for someone to guide.",
	"ash colossus": "Built at the world's edge to hold the line. It is still holding it, and burning everything across it.",
	"bone wraith": "The hermits left their bones in the peaks' high caves. Something wears them now, and throws the spares.",
	"plague doctor": "He came to the marsh to cure the fever and stayed to study it. His bolts carry the cure he found.",
}
## A field's word for a kind with no line of its own.
const FIELD_LORE: Array[String] = [
	"The road gives up its dead slowly, and they walk back the way they came.",
	"The hanged wood keeps everything it has strung up, one way or another.",
	"What sinks in the moon marsh does not always stay down.",
	"The peaks are cold enough to keep anything, even a grudge.",
	"The tower fell inward. Some of what was inside is still falling.",
	"Past the world's edge things are only half made. This one came back to finish.",
]

## What the gateway said (kind -> count) and what the field counted since.
static var stored: Dictionary = {}
static var session: Dictionary = {}
## The hero whose bestiary this is (a new hero's starts empty).
static var hero: int = -1
static var _pictures: Dictionary = {}


## Takes the gateway's word (WorldWire.K_KILLS) for hero `of`: it replaces what was kept and counted.
static func take(of: int, rows: Array) -> void:
	hero = of
	stored = {}
	session = {}
	for r in rows:
		var row: Array = r
		stored[int(row[0])] = int(row[1])


## Kills her field client saw credited to her: an event block (RealmLink.event_rows; a kill's kind is its third int
## and its last is 1 when it credits her).
static func count_events(ev: PackedInt32Array) -> int:
	var n: int = 0
	for i in ev.size() / FieldFx.EV_STRIDE:
		var o: int = i * FieldFx.EV_STRIDE
		if ev[o] == FieldFx.EV_KILL and ev[o + 7] == 1:
			session[ev[o + 2]] = int(session.get(ev[o + 2], 0)) + 1
			n += 1
	return n


## How many of `kind` she has slain.
static func kills(kind: int) -> int:
	return int(stored.get(kind, 0)) + int(session.get(kind, 0))


## Every kind she has slain, in the table's order.
static func slain() -> Array[int]:
	var out: Array[int] = []
	for k in RealmLink.kind_count():
		if kills(k) > 0:
			out.append(k)
	return out


static func total() -> int:
	var n: int = 0
	for k in RealmLink.kind_count():
		n += kills(k)
	return n


## The next page of a kind at `n` kills (0 when every page is open).
static func next_page(n: int) -> int:
	for p in PAGES:
		if n < p:
			return p
	return 0


## What she knows of `kind` at `n` kills, a page a row: [the kills it opened at, its lines (Array[String])].
static func pages(kind: int, n: int) -> Array:
	var info: Dictionary = RealmLink.kind_info(kind)
	var out: Array = []
	if n < 1:
		return out
	var night: bool = bool(info.get("night", false))
	var field: int = clampi(int(info.get("field", 0)), 0, GameNames.FIELDS.size() - 1)
	out.append([1, ["Walks %s%s." % [GameNames.FIELDS[field], " by night" if night else ""]]])
	if n >= PAGE_HABITS:
		var ways: Array[String] = []
		var beh: int = int(info.get("beh", 0))
		for h in HABITS:
			if beh & int(h[0]):
				ways.append(String(h[1]))
		var cast: int = int(info.get("cast", 0))
		if cast > 0 and cast < SPELLS.size():
			ways.append(("Its elites, champions and named rares cast %s." if bool(info.get("cast_elites", false)) else "It casts %s.") % SPELLS[cast])
		out.append([PAGE_HABITS, ways])
	if n >= PAGE_NUMBERS:
		var nums: Array[String] = ["HEALTH %d   SPEED %d   BITE %d   XP %d" % [int(info.get("health", 0)), int(info.get("speed", 0)), int(info.get("damage", 0)), int(info.get("xp", 0))]]
		if int(info.get("clutch", 1)) > 1:
			nums.append("Born in clutches of %d." % int(info["clutch"]))
		out.append([PAGE_NUMBERS, nums])
	if n >= PAGE_LORE:
		out.append([PAGE_LORE, [lore_of(kind)]])
	return out


## The old word on a kind: its own line, else its field's.
static func lore_of(kind: int) -> String:
	var info: Dictionary = RealmLink.kind_info(kind)
	var own: String = String(LORE.get(String(info.get("name", "")), ""))
	if not own.is_empty():
		return own
	return FIELD_LORE[clampi(int(info.get("field", 0)), 0, FIELD_LORE.size() - 1)]


## A kind's name as the screens write it.
static func name_of(kind: int) -> String:
	return String(RealmLink.kind_info(kind).get("name", "?")).to_upper()


## A kind's picture: the painted part of its art's first frame, as a texture of its own ([texture, its whole rect]),
## made once a kind; a stand-in when it has no art. (Its own texture, not a region of the strip: a strip's imported
## texture drew as a white box on the compatibility renderer under llvmpipe, 14 Dec 2026; the field's batches read
## the images too.)
static func picture(kind: int) -> Array:
	if _pictures.has(kind):
		return _pictures[kind]
	var info: Dictionary = RealmLink.kind_info(kind)
	var e: Dictionary = FieldArt.entry_for(FieldArt.kind_key(String(info.get("name", ""))))
	var tex: Texture2D = e.get("tex", null)
	if tex == null:
		tex = FieldArt.stand_in(kind, info)
	var frame := Rect2(0, 0, tex.get_width() / maxi(int(e.get("anim", 1)), 1), tex.get_height())
	var used: Rect2 = UiArt.figure_rect(tex, frame)
	var img: Image = tex.get_image()
	var out: Array = [tex, used]
	if img != null and not img.is_empty() and (not img.is_compressed() or img.decompress() == OK):
		var own := ImageTexture.create_from_image(img.get_region(Rect2i(used)))
		out = [own, Rect2(Vector2.ZERO, used.size)]
	_pictures[kind] = out
	return out
