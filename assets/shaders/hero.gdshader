// Heroes: one surface for everything they wear, so a hero costs a single draw. COLOR.a says what a part is
// made of (KINDS in tools/blender/common.py) and skin, cloth, leather, hair, metal and light each answer in
// their own way. UV holds metres on the body at rest, so the fine structure moves with the body.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 rim_color : source_color = vec3(0.62, 0.80, 1.0);
uniform float glow = 0.55;
uniform bool rich = true;  // Weave, grain and scratches; off on weak graphics chips.
varying float up;

void vertex() {
	up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
}

void fragment() {
	float kind = COLOR.a;
	float skin = step(kind, 0.2);
	float cloth = step(0.2, kind) * step(kind, 0.4);
	float leather = step(0.4, kind) * step(kind, 0.6);
	float hair = step(0.6, kind) * step(kind, 0.8);
	float armor = step(0.8, kind) * step(kind, 0.95);
	float light = step(0.95, kind);

	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);

	// Weave, grain and scratches. The weave fades out before its threads get smaller than two pixels.
	vec4 n = vec4(0.5);
	float scratch = 0.0;
	if (rich) {
		n = texture(noise_tex, UV * mix(vec2(2.6), vec2(1.3, 11.0), armor));
		float px = max(fwidth(UV.x), fwidth(UV.y));
		float twill = sin((UV.x + UV.y) * 380.0) * 0.6 + sin((UV.x - UV.y) * 380.0) * 0.4;
		scratch = smoothstep(0.66, 0.80, n.b) * armor;
		c *= 1.0 + 0.10 * twill * cloth * smoothstep(0.0055, 0.0020, px) + 0.35 * scratch
				+ (n.g - 0.5) * (0.30 * cloth + 0.42 * leather + 0.16 * armor + 0.10 * skin + 0.22 * hair);
	}
	ALBEDO = c * (1.0 + 0.18 * up);
	METALLIC = 0.62 * armor;
	ROUGHNESS = clamp(0.56 * skin + 0.90 * cloth + 0.46 * leather + 0.44 * hair + 0.30 * armor + 0.5 * light
			+ (n.r - 0.5) * (0.30 * armor + 0.25 * leather) + 0.25 * scratch, 0.05, 1.0);
	SPECULAR = 0.35 + 0.20 * (leather + hair + armor);

	float edge = pow(f, 3.0);
	vec3 shine = rim_color * edge * (0.62 * skin + 0.50 * cloth + 0.60 * leather + 0.55 * hair + 0.75 * armor)
			* (0.35 + 0.65 * clamp(up + 0.4, 0.0, 1.0)) * (0.25 + c);
	shine += c * vec3(1.0, 0.32, 0.18) * f * f * 0.45 * skin;                                  // Blood behind thin skin.
	shine += c * f * f * 0.35 * cloth;                                                        // Fuzz on fabric.
	shine += c * hair * 0.55 * smoothstep(0.16, 0.0, abs(f - 0.30 - 0.14 * (n.g - 0.5)));     // The band of light on hair.
	EMISSION = c * (0.10 + light * glow) + shine;
}
