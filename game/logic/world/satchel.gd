class_name WorldSatchel
extends RefCounted
## A saved hero's satchel in the run (docs/content_list.md § 45, § 46), for World. Static helpers; the first argument
## is the World. World.apply_hero packs her keepsake and her pockets before the first step (pack); WorldPlayers.
## hurt_player asks drink_elixir when her hearts would reach none. Each effect is credited where it lands (Results.use:
## keepsake, pocket, prov_<key>) and shown by EV_SATCHEL (the arena draws it: ArenaDrawSatchel). The World never asks
## whose satchel it is: it packs what a hero dict carries (a scripted run's carry none: Save, Profile.clear_satchel).

## What EV_SATCHEL's b says happened: b = SHOW_* + SHOW_STEP x its detail.
const SHOW_KEEPSAKE := 0 # her keepsake is worn: detail = Loot index x 8 + Loot.KEEPSAKE_TIER
const SHOW_KEEP := 1 # the piece she kept is worn: detail = Loot index x 8 + the tier it was found at
const SHOW_ELIXIR_PACKED := 2 # an ELIXIR waits in her satchel (detail 0)
const SHOW_FLASK := 3 # a NOVA FLASK added nova charges: detail = how many
const SHOW_BOOK := 4 # a SIBYLLINE BOOK raised her weapon: detail = its Upgrades row x PIECE_STEP + its level now
const SHOW_ELIXIR := 5 # she drank the ELIXIR and stands at full hearts: detail = the hearts it gave back
const SHOW_STEP := 8
## A worn piece's detail: Loot index x PIECE_STEP + tier (EV_CHEST's code); the BOOK's: the weapon's row x PIECE_STEP +
## its level (the arena names it).
const PIECE_STEP := 8


## Wizard `p` starts the run with her satchel: the keepsake `keepsake` (a Loot armour key, "" none) worn at
## Loot.KEEPSAKE_TIER, then each of `pockets` (Hero.pockets; one Hero.clean_pocket refuses does nothing, a second of a
## provision too): a kept piece worn at its tier, an ELIXIR set to wait (drink_elixir), a NOVA FLASK's charges added, a
## SIBYLLINE BOOK's levels taken on the weapon she holds. Call before the first step (World.apply_hero does).
static func pack(w: World, p: World.Player, pockets: Array, keepsake: String) -> void:
	if Loot.is_worn_key(keepsake): # armour or a relic
		var ki := Loot.index_of(keepsake)
		WorldRelics.wear(w, p, ki, Loot.KEEPSAKE_TIER)
		w.keeps[p.slot] = ki
		w.record.use("keepsake", p.slot)
		_show(w, p, SHOW_KEEPSAKE, ki * PIECE_STEP + Loot.KEEPSAKE_TIER)
	var packed: Array[String] = []
	for v: Variant in pockets:
		var c := Hero.clean_pocket(v)
		if c.is_empty():
			continue
		if c.kind == Hero.POCKET_ARMOR:
			var idx := Loot.index_of(c.key)
			WorldRelics.wear(w, p, idx, int(c.tier))
			w.record.use("pocket", p.slot)
			_show(w, p, SHOW_KEEP, idx * PIECE_STEP + int(c.tier))
			continue
		if packed.has(c.key):
			continue
		packed.append(c.key)
		match String(c.key):
			Profile.ELIXIR:
				w.elixirs[p.slot] = true
				_show(w, p, SHOW_ELIXIR_PACKED, 0)
			Profile.NOVA_FLASK:
				var n := Profile.provision_amount(Profile.NOVA_FLASK)
				p.bombs += n
				w.record.use("prov_" + Profile.NOVA_FLASK, p.slot)
				_show(w, p, SHOW_FLASK, n)
			Profile.SIBYLLINE_BOOK:
				_read_book(w, p)


## The SIBYLLINE BOOK: the weapon she holds (her class weapon, a MAGE's school spell, a seat's starting spell: the one
## weapon of a run's start, Player.spell) rises to the provision's level, never above its row's top; nothing happens,
## and nothing is credited, when she holds no weapon at level 1 or it cannot rise.
static func _read_book(w: World, p: World.Player) -> void:
	var row := Upgrades.weapon_entry(p.spell)
	if row < 0 or Upgrades.level_of(p.upgrades, row) < 1:
		return
	var top := mini(Profile.provision_amount(Profile.SIBYLLINE_BOOK), Upgrades.max_level(row))
	var rose := false
	while Upgrades.level_of(p.upgrades, row) < top and Upgrades.take(p.upgrades, row):
		rose = true
	if not rose:
		return
	WorldCasting._refresh_spell(w, p)
	w.record.use("prov_" + Profile.SIBYLLINE_BOOK, p.slot)
	_show(w, p, SHOW_BOOK, row * PIECE_STEP + Upgrades.level_of(p.upgrades, row))


## The ELIXIR (WorldPlayers.hurt_player, when a hurt would take her last heart): when one waits for her, she drinks it
## and stands at full hearts, keeping the hurt's short safety; true, and the hurt ends there (she neither falls nor
## loses a life). Used up: the next time she falls as she always did.
static func drink_elixir(w: World, p: World.Player) -> bool:
	if not bool(w.elixirs.get(p.slot, false)):
		return false
	w.elixirs.erase(p.slot)
	var back := p.max_hp - maxi(p.hp, 0)
	p.hp = p.max_hp
	w.record.use("prov_" + Profile.ELIXIR, p.slot)
	_show(w, p, SHOW_ELIXIR, back)
	return true


static func _show(w: World, p: World.Player, what: int, detail: int) -> void:
	w.emit(World.EV_SATCHEL, p.pos.x, p.pos.y, p.slot, what + SHOW_STEP * detail)
