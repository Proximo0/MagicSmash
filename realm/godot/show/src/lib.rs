//! How the field is shown: the plain rules the draw code (realm-godot `draw.rs`) asks once per figure, every frame.
//! A monster's tint and size, the fade of a dead one, its health bar, how far a figure is blended back to where it
//! stood, and the damage numbers' rows.
//!
//! These are the Rust rules that change most while the look of the field is tuned, so they live in a crate of their
//! own with no dependencies and no state: in a dev run (realm-godot built with `--features hot-reload`,
//! realm/dev/hot_loop.sh) this crate is also built as its own small library and swapped into the running game in
//! about a second, with no relaunch (docs/hot_reload.md). Everything here is a pure function of its arguments:
//! keep it that way. A `static` here would start again at every swap, and an old copy keeps running on the worker
//! thread until its call returns.
//!
//! Release builds and the exports link this crate into the module as plain code (realm-godot without `hot-reload`).

/// Bumped whenever `Api` changes shape; the game refuses a hot library with another number (relaunch then).
pub const ABI: u32 = 1;

/// A monster's state for its tint and size, as bits.
pub mod status {
    pub const HURT: u32 = 1;
    pub const CURSED: u32 = 2;
    /// Stunned, and not a rare or a camp monster (those show their own colour through a stun).
    pub const STUNNED: u32 = 4;
    pub const SLOWED: u32 = 8;
    pub const ELITE: u32 = 16;
    pub const CHAMP: u32 = 32;
}

pub const WHITE: [f32; 4] = [1.0, 1.0, 1.0, 1.0];
pub const HURT: [f32; 4] = [1.0, 0.3, 0.3, 1.0];
pub const ELITE: [f32; 4] = [1.0, 0.82, 0.3, 1.0];
pub const CHAMP: [f32; 4] = [0.85, 0.45, 1.0, 1.0];
pub const CURSED: [f32; 4] = [0.65, 0.45, 0.85, 1.0];
pub const STUNNED: [f32; 4] = [0.6, 0.75, 1.0, 1.0];
pub const SLOWED: [f32; 4] = [0.55, 0.85, 0.95, 1.0];
pub const ELITE_SCALE: f32 = 1.25;
pub const CHAMP_SCALE: f32 = 1.6;
/// A figure that moved farther than this (px) since the previous call is not blended: another monster took
/// the slot, or a player respawned.
pub const BLEND_MAX_PX: i32 = 48;
/// A dead monster's grey while it plays its die strip.
pub const GHOST: [f32; 3] = [0.8, 0.8, 0.8];

/// A living monster's tint: hurt red over every other state, then cursed, stunned, slowed, then a champion's or
/// an elite's colour.
pub fn monster_tint(s: u32) -> [f32; 4] {
    use status as st;
    if s & st::HURT != 0 {
        HURT
    } else if s & st::CURSED != 0 {
        CURSED
    } else if s & st::STUNNED != 0 {
        STUNNED
    } else if s & st::SLOWED != 0 {
        SLOWED
    } else if s & st::CHAMP != 0 {
        CHAMP
    } else if s & st::ELITE != 0 {
        ELITE
    } else {
        WHITE
    }
}

/// A monster's size: champions largest, then elites.
pub fn monster_scale(s: u32) -> f32 {
    if s & status::CHAMP != 0 {
        CHAMP_SCALE
    } else if s & status::ELITE != 0 {
        ELITE_SCALE
    } else {
        1.0
    }
}

/// A dead monster's colour; `fade` 0 while its die strip plays, up to 1 when it is gone.
pub fn ghost_tint(fade: f32) -> [f32; 4] {
    [GHOST[0], GHOST[1], GHOST[2], 1.0 - fade]
}

/// A health bar rides in the tint's alpha, which is 1 for every living monster: `0.5 + b / 512` with b in 1..=255
/// (the health left, rounded up so a living monster never shows an empty bar) for a monster that is hurt or is
/// an elite, a champion or a boss; exactly 1 for none. (Instance colours above 1 draw black boxes in the GL
/// compatibility renderer, so the bar lives below 1.) figures.gdshader draws a living monster opaque whatever its
/// alpha (`bars` batch only; a ghost's alpha is its fade) and figures_bar.gdshader draws the bar from it.
pub fn with_bar(mut tint: [f32; 4], hp: u32, max: u32, always: bool) -> [f32; 4] {
    let max = max.max(1);
    if hp < max || always {
        let b = ((hp.min(max) as u64 * 255).div_ceil(max as u64)).clamp(1, 255);
        tint[3] = 0.5 + b as f32 / 512.0;
    }
    tint
}

/// The offset (px) a figure is drawn blended back from: `dx, dy` (1/`sub` px) from where it stands to where it stood
/// at the previous call, when it was seen then and is within `BLEND_MAX_PX`; else zero (no blend). The shader
/// blends it out over the tick.
pub fn back_offset(dx: i32, dy: i32, sub: i32, seen_last: bool) -> [f32; 2] {
    let near = dx.abs().max(dy.abs()) <= BLEND_MAX_PX * sub;
    if seen_last && near { [dx as f32 / sub as f32, dy as f32 / sub as f32] } else { [0.0, 0.0] }
}

/// A damage number's row for the client (field_fx.gd floats it up): `[x px, y px, amount shown, rank]`.
pub fn damage_row(x_px: i32, y_px: i32, amount: u32, rank: i32) -> [i32; 4] {
    [x_px, y_px, amount.min(i32::MAX as u32) as i32, rank]
}

/// The rules as a table of C functions, the one thing that crosses from a hot library into the game. Plain data
/// only, both ways (no Rust types whose layout could differ between two builds).
pub mod abi {
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct F4(pub [f32; 4]);
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct F2(pub [f32; 2]);
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct I4(pub [i32; 4]);

    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct Api {
        pub abi: u32,
        /// `size_of::<Api>()`, a second check that both sides read the same table.
        pub size: u32,
        pub monster_tint: extern "C" fn(u32) -> F4,
        pub monster_scale: extern "C" fn(u32) -> f32,
        pub ghost_tint: extern "C" fn(f32) -> F4,
        pub with_bar: extern "C" fn(F4, u32, u32, bool) -> F4,
        pub back_offset: extern "C" fn(i32, i32, i32, bool) -> F2,
        pub damage_row: extern "C" fn(i32, i32, u32, i32) -> I4,
    }

    extern "C" fn monster_tint(s: u32) -> F4 {
        F4(super::monster_tint(s))
    }
    extern "C" fn monster_scale(s: u32) -> f32 {
        super::monster_scale(s)
    }
    extern "C" fn ghost_tint(fade: f32) -> F4 {
        F4(super::ghost_tint(fade))
    }
    extern "C" fn with_bar(t: F4, hp: u32, max: u32, always: bool) -> F4 {
        F4(super::with_bar(t.0, hp, max, always))
    }
    extern "C" fn back_offset(dx: i32, dy: i32, sub: i32, seen_last: bool) -> F2 {
        F2(super::back_offset(dx, dy, sub, seen_last))
    }
    extern "C" fn damage_row(x: i32, y: i32, amount: u32, rank: i32) -> I4 {
        I4(super::damage_row(x, y, amount, rank))
    }

    /// This build's table.
    pub const fn table() -> Api {
        Api {
            abi: super::ABI,
            size: size_of::<Api>() as u32,
            monster_tint,
            monster_scale,
            ghost_tint,
            with_bar,
            back_offset,
            damage_row,
        }
    }

    /// The hot library's entry: the game calls it once per swap and keeps the table.
    #[cfg(feature = "export")]
    #[unsafe(no_mangle)]
    pub extern "C" fn realm_show_api() -> Api {
        table()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hurt_shows_over_every_other_state_and_champions_are_largest() {
        let all = status::HURT | status::CURSED | status::STUNNED | status::SLOWED | status::ELITE | status::CHAMP;
        assert_eq!(monster_tint(all), HURT);
        assert_eq!(monster_tint(status::ELITE | status::SLOWED), SLOWED);
        assert_eq!(monster_tint(status::ELITE | status::CHAMP), CHAMP);
        assert_eq!(monster_tint(0), WHITE);
        assert_eq!(monster_scale(status::ELITE | status::CHAMP), CHAMP_SCALE);
        assert_eq!(monster_scale(status::ELITE), ELITE_SCALE);
        assert_eq!(monster_scale(status::HURT), 1.0);
    }

    #[test]
    fn a_figure_blends_back_only_a_short_step_it_was_seen_on() {
        assert_eq!(back_offset(512, -256, 256, true), [2.0, -1.0]);
        assert_eq!(back_offset(512, -256, 256, false), [0.0, 0.0]);
        assert_eq!(back_offset((BLEND_MAX_PX + 1) * 256, 0, 256, true), [0.0, 0.0]);
    }

    #[test]
    fn the_table_calls_the_same_rules() {
        let t = abi::table();
        assert_eq!((t.monster_tint)(status::CURSED).0, CURSED);
        assert_eq!((t.damage_row)(1, 2, u32::MAX, 3).0, [1, 2, i32::MAX, 3]);
        assert_eq!((t.with_bar)(abi::F4(WHITE), 25, 50, false).0[3], 0.5 + 128.0 / 512.0);
        assert_eq!(t.size as usize, size_of::<abi::Api>());
    }
}
