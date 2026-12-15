"""The first town's plan: where every building, lane, light and creature of the village stands. bake.py turns it
into the client's baked ground, light and water maps and realm/client/town/village.json.

World px, as the gateway's town room counts them (the room is 4096 square, its middle (2048, 2048)). North is up.
Pictures are face-on (tools/char3d/village_models.py) and stand on their plan point: the middle of the front wall's
foot. The camera sees 480 x 270 of this at once.

The village sits in the elbow of a small river: the palisade and its gatehouse to the north, the great hall in the
middle with the green before it, two rows of trades, the quay, the bridge and the meadow on the far bank."""

# The baked maps cover this rectangle (the camera never leaves it).
X0, Y0, W, H = 1440, 1664, 1296, 976
# World px per picture texel (TownScreen.PIC_K).
PIC_K = 0.4667

# ---- pictures: (id, x, y[, options]). Options: flip (mirror), solid ("pic" hides who walks behind it: the walk grid
# closes under its silhouette; "foot" closes only its foot, w x d world px; "none"), dark (0..1, unlit by lamps).
ROW_N, ROW_2, ROW_3 = 1812, 2010, 2200
THINGS = [
    # the north wall: a run of palisade behind everything, then the gatehouse and the doors to the other places
    *[("palisade_b" if k % 3 == 1 else "palisade", 1380 + k * 118, ROW_N - 6, {"solid": "none"}) for k in range(13)],
    ("to_tavern", 1762, ROW_N), ("to_street", 1903, ROW_N), ("gate", 2048, ROW_N), ("to_market", 2193, ROW_N),
    ("to_hall", 2332, ROW_N),
    # the hall row
    ("post", 1730, ROW_2), ("bank", 1838, ROW_2), ("hearth", 2048, ROW_2), ("market", 2294, ROW_2),
    ("jeweller", 2440, ROW_2),
    # the green
    ("board", 1930, 2092), ("well", 2166, 2100, {"solid": "foot", "foot": (40, 16)}),
    ("signpost", 2086, 2132, {"solid": "foot", "foot": (6, 4)}),
    ("forge", 2272, 2116, {"solid": "foot", "foot": (64, 10)}),
    # the trades' row
    ("cottage_c", 1700, 2150), ("trade", 1795, ROW_3), ("merchants", 1938, ROW_3), ("smith", 2153, ROW_3),
    ("trainer", 2310, ROW_3), ("to_yard", 2434, ROW_3, {"solid": "foot", "foot": (88, 8)}),
    # lamps of the lanes
    ("lamp", 1893, 1870, {"solid": "foot", "foot": (6, 4)}), ("lamp", 2203, 1870, {"flip": True, "solid": "foot", "foot": (6, 4)}),
    ("lamp", 2020, 2136, {"flip": True, "solid": "foot", "foot": (6, 4)}),
    ("lamp", 1722, 2246, {"solid": "foot", "foot": (6, 4)}), ("lamp", 2396, 2246, {"flip": True, "solid": "foot", "foot": (6, 4)}),
    ("pier", 2020, 2254, {"solid": "foot", "foot": (8, 6)}), ("pier", 2076, 2254, {"solid": "foot", "foot": (8, 6)}),
    ("pier", 2020, 2352, {"solid": "foot", "foot": (8, 6)}), ("pier", 2076, 2352, {"solid": "foot", "foot": (8, 6)}),
    # things left about
    ("barrels", 1876, 2013, {"solid": "foot", "foot": (60, 8)}), ("crates", 2228, 2204, {"solid": "foot", "foot": (40, 8)}),
    ("cart", 2376, 2076, {"solid": "foot", "foot": (60, 12)}), ("woodpile", 1840, 2248, {"solid": "foot", "foot": (60, 8), "flip": True}),
    ("barrels", 2110, 2248, {"solid": "foot", "foot": (60, 8), "flip": True}), ("haystack", 2470, 2132, {"solid": "foot", "foot": (30, 12)}),
    # the jetty and the west bank
    ("mooring", 1760, 2266, {"solid": "none"}), ("mooring", 1790, 2292, {"solid": "none"}), ("jetty", 1761, 2295, {"solid": "none"}),
    ("boat", 1826, 2290, {"solid": "none"}), ("heron", 1722, 2272, {"solid": "none"}),
    ("tree_willow", 1668, 2256, {"solid": "foot", "foot": (12, 6)}), ("reeds", 1706, 2262, {"solid": "none"}),
    ("reeds", 1900, 2262, {"solid": "none", "flip": True}), ("reeds", 2180, 2264, {"solid": "none"}),
    ("reeds", 2330, 2262, {"solid": "none", "flip": True}), ("reeds", 2452, 2264, {"solid": "none"}),
    # the far bank: the meadow, the fire by the water, the fold, the old tower
    ("reeds", 1760, 2352, {"solid": "none"}), ("reeds", 1880, 2350, {"solid": "none", "flip": True}),
    ("reeds", 2120, 2352, {"solid": "none"}), ("reeds", 2290, 2350, {"solid": "none", "flip": True}),
    ("rock", 1982, 2356, {"solid": "foot", "foot": (30, 8)}), ("rock_b", 2244, 2356, {"solid": "foot", "foot": (26, 8)}),
    ("tree_willow", 1846, 2380, {"flip": True, "solid": "foot", "foot": (12, 6)}),
    ("altar", 1922, 2376, {"solid": "foot", "foot": (22, 8)}),
    ("campfire", 1978, 2412, {"solid": "foot", "foot": (26, 10)}),
    ("log_seat", 1940, 2428, {"solid": "foot", "foot": (28, 5)}), ("log_seat", 2018, 2430, {"solid": "foot", "foot": (28, 5), "flip": True}),
    ("stump", 1990, 2446, {"solid": "foot", "foot": (10, 5)}),
    ("cottage_a", 1774, 2462), ("woodpile", 1700, 2470, {"solid": "foot", "foot": (60, 8)}),
    ("tree_birch", 1716, 2408, {"solid": "foot", "foot": (6, 4)}), ("tree_birch", 2108, 2428, {"flip": True, "solid": "foot", "foot": (6, 4)}),
    ("fence", 2160, 2402, {"solid": "foot", "foot": (62, 4)}), ("fence", 2224, 2402, {"solid": "foot", "foot": (62, 4)}),
    ("fence", 2160, 2462, {"solid": "foot", "foot": (62, 4)}), ("fence", 2224, 2462, {"solid": "foot", "foot": (62, 4)}),
    ("haystack", 2278, 2446, {"solid": "foot", "foot": (30, 12)}), ("stable", 2190, 2500),
    ("trial", 2400, 2476), ("tree_oak_b", 2330, 2420, {"solid": "foot", "foot": (10, 6)}),
    ("bush_b", 1884, 2478, {"solid": "foot", "foot": (20, 6)}), ("bush", 2062, 2486, {"solid": "foot", "foot": (26, 6)}),
    ("tree_oak", 1900, 2540, {"solid": "foot", "foot": (10, 6)}), ("tree_pine_b", 2040, 2560, {"solid": "none"}),
    ("tree_birch", 2470, 2520, {"solid": "foot", "foot": (6, 4)}),
    # the west: the river's bank above the elbow
    ("tree_oak", 1622, 2068, {"solid": "foot", "foot": (10, 6)}), ("bush", 1668, 2082, {"solid": "foot", "foot": (26, 6)}),
    ("rock_b", 1650, 2180, {"solid": "foot", "foot": (26, 8)}), ("tree_birch", 1660, 1960, {"solid": "foot", "foot": (6, 4)}),
    ("bush_b", 1676, 1900, {"solid": "foot", "foot": (20, 6)}), ("tree_pine", 1640, 1890, {"solid": "none"}),
    # the east: the wood comes up to the houses; a cottage among the trees, the training yard's fence
    ("tree_oak", 2528, 2052, {"flip": True, "solid": "none"}), ("cottage_b", 2590, 2130, {"solid": "none"}),
    ("tree_pine", 2520, 1930, {"solid": "none"}), ("bush", 2506, 2072, {"solid": "none"}),
    ("fence", 2516, 2206, {"solid": "none"}), ("fence", 2580, 2206, {"solid": "none"}), ("fence", 2644, 2206, {"solid": "none"}),
    ("tree_oak_b", 2566, 2258, {"solid": "none"}), ("tree_pine_b", 2640, 2260, {"solid": "none"}),
    ("tree_birch", 2520, 2396, {"solid": "none"}), ("tree_pine", 2600, 2450, {"solid": "none"}), ("tree_oak", 2690, 2380, {"solid": "none"}),
    ("tree_pine_b", 2556, 2560, {"solid": "none"}), ("tree_oak_b", 2670, 2580, {"flip": True, "solid": "none"}),
    ("tree_pine", 2700, 2100, {"solid": "none"}), ("tree_oak_b", 2650, 1960, {"solid": "none"}), ("tree_pine_b", 2590, 1880, {"solid": "none"}),
]


def _wood(seed, x0, y0, x1, y1, n, kinds=("tree_pine", "tree_pine_b", "tree_oak", "tree_oak_b", "tree_pine", "tree_birch")):
    """Trees scattered in a rectangle outside the village (seeded, so the plan is the same every bake)."""
    import random
    r = random.Random(seed)
    out = []
    for _ in range(n):
        kind, x, y, flip = kinds[r.randrange(len(kinds))], r.randrange(x0, x1), r.randrange(y0, y1), r.random() < 0.5
        if _to_river(x, y) > RIVER_HALF + 16:                      # none in the water
            out.append((kind, x, y, {"solid": "none", "flip": flip}))
    return out


def _to_river(x, y):
    best = 1e9
    for (ax, ay), (bx, by) in zip(RIVER, RIVER[1:]):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / float(dx * dx + dy * dy)))
        best = min(best, ((x - ax - t * dx) ** 2 + (y - ay - t * dy) ** 2) ** 0.5)
    return best



# ---- stations: (id, name, what it is for, where a hero stands to use it, how near she must be in px). Each is the
# picture of the same id. The client's TownMap reads these from village.json.
STATIONS = [
    ("trainer", "THE TRAINER", "Skills and points", (2300, 2210), 46),
    ("bank", "THE BANK", "Deposit and withdraw", (1838, 2022), 44),
    ("smith", "THE SMITH", "Salvage, upgrade, reroll", (2158, 2210), 46),
    ("merchants", "THE MERCHANTS", "Potions, embers, gear, selling, the belt", (1938, 2212), 46),
    ("jeweller", "THE JEWELLER", "Sockets and gems: set in, take out, combine", (2452, 2022), 40),
    ("market", "THE MARKET", "Buy and sell with other heroes", (2294, 2022), 46),
    ("post", "THE POST", "Letters and what came back", (1718, 2022), 40),
    ("trade", "THE TRADE TABLE", "Trade hand to hand", (1795, 2210), 40),
    ("board", "THE WORLD BOARD", "Tides, bosses, the queue", (1930, 2102), 36),
    ("trial", "THE CLASS TRIAL", "The trial alone, for a job at 40", (2400, 2490), 44),
    ("gate", "THE FIELD GATES", "The six fields", (2048, 1828), 50),
    ("stable", "THE STABLE", "Mounts and pets: buy, choose, ride", (2192, 2428), 44),
    # the life skills (docs/realm/life.md): the river's fish, the hall's fire, the bloomery, the old stone
    ("jetty", "THE JETTY", "Fish the river", (1776, 2284), 24),
    ("hearth", "THE HEARTH", "Cook what you caught", (2048, 2022), 38),
    ("forge", "THE FURNACE", "Smelt ore into bars, forge bars into gear", (2272, 2128), 36),
    ("altar", "THE BINDING STONE", "Bind essence of the dead into runes", (1922, 2388), 32),
    # the doors to the other places (HomeMap names them and says where each leads)
    ("to_tavern", "THE TAVERN", "drink, sit by the fire, talk", (1754, 1826), 42),
    ("to_market", "MARKET SQUARE", "the stalls of other heroes", (2193, 1826), 40),
    ("to_yard", "TRAINING YARD", "strike the dummy, see your damage", (2434, 2210), 40),
    ("to_hall", "GUILD HALL", "your guild's own hall", (2332, 1828), 44),
    ("to_street", "THE HOUSES", "streets of houses to rent or buy", (1903, 1826), 40),
]

# ---- ground. Lanes are polylines with a half width (px) and a surface; drawn in this order.
LANES = [
    ("dirt", 26, [(1690, 1842), (2480, 1842)]),                       # the north lane, under the wall
    ("dirt", 20, [(2048, 1800), (2048, 1664)]),                       # the road out through the gate
    ("dirt", 24, [(1925, 1842), (1925, 2030)]),                       # the alleys either side of the hall
    ("dirt", 24, [(2170, 1842), (2170, 2030)]),
    ("dirt", 24, [(1700, 2040), (2480, 2040)]),                       # the high lane along the hall row's doors
    ("cobble", 0, [(1898, 2014), (2200, 2014), (2200, 2100), (2100, 2134), (1996, 2134), (1898, 2100)]),   # the green
    ("dirt", 22, [(2048, 2120), (2048, 2250)]),                       # the lane down to the bridge
    ("cobble", 18, [(1700, 2230), (2480, 2230)]),                     # the quay
    ("dirt", 9, [(1856, 2060), (1856, 2214)]), ("dirt", 12, [(1716, 2152), (1716, 2230)]),
    ("dirt", 12, [(2048, 2350), (2048, 2384), (2010, 2394), (1916, 2398), (1852, 2474), (1790, 2478)]),   # past the fire by the water to the cottage
    ("dirt", 17, [(1962, 2420), (1996, 2420)]),                       # trodden earth round that fire
    ("dirt", 9, [(1922, 2398), (1922, 2386)]),                        # and before the binding stone
    ("dirt", 10, [(2272, 2064), (2272, 2126)]),                       # from the high lane down to the furnace
    ("dirt", 10, [(2048, 2386), (2284, 2392), (2322, 2486), (2400, 2492)]),   # round the fold to the old tower
]
# The river: its middle line and half width; it flows from the west round the village's corner and away east.
RIVER = [(1380, 1990), (1480, 1996), (1540, 2030), (1572, 2110), (1590, 2200), (1640, 2280), (1760, 2304), (1900, 2300),
         (2048, 2302), (2200, 2306), (2360, 2300), (2500, 2310), (2640, 2330), (2800, 2336)]
RIVER_HALF = 40
# Decks over the water (walkable, drawn as planks): the bridge and the jetty. (x0, y0, x1, y1, kind)
DECKS = [(2026, 2250, 2070, 2350, "bridge"), (1766, 2250, 1786, 2296, "jetty")]
# The meadow on the far bank (lighter grass, flowers).
MEADOW = [(1690, 2350), (2500, 2350), (2500, 2520), (1690, 2520)]
# A kitchen garden and the fold (drawn rows / trodden earth).
GARDEN = (1640, 2160, 1690, 2200)
FOLD = (2130, 2404, 2256, 2460)

# ---- where a hero may walk: rectangles (x0, y0, x1, y1), less the water (but for the decks) and the solid things.
OPEN = [
    (1690, 1818, 2482, 1866),                                         # the north lane
    (1901, 1866, 1951, 2014), (2146, 1866, 2196, 2014),               # the alleys beside the hall
    (1690, 2014, 2484, 2204),                                         # the green, the high lane, the trades' row
    (1692, 2204, 2484, 2252),                                         # the quay
    (2028, 2250, 2068, 2352),                                         # the bridge
    (1768, 2250, 1784, 2294),                                         # the jetty
    (1696, 2350, 2484, 2504),                                         # the meadow
]
# Where a hero arrives: (x, y, the scatter each way along x, along y). The gateway scatters arrivals over that patch
# of the green by their room ids (town.rs `arrival`: the first into a room stands on (x, y) itself, before the
# hall's fire; the two spans share no period under 3,243 ids, so a full room of 100 never puts two on one spot).
# The fires she may sit at.
# Change these with realm/gateway/src/town.rs (PLAZA_ARRIVE), homes/place.rs (PLAZA_FIRES) and HomeMap.FIRES
# (the gateway's test town::tests::the_plaza_is_the_villages_plan fails when they part).
ARRIVE = (2048, 2068, 70, 34)
SIT_FIRES = [(2048, 2000), (1978, 2408)]

# ---- extra lights (x, y, kind): kind lamp | fire | window, beyond those the pictures carry as anchors.
LIGHTS = []

# ---- the lanes the townsfolk walk: nodes and the links between them.
NODES = {
    "gate": (2048, 1836), "nw": (1925, 1842), "ne": (2170, 1842), "tavern": (1754, 1836), "guild": (2332, 1838),
    "w_alley": (1925, 2030), "e_alley": (2170, 2030), "green": (2048, 2060), "hall": (2048, 2026),
    "hall_w": (2004, 2028), "hall_e": (2086, 2028),
    "post": (1716, 2030), "bank": (1838, 2030), "market": (2294, 2030), "jeweller": (2454, 2030),
    "high_w": (1876, 2030), "board_w": (1876, 2104), "board": (1930, 2104), "board_e": (1984, 2104),
    "well": (2166, 2112), "well_w": (2122, 2112),
    "lane": (2048, 2140), "quay": (2048, 2226),
    "trade": (1795, 2222), "merchants": (1938, 2222), "smith": (2168, 2222), "trainer": (2290, 2222), "yard": (2434, 2222),
    "jetty": (1776, 2240),
    "bridge_s": (2048, 2362), "fire": (2010, 2392), "fire_w": (1916, 2396), "cot_e": (1850, 2476), "cot": (1790, 2476),
    "fold": (2196, 2390), "fold_e": (2284, 2392), "tower_w": (2322, 2486), "trial": (2400, 2494),
}
# Each link is a straight walk over open ground (bake.py checks it against the walk grid).
LINKS = [
    ("tavern", "nw"), ("nw", "gate"), ("gate", "ne"), ("ne", "guild"), ("nw", "w_alley"), ("ne", "e_alley"),
    ("post", "bank"), ("bank", "high_w"), ("high_w", "w_alley"), ("w_alley", "hall_w"), ("hall_w", "hall"),
    ("hall", "hall_e"), ("hall_e", "e_alley"),
    ("e_alley", "market"), ("market", "jeweller"), ("hall", "green"),
    ("high_w", "board_w"), ("board_w", "board"), ("board", "board_e"), ("board_e", "green"), ("board_e", "lane"),
    ("e_alley", "well_w"), ("well_w", "well"), ("well_w", "green"),
    ("green", "lane"), ("lane", "quay"),
    ("jetty", "trade"), ("trade", "merchants"), ("merchants", "quay"), ("quay", "smith"), ("smith", "trainer"), ("trainer", "yard"),
    ("quay", "bridge_s"), ("bridge_s", "fire"), ("fire", "fire_w"), ("fire_w", "cot_e"), ("cot_e", "cot"),
    ("bridge_s", "fold"), ("fold", "fold_e"), ("fold_e", "tower_w"), ("tower_w", "trial"),
]
# The townsfolk: (name, class, race, the nodes of the round each walks, seconds stood at each stop). They wear the
# heroes' pictures greyed; a name says what one does, never who she is (nobody takes one for a player).
# They cross the green but none stops on it or before the hall's fire: that is where a hero arrives and looks first
# (FOLK_CLEAR px round the arrival's middle stay free of stops; bake.py and the shell test check it). The scribe
# and the pilgrim warm themselves at the hall's two ends, the sellsword waits by the well.
FOLK_CLEAR = 40
FOLK = [
    ("A SELLSWORD", 0, 0, ["trainer", "smith", "quay", "lane", "well_w"], 7),
    ("AN OLD SCRIBE", 5, 2, ["bank", "post", "bank", "w_alley", "board", "hall_w"], 9),
    ("A FISHER", 3, 3, ["smith", "quay", "merchants", "trade", "jetty"], 8),
    ("A PILGRIM", 2, 1, ["market", "e_alley", "well", "hall_e", "e_alley"], 8),
    ("THE LAMPLIGHTER", 4, 0, ["gate", "nw", "tavern", "nw", "gate", "ne", "guild", "ne"], 6),
    ("THE SHEPHERD", 1, 2, ["fire", "bridge_s", "fold", "bridge_s", "fire", "cot"], 12),
]

# ---- creatures. Sheep graze in the fold; hens scratch by the cottages; ducks and fish keep to the river;
# small birds hop where it is quiet and fly when a hero comes near.
SHEEP = [(2150, 2420, 2244, 2452, 3)]
HENS = [(1650, 2196, 1730, 2236, 3), (1730, 2470, 1840, 2496, 2)]
DUCKS = [(1900, 2290, 2000, 2318, 2), (2240, 2292, 2400, 2320, 2)]
CAT = (2112, 2018)
# Pictures the creatures wear (no plan point of their own: VillageLife moves them).
EXTRA_PICS = ["sheep_a", "sheep_b", "sheep_g", "hen_a", "hen_b", "hen_p", "duck", "cat"]
BIRD_SPOTS = [(1980, 2076), (2124, 2084), (1840, 2060), (2360, 2052), (2010, 1846), (2250, 2236), (1900, 2420), (2100, 2440)]
# Where fireflies drift (x0, y0, x1, y1, how many).
FIREFLIES = [(1690, 2356, 2480, 2500, 22), (1600, 2050, 1700, 2260, 8), (2490, 2040, 2620, 2300, 8)]

# ---- the wood round the village
THINGS += _wood(11, 1440, 1690, 2736, 1800, 34)                       # beyond the north wall
THINGS += _wood(12, 1440, 1830, 1620, 1950, 10)                       # the west, above the river
THINGS += _wood(13, 1440, 2060, 1560, 2640, 18)                       # past the river's bend
THINGS += _wood(14, 1600, 2560, 2500, 2640, 20)                       # the south edge
THINGS += _wood(15, 2700, 1830, 2736, 2640, 10)
