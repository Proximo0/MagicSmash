//! A hero's picture in her look, composed on the CPU: the town, the hero lists and the field's own hero draw the
//! textures made here; the field's other heroes are composed per pixel by `figures_hero.gdshader`, which follows the
//! same steps (keep the two alike).
//!
//! The pictures are index pictures (`tools/char3d/looks_post.py`): byte 0 a palette row, byte 1 the tone in its top
//! three bits, byte 2 bits (`BIT_SEAM`, `BIT_FRONT`), byte 3 255 where there is a pixel. A frame is her body (no head,
//! no cloak); her head is a tile of her race's parts picture, by the way the head is turned in that frame: the bare
//! head, then what her face, her hair and her class's headgear change on it; her cloak a tile behind the body.

use godot::prelude::*;
use realm_core::looks::{self, palette_row, Look, BIT_FRONT, BIT_SEAM, ERASE, GEAR_HIDES, HIDES_FACE, HIDES_HAIR, PALETTE_TONES, SEAM_PCT, TILE_FACE, TILE_GEAR, TILE_HAIR};

/// Ints a frame in a strip's marks: where the head tile's top left goes and which turn it is, the same for the cloak.
pub const MARKS: usize = 6;

/// A picture of tiles: `tile` px each, a column a turn, a row a part.
pub struct Tiles<'a> {
    pub px: &'a [u8],
    pub w: usize,
    pub tile: (usize, usize),
}

impl Tiles<'_> {
    /// The pixel `(x, y)` of the tile in `row` and column `turn` (nothing outside the tile or the picture).
    fn at(&self, row: usize, turn: usize, x: i32, y: i32) -> [u8; 4] {
        if x < 0 || y < 0 || x as usize >= self.tile.0 || y as usize >= self.tile.1 {
            return [0; 4];
        }
        let i = ((row * self.tile.1 + y as usize) * self.w + turn * self.tile.0 + x as usize) * 4;
        if (turn + 1) * self.tile.0 > self.w || i + 4 > self.px.len() {
            return [0; 4];
        }
        [self.px[i], self.px[i + 1], self.px[i + 2], self.px[i + 3]]
    }
}

/// The hero a strip is composed for.
pub struct Who {
    pub race: u8,
    pub class: u8,
    /// Her race has this class's headgear drawn.
    pub has_gear: bool,
    pub look: Look,
    /// The class whose headgear her head shows (`realm_core::wears::helm_class`): her own, or her armour set's.
    pub helm: u8,
}

impl Who {
    /// The rows of her head tiles laid over the bare head, in order: face, hair, headgear.
    pub fn head_rows(&self) -> [Option<usize>; 3] {
        let gear = (self.has_gear || self.helm != self.class) && !self.look.bare_head;
        let hides = if gear { GEAR_HIDES[self.helm as usize % GEAR_HIDES.len()] } else { 0 };
        [
            (self.look.face > 0 && hides & HIDES_FACE == 0).then(|| TILE_FACE + self.look.face as usize - 1),
            (self.look.hair > 0 && hides & HIDES_HAIR == 0).then(|| TILE_HAIR + self.look.hair as usize - 1),
            gear.then(|| TILE_GEAR + self.helm as usize),
        ]
    }
}

/// The index pixel of her figure at `(x, y)` of a frame whose body pixel there is `body`.
pub fn figure_pixel(body: [u8; 4], x: i32, y: i32, mark: &[i32], heads: &Tiles, cloaks: &Tiles, who: &Who, rows: &[Option<usize>; 3]) -> [u8; 4] {
    let mut px = body;
    let (tx, ty, turn) = (x - mark[0], y - mark[1], mark[2].max(0) as usize);
    let mut head = heads.at(0, turn, tx, ty);
    for row in rows.iter().flatten() {
        let d = heads.at(*row, turn, tx, ty);
        if d[3] != 0 {
            head = if d[0] == ERASE { [0; 4] } else { d };
        }
    }
    if head[3] != 0 && (body[3] == 0 || body[2] & BIT_FRONT != 0) {
        px = head;
    }
    if px[3] == 0 && who.look.cloak > 0 {
        let c = cloaks.at(who.look.cloak as usize - 1, mark[5].max(0) as usize, x - mark[3], y - mark[4]);
        if c[3] != 0 {
            px = c;
        }
    }
    px
}

/// An index pixel's colour: its palette row (a placeholder is her look's), its tone, darker on a seam.
pub fn colour(px: [u8; 4], palette: &[u8], who: &Who) -> [u8; 4] {
    if px[3] == 0 {
        return [0; 4];
    }
    let i = (palette_row(px[0], who.race, &who.look) * PALETTE_TONES + (px[1] >> 5) as usize) * 4;
    if i + 3 > palette.len() {
        return [0; 4];
    }
    let seam = |c: u8| if px[2] & BIT_SEAM != 0 { (u32::from(c) * SEAM_PCT / 100) as u8 } else { c };
    [seam(palette[i]), seam(palette[i + 1]), seam(palette[i + 2]), 255]
}

/// A strip of `frames` frames (`w` x `h` px in all, an index picture) as her picture in colour. `marks` holds
/// `MARKS` ints a frame; a strip with fewer marks than frames is drawn without head or cloak there.
pub fn compose(strip: &[u8], w: usize, h: usize, frames: usize, marks: &[i32], heads: &Tiles, cloaks: &Tiles, palette: &[u8], who: &Who) -> Vec<u8> {
    compose_geared(strip, w, h, frames, marks, heads, cloaks, palette, who, None)
}

/// `compose` with what she wears laid on her body first (`crate::gear`).
#[allow(clippy::too_many_arguments)]
pub fn compose_geared(strip: &[u8], w: usize, h: usize, frames: usize, marks: &[i32], heads: &Tiles, cloaks: &Tiles, palette: &[u8], who: &Who, gear: Option<&crate::gear::Gear>) -> Vec<u8> {
    let mut out = vec![0u8; w * h * 4];
    if frames == 0 || strip.len() < w * h * 4 {
        return out;
    }
    let fw = w / frames;
    let rows = who.head_rows();
    let none = [i32::MIN / 2, i32::MIN / 2, 0, i32::MIN / 2, i32::MIN / 2, 0];
    for f in 0..frames {
        let mark = marks.get(f * MARKS..(f + 1) * MARKS).unwrap_or(&none);
        for y in 0..h {
            for x in 0..fw {
                let i = (y * w + f * fw + x) * 4;
                let mut body = [strip[i], strip[i + 1], strip[i + 2], strip[i + 3]];
                if let Some(g) = gear {
                    body = g.layered(body, f, x as i32, y as i32);
                }
                let px = figure_pixel(body, x as i32, y as i32, mark, heads, cloaks, who, &rows);
                out[i..i + 4].copy_from_slice(&colour(px, palette, who));
            }
        }
    }
    out
}

/// A look's choices in the order GDScript holds them: hair, hair colour, skin, face, bare head, cloak, cloak colour,
/// first colour, second colour.
pub const FIELDS: usize = 9;

fn fields_of(l: &Look) -> [i32; FIELDS] {
    [l.hair, l.hair_colour, l.skin, l.face, u8::from(l.bare_head), l.cloak, l.cloak_colour, l.first, l.second].map(i32::from)
}

fn look_of(f: &[i32]) -> Option<Look> {
    let v = |i: usize| f.get(i).and_then(|&x| u8::try_from(x).ok());
    Some(Look { hair: v(0)?, hair_colour: v(1)?, skin: v(2)?, face: v(3)?, bare_head: v(4)? != 0, cloak: v(5)?, cloak_colour: v(6)?, first: v(7)?, second: v(8)?, worn: 0 })
}

/// A look as GDScript carries it (the look's u32 in an int's low 32 bits, what shows of her gear above them:
/// `GwWire.look_with_wears`) to the core's word; a negative int is 0 (a hero's own look).
fn word(look: i64) -> u32 {
    if look < 0 { 0 } else { (look as u64 & 0xFFFF_FFFF) as u32 }
}

/// What shows of her gear (`realm_core::wears`) in a look as GDScript carries it.
pub fn wears_word(look: i64) -> u32 {
    if look < 0 { 0 } else { realm_core::wears::checked((look as u64 >> 32) as u32) }
}

/// A look word and her gear in one int, as GDScript carries them.
pub fn carried(look: u32, wears: u32) -> i64 {
    (u64::from(look) | u64::from(realm_core::wears::checked(wears)) << 32) as i64
}

/// The looks of heroes, for GDScript: the core's tables and checks (`realm_core::looks`), and `bake`.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct RealmLooks {}

#[godot_api]
impl RealmLooks {
    /// How many of each choice there are: hairs, hair colours, skins, faces, cloaks, dyes.
    #[func]
    fn counts() -> PackedInt32Array {
        PackedInt32Array::from([looks::HAIRS, looks::HAIR_COLOURS, looks::SKINS, looks::FACES, looks::CLOAKS, looks::DYES].map(|v| v as i32).as_slice())
    }

    /// The numbers the pictures and the hero shader share with the core: the palette's rows of skin, hair and dye,
    /// its tones a row, the first placeholder row, the erase row, the bits of seam and front, the seam's per cent,
    /// the head tile rows of hair, face and headgear, then what each class's headgear hides.
    #[func]
    fn layout() -> PackedInt32Array {
        let mut v: Vec<i32> = vec![
            looks::ROW_SKIN as i32,
            looks::ROW_HAIR as i32,
            looks::ROW_DYE as i32,
            PALETTE_TONES as i32,
            i32::from(looks::MARK_SKIN),
            i32::from(ERASE),
            i32::from(BIT_SEAM),
            i32::from(BIT_FRONT),
            SEAM_PCT as i32,
            TILE_HAIR as i32,
            TILE_FACE as i32,
            TILE_GEAR as i32,
        ];
        v.extend(GEAR_HIDES.iter().map(|&h| i32::from(h)));
        PackedInt32Array::from(v.as_slice())
    }

    /// Where the worn tiers' rows are (`realm_core::looks`): the first fixed row, the fixed rows a tier, the first
    /// tier's first row; then the tiers.
    #[func]
    fn worn_layout() -> PackedInt32Array {
        PackedInt32Array::from([looks::ROW_FIXED as i32, looks::FIXED_ROWS as i32, looks::ROW_WORN as i32, i32::from(looks::WORN_TIERS)].as_slice())
    }

    /// The class whose headgear shows for each armour set, CLOTH to PLATE (`realm_core::wears::SET_HELM_CLASS`).
    #[func]
    fn set_helms() -> PackedInt32Array {
        PackedInt32Array::from(realm_core::wears::SET_HELM_CLASS.map(i32::from).as_slice())
    }

    /// The armour tier a look shows (0 none, 1..6).
    #[func]
    fn worn(look: i64) -> i32 {
        i32::from(Look::unpack(word(look)).worn)
    }

    /// A look with the armour of `tier` on (0 none, 1..6: the loot's tier + 1).
    #[func]
    fn with_worn(look: i64, tier: i32) -> i64 {
        carried(looks::with_worn(word(look), tier.clamp(0, 255) as u8), wears_word(look))
    }

    /// The look a race and class come in.
    #[func]
    fn own(race: i32, class: i32) -> i64 {
        i64::from(looks::default_look(race.clamp(0, 255) as u8, class.clamp(0, 255) as u8).pack())
    }

    /// The look drawn for a stored value: itself when a hero can wear it, else her race and class's own.
    #[func]
    fn shown(race: i32, class: i32, look: i64) -> i64 {
        carried(looks::shown(race.clamp(0, 255) as u8, class.clamp(0, 255) as u8, word(look)), wears_word(look))
    }

    /// A look with what shows of her gear: her weapon's kind (-1 none, `realm_core::tables::WEAPON_KINDS`), her body
    /// armour's weight (-1 none, 0 CLOTH .. 3 PLATE), and whether either is PRISMATIC.
    #[func]
    fn with_wears(look: i64, weapon: i32, body: i32, prismatic: bool) -> i64 {
        let k = |v: i32| u8::try_from(v).ok();
        carried(word(look), realm_core::wears::pack(k(weapon), k(body), prismatic))
    }

    /// The layers her figure draws for what she wears: [the armour set (0 her class's own outfit, 1 CLOTH .. 4
    /// PLATE), the weapon (its place in her class's grip list, 0 her own), 1 when PRISMATIC].
    #[func]
    fn layers(class: i32, look: i64) -> PackedInt32Array {
        let w = wears_word(look);
        let c = class.clamp(0, 255) as u8;
        PackedInt32Array::from([i32::from(realm_core::wears::set_layer(w)), i32::from(realm_core::wears::weapon_layer(c, w)), i32::from(w & realm_core::wears::PRISMATIC != 0)].as_slice())
    }

    /// A look from a seed (townsfolk, the bots of a test): the same for the same seed everywhere.
    #[func]
    fn varied(race: i32, class: i32, seed: i64) -> i64 {
        i64::from(looks::varied(race.clamp(0, 255) as u8, class.clamp(0, 255) as u8, seed as u32))
    }

    /// The nine choices of the look drawn for a stored value (`FIELDS` order).
    #[func]
    fn fields(race: i32, class: i32, look: i64) -> PackedInt32Array {
        let l = Look::unpack(looks::shown(race.clamp(0, 255) as u8, class.clamp(0, 255) as u8, word(look)));
        PackedInt32Array::from(fields_of(&l).as_slice())
    }

    /// The look of nine choices, or -1 when one of them is not in the tables.
    #[func]
    fn pack(fields: PackedInt32Array) -> i64 {
        match look_of(fields.as_slice()) {
            Some(l) if l.valid() => i64::from(l.pack()),
            _ => -1,
        }
    }

    /// A strip in a hero's look, as RGBA8 bytes of the strip's size. `strip`, `heads`, `cloaks` and `palette` are
    /// RGBA8 bytes of the index pictures; `marks` the strip's six ints a frame (its sidecar's `look`); `spec` is
    /// strip width, height, frames, the heads picture's width, a head tile's width and height, the cloaks
    /// picture's width, a cloak tile's width and height, her race, her class, 1 when her race has her class's
    /// headgear drawn. Empty when the sizes do not fit the bytes.
    #[func]
    fn bake(strip: PackedByteArray, marks: PackedInt32Array, heads: PackedByteArray, cloaks: PackedByteArray, palette: PackedByteArray, spec: PackedInt32Array, look: i64) -> PackedByteArray {
        let s: Vec<usize> = spec.as_slice().iter().map(|&v| v.max(0) as usize).collect();
        if s.len() < 12 || s[2] == 0 || strip.len() < s[0] * s[1] * 4 || s[4] == 0 || s[5] == 0 || s[7] == 0 || s[8] == 0 {
            return PackedByteArray::new();
        }
        let (race, class) = (s[9].min(255) as u8, s[10].min(255) as u8);
        let who = Who { race, class, has_gear: s[11] != 0, look: Look::unpack(looks::shown(race, class, word(look))), helm: class };
        let heads = Tiles { px: heads.as_slice(), w: s[3], tile: (s[4], s[5]) };
        let cloaks = Tiles { px: cloaks.as_slice(), w: s[6], tile: (s[7], s[8]) };
        PackedByteArray::from(compose(strip.as_slice(), s[0], s[1], s[2], marks.as_slice(), &heads, &cloaks, palette.as_slice(), &who).as_slice())
    }

    /// `bake` with what she wears laid on her body (`bake_geared_bytes`).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn bake_geared(strip: PackedByteArray, marks: PackedInt32Array, heads: PackedByteArray, cloaks: PackedByteArray, palette: PackedByteArray, spec: PackedInt32Array, look: i64, gear: PackedByteArray, rects: PackedInt32Array, gear_spec: PackedInt32Array) -> PackedByteArray {
        PackedByteArray::from(Self::bake_geared_bytes(strip.as_slice(), marks.as_slice(), heads.as_slice(), cloaks.as_slice(), palette.as_slice(), spec.as_slice(), look, gear.as_slice(), rects.as_slice(), gear_spec.as_slice()).as_slice())
    }
}

impl RealmLooks {
    /// `bake` with what she wears laid on: `gear` her gear picture's RGBA8 bytes, `rects` the strip's six ints a layer a
    /// frame (hero_<race>_<class>_gear.json), `gear_spec` the picture's width, her set layers and her weapon layers.
    /// Her look's upper half says what she wears (`GwWire.look_with_wears`).
    #[allow(clippy::too_many_arguments)]
    pub fn bake_geared_bytes(strip: &[u8], marks: &[i32], heads: &[u8], cloaks: &[u8], palette: &[u8], spec: &[i32], look: i64, gear: &[u8], rects: &[i32], gear_spec: &[i32]) -> Vec<u8> {
        let s: Vec<usize> = spec.iter().map(|&v| v.max(0) as usize).collect();
        if s.len() < 12 || s[2] == 0 || strip.len() < s[0] * s[1] * 4 || s[4] == 0 || s[5] == 0 || s[7] == 0 || s[8] == 0 {
            return Vec::new();
        }
        let (race, class) = (s[9].min(255) as u8, s[10].min(255) as u8);
        let g: Vec<usize> = gear_spec.iter().map(|&v| v.max(0) as usize).collect();
        let has_layers = g.len() >= 3 && g[0] > 0 && g[1] > 0 && g[2] > 0;
        // Her set's headgear only on a hero whose strips are drawn by layers (one in her class's baked outfit keeps hers).
        let helm = if has_layers { realm_core::wears::helm_class(class, wears_word(look)) } else { class };
        let who = Who { race, class, has_gear: s[11] != 0, look: Look::unpack(looks::shown(race, class, word(look))), helm };
        let heads = Tiles { px: heads, w: s[3], tile: (s[4], s[5]) };
        let cloaks = Tiles { px: cloaks, w: s[6], tile: (s[7], s[8]) };
        let geared = has_layers.then(|| {
            let layers = g[1] + g[2];
            crate::gear::Gear { px: gear, w: g[0], rects, layers, pick: crate::gear::pick(class, wears_word(look), g[1], g[2]) }
        });
        compose_geared(strip, s[0], s[1], s[2], marks, &heads, &cloaks, palette, &who, geared.as_ref())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::looks::{default_look, MARK_CLOAK, MARK_FIRST, MARK_HAIR, MARK_SKIN, PALETTE_ROWS, ROW_DYE, ROW_HAIR, ROW_SKIN};

    /// A palette whose colour says its row and tone: red the row, green the tone.
    fn palette() -> Vec<u8> {
        let mut p = vec![0u8; PALETTE_ROWS * PALETTE_TONES * 4];
        for row in 0..PALETTE_ROWS {
            for tone in 0..PALETTE_TONES {
                let i = (row * PALETTE_TONES + tone) * 4;
                p[i..i + 4].copy_from_slice(&[row as u8, 100 + tone as u8, 200, 255]);
            }
        }
        p
    }

    fn put(px: &mut [u8], w: usize, x: usize, y: usize, v: [u8; 4]) {
        px[(y * w + x) * 4..(y * w + x) * 4 + 4].copy_from_slice(&v);
    }

    /// Head tiles 4 x 4, two turns, every row; cloak tiles 4 x 4, two turns.
    fn parts() -> (Vec<u8>, Vec<u8>) {
        let rows = TILE_GEAR + 6;
        let mut heads = vec![0u8; 8 * rows * 4 * 4];
        for turn in 0..2 {
            // The bare head: a skin pixel at (1, 1) and an ear at (3, 1).
            put(&mut heads, 8, turn * 4 + 1, 1, [MARK_SKIN, 32, 0, 255]);
            put(&mut heads, 8, turn * 4 + 3, 1, [MARK_SKIN, 64, 0, 255]);
            // Hair 2 (row TILE_HAIR + 1): a hair pixel over the skin and one above it.
            put(&mut heads, 8, turn * 4 + 1, (TILE_HAIR + 1) * 4, [MARK_HAIR, 64, 0, 255]);
            put(&mut heads, 8, turn * 4 + 1, (TILE_HAIR + 1) * 4 + 1, [MARK_HAIR, 0, 0, 255]);
            // The knight's helm (class 1): steel over the skin, and the ear taken away.
            put(&mut heads, 8, turn * 4 + 1, (TILE_GEAR + 1) * 4 + 1, [9, 32, 0, 255]);
            put(&mut heads, 8, turn * 4 + 3, (TILE_GEAR + 1) * 4 + 1, [ERASE, 0, 0, 255]);
        }
        let mut cloaks = vec![0u8; 8 * 3 * 4 * 4];
        for turn in 0..2 {
            for y in 0..4 {
                put(&mut cloaks, 8, turn * 4, 4 + y, [MARK_CLOAK, 32, 0, 255]);
            }
        }
        (heads, cloaks)
    }

    #[test]
    fn the_armour_she_wears_takes_its_tiers_rows_and_nothing_else_does() {
        use realm_core::looks::{FIXED_ROWS, ROW_FIXED, ROW_WORN};
        let pal = palette();
        let mut look = default_look(0, 1);
        look.worn = 5;
        let who = Who { race: 0, class: 1, has_gear: true, look, helm: 1 };
        let row = |px: [u8; 4]| colour(px, &pal, &who)[0];
        let want = (ROW_WORN + 4 * FIXED_ROWS + 7) as u8;
        assert_eq!(row([(ROW_FIXED + 7) as u8, 0, 0, 255]), want, "a fixed row in the GILDED tier's");
        assert_eq!(row([MARK_FIRST, 0, 0, 255]), (ROW_DYE + look.first as usize) as u8, "her colours stay hers");
        assert_eq!(row([ROW_SKIN as u8 + 3, 0, 0, 255]), ROW_SKIN as u8 + 3, "past the fixed rows nothing moves");
        let bare = Who { look: Look { worn: 0, ..look }, ..who };
        assert_eq!(colour([(ROW_FIXED + 7) as u8, 0, 0, 255], &pal, &bare)[0], (ROW_FIXED + 7) as u8);
    }

    #[test]
    fn a_strip_is_composed_body_head_hair_helm_and_cloak() {
        let (heads, cloaks) = parts();
        let heads = Tiles { px: &heads, w: 8, tile: (4, 4) };
        let cloaks = Tiles { px: &cloaks, w: 8, tile: (4, 4) };
        // One frame 8 x 6: a body pixel in her first colour at (2, 3) with a seam, one the head goes over at (5, 2).
        let (w, h) = (8, 6);
        let mut strip = vec![0u8; w * h * 4];
        put(&mut strip, w, 2, 3, [MARK_FIRST, 64, BIT_SEAM, 255]);
        put(&mut strip, w, 5, 2, [7, 0, BIT_FRONT, 255]);
        put(&mut strip, w, 7, 2, [7, 0, 0, 255]);
        // The head tile's top left at (4, 1): its skin pixel lands on (5, 2), its ear on (7, 2). The cloak's at (0, 1).
        let marks = [4, 1, 1, 0, 1, 0];
        let pal = palette();
        let mut look = default_look(0, 1);
        look.hair = 2;
        look.hair_colour = 5;
        look.skin = 3;
        look.first = 9;
        look.cloak = 2;
        look.cloak_colour = 6;
        look.bare_head = true;
        let who = Who { race: 2, class: 1, has_gear: true, look, helm: 1 };
        let at = |out: &[u8], x: usize, y: usize| -> [u8; 4] { out[(y * w + x) * 4..(y * w + x) * 4 + 4].try_into().unwrap() };
        let out = compose(&strip, w, h, 1, &marks, &heads, &cloaks, &pal, &who);
        let seam = |c: u8| (u32::from(c) * SEAM_PCT / 100) as u8;
        assert_eq!(at(&out, 2, 3), [seam((ROW_DYE + 9) as u8), seam(102), seam(200), 255], "her first colour, tone 2, on a seam");
        assert_eq!(at(&out, 5, 2), [(ROW_HAIR + 5) as u8, 100, 200, 255], "her hair is drawn over a body pixel the head covers");
        assert_eq!(at(&out, 5, 1), [(ROW_HAIR + 5) as u8, 102, 200, 255], "and over nothing");
        assert_eq!(at(&out, 7, 2), [7, 100, 200, 255], "a body pixel the head does not cover hides her ear");
        assert_eq!(at(&out, 0, 2), [(ROW_DYE + 6) as u8, 101, 200, 255], "the second cloak, in its colour, behind");
        assert_eq!(at(&out, 3, 0), [0; 4]);
        // With the helm on: steel where her skin was, no hair, and the ear is gone (here the body pixel shows).
        let helmed = Who { look: Look { bare_head: false, ..look }, ..who };
        let out = compose(&strip, w, h, 1, &marks, &heads, &cloaks, &pal, &helmed);
        assert_eq!(at(&out, 5, 2), [9, 101, 200, 255]);
        assert_eq!(at(&out, 5, 1), [0; 4], "a great helm hides her hair");
        assert_eq!(at(&out, 7, 2), [7, 100, 200, 255]);
        // Shaven, no cloak, an orc: her skin's row is her race's.
        let bald = Who { race: 3, look: Look { hair: 0, cloak: 0, ..look }, ..who };
        let out = compose(&strip, w, h, 1, &marks, &heads, &cloaks, &pal, &bald);
        assert_eq!(at(&out, 5, 2), [(ROW_SKIN + 24 + 3) as u8, 101, 200, 255]);
        assert_eq!(at(&out, 0, 2), [0; 4]);
        // A strip with no marks is her body alone; a short strip is nothing, not a panic.
        let out = compose(&strip, w, h, 1, &[], &heads, &cloaks, &pal, &who);
        assert_eq!((at(&out, 5, 2), at(&out, 5, 1)), ([7, 100, 200, 255], [0; 4]));
        assert!(compose(&strip[..8], w, h, 1, &marks, &heads, &cloaks, &pal, &who).iter().all(|&b| b == 0));
    }

    #[test]
    fn a_look_goes_to_gdscript_as_nine_choices_and_back() {
        for class in 0..6u8 {
            let l = default_look(2, class);
            assert_eq!(look_of(&fields_of(&l)), Some(l));
        }
        assert_eq!(look_of(&[1, 2, 3]), None, "too few choices");
        assert_eq!(look_of(&[1, 2, 3, 4, 0, 1, 2, 3, 300]), None, "a choice no byte holds");
        assert_eq!(word(-1), 0);
        assert_eq!(word(i64::from(u32::MAX) + 1), 0);
        assert_eq!(word(i64::from(default_look(0, 1).pack())), default_look(0, 1).pack());
    }
}
