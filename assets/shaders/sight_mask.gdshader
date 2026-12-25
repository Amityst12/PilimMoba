// A small picture of the bridge from above: alpha is how dark it is, 0 where the own team sees.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec3 eyes[40];  // x, z, reach
uniform int count = 0;
uniform vec4 area = vec4(-66.0, -26.0, 132.0, 52.0);  // x, z, width, depth
uniform float edge = 3.5;

void fragment() {
	vec2 at = area.xy + UV * area.zw;
	float seen = 0.0;
	for (int i = 0; i < count; i++) {
		seen = max(seen, 1.0 - smoothstep(eyes[i].z - edge, eyes[i].z, distance(at, eyes[i].xy)));
	}
	COLOR = vec4(0.0, 0.0, 0.0, 1.0 - seen);
}
