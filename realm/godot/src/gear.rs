//! What a hero wears, laid on her body (29 Dec 2026): her armour set's layer, then her weapon's, each a picture cut
//! to its pixels in her gear picture (`tools/char3d/gear_post.py`: hero_<race>_<class>_gear.png and .json), the same
//! frames as her body. `figures_hero.gdshader` lays them the same way (keep the two alike).

use realm_core::looks::BIT_SEAM;

/// Ints a layer of a frame in the rects: its cut's top left in the gear picture, its size, its top left in the frame.
pub const RECT: usize = 6;
/// The outline's palette row (looks_palette.py ROW_OUTLINE): a layer's bare outline over her body is a seam on it.
pub const ROW_OUTLINE: u8 = 1;

/// A hero's gear picture and the two layers to lay on (her set's, her weapon's), for one strip.
pub struct Gear<'a> {
    pub px: &'a [u8],
    pub w: usize,
    /// `RECT` ints a layer, `layers` layers a frame.
    pub rects: &'a [i32],
    pub layers: usize,
    /// The layers laid on, in order (an index past `layers` is none).
    pub pick: [usize; 2],
}

impl Gear<'_> {
    /// The pixel `(x, y)` of the frame of layer `layer` (nothing outside its cut).
    fn at(&self, frame: usize, layer: usize, x: i32, y: i32) -> [u8; 4] {
        let Some(r) = self.rects.get((frame * self.layers + layer) * RECT..(frame * self.layers + layer + 1) * RECT) else { return [0; 4] };
        let (tx, ty) = (x - r[4], y - r[5]);
        if layer >= self.layers || r[2] <= 0 || tx < 0 || ty < 0 || tx >= r[2] || ty >= r[3] {
            return [0; 4];
        }
        let (gx, gy) = ((r[0] + tx) as usize, (r[1] + ty) as usize);
        let i = (gy * self.w + gx) * 4;
        if gx >= self.w || i + 4 > self.px.len() {
            return [0; 4];
        }
        [self.px[i], self.px[i + 1], self.px[i + 2], self.px[i + 3]]
    }

    /// Her body's pixel with her two layers laid on.
    pub fn layered(&self, body: [u8; 4], frame: usize, x: i32, y: i32) -> [u8; 4] {
        self.pick.iter().fold(body, |px, &l| over(px, self.at(frame, l, x, y)))
    }
}

/// `b` laid over `a`: b's pixel wins, but b's bare outline over a pixel of a is a seam on a's.
pub fn over(a: [u8; 4], b: [u8; 4]) -> [u8; 4] {
    if b[3] == 0 {
        return a;
    }
    if b[0] == ROW_OUTLINE && a[3] != 0 && a[0] != ROW_OUTLINE {
        return [a[0], a[1], a[2] | BIT_SEAM, a[3]];
    }
    b
}

/// The layers a hero lays on for what she wears (`realm_core::wears`), of a gear picture with `sets` set layers and
/// `arms` weapon layers: her set's, then her weapon's (a kind past what is rendered is her own).
pub fn pick(class: u8, wears: u32, sets: usize, arms: usize) -> [usize; 2] {
    let s = (realm_core::wears::set_layer(wears) as usize).min(sets.saturating_sub(1));
    let w = realm_core::wears::weapon_layer(class, wears) as usize;
    [s, sets + if w < arms { w } else { 0 }]
}

#[cfg(test)]
mod tests {
    use super::*;
    use realm_core::tables::{MACE, PLATE, SWORD};

    #[test]
    fn a_layer_goes_over_her_body_and_its_outline_is_a_seam() {
        let body = [20, 64, 0, 255];
        assert_eq!(over(body, [0; 4]), body, "nothing there");
        assert_eq!(over(body, [30, 32, 0, 255]), [30, 32, 0, 255], "the armour's pixel");
        assert_eq!(over(body, [ROW_OUTLINE, 0, 0, 255]), [20, 64, BIT_SEAM, 255], "its outline over her body: a seam");
        assert_eq!(over([0; 4], [ROW_OUTLINE, 0, 0, 255]), [ROW_OUTLINE, 0, 0, 255], "its outline past her body");
    }

    #[test]
    fn the_layers_she_wears_are_picked_and_cut() {
        // A knight: 5 sets, 4 weapons (sword, cleaver, mace, dirk).
        let w = realm_core::wears::pack(Some(MACE), Some(PLATE), false);
        assert_eq!(pick(1, w, 5, 4), [4, 7]);
        assert_eq!(pick(1, 0, 5, 4), [0, 5], "her own outfit and sword");
        assert_eq!(pick(1, realm_core::wears::pack(Some(SWORD), None, false), 5, 4), [0, 5], "a sword is her own");
        assert_eq!(pick(1, w, 5, 1), [4, 5], "a weapon not rendered is her own");
        // A 2 x 1 cut of layer 1 in frame 0 at (3, 4) of the frame, from (1, 0) of a 4 px wide gear picture.
        let mut px = vec![0u8; 4 * 2 * 4];
        px[4..8].copy_from_slice(&[7, 32, 0, 255]);
        px[8..12].copy_from_slice(&[8, 32, 0, 255]);
        let rects = [0, 0, 0, 0, 0, 0, 1, 0, 2, 1, 3, 4];
        let g = Gear { px: &px, w: 4, rects: &rects, layers: 2, pick: [0, 1] };
        assert_eq!(g.layered([5, 0, 0, 255], 0, 4, 4), [8, 32, 0, 255]);
        assert_eq!(g.layered([5, 0, 0, 255], 0, 5, 4), [5, 0, 0, 255], "past the cut");
        assert_eq!(g.layered([5, 0, 0, 255], 1, 3, 4), [5, 0, 0, 255], "no frame 1");
    }
}
