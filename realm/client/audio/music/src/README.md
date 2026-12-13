# The Horde & Hearth soundtrack: sources

Ten pieces written for the game and played from recordings of real instruments: violin, bass viol, cellos, a bowed
harp (a bowed psaltery an octave down), plucked and bowed psaltery, folk harp, two harpsichords, three recorders, a
small organ, frame drum, bass drum, tambourine. Dark, modal, acoustic: laments, drones, a walking tune, a tarantella.
There are no synthesised voices and no bells. Where each recording comes from and its licence (all CC0 1.0):
`../LICENCES.md`.

| Source | Piece | Plays | Key, tempo | Length |
|---|---|---|---|---|
| `hh_title.py` | COLD HEARTH | title, login, hero list and builder | D minor, 3/4, 56 | 104 s loop |
| `hh_town.py` | EMBERS | the town | G Dorian, 3/4, 76 | 96 s loop |
| `hh_field.py` | THE FOOL'S ROAD | field 0 | D Dorian, 6/8, 64 dotted | 98 s loop |
| `hh_wood.py` | THE HANGED WOOD | field 1 | A minor, turning Phrygian, 60 | 97 s loop |
| `hh_marsh.py` | THE MOON MARSH | field 2 | C Phrygian, 6/8, 46 dotted | 95 s loop |
| `hh_peaks.py` | THE HERMIT'S PEAKS | field 3 | B minor, 63 | 107 s loop |
| `hh_tower.py` | THE TOWER | field 4 | D minor, 66 | 103 s loop |
| `hh_edge.py` | THE WORLD'S EDGE | field 5 | E Phrygian, 48 | 100 s loop |
| `hh_boss.py` | SURGE | while a tide runs or a boss stands | D minor, 6/8, 132 dotted | 65 s loop |
| `hh_death.py` | the death sting | once, over the ducked track | D minor to D major | 11 s |

One theme runs through the set, THE HEARTH MOTIF (`a4 d5 eb5 d5 | c5 bb4 a4`: a rising fourth, the Phrygian E flat
leaning on it, a fall to the dominant). `hh_common.py` says where each piece uses it. Each piece's own header says
what happens in it, bar by bar.

## Making the files

    ./fetch_samples.sh      # once: the recordings, about 2 GB, to ~/.cache/hh-music-samples (or $HH_SAMPLES)
    ./render.sh             # all ten: MUSIC_RENDER ok songs=10 kb=...   (about 3 minutes)
    ./render.sh town boss   # only these
    ./check.py --table      # measures the shipped .ogg files: MUSIC_CHECK ok tracks=10 problems=0 mb=...

Needs python3 with numpy and scipy, ffmpeg with libvorbis, git. The same sources give the same files: every
freedom a player takes is drawn from the piece's seed. After a render run `godot --headless --path . --import` in
`realm/client` and `tests/music_test.gd`. The files keep their names, so `audio/music.gd` does not change.

## The consort (`consort/`)

A small sample player and mixer, written for this set, numpy and scipy only.

- `score.py`: the notation (one string a phrase: `d4:1 f#4:.5~ [d3,a3]:2 | ...`, bar lines checked against the
  meter), the tempo map (`rit`, `ease`), each player's freedoms (timing that drifts and jitters, loudness, intonation,
  scoops), the mix (place, width, hall send, a far wall's echo) and the loop fold: what rings past the end is added
  onto the start, so a loop has no seam and no silence.
- `voices.py`: the instruments. A note is a recording of a nearby pitch read at the right speed. Bowed and blown
  notes get a bow or breath shape, slurs glide inside one bow, trills and mordents are fingered inside the note, a
  note longer than its recording changes bow (the new stretch is lined up with the old so a steady tone does not
  cancel). Plucked strings ring and are damped by the next pluck of the same string; a harpsichord key coming up is
  its own recording.
- `samples.py`: reads the recordings and measures each once (where the sound starts, where the held part ends, its
  level, its tuning in cents), cached beside them.
- `mix.py`: tone controls, a computed stone hall (no recorded room), loudness to ITU-R BS.1770, a peak limiter.

Mastering: -16 LUFS (SURGE -15), peaks under -1.5 dBFS, Vorbis quality 3, 44.1 kHz stereo; 11.7 MB in all.
`audio/music.gd` plays tracks at -4 dB and the sting at -1 dB.

## How it was checked, and what was not

Nobody has listened to these files yet: they were made where nothing can be played back. What was done instead:

- every piece: `python3 hh_<name>.py --clashes` lists notes a semitone apart that sound together for half a beat or
  more; each one left is a passing note or a rub that is meant (the Phrygian F over the E drone at the World's
  Edge, the bent B flat over the drone string in the Hanged Wood);
- a proofread of every note against its piece's scale and for leaps over an octave inside one voice;
- each player's part measured alone (loudness while playing, where its energy sits), so the tune sits above its
  accompaniment in every piece;
- held notes of every length on every bowed and blown instrument, measured for dips and holes (this found and
  fixed a bow change that cancelled itself, and recordings whose bow stops long before the string stops ringing);
- loudness over time, hall level, tone balance by octave band, peaks, and the loop point of every encoded file
  (`check.py`), and spectrograms looked at for gaps or glitches.

So the first listen is still to come, and taste cannot be measured: if a piece is too slow, too bare or too dark,
its tempo, players and notes are a few lines in its `hh_<name>.py`.
