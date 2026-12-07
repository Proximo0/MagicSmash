class_name ArenaEvents
extends RefCounted
## Arena: turns the tick's events into sound, particles, banners and reels.
## Static helpers: `a` is the Arena that owns the state.

const HURT_PITCH := [1.0, 1.15, 0.87, 1.3] ## the hurt sound by seat: a table hears who was hit
## The scorch a plain FIREBALL's blast (Spells.STATS "blast") leaves on the floor, px; a blast THE EMPRESS widens
## leaves one as much wider (EV_EXPLODE carries the radius the World used).
const BLAST_SCORCH := 10.0
## Words that pop (a card that changes how spells look: THE STAR, THE EMPRESS) pop for this many seconds.
const POP_LIFE := 0.5
## EV_RUNE's b holds the circle's kind in the bits after its slot and evolution bits (x16) and, past them, THE EMPRESS's
## band (World.AREA_PLAIN): this masks the kind out.
const RUNE_KIND_MASK := 63
## At the pick, an area of hers pulses out this many px past its edge, in this long.
const PULSE_REACH := 14.0
const PULSE_LIFE := 0.45
## THE STAR's and THE EMPRESS's pick words start this many px higher, clear of the wizard walking on.
const WORDS_LIFT := 12.0

## THE HIGH PRIESTESS's silver-blue (her card's), the seconds the sound of a LODESTAR hit on a big foe rests between two
## (twenty-five bolts hit a boss in a second), and the pale gold of its flash.
const ECHO_SILVER := ArenaDrawFx.ECHO_SILVER
const ECHO_PALE := ArenaDrawFx.ECHO_PALE
const LODE_SOUND_REST := 0.14
const LODE_GOLD := Color("ffe9a8")
## True between an echo's two EV_ECHO events (what the World does in between is the echo's: zaps and swings are drawn
## pale); the seats whose next echo flares brighter (a wizard who has just taken the card); when the last LODESTAR hit sounded.
static var _echoing := false
static var _echo_bright := {}
static var _lode_sound_t := -10.0


static func _handle_events(a: Arena, evs: Array) -> void:
	var bite := ArenaReadingMarks.bites(a) # THREE OF SWORDS: every hit a wizard makes bites
	for ev in evs:
		var pos := Vector2(ev[1], ev[2])
		match int(ev[0]):
			World.EV_CAST:
				var sp := int(ev[3])
				var cslot := int(ev[4]) & World.SHOT_SLOT_MASK # EV_CAST's b: the slot, + CAST_STAR (THE STAR added to the cast)
				var col := ArenaDrawFx._spell_color(a, sp, cslot)
				a.fx.cast_flash(pos, col, cslot)
				if int(ev[4]) & World.CAST_STAR != 0:
					a.fx.star_glint(pos, cslot)
				match sp:
					World.SP_ARCANE: Sfx.play("shoot_arcane", -6.0, 1.0, 0.06)
					World.SP_FIRE: Sfx.play("shoot_fire", -3.0, 1.0, 0.08)
					World.SP_FROST: Sfx.play("shoot_frost", -5.0, 1.0, 0.08)
					World.SP_STAR: Sfx.play("star", -6.0, 1.0, 0.08)
					World.SP_RUNE: Sfx.play("rune_cast", -5.0, a._fx_rng.randf_range(0.95, 1.1), 0.12)
					World.SP_BONE: Sfx.play("arrow", -5.0, a._fx_rng.randf_range(0.9, 1.05), 0.08)
					World.SP_CANDLE: Sfx.play("candle", -6.0, a._fx_rng.randf_range(0.95, 1.1), 0.12)
					World.SP_CLEAVE: Sfx.play("hit", -3.0, 0.7, 0.08)
			World.EV_ECHO:
				_echo_event(a, ev, pos)
			World.EV_LODE:
				_lode_event(a, ev, pos)
			World.EV_SWEEP: # a CLEAVE: a steel arc flash toward the swing; WHIRLWIND (+8): the same flash all the way round
				# ev[3]: the arc's middle angle, its reach and half its width as the World swung it (THE EMPRESS and THE
				# STAR widen them: WorldCastSweep); id 2 flashes as id 1 until a later job gives it a look.
				var slot := int(ev[4]) & Spells.EVO_SLOT_MASK
				var sw: Vector3 = ev[3]
				var full := sw.z >= PI # WHIRLWIND: the blade turns once round her, a little longer than an arc's flash
				a.fx.swing(pos, sw.y, sw.x, sw.z, ECHO_SILVER if _echoing else ArenaDrawFx._spell_color(a, World.SP_CLEAVE, slot), 0.26 if full else 0.25)
				_empress_band(a, pos, int(ev[4]), sw.y, 0.3, sw.x, sw.z) # the gold-green tip of the arc
			World.EV_HEX:
				# A hex (WorldCastHex): a throw from the staff's tip or a jump from the slain foe, along a bow of violet
				# motes that closes on the foe; EVIL EYE's burst, an eye thrown open as wide as the World hit. ev[4]: the
				# owner's slot + Spells.evo_bits + WorldCastHex.HEX_KIND_STEP x the kind; ev[3]: (from x, from y, radius).
				var hb := int(ev[4])
				var hkind := hb / WorldCastHex.HEX_KIND_STEP
				var hevil := Spells.bits_evo(hb % WorldCastHex.HEX_KIND_STEP) > 0
				var hv: Vector3 = ev[3]
				var hot: Color = ArenaDrawEnemies.HEX_HOT if hevil else ArenaDrawEnemies.HEX_VIOLET
				var body := pos + Vector2(0, -ArenaDrawEnemies.HEX_BODY)
				if hkind == WorldCastHex.HEX_BURST:
					var br := hv.z
					a.fx.flash(body, br * 0.8, hot, 0.14)
					a.fx.ring(pos, br * 0.25, br, 0.32, hot, 2.0)
					a.fx.ring(pos, 2.0, br * 0.7, 0.42, ArenaDrawEnemies.HEX_DEEP, 1.0)
					for k: int in range(16): # the eye's lids, flung open along a flat ring
						var d := Vector2.from_angle(k * TAU / 16.0)
						a.fx.spawn(body + Vector2(d.x * 4.0, d.y * 2.0), Vector2(d.x * 3.2, d.y * 1.3) * br, 0.38, 1.0,
							ArenaDrawEnemies.HEX_PALE, hot, true, 4.0)
					for k: int in range(-2, 3): # its slit of a pupil
						a.fx.spawn(body + Vector2(0, k * 2.0), Vector2.ZERO, 0.22, 2.0, Color.WHITE, hot, true, 0.0, 0.0, 0.0, true)
					a.fx.burst(body, 10, 90.0, 0.45, 1.0, ArenaDrawEnemies.HEX_PALE, ArenaDrawEnemies.HEX_DEEP, true, 60.0)
					Sfx.play("banish", -3.0, a._fx_rng.randf_range(0.75, 0.9), 0.08)
					a._add_shake(2.0)
				else:
					var jumped := hkind == WorldCastHex.HEX_JUMP
					var from := Vector2(hv.x, hv.y) + (Vector2(0, -ArenaDrawEnemies.HEX_BODY) if jumped else Vector2.ZERO)
					var to := body - from
					# A throw bows to one side; a jump hops up from the corpse. The motes nearest the foe last longest.
					var bow := Vector2(0, -(to.length() * 0.45 + 6.0)) if jumped \
						else to.orthogonal().normalized() * to.length() * (0.18 if a._fx_rng.randf() < 0.5 else -0.18)
					var n := clampi(int(to.length() / 5.0), 4, 24)
					for k: int in range(n + 1):
						var u := float(k) / n
						a.fx.spawn(from + to * u + bow * (4.0 * u * (1.0 - u)), Vector2(0, -6), 0.12 + 0.22 * u, 1.0,
							ArenaDrawEnemies.HEX_PALE, hot, true, 3.0)
					a.fx.ring(body, 12.0, 2.0, 0.24, hot, 1.0)
					a.fx.anim("fx_spark", 3, body, 0.16, ArenaDrawEnemies.HEX_PALE)
					if jumped:
						Sfx.play("orbit", -7.0, 0.7, 0.06)
					else:
						a.fx.flash(from, 5.0, hot, 0.1)
						Sfx.play("whisper", -10.0, a._fx_rng.randf_range(1.3, 1.5), 0.25)
					ArenaDrawEnemies._note_hex(a, pos, hevil)
			World.EV_BURST: # a JUSTICE burst: a pale ring the size of its reach and bone shards
				var br := float(ev[3])
				a.fx.ring(pos, br * 0.3, br, 0.25, Color("fff6e0"), 2.0)
				a.fx.burst(pos, 8, 70.0, 0.35, 1.0, Color.WHITE, Color("ffd94d"), true)
				Sfx.play("explode", -9.0, 1.4, 0.08)
			World.EV_RUNE:
				# ev[4]: the caster's slot, + Spells.evo_bits(id), +16 x the circle's kind (a candle lights quietly).
				# GREEK FIRE's patch catches with a soft fwoomp: a ring of flame out to its edge and embers thrown up.
				# WINTER VEIL's mist settles on her with a glassy chime: a ring of frost out to its edge and snow.
				var evo := Spells.bits_evo(int(ev[4])) > 0
				_empress_band(a, pos, int(ev[4]), float(ev[3]), 0.5)
				var kind := (int(ev[4]) >> 4) & RUNE_KIND_MASK
				if kind == Spells.CIRCLE_CANDLE:
					a.fx.ring(pos, float(ev[3]) * 0.4, float(ev[3]), 0.3, ArenaDrawFx._spell_color(a, World.SP_CANDLE, 0), 1.0)
				elif kind == Spells.CIRCLE_FIRE:
					a.fx.ring(pos, float(ev[3]) * 0.35, float(ev[3]), 0.3, ArenaDrawWorld.FIRE_PAL[1], 1.0)
					a.fx.burst(pos, 7, float(ev[3]) * 1.6, 0.5, 1.0, ArenaDrawWorld.FIRE_PAL[0], ArenaDrawWorld.FIRE_PAL[3], true, -40.0)
					Sfx.play("candle", -5.0, a._fx_rng.randf_range(0.7, 0.8), 0.07)
				elif kind == Spells.CIRCLE_VEIL:
					var ice: Color = a.SPELL_COLORS[World.SP_FROST]
					a.fx.ring(pos, float(ev[3]) * 0.2, float(ev[3]), 0.5, ice, 1.0)
					a.fx.burst(pos, 14, float(ev[3]) * 1.4, 0.8, 1.0, Color.WHITE, ice, true, 12.0)
					Sfx.play("shoot_frost", -3.0, 0.6, 0.2)
				else:
					var rc := ArenaDrawFx._spell_color(a, World.SP_RUNE, 0)
					a.fx.ring(pos, float(ev[3]) * 0.4, float(ev[3]), 0.3, a.SEAL_WHITE if evo else rc, 1.0)
					a.fx.burst(pos, 8, 40.0, 0.5, 1.0, a.RUNE_GOLD, rc, true, -30.0)
					if evo:
						Sfx.play("portal", -9.0, 1.4, 0.25)
			World.EV_HIT:
				a.fx.hit_spark(pos, Color(1, 1, 1) if int(ev[4]) < 0 else G.player_fx(int(ev[4])))
				Sfx.play("hit", -8.0, a._fx_rng.randf_range(0.9, 1.2), 0.04)
				ArenaDrawSkills.on_hit(a, pos, int(ev[4])) # VOLLEY II: an arrow passing through
				if int(ev[4]) >= 0 and bite:
					ArenaReadingMarks.on_hit(a, pos)
			World.EV_READING:
				# a Reading's rule acts: the Wands' and Cups' kinds (Readings.SHOW_*, under SHOW_ROW) are ArenaReadingFx's,
				# the Swords' and Pentacles' (SHOW_ROW + the row's index) ArenaReadingMarks'
				if int(ev[3]) < Readings.SHOW_ROW:
					ArenaReadingFx.reading_event(a, pos, int(ev[3]), ev[4])
				else:
					ArenaReadingMarks.on_event(a, ev)
			World.EV_DIE:
				var t := int(ev[3])
				a.fx.death(pos, t)
				Sfx.play("enemy_die", -2.0, a._fx_rng.randf_range(0.85, 1.15), 0.04)
				a._add_shake(1.5 if t != World.ORC else 3.0)
				var gc := [Color("2f7a2a"), Color("b7a98e"), Color("158f86"), Color("158f86"), Color("5a1a8a"), Color("4d5166"), Color("3b1f6e"), Color("4a1a7a"), Color("4f9a94"), Color("4e0f18"), Color("57546a"), Color("2e1a12")]
				if t == World.TOME:
					a.fx.burst(pos + Vector2(0, -6), 10, 70.0, 0.7, 1.5, Color("efe2c0"), Color("8a1f2c"), false, 60.0)
					Sfx.play("page_turn", -4.0, a._fx_rng.randf_range(0.9, 1.2), 0.1)
				elif t == World.WRAITH:
					Sfx.play("ghost", -8.0, a._fx_rng.randf_range(0.9, 1.3), 0.15)
				a._decal(pos + Vector2(0, 4), gc[clampi(t, 0, gc.size() - 1)], 4.0 if t != World.ORC else 7.0)
			World.EV_EXPLODE: # ev[3]: the blast's radius as the World hit with it (THE EMPRESS widens it)
				a.fx.explosion(pos, float(ev[3]))
				_empress_band(a, pos, int(ev[4]), float(ev[3]), 0.55) # blooms out past the old edge
				Sfx.play("explode", -2.0, a._fx_rng.randf_range(0.9, 1.1), 0.05)
				a._add_shake(3.0)
				a._decal(pos, Color("1a1020"), BLAST_SCORCH * float(ev[3]) / Spells.stat(World.SP_FIRE, "blast"))
			World.EV_ZAP: # ev[4]: the slot, + ZAP_STAR x THE STAR's jumps at the end, + ZAP_EVO x the evolution id
				var pts: PackedVector2Array = ev[3]
				var dies := int(ev[4]) / World.ZAP_EVO == 2 # DIES IRAE: the same white-gold light to the last foe, no fading
				if dies:
					ArenaDrawArcana.dies_bolt(a, pts)
				else:
					a.fx.bolt(pts, ECHO_SILVER if _echoing else a.SPELL_COLORS[World.SP_STORM])
				var added := mini((int(ev[4]) % World.ZAP_EVO) / World.ZAP_STAR, pts.size() - 1) # the jumps at the end THE STAR added: gold
				if added > 0:
					a.fx.bolt(pts.slice(pts.size() - 1 - added), ArenaDrawFx.STAR_GOLD, 0.2)
				if dies:
					continue # its sparks and its sound are dies_bolt's
				for pt in pts:
					a.fx.burst(pt, 3, 60.0, 0.2, 1.0, ECHO_PALE if _echoing else Color.WHITE, ECHO_SILVER if _echoing else Color("ffe84d"), true)
				Sfx.play("zap", -9.0 if _echoing else -5.0, a._fx_rng.randf_range(1.1, 1.3) if _echoing else a._fx_rng.randf_range(0.9, 1.15), 0.07)
			World.EV_SLAY:
				ArenaDrawArcana.dies_slay(a, pos)
			World.EV_TOWER:
				ArenaDrawArcana.tower_refill(a, pos, int(ev[3]), int(ev[4]))
			World.EV_JUDGE:
				ArenaDrawArcana.judgement_rise(a, pos, int(ev[3]))
			World.EV_NOVA: # ev[4]: its look (WorldPlayers.NOVA_*: plain, NOVA II's frost, AEGIS II's gold)
				var col := ArenaDrawSkills.nova_look(a, pos, int(ev[3]), int(ev[4]))
				Sfx.play("nova", 0.0, 1.0, 0.1)
				a._add_shake(9.0)
				# JUDGEMENT's rise (EV_JUDGE, same step) keeps the gold column first: a small gold wash, not the nova's
				a.screen_flash = ArenaDrawSkills.skill_wash(a, col, int(ev[4]))
				a._do_hitstop(0.08)
			World.EV_PICKUP:
				var k := int(ev[3])
				if k == World.PK_XP:
					Sfx.play("coin", -14.0, 1.5, 0.05)
					continue
				a.fx.sparkle(pos, ArenaDrawFx._pickup_color(a, k))
				match k:
					World.PK_COIN: Sfx.play("coin", -4.0)
					World.PK_GEM: Sfx.play("pickup", -3.0)
					World.PK_POTION: Sfx.play("heal")
					_: Sfx.play("powerup")
				# A tome says what it is by its colour and its spell: only the other pickups write their name.
				if a.PICKUP_NAMES[k] != "" and k not in World.TOMES:
					a.fx.text(pos + Vector2(0, -12), a.PICKUP_NAMES[k], ArenaDrawFx._pickup_color(a, k), 1.4)
			World.EV_HURT:
				a.fx.burst(pos, 14, 110.0, 0.4, 2.0, Color.WHITE, Color("ff2a4a"), true)
				Sfx.play("hurt", 0.0, HURT_PITCH[posmod(int(ev[3]), HURT_PITCH.size())]) # four seats, four pitches
				a._add_shake(4.0)
				if a._is_local_slot(int(ev[3])):
					a.screen_flash = Color(1, 0.1, 0.2, 0.35)
					# The hurt that leaves one heart (hp is already this snapshot's, and a hurt only ever lowers it).
					if int(a.vp.get(int(ev[3]), {}).get("hp", 99)) == 1:
						Sfx.play("low_health", -2.0, 1.0, 1.5)
			World.EV_PDIE:
				var col := G.player_color(int(ev[3]))
				a.fx.nova(pos, col)
				a.fx.burst(pos, 40, 160.0, 0.9, 2.0, Color.WHITE, col, true, 60.0, true)
				Sfx.play("player_die")
				Sfx.play("ghost", -4.0, 0.9)
				var dead_slot := int(ev[3])
				a._ghosts.append([pos + Vector2(0, 6), 0.0, G.wizard_of(dead_slot)])
				a._add_shake(7.0)
				var left := int(ev[4])
				a.fx.text(pos + Vector2(0, -16), "P%d DOWN!" % (int(ev[3]) + 1) if left > 0 else "P%d IS OUT!" % (int(ev[3]) + 1), col, 1.8, 1)
			World.EV_DOWN:
				Sfx.play("down", -2.0, 1.0, 0.3)
			World.EV_REVIVE:
				Sfx.play("revive", -2.0, 1.0, 0.3)
			World.EV_PHASE:
				Sfx.play("boss_phase", -1.0, 1.0, 0.5)
			World.EV_FATE:
				Sfx.play("fate", -3.0, 1.0, 0.3)
			World.EV_REDRAW:
				Sfx.play("redraw", -4.0, 1.0, 0.15)
			World.EV_BANISH:
				Sfx.play("banish", -3.0, 1.0, 0.15)
			World.EV_CALL:
				ArenaDrawFallen.on_call(a, ev)
			World.EV_DOOR:
				Sfx.play("door", -6.0, 1.0, 0.2)
			World.EV_ESHOT:
				var k := int(ev[3])
				if k == World.ES_ARROW:
					Sfx.play("arrow", -8.0, 1.0, 0.08)
				else:
					Sfx.play("enemy_shot", -9.0, 1.0 if k == World.ES_ORB else 0.7, 0.1)
					a.fx.flash(pos, 6.0, Color("c0263a"), 0.08)
			World.EV_SPLIT:
				a.fx.burst(pos, 16, 80.0, 0.5, 2.0, Color("d8fff6"), Color("158f86"), false, 200.0)
				Sfx.play("slime")
			World.EV_TELE:
				a.fx.teleport(pos, Color("ff4df2") if int(ev[3]) == 0 else Color("4dfff0"))
				Sfx.play("teleport", -6.0, 1.0, 0.1)
			World.EV_CHARGE:
				a.fx.text(pos + Vector2(0, -8), "!", Color("ff3030"), 0.6, 2)
				Sfx.play("charge", -3.0)
			World.EV_WAVE:
				var w := int(ev[3])
				# World waves count from 1 (wave 1 is 0:00 to 1:00); Lore counts run minutes from 0.
				if Lore.opens_act(w - 1):
					ArenaFateView._act_card(a, Lore.act_of(w - 1))
				if int(ev[4]) == 2:
					ArenaFateView._banner(a, Lore.ARCHLICH_TITLE, Lore.ARCHLICH_NAME + " DESCENDS", Color("ff4df2"), 3.2, true)
					ArenaFateView._arrival(a, "portraits/characters", "archlich", Lore.ARCHLICH_TITLE, Color("ff4df2"))
					Sfx.play("boss_roar", 0.0, 0.7)
					Sfx.play("bell_toll", -2.0)
				elif int(ev[4]) == 1:
					# A boss minute opens an act: its card holds the screen, and the boss's banner waits for it (EV_BOSS).
					Sfx.play("portal")
				elif w > 1:
					if not DoomView.minutes_quiet(a.doom_left): # THE LAST PAGE's clock tells the time while it runs
						ArenaFateView.minute_banner(a, w) # the minute's omen, its new foes, a near boss
						Sfx.play("wave_start", -4.0)
				else:
					ArenaFateView._act_card(a, 0)
					Sfx.play("wave_start")
				if int(ev[4]) == 0 and a.boss_f <= 0.0:
					Sfx.music(ArenaFateView._act_music(a))
			World.EV_RIFT:
				# A shrinking ring and a dark core warn where the group will burst out.
				var life := float(ev[4])
				a.fx.ring(pos, float(ev[3]) + 10.0, 3.0, life, Color("c0263a"), 2.0)
				a.fx.ring(pos, float(ev[3]) + 4.0, 1.0, life, Color("7a1226"), 3.0)
				a.fx.sparkle(pos, Color("c0263a"), 8)
				ArenaReadingMarks.on_rift(a, pos, float(ev[3]), life) # AMBUSH (SEAL II): half the warning, marked
			World.EV_URN:
				for k: int in range(10):
					a.fx.spawn(pos + Vector2(0, -4), Vector2.from_angle(a._fx_rng.randf() * TAU) * a._fx_rng.randf_range(30.0, 80.0)
						+ Vector2(0, -30), 0.6, 1.5, Color("b0643a"), Color("7a3f22"), false, 1.0, 220.0)
				Sfx.play("hit", -4.0, 0.7)
				if int(ev[3]) >= World.URN_CHEST:
					a.fx.sparkle(pos, Color("ff8af0") if int(ev[3]) == World.URN_CARD_DROP else Color("8fe3ff"), 14)
					Sfx.play("powerup", -4.0, 1.3)
			World.EV_CARD:
				var cidx := int(ev[3])
				if int(ev[4]) >= 8 and Save.profile.find_secret("urn_card"):
					a.fx.text(pos + Vector2(0, -24), "SECRET FOUND", Color("8bdcff"), 2.0)
				var card_slot := int(ev[4]) % 8 # never written back: the same event goes on to the clients
				var first := Save.add_card(cidx)
				a._cards.append({"idx": cidx, "slot": card_slot, "t": 0.0, "first": first})
				a.fx.burst(pos, 30, 120.0, 0.9, 2.0, Color.WHITE, Color("ff4df2"), true)
				a.fx.ring(pos, 4.0, 60.0, 0.7, Color("ffd94d"), 2.0)
				Sfx.play("card_flip") # no shake: the notice under the HUD (ArenaFateView._draw_card_reveal) must not jolt the fight
				Sfx.play("wave_clear", -2.0, 1.4)
			World.EV_CHEST:
				# a: the opener's seat, + WorldDrops.CHEST_MORE for each item past the first (NINE OF PENTACLES): its reel
				# stacks over the first one's.
				var code := int(ev[4])
				var more := int(ev[3]) / WorldDrops.CHEST_MORE
				a._reveals.append({"slot": int(ev[3]) % WorldDrops.CHEST_MORE, "pos": pos, "item": code / 8, "tier": code % 8,
					"t": -ArenaFateView.REVEAL_LAG * more, "shown": false, "more": more})
				Sfx.play("door", -6.0, 1.4)
				if more > 0:
					ArenaReadingMarks.on_second_item(a, int(ev[3]) % WorldDrops.CHEST_MORE, pos)
			World.EV_SATCHEL: # her satchel acts: a kept piece, a keepsake, a provision (CL § 46)
				ArenaDrawSatchel.on_event(a, ev, pos)
			World.EV_RELIC: # a relic acts (CL § 55): its look, and the first time its plate
				ArenaRelicView.on_event(a, ev, pos)
			World.EV_SHRINE_UP:
				var sk := int(ev[3])
				a.fx.ring(pos, 2.0, 30.0, 0.6, a.SHRINE_COLORS[sk], 2.0)
				a.fx.sparkle(pos, a.SHRINE_COLORS[sk], 14)
				if sk == Gamble.TEAM:
					ArenaFateView._banner(a, "THE FATE CARD", "THE TABLE PAYS, ONE FATE FOR ALL", a.SHRINE_COLORS[sk], 2.4)
					Sfx.play("portal", -4.0)
				else:
					a.fx.text(pos + Vector2(0, -20), "RUNE ALTAR", a.SHRINE_COLORS[sk], 1.2, 1)
					Sfx.play("candle", -2.0)
			World.EV_SHRINE:
				var code := int(ev[4])
				var bk := code / 16
				var spin: float = Tuning.shared().team_reel if bk == Gamble.TEAM else Tuning.shared().shrine_reel
				# A team reel waits for the one on show to finish (t below 0 while it waits); a = slot, + 8 for a dealt card.
				var t0 := ArenaFateView._team_reel_start(a._bets, a.REEL_SHOW) if bk == Gamble.TEAM else 0.0
				a._bets.append({"slot": int(ev[3]) % 8, "pos": pos, "kind": bk, "outcome": code % 16, "t": t0, "spin": spin, "shown": false,
					"seal": int(ev[3]) >= 8 + WorldShrines.SEAL_DEALT}) # MISFORTUNE's card at an act boss
				Sfx.play("coin", -2.0, 0.8)
				if bk == Gamble.TEAM:
					Sfx.play("card_deal")
					Sfx.play("whisper", -2.0)
					Sfx.music("music_boss")
				else:
					Sfx.play("rune_cast")
			World.EV_GAMBLE:
				var code := int(ev[4])
				var gk := code / 16
				var good := Gamble.is_good(gk, code % 16)
				var col := Color("8bff9e") if good else Color("ff3b5c")
				if gk == Gamble.TEAM:
					for q: Dictionary in a.vp.values():
						a.fx.burst(q.pos + Vector2(0, -8), 24, 120.0, 0.8, 2.0, Color.WHITE, col, true, 40.0, true)
					a.screen_flash = Color(col.r, col.g, col.b, 0.35)
					a._add_shake(6.0 if good else 10.0)
					Sfx.play("gong")
					Sfx.play("shrine_result", 0.0, 1.0 if good else 0.75)
				else:
					a.fx.burst(pos, 16, 90.0, 0.6, 1.5, Color.WHITE, col, true)
					Sfx.play("rune_good" if good else "rune_bad", -2.0)
			World.EV_SKILL: # a class skill: the nova's sound; its name over the hero and its look (ArenaDrawSkills)
				Sfx.play("nova", -4.0, 1.2, 0.1)
				ArenaDrawSkills.skill_event(a, ev, pos, evs)
			World.EV_SECOND: # a skill's second effect (class level 5): its look, its name the first time this run
				ArenaDrawSkills.second_event(a, ev, pos)
			World.EV_HEAL:
				a.fx.text(pos + Vector2(0, -10), "+%d" % int(ev[4]), Color("8bff9e"), 0.8, 1)
				Sfx.play("powerup", -8.0, 1.3, 0.1)
			World.EV_WARD:
				a.fx.text(pos + Vector2(0, -10), "BLOCKED", Color("8bdcff"), 0.8, 1)
				a.fx.ring(pos, 4.0, 16.0, 0.3, Color("8bdcff"), 2.0)
				Sfx.play("orbit", -4.0, 1.3)
			World.EV_OMEN:
				# b: (the ring's radius, 0 from the doors; the warning, s: AMBUSH halves it).
				var oi := int(ev[3])
				var ob: Vector2 = ev[4]
				var rr := ob.x
				ArenaFateView._banner(a, Lore.omen_name(oi), ArenaReadingMarks.omen_sub(Lore.omen_subtitle(oi), ob.y), Color("ff6a4d"), 2.2, true)
				Sfx.play("bell_toll", -3.0, 0.8)
				Sfx.play("whisper", -4.0)
				if rr > 0.0:
					# The ring the horde will rise on: it tightens onto its radius before they arrive.
					a.fx.ring(pos, rr + 40.0, rr, ob.y, Color("ff4d6a"), 2.0)
					a.fx.ring(pos, rr + 60.0, rr, ob.y * 0.8, Color("ffd23d"), 1.0)
				else:
					for d: Vector2 in World.DOORS:
						a.fx.flash(d, 24.0, Color("ff6a4d"), 0.6)
			World.EV_RAISE:
				a.fx.ring(pos, 4.0, 26.0, 0.5, Color("6dff9a"), 2.0)
				a.fx.burst(pos + Vector2(0, -4), 14, 60.0, 0.6, 1.5, Color("6dff9a"), Color("efe7d2"), true, -40.0)
				a.fx.text(pos + Vector2(0, -20), "RISE!", Color("6dff9a"), 0.8, 1)
				Sfx.play("portal", -6.0, 1.3, 0.2)
			World.EV_ELITE:
				var elite_name: String = a.ENEMY_NAMES[clampi(int(ev[3]), 0, a.ENEMY_NAMES.size() - 1)]
				a.fx.text(pos + Vector2(0, -20), "ELITE " + elite_name, Color("ffb84d"), 1.6, 1)
				a.fx.ring(pos, 2.0, 24.0, 0.5, Color("ffb84d"), 2.0)
				Sfx.play("charge", -2.0, 0.8)
			World.EV_BOSS:
				if int(ev[3]) == 0 and not ArenaDrawBoss.arrive(a, int(ev[4])) and not ArenaDrawBoss.made_final(evs):
					ArenaFateView._banner(a, "THE LICH LORD", Lore.LICH_NAME + " RISES", Color("ff4d6a"), 2.6, true)
					ArenaFateView._arrival(a, "cards/monsters", "lich", "THE LICH LORD", Color("ff4d6a"))
				Sfx.play("boss_roar", 0.0, 0.7 if int(ev[3]) == 1 else 1.0)
				Sfx.music("music_boss")
				a._add_shake(12.0 if int(ev[3]) == 1 else 8.0)
				a.screen_flash = Color(1.0, 0.3, 0.95, 0.5) if int(ev[3]) == 1 else Color(0.3, 1.0, 0.9, 0.4)
				if int(ev[3]) == 1:
					a.fx.nova(pos + Vector2(0, -16), Color("ff4df2"))
			World.EV_COMBO:
				var col := G.player_fx(int(ev[4]))
				# One call over the wizard who made it; big only for the rare x100 and beyond.
				var who: Vector2 = a.vp[int(ev[4])].pos if a.vp.has(int(ev[4])) else pos
				# The early calls come every few seconds in a big horde: a spark and a chime, so words stay rare.
				if int(ev[3]) < a.COMBO_WORDS:
					a.fx.sparkle(who + Vector2(0, -10), col, 8)
					Sfx.play("powerup", -8.0, 1.4)
				else:
					a.fx.text(who + Vector2(0, -22), World.COMBO_CALLS.get(int(ev[3]), "COMBO!"), col, 1.3,
						2 if int(ev[3]) >= 100 else 1)
					Sfx.play("powerup", -2.0, 1.2)
			World.EV_SPAWN:
				a.fx.teleport(pos, G.player_color(int(ev[3])))
				a.fx.ring(pos + Vector2(0, -6), 1.0, 30.0, 0.5, G.player_fx(int(ev[3])), 2.0)
				Sfx.play("teleport")
			World.EV_POWERUP:
				a.fx.sparkle(pos, ArenaDrawFx._pickup_color(a, int(ev[3])), 16)
				Sfx.play("orbit", -6.0)
			World.EV_BOSSDIE:
				for k in 6:
					a.fx.explosion(pos + Vector2(a._fx_rng.randf_range(-26, 26), a._fx_rng.randf_range(-26, 20)), 30.0)
				a.fx.nova(pos, Color("4dfff0"))
				Sfx.play("boss_fall")
				Sfx.play("explode", -3.0, 0.7)
				a._add_shake(12.0)
				a.screen_flash = Color(1, 1, 1, 0.8)
				a._do_hitstop(0.25)
				if int(ev[4]) == 1:
					ArenaFateView._banner(a, "ARCHLICH DESTROYED!", "+%d x COMBO" % (Bestiary.KINDS[World.LICH][Bestiary.K_SCORE] * World.FINAL_REWARD), Color("ff4df2"), 3.0)
				else:
					ArenaFateView._banner(a, ArenaDrawBoss.slain_title(false), "+5000 x COMBO", Color("4dfff0"), 3.0)
					Sfx.music(ArenaFateView._act_music(a))
			World.EV_VICTORY:
				a.victory = true
				Sfx.play("victory")
				Sfx.music("music_title")
				for q: Dictionary in a.vp.values():
					a.fx.burst(q.pos + Vector2(0, -8), 30, 140.0, 1.0, 2.0, Color.WHITE, Color("ffd94d"), true, 40.0, true)
			World.EV_RESULTS:
				a.results = Results.from_dict(ev[3])
			World.EV_BOOKED:
				ArenaOvertime.on_booked(a, ev)
			World.EV_OVERTIME:
				ArenaOvertime.on_event(a, ev)
			World.EV_GIFT:
				ArenaGifts.on_event(a, ev)
			World.EV_GAMEOVER:
				ArenaOvertime.on_gameover(a, ev) # after Overtime: still a victory, and its own part booked
				a.game_over = true
				a.game_over_t = 0.0
				a.final_score = int(ev[3])
				a.run_t = float(ev[1])
				book_run_once(a, {"score": a.final_score, "seconds": float(ev[1]), "kills": int(ev[2]), "liches": int(ev[4]),
					"won": a.victory, "results": a.results})
				if not a.victory:
					Sfx.music("music_gameover")
			World.EV_LEVELUP:
				var col := G.player_fx(int(ev[3]))
				a._lv_flash_t = a.time
				a.fx.text(pos, "LEVEL UP!", col, 1.4, 1)
				a.fx.level_up(pos + Vector2(0, 8), col)
				Sfx.play("level_up", -2.0)
			World.EV_PICK:
				var col := G.player_fx(int(ev[3]))
				var pop := POP_LIFE if int(ev[4]) == Upgrades.EMPRESS or int(ev[4]) == Upgrades.STAR else 0.0
				# THE STAR's words are her gold and THE EMPRESS's her crown's gold: they tie to the shots and bands that follow.
				if int(ev[4]) == Upgrades.STAR:
					col = ArenaDrawFx.STAR_GOLD
				elif int(ev[4]) == Upgrades.EMPRESS:
					col = ArenaDrawFx.EMPRESS_GOLD
				a.fx.text(pos - Vector2(0, WORDS_LIFT if pop > 0.0 else 0.0), Classes.card_name(int(a.vp.get(int(ev[3]), {}).get("cls", 0)), int(ev[4])) + "!", col, 1.4, 1, pop)
				if int(ev[4]) == Upgrades.STAR:
					a.fx.star_pick[int(ev[3])] = a.fx.clock # her glints are big and bright for the first seconds
					a.fx.star_glint(pos + Vector2(0, 8), int(ev[3]))
				elif int(ev[4]) == Upgrades.EMPRESS:
					_empress_pulse(a, int(ev[3]), pos + Vector2(0, 14))
				a.fx.sparkle(pos + Vector2(0, 10), col, 16)
				if int(ev[4]) == Upgrades.PRIESTESS:
					# Her words pop at the pick, and the next echo of this seat flares brighter.
					a.fx.text(pos + Vector2(0, -9), "CASTS COME TWICE", ECHO_SILVER, 1.6, 1)
					_echo_bright[int(ev[3])] = true
				if a.time - a._pick_sfx_t > 0.12:
					a._pick_sfx_t = a.time # four wizards picking at once play it once
					Sfx.play("card_pick", -6.0, 1.0, 0.2)
			World.EV_SLOTS:
				# The cap rises after the first boss (the first snapshot's cap is no news, nor TEN OF WANDS's 5 and 2).
				if int(ev[3]) > Upgrades.SLOTS_EARLY.x and int(ev[4]) > Upgrades.SLOTS_EARLY.y:
					ArenaFateView._banner(a, "THE FOURTH SLOTS OPEN", "A FOURTH SPELL SLOT AND A FOURTH ARCANA SLOT", Color("ffd94d"), 2.4, true)
			World.EV_LULL:
				a._lull_full = maxf(1.0, float(ev[3]))
				ArenaFateView._banner(a, "RESPITE", "THE HORDE REGROUPS  -  DRAW YOUR CARDS", Color("8bff9e"), 3.0, true)
				Sfx.play("wave_clear", -2.0, 0.8)
				ArenaTalk.start(a)
				for r in Net.my_slots():
					if a.vp.has(r.slot) and int(a.vp[r.slot].get("draws", 0)) > 0 and not ArenaTray._tray_shown(a, r.slot):
						a._tray_open[r.slot] = true
						if not (a.vp[r.slot].choices as Array).is_empty():
							ArenaTray._deal_tray(a, r.slot, int(a.vp[r.slot].offer), true) # opened by itself: the hand turns over
			World.EV_FROST:
				a.fx.burst(pos, 6, 70.0, 0.35, 1.0, Color.WHITE, a.SPELL_COLORS[World.SP_FROST], true)
				if float(ev[3]) > 0.0:
					a.fx.ring(pos, 0.4, float(ev[3]), 0.3, a.SPELL_COLORS[World.SP_FROST], 2.0)
					_empress_band(a, pos, int(ev[4]), float(ev[3]), 0.4)


## THE EMPRESS's band for an area event whose b is `b`: from the edge without her (b / World.AREA_PLAIN, whole px) out to
## `reach`, the edge with her; nothing when she did not widen it. `life` s; a sweep gives its arc (`ang`, `half`).
static func _empress_band(a: Arena, pos: Vector2, b: int, reach: float, life: float, ang := 0.0, half := PI) -> void:
	var plain := float(b / World.AREA_PLAIN)
	if plain <= 0.0 or plain >= reach:
		return
	a.fx.band(pos, plain, reach, life, ArenaDrawFx.EMPRESS_GREEN, ArenaDrawFx.EMPRESS_GOLD, ang, half)


## Taking THE EMPRESS: every area of `slot`'s on the screen (her circles and lights) pulses outward once, from its
## edge, its band blooming with it.
static func _empress_pulse(a: Arena, slot: int, feet: Vector2) -> void:
	# A crown of her colours spreads from the wizard first, so the pick shows even with no area of hers on screen.
	a.fx.ring(feet, 4.0, PULSE_REACH * 2.5, PULSE_LIFE * 1.5, ArenaDrawFx.EMPRESS_GOLD, 2.0)
	a.fx.ring(feet, 2.0, PULSE_REACH * 1.8, PULSE_LIFE * 1.8, ArenaDrawFx.EMPRESS_GREEN, 2.0)
	for c: Array in a.vr:
		if int(c[4]) != slot:
			continue
		var r := float(c[1])
		a.fx.ring(c[0], r, r + PULSE_REACH, PULSE_LIFE, ArenaDrawFx.EMPRESS_GOLD, 2.0)
		a.fx.ring(c[0], r * 0.8, r + PULSE_REACH * 0.5, PULSE_LIFE * 1.3, ArenaDrawFx.EMPRESS_GREEN, 1.0)


## An echo of THE HIGH PRIESTESS (World.EV_ECHO). a >= 0 at the staff's tip: the echoed cast of spell `a` begins, a ring
## and a flash of silver-blue and a soft chime (brighter the first time after the pick), and what the cast does until the
## closing event (a = -1) is drawn pale. b >= Spells.ECHO_MARK: the second cut of her blades, at the foe: a pale slash.
static func _echo_event(a: Arena, ev: Array, pos: Vector2) -> void:
	var sp := int(ev[3])
	var slot := int(ev[4])
	if sp < 0:
		_echoing = false
		return
	if slot >= Spells.ECHO_MARK:
		a.fx.hit_spark(pos, ECHO_PALE)
		a.fx.ring(pos, 2.0, 9.0, 0.22, ECHO_SILVER, 1.0)
		a.fx.swing(pos, 9.0, a._fx_rng.randf() * TAU, 0.9, ECHO_SILVER, 0.18)
		Sfx.play("rune_good", -13.0, a._fx_rng.randf_range(1.5, 1.7), 0.04)
		return
	_echoing = true
	var bright: bool = _echo_bright.get(slot, false)
	_echo_bright.erase(slot)
	a.fx.ring(pos, 2.0, 18.0 if bright else 12.0, 0.3, ECHO_SILVER, 1.0)
	a.fx.flash(pos, 11.0 if bright else 7.0, Color(ECHO_PALE, 0.9 if bright else 0.55), 0.16)
	a.fx.burst(pos, 10 if bright else 5, 50.0, 0.4, 1.0, ECHO_PALE, ECHO_SILVER, true, 10.0)
	Sfx.play("rune_good", -7.0 if bright else -11.0, a._fx_rng.randf_range(1.45, 1.6), 0.04)


## A LODESTAR bolt's heavy hit on an elite (a = 0) or a boss (a = 1): a wide pale-gold flash, a ring and sparks at the
## foe, a shake, and a deep thud that sounds at most once a LODE_SOUND_REST (the bolts arrive in dozens).
static func _lode_event(a: Arena, ev: Array, pos: Vector2) -> void:
	var boss := int(ev[3]) == 1
	a.fx.flash(pos, 17.0 if boss else 12.0, Color(LODE_GOLD, 0.8), 0.16)
	a.fx.ring(pos, 3.0, 20.0 if boss else 14.0, 0.28, LODE_GOLD, 2.0 if boss else 1.0)
	a.fx.burst(pos, 7 if boss else 5, 110.0, 0.35, 1.0, Color.WHITE, LODE_GOLD, true, 30.0)
	if a.time - _lode_sound_t > LODE_SOUND_REST:
		_lode_sound_t = a.time
		Sfx.play("explode", -7.0, 0.62 if boss else 0.75, 0.05)
		Sfx.play("hit", -4.0, 0.55, 0.04)
		a._add_shake(2.5 if boss else 1.5)


## Books the run in the profile (and on Steam, on the host) with what it earned: the one path for a game over, a
## confirmed QUIT TO TITLE and the window closing (Arena._book_run_now). `run` holds score, seconds, kills,
## liches, won and results (a Results or null); the seal, act and party come from the arena, the urns broken
## (Profile.urns) from its World (a LAN client has none and books 0). Once per run: a second call does nothing.
static func book_run_once(a: Arena, run: Dictionary) -> void:
	if a.run_booked:
		return
	a.run_booked = true
	var party := Achievements.party_of(a.vp.values(), a.seal)
	var res: Variant = run.get("results")
	a.crystals_earned = G.finish_run({"score": int(run.get("score", 0)), "seconds": float(run.get("seconds", 0.0)),
		"kills": int(run.get("kills", 0)), "liches": int(run.get("liches", 0)), "won": bool(run.get("won", false)),
		"seal": a.seal, "act": a.act, "results": res, "party": party, "reading": ArenaReadingMarks.key(a),
		"daily": Net.daily, "urns": a.world.urns_broken if a.world != null else 0})
	if a.is_host:
		Platform.finish_run(res as Results, bool(run.get("won", false)), float(run.get("seconds", 0.0)), party)
