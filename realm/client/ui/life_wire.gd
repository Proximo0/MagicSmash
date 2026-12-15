class_name LifeWire
extends RefCounted
## The life skills on the gateway wire (realm/gateway/src/life/wire.rs, docs/realm/life.md): request 0x77 with a
## kind byte, reply 0x92 with a kind byte, push 0xAD the idle timeout's warning (K_IDLE). Fishing from the village
## jetty (cast, strike the bite, the reel's report), cooking at the hearth, smelting at the furnace, making gear at
## the anvil, binding runes at the stone, and HERE: her client's sign that she is at her keys.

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
const K_HOOK := 7
const K_REEL := 8
const K_MISS := 9
const K_IDLE := 10
## A reply's `fish` when the line came up empty.
const NO_FISH := 255
## K_MISS's `why`: struck before the bite, after the window, lost on the reel.
const MISS_EARLY := 1
const MISS_LATE := 2
const MISS_LOST := 3
## A reel's report: one bit a step, this many bytes (realm/core reel.rs REEL_MAX_STEPS / 8).
const REEL_BYTES := 50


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


## Casts her line from the jetty (reply K_CAST: when the fish will bite).
static func cast(hero: int) -> Array:
	return _req(K_CAST, hero)


## Strikes the bite (reply K_HOOK: the fish and the reel's seed, or K_MISS).
static func hook(hero: int) -> Array:
	return _req(K_HOOK, hero)


## The reel she played: `steps` steps, the button held on step s in bit s of `bits` (reply K_REEL or K_MISS).
static func reel(hero: int, steps: int, bits: PackedByteArray) -> Array:
	var r: Array = _req(K_REEL, hero, 0, steps)
	var body: PackedByteArray = r[1]
	var b: PackedByteArray = bits.duplicate()
	b.resize(REEL_BYTES)
	body.append_array(b)
	return [T_LIFE, body]


## She is at her keys (the idle timeout's clock starts again; reply K_IDLE).
static func here() -> Array:
	return _req(K_IDLE, 0)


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
##   K_CAST:   misses (in a row), bite_ms (the fish bites in this long), hook_ms (strike within this of it)
##   K_HOOK:   fish, level, gate, seed (the reel's: RealmLink.reel_new)
##   K_REEL:   fish, count, xp, total (her FISHING XP now): landed
##   K_MISS:   why (MISS_*), misses
##   K_IDLE:   secs_left (pushed: the idle warning, 0 when she has been logged out)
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
			d["misses"] = b.get_u8()
			d["bite_ms"] = b.get_u32()
			d["hook_ms"] = b.get_u32()
		K_HOOK:
			d["fish"] = b.get_u8()
			d["level"] = b.get_u8()
			d["gate"] = b.get_u8()
			d["seed"] = b.get_64()
		K_REEL:
			d["fish"] = b.get_u8()
			d["count"] = b.get_u16()
			d["xp"] = b.get_u32()
			d["total"] = b.get_64()
		K_MISS:
			d["why"] = b.get_u8()
			d["misses"] = b.get_u8()
		K_IDLE:
			d["secs_left"] = b.get_u32()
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
