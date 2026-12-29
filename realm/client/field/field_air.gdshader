// The field's air: drifting mist, motes (dust, fireflies, spores, snow, sparks, ash), rain, lightning, the tide's red, the Blood
// Moon's crimson and a soft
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
// The Blood Moon (rules 6, omens): 0 none, 1 risen (eased in and out by FieldAir).
uniform float moon = 0.0;
uniform float vignette = 0.35;
// Rain (28 Dec 2026): the share of the screen's slanted columns that carry falling streaks (0 none), their colour.
uniform float rain = 0.0;
uniform vec4 rain_col : source_color = vec4(0.66, 0.74, 0.86, 0.55);
// A lightning flash over the whole screen, 0..1 (FieldAir drives it), and its colour.
uniform float flash = 0.0;
uniform vec4 flash_col : source_color = vec4(0.82, 0.88, 1.0, 1.0);
uniform float t = 0.0;
// The hour and the weather (field_sky.gd, 28 Dec 2026): how dark (0 day .. 1 night), dawn's and dusk's glow and its
// colour; the lit pools that night opens round heroes, fires, waystones and spells (x, y world px, radius, strength);
// fog banks, wind, falling snow or ash and its colour, fireflies at night (share of 40 px cells).
uniform float sky_dark = 0.0;
uniform float sky_warm = 0.0;
uniform vec4 sky_warm_col : source_color = vec4(1.0, 0.5, 0.25, 1.0);
uniform vec4 sky_lights[24];
uniform int sky_light_n = 0;
uniform float fog = 0.0;
uniform float wind = 0.0;
uniform float flakes = 0.0;
uniform vec4 flake_col : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float fireflies = 0.0;
// THE WORLD'S EDGE: the bigger flakes are embers, glowing orange.
uniform float embers = 0.0;
const vec3 NIGHT_COL = vec3(0.015, 0.025, 0.075);
const float NIGHT_A = 0.54;
const vec3 FIRE_WARM = vec3(1.0, 0.62, 0.3);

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

// Rain on the game's pixel grid: one-pixel columns slanting down to the left, every fourth pixel along; a share
// `rain` of them carry streaks that fall at their own pace, a little apart.
float air_rain(vec2 px) {
	float u = px.x + px.y * 0.3;
	if (fract(u / 4.0) > 0.25) {
		return 0.0;
	}
	float col = floor(u / 4.0);
	float h = air_hash(vec2(col, 7.3));
	if (h > rain) {
		return 0.0;
	}
	float speed = 260.0 + 140.0 * air_hash(vec2(col, 1.9));
	float period = 70.0 + 90.0 * air_hash(vec2(col, 4.4));
	float len = 9.0 + 8.0 * air_hash(vec2(col, 8.8));
	float d = mod(t * speed + h * 997.0 - px.y, period);
	return d < len ? (1.0 - d / len) : 0.0;
}

// A drifting layer of one-pixel things tied to the world: is one on this pixel (`w` world px, `zoom` world px a game
// px)? `cell` its cells' size (world px), `share` the cells holding one, `vel` its drift (world px a second), `salt` the
// layer. Returns the thing's own hash (0 none) so a caller can vary its look.
float air_bit(vec2 w, vec2 zoom, float cell, float share, vec2 vel, float sway, float salt, vec2 size) {
	vec2 mp = w - vel * t;
	vec2 c = floor(mp / cell);
	float h = air_hash(c + salt);
	if (h >= share) {
		return 0.0;
	}
	vec2 at = c * cell + 2.0 + vec2(air_hash(c + 3.1 + salt), air_hash(c + 7.7 + salt)) * (cell - 4.0);
	at += vec2(sin(t * 1.7 + h * 40.0), cos(t * 1.3 + h * 23.0)) * sway;
	vec2 d = abs(mp - at) / zoom;
	return (d.x < size.x && d.y < size.y) ? 0.05 + h / max(share, 0.0001) * 0.95 : 0.0;
}

void fragment() {
	vec2 grid = vec2(480.0, 270.0);
	vec2 gp = (floor(SCREEN_UV * grid) + 0.5) / grid;
	vec2 w = view_pos + gp * view_size;
	// Mist: two layers of noise sliding past each other.
	float m = air_fbm(w / mist_scale + vec2(t * 0.04, t * 0.015));
	m = 0.6 * m + 0.4 * air_fbm(w / (mist_scale * 0.6) - vec2(t * 0.025, -t * 0.03));
	float am = smoothstep(0.42 - 0.14 * fog, 0.8, m) * min(mist * mist_col.a + fog * 0.5, 0.75);
	vec3 pm = mix(mist_col.rgb, vec3(0.62, 0.66, 0.7), fog * 0.6) * am;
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
			pm = mix(pm, mix(mote_col.rgb, vec3(0.95, 0.12, 0.1), moon), ao);
			a = mix(a, 1.0, ao);
		}
	}
	vec2 zoom = view_size / grid;
	// Wind: leaves tumbling past and pale streaks of moving air.
	if (wind > 0.05) {
		float leaf = air_bit(w, zoom, 30.0, 0.1 * wind, vec2(120.0, 18.0) * wind, 6.0, 51.0, fract(t * 2.0 + w.y) < 0.5 ? vec2(1.0, 0.5) : vec2(0.5, 1.0));
		if (leaf > 0.0) {
			vec3 lc = mix(vec3(0.55, 0.36, 0.14), vec3(0.75, 0.6, 0.22), leaf);
			pm = mix(pm, lc, 0.95);
			a = mix(a, 1.0, 0.95);
		}
		float streak = air_bit(w, zoom, 60.0, 0.12 * wind, vec2(260.0, 30.0) * wind, 0.0, 77.0, vec2(6.0, 0.5));
		pm = mix(pm, vec3(0.85, 0.88, 0.9), step(0.001, streak) * 0.22 * wind);
		a = mix(a, 1.0, step(0.001, streak) * 0.22 * wind);
	}
	// Snow or ash falling thick, slanting with the wind.
	if (flakes > 0.02) {
		float fl = air_bit(w, zoom, 13.0, 0.5 * flakes, vec2(30.0 + 70.0 * wind, 45.0), 4.0, 91.0, vec2(0.5, 0.5));
		float big = air_bit(w, zoom, 29.0, 0.35 * flakes, vec2(25.0 + 60.0 * wind, 60.0), 5.0, 93.0, vec2(1.0, 1.0));
		float af2 = max(step(0.001, fl) * 0.8, step(0.001, big) * 0.9) * flake_col.a;
		vec3 fcol2 = mix(flake_col.rgb, vec3(1.0, 0.52, 0.16) * (0.8 + 0.4 * sin(t * 5.0 + w.x)), step(0.001, big) * embers);
		pm = mix(pm, fcol2, af2);
		a = mix(a, 1.0, af2);
	}
	// Rain splashes on the ground: little rings that open and fade, everywhere it rains.
	if (rain > 0.01) {
		vec2 sc = floor(w / 18.0);
		float hs = air_hash(sc + 41.0);
		if (hs < rain * 1.6) {
			float ph = fract(t / (0.7 + 0.5 * air_hash(sc + 2.0)) + hs * 7.0);
			vec2 cen = sc * 18.0 + 3.0 + vec2(air_hash(sc + 5.0), air_hash(sc + 9.0)) * 12.0;
			float r = ph * 3.2;
			float dd = length((w - cen) / zoom * vec2(1.0, 1.6));
			float ring = (abs(dd - r) < 0.55 && ph < 0.55) ? (1.0 - ph / 0.55) * 0.95 : 0.0;
			pm = mix(pm, vec3(0.86, 0.9, 0.98), ring);
			a = mix(a, 1.0, ring);
		}
	}
	// Rain, over the mist and motes.
	float ar = air_rain(floor(SCREEN_UV * grid)) * rain_col.a;
	pm = mix(pm, rain_col.rgb, ar);
	a = mix(a, 1.0, ar);
	// The tide reddens the air.
	float at_ = 0.14 * tide;
	pm = pm * (1.0 - at_) + vec3(0.45, 0.02, 0.04) * at_;
	a = a * (1.0 - at_) + at_;
	// The Blood Moon: a crimson sky that breathes slowly.
	float mo = moon * (0.2 + 0.04 * sin(t * 0.7));
	pm = pm * (1.0 - mo) + vec3(0.5, 0.0, 0.03) * mo;
	a = a * (1.0 - mo) + mo;
	// Dawn's rose-gold and dusk's ember over everything.
	float aw = 0.2 * sky_warm;
	pm = pm * (1.0 - aw) + sky_warm_col.rgb * aw;
	a = a * (1.0 - aw) + aw;
	// Night: a deep blue dark, opened in warm pools round every light (the heroes' lamps, fires, waystones, spells).
	if (sky_dark > 0.001) {
		float lit = 0.0;
		for (int i = 0; i < 24; i++) {
			if (i >= sky_light_n) {
				break;
			}
			vec4 L = sky_lights[i];
			lit = max(lit, L.w * (1.0 - smoothstep(L.z * 0.3, L.z, distance(w, L.xy))));
		}
		// Stepped, so the pool's edge is pixel art and not a smooth gradient.
		lit = floor(lit * 4.0 + 0.5) / 4.0;
		float an = sky_dark * NIGHT_A * (1.0 - 0.9 * lit);
		pm = pm * (1.0 - an) + NIGHT_COL * an;
		a = a * (1.0 - an) + an;
		float ag = sky_dark * lit * 0.1;
		pm = pm * (1.0 - ag) + FIRE_WARM * ag;
		a = a * (1.0 - ag) + ag;
		// Fireflies over the dark: a bright speck with a soft halo, blinking slowly as it wanders.
		if (fireflies > 0.0) {
			vec2 fp = w - vec2(3.0, -2.0) * t;
			vec2 fc = floor(fp / 40.0);
			float fh = air_hash(fc + 61.0);
			if (fh < fireflies * sky_dark) {
				vec2 fat = fc * 40.0 + 6.0 + vec2(air_hash(fc + 1.7), air_hash(fc + 8.3)) * 28.0;
				fat += vec2(sin(t * 0.8 + fh * 31.0), cos(t * 0.6 + fh * 17.0)) * 9.0;
				float fd = length((fp - fat) / zoom);
				float blink = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(t * 1.6 + fh * 50.0));
				float core = (fd < 0.75 ? 1.0 : 0.0) * blink;
				float halo = (1.0 - smoothstep(0.5, 3.5, fd)) * 0.45 * blink;
				vec3 fcol = vec3(0.85, 1.0, 0.45);
				float af3 = max(core, halo);
				pm = mix(pm, fcol, af3);
				a = mix(a, 1.0, af3);
			}
		}
	}
	// A soft dark rim, blood red under the moon.
	vec2 c = (SCREEN_UV - 0.5) * vec2(1.0, 0.75);
	float av = smoothstep(0.32, 0.62, length(c)) * (vignette + 0.15 * tide + 0.2 * moon + 0.2 * sky_dark);
	pm = pm * (1.0 - av) + vec3(0.22, 0.0, 0.02) * av * moon;
	a = a * (1.0 - av) + av;
	// Lightning: the whole sky goes pale for a breath, the dark rim with it.
	float af = 0.42 * flash;
	pm = pm * (1.0 - af) + flash_col.rgb * af;
	a = a * (1.0 - af) + af;
	COLOR = vec4(pm / max(a, 0.0001), a);
}
