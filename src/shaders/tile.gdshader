shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// UV2 = metres from the tile centre, COLOR.r = layer: 0 glow, 0.5 side, 1 top face
uniform vec2 half_size = vec2(0.5, 1.0);
uniform vec3 deep : source_color; uniform vec3 light : source_color;
uniform float lit = 0.0; uniform float fade = 1.0;
varying vec2 p; varying float layer;
void vertex() { p = UV2; layer = COLOR.r; }
float box(vec2 q, vec2 b, float r) { vec2 d = abs(q) - b + r; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r; }
void fragment() {
	float d = box(p, half_size, 0.13); float w = max(fwidth(d), 0.002);
	if (layer < 0.25) { float g = exp(-max(d, 0.0) * 6.0) * smoothstep(0.42, 0.0, d); ALBEDO = mix(deep, light, 0.35 + lit * 0.5) * g * (0.42 + lit); ALPHA = 0.0; }
	else {
		float a = smoothstep(w, -w, d);
		vec3 c = deep * 0.4;
		if (layer > 0.75) {
			float v = (p.y + half_size.y) / (2.0 * half_size.y);
			c = mix(light, deep, smoothstep(0.0, 0.95, v));
			float s = p.x * 0.9 + p.y * 0.35 - 0.12;
			c = mix(c, vec3(1.0), s < 0.0 ? 0.20 + 0.15 * smoothstep(0.0, -0.9, s) : 0.0);
			float e = smoothstep(w, -w, abs(d + 0.045) - 0.022);
			c = mix(c, vec3(1.0), max(e * 0.92, lit * 0.55));
		}
		ALBEDO = c * a * fade; ALPHA = a * fade;
	}
	if (layer < 0.25) ALBEDO *= fade;
}
