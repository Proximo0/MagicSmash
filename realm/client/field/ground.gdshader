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
