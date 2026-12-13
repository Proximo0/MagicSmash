# Music: sources and licences

Every track here was written for Horde & Hearth (the notes are ours: `src/hh_*.py`) and is played from recordings of
real instruments taken from two free sample libraries. Both libraries are CC0 1.0 Universal (public domain
dedication): commercial use is allowed, no credit is owed, nothing is asked in return. We credit them anyway, here
and in the game's credits panel.

| Library | Made by | Licence | Source | Commit used |
|---|---|---|---|---|
| VSCO 2 Community Edition (VSCO-2-CE) | Versilian Studios; recorded by Sam Gossner and Simon Dalzell, samples cut by Elan Hickler / Soundemote | CC0 1.0 (`LICENSE` in the repository) | https://github.com/sgossner/VSCO-2-CE | `440300901dfe9275fd84e0b7763af1f8443ae62e` |
| Versilian Community Sample Library (VCSL) | Versilian Studios LLC | CC0 1.0 (`LICENSE` in the repository; its README: "you can do whatever you want with these sounds (even make commercial software), no royalties, no credit, no special terms") | https://github.com/sgossner/VCSL | `c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e` |

Licence texts: https://github.com/sgossner/VSCO-2-CE/blob/master/LICENSE and
https://github.com/sgossner/VCSL/blob/master/LICENSE (CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/).
Both were read on 12 Dec 2026, before any recording was used. The recordings are not in this repository:
`src/fetch_samples.sh` fetches them at the commits above.

## Each track

| File | Piece | Plays | Instruments (library) | Composition |
|---|---|---|---|---|
| `hh_title.ogg` | COLD HEARTH | title, login, hero screens | harpsichord (VCSL Italian harpsichord), bowed harp (VCSL bowed psaltery, played an octave down); violin, bass viol (the solo double bass without vibrato), cellos (VSCO-2-CE) | ours; on the falling four-note lament bass, a pattern in common use since the 1600s |
| `hh_town.ogg` | EMBERS | the town | folk harp, tenor recorder, bowed harp, frame drum (VCSL); bass viol (VSCO-2-CE) | ours |
| `hh_field.ogg` | THE FOOL'S ROAD | field 0 | tenor recorder, bowed harp, folk harp, frame drum (VCSL); violin, bass viol (VSCO-2-CE) | ours |
| `hh_wood.ogg` | THE HANGED WOOD | field 1 | bowed harp, folk harp, bass recorder, frame drum (VCSL); bass viol, violas (VSCO-2-CE) | ours |
| `hh_marsh.ogg` | THE MOON MARSH | field 2 | folk harp, alto recorder, bowed and plucked psaltery (VCSL); bass viol, cellos (VSCO-2-CE) | ours |
| `hh_peaks.ogg` | THE HERMIT'S PEAKS | field 3 | alto recorder, folk harp, bowed psaltery (VCSL); bass viol, cellos (VSCO-2-CE) | ours |
| `hh_tower.ogg` | THE TOWER | field 4 | Renaissance organ (8 and 4 foot stops), French harpsichord (VCSL); bass viol, cellos (VSCO-2-CE) | ours; its ground is the first phrase (eight notes) of the Dies irae, a 13th-century chant, in the public domain |
| `hh_edge.ogg` | THE WORLD'S EDGE | field 5 | bowed psaltery, folk harp, bass drum (VCSL); bass viol, violin, cellos (VSCO-2-CE) | ours |
| `hh_boss.ogg` | SURGE | a tide or a boss | tenor recorder, Italian harpsichord, frame drum, bass drum, tambourine (VCSL); violin, cellos and double bass with bounced bows (VSCO-2-CE) | ours |
| `hh_death.ogg` | the death sting | the hero's death, once | bowed harp, folk harp (VCSL); violin, bass viol (VSCO-2-CE) | ours |

No other recording, loop, MIDI file or tune by anyone else is in these files. The hall they sound in is computed
(`src/consort/mix.py`), not a recorded room.
