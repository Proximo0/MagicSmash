shader_type canvas_item;
// The title's night sky, on a grid of 2 px cells: stars, the moon behind slow banks of cloud, a dull red low in
// the east and west where the horde's dark comes up, and the breath of the village's fire on the sky above it.

uniform vec2 canvas = vec2(960.0, 540.0);
uniform float t = 0.0;
// The view's drift in canvas px: the sky follows it hardly at all.
uniform float pan = 0.0;
uniform vec2 moon_at = vec2(776.0, 96.0);
uniform float moon_r = 27.0;
// Canvas y of the far hills' line (the sky's foot), and the fires' flicker.
uniform float horizon = 215.0;
uniform float fire_k = 1.0;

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

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + 17.0;
		a *= 0.5;
	}
	return s / 0.9375;
}

void fragment() {
	vec2 p = floor(UV * canvas * 0.5) * 2.0 + 1.0;
	float y = clamp(p.y / horizon, 0.0, 1.3);
	float side = smoothstep(0.15, 1.0, abs(p.x / canvas.x - 0.5) * 2.0);
	vec3 col = mix(vec3(0.016, 0.02, 0.045), vec3(0.075, 0.09, 0.185), smoothstep(0.0, 1.0, y));
	col += vec3(0.13, 0.03, 0.035) * smoothstep(0.55, 1.05, y) * (0.35 + 0.65 * side);
	float over = exp(-pow((p.x - canvas.x * 0.5 + pan * 0.9) / 230.0, 2.0));
	col += vec3(0.2, 0.085, 0.03) * over * smoothstep(0.45, 1.1, y) * (0.55 + 0.45 * fire_k);
	// stars, each with its own slow wink; none low in the haze
	float h = hash21(p * 0.5 + 3.0);
	float star = step(0.9962, h);
	float wink = 0.55 + 0.45 * sin(t * (1.0 + fract(h * 91.7) * 3.0) + h * 400.0);
	// the moon: a pale disc with its seas, and the light round it
	vec2 m = moon_at - vec2(pan * 0.04, 0.0);
	float dm = length(p - m);
	float disc = step(dm, moon_r);
	float sea = step(0.57, vnoise((p - m) * 0.085 + 5.0));
	col += vec3(0.085, 0.1, 0.15) * exp(-max(dm - moon_r, 0.0) / (moon_r * 2.4));
	col += vec3(0.8, 0.85, 1.0) * star * wink * (1.0 - smoothstep(0.75, 1.05, y)) * (1.0 - disc);
	col = mix(col, mix(vec3(0.86, 0.88, 0.8), vec3(0.7, 0.74, 0.72), sea), disc);
	// cloud: wide flat banks drifting east, heavier toward the top corners, their edges lit where the moon is near
	vec2 q = vec2(p.x * 0.0042 - t * 0.0065 + pan * 0.0004, p.y * 0.0135);
	float n = fbm(q) + 0.12 * side * (1.0 - y * 0.6) - 0.07 * exp(-dm / 90.0);
	float dens = floor(smoothstep(0.46, 0.66, n) * 3.0 + 0.5) / 3.0;
	// a bank's thin edge takes the moon's light; its heart stays dark
	float edge = 1.0 - smoothstep(0.46, 0.6, n);
	vec3 cloud = vec3(0.028, 0.032, 0.06) + vec3(0.05, 0.058, 0.09) * edge + vec3(0.26, 0.29, 0.38) * exp(-dm / 130.0) * (0.25 + 0.75 * edge);
	col = mix(col, cloud, dens * (0.94 - 0.5 * disc));
	// a few flat steps of tone, dithered on the cells: pixel art, not a gradient
	float bx = mod(floor(p.x * 0.5), 2.0);
	float by = mod(floor(p.y * 0.5), 2.0);
	col = floor(col * 48.0 + (bx * 2.0 + by * 3.0 - bx * by * 4.0) / 4.0) / 48.0;
	COLOR = vec4(col, 1.0);
}
