class_name StableWire
extends RefCounted
## The stable on the gateway wire (realm/gateway/src/stable/wire.rs): request 0x76 with a kind byte, reply 0x93,
## push 0xAE when a drop or a milestone puts a beast in her stable.

const T_STABLE := 0x76
const R_STABLE := 0x93
const P_STABLE := 0xAE

const K_LIST := 1
const K_BUY := 2
const K_CHOOSE := 3
const K_RIDE := 4


static func _req(kind: int, hero: int, a: int = 0, b: int = 0) -> Array:
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u8(kind)
	buf.put_u64(hero)
	buf.put_u8(a)
	buf.put_u8(b)
	return [T_STABLE, buf.data_array]


## Her stable: what her account owns, her mount and pet, her kills in all.
static func list(hero: int) -> Array:
	return _req(K_LIST, hero)


## Buys a beast the stable master sells (the store's number: mount m, or 100 + pet).
static func buy(hero: int, beast: int) -> Array:
	return _req(K_BUY, hero, beast)


## Her mount and pet (0 none).
static func choose(hero: int, mount: int, pet: int) -> Array:
	return _req(K_CHOOSE, hero, mount, pet)


## In town: summon her mount, or get down.
static func ride(hero: int) -> Array:
	return _req(K_RIDE, hero)


## Reads a reply or a push into `d`: K_LIST hero, owned (Array of beast numbers), mount, pet, kills; a push (K_BUY)
## hero, beast.
static func decode_body(b: StreamPeerBuffer, d: Dictionary) -> void:
	d["k"] = b.get_u8()
	d["hero"] = b.get_64()
	if int(d["k"]) == K_LIST:
		d["mount"] = b.get_u8()
		d["pet"] = b.get_u8()
		var owned: Array[int] = []
		for i in b.get_u8():
			owned.append(b.get_u8())
		d["owned"] = owned
		d["kills"] = b.get_64()
	else:
		d["beast"] = b.get_u8()
