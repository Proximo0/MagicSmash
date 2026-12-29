#!/bin/bash
# Sets up this Linux PC (the MSI) to run the Horde & Hearth checks for GitHub (.github/workflows/runner.yml).
# Run it as your own user (curtis), not as root; it asks for your sudo password where it needs it. Safe to run again.
# Run it in a terminal (ssh -t for a one-off command), so sudo can ask for your password:
#   curl -fsSL https://raw.githubusercontent.com/Proximo0/MagicSmash/main/realm/dev/setup_msi_runner.sh | bash
# It installs sccache, mold, cargo-nextest, numpy and Pillow, finds or installs Rust and Godot 4.7.2, looks for Blender
# (it does not install it) and says at the end what is missing, puts a GitHub Actions runner in
# ~/actions-runner-hh (labels self-hosted, linux, msi) and starts it as a service that comes back after a restart.
# It changes no password, sign-in or firewall setting.
# Optional settings (environment):
#   HH_RUNNER_DIR     runner folder (default ~/actions-runner-hh)
#   HH_SCCACHE_DIR    build cache folder (default ~/.cache/hh-sccache)
#   HH_SCCACHE_SIZE   build cache limit (default 40G)
#   HH_RUNNER_TOKEN   runner registration token (else: gh if signed in, else you are asked)
#   BLENDER           the Blender program, if it is not on PATH
#   HH_BPY_PYTHON     a python with the bpy module, to render with that instead of the Blender program
set -euo pipefail

REPO=Proximo0/MagicSmash
GODOT_VERSION=4.7.2
MIN_RUST=94 # 1.94: the oldest Rust the Godot module builds with
RUNNER_DIR="${HH_RUNNER_DIR:-$HOME/actions-runner-hh}"
CACHE_DIR="${HH_SCCACHE_DIR:-$HOME/.cache/hh-sccache}"
CACHE_SIZE="${HH_SCCACHE_SIZE:-40G}"
CONF_DIR="$HOME/.hh-runner"

say() { echo "== $*"; }
die() { echo "SETUP failed: $*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# fetch_asset OWNER/REPO TAG|latest NAME_REGEX OUT_FILE: downloads one release file and checks it against the SHA-256
# GitHub publishes for it.
fetch_asset() {
	local api="https://api.github.com/repos/$1/releases/latest" info url sum
	[ "$2" = latest ] || api="https://api.github.com/repos/$1/releases/tags/$2"
	info=$(curl -fsSL "$api" | python3 -I -c '
import json, re, sys
for a in json.load(sys.stdin)["assets"]:
    if re.fullmatch(sys.argv[1], a["name"]):
        print(a["browser_download_url"], (a.get("digest") or "").removeprefix("sha256:"))
        break
' "$3") || die "could not read the releases of $1"
	read -r url sum <<<"$info" || true
	[ -n "${url:-}" ] || die "no file matching $3 in $1 $2"
	[ -n "${sum:-}" ] || die "GitHub lists no checksum for $url"
	curl -fsSL -o "$4" "$url"
	echo "$sum  $4" | sha256sum -c --quiet - || die "checksum mismatch for $url"
}

install_packages() {
	local want=() p
	for p in build-essential curl git python3 python3-numpy python3-pil unzip xvfb xauth; do
		dpkg -s "$p" >/dev/null 2>&1 || want+=("$p")
	done
	have sccache || [ -x "$HOME/.local/bin/sccache" ] || want+=(sccache)
	have mold || [ -x "$HOME/.local/bin/mold" ] || want+=(mold)
	[ ${#want[@]} -gt 0 ] || return 0
	say "installing with apt: ${want[*]}"
	sudo apt-get update -qq
	# One at a time: a package this Ubuntu does not have must not stop the others.
	for p in "${want[@]}"; do sudo apt-get install -y -qq "$p" || echo "apt could not install $p"; done
}

# For a PC where apt had no sccache or mold: the official release files, into ~/.local.
install_fallbacks() {
	mkdir -p "$HOME/.local/bin"
	if ! have sccache; then
		say "installing sccache from its release page"
		fetch_asset mozilla/sccache latest 'sccache-v[0-9.]+-x86_64-unknown-linux-musl\.tar\.gz' "$tmp/sccache.tgz"
		mkdir -p "$tmp/sccache" && tar -xzf "$tmp/sccache.tgz" -C "$tmp/sccache" --strip-components=1
		install -m755 "$tmp/sccache/sccache" "$HOME/.local/bin/sccache"
	fi
	if ! have mold; then
		say "installing mold from its release page"
		fetch_asset rui314/mold latest 'mold-[0-9.]+-x86_64-linux\.tar\.gz' "$tmp/mold.tgz"
		tar -xzf "$tmp/mold.tgz" -C "$HOME/.local" --strip-components=1
	fi
}

rust_ok() { have cargo && [ "$(cargo --version 2>/dev/null | sed -E 's/^cargo 1\.([0-9]+).*/\1/')" -ge "$MIN_RUST" ] 2>/dev/null; }

install_rust() {
	rust_ok && return 0
	if have rustup; then
		say "updating Rust"
		rustup toolchain install stable --profile minimal && rustup default stable
	else
		say "installing Rust with rustup (in ~/.cargo)"
		curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o "$tmp/rustup.sh"
		sh "$tmp/rustup.sh" -y --profile minimal --no-modify-path
	fi
	hash -r
	rust_ok || die "Rust 1.$MIN_RUST or newer is still not found (cargo: $(command -v cargo || echo none))"
}

# cargo-nextest runs the test files side by side (realm/check.sh). Built from crates.io, a few minutes once.
install_nextest() {
	cargo nextest --version >/dev/null 2>&1 && return 0
	say "installing cargo-nextest"
	cargo install cargo-nextest --locked || echo "cargo-nextest did not build (try: rustup update stable); the tests will use cargo test, which is slower"
}

# Sets godot to a Godot 4.7.2 program: $GODOT, the one on PATH, or a copy of its own in ~/.hh-runner.
find_godot() {
	local c
	godot_from="already here"
	for c in "${GODOT:-}" "$(command -v godot || true)" "$CONF_DIR/godot-$GODOT_VERSION"; do
		[ -x "$c" ] || continue
		case "$("$c" --headless --version 2>/dev/null)" in "$GODOT_VERSION".*) godot="$c"; return 0 ;; esac
	done
	say "no Godot $GODOT_VERSION on this PC: downloading it (MIT)"
	godot_from="was missing, downloaded"
	fetch_asset godotengine/godot "$GODOT_VERSION-stable" "Godot_v$GODOT_VERSION-stable_linux\\.x86_64\\.zip" "$tmp/godot.zip"
	unzip -q -o "$tmp/godot.zip" -d "$tmp/godot"
	godot="$CONF_DIR/godot-$GODOT_VERSION"
	install -m755 "$tmp/godot/Godot_v$GODOT_VERSION-stable_linux.x86_64" "$godot"
}

# Sets blender (the program) and bpy_python (a python with the bpy module); either may stay empty. The runner's service
# does not see this shell's PATH, so what is found here is written into its settings.
find_blender() {
	local c
	blender=""
	bpy_python=""
	for c in "${BLENDER:-}" "$(command -v blender || true)" /snap/bin/blender; do
		[ -n "$c" ] && [ -x "$c" ] && { blender=$c; break; }
	done
	for c in "${HH_BPY_PYTHON:-}" "$(command -v python3 || true)"; do
		[ -n "$c" ] && "$c" -c 'import bpy' >/dev/null 2>&1 && { bpy_python=$c; break; }
	done
}

# What the checks and the render jobs need, and what of it is missing.
report_tools() {
	local c missing=()
	say "Godot $GODOT_VERSION: $godot ($godot_from)"
	if [ -n "$blender" ]; then
		say "Blender: $blender ($("$blender" --version 2>/dev/null | head -1))"
		"$blender" -b --factory-startup --python-exit-code 1 --python-expr 'import numpy' >/dev/null 2>&1 ||
			missing+=("numpy inside Blender (sudo apt-get install python3-numpy; a downloaded Blender brings its own)")
	elif [ -n "$bpy_python" ]; then
		say "Blender: the bpy module of $bpy_python"
	else
		missing+=("Blender (sudo apt-get install blender, or run this again with BLENDER=/path/to/blender)")
	fi
	python3 -c 'import numpy, PIL' >/dev/null 2>&1 || missing+=("numpy and Pillow for python3 (sudo apt-get install python3-numpy python3-pil)")
	if [ ${#missing[@]} = 0 ]; then
		say "nothing is missing"
	else
		for c in "${missing[@]}"; do echo "MISSING: $c"; done
	fi
}

registration_token() {
	local t="${HH_RUNNER_TOKEN:-}"
	if [ -z "$t" ] && have gh && gh auth status >/dev/null 2>&1; then
		t=$(gh api -X POST "repos/$REPO/actions/runners/registration-token" --jq .token 2>/dev/null || true)
	fi
	if [ -z "$t" ]; then
		{
			echo
			echo "A runner registration token is needed (it works for one hour)."
			echo "  1. Open https://github.com/$REPO/settings/actions/runners/new"
			echo "  2. Choose Linux. In the 'Configure' box, find the line './config.sh --url ... --token XXXX'."
			echo "  3. Copy only the part after --token and paste it here."
		} >/dev/tty
		read -r -p "token: " t </dev/tty
	fi
	[ -n "$t" ] || die "no token"
	echo "$t"
}

install_runner() {
	mkdir -p "$RUNNER_DIR"
	if [ ! -x "$RUNNER_DIR/config.sh" ]; then
		say "downloading the GitHub Actions runner"
		fetch_asset actions/runner latest 'actions-runner-linux-x64-[0-9.]+\.tar\.gz' "$tmp/runner.tgz"
		tar -xzf "$tmp/runner.tgz" -C "$RUNNER_DIR"
	fi
	if [ ! -f "$RUNNER_DIR/.runner" ]; then
		if ! "$RUNNER_DIR/bin/Runner.Listener" --version >/dev/null 2>&1; then
			say "installing the runner's system libraries"
			sudo "$RUNNER_DIR/bin/installdependencies.sh" || die "the runner's libraries did not install (see the lines above)"
		fi
		local token
		token=$(registration_token)
		say "registering the runner with $REPO"
		(cd "$RUNNER_DIR" && ./config.sh --unattended --url "https://github.com/$REPO" --token "$token" \
			--name msi-hh --labels msi --work _work --replace)
	fi
}

# A second lock on the door, on this PC itself: the runner refuses any job that was not started by a push to this
# repository or by hand, whatever a workflow file says (a fork's pull request can carry its own workflow file).
write_settings() {
	cat >"$CONF_DIR/job_started.sh" <<-HOOK
		#!/bin/bash
		# Written by realm/dev/setup_msi_runner.sh. Runs before every job; a non-zero exit stops the job.
		case "\${GITHUB_EVENT_NAME:-}" in
		push | workflow_dispatch) ;;
		*) echo "refused: this PC runs push and manual jobs only, not '\${GITHUB_EVENT_NAME:-}'"; exit 1 ;;
		esac
		[ "\${GITHUB_REPOSITORY:-}" = "$REPO" ] || { echo "refused: this PC runs $REPO only"; exit 1; }
	HOOK
	chmod 755 "$CONF_DIR/job_started.sh"
	local env="$RUNNER_DIR/.env"
	touch "$env"
	sed -i -E '/^(ACTIONS_RUNNER_HOOK_JOB_STARTED|SCCACHE_DIR|SCCACHE_CACHE_SIZE|GODOT|BLENDER|HH_BPY_PYTHON)=/d' "$env"
	{
		echo "ACTIONS_RUNNER_HOOK_JOB_STARTED=$CONF_DIR/job_started.sh"
		echo "SCCACHE_DIR=$CACHE_DIR"
		echo "SCCACHE_CACHE_SIZE=$CACHE_SIZE"
		echo "GODOT=$godot"
		[ -z "$blender" ] || echo "BLENDER=$blender"
		# Only when asked for, or when there is no Blender program: the program is what runs otherwise.
		if [ -n "${HH_BPY_PYTHON:-}" ] || { [ -z "$blender" ] && [ -n "$bpy_python" ]; }; then echo "HH_BPY_PYTHON=$bpy_python"; fi
	} >>"$env"
}

start_service() {
	cd "$RUNNER_DIR"
	if [ -f .service ]; then
		# A restart picks up new settings, but would end a check that is running.
		if pgrep -f "$RUNNER_DIR/bin/Runner.Worker" >/dev/null; then
			die "a check is running on this PC; run this script again when it has finished"
		fi
		sudo ./svc.sh stop
	else
		sudo ./svc.sh install "$USER"
	fi
	sudo ./svc.sh start
	sleep 3
	systemctl is-active --quiet "$(cat .service)" || die "the service did not stay up: cd $RUNNER_DIR && sudo ./svc.sh status"
}

main() {
	[ "$(id -u)" != 0 ] || die "run this as your own user, not with sudo"
	[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || die "this is for a 64-bit Linux PC"
	export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	mkdir -p "$CONF_DIR" "$CACHE_DIR"
	install_packages
	install_fallbacks
	install_rust
	install_nextest
	find_godot
	find_blender
	install_runner
	write_settings
	start_service
	report_tools
	say "$(sccache --version), $(mold --version | cut -d' ' -f1-2), $(cargo nextest --version | head -1), $(cargo --version), godot $("$godot" --headless --version)"
	echo "SETUP ok: runner in $RUNNER_DIR (labels self-hosted, linux, msi), build cache $CACHE_DIR (up to $CACHE_SIZE)"
	echo "One thing to set yourself, once: https://github.com/$REPO/settings/actions"
	echo "  Under fork pull request workflows, choose 'Require approval for all external contributors'."
}

main "$@"
