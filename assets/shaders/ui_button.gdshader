// Big menu button: a cut steel or gold plate, light under the mouse and a passing shine.
shader_type canvas_item;

uniform vec2 size = vec2(100.0);
uniform float cut = 11.0;
uniform float strong = 0.0;   // 1 = gold plate, for the one thing the screen is about.
uniform float hover = 0.0;
uniform float press = 0.0;
uniform float off = 0.0;
uniform vec2 mouse = vec2(0.0);
uniform vec4 light : source_color = vec4(0.35, 0.72, 1.0, 1.0);

varying vec2 at;
varying float fade;

void vertex() {
	at = VERTEX;
	fade = COLOR.a;
}

void fragment() {
	vec2 q = abs(at - size * 0.5) - (size * 0.5 - 1.0);
	float d = max(max(q.x, q.y), (q.x + q.y + cut) * 0.7071);
	float t = clamp(at.y / max(size.y, 1.0), 0.0, 1.0);
	vec3 steel = mix(vec3(0.085, 0.125, 0.215), vec3(0.028, 0.040, 0.078), smoothstep(0.0, 0.9, t));
	steel += vec3(0.05, 0.10, 0.18) * hover * (1.0 - t);
	vec3 gold = mix(vec3(1.0, 0.86, 0.50), vec3(0.86, 0.58, 0.20), smoothstep(0.0, 0.48, t));
	gold = mix(gold, mix(vec3(0.74, 0.47, 0.16), vec3(0.95, 0.70, 0.32), smoothstep(0.52, 1.0, t)), smoothstep(0.49, 0.53, t));
	gold *= 0.88 + 0.22 * hover;
	vec3 c = mix(steel, gold, strong);
	vec2 m = (at - mouse) / vec2(size.y * 1.7, size.y * 0.9);
	c += mix(light.rgb * 0.42, vec3(0.45, 0.36, 0.18), strong) * exp(-dot(m, m) * 1.6) * hover;
	float s = at.x + at.y * 0.55 - (fract(TIME * 0.17) * 3.4 - 0.7) * size.x;
	c += vec3(1.0, 0.95, 0.78) * exp(-s * s / 420.0) * mix(0.0, 0.55, strong);
	// Bevelled rim: bright on top, dark at the bottom.
	vec3 rim = mix(vec3(1.0, 0.86, 0.52), vec3(0.45, 0.29, 0.11), t) * (0.75 + 0.55 * hover);
	rim = mix(rim, mix(vec3(1.0, 0.96, 0.78), vec3(0.42, 0.22, 0.05), t), strong);
	c = mix(c, vec3(0.01, 0.012, 0.025), smoothstep(-4.2, -3.2, d) * (1.0 - smoothstep(-2.6, -1.9, d)) * 0.8);
	c = mix(c, rim, smoothstep(-2.4, -1.6, d));
	c *= 1.0 - 0.28 * press;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))) * 0.55, off);
	COLOR = vec4(c, (1.0 - smoothstep(-0.8, 0.6, d)) * fade * mix(0.95, 0.75, off));
}
