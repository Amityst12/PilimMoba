// Metal for carved titles: light from above, a dark horizon in the middle and a slow glint.
shader_type canvas_item;

uniform float height = 100.0;

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float t = clamp(at.y / height, 0.0, 1.0);
	float metal = mix(1.30, 0.86, smoothstep(0.20, 0.54, t));
	metal = mix(metal, mix(0.60, 1.06, smoothstep(0.56, 0.86, t)), smoothstep(0.535, 0.565, t));
	float g = (at.x + at.y * 0.6) / height - (fract(TIME * 0.16) * 16.0 - 4.0);
	COLOR.rgb *= metal + 1.1 * exp(-g * g * 9.0);
}
