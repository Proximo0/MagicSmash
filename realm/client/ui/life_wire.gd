class_name LifeWire
extends RefCounted
## The life skills on the gateway wire (realm/gateway/src/life/wire.rs, docs/realm/life.md): request 0x77 with a
## kind byte, reply 0x92 with a kind byte (push 0xAD is the row's and carries nothing yet). Fishing from the village
## jetty, cooking at the hearth, smelting at the furnace, making gear at the anvil, binding runes at the stone.

const T_LIFE := 0x77
const R_LIFE := 0x92
const P_LIFE := 0xAD

## Request and reply kinds.
const K_SKILLS := 1
const K_CAST := 2
const K_COOK := 3
const K_SMELT := 4
const K_FORGE := 5
const K_BIND := 6
## A reply's `fish` when the line came up empty.
const NO_FISH := 255


static func _req(kind: int, hero: int, a: int = 0, n: int = 0) -> Array:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_u8(kind)
	b.put_u64(hero)
	b.put_u8(a)
	b.put_u16(n)
	return [T_LIFE, b.data_array]


## Her XP in the seven life skills (reply K_SKILLS: `xp`, seven ints in LifeNames' order).
static func skills(hero: int) -> Array:
	return _req(K_SKILLS, hero)


## Casts her line from the jetty, or lands the cast that is ripe and casts again (reply K_CAST).
static func cast(hero: int) -> Array:
	return _req(K_CAST, hero)


## Cooks `count` raw fish of kind `fish` (reply K_COOK with craft K_COOK).
static func cook(hero: int, fish: int, count: int) -> Array:
	return _req(K_COOK, hero, fish, count)


## Smelts `count` bars of metal `tier` (reply K_COOK with craft K_SMELT).
static func smelt(hero: int, tier: int, count: int) -> Array:
	return _req(K_SMELT, hero, tier, count)


## Makes one piece of metal `tier` for gear slot `slot` (reply K_FORGE).
static func forge(hero: int, tier: int, slot: int) -> Array:
	return _req(K_FORGE, hero, tier, slot)


## Binds `count` runes of row `rune` (reply K_COOK with craft K_BIND).
static func bind(hero: int, rune: int, count: int) -> Array:
	return _req(K_BIND, hero, rune, count)


## Reads a reply's body into `d`: "k" the kind, then its fields.
##   K_SKILLS: hero, xp (seven ints)
##   K_CAST:   fish (NO_FISH: none), count, xp, total (her FISHING XP now), wait_ms (until the new cast is ripe)
##   K_COOK:   craft (K_COOK, K_SMELT or K_BIND), row, skill, made, lost, xp, total (her XP in `skill` now)
##   K_FORGE:  rarity, mailed, item, base, level, coin, xp, total (her SMITHING XP now)
static func decode_body(b: StreamPeerBuffer, d: Dictionary) -> void:
	d["k"] = b.get_u8()
	match int(d["k"]):
		K_SKILLS:
			d["hero"] = b.get_64()
			var xp: Array[int] = []
			for i in 7:
				xp.append(b.get_64())
			d["xp"] = xp
		K_CAST:
			d["fish"] = b.get_u8()
			d["count"] = b.get_u16()
			d["xp"] = b.get_u32()
			d["total"] = b.get_64()
			d["wait_ms"] = b.get_u32()
		K_COOK:
			d["craft"] = b.get_u8()
			d["row"] = b.get_u8()
			d["skill"] = b.get_u8()
			d["made"] = b.get_u16()
			d["lost"] = b.get_u16()
			d["xp"] = b.get_u32()
			d["total"] = b.get_64()
		K_FORGE:
			d["rarity"] = b.get_u8()
			d["mailed"] = b.get_u8() != 0
			d["item"] = b.get_64()
			d["base"] = b.get_u32()
			d["level"] = b.get_u16()
			d["coin"] = b.get_64()
			d["xp"] = b.get_u32()
			d["total"] = b.get_64()
