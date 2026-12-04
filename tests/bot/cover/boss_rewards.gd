extends "res://tests/bot/cover/family.gd"
## The coverage family "boss_rewards" (docs/content_list.md § 49): the three new boss phase gifts (Bosses.GIFT_KEYS),
## Overtime and the Daily Draw, each credited by its use counter where it acts. A gift row: its boss is staged in the
## field at the deal, in view of the party, GIFT_MARGIN points above the health line it turns at (THE ARCHLICH ascends
## first: one phase a turn), so the play-bots' own hits turn it; credited as each gift lands on its wizard
## (Bosses._land_gift). `overtime`: the run is staged as won at the Archlich's minute and in Overtime, the win booked as
## a yes books it (WorldOvertime.stage), and credited as its horde sends a group (WorldWaves._overtime_horde).
## `daily`: DAILY_KEY's Daily Draw (World.apply_daily: the day's seed and Reading), credited as its doors open.

const DAILY_KEY := "2026-11-28"
## A gift row's boss: [key, Bestiary kind, final, the health share it turns at].
const GIFT_BOSSES: Array = [
	["gift_wheel", Bestiary.CHANDELIER, false, Bosses.PHASE_AT],
	["gift_page", Bestiary.GHOSTWRITER, false, Bosses.PHASE_AT],
	["gift_ninth", Bestiary.LICH, true, Bosses.ARCH_PAGE],
]
## Health points the staged boss holds above its line, and where it stands from the party's middle, px.
const GIFT_MARGIN := 30.0
const GIFT_AT := Vector2(0, -64)


func family() -> String:
	return "boss_rewards"


func keys() -> Array[String]:
	var out: Array[String] = []
	out.assign(Bosses.GIFT_KEYS)
	out.append_array(["overtime", "daily"])
	return out


func deal(w: World, _p: World.Player, key: String) -> void:
	match key:
		"overtime":
			WorldOvertime.stage(w)
		"daily":
			w.apply_daily(DAILY_KEY)
		_:
			for row: Array in GIFT_BOSSES:
				if row[0] == key:
					var e := WorldWaves.spawn_enemy(w, int(row[1]), 0, w.party_center() + GIFT_AT)
					if bool(row[2]):
						Bosses._make_final(w, e)
					e.hp = e.maxhp * float(row[3]) + GIFT_MARGIN


func credit(w: World, _p: World.Player, key: String) -> int:
	return w.record.used(key)
