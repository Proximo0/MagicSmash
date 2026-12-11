#!/usr/bin/env bash
# Packs a Horde & Hearth client kit as a Flatpak, signs it into an OSTree repository and writes the one-click
# files. One line at the end: HH_FLATPAK ok|FAIL. What each piece is for: README.md beside this script.
#
#   GATEWAY=play.example.org:7700 GPG_KEY=<fingerprint> REPO_URL=https://store.example.org/repo/ \
#       realm/packaging/flatpak/build_repo.sh [--stage-only | --skip-build] realm-client-linux.tar.gz
#
# The kit is the .tar.gz of CI's artifact realm-client-linux-<ver> (job client-linux), or one made by hand
# (realm/README.md, "Linux builds": tar -C build -czf realm-client-linux.tar.gz realm-client-linux).
#
# Needed:
#   GATEWAY    host:port of the gateway players knock on. A release kit trusts only a certificate from the public
#              roots, so the host must be a name with such a certificate (README.md, "Reaching the server").
#   GPG_KEY    fingerprint of the signing key, 40 hex digits. The secret key stays in the keyring (GPG_HOMEDIR,
#              else gpg's own); this script exports the public half only. Not needed with --stage-only.
#   REPO_URL   the https address the repo folder will be served at, ending in /.
# Optional:
#   OUT=build/hh-flatpak   work folder        SITE=$OUT/site   what to upload      REPO=$SITE/repo   the OSTree repo
#                          (REPO may be the store's own repo: the app is added to what is there)
#   BRANCH=stable   REMOTE_NAME=proximo0   STORE_TITLE="Proximo0 Games"   VERSION=0.1.0   RELEASE_DATE=today (UTC)
#   HOMEPAGE=<the folder above REPO_URL>   SCREENSHOT=file.png (copied to SITE/media/, linked from the listing)
#   TARBALL_SHA256=<hex>   refuse any other kit (CI prints the kit's checksum)
#   DEV_CERT=DB.dev-cert.pem   a debug (playtest) kit only: trust this one certificate, the gateway's own
#   RUNTIME_REPO=https://dl.flathub.org/repo/flathub.flatpakrepo   where players get the runtime (empty: none named)
#   GPG_HOMEDIR=dir   the keyring to sign from
# --stage-only  stop after the stamped manifest and listing are written and checked (no Flathub, no key needed).
# --skip-build  the app is already in REPO (built elsewhere): only update, check and write the one-click files.
set -euo pipefail

ID=io.github.proximo0.HordeAndHearth
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)

die() {
	echo "build_repo: $*" >&2
	echo "HH_FLATPAK FAIL"
	exit 1
}

mode=build
tarball=""
for a in "$@"; do
	case "$a" in
		--stage-only) mode=stage ;;
		--skip-build) mode=publish ;;
		-h | --help) sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
		-*) die "unknown option $a" ;;
		*) [ -z "$tarball" ] || die "one kit at a time"; tarball=$a ;;
	esac
done

OUT=${OUT:-$root/build/hh-flatpak}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
SITE=${SITE:-$OUT/site}
REPO=${REPO:-$SITE/repo}
BRANCH=${BRANCH:-stable}
REMOTE_NAME=${REMOTE_NAME:-proximo0}
STORE_TITLE=${STORE_TITLE:-Proximo0 Games}
VERSION=${VERSION:-0.1.0}
RELEASE_DATE=${RELEASE_DATE:-$(date -u +%F)}
RUNTIME_REPO=${RUNTIME_REPO-https://dl.flathub.org/repo/flathub.flatpakrepo}
GATEWAY=${GATEWAY:-}
REPO_URL=${REPO_URL:-}
GPG_KEY=${GPG_KEY:-}
GPG_HOMEDIR=${GPG_HOMEDIR:-}
DEV_CERT=${DEV_CERT:-}
SCREENSHOT=${SCREENSHOT:-}
TARBALL_SHA256=${TARBALL_SHA256:-}

# ---- what was asked for

url_ok='^https://[A-Za-z0-9._~:/%+-]+$'
[ -n "$tarball" ] || die "which kit? give the realm-client-linux .tar.gz (--help)"
[ -f "$tarball" ] || die "no such kit: $tarball"
[[ $GATEWAY =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:[0-9]{1,5})?$ ]] || die "GATEWAY must be host:port (got '$GATEWAY')"
[[ $REPO_URL =~ $url_ok && $REPO_URL == */ ]] || die "REPO_URL must be an https address ending in / (got '$REPO_URL')"
[[ $BRANCH =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "BRANCH '$BRANCH' is not a branch name"
[[ $REMOTE_NAME =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die "REMOTE_NAME '$REMOTE_NAME' is not a remote name"
[[ $VERSION =~ ^[0-9][0-9A-Za-z.~+-]*$ ]] || die "VERSION '$VERSION' is not a version"
[[ $RELEASE_DATE =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "RELEASE_DATE must be YYYY-MM-DD"
[[ $STORE_TITLE != *$'\n'* ]] || die "STORE_TITLE is one line"
site_url=${REPO_URL%/}
site_url=${site_url%/*}/
HOMEPAGE=${HOMEPAGE:-$site_url}
[[ $HOMEPAGE =~ $url_ok ]] || die "HOMEPAGE must be an https address (got '$HOMEPAGE')"
media_url=${site_url}media/$ID
[ -z "$RUNTIME_REPO" ] || [[ $RUNTIME_REPO =~ $url_ok ]] || die "RUNTIME_REPO must be an https address"
if [ "$mode" != stage ]; then
	GPG_KEY=${GPG_KEY// /}
	[[ $GPG_KEY =~ ^([0-9A-Fa-f]{40}|[0-9A-Fa-f]{64})$ ]] || die "GPG_KEY must be the key's whole fingerprint (gpg --list-secret-keys --with-colons, the fpr line)"
	for t in flatpak ostree gpg; do
		command -v "$t" >/dev/null || die "$t is not installed"
	done
fi
gpg_home=()
builder_home=()
if [ -n "$GPG_HOMEDIR" ]; then
	gpg_home=(--homedir "$GPG_HOMEDIR")
	builder_home=(--gpg-homedir="$GPG_HOMEDIR")
fi

# ---- the kit: one top folder with the program and the native module

listing=$(tar -tzf "$tarball") || die "cannot read $tarball"
top=$(sed 's|/.*||' <<<"$listing" | sort -u)
[ "$(wc -l <<<"$top")" = 1 ] || die "the kit must hold one top folder (it holds: $(tr '\n' ' ' <<<"$top"))"
for f in HordeAndHearth.x86_64 librealm_godot.so; do
	grep -qxF "$top/$f" <<<"$listing" || die "the kit has no $top/$f"
done
# Release or debug, read from the program itself: only a debug export template knows the debug switches.
kit=release
if [ "$(tar -xzOf "$tarball" "$top/HordeAndHearth.x86_64" | grep -a -c -- '--debug-collisions')" != 0 ]; then
	kit=debug
fi
sha=$(sha256sum "$tarball" | cut -d' ' -f1)
if [ -n "$TARBALL_SHA256" ] && [ "${TARBALL_SHA256,,}" != "$sha" ]; then
	die "the kit's SHA-256 is $sha, not the TARBALL_SHA256 asked for"
fi
if [ -n "$DEV_CERT" ]; then
	[ "$kit" = debug ] || die "DEV_CERT needs the debug kit (CI's realm-playtest-linux): a release build trusts the public roots only and ignores --dev-cert"
	[ -f "$DEV_CERT" ] || die "no such certificate: $DEV_CERT"
	grep -q "BEGIN CERTIFICATE" "$DEV_CERT" || die "$DEV_CERT is not a PEM certificate"
	! grep -q "PRIVATE KEY" "$DEV_CERT" || die "$DEV_CERT holds a private key: pack the certificate only (DB.dev-cert.pem), never the key"
fi
host=${GATEWAY%%:*}
if [ "$kit" = release ] && { [[ $host =~ ^[0-9.]+$ ]] || [ "$host" = localhost ]; }; then
	echo "build_repo: WARNING: a release kit and the gateway '$host': the client connects only if the gateway's certificate comes from a public authority and names '$host'. A name with a Let's Encrypt certificate is the usual way (README.md)." >&2
fi
if [ "$kit" = debug ]; then
	echo "build_repo: NOTE: this is the debug (playtest) kit: fit for a private test, not for a public listing." >&2
fi

# ---- stage: everything flatpak-builder reads, in one folder

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src=$OUT/src
rm -rf "$src"
mkdir -p "$src/payload" "$src/icons" "$SITE"
cp "$here/$ID.yml" "$here/$ID.desktop" "$here/horde-and-hearth.sh" "$src/"
cp "$here/icons/$ID.svg" "$here/icons/$ID.png" "$src/icons/"
cp "$tarball" "$src/payload/realm-client-linux.tar.gz"
printf '# The gateway this build knocks on (build_repo.sh, GATEWAY).\n%s\n' "$GATEWAY" > "$src/payload/gateway.conf"
: > "$src/payload/gateway-cert.pem"
[ -z "$DEV_CERT" ] || cp "$DEV_CERT" "$src/payload/gateway-cert.pem"
sed -i "s/sha256: '0\{64\}'/sha256: '$sha'/" "$src/$ID.yml"
grep -q "sha256: '$sha'" "$src/$ID.yml" || die "the manifest has no all-zero sha256 line to stamp"
sed -e "s|@VERSION@|$VERSION|g" -e "s|@DATE@|$RELEASE_DATE|g" -e "s|@HOMEPAGE@|$HOMEPAGE|g" \
	-e "s|@SCREENSHOT_URL@|$media_url/screenshot-1.png|g" "$here/$ID.metainfo.xml.in" > "$src/payload/$ID.metainfo.xml"
! grep -q '@[A-Z_]*@' "$src/payload/$ID.metainfo.xml" || die "a field of the metainfo was left unfilled"

checks=""
if command -v appstreamcli >/dev/null; then
	appstreamcli validate --no-net "$src/payload/$ID.metainfo.xml" > "$OUT/appstream.log" 2>&1 || {
		cat "$OUT/appstream.log" >&2
		die "the metainfo does not validate"
	}
	checks+="metainfo,"
fi
if command -v desktop-file-validate >/dev/null; then
	desktop-file-validate "$src/$ID.desktop" >&2 || die "the desktop file does not validate"
	checks+="desktop,"
fi
if command -v flatpak-builder >/dev/null; then
	# From inside OUT: even to read a manifest, flatpak-builder leaves a .flatpak-builder folder where it stands.
	(cd "$OUT" && flatpak-builder --show-manifest "$src/$ID.yml" > "$OUT/manifest.json" 2> "$OUT/manifest.log") || {
		cat "$OUT/manifest.log" >&2
		die "flatpak-builder cannot read the manifest"
	}
	checks+="manifest,"
elif [ "$mode" = build ]; then
	die "flatpak-builder is not installed"
fi
checks=${checks%,}

if [ "$mode" = stage ]; then
	echo "HH_FLATPAK ok staged kit=$kit sha256=$sha gateway=$GATEWAY checks=${checks:-none} manifest=$src/$ID.yml"
	exit 0
fi

gpg "${gpg_home[@]}" --batch --list-secret-keys "$GPG_KEY" >/dev/null 2>&1 || die "no secret key $GPG_KEY in the keyring: import it there first (never into git)"

# ---- build and sign

log=$OUT/build.log
: > "$log"
if [ "$mode" = build ]; then
	# The SDK and the runtime come from Flathub; with RUNTIME_REPO empty they must be installed already.
	deps=()
	if [ -n "$RUNTIME_REPO" ]; then
		flatpak remote-add --user --if-not-exists flathub "$RUNTIME_REPO" >> "$log" 2>&1 || {
			tail -n 20 "$log" >&2
			die "cannot add the runtime's remote ($RUNTIME_REPO): is it reachable?"
		}
		deps=(--install-deps-from=flathub)
	fi
	flatpak-builder --user "${deps[@]}" --force-clean --disable-rofiles-fuse \
		--default-branch="$BRANCH" --subject="Horde & Hearth $VERSION ($kit kit ${sha:0:12})" \
		--repo="$REPO" --gpg-sign="$GPG_KEY" "${builder_home[@]}" \
		--state-dir="$OUT/state" "$OUT/app" "$src/$ID.yml" >> "$log" 2>&1 || {
		tail -n 40 "$log" >&2
		die "flatpak-builder failed (whole log: $log)"
	}
fi
ref=app/$ID/x86_64/$BRANCH
commit=$(ostree --repo="$REPO" rev-parse "$ref" 2>/dev/null) || die "the repo $REPO has no $ref"
# The store's catalog entry is made during the build, and a screenshot that cannot be fetched then is left out of it.
catalog=$OUT/app/files/share/app-info/xmls/$ID.xml.gz
if [ -f "$catalog" ] && gzip -dc "$catalog" > "$tmp/catalog.xml" && ! grep -q "<screenshot" "$tmp/catalog.xml"; then
	echo "build_repo: NOTE: the store listing has no screenshot: put the picture at $media_url/screenshot-1.png first, then build again." >&2
fi
# The summary and the store's listing data, signed; static deltas keep updates small.
flatpak build-update-repo --generate-static-deltas --gpg-sign="$GPG_KEY" "${builder_home[@]}" "$REPO" >> "$log" 2>&1 || {
	tail -n 40 "$log" >&2
	die "flatpak build-update-repo failed"
}

# ---- check it as a player's PC will: with the public key alone

gpg "${gpg_home[@]}" --batch --export "$GPG_KEY" > "$OUT/key.gpg"
[ -s "$OUT/key.gpg" ] || die "gpg exported no public key for $GPG_KEY"
# ostree reads every *.gpg keyring in the folder it is given: here that is the exported public key and nothing else.
mkdir "$tmp/keys"
cp "$OUT/key.gpg" "$tmp/keys/store.gpg"
LC_ALL=C ostree --repo="$REPO" show --gpg-homedir="$tmp/keys" "$commit" > "$tmp/show.txt" 2>&1 || true
grep -q "Good signature" "$tmp/show.txt" || {
	cat "$tmp/show.txt" >&2
	die "the commit $commit is not signed by $GPG_KEY"
}
[ -s "$REPO/summary.sig" ] || die "the repo's summary is not signed"
# A throw-away Flatpak installation adds the repo with that key and must find the app in its signed summary.
if ! FLATPAK_USER_DIR=$tmp/fp flatpak --user remote-add --gpg-import="$OUT/key.gpg" hh-check "file://$(cd "$REPO" && pwd)" >> "$log" 2>&1 ||
	! FLATPAK_USER_DIR=$tmp/fp flatpak --user remote-ls --app --columns=ref hh-check > "$tmp/refs.txt" 2>> "$log" ||
	! grep -Eqx "(app/)?$ID/x86_64/$BRANCH" "$tmp/refs.txt"; then
	tail -n 20 "$log" >&2
	die "a fresh Flatpak installation does not see $ID in the signed repo"
fi

# ---- the one-click files

key64=$(base64 --wrap=0 < "$OUT/key.gpg")
mkdir -p "$SITE/media/$ID"
cp "$here/icons/$ID.png" "$SITE/media/$ID/icon.png"
if [ -n "$SCREENSHOT" ]; then
	[ -f "$SCREENSHOT" ] || die "no such screenshot: $SCREENSHOT"
	cp "$SCREENSHOT" "$SITE/media/$ID/screenshot-1.png"
else
	echo "build_repo: NOTE: no SCREENSHOT given: the listing links $media_url/screenshot-1.png, put a picture there." >&2
fi
{
	echo "[Flatpak Repo]"
	echo "Title=$STORE_TITLE"
	echo "Url=$REPO_URL"
	echo "Homepage=$HOMEPAGE"
	echo "Comment=Games and apps from $STORE_TITLE"
	echo "GPGKey=$key64"
} > "$SITE/$REMOTE_NAME.flatpakrepo"
{
	echo "[Flatpak Ref]"
	echo "Title=Horde & Hearth"
	echo "Name=$ID"
	echo "Branch=$BRANCH"
	echo "Url=$REPO_URL"
	echo "SuggestRemoteName=$REMOTE_NAME"
	echo "Homepage=$HOMEPAGE"
	echo "Icon=$media_url/icon.png"
	[ -z "$RUNTIME_REPO" ] || echo "RuntimeRepo=$RUNTIME_REPO"
	echo "IsRuntime=false"
	echo "GPGKey=$key64"
} > "$SITE/$ID.flatpakref"

echo "HH_FLATPAK ok kit=$kit version=$VERSION gateway=$GATEWAY ref=$ref commit=${commit:0:12} key=${GPG_KEY: -16} site=$SITE"
