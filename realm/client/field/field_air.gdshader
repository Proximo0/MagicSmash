// The field's air: drifting mist, motes (dust, fireflies, spores, snow, sparks, ash), the tide's red and a soft
// vignette, one full-screen quad over the world and under the HUD. Worked on the game's 480 x 270 pixel grid so it
// stays pixel art; the mist and motes are tied to world positions, so they stay put as the camera moves.
shader_type canvas_item;

uniform vec2 view_pos;
uniform vec2 view_size = vec2(480.0, 270.0);
uniform vec4 mist_col : source_color = vec4(0.7, 0.7, 0.75, 0.3);
uniform float mist = 0.3;
uniform float mist_scale = 160.0;
uniform vec4 mote_col : source_color = vec4(1.0);
uniform float motes = 0.05;
uniform vec2 drift = vec2(10.0, 0.0);
uniform float twinkle = 0.0;
uniform float tide = 0.0;
uniform float vignette = 0.35;
uniform float t = 0.0;

float air_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float air_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(air_hash(i), air_hash(i + vec2(1.0, 0.0)), f.x),
		mix(air_hash(i + vec2(0.0, 1.0)), air_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float air_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 3; k++) {
		v += a * air_noise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 grid = vec2(480.0, 270.0);
	vec2 gp = (floor(SCREEN_UV * grid) + 0.5) / grid;
	vec2 w = view_pos + gp * view_size;
	// Mist: two layers of noise sliding past each other.
	float m = air_fbm(w / mist_scale + vec2(t * 0.04, t * 0.015));
	m = 0.6 * m + 0.4 * air_fbm(w / (mist_scale * 0.6) - vec2(t * 0.025, -t * 0.03));
	float am = smoothstep(0.42, 0.8, m) * mist * mist_col.a;
	vec3 pm = mist_col.rgb * am;
	float a = am;
	// Motes: at most one in each 24 px cell of the drifting world, one game pixel big.
	vec2 mp = w - drift * t;
	vec2 cell = floor(mp / 24.0);
	if (air_hash(cell) < motes) {
		vec2 at = cell * 24.0 + 2.0 + vec2(air_hash(cell + 3.1), air_hash(cell + 7.7)) * 20.0;
		at += vec2(sin(t * 0.9 + air_hash(cell + 1.3) * 6.28), cos(t * 0.7 + air_hash(cell + 5.9) * 6.28)) * 3.0;
		vec2 zoom = view_size / grid;
		vec2 d = abs(mp - at) / zoom;
		if (max(d.x, d.y) < 0.5) {
			float ao = mote_col.a * mix(1.0, 0.5 + 0.5 * sin(t * 3.0 + air_hash(cell + 9.2) * 40.0), twinkle);
			pm = mix(pm, mote_col.rgb, ao);
			a = mix(a, 1.0, ao);
		}
	}
	// The tide reddens the air.
	float at_ = 0.14 * tide;
	pm = pm * (1.0 - at_) + vec3(0.45, 0.02, 0.04) * at_;
	a = a * (1.0 - at_) + at_;
	// A soft dark rim.
	vec2 c = (SCREEN_UV - 0.5) * vec2(1.0, 0.75);
	float av = smoothstep(0.32, 0.62, length(c)) * (vignette + 0.15 * tide);
	pm *= 1.0 - av;
	a = a * (1.0 - av) + av;
	COLOR = vec4(pm / max(a, 0.0001), a);
}
