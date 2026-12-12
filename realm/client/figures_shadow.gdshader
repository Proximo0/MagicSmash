// The blob under every figure (realm_batch.gd draws it from the same MultiMesh as the figures, one layer lower).
// Same instance data as figures.gdshader: custom.xy the offset back to the previous tick's spot, custom.z
// kind + STATE_STEP * state, custom.w bob + BOB_STEP * age, COLOR the tint. A floating kind casts a full shadow;
// a figure on the ground a smaller, fainter contact shadow so it stands on the field. An elite (gold tint) or a
// champion (violet tint, godot/src/draw.rs ELITE and CHAMP) stands in a glowing ring of its colour instead, so the
// dangerous ones read in a crowd. The blob sits on the un-lifted feet, glides with `blend`, and shrinks to nothing as
// a ghost sinks.
shader_type canvas_item;

const int MAX_FRAMES = 256;
const float STATE_STEP = 64.0;
const float BOB_STEP = 32.0;
// The ghost's die strip length in ticks (figures.gdshader STRIP_TICKS.z).
const float DIE_TICKS = 12.0;
// The shadow's size in field px at a figure scale of 1, and its darkest alpha.
const vec2 SHADOW_PX = vec2(20.0, 9.0);
const float SHADOW_ALPHA = 0.6;
// A grounded figure's contact shadow: its strength and size against a floating one's.
const float CONTACT = 0.55;
const float CONTACT_SIZE = 0.8;
// The rank rings: size against the shadow, and their alpha.
const float RING_SIZE = 1.9;
const float RING_ALPHA = 0.55;

uniform float blend = 1.0;
// Same table as figures.gdshader `info` (x frames, y scale, z fps, w hover); only y and w are read.
uniform vec4 info[MAX_FRAMES];

varying float strength;
// 0 a shadow, 1 an elite's ring, 2 a champion's.
varying float rank;

void vertex() {
	float zc = INSTANCE_CUSTOM.z + 0.5;
	float state = floor(zc / STATE_STEP);
	int e = clamp(int(zc - state * STATE_STEP), 0, MAX_FRAMES - 1);
	float age = floor((INSTANCE_CUSTOM.w + 0.5) / BOB_STEP);
	float lift = info[e].w;
	float k = lift > 0.0 ? 1.0 : CONTACT;
	if (state > 2.5) {
		k *= 1.0 - clamp((age + blend) / DIE_TICKS, 0.0, 1.0);
	}
	strength = k;
	vec3 t = COLOR.rgb;
	rank = (t.r > 0.97 && abs(t.g - 0.82) < 0.02 && t.b < 0.35) ? 1.0 : ((abs(t.g - 0.45) < 0.02 && t.b > 0.97) ? 2.0 : 0.0);
	// A little bigger for a bigger figure; UV runs 0..1 over the quad, so the ellipse is centred on the feet.
	float size = (0.75 + 0.5 * clamp(info[e].y, 0.0, 1.0)) * (lift > 0.0 ? 1.0 : CONTACT_SIZE) * (rank > 0.5 ? RING_SIZE : 1.0);
	VERTEX = (UV - vec2(0.5)) * SHADOW_PX * size * max(k, 0.001) + INSTANCE_CUSTOM.xy * (1.0 - blend);
}

void fragment() {
	float d = length((UV - vec2(0.5)) * 2.0);
	if (rank > 0.5) {
		// A soft ring with a faint fill: gold for an elite, violet for a champion.
		vec3 c = rank > 1.5 ? vec3(0.8, 0.35, 1.0) : vec3(1.0, 0.75, 0.25);
		float ring = smoothstep(0.55, 0.78, d) * (1.0 - smoothstep(0.82, 1.0, d));
		COLOR = vec4(c, RING_ALPHA * min(strength / CONTACT, 1.0) * (ring + 0.18 * (1.0 - smoothstep(0.0, 0.8, d))));
	} else {
		COLOR = vec4(0.0, 0.0, 0.0, SHADOW_ALPHA * strength * (1.0 - smoothstep(0.55, 1.0, d)));
	}
}
