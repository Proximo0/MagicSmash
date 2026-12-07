class_name WorldEntities
extends RefCounted
## The things World simulates: wizards, enemies, shots, rune circles, enemy shots, shrines and pickups. World
## aliases each class (World.Player is WorldEntities.Player), so code names them through World.

class Player:
	var slot := 0
	var wizard := 0 # Wizards index: robe colour and starting spell
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var aim := Vector2.DOWN
	var hp := 5
	var lives := 3
	var alive := true
	var respawn := 0.0
	var invuln := 2.0
	var spell := 0 # main spell: the highest weapon, which colours the staff
	var bombs := 2
	var cds: Array[float] = [] # seconds until each spell weapon casts again, per World.SP_*
	var haste := 0.0
	var orbit := 0.0
	var orbit_ang := 0.0
	var flash := 0.0
	var score := 0
	var combo := 0
	var combo_t := 0.0
	var last_bomb := -1
	var moving := false
	var kills := 0
	var level := 1 # follows World.party_level
	var upgrades := {} # Upgrades index -> level
	var choices: Array[int] = [] # upgrades offered right now; they wait in hand until the wizard takes one
	var offer := 0 # id of the current offer; a pick input must name it
	var pending := 0 # level-ups still to offer after the current one
	var regen_t := 0.0
	var tower_t := 0.0 # s since THE TOWER last gave a charge (or since she was full)
	var max_hp := 5
	var gold := 0.0 # run gold; only exists inside a run
	var armor: Array = Loot.empty_stats() # Loot.ST_* totals from armor found in chests
	## Wave 2 fields, all neutral until their jobs land (snapshot row: World.P_REDRAWS onward).
	var redraws := 0 # redraws of the hand left
	var banishes := 0 # banishes left
	var banned := {} # Upgrades index -> true: rows banished from this wizard's pool
	var down := false # fallen, waiting for a revive
	var down_left := 0.0 # seconds until a fallen wizard gets up by itself; -1 = only a ritual brings them back
	var down_t := 0.0 # seconds spent down this time
	var revive := 0.0 # revive progress 0..1
	var rituals := 0 # rituals that raised this wizard (each later one takes tune.ritual_step longer)
	var call_t := 0.0 # seconds until this wizard may call for help again
	var ai := false # the World plays this seat: an apprentice (a computer wizard), or a human seat gone silent
	var away := false # with ai: a human seat gone silent (played, but still a human for the free get-up and her cards)
	var trait_a := 0 # wave 3 traits; 0 = none
	var trait_b := 0
	## Race and class (snapshot row P_RACE..P_CLASS_LEVEL): the seat's, or the hero's from World.apply_hero.
	var race := 0
	var cls := 0
	var look := 0 # packed: skin, hair, style
	var cls_level := 0
	var threat := 1.0 # how much the horde minds this wizard (Classes threat): enemies pick by distance / threat
	var threat_k := 1.0 # 1 / threat^2: what the targeting scales a squared distance by (exactly 1 at threat 1)
	## Set by World.apply_hero (docs/classes_design.md); neutral for a wizard with no hero.
	var skill := 0 # Classes.SK_*: what the nova button does
	var walk_mul := 1.0 # class passive: walk speed
	var ritual_mul := 1.0 # class passive: how much this wizard counts inside a ritual circle
	var aura_r := 0.0 # class passive: px within which heroes (her too) get aura_ward more WARD; 0 = none
	var aura_ward := 0.0
	var fury := 0.0 # race trait: damage share added at Races.FURY_HEARTS hearts or fewer
	var reach_mul := 1.0 # race trait: XP magnet reach
	var safe_mul := 1.0 # race trait (STURDY): the hurt safety after a hit x this (WorldPlayers.hurt_player)
	var luck := 0.0 # FORTUNE's chest luck (WorldDrops._open_chest)
	var card_xp := 0.0 # the XP share her socketed cards add (Cards.socket_extras; WorldDrops._collect)
	## The class weapon (World.apply_hero): the World.SP_* spell the hero's class skin dresses (Classes.SKINS: its
	## name, look and overrides such as range and the heal), -1 and "" for a wizard with no hero or a mage.
	var class_weapon := -1
	var skin := ""
	var vigil := 0.0 # s left of a vigil candle's cast speed (she stood in a light)
	var light_heal_t := 0.0 # s her lights have burned towards their next heal (HOLY LIGHT, CONSECRATION)
	var swift_moved := false # THE CHARIOT's credit: she moved in this game second (WorldPlayers._update_player)
	## Her spirit blades (WorldCastBlades): the same objects as her run of World.objects, first ring then second.
	var blades: Array[SpellObject] = []
	## THE HIGH PRIESTESS (WorldCastEcho): the casts (touches, for her blades) of each spell counted so far, per World.SP_*;
	## sized when she first casts holding the card, zeros while she does not hold it.
	var echo_n := PackedInt32Array()
	## AEGIS II (class level 5, WorldPlayers._aegis_tick): s until her shield ends and bursts like a nova; 0: none.
	var aegis_t := 0.0
	## Her relics (WorldRelics; docs/content_list.md § 55): each one's strength by Loot.RELIC_* (her copies' RARITY_MUL
	## added up), empty until she holds one; the relics she has seen act this run (a bit by RELIC_*: EV_RELIC names a
	## relic the first time); MJOLNIR SHARD's kills towards a strike and the strikes waiting for a foe in reach; ANUBIS'
	## SCALES's kills towards a heart; CHARON'S OBOL's gold towards a nova charge; HUGINN'S FEATHER's raven: s until it
	## dives, the foe it dives at and s left of the dive (-1: circling).
	var relics := PackedFloat32Array()
	## The minute (World.wave) she found her latest copy of each relic, by Loot.RELIC_*: a relic's hit on the horde is
	## that minute's foe health, grown tune.relic_hp_growth a minute since (WorldRelics.unit).
	var relic_wave := PackedInt32Array()
	var relic_shown := 0
	var relic_kills := 0
	var relic_strikes := 0
	var relic_heal_kills := 0
	var relic_gold := 0.0
	var raven_t := 0.0
	var raven_foe: Enemy = null
	var raven_dive := -1.0

class Enemy:
	var id := 0
	var type := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var knock := Vector2.ZERO
	var hp := 1.0
	var maxhp := 1.0
	var r := 5.0
	var spd := 40.0
	var flash := 0.0
	var slow := 0.0
	var state := 0
	var timer := 0.0
	var timer2 := 0.0
	var t := 0.0
	var dir := Vector2.ZERO
	var entering := true
	var enter_dir := Vector2.ZERO
	var orbit_cd := 0.0
	var count := 0.0
	var dead := false
	var contact := 1
	var elite := false
	var final := false # the Archlich: the run's last boss
	var status := 0 # status bits (World.ST_*): ST_HEXED while a hex holds it
	var flags := 0 # Bestiary.F_* of its kind, copied at spawn
	var cloak := false # shots fly through it and nothing hurts it (a brain sets it; see WorldEnemies._faded)
	var turn := 0.0 # s left of a boss's phase turn (Bosses.phase_turn): it holds still and takes no damage
	var gi := -1 # its row in World's separation copy this tick (World._sep_pos); -1 when it is not in it
	var taunt: Player = null # a PROVOKE: the wizard it wants while taunt_t runs, whoever is nearer
	var taunt_t := 0.0
	## A hex on it (WorldCastHex), laid and lifted with World.ST_HEXED in `status`.
	var hex_t := 0.0 # s left; 0: no hex
	var hex_mul := 0.0 # its share of extra damage taken from every wizard (Spells "taken", as thrown)
	var hex_slot := -1 # the seat of the wizard who threw it
	var hex_jumps := 0 # foes it may still jump to when this one dies
	var hex_evo := 0 # its evolution id (Spells.evo_row): 1 is EVIL EYE, whose hexed foes burst
	## Per seat (G.MAX_PLAYERS long once a wizard's spirit blades first cut it, empty before): the World.time before
	## which that seat's blades cut it no more (WorldCastBlades). Not in the snapshot or the hash.
	var blade_next := PackedFloat64Array()
	## The World._tick a LODESTAR bolt last hunted it (the snapshot's STATUS_LOCK while it is this step's or last's).
	var lock_tick := -10
	## The relics on it (WorldRelics), laid and lifted with World.ST_STONE and ST_BURNING in `status`: MEDUSA'S GAZE's s
	## of stone left and the seat whose gaze it was; PROMETHEUS' COAL's burn: s left, damage a second, s to its next
	## tick and the seat whose coal lit it.
	var stone_t := 0.0
	var stone_slot := -1
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_tick := 0.0
	var burn_slot := -1
	## The boss rule (WorldEnemies.uncast_room), a boss's only: the health that hits she did not cast may still take
	## from it, and the World.time it was last counted (-1: never, a full room).
	var uncast_left := 0.0
	var uncast_t := -1.0
	## The pace rule (Bosses.fight_secs), the Archlich's only: her age (`t`) when she became the Archlich, so her fight's
	## clock is t - final_t.
	var final_t := 0.0

class Shot:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var kind := 0 # Spells.shot_kind(spell, evo): what clients draw
	var spell := 0
	var evo := 0 # evolution id (Spells.evo_row): 0 none
	var pierce := 0 # enemies it may still pass through
	var hits := {} # enemy ids already hit by a piercing shot
	var dmg := 1.0
	var owner := 0
	var life := 1.0
	var r := 3.0
	var dead := false
	var splinter := false # an Ossuary Lance splinter: it never splinters again
	var star := false # a missile THE STAR added (the snapshot's World.SHOT_STAR): it flew at a foe of its own if one was in reach
	var wide := 0.0 # s of its flight THE EMPRESS added (a splinter's): while life is down to it, it flies her band (World.SHOT_WIDE)
	var home := 0.0 # px within which it turns toward the nearest foe (STARFALL); read once at its making
	var hunt := 0.0 # px within which it turns toward the toughest foe (LODESTAR)
	var turn := 0.0 # how fast either turns, per second
	var speed := 0.0 # px/s it flies, kept when it turns
	var tgt: Enemy = null # LODESTAR: the foe it hunts now (null: it picks one at its next step)
	var look := 0.0 # LODESTAR: seconds until it looks for a foe again (it found none)
	var echo := false # shot by an echo of THE HIGH PRIESTESS (the snapshot's World.SHOT_ECHO: pale)
	var volley := false # an arrow of a class level 5 VOLLEY (the snapshot's World.SHOT_VOLLEY): it pierces, drawn blazing

## A circle on the floor (kind Spells.CIRCLE_*): a rune circle, a vigil candle's light, GREEK FIRE's burning patch or
## WINTER VEIL's mist, which moves with its wizard. Each hurts every enemy standing in it every `tick_every` seconds
## from Spells.RUNE_ARM after it is laid (the mist slows them too), and the Seal of Solomon pulls enemies toward its
## centre (WorldCastCircles).
class Rune:
	var pos := Vector2.ZERO
	var r := 20.0
	var age := 0.0
	var life := 2.5
	var tick := 0.0 # seconds to the next damage tick
	var dmg := 1.0
	var owner := 0
	var evo := 0 # evolution id (Spells.evo_row): 0 none
	var pull := 0.0
	var kind := 0 # Spells.CIRCLE_*: the rune circle spell, a vigil candle's light, a fire patch or a veil's mist
	var tick_every := Spells.RUNE_TICK # seconds between its damage ticks (GREEK FIRE's patch_tick, WINTER VEIL's veil_tick)
	var plain := 0.0 # its radius without THE EMPRESS when she widened it (her band is plain..r, World.AREA_PLAIN), else 0
	var echo := false # laid by an echo of THE HIGH PRIESTESS (the snapshot marks its kind: Spells.ECHO_MARK, pale)

class EShot:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var kind := 0
	var life := 6.0
	var r := 3.0
	var dead := false

class Shrine:
	var kind := 0 # Gamble.SOLO or Gamble.TEAM
	var pos := Vector2.ZERO
	var life := 30.0
	var cost := 0
	var charge := 0.0 # seconds a wizard who can pay has stood on it (SOLO)
	var who := -1
	var pot := 0.0 # gold the table has paid in so far (TEAM)
	var paid: Dictionary = {} # slot -> gold she has paid into the pot (TEAM)

class Pickup:
	var kind := 0
	var value := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 10.0
	## The seat whose THE MOON (an XP gem) or CHARON'S OBOL (a coin, a gem) began its pull from beyond her plain reach.
	var moon := -1

## A thing a spell keeps in the World that is neither a shot nor a circle (docs/stage3_brief.md § 4.7). Today every
## one is a spirit blade (World.O_BLADE) circling its wizard (WorldCastBlades). The first seven fields are its row of
## snapshot()["o"] (World.O_FLOATS: kind, owner, x, y, a, b, t, evolved); the rest the World keeps for itself.
class SpellObject:
	var kind := 0 # World.O_*
	var owner := 0 # the seat whose spell it is
	var pos := Vector2.ZERO # a blade: where it stood when this step's cuts were found
	var a := 0.0 # a blade: its angle round its ring's centre, rad in [0, TAU)
	var b := 0.0 # a blade: its ring's radius, px (THE EMPRESS's area in it)
	var t := -1.0 # a blade: seconds since it last cut a foe; -1 while it has cut none since it was made
	var evo := 0 # its ring's evolution id (1: DANSE MACABRE's rings, a lent blade in them too)
	var ring := 1 # a blade: 1, or 2 for DANSE MACABRE's outer ring
	var star := false # a blade THE STAR added
	var lent := false # a blade an ORBIT lent

## A cast or a cut THE HIGH PRIESTESS has queued (World.echoes), due at World.time `due`: the whole cast to make again
## (`sp`, `lv`, `evo`, `dir` as first cast, `more` THE STAR's missiles then), or, for her blades (foe >= 0), the second
## cut of the foe with that id for `dmg` and a push of `knock`.
class EchoJob:
	var due := 0.0
	var slot := 0
	var sp := 0
	var lv := 1
	var evo := 0
	var dir := Vector2.ZERO
	var more := 0
	var foe := -1
	var who: Enemy = null # that foe
	var dmg := 0.0
	var knock := Vector2.ZERO
