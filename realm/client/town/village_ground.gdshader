shader_type canvas_item;
// The village's ground: the baked picture (tools/town/bake.py), with the river made to run. The water's ripples,
// glints and the lap at its banks are drawn on the ground's own texel grid (2 texels a world px), so they stay
// pixel art. village_mask: R how deep the water is (0 = land), G and B the way it runs.

uniform sampler2D ground : filter_nearest, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
// World px of the baked rectangle's corner and its size; world px at the screen's top left; world px per canvas px.
uniform vec2 origin = vec2(1440.0, 1664.0);
uniform vec2 size = vec2(1296.0, 976.0);
uniform vec2 view_pos = vec2(0.0);
uniform float inv_zoom = 0.5;
uniform float t = 0.0;

varying vec2 world;

void vertex() {
	world = view_pos + VERTEX * inv_zoom;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = (world - origin) / size;
	vec3 col = vec3(0.1, 0.12, 0.1);
	vec3 m = vec3(0.0, 0.5, 0.5);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		col = texture(ground, uv).rgb;
		m = texture(mask, uv).rgb;
	}
	if (m.r > 0.03) {
		vec2 wp = floor(world * 2.0) * 0.5;
		vec2 flow = (m.gb - 0.502) * 2.0;
		vec2 q = wp - flow * t * 9.0;
		// long ripples lying across the screen, drifting with the stream; a second, slower set under them
		float r1 = vnoise(vec2(q.x * 0.09, q.y * 0.5));
		float r2 = vnoise(vec2(q.x * 0.04 + 31.0, q.y * 0.23) + vec2(t * 0.11, 0.0));
		float r = r1 * 0.62 + r2 * 0.38;
		float deep = smoothstep(0.1, 0.6, m.r);
		col *= 1.0 - 0.16 * step(r, 0.34) * deep;
		col += vec3(0.05, 0.075, 0.1) * step(0.66, r) * deep;
		// moon glints: single bright texels that wink along the ripples' crests
		float g = hash21(floor(q * 2.0) + floor(t * 3.0 + r1 * 4.0));
		col += vec3(0.3, 0.38, 0.46) * step(0.985, g) * step(0.6, r) * deep;
		// the water laps at its edge
		float lap = 0.12 + 0.05 * sin(t * 1.4 + wp.x * 0.21 + wp.y * 0.13);
		col = mix(col, vec3(0.3, 0.42, 0.47), 0.45 * step(m.r, lap) * step(lap - 0.07, m.r));
	}
	COLOR = vec4(col, 1.0);
}
