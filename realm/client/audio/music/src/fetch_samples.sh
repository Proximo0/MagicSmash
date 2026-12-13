#!/bin/sh
# Fetches the instrument recordings the consort plays: two free sample libraries by Versilian Studios, both
# CC0 1.0 (see ../LICENCES.md), pinned to one commit each. Only the instrument folders the consort uses are
# downloaded (about 2 GB on disk), into $HH_SAMPLES or ~/.cache/hh-music-samples. Run again to repair a broken fetch.
set -eu
dest="${HH_SAMPLES:-$HOME/.cache/hh-music-samples}"
mkdir -p "$dest"

fetch() { # name commit, then the folder list on stdin
	name="$1"; commit="$2"; dir="$dest/$name"
	if [ ! -d "$dir/.git" ]; then
		git clone -q --filter=blob:none --no-checkout "https://github.com/sgossner/$name.git" "$dir"
		git -C "$dir" config gc.auto 0
	fi
	git -C "$dir" sparse-checkout init --no-cone
	git -C "$dir" sparse-checkout set --stdin
	git -C "$dir" checkout -q "$commit"
	test -f "$dir/LICENSE" || { echo "FETCH_SAMPLES FAIL $name has no LICENSE"; exit 1; }
}

fetch VSCO-2-CE 440300901dfe9275fd84e0b7763af1f8443ae62e <<'LIST'
/LICENSE
/README.md
/Strings/Solo Violin/Arco Vib/
/Strings/Solo Violin/spic/
/Strings/Solo Contrabass/SusNV/
/Strings/Solo Contrabass/SusVib/
/Strings/Solo Contrabass/Spic/
/Strings/Solo Contrabass/Pizz/
/Strings/Cello Section/susvib/
/Strings/Cello Section/trem/
/Strings/Cello Section/spic/
/Strings/Viola Section/susvib/
/Strings/Viola Section/trem/
/Strings/Violin Section/susVib/
/Strings/Violin Section/Trem/
LIST

fetch VCSL c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e <<'LIST'
/LICENSE
/README.md
/Chordophones/Zithers/Psaltery, Bowed and Plucked/
/Chordophones/Zithers/Harpsichord, Italian/
/Chordophones/Zithers/Harpsichord, French/
/Chordophones/Composite Chordophones/Folk Harp/
/Chordophones/Composite Chordophones/Concert Harp/
/Aerophones/Edge-blown Aerophones/Baroque Alto Recorder/
/Aerophones/Edge-blown Aerophones/Baroque Tenor Recorder/
/Aerophones/Edge-blown Aerophones/Baroque Bass Recorder/
/Aerophones/Edge-blown Aerophones/Renaissance Organ/
/Membranophones/Struck Membranophones/Frame Drum/
/Membranophones/Struck Membranophones/Bass Drum 1/
/Idiophones/Struck Idiophones/Tambourine 1/
LIST

files=$(find "$dest/VSCO-2-CE" "$dest/VCSL" -name '*.wav' | wc -l)
echo "FETCH_SAMPLES ok files=$files dir=$dest"
