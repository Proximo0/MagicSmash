//! The field's look rules (the `realm-show` crate) as the draw code calls them.
//!
//! A normal build (every release and export) calls the crate's functions directly: they are linked in and inlined
//! like any other code. A dev build with `--features hot-reload` calls them through a table that `swap` can replace
//! while the game runs with one from a freshly built `realm-show` library (realm/dev/hot_loop.sh rust,
//! docs/hot_reload.md). Until the first swap the table is the linked-in one, so a dev build with nothing swapped
//! draws exactly like a release one.
//!
//! The state stays here and in the rest of this module (socket, worker thread, simulation, the draw buffers'
//! memory): the hot library only answers plain questions with plain numbers.

#[cfg(not(feature = "hot-reload"))]
pub use realm_show::{back_offset, damage_row, ghost_tint, monster_scale, monster_tint, with_bar};

#[cfg(feature = "hot-reload")]
pub use hot::{back_offset, damage_row, ghost_tint, monster_scale, monster_tint, swap, swaps, with_bar};

#[cfg(feature = "hot-reload")]
mod hot {
    use realm_show::abi::{self, Api, F4};
    use std::path::{Path, PathBuf};
    use std::sync::Mutex;
    use std::sync::atomic::{AtomicPtr, AtomicU32, Ordering};

    static LINKED: Api = abi::table();
    /// The table in use: null for the linked-in one, else a leaked copy of a hot library's.
    static API: AtomicPtr<Api> = AtomicPtr::new(std::ptr::null_mut());
    static SWAPS: AtomicU32 = AtomicU32::new(0);
    /// One swap at a time (the main thread swaps; the lock only keeps two callers from racing for a file name).
    static SWAPPING: Mutex<()> = Mutex::new(());

    fn api() -> &'static Api {
        let p = API.load(Ordering::Acquire);
        // SAFETY: a non-null pointer is a leaked Box from `swap`, never freed, into a library never unloaded.
        if p.is_null() { &LINKED } else { unsafe { &*p } }
    }

    pub fn monster_tint(s: u32) -> [f32; 4] {
        (api().monster_tint)(s).0
    }
    pub fn monster_scale(s: u32) -> f32 {
        (api().monster_scale)(s)
    }
    pub fn ghost_tint(fade: f32) -> [f32; 4] {
        (api().ghost_tint)(fade).0
    }
    pub fn with_bar(tint: [f32; 4], hp: u32, max: u32, always: bool) -> [f32; 4] {
        (api().with_bar)(F4(tint), hp, max, always).0
    }
    pub fn back_offset(dx: i32, dy: i32, sub: i32, seen_last: bool) -> [f32; 2] {
        (api().back_offset)(dx, dy, sub, seen_last).0
    }
    pub fn damage_row(x: i32, y: i32, amount: u32, rank: i32) -> [i32; 4] {
        (api().damage_row)(x, y, amount, rank).0
    }

    /// How many hot libraries have been swapped in.
    pub fn swaps() -> u32 {
        SWAPS.load(Ordering::Acquire)
    }

    /// Loads the `realm-show` library at `path` and makes its rules the ones in use; returns the swap count.
    ///
    /// The file is first copied to a name of its own (`.hot/<n>-<name>` beside it): the loader keeps one handle per
    /// path (loading the same path again returns the old code), Windows locks a loaded DLL, and the build may write
    /// the next version over `path` while this one runs. Old libraries are never unloaded and old tables never
    /// freed: the worker thread may be inside a call into one while the pointer changes, and a dev run swaps a few
    /// dozen times at most (some hundred kB each).
    pub fn swap(path: &Path) -> Result<u32, String> {
        let _one = SWAPPING.lock().unwrap_or_else(|e| e.into_inner());
        let n = SWAPS.load(Ordering::Acquire) + 1;
        let dir = path.parent().unwrap_or(Path::new(".")).join(".hot");
        std::fs::create_dir_all(&dir).map_err(|e| format!("cannot make {}: {e}", dir.display()))?;
        let name = path.file_name().ok_or("no file name")?.to_string_lossy();
        let copy: PathBuf = dir.join(format!("{}-{n}-{name}", std::process::id()));
        std::fs::copy(path, &copy).map_err(|e| format!("cannot copy {}: {e}", path.display()))?;
        // SAFETY: the library is realm-show built by us (no initialisers of its own); the symbol's type is the one
        // realm-show declares, and its ABI number and table size are checked before the table is used.
        let table = unsafe {
            let lib = libloading::Library::new(&copy).map_err(|e| format!("cannot load {}: {e}", copy.display()))?;
            let entry: libloading::Symbol<extern "C" fn() -> Api> =
                lib.get(b"realm_show_api\0").map_err(|e| format!("no realm_show_api in {}: {e}", path.display()))?;
            let t = entry();
            std::mem::forget(lib);
            t
        };
        // Linux keeps a loaded file open; the name can go now. (Windows refuses while it is loaded: left in .hot/.)
        let _ = std::fs::remove_file(&copy);
        if table.abi != realm_show::ABI || table.size as usize != size_of::<Api>() {
            return Err(format!("the library's table is version {} ({} bytes), this game's {} ({} bytes): relaunch", table.abi, table.size, realm_show::ABI, size_of::<Api>()));
        }
        API.store(Box::into_raw(Box::new(table)), Ordering::Release);
        SWAPS.store(n, Ordering::Release);
        Ok(n)
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn the_rules_in_use_are_the_linked_ones_until_a_swap() {
        use realm_show::status;
        assert_eq!(super::monster_tint(status::HURT), realm_show::HURT);
        assert_eq!(super::monster_scale(status::CHAMP), realm_show::CHAMP_SCALE);
        assert_eq!(super::damage_row(3, 4, 5, 6), [3, 4, 5, 6]);
    }

    /// Builds realm-show as its own library, swaps it in, and calls through it (the dev loop's swap, minus Godot).
    #[cfg(feature = "hot-reload")]
    #[test]
    fn a_built_hot_library_swaps_in_and_answers() {
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let target = std::env::temp_dir().join(format!("realm-show-test-{}", std::process::id()));
        let ok = std::process::Command::new(env!("CARGO"))
            .args(["build", "-q", "-p", "realm-show", "--features", "export", "--target-dir"])
            .arg(&target)
            .current_dir(root)
            .status()
            .expect("cargo");
        assert!(ok.success(), "cargo build realm-show");
        let lib = target.join("debug").join(format!("{}realm_show{}", std::env::consts::DLL_PREFIX, std::env::consts::DLL_SUFFIX));
        assert_eq!(super::swap(&lib), Ok(1));
        assert_eq!(super::swap(&lib), Ok(2), "the same file again is a fresh copy");
        assert_eq!(super::monster_tint(realm_show::status::CURSED), realm_show::CURSED);
        assert_eq!(super::back_offset(256, 0, 256, true), [1.0, 0.0]);
        assert!(super::swap(&target.join("missing.so")).is_err());
        assert_eq!(super::swaps(), 2);
        let _ = std::fs::remove_dir_all(&target);
    }
}
