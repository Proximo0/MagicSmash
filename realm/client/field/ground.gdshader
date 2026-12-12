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
// The terrain (field_ground.gd set_cells): `cells` r rock, g deep water, b mire; `cells2` r road, g the dark. One
// texel a 32 px cell, read smoothed so a wall's edge is a ragged curve, not a square.
uniform bool has_cells = false;
uniform sampler2D cells : filter_linear, repeat_disable;
uniform sampler2D cells2 : filter_linear, repeat_disable;
const float FIELD_PX = 16384.0;
// A wall's edge wanders this much (in the smoothed 0..1 value) with the fine patch map; its rim, its lit top lip.
const float EDGE_NOISE = 0.32;
const float LIP_PX = 6.0;
const float FACE_PX = 18.0;
const float SHADOW_PX = 12.0;
const vec3 ROCK_DARK = vec3(0.10, 0.09, 0.11);
const vec3 ROCK_LIGHT = vec3(0.30, 0.28, 0.31);
const vec3 WATER = vec3(0.05, 0.09, 0.14);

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

// Rock (the `cells` red channel) at a field px point, its edge ragged by the fine patch map there.
float rock_at(vec2 p) {
	float n = (texture(patch, p / 97.0 + vec2(0.37, 0.71)).r - 0.5) * EDGE_NOISE;
	return smoothstep(0.46, 0.54, texture(cells, p / FIELD_PX).r + n);
}

void vertex() {
	world = VERTEX;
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
	if (has_cells) {
		vec2 cuv = world / FIELD_PX;
		vec4 k = texture(cells, cuv);
		vec2 k2 = texture(cells2, cuv).rg;
		float n = (texture(patch, world / 97.0 + vec2(0.37, 0.71)).r - 0.5) * EDGE_NOISE;
		float road = smoothstep(0.42, 0.58, k2.r + n);
		c = mix(c, b * 1.08, road * 0.55);
		float mire = smoothstep(0.4, 0.6, k.b + n);
		c = mix(c, c * vec3(0.55, 0.68, 0.45), mire * 0.75);
		c *= 1.0 - 0.38 * smoothstep(0.25, 0.75, k2.g);
		float water = smoothstep(0.46, 0.54, k.g + n);
		float ripple = texture(patch, world / 211.0 + vec2(TIME * 0.01, 0.0)).r;
		c = mix(c, WATER + vec3(0.03, 0.05, 0.07) * ripple, water);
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
	COLOR = vec4(c, 1.0);
}
