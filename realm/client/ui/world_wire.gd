class_name WorldWire
extends RefCounted
## The world's calls on the gateway wire (realm/gateway/src/world/wire.rs, docs/realm/world.md): request 0x60 with a
## sub-byte, reply 0x91, push 0xB1. The shell reads the BOARD (every field's tide and boss countdowns, the world
## boss's next ride, the copies and the queue) and the pushes (a queue place, a field boss or the world boss rising).

const T_WORLD := 0x60
const R_WORLD := 0x91
const P_WORLD := 0xB1

const Q_BOARD := 1
const Q_VAULT_OPEN := 5
const Q_TRIAL := 7
const Q_BOUNTIES := 8
const Q_GRAVE := 9
## The class trial is vault row 5 (realm/core tables VAULTS; no key, no seals, from class level 10).
const TRIAL_VAULT := 5
## THE DESCENT's vault (realm/core tables VAULT_DESCENT): opened with no key.
const DESCENT_VAULT := 6

const K_BOARD := 1
const K_QUEUED := 2
const K_VAULT := 3
const K_MOVED := 4
const K_NEWS := 5
const K_TRIAL := 6
## A feat told to the realm: a named rare slain, a rite won, a camp broken (the REWARD kind: 7, 8, 9), or a
## PRISMATIC item found (one kill in a hundred thousand: `heroes` is then the item's base, `field` where).
const K_FEAT := 7
const FEAT_RARE := 7
const FEAT_RITE := 8
const FEAT_CAMP := 9
## A lantern held against Brother Moth (rules 6, public events; the REWARD kind R_LANTERN).
const FEAT_LANTERN := 17
const FEAT_PRISMATIC := 100
## A Blood Moon risen over the fields (rules 6, omens): no field, hero or name.
const FEAT_BLOOD_MOON := 101
## A gathering skill reached a new level (skill 0 mining, 1 harvesting, 2 herblore).
const K_SKILL := 8
## Her bounty board: the day, three rows [job, count, asked], what one pays, the row that just moved (255 none).
const K_BOUNTIES := 9
## Her gravestone (rules 7): asked for, or pushed when she falls or flees (GRAVE_FELL), takes it back (GRAVE_TAKEN)
## or its time runs out (GRAVE_LOST). `left` is the seconds it still stands (0: none stands); `field`, `x`, `y` (px)
## where; `coin` and `xp` what she had not banked, `bag_coin`, `items` and `stacks` what her bag held.
const K_GRAVE := 10
## Her bestiary: `rows`, [monster kind, how many she has slain] for every kind she has slain (K_KILLS).
const K_KILLS := 11
## Pushed to her field when a kill drops items for her: the best `rarity` and its `gear_slot`, `count` items in all.
const K_FOUND := 12
const Q_KILLS := 10
const GRAVE_ASKED := 0
const GRAVE_FELL := 1
const GRAVE_TAKEN := 2
const GRAVE_LOST := 3
## The bounty jobs, in the gateway's order (realm/gateway/src/world/bounty.rs JOBS).
const BOUNTY_JOBS: Array[String] = ["BREAK A CAMP", "SLAY A NAMED RARE", "WIN A RITE", "OPEN TWO CURSED CHESTS",
	"MINE FOUR EMBER VEINS", "CUT FOUR SEAMS", "PICK FOUR NIGHTSHADE", "GATHER EIGHT NODES"]


static func board() -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_BOARD)
	return [T_WORLD, b.data_array]


## Her bounty board for today (K_BOUNTIES).
static func bounties(hero: int) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_BOUNTIES)
	b.put_u64(hero)
	return [T_WORLD, b.data_array]


## Her bestiary (K_KILLS).
static func kills(hero: int) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_KILLS)
	b.put_u64(hero)
	return [T_WORLD, b.data_array]


## Her gravestone now (K_GRAVE).
static func grave(hero: int) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_GRAVE)
	b.put_u64(hero)
	return [T_WORLD, b.data_array]


## A bounty row in words: the job and how far it has gone.
static func bounty_line(row: Array) -> String:
	var j: int = int(row[0])
	var what: String = BOUNTY_JOBS[j] if j >= 0 and j < BOUNTY_JOBS.size() else "A BOUNTY"
	return "%s  %d/%d" % [what, int(row[1]), int(row[2])]


## THE CLASS TRIAL as the trainer tells it to her (K_TRIAL).
static func trial(hero: int) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_TRIAL)
	b.put_u64(hero)
	return [T_WORLD, b.data_array]


## Opens a vault for her (the trial: vault 5, no seals); the reply is K_VAULT with the ticket.
static func vault_open(hero: int, vault: int, seals: int) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(Q_VAULT_OPEN)
	b.put_u64(hero)
	b.put_u8(vault)
	b.put_u8(seals)
	b.put_u32(0)
	return [T_WORLD, b.data_array]


static func decode_body(b: StreamPeerBuffer, d: Dictionary) -> void:
	d["k"] = b.get_u8()
	match int(d["k"]):
		K_BOARD:
			d["clock"] = b.get_64()
			var fields: Array[Dictionary] = []
			for i in b.get_u8():
				fields.append({"field": b.get_u8(), "tide_in": b.get_u32(), "tide_left": b.get_u32(), "boss": b.get_u8(), "boss_in": b.get_u32()})
			d["fields"] = fields
			d["world_field"] = b.get_u8()
			d["world_in"] = b.get_u32()
			d["queue"] = b.get_u32()
			var copies: Array[Array] = []
			for i in b.get_u16():
				copies.append([b.get_u8(), b.get_u8(), b.get_u32()])
			d["copies"] = copies
			d["vaults"] = b.get_u32()
		K_QUEUED:
			d["hero"] = b.get_64()
			d["field"] = b.get_u8()
			d["place"] = b.get_u32()
			d["of"] = b.get_u32()
		K_VAULT:
			d["code"] = b.get_64()
			d["vault"] = b.get_u8()
			d["seals"] = b.get_u8()
			d["host"] = GwWire.get_str(b)
			d["port"] = b.get_u16()
			d["ticket"] = b.get_64()
			d["key"] = b.get_data(16)[1] as PackedByteArray
		K_MOVED:
			d["hero"] = b.get_64()
			d["field"] = b.get_u8()
			d["copy"] = b.get_u8()
			d["host"] = GwWire.get_str(b)
			d["port"] = b.get_u16()
			d["ticket"] = b.get_64()
			d["key"] = b.get_data(16)[1] as PackedByteArray
		K_NEWS:
			d["nkind"] = b.get_u8()
			d["field"] = b.get_u8()
			d["boss"] = b.get_u8()
			d["in_ticks"] = b.get_u32()
		K_FEAT:
			d["fkind"] = b.get_u8()
			d["field"] = b.get_u8()
			d["heroes"] = b.get_u16()
			d["name"] = GwWire.get_str(b)
		K_SKILL:
			d["skill"] = b.get_u8()
			d["level"] = b.get_u8()
		K_BOUNTIES:
			d["day"] = b.get_u32()
			var rows: Array = []
			for i in b.get_u8():
				rows.append([b.get_u8(), b.get_u8(), b.get_u8()])
			d["rows"] = rows
			d["coin"] = b.get_u32()
			d["xp"] = b.get_u32()
			d["changed"] = b.get_u8()
		K_GRAVE:
			d["hero"] = b.get_64()
			d["why"] = b.get_u8()
			d["field"] = b.get_u8()
			d["x"] = b.get_u16()
			d["y"] = b.get_u16()
			d["left"] = b.get_u32()
			d["coin"] = b.get_64()
			d["xp"] = b.get_64()
			d["bag_coin"] = b.get_64()
			d["items"] = b.get_u16()
			d["stacks"] = b.get_u16()
		K_KILLS:
			d["hero"] = b.get_64()
			var kill_rows: Array = []
			for i in b.get_u16():
				kill_rows.append([b.get_u8(), b.get_64()])
			d["rows"] = kill_rows
		K_FOUND:
			d["rarity"] = b.get_u8()
			d["gear_slot"] = b.get_u8()
			d["count"] = b.get_u8()
		K_TRIAL:
			d["hero"] = b.get_64()
			d["level"] = b.get_u16()
			d["passed"] = b.get_u8() != 0
			d["job"] = b.get_u8()
			d["job_level"] = b.get_u16()
			d["job_price"] = b.get_64()
		_:
			d["bad"] = true
