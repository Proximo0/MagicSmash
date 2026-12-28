// Figures drawn from a MultiMesh filled by RealmLink. Each instance's custom data is (offset back to the
// previous tick's position in mesh units, atlas entry, bob seed: 0 standing still). `blend` runs 0 to 1 over
// the 50 ms between ticks, so the figure glides from where it was to where it is.
// An atlas entry is a strip of `anims` frames side by side (1 for a still picture, 4 for a walk strip unless its sidecar says more) drawn
// at `scales` (a walk strip has 2 texture px per world px: 0.5). A moving figure with a strip steps through
// its frames (the bob seed is also its phase, so a crowd does not march in step); a still picture bobs instead.
// The atlas is pages of shelves of strips, layers of one texture array (realm_batch.gd `paged_layout`): each strip's
// row in `table` says its page, where its first frame is, and how many frames a row it is laid out in (a strip
// wider than a page wraps into rows of frames).
// VERTEX here is in mesh space (before the instance's transform), so offsets are divided by the instance's
// scale on the CPU side and the quad is shrunk to the frame's own picture, which keeps the pixels a
// software renderer has to fill to the picture itself.
shader_type canvas_item;

const float BOB_PX = 1.5;
const float BOB_RATE = 14.0;
const float HOVER_SWAY_PX = 1.5;
const float HOVER_RATE = 2.5;
// custom.z = kind + STATE_STEP * state, custom.w = bob + BOB_STEP * age in ticks (draw.rs). States: 0 walk, 1 atk, 2 hit, 3 die.
const float STATE_STEP = 128.0;
const float BOB_STEP = 32.0;
// How many ticks each strip's frames are spread over (draw.rs HIT_TICKS, DIE_TICKS; the attack 6).
const vec3 STRIP_TICKS = vec3(6.0, 3.0, 12.0);

uniform float blend = 1.0;
// 1: a moving figure with a still picture bobs; 0: it stays put (the monsters' batch).
uniform float bob_stills = 1.0;
// One page's size and the quad size (the largest picture), in texels.
uniform vec2 atlas = vec2(256.0, 34.0);
uniform vec2 cell = vec2(32.0, 32.0);
// A row a strip: texel 0 its first frame's top left on its page and a frame's size, in texels; texel 1 x the frames
// of the strip, y the scale it is drawn at, z its frames a second, w its hover (how many px a floating kind, a crow, a
// wisp, is drawn above its spot; it sways there and sinks as it dies); texel 2 x its page, y its frames a row.
// A texture, not uniform arrays: a uniform block is promised 16 KB, which held 320 strips (80 kinds).
uniform sampler2D table : filter_nearest;
uniform int strip_count = 1;
// The pages, smoothed with mipmaps when zoomed out (`smoothed` 1, realm_batch.gd set_smooth), else read texel by texel
// (texelFetch: the nearest texel, whatever the filter). One sampler: in OpenGL the filter belongs to the texture, so
// a second sampler of the same pages with another filter would set it for both.
uniform sampler2DArray pages : filter_linear_mipmap;
uniform float smoothed = 0.0;
// Where the atk, hit, die strips of kind k start: entry extra_base + 3 * k + state - 1 (their rect width 0: none).
uniform int extra_base = 0;
// 1 in the monsters' batch, whose alpha carries the health bar.
uniform float bars = 0.0;
// The edge (polish pass, 12 Dec 2026): a picture's outermost texels are darkened (a 1-texel inner outline), and
// those with open sky above lit a little, so a figure reads against any ground. 0 turns it off (the bench's
// worst case; `--outline=0`).
uniform float outline = 1.0;
const float EDGE_DARK = 0.38;
const float TOP_LIGHT = 1.22;
// A struck figure flashes pale for the first ticks of its hit (hit feel, 12 Dec 2026): FLASH at the blow, gone after
// FLASH_TICKS. Set before a kind with no hit strip falls back to its walk, so every struck kind flashes.
uniform float flash_on = 1.0;
const float FLASH = 0.55;
const float FLASH_TICKS = 1.5;
const vec3 FLASH_COL = vec3(1.0, 0.96, 0.88);
varying float flash;
// Kinds that are seen through (a ghost): up to VEILS of (entry, how solid). Such a figure is drawn at that alpha,
// shimmers, and now and then nearly goes out for a moment, each in its own time. An unset row (alpha 0) is none.
const int VEILS = 4;
uniform vec4 veils[VEILS];
const float VEIL_RATE = 9.0;
const float VEIL_OUT_PART = 0.13;
const float VEIL_OUT = 0.3;
varying float veil;
// The frame being drawn, in atlas UV: its top left and size (a neighbour outside it counts as empty).
varying vec4 frame_uv;
// The frame's page (a layer of the texture array).
varying flat float page;
// The vertex colour (the fragment's COLOR comes already multiplied by the texture).
varying vec4 vcol;

void vertex() {
	float zc = INSTANCE_CUSTOM.z + 0.5;
	float state = floor(zc / STATE_STEP);
	int e = clamp(int(zc - state * STATE_STEP), 0, strip_count - 1);
	float bob = mod(INSTANCE_CUSTOM.w + 0.5, BOB_STEP) - 0.5;
	float age = floor((INSTANCE_CUSTOM.w + 0.5) / BOB_STEP);
	flash = (state > 1.5 && state < 2.5) ? FLASH * flash_on * clamp(1.0 - (age + blend) / FLASH_TICKS, 0.0, 1.0) : 0.0;
	veil = 1.0;
	for (int k = 0; k < VEILS; k++) {
		if (veils[k].y > 0.0 && int(veils[k].x + 0.5) == e) {
			float mine = float(INSTANCE_ID % 53) * 1.7 + bob;
			float roll = fract(sin(floor(TIME * VEIL_RATE + mine * 0.37) * 12.9898 + mine * 78.233) * 43758.5453);
			veil = veils[k].y * (roll < VEIL_OUT_PART ? VEIL_OUT : 0.86 + 0.14 * sin(TIME * 4.0 + mine));
		}
	}
	int s = e;
	if (state > 0.5 && extra_base > 0) {
		s = clamp(extra_base + 3 * e + int(state + 0.5) - 1, 0, strip_count - 1);
		if (texelFetch(table, ivec2(0, s), 0).z <= 0.0) {
			s = e;
			// A kind with no die strip leaves no corpse.
			if (state > 2.5) {
				COLOR.a = 0.0;
				s = -1;
			}
			state = 0.0;
			age = 0.0;
		}
	}
	// A hidden figure (s < 0) is a quad of no size; the shader language allows no `return` in vertex().
	float shown = s < 0 ? 0.0 : 1.0;
	s = max(s, 0);
	vec4 r = texelFetch(table, ivec2(0, s), 0);
	vec4 inf = texelFetch(table, ivec2(1, s), 0);
	vec4 ine = texelFetch(table, ivec2(1, e), 0);
	vec4 place = texelFetch(table, ivec2(2, s), 0);
	float n = inf.x;
	page = place.x;
	float cols = max(place.y, 1.0);
	float step_x = 0.0;
	// The quad spans x -cell.x/2..cell.x/2 and y -cell.y..0 (feet at the origin): shrink it to the picture.
	VERTEX = VERTEX * (r.zw / cell) * ine.y * shown + INSTANCE_CUSTOM.xy * (1.0 - blend);
	float lift = ine.w;
	if (lift > 0.0) {
		if (state > 2.5) {
			lift *= 1.0 - clamp((age + blend) / STRIP_TICKS.z, 0.0, 1.0);
		} else {
			lift += sin(TIME * HOVER_RATE + bob) * HOVER_SWAY_PX;
		}
		VERTEX.y -= lift * shown;
	}
	if (state > 0.5) {
		// A strip of a state plays once over its ticks, then holds its last frame.
		float len = STRIP_TICKS.x;
		if (state > 2.5) {
			len = STRIP_TICKS.z;
		} else if (state > 1.5) {
			len = STRIP_TICKS.y;
		}
		step_x = floor(clamp((age + blend) / len, 0.0, 0.999) * n);
	} else if (bob > 0.0) {
		if (n > 1.5) {
			step_x = floor(mod(TIME * ine.z + bob * 0.7, n));
		} else if (bob_stills > 0.5) {
			VERTEX.y -= abs(sin(TIME * BOB_RATE + bob)) * BOB_PX;
		}
	}
	// A QuadMesh is built for 3D (y up): in 2D its texture would stand on its head.
	// Frame step_x of a strip laid out `cols` frames a row.
	vec2 at = r.xy + vec2(mod(step_x, cols), floor(step_x / cols)) * r.zw;
	UV = (at + vec2(UV.x, 1.0 - UV.y) * r.zw) / atlas;
	frame_uv = vec4(at / atlas, r.zw / atlas);
	// In the monsters' batch a living monster's alpha carries its health bar (figures_bar.gdshader, draw.rs
	// `with_bar`): the figure itself is opaque. A ghost's (state 3) alpha is its fade.
	if (bars > 0.5 && state < 2.5) {
		COLOR.a = 1.0;
	}
	vcol = COLOR;
}

vec4 page_texel(vec2 uv) {
	if (smoothed > 0.5) {
		return texture(pages, vec3(uv, page));
	}
	return texelFetch(pages, ivec3(ivec2(floor(uv * atlas)), int(page + 0.5)), 0);
}

float alpha_at(vec2 uv) {
	vec2 lo = frame_uv.xy;
	vec2 hi = frame_uv.xy + frame_uv.zw;
	if (uv.x < lo.x || uv.y < lo.y || uv.x >= hi.x || uv.y >= hi.y) {
		return 0.0;
	}
	return page_texel(uv).a;
}

void fragment() {
	vec4 c = page_texel(UV);
	if (outline > 0.5 && c.a > 0.5) {
		vec2 t = 1.0 / atlas;
		float up = alpha_at(UV - vec2(0.0, t.y));
		float open = min(min(up, alpha_at(UV + vec2(0.0, t.y))), min(alpha_at(UV - vec2(t.x, 0.0)), alpha_at(UV + vec2(t.x, 0.0))));
		if (open < 0.5) {
			c.rgb = up < 0.5 ? min(c.rgb * TOP_LIGHT + 0.04, vec3(1.0)) : c.rgb * EDGE_DARK;
		}
	}
	COLOR = c * vcol;
	COLOR.rgb = mix(COLOR.rgb, FLASH_COL, flash);
	COLOR.a *= veil;
}
