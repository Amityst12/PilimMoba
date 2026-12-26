// One flat part of the puppet of a painting (LivingPainting). Its shape never changes; only light plays on it, its eyes
// blink, and a fire burns. The colours are premultiplied, so its edges stay clean and the light around it only adds.
shader_type canvas_item;
render_mode blend_premul_alpha;

uniform sampler2D map : filter_linear;   // Blue: fire. Alpha: magic on the parts.
uniform sampler2D lids : filter_linear;  // Closed eyes, premultiplied.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 joint = vec2(0.0);          // Where the part hangs in the painting, and how large the painting is.
uniform vec2 extent = vec2(1344.0, 756.0);
uniform float lid = 0.0;
uniform float burns = 0.0;
uniform float pulse = 0.0;

varying vec2 spot;                       // The place in the painting this pixel was cut from.

void vertex() {
	spot = (VERTEX + joint) / extent;
}

void fragment() {
	vec4 m = texture(map, spot);
	vec2 flame = vec2(texture(noise_tex, spot * vec2(9.0, 5.0) + vec2(0.0, TIME * 0.75)).r,
			texture(noise_tex, spot * vec2(7.0, 6.0) + vec2(0.4, TIME * 0.95)).r) - 0.5;
	vec4 c = texture(TEXTURE, UV + flame * vec2(12.0, 22.0) * TEXTURE_PIXEL_SIZE * m.b * burns);
	vec4 closed = texture(lids, spot) * lid;
	c.rgb = c.rgb * (1.0 - closed.a) + closed.rgb * c.a;
	float wave = texture(noise_tex, spot * 2.2 + vec2(TIME * 0.10, -TIME * 0.13)).r;
	c.rgb *= 1.0 + m.a * (wave * 0.9 - 0.32 + pulse * 0.6);
	float flicker = texture(noise_tex, vec2(TIME * 0.37, 0.3)).r + 0.5 * texture(noise_tex, vec2(TIME * 0.91, 0.7)).r;
	c.rgb *= (1.0 + m.b * burns * (flicker - 0.70) * 0.5) * (1.0 + pulse * 0.10);
	COLOR = c;
}
