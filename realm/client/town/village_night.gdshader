shader_type canvas_item;
render_mode blend_mul;
// Night over the village: the picture under this sheet is multiplied by the light that falls on it. The light of
// the still scene is baked (village_light: R firelight, G lamps, B lit windows, A the moon and its shadows); the
// fires' flicker, the lamps' small waver and a faint light she carries herself are added here.
// The four colours are tools/town/preview.py's: change both together.

uniform sampler2D light : filter_linear, repeat_disable;
uniform vec2 origin = vec2(1440.0, 1664.0);
uniform vec2 size = vec2(1296.0, 976.0);
uniform vec2 view_pos = vec2(0.0);
uniform float inv_zoom = 0.5;
uniform vec3 moon = vec3(0.42, 0.5, 0.76);
uniform vec3 fire = vec3(1.0, 0.72, 0.42);
uniform vec3 lamp = vec3(1.0, 0.82, 0.54);
uniform vec3 pane = vec3(1.0, 0.78, 0.48);
uniform float fire_k = 1.0;
uniform float lamp_k = 1.0;
// Her own place in world px, and the canvas' size for the dark at its corners.
uniform vec2 me = vec2(-9999.0);
uniform vec2 canvas = vec2(960.0, 540.0);
// The shared clock (field_sky.gd, 28 Dec 2026): 0 at night (the baked light alone) .. 1 by day (the picture as
// painted), and dawn's or dusk's glow with its colour.
uniform float daylight = 0.0;
uniform float warm = 0.0;
uniform vec3 warm_col = vec3(1.0, 0.5, 0.25);

varying vec2 world;
varying vec2 at;

void vertex() {
	world = view_pos + VERTEX * inv_zoom;
	at = VERTEX / canvas;
}

void fragment() {
	vec2 uv = (world - origin) / size;
	vec4 l = vec4(0.0, 0.0, 0.0, 0.45);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		l = texture(light, uv);
	}
	vec3 c = moon * l.a + fire * l.r * fire_k + lamp * l.g * lamp_k + pane * l.b;
	vec2 d = (world - me) * vec2(1.0, 1.7) + vec2(0.0, 20.0);
	c += vec3(0.17, 0.16, 0.14) * clamp(1.0 - length(d) / 54.0, 0.0, 1.0);
	// By day the sun lights everything; the fires and windows still add a little warmth where they are.
	vec3 sun = mix(vec3(1.0, 0.98, 0.94), warm_col, warm * 0.35) + (fire * l.r * fire_k + pane * l.b) * 0.08;
	c = mix(c, sun, daylight);
	vec2 v = (at - 0.5) * vec2(1.0, 0.9);
	c *= 1.0 - (0.34 - 0.2 * daylight) * smoothstep(0.34, 0.78, length(v));
	COLOR = vec4(min(c, vec3(1.0)), 1.0);
}
