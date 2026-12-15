#!/usr/bin/env bash
# Install the free AI game tools that the repo's .mcp.json and .claude/skills expect (docs/ai_tools.md).
# Linux only (apt, dnf or pacman). Safe to run again: each step checks first and skips what is already there.
# sudo is used only for the package-manager step (git, Node.js); everything else goes under $HOME or into this clone.
#
# Usage: bash tools/ai/install_ai_tools.sh [--with-godot-ai [--godot-ai-project DIR]] [--remove-godot-ai] [--help]
#   --with-godot-ai          also install godot-ai (editor-driving MCP): copies its addon into this clone only
#                            (git-excluded, never committed) and adds a local-scope MCP entry with telemetry off
#   --godot-ai-project DIR   the Godot project that gets the addon, relative to the repo root (default: .)
#   --remove-godot-ai        take the godot-ai addon and its local MCP entry away again
# Prints one line per step, then `AI_TOOLS ok|FAIL`. Exit 1 when a step failed.
set -euo pipefail

# Pins. Change a pin only after reading the new version (docs/ai_tools.md, "Updating a pin").
NODE_MIN_MAJOR=20
GODOT_MCP_RUNTIME_VERSION="4.0.1"                                   # npm godot-mcp-runtime (Erodenn), MIT
RUST_ANALYZER_MCP_VERSION="0.4.0"                                   # crates.io rust-analyzer-mcp (zeenix), MIT
BFXR2_MCP_REPO="https://github.com/avi892nash/bfxr2-mcp.git"        # MIT
BFXR2_MCP_COMMIT="aee6536c2a40d87f2ad0f97371da393f1c01f890"         # 2026-04-26, v1.2.2
BFXR2_REPO="https://github.com/increpare/bfxr2.git"                 # MIT, the synth that bfxr2-mcp loads
BFXR2_COMMIT="94b78b7cfb828454465025ed67c2fccbea091f91"             # 2025-08-11, v1.0.4 (the commit its lockfile names)
GODOT_AI_REPO="https://github.com/hi-godot/godot-ai.git"            # MIT
GODOT_AI_VERSION="4.6.1"
GODOT_AI_COMMIT="711622f67ebf01a606f199987f270d8c777bf0c9"          # tag v4.6.1
GODOT_AI_DEP_CUTOFF="2026-12-14T02:07:27Z"                          # plugin.cfg dependency_cutoff of v4.6.1
UV_MIN="0.9.25"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOLS_HOME="${HOME}/.local/share/claude-tools"                      # .mcp.json's bfxr entry points here
BFXR_DIR="${TOOLS_HOME}/bfxr2-mcp"
PIN_STAMP=".claude-tools-pin"

WITH_GODOT_AI=0
REMOVE_GODOT_AI=0
GODOT_AI_PROJECT="."
while [ $# -gt 0 ]; do
	case "$1" in
		--with-godot-ai) WITH_GODOT_AI=1 ;;
		--remove-godot-ai) REMOVE_GODOT_AI=1 ;;
		--godot-ai-project) shift; GODOT_AI_PROJECT="${1:?--godot-ai-project needs a folder}" ;;
		--godot-ai-project=*) GODOT_AI_PROJECT="${1#*=}" ;;
		-h|--help) sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
		*) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
	esac
	shift
done

FAILED=0
say() { printf '%-18s %s\n' "$1" "$2"; }
bad() { say "$1" "FAIL: $2"; FAILED=$((FAILED + 1)); }
have() { command -v "$1" >/dev/null 2>&1; }
# version_ge A B: true when version A >= version B (dotted numbers).
version_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }

# --- Package manager (the only step that may use sudo) -------------------------------------------
PM=""
if have apt-get; then PM=apt; elif have dnf; then PM=dnf; elif have pacman; then PM=pacman; fi

pm_install() {  # pm_install <package>...
	local sudo=()
	[ "$(id -u)" = 0 ] || sudo=(sudo)
	case "$PM" in
		apt) "${sudo[@]}" apt-get update -qq && "${sudo[@]}" apt-get install -y -qq "$@" ;;
		dnf) "${sudo[@]}" dnf install -y -q "$@" ;;
		pacman) "${sudo[@]}" pacman -S --needed --noconfirm "$@" ;;
		*) return 1 ;;
	esac
}

node_major() { node -v 2>/dev/null | sed -E 's/^v([0-9]+).*/\1/'; }

step_base() {
	local want=()
	have git || want+=(git)
	if ! have node || [ "$(node_major)" -lt "$NODE_MIN_MAJOR" ] || ! have npm; then
		want+=(nodejs npm)
	fi
	if [ "${#want[@]}" -gt 0 ]; then
		if [ -z "$PM" ]; then
			bad base "missing ${want[*]} and no apt, dnf or pacman found; install them by hand"; return 0
		fi
		say base "installing ${want[*]} with $PM (sudo)"
		pm_install "${want[@]}" || { bad base "$PM could not install ${want[*]}"; return 0; }
	fi
	have git || { bad git "git is missing"; return 0; }
	if ! have node || [ "$(node_major)" -lt "$NODE_MIN_MAJOR" ]; then
		bad node "need Node.js >= $NODE_MIN_MAJOR, have $(node -v 2>/dev/null || echo none). Your distro's package is too old:" \
			"install Node $NODE_MIN_MAJOR+ from nodejs.org or a version manager (fnm, nvm), then run this again"
		return 0
	fi
	say base "ok (git $(git --version | awk '{print $3}'), node $(node -v), npm $(npm -v))"
}

# --- godot-mcp-runtime: .mcp.json runs it through npx at a pinned version; warm npm's cache ----------
step_godot_mcp() {
	have npm || { bad godot-mcp "npm missing"; return 0; }
	if npm cache ls "godot-mcp-runtime@${GODOT_MCP_RUNTIME_VERSION}" 2>/dev/null | grep -qF "godot-mcp-runtime-${GODOT_MCP_RUNTIME_VERSION}.tgz"; then
		say godot-mcp "ok (godot-mcp-runtime@${GODOT_MCP_RUNTIME_VERSION} cached)"
	else
		npm cache add "godot-mcp-runtime@${GODOT_MCP_RUNTIME_VERSION}" >/dev/null 2>&1 \
			|| { bad godot-mcp "npm could not fetch godot-mcp-runtime@${GODOT_MCP_RUNTIME_VERSION}"; return 0; }
		say godot-mcp "fetched godot-mcp-runtime@${GODOT_MCP_RUNTIME_VERSION} into npm's cache"
	fi
	local godot="${GODOT_PATH:-godot}" want ver
	want=$(sed -n 's/^GODOT_VERSION=//p' "$ROOT/tools/versions.env" 2>/dev/null || true)
	if ! have "$godot" && [ ! -x "$godot" ]; then
		say godot "not found (set GODOT_PATH to the Godot ${want} binary, or put godot on PATH)"
		return 0
	fi
	ver=$("$godot" --version 2>/dev/null | head -1 || true)
	case "$ver" in
		"${want}".*) say godot "ok ($ver)" ;;
		*) say godot "found $ver, but the repo pins ${want} (tools/versions.env)" ;;
	esac
}

# --- rust-analyzer and rust-analyzer-mcp -----------------------------------------------------------
step_rust() {
	if have rustup; then
		rustup component add rust-analyzer >/dev/null 2>&1 || { bad rust-analyzer "rustup component add rust-analyzer failed"; return 0; }
	fi
	if ! have rust-analyzer || ! rust-analyzer --version >/dev/null 2>&1; then
		bad rust-analyzer "not found; install rustup from https://rustup.rs (your choice how), then run this again"
		return 0
	fi
	say rust-analyzer "ok ($(rust-analyzer --version 2>/dev/null | head -1))"
	if [ "$(rust-analyzer-mcp --version 2>/dev/null || true)" = "rust-analyzer-mcp ${RUST_ANALYZER_MCP_VERSION}" ]; then
		say rust-analyzer-mcp "ok (${RUST_ANALYZER_MCP_VERSION})"
		return 0
	fi
	have cargo || { bad rust-analyzer-mcp "cargo missing (comes with rustup)"; return 0; }
	say rust-analyzer-mcp "installing ${RUST_ANALYZER_MCP_VERSION} with cargo (a few minutes)"
	cargo install rust-analyzer-mcp --version "${RUST_ANALYZER_MCP_VERSION}" --locked --quiet \
		|| { bad rust-analyzer-mcp "cargo install failed"; return 0; }
	have rust-analyzer-mcp || { bad rust-analyzer-mcp "installed, but ~/.cargo/bin is not on PATH"; return 0; }
	say rust-analyzer-mcp "installed ${RUST_ANALYZER_MCP_VERSION}"
}

# --- bfxr2-mcp: a pinned clone under ~/.local/share/claude-tools, never vendored into the repo ------
# fetch_commit <repo url> <commit> <dir>: a shallow checkout of exactly that commit.
fetch_commit() {
	git init -q "$3" && git -C "$3" fetch -q --depth 1 "$1" "$2" && git -C "$3" checkout -q FETCH_HEAD \
		&& [ "$(git -C "$3" rev-parse HEAD)" = "$2" ]
}

step_bfxr() {
	local pin="${BFXR2_MCP_COMMIT} ${BFXR2_COMMIT}"
	if [ -f "$BFXR_DIR/$PIN_STAMP" ] && [ "$(cat "$BFXR_DIR/$PIN_STAMP")" = "$pin" ] && [ -f "$BFXR_DIR/node_modules/bfxr2/package.json" ]; then
		say bfxr2-mcp "ok (${BFXR2_MCP_COMMIT:0:7}, bfxr2 ${BFXR2_COMMIT:0:7})"
		return 0
	fi
	if [ -e "$BFXR_DIR" ] && [ ! -f "$BFXR_DIR/$PIN_STAMP" ]; then
		bad bfxr2-mcp "$BFXR_DIR exists and was not made by this script; move it away and run again"; return 0
	fi
	if ! have node || ! have npm || ! have git; then bad bfxr2-mcp "needs git, node and npm"; return 0; fi
	mkdir -p "$TOOLS_HOME"
	local tmp
	tmp=$(mktemp -d "$TOOLS_HOME/.bfxr2-mcp.XXXXXX")
	if ! fetch_commit "$BFXR2_MCP_REPO" "$BFXR2_MCP_COMMIT" "$tmp"; then
		rm -rf "$tmp"; bad bfxr2-mcp "could not fetch $BFXR2_MCP_REPO at $BFXR2_MCP_COMMIT"; return 0
	fi
	# Upstream names bfxr2 as a floating git dependency (and its lockfile says git+ssh). Pin both files to one
	# https commit so that `npm ci` installs exactly what was reviewed; bfxr2-mcp eval()s bfxr2's files at load.
	local spec="git+${BFXR2_REPO}#${BFXR2_COMMIT}"
	if ! (cd "$tmp" && BFXR_SPEC="$spec" node -e '
		const fs = require("fs"), spec = process.env.BFXR_SPEC;
		const pkg = JSON.parse(fs.readFileSync("package.json", "utf8"));
		pkg.dependencies.bfxr2 = spec;
		fs.writeFileSync("package.json", JSON.stringify(pkg, null, 2) + "\n");
		const lock = JSON.parse(fs.readFileSync("package-lock.json", "utf8"));
		lock.packages[""].dependencies.bfxr2 = spec;
		lock.packages["node_modules/bfxr2"].resolved = spec;
		fs.writeFileSync("package-lock.json", JSON.stringify(lock, null, 2) + "\n");
	' 2>/dev/null); then
		rm -rf "$tmp"; bad bfxr2-mcp "could not pin bfxr2 in package.json"; return 0
	fi
	# --ignore-scripts: no install-time code runs; --omit=dev: esbuild is only for upstream's own bundle.
	if ! (cd "$tmp" && npm ci --omit=dev --ignore-scripts --no-audit --no-fund --loglevel=error >/dev/null); then
		rm -rf "$tmp"; bad bfxr2-mcp "npm ci failed"; return 0
	fi
	if [ "$(git -C "$tmp/node_modules/bfxr2" rev-parse HEAD 2>/dev/null || true)" != "$BFXR2_COMMIT" ] \
		&& ! grep -q "$BFXR2_COMMIT" "$tmp/node_modules/.package-lock.json" 2>/dev/null; then
		rm -rf "$tmp"; bad bfxr2-mcp "npm did not install bfxr2 at $BFXR2_COMMIT"; return 0
	fi
	echo "$pin" >"$tmp/$PIN_STAMP"
	rm -rf "$BFXR_DIR"   # only reached when it is absent or carries our stamp (checked above)
	mv "$tmp" "$BFXR_DIR"
	say bfxr2-mcp "installed ${BFXR2_MCP_COMMIT:0:7} (bfxr2 ${BFXR2_COMMIT:0:7}) in ${BFXR_DIR/#$HOME/\~}"
}

# --- godot-ai (optional, per PC) -------------------------------------------------------------------

godot_ai_dest() { echo "$ROOT/${GODOT_AI_PROJECT#./}/addons/godot_ai" | sed 's#/\./#/#g; s#//#/#g'; }

step_godot_ai() {
	local proj="$ROOT/$GODOT_AI_PROJECT" dest
	dest=$(godot_ai_dest)
	[ -f "$proj/project.godot" ] || { bad godot-ai "$GODOT_AI_PROJECT has no project.godot"; return 0; }
	local uvx="" uvver
	have uvx && uvx=$(command -v uvx)
	[ -z "$uvx" ] && [ -x "$HOME/.local/bin/uvx" ] && uvx="$HOME/.local/bin/uvx"
	if [ -z "$uvx" ]; then
		bad godot-ai "needs uv (uvx). Install it from your package manager (dnf/pacman: uv) or https://docs.astral.sh/uv/, then run again"
		return 0
	fi
	uvver=$("$uvx" --version 2>/dev/null | awk '{print $2}')
	version_ge "${uvver:-0}" "$UV_MIN" || { bad godot-ai "uv $uvver is too old, need >= $UV_MIN"; return 0; }

	if [ -f "$dest/plugin.cfg" ] && grep -q "^version=\"${GODOT_AI_VERSION}\"" "$dest/plugin.cfg"; then
		say godot-ai "ok (addon ${GODOT_AI_VERSION} in ${dest#"$ROOT"/})"
	else
		if [ -e "$dest" ] && ! grep -q '^name="Godot AI"' "$dest/plugin.cfg" 2>/dev/null; then
			bad godot-ai "$dest exists and is not the Godot AI addon"; return 0
		fi
		local tmp
		tmp=$(mktemp -d)
		if ! fetch_commit "$GODOT_AI_REPO" "$GODOT_AI_COMMIT" "$tmp"; then
			rm -rf "$tmp"; bad godot-ai "could not fetch $GODOT_AI_REPO at v${GODOT_AI_VERSION}"; return 0
		fi
		rm -rf "$dest"
		mkdir -p "$(dirname "$dest")"
		cp -R "$tmp/plugin/addons/godot_ai" "$dest"
		rm -rf "$tmp"
		say godot-ai "copied addon ${GODOT_AI_VERSION} into ${dest#"$ROOT"/}"
	fi
	# Keep the addon out of git on this PC only (.git/info/exclude is never committed).
	local exclude rel
	exclude="$(git -C "$ROOT" rev-parse --git-path info/exclude)"
	case "$exclude" in /*) ;; *) exclude="$ROOT/$exclude" ;; esac
	rel="/${dest#"$ROOT"/}/"
	mkdir -p "$(dirname "$exclude")"
	grep -qxF "$rel" "$exclude" 2>/dev/null || echo "$rel" >>"$exclude"

	if ! have claude; then
		say godot-ai "claude CLI not found: add the MCP entry later by running this script again"
		return 0
	fi
	if (cd "$ROOT" && claude mcp get godot-ai >/dev/null 2>&1); then
		say godot-ai "ok (local MCP entry godot-ai already there)"
		return 0
	fi
	# The command the addon's own dock writes for Claude Code (client_configurator.gd, uv_resolution_policy.gd),
	# pinned to the same version, with telemetry off in both the argv and the environment.
	# The name goes first: -e takes several values and would swallow it.
	(cd "$ROOT" && claude mcp add godot-ai --scope local \
		-e GODOT_AI_DISABLE_TELEMETRY=true -e DISABLE_TELEMETRY=true \
		-- "$uvx" --isolated --no-config --no-env-file --no-sources --no-build \
		--index-strategy first-index --keyring-provider disabled \
		--exclude-newer "$GODOT_AI_DEP_CUTOFF" --exclude-newer-package godot-ai=false \
		--python ">=3.11,<3.15" \
		--index https://pypi.org/simple --default-index https://pypi.org/simple --find-links https://pypi.org/simple/godot-ai/ \
		--link-mode copy --from "godot-ai==${GODOT_AI_VERSION}" godot-ai \
		attach --port 8642 --ws-port 9500 --disable-telemetry) >/dev/null \
		|| { bad godot-ai "claude mcp add failed"; return 0; }
	say godot-ai "added local MCP entry godot-ai (telemetry off)"
}

step_remove_godot_ai() {
	local dest
	dest=$(godot_ai_dest)
	if [ -f "$dest/plugin.cfg" ] && grep -q '^name="Godot AI"' "$dest/plugin.cfg"; then
		rm -rf "$dest"; say godot-ai "removed addon ${dest#"$ROOT"/}"
	else
		say godot-ai "no addon at ${dest#"$ROOT"/}"
	fi
	if have claude && (cd "$ROOT" && claude mcp get godot-ai >/dev/null 2>&1); then
		(cd "$ROOT" && claude mcp remove --scope local godot-ai >/dev/null 2>&1) && say godot-ai "removed local MCP entry"
	fi
}

say repo "$ROOT"
if [ "$REMOVE_GODOT_AI" = 1 ]; then
	step_remove_godot_ai
else
	step_base
	step_godot_mcp
	step_rust
	step_bfxr
	if [ "$WITH_GODOT_AI" = 1 ]; then step_godot_ai; else say godot-ai "skipped (optional: --with-godot-ai)"; fi
	say libresprite "not installed by this script (optional, docs/ai_tools.md)"
fi
if [ "$FAILED" -gt 0 ]; then echo "AI_TOOLS FAIL ($FAILED step(s))"; exit 1; fi
echo "AI_TOOLS ok"
