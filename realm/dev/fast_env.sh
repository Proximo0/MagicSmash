# shellcheck shell=bash
# Build speed-ups for the check scripts (source it, do not run it). Each one is used only when the tool is installed,
# so a machine without them builds exactly as before. Set up on the MSI by realm/dev/setup_msi_runner.sh.
#   sccache (Apache-2.0): a compile cache shared by the three workspaces (their target folders stay separate) and kept
#     when a target folder is wiped. It cannot cache test programs, binaries or the module, only libraries.
#   mold (MIT): a faster linker, used through `mold -run` so that no compiler flag changes (a plain `cargo build` in
#     the same folder does not rebuild everything). Rust already links with lld, so the gain is about a second.
#     Release and CI builds never get it from here unless mold is installed there.
[ -z "${RUSTC_WRAPPER:-}" ] && command -v sccache >/dev/null 2>&1 && export RUSTC_WRAPPER=sccache
hh_cargo() {
	if command -v mold >/dev/null 2>&1; then mold -run cargo "$@"; else cargo "$@"; fi
}
