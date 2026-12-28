// The field's ground. Each field has two seamless tiles (tools/ground/ground.py): `tile_a` its common ground
// and `tile_b` the other ground that shows in patches (cobbles in the road's earth, moss, standing water, bare
// rock in the snow). Which one shows comes from `patch`, a soft map sampled at two long periods, so the patches
// never repeat with the tile; their border is ragged by the tile's own light and dark and has a dark rim.
// `blotch`, another long map, shades everything a little. `world` is the fragment's place in field px.
// Zoomed far out a tile's detail is smaller than a screen pixel and would shimmer as the camera moves, so each
// tile fades toward its mean colour (`detail` 1 near, lower far).
shader_type canvas_item;

uniform sampler2D tile_a : repeat_enable, filter_nearest;
uniform sampler2D tile_b : repeat_enable, filter_nearest;
uniform sampler2D patch : repeat_enable, filter_linear;
uniform sampler2D blotch : repeat_enable, filter_linear;
// Field px one tile covers.
uniform float tile_px = 256.0;
uniform vec3 mean_a = vec3(0.2, 0.2, 0.2);
uniform vec3 mean_b = vec3(0.2, 0.2, 0.2);
uniform float detail = 1.0;
// The terrain (field_ground.gd set_cells): `cells` r rock, g deep water, b mire, a 0 on sheltered ground (a glade,
// the vale) and 1 elsewhere; `cells2` r road, g the dark. One texel a 32 px cell, read smoothed so a wall's edge is
// a ragged curve, not a square.
uniform bool has_cells = false;
uniform sampler2D cells : filter_linear, repeat_disable;
uniform sampler2D cells2 : filter_linear, repeat_disable;
const float FIELD_PX = 16384.0;
// Brooks (field_brook.gd, 28 Dec 2026): shallow water winding along the middle line of a two-scale value noise; the
// GDScript twin (FieldBrook) hashes the same, so its frogs and reeds sit on these banks. Drawn only, never terrain.
uniform bool brook_on = false;
uniform int brook_seed = 0;
uniform vec3 brook_deep = vec3(0.09, 0.15, 0.22);
uniform vec3 brook_light = vec3(0.34, 0.48, 0.58);
uniform vec3 brook_foam = vec3(0.78, 0.86, 0.9);
uniform float brook_ice = 0.0;
// The hour and the weather (field_sky.gd): 0 day .. 1 night (stars in the water), the wind (grass sways), rain
// (the water's face is pocked).
uniform float night = 0.0;
uniform float wind = 0.0;
uniform float rain = 0.0;
const float BROOK_BIG_PX = 1700.0;
const float BROOK_FINE_PX = 560.0;
const float BROOK_BIG_SHARE = 0.68;
const vec2 BROOK_FINE_OFF = vec2(37.3, 11.9);
const float BROOK_W_MIN = 7.0;
const float BROOK_W_MAX = 15.0;
const float BROOK_W_PX = 900.0;
const float BROOK_SLOPE_PX = 6.0;
const float BROOK_NEAR = 0.045;
const float BROOK_FLOW = 16.0;
// Field px of the rect's top left corner: the ground reaches past the field on every side (FieldGround.BEYOND_PX),
// and outside the field it is rock (the field's edge is a cliff like its walls) that fades into the dark.
uniform vec2 origin = vec2(0.0);
const float BEYOND_WOBBLE = 180.0;
const float BEYOND_RAGGED = 70.0;
const float BEYOND_FINE = 14.0;
const float BEYOND_FADE_FROM = 160.0;
const float BEYOND_FADE_TO = 700.0;
const vec3 BEYOND_DARK = vec3(0.012, 0.012, 0.018);
// The stains the dead leave (field_splats.gd): one texture kept for the outing and never redrawn. Each channel is
// how much of one stuff lies on a spot: r blood, g ichor, b ash. It wraps, and holds the square `splat_span` px wide
// round `splat_centre`. A stain shows where the amount passes SPLAT_AT; its edge wanders with the ground's own grain
// (it runs along the cracks first) and has a dark rim; it is wet and bright where deep, dried and dark where thin.
uniform bool has_splats = false;
uniform sampler2D splats : repeat_enable, filter_linear;
uniform vec2 splat_centre = vec2(0.0);
uniform float splat_span = 4096.0;
const float SPLAT_AT = 0.10;
const float SPLAT_EDGE = 0.025;
const float SPLAT_RAGGED = 0.10;
// Thin, a stain is the ground soaked (its own picture times the tint, plus a little colour so it reads on dark
// earth); deep, a pool of the stuff's own colour that hides the ground.
const vec3 BLOOD_TINT = vec3(0.86, 0.15, 0.13);
const vec3 BLOOD_ADD = vec3(0.07, 0.0, 0.0);
const vec3 BLOOD_POOL = vec3(0.30, 0.02, 0.03);
const vec3 ICHOR_TINT = vec3(0.60, 0.70, 0.22);
const vec3 ICHOR_ADD = vec3(0.02, 0.045, 0.0);
const vec3 ICHOR_POOL = vec3(0.21, 0.27, 0.06);
const vec3 ASH_TINT = vec3(0.50, 0.50, 0.53);
const vec3 ASH_POOL = vec3(0.10, 0.10, 0.11);
const vec3 ASH_FLECK = vec3(0.50, 0.49, 0.47);
// A deep pool of blood or ichor is wet: a few pale glints on it, from the tile's own speckle.
const float GLINT_AT = 0.86;
// A pool's colour times this share at least (on the darkest floor), growing with the floor's own light.
const float POOL_LIT_FLOOR = 0.42;
const float POOL_LIT_GAIN = 2.6;
// A wall's edge wanders this much (in the smoothed 0..1 value) with the fine patch map; its rim, its lit top lip.
const float EDGE_NOISE = 0.32;
const float LIP_PX = 6.0;
const float FACE_PX = 18.0;
const float SHADOW_PX = 12.0;
const vec3 ROCK_DARK = vec3(0.10, 0.09, 0.11);
const vec3 ROCK_LIGHT = vec3(0.30, 0.28, 0.31);
const vec3 WATER = vec3(0.05, 0.09, 0.14);
// Sheltered ground is a meadow: the tile's own light and dark in two greens. Its water is clear, with a pale shore.
const vec3 MEADOW_DARK = vec3(0.055, 0.115, 0.06);
const vec3 MEADOW_LIGHT = vec3(0.21, 0.33, 0.13);
const vec3 POND = vec3(0.05, 0.16, 0.2);
const vec3 SHORE = vec3(0.34, 0.44, 0.38);

// Field px the patch map covers at its two scales, and the shade map; none a multiple of another or of the tile.
const float PATCH_PX = 1291.0;
const float PATCH_FINE_PX = 433.0;
const float BLOTCH_PX = 1777.0;
// `tile_b` shows where the patch value passes this, over this much of it; the rim is this wide.
const float PATCH_AT = 0.56;
const float PATCH_EDGE = 0.02;
const float RIM = 0.018;
const float RIM_DARK = 0.35;
const float RAGGED = 0.35;

varying vec2 world;

// How far `p` lies outside the field (field px, under 0 inside).
float outside(vec2 p) {
	return max(max(-p.x, p.x - FIELD_PX), max(-p.y, p.y - FIELD_PX));
}

// The rock round the field: 1 outside it, its line ragged by the same noise as a wall's edge (`n`).
float beyond_at(vec2 p, float n) {
	// A long wobble (bays and headlands, hundreds of px), a middle one and the wall's own fine ragging.
	float wob = (texture(blotch, p / 2311.0 + vec2(0.71, 0.29)).r - 0.5) * BEYOND_WOBBLE
		+ (texture(patch, p.yx / 523.0 + vec2(0.23, 0.61)).r - 0.5) * BEYOND_RAGGED
		+ n / EDGE_NOISE * BEYOND_FINE;
	return smoothstep(-4.0, 4.0, outside(p) + wob);
}

// Rock (the `cells` red channel) at a field px point, its edge ragged by the fine patch map there.
float rock_at(vec2 p) {
	float n = (texture(patch, p / 97.0 + vec2(0.37, 0.71)).r - 0.5) * EDGE_NOISE;
	return max(smoothstep(0.46, 0.54, texture(cells, p / FIELD_PX).r + n), beyond_at(p, n));
}

// One stuff's stain over `c`: `amount` of it lies here and `rag` moves its edge. `soaked` is the thin stain, `pool`
// the deep one.
vec3 stain(vec3 c, float amount, float rag, vec3 soaked, vec3 pool) {
	// No stuff, no edge: the wander is only as strong as what lies there, so one stuff never shows inside another's stain.
	float e = amount + rag * min(amount * 12.0, 1.0);
	float cover = smoothstep(SPLAT_AT, SPLAT_AT + SPLAT_EDGE, e);
	float rim = cover * (1.0 - smoothstep(SPLAT_AT + SPLAT_EDGE, SPLAT_AT + SPLAT_EDGE * 3.5, e));
	float deep = smoothstep(0.24, 0.66, e);
	vec3 col = mix(soaked, pool, deep * 0.8) * (1.0 - 0.3 * rim);
	return mix(c, col, cover * 0.92);
}

// The ground `c` with the stains lying on it. `grain` is the tile's light and dark here (0 its mean).
vec3 stained(vec3 c, float grain) {
	// On the ground art's own pixel grid (two texels a field px), so a stain's edge is stepped like the tile's.
	vec2 at = (floor(world * 2.0) + 0.5) / 2.0;
	vec2 d = abs(at - splat_centre) / splat_span;
	vec3 s = texture(splats, at / splat_span).rgb * (1.0 - smoothstep(0.45, 0.49, max(d.x, d.y)));
	if (max(s.r, max(s.g, s.b)) < 0.012) {
		return c;
	}
	// The edge wanders: two sizes of the soft map, and the tile's grain (a stain runs along the dark cracks first).
	float n = texture(patch, at / 43.0 + vec2(0.19, 0.83)).r + texture(patch, at.yx / 9.0 + vec2(0.61, 0.27)).r * 0.6 - 0.8;
	float rag = (n * 1.3 - grain * 1.8) * SPLAT_RAGGED;
	// Ash lies under everything: soot, with pale flecks from the tile's own speckle.
	float fleck = step(0.80, texture(tile_a, at / 7.0 + vec2(0.4, 0.1)).g + n * 0.25);
	c = stain(c, s.b, rag, c * ASH_TINT, mix(ASH_POOL, ASH_FLECK, fleck * 0.7));
	float glint = step(GLINT_AT, texture(tile_b, at / 5.0 + vec2(0.13, 0.57)).r + n * 0.2);
	// A pool takes the light of the floor it lies on: on black rock it is dark too, never a bright patch.
	float lit = clamp(dot(c, vec3(0.3, 0.5, 0.2)) * POOL_LIT_GAIN + POOL_LIT_FLOOR, POOL_LIT_FLOOR, 1.1);
	c = stain(c, s.r, rag, c * BLOOD_TINT + BLOOD_ADD * lit, (BLOOD_POOL + vec3(0.30, 0.10, 0.10) * glint) * lit);
	c = stain(c, s.g, rag, c * ICHOR_TINT + ICHOR_ADD * lit, (ICHOR_POOL + vec3(0.16, 0.20, 0.08) * glint) * lit);
	return c;
}

float brook_hash(ivec2 c, int seed) {
	uint h = uint(c.x) * 0x8da6b343u;
	h ^= uint(c.y) * 0xd8163841u;
	h ^= uint(seed) * 0xcb1ab31fu;
	h ^= h >> 16u;
	h *= 0x7feb352du;
	h ^= h >> 15u;
	h *= 0x846ca68bu;
	h ^= h >> 16u;
	return float(h & 65535u) / 65535.0;
}

float brook_value(vec2 p, int seed) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	ivec2 c = ivec2(i);
	float a = brook_hash(c, seed);
	float b = brook_hash(c + ivec2(1, 0), seed);
	float d = brook_hash(c + ivec2(0, 1), seed);
	float e = brook_hash(c + ivec2(1, 1), seed);
	return mix(mix(a, b, u.x), mix(d, e, u.x), u.y);
}

float brook_noise(vec2 p) {
	return BROOK_BIG_SHARE * brook_value(p / BROOK_BIG_PX, brook_seed)
		+ (1.0 - BROOK_BIG_SHARE) * brook_value(p / BROOK_FINE_PX + BROOK_FINE_OFF, brook_seed + 1);
}

// The ground `c` with a brook over it where one runs at `p` (on the art's pixel grid); `bank` 0 where rock or road
// stand (the brook runs under them).
vec3 brook(vec3 c, vec2 p, float bank) {
	if (bank <= 0.0) {
		return c;
	}
	float n = brook_noise(p) - 0.5;
	if (abs(n) > BROOK_NEAR) {
		return c;
	}
	vec2 g = vec2(brook_noise(p + vec2(BROOK_SLOPE_PX, 0.0)) - 0.5 - n, brook_noise(p + vec2(0.0, BROOK_SLOPE_PX)) - 0.5 - n) / BROOK_SLOPE_PX;
	float gl = max(length(g), 0.00001);
	float dist = abs(n) / gl;
	float w = mix(BROOK_W_MIN, BROOK_W_MAX, brook_value(p / BROOK_W_PX, brook_seed + 2));
	float rag = (texture(patch, p / 17.0 + vec2(0.2, 0.9)).r - 0.5) * 4.0;
	if (dist > w + 5.0 + rag) {
		return c;
	}
	// The bank: wet dark earth a few px wide, ragged, lined with ice in the peaks.
	if (dist > w) {
		float wet = 1.0 - (dist - w) / max(5.0 + rag, 1.0);
		vec3 mud = c * (1.0 - 0.5 * floor(wet * 2.0 + 0.5) / 2.0);
		return mix(c, mix(mud, brook_foam * 0.9, brook_ice * step(dist, w + 2.0)), bank);
	}
	vec2 along = vec2(-g.y, g.x) / gl;
	float depth = 1.0 - dist / w;
	float speed = BROOK_FLOW * (0.6 + 0.8 * depth);
	// Two phases of the current that hand over to each other (a flow map): what rides on the water slides downstream.
	float ph = fract(TIME * 0.2);
	vec2 o1 = along * speed * ph * 5.0;
	vec2 o2 = along * speed * fract(ph + 0.5) * 5.0;
	float wgt = abs(ph * 2.0 - 1.0);
	float cur = mix(texture(patch, (p - o1) / 41.0 + vec2(0.3, 0.6)).r, texture(patch, (p - o2) / 41.0 + vec2(0.8, 0.1)).r, wgt);
	// Deep in the middle, lighter over the shallows, in three steps (pixel art), the current's shade moving through.
	float tone = clamp(depth * 1.3 + (cur - 0.5) * 0.9, 0.0, 1.0);
	vec3 col = mix(brook_light * 0.75, brook_deep, floor(tone * 3.0 + 0.5) / 3.0);
	// Glints sliding downstream: short bright specks on the moved water, more in the fast middle.
	float g1 = brook_hash(ivec2(floor((p - o1) / vec2(3.0, 2.0))), 5);
	float g2 = brook_hash(ivec2(floor((p - o2) / vec2(3.0, 2.0))), 6);
	float spark = mix(step(0.955, g1), step(0.955, g2), wgt) * (0.4 + 0.6 * depth);
	col = mix(col, mix(brook_light * 1.25, vec3(0.95, 0.97, 1.0), 0.4 * (1.0 - night)), spark);
	// Rain pocks the water: specks that blink on and off.
	float pock = brook_hash(ivec2(floor(p * 2.0)) + ivec2(int(TIME * 6.0) * 7, 0), 9);
	col = mix(col, brook_light * 1.3, step(1.0 - 0.05 * rain, pock));
	// Foam along the banks, broken, riding the current.
	float f1 = brook_hash(ivec2(floor((p - o1) / 4.0)), 7);
	float f2 = brook_hash(ivec2(floor((p - o2) / 4.0)), 8);
	float froth = mix(f1, f2, wgt);
	float edge = smoothstep(w - 2.5, w - 0.5, dist);
	col = mix(col, brook_foam, step(0.35, froth) * edge);
	// At night the stars lie still on it, twinkling.
	float star = brook_hash(ivec2(floor(p / 2.0)), 13);
	col = mix(col, vec3(0.9, 0.95, 1.0), step(0.985, star) * night * (0.5 + 0.5 * sin(TIME * 3.0 + star * 90.0)));
	return mix(c, col, bank);
}

void vertex() {
	world = VERTEX + origin;
}

void fragment() {
	vec2 uv = world / tile_px;
	vec3 a = mix(mean_a, texture(tile_a, uv).rgb, detail);
	vec3 b = mix(mean_b, texture(tile_b, uv).rgb, detail);
	float m = texture(patch, world / PATCH_PX + vec2(0.11, 0.53)).r * 0.65
		+ texture(patch, world.yx / PATCH_FINE_PX + vec2(0.7, 0.2)).r * 0.35;
	m += (dot(a, vec3(1.0 / 3.0)) - dot(mean_a, vec3(1.0 / 3.0))) * RAGGED;
	float t = smoothstep(PATCH_AT, PATCH_AT + PATCH_EDGE, m);
	float rim = 1.0 - clamp(abs(m - PATCH_AT) / RIM, 0.0, 1.0);
	vec3 c = mix(a, b, t) * (1.0 - RIM_DARK * rim);
	float shade = texture(blotch, world / BLOTCH_PX + vec2(0.31, 0.17)).r;
	c *= mix(0.78, 1.12, shade);
	float grain = dot(a, vec3(1.0 / 3.0)) - dot(mean_a, vec3(1.0 / 3.0));
	if (has_splats && !has_cells) {
		c = stained(c, grain);
	}
	if (has_cells) {
		vec2 cuv = world / FIELD_PX;
		vec4 k = texture(cells, cuv);
		vec2 k2 = texture(cells2, cuv).rg;
		float n = (texture(patch, world / 97.0 + vec2(0.37, 0.71)).r - 0.5) * EDGE_NOISE;
		float road = smoothstep(0.42, 0.58, k2.r + n);
		c = mix(c, b * 1.08, road * 0.55);
		float mire = smoothstep(0.4, 0.6, k.b + n);
		c = mix(c, c * vec3(0.55, 0.68, 0.45), mire * 0.75);
		float tame = smoothstep(0.36, 0.64, (1.0 - k.a) + n * 0.7);
		if (tame > 0.0) {
			// Grass: short upright streaks of the soft map on the art's own pixel grid, in a few steps of green, lighter
			// and darker in long patches; the tile's own cracks show through only faintly.
			vec2 wp = (floor(world * 2.0) + 0.5) / 2.0;
			// The wind combs the grass: the blades lean in waves that roll across the meadow.
			wp.x += wind * 2.0 * sin(TIME * 2.4 - wp.x * 0.03 + wp.y * 0.05);
			// Each column of blades starts at its own height, or the map's repeat shows as bands across the meadow.
			float lift = texture(blotch, vec2(wp.x / 53.0, wp.y / 811.0)).r * 4.0;
			float blades = texture(patch, vec2(wp.x / 9.0, wp.y / 31.0 + lift) + vec2(0.13, 0.41)).r * 0.55
				+ texture(patch, vec2(wp.x / 4.0 + lift * 0.37, wp.y / 13.0 + lift * 1.7) + vec2(0.57, 0.22)).r * 0.45;
			float tone = clamp(0.5 + (blades - 0.5) * 2.2 + (m - 0.5) * 1.1 + grain * 0.8, 0.0, 1.0);
			vec3 grass = mix(MEADOW_DARK, MEADOW_LIGHT, floor(tone * 5.0 + 0.5) / 5.0);
			c = mix(c, grass, tame * (0.94 - 0.55 * road));
		}
		// The stains lie on the road and the mire, under the dark's shade, the water and the rock.
		if (has_splats) {
			c = stained(c, grain);
		}
		c *= 1.0 - 0.38 * smoothstep(0.25, 0.75, k2.g);
		float water = smoothstep(0.46, 0.54, k.g + n);
		float ripple = texture(patch, world / 211.0 + vec2(TIME * 0.01, 0.0)).r;
		c = mix(c, mix(WATER, POND, tame) + vec3(0.03, 0.05, 0.07) * ripple * (1.0 + tame), water);
		float shore = water * (1.0 - smoothstep(0.56, 0.7, k.g + n));
		c = mix(c, SHORE, shore * tame * 0.45);
		// Ponds lap at their shores (a pale line that comes and goes) and hold the stars at night.
		float lap = texture(patch, world / 13.0 + vec2(TIME * 0.05, TIME * 0.03)).r;
		c = mix(c, brook_foam * 0.8, shore * step(0.55, lap + 0.25 * sin(TIME * 1.3 + world.x * 0.05)) * 0.6);
		float pstar = brook_hash(ivec2(floor(world / 2.0)), 17);
		c = mix(c, vec3(0.88, 0.93, 1.0), water * (1.0 - shore) * step(0.99, pstar) * night * (0.5 + 0.5 * sin(TIME * 2.6 + pstar * 70.0)));
		if (brook_on) {
			vec2 bp = (floor(world * 2.0) + 0.5) / 2.0;
			float bank = (1.0 - 0.55 * road) * (1.0 - smoothstep(0.4, 0.5, k.r + n)) * (1.0 - water);
			// Under the dark's shade like the ground it runs over.
			float dk = 1.0 - 0.38 * smoothstep(0.25, 0.75, k2.g);
			c = brook(c / dk, bp, bank) * dk;
		}
		// Rock stands FACE_PX high: its top is the footprint lifted north, its south side a darker face with
		// vertical grain, and it throws a shadow south on the ground. (Walls block on the footprint.)
		float top = rock_at(world + vec2(0.0, FACE_PX));
		float face = max(rock_at(world), rock_at(world + vec2(0.0, FACE_PX * 0.5))) * (1.0 - top);
		float thrown = rock_at(world - vec2(0.0, SHADOW_PX)) * (1.0 - max(top, face));
		c *= 1.0 - 0.32 * thrown;
		float lip = top * (1.0 - rock_at(world + vec2(0.0, FACE_PX - LIP_PX)));
		vec3 rc = mix(ROCK_DARK, ROCK_LIGHT, clamp(dot(a, vec3(1.0 / 3.0)) * 1.4, 0.0, 1.0));
		rc = mix(rc, ROCK_LIGHT * 1.35, lip * 0.8);
		float grain = texture(tile_a, vec2(world.x / 37.0, world.y / 420.0)).r;
		vec3 fc = mix(ROCK_DARK * 0.7, ROCK_LIGHT * 0.62, grain);
		c = mix(c, fc, face);
		c = mix(c, rc, top);
	}
	// Past the edge the cliff tops run on into the dark: no void, no line.
	float far = outside(world) + 90.0;
	if (far > 0.0) {
		// Broken rock: boulders' tops lighter, the clefts between them dark, then fog into the dark.
		float clefts = texture(patch, world / 61.0 + vec2(0.47, 0.13)).r + texture(patch, world.yx / 23.0 + vec2(0.9, 0.3)).r * 0.5;
		c *= mix(1.0, mix(0.55, 1.15, smoothstep(0.55, 0.95, clefts)), smoothstep(0.0, 120.0, far));
		float fog = smoothstep(BEYOND_FADE_FROM, BEYOND_FADE_TO, far + (m - 0.5) * 160.0);
		c = mix(c, BEYOND_DARK, fog);
	}
	COLOR = vec4(c, 1.0);
}
