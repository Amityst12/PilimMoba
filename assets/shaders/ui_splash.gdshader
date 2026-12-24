// Splash art behind a screen: covers the rectangle, drifts slowly and melts into the dark at its edges.
shader_type canvas_item;

uniform float aspect = 1.778;       // Of the rectangle.
uniform float art_aspect = 1.778;
uniform float zoom = 1.0;
uniform vec2 focus = vec2(0.5, 0.32);
uniform float left_fade = 0.25;
uniform float right_fade = 0.25;
uniform float bottom_fade = 0.45;
uniform float grey = 0.0;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 span = aspect > art_aspect ? vec2(1.0, art_aspect / aspect) : vec2(aspect / art_aspect, 1.0);
	span /= zoom;
	vec2 corner = clamp(focus - span * 0.5, vec2(0.0), vec2(1.0) - span);
	vec3 c = texture(TEXTURE, corner + UV * span).rgb;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))) * vec3(0.72, 0.78, 0.95), grey);
	float a = smoothstep(0.0, max(left_fade, 0.001), UV.x) * smoothstep(0.0, max(right_fade, 0.001), 1.0 - UV.x)
			* smoothstep(0.0, max(bottom_fade, 0.001), 1.0 - UV.y);
	COLOR = vec4(c, a * fade);
}
