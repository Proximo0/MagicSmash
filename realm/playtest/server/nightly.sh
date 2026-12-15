#!/usr/bin/env bash
# Nightly (hordehearth-nightly.timer, as the server's account). The realm itself backs up the store and its side files
# every hour into HH_ROOT/backups, each verified, keeping 48 hourly and 14 daily ones (ops.conf backup_*,
# docs/realm/ops.md). This adds the restore drill (the newest backup restored to a scratch file and checked) and a copy
# of that backup to HH_BACKUP_COPY_DIR (another disk) keeping HH_BACKUP_COPY_KEEP nights.
#   nightly.sh [--dry-run]
set -u
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
[ "${1:-}" = --dry-run ] && HH_DRY=1
load_conf
ops="$(release_dir)/realm-ops"
[ "$HH_DRY" = 1 ] || [ -x "$ops" ] || die "no realm-ops in $(release_dir)"
if [ "$HH_DRY" != 1 ] && ! find "$HH_ROOT/backups" -maxdepth 1 -name 'realm-*.db' 2>/dev/null | grep -q .; then
	say "nightly: no backup yet (the realm makes the first one within its first hour)"
	exit 0
fi
drill=$(run "$ops" drill --root="$HH_ROOT") || die "drill failed: $drill"
say "$drill"
[ -n "$HH_BACKUP_COPY_DIR" ] || exit 0
# The newest backup and its side files share a name: realm-YYYYMMDD-HHMMSS.db, .db.secret and so on.
newest=$(find "$HH_ROOT/backups" -maxdepth 1 -name 'realm-*.db' -printf '%f\n' 2>/dev/null | sort | tail -1)
[ -n "$newest" ] || { [ "$HH_DRY" = 1 ] && exit 0; die "no backup in $HH_ROOT/backups"; }
night="$HH_BACKUP_COPY_DIR/$(date +%Y-%m-%d)"
run mkdir -p "$night"
files=("$HH_ROOT/backups/$newest")
for side in "$HH_ROOT/backups/$newest".*; do [ -f "$side" ] && files+=("$side"); done
run cp -p "${files[@]}" "$night/" || die "copy to $night failed"
# Rotation: the newest HH_BACKUP_COPY_KEEP nights stay.
find "$HH_BACKUP_COPY_DIR" -mindepth 1 -maxdepth 1 -type d -name '20??-??-??' -printf '%f\n' | sort -r |
	tail -n +"$((HH_BACKUP_COPY_KEEP + 1))" | while read -r old; do run rm -rf "${HH_BACKUP_COPY_DIR:?}/$old"; done
say "nightly copy ok $night/$newest"
