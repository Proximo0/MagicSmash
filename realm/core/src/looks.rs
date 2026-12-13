//! A hero's look: what she chose at creation, packed into `Sheet::look` (rules 2, looks). Heroes of one race and
//! class are told apart by these and by nothing else: no marks, no rings, no badges.
//!
//! The client draws a look from index pictures and one palette picture (`realm/client/art/hero_palette.png`,
//! built by `tools/char3d/looks_palette.py`): a pixel names a palette row and a tone, and the rows below `MARK_SKIN`
//! and up are placeholders this module turns into the row the look picks. The gateway keeps only looks that
//! `checked` passes, so a client can never be sent a look it cannot draw.

/// Hair styles (0 is SHAVEN), hair colours, skins of a race, faces (0 is BARE), cloaks (0 is NONE), dyes.
pub const HAIRS: u32 = 8;
pub const HAIR_COLOURS: u32 = 12;
pub const SKINS: u32 = 6;
pub const FACES: u32 = 7;
pub const CLOAKS: u32 = 4;
pub const DYES: u32 = 16;
/// Set in every look this module made. A value without it is from before looks (a palette and a mark): such a hero
/// wears her race and class's own look.
pub const SET: u32 = 1 << 31;

// Where each choice sits in the word.
const HAIR_AT: u32 = 0;
const HAIR_COLOUR_AT: u32 = 3;
const SKIN_AT: u32 = 7;
const FACE_AT: u32 = 10;
const BARE_AT: u32 = 13;
const CLOAK_AT: u32 = 14;
const CLOAK_COLOUR_AT: u32 = 16;
const FIRST_AT: u32 = 20;
const SECOND_AT: u32 = 24;
const WORN_AT: u32 = 28;
/// The bits a look uses, without `SET`: what the client's figures carry per hero.
pub const BITS: u32 = 31;
/// The armour she wears shows on her (13 Dec 2026): `Look::worn` 0 is her class's own outfit, 1..6 the tier of her
/// body armour (PILGRIM'S, HANGED, BOG, HERMIT'S, GILDED, ASHEN: the loot's tier + 1). Not a choice: the gateway
/// sets it from what she wears whenever it sends her look (`with_worn`), and her metal takes that tier's finish.
pub const WORN_TIERS: u8 = 6;

/// The palette picture: 8 tones a row; a row a material. Rows from `ROW_SKIN`: 8 skins a race; from `ROW_HAIR` the
/// hair colours; from `ROW_DYE` the dyes.
pub const PALETTE_TONES: usize = 8;
pub const PALETTE_ROWS: usize = ROW_WORN + WORN_TIERS as usize * FIXED_ROWS;
pub const ROW_SKIN: usize = 120;
pub const ROW_HAIR: usize = 184;
pub const ROW_DYE: usize = 200;
/// The fixed materials' rows (`ROW_FIXED` up to `FIXED_ROWS` of them) again for each worn tier, from `ROW_WORN`:
/// a metal row in a tier's finish, any other as it is.
pub const ROW_FIXED: usize = 2;
pub const FIXED_ROWS: usize = 48;
pub const ROW_WORN: usize = 256;
/// What a picture's pixel says where the look decides.
pub const MARK_SKIN: u8 = 240;
pub const MARK_HAIR: u8 = 241;
pub const MARK_FIRST: u8 = 242;
pub const MARK_SECOND: u8 = 243;
pub const MARK_CLOAK: u8 = 244;
/// A head tile's pixel that takes the bare head's pixel away.
pub const ERASE: u8 = 255;
/// A pixel's third byte: a seam (drawn at `SEAM_PCT` of its tone), and a body pixel the head is drawn over.
pub const BIT_SEAM: u8 = 128;
pub const BIT_FRONT: u8 = 64;
pub const SEAM_PCT: u32 = 62;
/// A race's head tiles, by row: the bare head, then what each hair, each face and each class's headgear changes.
pub const TILE_HAIR: usize = 1;
pub const TILE_FACE: usize = TILE_HAIR + HAIRS as usize - 1;
pub const TILE_GEAR: usize = TILE_FACE + FACES as usize - 1;
/// What a class's headgear covers (by class): 1 her hair, 2 her face too (a great helm); 0 a class with a bare head.
pub const GEAR_HIDES: [u8; 7] = [0, 3, 1, 1, 0, 3, 1];
pub const HIDES_HAIR: u8 = 1;
pub const HIDES_FACE: u8 = 2;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Look {
    pub hair: u8,
    pub hair_colour: u8,
    pub skin: u8,
    pub face: u8,
    /// She goes without her class's helm or hood.
    pub bare_head: bool,
    pub cloak: u8,
    pub cloak_colour: u8,
    /// Her first colour (the surcoat, robe or gambeson) and her second (plume, stole, jerkin).
    pub first: u8,
    pub second: u8,
    /// The tier of the armour she wears (0 none, 1..`WORN_TIERS`); see `WORN_TIERS`.
    pub worn: u8,
}

const fn field(v: u32, at: u32, bits: u32) -> u8 {
    ((v >> at) & ((1 << bits) - 1)) as u8
}

impl Look {
    pub const fn pack(&self) -> u32 {
        SET | (self.hair as u32) << HAIR_AT
            | (self.hair_colour as u32) << HAIR_COLOUR_AT
            | (self.skin as u32) << SKIN_AT
            | (self.face as u32) << FACE_AT
            | (self.bare_head as u32) << BARE_AT
            | (self.cloak as u32) << CLOAK_AT
            | (self.cloak_colour as u32) << CLOAK_COLOUR_AT
            | (self.first as u32) << FIRST_AT
            | (self.second as u32) << SECOND_AT
            | (self.worn as u32) << WORN_AT
    }

    pub const fn unpack(v: u32) -> Look {
        Look {
            hair: field(v, HAIR_AT, 3),
            hair_colour: field(v, HAIR_COLOUR_AT, 4),
            skin: field(v, SKIN_AT, 3),
            face: field(v, FACE_AT, 3),
            bare_head: field(v, BARE_AT, 1) != 0,
            cloak: field(v, CLOAK_AT, 2),
            cloak_colour: field(v, CLOAK_COLOUR_AT, 4),
            first: field(v, FIRST_AT, 4),
            second: field(v, SECOND_AT, 4),
            worn: field(v, WORN_AT, 3),
        }
    }

    /// Every choice is one the tables hold.
    pub const fn valid(&self) -> bool {
        (self.hair as u32) < HAIRS
            && (self.hair_colour as u32) < HAIR_COLOURS
            && (self.skin as u32) < SKINS
            && (self.face as u32) < FACES
            && (self.cloak as u32) < CLOAKS
            && (self.cloak_colour as u32) < DYES
            && (self.first as u32) < DYES
            && (self.second as u32) < DYES
            && self.worn <= WORN_TIERS
    }
}

// Hair, hair colour, face of each race as she comes; first and second colour, cloak and its colour of each class.
const RACE_LOOKS: [(u8, u8, u8); 5] = [(1, 1, 0), (2, 6, 0), (1, 3, 3), (0, 0, 0), (6, 2, 0)];
const CLASS_LOOKS: [(u8, u8, u8, u8); 7] = [(15, 14, 0, 15), (0, 0, 2, 0), (9, 10, 0, 9), (4, 15, 1, 4), (12, 0, 0, 12), (12, 3, 2, 12), (7, 3, 0, 7)];
pub const ELF: u8 = 1;

/// The look a race and class come in: what every hero of them wore before looks, as near as the choices go.
pub const fn default_look(race: u8, class: u8) -> Look {
    let r = RACE_LOOKS[race as usize % RACE_LOOKS.len()];
    let c = CLASS_LOOKS[class as usize % CLASS_LOOKS.len()];
    let hides = GEAR_HIDES[class as usize % GEAR_HIDES.len()];
    Look {
        hair: r.0,
        // The old priest is grey.
        hair_colour: if class == 4 && race == 0 { 7 } else { r.1 },
        skin: 0,
        face: r.2,
        // An elf lets her hood down: her hair and ears are how the race reads.
        bare_head: race == ELF && hides == HIDES_HAIR,
        cloak: c.2,
        cloak_colour: c.3,
        first: c.0,
        second: c.1,
        worn: 0,
    }
}

/// Her look with the armour she wears (0 none, else the tier of her body armour + 1, at most `WORN_TIERS`).
pub const fn with_worn(look: u32, worn: u8) -> u32 {
    let w = if worn > WORN_TIERS { WORN_TIERS } else { worn };
    (look & !(7 << WORN_AT)) | (w as u32) << WORN_AT
}

/// A look the client asked for, or `None` when it is not one a hero can wear. A value from before looks (no `SET`)
/// is her race and class's own.
pub const fn checked(race: u8, class: u8, look: u32) -> Option<u32> {
    if look & SET == 0 {
        return Some(default_look(race, class).pack());
    }
    let l = Look::unpack(look);
    if l.valid() && look == l.pack() { Some(look) } else { None }
}

/// The look to draw for any stored value: itself when it is good, else her race and class's own.
pub const fn shown(race: u8, class: u8, look: u32) -> u32 {
    match checked(race, class, look) {
        Some(l) => l,
        None => default_look(race, class).pack(),
    }
}

/// A look from a seed, for bots and townsfolk: her race and class's own with other hair, face, skin, colours and
/// cloak, the same for the same seed on every machine.
pub const fn varied(race: u8, class: u8, seed: u32) -> u32 {
    let mut l = default_look(race, class);
    let mut h = seed.wrapping_mul(2_654_435_761) ^ 0x9E37_79B9;
    h ^= h >> 15;
    h = h.wrapping_mul(2_246_822_519);
    h ^= h >> 13;
    l.hair = (h % HAIRS) as u8;
    l.hair_colour = ((h >> 3) % HAIR_COLOURS) as u8;
    l.skin = ((h >> 7) % SKINS) as u8;
    l.face = if (h >> 10) % 3 == 0 { ((h >> 12) % FACES) as u8 } else { l.face };
    l.bare_head = (h >> 15) % 4 == 0 || l.bare_head;
    l.cloak = ((h >> 17) % CLOAKS) as u8;
    l.cloak_colour = ((h >> 19) % DYES) as u8;
    l.first = ((h >> 23) % DYES) as u8;
    l.second = ((h >> 27) % DYES) as u8;
    l.pack()
}

/// The palette row of a pixel's row byte for a hero of `race` wearing `look` (a placeholder becomes her choice).
pub const fn palette_row(row: u8, race: u8, look: &Look) -> usize {
    match row {
        MARK_SKIN => ROW_SKIN + (race as usize % 8) * 8 + look.skin as usize,
        MARK_HAIR => ROW_HAIR + look.hair_colour as usize,
        MARK_FIRST => ROW_DYE + look.first as usize,
        MARK_SECOND => ROW_DYE + look.second as usize,
        MARK_CLOAK => ROW_DYE + look.cloak_colour as usize,
        r if look.worn > 0 && (r as usize) >= ROW_FIXED && (r as usize) < ROW_FIXED + FIXED_ROWS => {
            ROW_WORN + (look.worn as usize - 1) * FIXED_ROWS + (r as usize - ROW_FIXED)
        }
        r => r as usize,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_look_packs_and_unpacks_and_only_good_ones_pass() {
        for race in 0..4u8 {
            for class in 0..6u8 {
                let d = default_look(race, class);
                assert!(d.valid(), "race {race} class {class}");
                assert_eq!(Look::unpack(d.pack()), d);
                assert_eq!(checked(race, class, d.pack()), Some(d.pack()));
                // A value from before looks (a palette and a mark, or a bot's number) is her own look.
                assert_eq!(checked(race, class, 0x0203), Some(d.pack()));
                for seed in 0..200 {
                    let v = varied(race, class, seed);
                    assert_eq!(checked(race, class, v), Some(v), "seed {seed}");
                }
            }
        }
        let mut bad = default_look(0, 1);
        bad.hair_colour = HAIR_COLOURS as u8;
        assert_eq!(checked(0, 1, bad.pack()), None, "a hair colour the tables do not hold");
        bad = default_look(0, 1);
        bad.skin = SKINS as u8;
        assert_eq!(checked(0, 1, bad.pack()), None);
        assert_eq!(checked(0, 1, default_look(0, 1).pack() | 7 << WORN_AT), None, "a worn tier the loot has not");
        let worn = with_worn(default_look(0, 1).pack(), 4);
        assert_eq!((checked(0, 1, worn), Look::unpack(worn).worn), (Some(worn), 4), "the armour she wears is kept");
        assert_eq!(with_worn(worn, 0), default_look(0, 1).pack());
        assert_eq!(shown(0, 1, bad.pack()), default_look(0, 1).pack(), "a bad stored look is drawn as her own");
        assert!(with_worn(default_look(0, 1).pack(), WORN_TIERS) & !SET < 1 << BITS);
    }

    #[test]
    fn seeds_give_many_looks() {
        let mut seen: Vec<u32> = (0..500).map(|s| varied(0, 1, s)).collect();
        seen.sort_unstable();
        seen.dedup();
        assert!(seen.len() > 450, "{} looks of 500 seeds", seen.len());
    }

    #[test]
    fn placeholders_become_the_looks_rows() {
        let mut l = Look { hair: 2, hair_colour: 5, skin: 3, face: 0, bare_head: false, cloak: 1, cloak_colour: 7, first: 9, second: 15, worn: 0 };
        assert_eq!(palette_row(MARK_SKIN, 2, &l), ROW_SKIN + 16 + 3);
        assert_eq!(palette_row(MARK_HAIR, 0, &l), ROW_HAIR + 5);
        assert_eq!(palette_row(MARK_FIRST, 0, &l), ROW_DYE + 9);
        assert_eq!(palette_row(MARK_SECOND, 0, &l), ROW_DYE + 15);
        assert_eq!(palette_row(MARK_CLOAK, 0, &l), ROW_DYE + 7);
        assert_eq!(palette_row(17, 3, &l), 17);
        l.worn = 3;
        assert_eq!(palette_row(17, 3, &l), ROW_WORN + 2 * FIXED_ROWS + 15, "her metal in the BOG tier's finish");
        assert_eq!(palette_row(MARK_FIRST, 0, &l), ROW_DYE + 9, "her colours are hers whatever she wears");
        assert!(ROW_FIXED + FIXED_ROWS <= ROW_SKIN);
        assert!(ROW_DYE + DYES as usize <= MARK_SKIN as usize && ROW_HAIR + HAIR_COLOURS as usize <= ROW_DYE);
        assert_eq!((TILE_FACE, TILE_GEAR), (8, 14));
    }
}
