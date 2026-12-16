// The blob under every figure (realm_batch.gd and hero_batch.gd draw it from the same MultiMesh as the figures, one
// layer lower). Same instance data as figures.gdshader: custom.xy the offset back to the previous tick's spot, custom.z
// kind + STATE_STEP * state, custom.w bob + BOB_STEP * age. A floating kind casts a full shadow; a figure on the
// ground a smaller, fainter contact shadow so it stands on the field. No rings or marks: an elite or a champion is
// told by its size and colour, a hero by her look. The blob sits on the un-lifted feet, glides with `blend`, and
// shrinks to nothing as a ghost sinks.
shader_type canvas_item;

const int MAX_FRAMES = 320;
const float STATE_STEP = 128.0;
const float BOB_STEP = 32.0;
// The ghost's die strip length in ticks (figures.gdshader STRIP_TICKS.z).
const float DIE_TICKS = 12.0;
// The shadow's size in field px at a figure scale of 1, and its darkest alpha.
const vec2 SHADOW_PX = vec2(20.0, 9.0);
const float SHADOW_ALPHA = 0.6;
// A grounded figure's contact shadow: its strength and size against a floating one's.
const float CONTACT = 0.55;
const float CONTACT_SIZE = 0.8;

uniform float blend = 1.0;
// Same table as figures.gdshader `info` (x frames, y scale, z fps, w hover); only y and w are read.
uniform vec4 info[MAX_FRAMES];
// 1: a figure in its die state is a ghost whose shadow shrinks away (the monsters); 0 in the heroes' batch, whose
// states past the die strip are emotes.
uniform float ghosts = 1.0;

varying float strength;

void vertex() {
	float zc = INSTANCE_CUSTOM.z + 0.5;
	float state = floor(zc / STATE_STEP);
	int e = clamp(int(zc - state * STATE_STEP), 0, MAX_FRAMES - 1);
	float age = floor((INSTANCE_CUSTOM.w + 0.5) / BOB_STEP);
	float lift = info[e].w;
	float k = lift > 0.0 ? 1.0 : CONTACT;
	if (state > 2.5 && ghosts > 0.5) {
		k *= 1.0 - clamp((age + blend) / DIE_TICKS, 0.0, 1.0);
	}
	strength = k;
	// A little bigger for a bigger figure; UV runs 0..1 over the quad, so the ellipse is centred on the feet.
	float size = (0.75 + 0.5 * clamp(info[e].y, 0.0, 1.0)) * (lift > 0.0 ? 1.0 : CONTACT_SIZE);
	VERTEX = (UV - vec2(0.5)) * SHADOW_PX * size * max(k, 0.001) + INSTANCE_CUSTOM.xy * (1.0 - blend);
}

void fragment() {
	float d = length((UV - vec2(0.5)) * 2.0);
	COLOR = vec4(0.0, 0.0, 0.0, SHADOW_ALPHA * strength * (1.0 - smoothstep(0.55, 1.0, d)));
}
