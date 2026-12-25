// Light behind the picture of an augment card: slow rays, drifting sparks, rainbow edges on the rarest cards.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec2 size = vec2(220.0, 178.0);
uniform float prism = 0.0;
uniform float hover = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV * size - vec2(size.x * 0.5, size.y * 0.49)) / 100.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * 0.35 + seed;
	float rays = 0.5 + 0.5 * sin(a * 9.0 + t * 1.3);
	rays *= 0.5 + 0.5 * sin(a * 5.0 - t * 0.9 + 1.7);
	float glow = exp(-r * r * 1.9);
	float light = glow * (0.30 + 0.75 * rays) * (0.75 + 0.6 * hover);
	vec3 rainbow = 0.55 + 0.45 * cos(6.2832 * (r * 0.9 - t * 0.25 + a * 0.159) + vec3(0.0, 2.1, 4.2));
	vec3 color = mix(tint.rgb, rainbow, prism * 0.62);
	// Sparks rise in columns of their own.
	float sparks = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 grid = UV * size / (17.0 + float(i) * 8.0);
		grid.y += TIME * (0.5 + 0.22 * float(i)) + seed;
		vec2 cell = floor(grid);
		vec2 at = fract(grid) - 0.5 - (vec2(hash(cell), hash(cell + 7.3)) - 0.5) * 0.7;
		float lit = step(0.80, hash(cell + 3.1));
		sparks += lit * smoothstep(0.13, 0.0, length(at)) * (0.4 + 0.6 * sin(TIME * 3.0 + hash(cell) * 20.0));
	}
	light += max(sparks, 0.0) * 0.8 * smoothstep(1.15, 0.3, r);
	light += flash * (0.6 * glow + 0.5);
	float edge = smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.90, UV.x) * smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.72, UV.y);
	COLOR = vec4(color * (1.0 + 0.6 * flash), clamp(light, 0.0, 1.0) * edge * fade);
}
