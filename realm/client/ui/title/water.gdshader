shader_type canvas_item;
// The river under the title's village: the far bank upside down (the screen draws each layer again, flipped),
// broken by the ripples. Rows of 2 px slide sideways, more the nearer they are; now and then a ripple's dark
// trough cuts the picture; the picture sinks into the dark toward the near bank.

uniform float t = 0.0;
uniform float waterline = 414.0;
uniform float depth_px = 126.0;

varying vec2 pos;
varying vec4 tint;

void vertex() {
	pos = VERTEX;
	tint = COLOR;
}

void fragment() {
	float depth = clamp((pos.y - waterline) / depth_px, 0.0, 1.0);
	float row = floor(pos.y * 0.5);
	float slide = sin(row * 0.83 + t * 1.6) * (1.0 + 5.0 * depth) + sin(row * 0.31 - t * 0.9) * 2.5 * depth;
	vec4 c = texture(TEXTURE, UV + vec2(floor(slide) * TEXTURE_PIXEL_SIZE.x, 0.0)) * tint;
	float cut = step(0.8, fract(sin(row * 12.9898 + floor(t * 1.7 + row * 0.13) * 78.233) * 43758.5453));
	c.rgb *= mix(0.82, 0.3, depth) * (1.0 - 0.45 * cut);
	c.rgb = mix(c.rgb, vec3(0.02, 0.035, 0.07), 0.12 + 0.4 * depth);
	COLOR = c;
}
