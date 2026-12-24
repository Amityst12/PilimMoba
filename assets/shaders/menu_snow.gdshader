// Soft snow under the champions. It melts into the painted valley with distance.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform vec3 snow : source_color = vec3(0.60, 0.72, 0.90);
uniform vec3 shade : source_color = vec3(0.22, 0.36, 0.64);
uniform float fade_from = 4.0;
uniform float fade_to = 11.0;
uniform bool rich = true;       // Fine grain and glitter, left out on weak graphics chips.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 world;

float drift(vec2 p) {
	return texture(noise_tex, p * 0.045).r * 0.30 + texture(noise_tex, p * 0.16 + 0.3).r * 0.07;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Flat where the champions stand, drifts in front of them and at the sides.
	float open = smoothstep(2.2, 5.0, length((world.xz - vec2(0.0, -1.4)) * vec2(0.62, 1.0)));
	VERTEX.y += (drift(world.xz) * 1.9 - 0.18) * open - 0.03;
	world.y = VERTEX.y;
}

void fragment() {
	vec2 e = vec2(0.06, 0.0);
	float h = drift(world.xz);
	float hx = drift(world.xz + e.xy);
	float hz = drift(world.xz + e.yx);
	if (rich) {
		h += texture(noise_tex, world.xz * 0.9).r * 0.05;
		hx += texture(noise_tex, (world.xz + e.xy) * 0.9).r * 0.05;
		hz += texture(noise_tex, (world.xz + e.yx) * 0.9).r * 0.05;
	}
	vec3 n = normalize(vec3(h - hx, 0.030, h - hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float hollow = smoothstep(0.11, 0.25, h);
	ALBEDO = mix(shade, snow, hollow);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	// Single crystals catch the light.
	if (rich) {
		float spark = texture(noise_tex, world.xz * 11.0 + VIEW.xy * 0.35).r * texture(noise_tex, world.xz * 7.3 - VIEW.yx * 0.3).r;
		EMISSION = vec3(0.75, 0.90, 1.0) * smoothstep(0.52, 0.62, spark) * 0.9;
	}
	ALPHA = 1.0 - smoothstep(fade_from, fade_to, -world.z + abs(world.x) * 0.18);
}
