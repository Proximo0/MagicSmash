class_name PlacesPanel
extends PanelBase
## The places list: the village (the place the code calls the plaza), the tavern, the market square, the training yard, her guild's hall, the streets of
## houses and her own house. A click walks her there (the gateway moves her to that place's room).

## What each place holds, by place kind, shown beside the list for the row under the pointer (else where she is).
const WORDS: Dictionary = {
	HomeMap.PLAZA: ["THE VILLAGE", "Where heroes arrive: the green before the great hall and its fire. The bank, the smith, the merchants, the card reader, the trainer, the market, the post, the trade table and the world board stand along the lanes, the class trial across the river; the field gates are the gatehouse in the north wall. Two fires to sit at."],
	HomeMap.TAVERN: ["THE TAVERN", "A warm room and a hearth. Sit by the fire for a minute to be RESTED: more class XP from your next outings. Talk to whoever is in."],
	HomeMap.MARKET: ["THE MARKET SQUARE", "The stalls of every hero with something listed: how many, and the cheapest. Buy here; list your own at the market in the village."],
	HomeMap.YARD: ["THE TRAINING YARD", "The dummy: strike it to read your damage a second. The best rounds of five seconds or more go on the board. A fire to sit at."],
	HomeMap.GUILD_HALL: ["THE GUILD HALL", "Your guild's own hall: members only, the guild board and a fire."],
	HomeMap.STREET: ["THE STREETS", "Twenty-four doors a street. Buy a plot to own a house, furnish it, and hang plaques for what you have done."],
	HomeMap.HOUSE: ["MY HOUSE", "Your own house: the furniture you place, a hearth to rest by, and room for a party and guests."],
}

var streets: Dictionary = {}


func opened() -> void:
	title = "PLACES"
	frame_rect = Rect2(210, 60, 540, 420)
	var r: Dictionary = await shell.link.call_req(HomeWire.hero_only(HomeWire.Q_STREETS, shell.hero_id()))
	if int(r["t"]) == HomeWire.R_HOME and int(r.get("k", -1)) == HomeWire.K_STREETS:
		streets = r


func paint_body(inner: Rect2) -> void:
	var x: float = inner.position.x
	var y: float = inner.position.y + 4
	var here: Array = shell.place
	var mine: int = int(streets.get("mine", -1))
	var rows: Array = [
		[HomeMap.PLAZA, 0, "THE VILLAGE", true],
		[HomeMap.TAVERN, 0, "THE TAVERN", true],
		[HomeMap.MARKET, 0, "THE MARKET SQUARE", true],
		[HomeMap.YARD, 0, "THE TRAINING YARD", true],
		[HomeMap.GUILD_HALL, 0, "THE GUILD HALL" if not shell.guild.is_empty() else "THE GUILD HALL (NO GUILD)", not shell.guild.is_empty()],
		[HomeMap.HOUSE, mine, "MY HOUSE" if mine >= 0 else "MY HOUSE (NONE YET)", mine >= 0]]
	for i in rows.size():
		var row: Array = rows[i]
		var r := Rect2(x, y + i * 40.0, 300, 34)
		var is_here: bool = int(here[0]) == int(row[0]) and (int(row[0]) != HomeMap.HOUSE or int(here[1]) == int(row[1]))
		button("go:%d:%d" % [int(row[0]), int(row[1])], r, String(row[2]), bool(row[3]) and not is_here and not busy, is_here, 14)
	var sy: float = y + rows.size() * 40.0 + 14.0
	UiKit.text(self, Vector2(x, sy), "THE HOUSES: STREETS", 13, UiKit.GOLD)
	var open: int = int(streets.get("open", 1))
	var taken: Array = streets.get("taken", [])
	for n in range(1, mini(open, 12) + 1):
		var r2 := Rect2(x + ((n - 1) % 6) * 84.0, sy + 24 + ((n - 1) / 6) * 40.0, 78, 34)
		var count: int = int(taken[n - 1]) if n - 1 < taken.size() else 0
		var is_here2: bool = int(here[0]) == HomeMap.STREET and int(here[1]) == n
		button("go:%d:%d" % [HomeMap.STREET, n], r2, "%d  (%d/24)" % [n, count], not is_here2 and not busy, is_here2, 12)
	# Beside the list: what the row under the pointer holds, else the place she is in.
	var wx: float = x + 316
	var kind: int = words_kind(hover_id, int(here[0]))
	var words: Array = WORDS.get(kind, ["", ""])
	var hovering: bool = kind != int(here[0]) or hover_id.begins_with("go:")
	UiKit.text(self, Vector2(wx, y), "YOU ARE IN" if not hovering else "GO TO", 11, UiKit.BONE_DIM)
	UiKit.text(self, Vector2(wx, y + 16), HomeMap.place_name(int(here[0]), int(here[1])) if not hovering else String(words[0]), 14, UiKit.GOLD)
	draw_line(Vector2(wx, y + 38), Vector2(inner.end.x, y + 38), Color(UiKit.GOLD_DIM, 0.6), 1.0)
	UiKit.paragraph(self, Vector2(wx, y + 48), String(words[1]), inner.end.x - wx, 12, UiKit.BONE)


## The place kind whose words to show: the row's under the pointer (`go:kind:n`), else `here`.
static func words_kind(hover: String, here: int) -> int:
	if hover.begins_with("go:"):
		var p: PackedStringArray = hover.split(":")
		if p.size() >= 2 and p[1].is_valid_int():
			return int(p[1])
	return here


func press_body(id: String) -> void:
	if id.begins_with("go:"):
		var p: PackedStringArray = id.split(":")
		busy = true
		await shell.go_place(int(p[1]), int(p[2]))
		if is_instance_valid(self):
			busy = false
