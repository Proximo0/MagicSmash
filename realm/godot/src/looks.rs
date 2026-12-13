//! A hero's picture in her look, composed on the CPU: the town, the hero lists and the field's own hero draw the
//! textures made here; the field's other heroes are composed per pixel by `figures_hero.gdshader`, which follows the
//! same steps (keep the two alike).
//!
//! The pictures are index pictures (`tools/char3d/looks_post.py`): byte 0 a palette row, byte 1 the tone in its top
//! three bits, byte 2 bits (`BIT_SEAM`, `BIT_FRONT`), byte 3 255 where there is a pixel. A frame is her body (no head,
//! no cloak); her head is a tile of her race's parts picture, by the way the head is turned in that frame: the bare
//! head, then what her face, her hair and her class's headgear change on it; her cloak a tile behind the body.

use realm_core::looks::{palette_row, Look, BIT_FRONT, BIT_SEAM, ERASE, GEAR_HIDES, HIDES_FACE, HIDES_HAIR, PALETTE_TONES, SEAM_PCT, TILE_FACE, TILE_GEAR, TILE_HAIR};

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
}

impl Who {
    /// The rows of her head tiles laid over the bare head, in order: face, hair, headgear.
    pub fn head_rows(&self) -> [Option<usize>; 3] {
        let gear = self.has_gear && !self.look.bare_head;
        let hides = if gear { GEAR_HIDES[self.class as usize % GEAR_HIDES.len()] } else { 0 };
        [
            (self.look.face > 0 && hides & HIDES_FACE == 0).then(|| TILE_FACE + self.look.face as usize - 1),
            (self.look.hair > 0 && hides & HIDES_HAIR == 0).then(|| TILE_HAIR + self.look.hair as usize - 1),
            gear.then(|| TILE_GEAR + self.class as usize),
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
                let body = [strip[i], strip[i + 1], strip[i + 2], strip[i + 3]];
                let px = figure_pixel(body, x as i32, y as i32, mark, heads, cloaks, who, &rows);
                out[i..i + 4].copy_from_slice(&colour(px, palette, who));
            }
        }
    }
    out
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
        let who = Who { race: 2, class: 1, has_gear: true, look };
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
}
