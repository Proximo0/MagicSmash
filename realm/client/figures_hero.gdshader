// Heroes in their looks, drawn from a MultiMesh filled by RealmLink (draw.rs `players`): one quad a hero, composed
// per pixel from index pictures, so every hero of a field wears her own hair, face, skin, colours and cloak out of
// one atlas (HeroLooks has the files; realm/godot/src/looks.rs composes the same picture on the CPU: keep the two alike).
//
// The atlas (TEXTURE) holds index pictures: red a palette row, green a tone in its top three bits, blue bits (128 a
// seam, 64 the head is drawn over this body pixel), alpha a pixel is there. A hero's frame is her body; her head is a
// tile of her race's parts (the bare head, then what her face, her hair and her class's headgear change), by the way
// the head is turned in that frame; her cloak a tile behind the body.
// Instance data: custom.xy the offset back to the previous tick's spot, custom.z hero + STATE_STEP * state, custom.w
// bob + BOB_STEP * age in ticks (as figures.gdshader); the colour is not a tint but her look: red and green ten bits
// each over 1024, blue eight bits and the flags hurt (256) and dead (512) over 1024, alpha 1 - n / 1024 for n her
// worn armour tier in bits 0..2, her armour set's layer in bits 3..5 and her weapon's in bits 6..8 (draw.rs
// `look_tint`, `gear_layers`).
// What she wears is laid on her body before her head (realm/godot/src/gear.rs does the same on the CPU): her set's
// layer, then her weapon's, each a cut of her gear picture in the atlas (`gears`: a row a strip as `strips`; texel 0
// her set layers and weapon layers, then two texels a layer a frame: the cut's top left in the atlas and size, its
// top left in the frame). A hero without gear layers has 0 set layers: her body is drawn as it is.
// States: 0 walk, 1 atk, 2 hit, 3 die, 4.. an emote (its age is the frame to draw). A walk of age 1 is a hero in the
// saddle: still, placed by the link at the mount's saddle from the frame's bottom edge (no drop for her feet).
shader_type canvas_item;

const float STATE_STEP = 128.0;
const float BOB_STEP = 32.0;
// A strip's row in `strips`: texel 0 its first frame's top left in the atlas and a frame's size; texel 1 its frames,
// the scale it is drawn at, its frames a second and the ticks one play takes (0: it follows the clock); texel 2 where
// the race's head tiles and cloak tiles start in the atlas; texel 3 the race, the row of the class's headgear (-1:
// none drawn), what it hides (1 hair, 2 face) and where its feet are (HeroBatch.feet_of: the clear rows under them, plus
// FEET_STEP times their offset right of the frame's middle in whole texels, plus FEET_MID); then two texels a frame: the head tile's top left in the frame and
// its turn, the cloak's top left, and its turn.
const int HEAD = 4;
const float FEET_STEP = 64.0;
const float FEET_MID = 256.0;
// The rows of the palette where the look's choices start, and the pictures' placeholder rows (realm_core::looks).
uniform float row_skin = 120.0;
uniform float row_hair = 184.0;
uniform float row_dye = 200.0;
uniform float mark_skin = 240.0;
uniform float tile_hair = 1.0;
uniform float tile_face = 8.0;
// The fixed materials' rows and where each worn armour tier has them again (realm_core::looks ROW_FIXED, FIXED_ROWS,
// ROW_WORN): her metal in the finish of the armour she wears.
uniform float row_fixed = 2.0;
uniform float fixed_rows = 48.0;
uniform float row_worn = 256.0;
uniform float seam = 0.62;
const float ERASE = 254.5;
const vec3 HURT = vec3(1.0, 0.3, 0.3);
const vec4 DEAD = vec4(0.55, 0.55, 0.6, 0.45);

uniform float blend = 1.0;
// The quad size (the largest frame), in texels, and a head and a cloak tile's.
uniform vec2 cell = vec2(32.0, 32.0);
uniform vec2 head_tile = vec2(24.0, 24.0);
uniform vec2 cloak_tile = vec2(40.0, 48.0);
// Strips a hero: her states, then the frame she stands in (the last).
uniform int strips_a_hero = 13;
uniform sampler2D strips : filter_nearest;
uniform sampler2D gears : filter_nearest;
// Layers a frame in `gears` (HeroBatch.GEAR_LAYERS) and the outline's palette row (a layer's bare outline over her
// body is a seam on it).
uniform int gear_layers = 9;
const float ROW_OUTLINE = 1.0;
// The head tile row of each armour set's headgear and what it hides (realm_core::wears SET_HELM_CLASS), CLOTH to PLATE.
uniform vec4 set_helm_row = vec4(-1.0);
uniform vec4 set_helm_hides = vec4(0.0);
uniform sampler2D palette : filter_nearest;

// The pixel of the frame being drawn, in texels.
varying vec2 px;
// The frame's top left in the atlas and its size.
varying flat vec4 frame;
// The head tile's top left in the frame, and the bare head's tile in the atlas (this turn's).
varying flat vec4 head;
// The cloak tile's top left in the frame, and her cloak's tile in the atlas (x < 0: no cloak).
varying flat vec4 cloak;
// The rows of her head tiles laid over the bare head: face, hair, headgear (under 0: none).
varying flat vec3 rows;
// The palette rows of her skin, hair, first and second colour, and her cloak's.
varying flat vec4 pal;
varying flat float pal_cloak;
// The first row of her worn armour tier's fixed rows (under 0: her outfit's own).
varying flat float worn_base;
varying flat vec4 tint;
// Her set's and her weapon's cut in the atlas (w 0: none), and each one's top left in the frame.
varying flat vec4 gear_set;
varying flat vec4 gear_arm;
varying flat vec4 gear_at;

void vertex() {
	float zc = INSTANCE_CUSTOM.z + 0.5;
	float state = floor(zc / STATE_STEP);
	int hero = int(zc - state * STATE_STEP);
	float bob = mod(INSTANCE_CUSTOM.w + 0.5, BOB_STEP) - 0.5;
	float age = floor((INSTANCE_CUSTOM.w + 0.5) / BOB_STEP);
	int row = hero * strips_a_hero + int(state + 0.5);
	// Standing still she is drawn from the frame she stands in.
	if (state < 0.5 && bob <= 0.0) {
		row = hero * strips_a_hero + strips_a_hero - 1;
	}
	vec4 r = texelFetch(strips, ivec2(0, row), 0);
	if (r.z <= 0.0) {
		// She has no such strip: her walk.
		row = hero * strips_a_hero;
		state = 0.0;
		r = texelFetch(strips, ivec2(0, row), 0);
	}
	vec4 inf = texelFetch(strips, ivec2(1, row), 0);
	float n = max(inf.x, 1.0);
	float step_x = 0.0;
	if (state > 3.5) {
		// An emote: the link says which frame (the core's timeline: in, a loop, out).
		step_x = min(age, n - 1.0);
	} else if (state > 0.5) {
		// A fight state's strip plays once over its ticks, then holds its last frame.
		step_x = floor(clamp((age + blend) / max(inf.w, 1.0), 0.0, 0.999) * n);
	} else if (bob > 0.0) {
		step_x = floor(mod(TIME * inf.z + bob * 0.7, n));
	}
	vec4 who = texelFetch(strips, ivec2(3, row), 0);
	// On foot her feet stand on her place: the picture's clear rows under them are dropped below it.
	// (Riding, the link placed her from the frame's bottom middle: no move.)
	bool riding = state < 0.5 && age > 0.5;
	float fq = floor((who.w + 0.5) / FEET_STEP);
	vec2 feet = riding ? vec2(0.0) : vec2(-(fq - FEET_MID), who.w - fq * FEET_STEP) * inf.y;
	// The quad spans x -cell.x/2..cell.x/2 and y -cell.y..0 (feet at the origin): shrink it to the frame.
	VERTEX = VERTEX * (r.zw / cell) * inf.y + feet + INSTANCE_CUSTOM.xy * (1.0 - blend);
	// A QuadMesh is built for 3D (y up): in 2D its picture would stand on its head.
	px = vec2(UV.x, 1.0 - UV.y) * r.zw;
	frame = vec4(r.xy + vec2(step_x * r.z, 0.0), r.zw);
	vec4 sheets = texelFetch(strips, ivec2(2, row), 0);
	vec4 m0 = texelFetch(strips, ivec2(HEAD + 2 * int(step_x), row), 0);
	vec4 m1 = texelFetch(strips, ivec2(HEAD + 1 + 2 * int(step_x), row), 0);
	// Her look, out of the colour.
	int lr = int(COLOR.r * 1024.0 + 0.5);
	int lg = int(COLOR.g * 1024.0 + 0.5);
	int lb = int(COLOR.b * 1024.0 + 0.5);
	int hair = lr & 7;
	int hair_colour = (lr >> 3) & 15;
	int skin = ((lr >> 7) & 7);
	int face = lg & 7;
	int bare = (lg >> 3) & 1;
	int cloak_kind = (lg >> 4) & 3;
	int cloak_colour = (lg >> 6) & 15;
	int first = lb & 15;
	int second = (lb >> 4) & 15;
	bool gear = bare == 0 && who.y >= 0.0;
	int hides = gear ? int(who.z + 0.5) : 0;
	rows = vec3(
		(face > 0 && (hides & 2) == 0) ? tile_face + float(face - 1) : -1.0,
		(hair > 0 && (hides & 1) == 0) ? tile_hair + float(hair - 1) : -1.0,
		gear ? who.y : -1.0);
	head = vec4(m0.xy, sheets.xy + vec2(m0.z * head_tile.x, 0.0));
	cloak = vec4(m0.w, m1.x, cloak_kind > 0 ? sheets.z + m1.y * cloak_tile.x : -1.0, sheets.w + float(cloak_kind - 1) * cloak_tile.y);
	pal = vec4(row_skin + who.x * 8.0 + float(skin), row_hair + float(hair_colour), row_dye + float(first), row_dye + float(second));
	pal_cloak = row_dye + float(cloak_colour);
	tint = vec4(1.0);
	if ((lb & 512) != 0) {
		tint = DEAD;
	} else if ((lb & 256) != 0) {
		tint = vec4(HURT, 1.0);
	}
	// Alpha is not a fade but the armour tier she wears and her gear layers (draw.rs `look_tint`).
	int na = int((1.0 - COLOR.a) * 1024.0 + 0.5);
	int worn = na & 7;
	vec4 gl = texelFetch(gears, ivec2(0, row), 0);
	gear_set = vec4(0.0);
	gear_arm = vec4(0.0);
	gear_at = vec4(0.0);
	if (gl.x > 0.5) {
		int ls = min((na >> 3) & 7, int(gl.x + 0.5) - 1);
		int lw = (na >> 6) & 7;
		lw = int(gl.x + 0.5) + (float(lw) < gl.y ? lw : 0);
		int at = 1 + (int(step_x) * gear_layers) * 2;
		gear_set = texelFetch(gears, ivec2(at + ls * 2, row), 0);
		gear_arm = texelFetch(gears, ivec2(at + lw * 2, row), 0);
		gear_at = vec4(texelFetch(gears, ivec2(at + ls * 2 + 1, row), 0).xy, texelFetch(gears, ivec2(at + lw * 2 + 1, row), 0).xy);
		if (ls > 0 && set_helm_row[ls - 1] >= 0.0) {
			// Her set's headgear in place of her class's (her look's bare head still goes without).
			bool helm = bare == 0;
			int hz = helm ? int(set_helm_hides[ls - 1] + 0.5) : 0;
			rows = vec3(
				(face > 0 && (hz & 2) == 0) ? tile_face + float(face - 1) : -1.0,
				(hair > 0 && (hz & 1) == 0) ? tile_hair + float(hair - 1) : -1.0,
				helm ? set_helm_row[ls - 1] : -1.0);
		}
	}
	worn_base = worn > 0 ? row_worn + float(worn - 1) * fixed_rows : -1.0;
	COLOR = vec4(1.0);
}

// `body` with a gear layer's pixel laid on: its pixel wins, its bare outline over her body is a seam on it.
vec4 lay(sampler2D atlas, vec4 body, ivec2 p, vec4 cut, vec2 at) {
	ivec2 t = p - ivec2(at);
	if (cut.z < 0.5 || t.x < 0 || t.y < 0 || t.x >= int(cut.z) || t.y >= int(cut.w)) {
		return body;
	}
	vec4 g = texelFetch(atlas, ivec2(cut.xy) + t, 0);
	if (g.a < 0.5) {
		return body;
	}
	if (abs(g.r * 255.0 - ROW_OUTLINE) < 0.5 && body.a > 0.5 && abs(body.r * 255.0 - ROW_OUTLINE) > 0.5) {
		float bits = floor(body.b * 255.0 + 0.5);
		return vec4(body.rg, (mod(bits, 128.0) + 128.0) / 255.0, body.a);
	}
	return g;
}

void fragment() {
	ivec2 p = clamp(ivec2(floor(px)), ivec2(0), ivec2(frame.zw) - ivec2(1));
	vec4 body = texelFetch(TEXTURE, ivec2(frame.xy) + p, 0);
	body = lay(TEXTURE, lay(TEXTURE, body, p, gear_set, gear_at.xy), p, gear_arm, gear_at.zw);
	vec4 c = body;
	ivec2 t = p - ivec2(head.xy);
	if (t.x >= 0 && t.y >= 0 && t.x < int(head_tile.x) && t.y < int(head_tile.y)) {
		ivec2 o = ivec2(head.zw) + t;
		vec4 h = texelFetch(TEXTURE, o, 0);
		for (int k = 0; k < 3; k++) {
			if (rows[k] >= 0.0) {
				vec4 d = texelFetch(TEXTURE, o + ivec2(0, int(rows[k] + 0.5) * int(head_tile.y)), 0);
				if (d.a > 0.5) {
					h = d.r * 255.0 > ERASE ? vec4(0.0) : d;
				}
			}
		}
		// Her head goes over nothing and over the body pixels marked for it (a hand before her face is not).
		float bits = floor(body.b * 255.0 + 0.5);
		if (h.a > 0.5 && (body.a < 0.5 || mod(bits, 128.0) >= 64.0)) {
			c = h;
		}
	}
	if (c.a < 0.5 && cloak.z >= 0.0) {
		t = p - ivec2(cloak.xy);
		if (t.x >= 0 && t.y >= 0 && t.x < int(cloak_tile.x) && t.y < int(cloak_tile.y)) {
			c = texelFetch(TEXTURE, ivec2(cloak.zw) + t, 0);
		}
	}
	if (c.a < 0.5) {
		discard;
	}
	float row = floor(c.r * 255.0 + 0.5);
	float k = row - mark_skin;
	if (k >= 0.0) {
		row = k < 0.5 ? pal.x : (k < 1.5 ? pal.y : (k < 2.5 ? pal.z : (k < 3.5 ? pal.w : pal_cloak)));
	}
	if (worn_base >= 0.0 && row >= row_fixed && row < row_fixed + fixed_rows) {
		row = worn_base + row - row_fixed;
	}
	float tone = floor(c.g * 255.0 / 32.0 + 0.01);
	vec3 col = texelFetch(palette, ivec2(int(tone), int(row + 0.5)), 0).rgb;
	if (floor(c.b * 255.0 + 0.5) >= 128.0) {
		col *= seam;
	}
	COLOR = vec4(col * tint.rgb, tint.a);
}
