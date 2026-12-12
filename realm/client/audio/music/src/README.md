# Horde & Hearth soundtrack: sources

Ten original songs, written as chipforge scripts (Curtis's Python synth, version 1.0.0: every sound is
synthesised from these files, there are no samples). `./render.sh` renders them and writes the OGG files
the client plays (`../hh_*.ogg`, loaded by `audio/music.gd`, the `MusicBus` autoload).

| File | Track | Where it plays | Key, tempo | Length |
|---|---|---|---|---|
| `hh_title.py` | COLD HEARTH | title, login, hero list and builder | D minor, 60 bpm | 64 s loop |
| `hh_town.py` | EMBERS | the town | D minor, 72 bpm | 53 s loop |
| `hh_field.py` | THE HORDE ROAD | THE FOOL'S ROAD (field 0) | D minor, 126 bpm | 61 s loop |
| `hh_wood.py` | THE HANGED WOOD | field 1: harp walk, flute motif, shakers and toms | D minor (Dorian B), 104 bpm | 74 s loop |
| `hh_marsh.py` | THE MOON MARSH | field 2: choir breath, FM bass, dripping plucks, the motif at half speed | D minor, 84 bpm | 69 s loop |
| `hh_peaks.py` | THE HERMIT'S PEAKS | field 3: bells high, string eighths, brass far below | D minor, 112 bpm | 69 s loop |
| `hh_tower.py` | THE TOWER | field 4: organ motif in octaves, choir, processional snare | D minor, 118 bpm | 65 s loop |
| `hh_edge.py` | THE WORLD'S EDGE | field 5: saw bass with the tritone, the bent motif, then the true one | D minor with the tritone, 144 bpm | 53 s loop |
| `hh_boss.py` | SURGE | a field while a tide runs or a boss stands | D minor with the tritone, 152 bpm | 51 s loop |
| `hh_death.py` | THE HEARTH TAKES YOU BACK | the hero falls (plays once over the track) | D minor to D major, 80 bpm | 9 s |

One theme, THE HEARTH MOTIF (`hh_common.py`), is in every track: a rising 4th, the Phrygian Eb leaning on it, a
fall to the dominant. The title tolls it on a bell, the town gives it to a flute, the field to brass, the boss
bends the 4th to a tritone before the true motif breaks through, and the death sting turns it over.

Render: `pip install chipforge-1.0.0-py3-none-any.whl` (from chipforge's `dist/`; it needs numpy and scipy),
ffmpeg with libvorbis, then `./render.sh`.
`REPORTS=dir ./render.sh` keeps chipforge's report and piano roll of each song.

Not yet done: nobody has listened to these on speakers (they were written and checked by an assistant from
chipforge's reports, level and band statistics and spectrograms only). The reports count semitone clashes in
the title (the organ's D/A pedal under Eb, Cm and A, meant) and the town (harp notes ringing half a beat into
the next chord); judge both by ear. The five field songs of 12 Dec were checked the same way; the clashes left in them
are the motif's own Eb over D at the end of its first bar, as in THE HORDE ROAD.
