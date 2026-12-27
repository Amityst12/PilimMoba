// Light on living things: skin that glows from within, thin ears the light shines through, a moving band on hair.
// The including shader sets `body` in fragment(): x = skin, y = hair, z = thinness, w = how soft the shade begins.
varying vec4 body;
varying float strand;

vec3 surface_shade(vec3 c, float hidden) {
	// Folds keep some colour instead of turning grey: light bounces between the two walls.
	return c * mix(vec3(1.0), 0.30 + 0.45 * sqrt(c), hidden);
}

// Tilts the normal by a height known at this point and one pixel to the right and down.
vec3 bumped(vec3 n, vec3 at, float dx, float dy, float strength) {
	vec3 px = dFdx(at);
	vec3 py = dFdy(at);
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	float det = dot(px, a);
	return normalize(abs(det) * n - strength * sign(det) * (dx * a + dy * b));
}

void light() {
	float lit = dot(NORMAL, LIGHT);
	// Subsurface scattering: red light travels furthest under the skin, so the edge of the shade turns warm.
	vec3 wrap = mix(vec3(body.w), vec3(0.60, 0.34, 0.25), body.x);
	vec3 diffuse = clamp((vec3(lit) + wrap) / ((1.0 + wrap) * (1.0 + wrap)), 0.0, 1.0);
	// Light that comes in at the back of something thin.
	float through = clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.4)), 0.0, 1.0);
	diffuse += through * through * body.z * mix(vec3(0.35), vec3(1.5, 0.42, 0.26), body.x);
	vec3 power = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += diffuse * power / PI;

	float front = clamp(lit, 0.0, 1.0);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0) + 0.05;
	float a = ROUGHNESS * ROUGHNESS;
	float a2 = a * a + 0.0004;
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float gloss = a2 / (PI * d * d) * 0.25 / mix(front * nv, 0.5 * (front + nv), 0.5 + 0.5 * a);
	vec3 f0 = mix(vec3(0.16 * SPECULAR_AMOUNT * SPECULAR_AMOUNT), ALBEDO, METALLIC);
	float edge = pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
	vec3 shine = (f0 + (1.0 - f0) * edge * 0.6) * min(gloss, 40.0) * front * (1.0 - body.y);
	if (body.y > 0.0) {
		// Hair shines across its strands, not in a spot.
		vec3 down = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 along = normalize(down - NORMAL * dot(down, NORMAL) + NORMAL * (strand - 0.5) * 0.35 + vec3(0.0001));
		float th = dot(along, h);
		shine += body.y * pow(sqrt(max(0.0, 1.0 - th * th)), 45.0) * clamp(lit + 0.35, 0.0, 1.0) * (ALBEDO * 0.55 + 0.03);
	}
	SPECULAR_LIGHT += shine * power;
}
