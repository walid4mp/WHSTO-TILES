shader_type canvas_item;
// Rounded rectangle: two-stop gradient, or a picture when use_tex is on.
uniform vec2 size = vec2(100.0); uniform float radius = 20.0; uniform vec4 a : source_color = vec4(1.0); uniform vec4 b : source_color = vec4(1.0);
uniform float vertical = 0.0; uniform bool use_tex = false; uniform float border = 0.0; uniform float shine = 0.0; uniform float hue = 0.0;
vec3 turn(vec3 c, float h) { float t = h * 6.28318; vec3 k = vec3(0.57735); return c * cos(t) + cross(k, c) * sin(t) + k * dot(k, c) * (1.0 - cos(t)); }
void fragment() {
	vec2 p = (UV - 0.5) * size; vec2 q = abs(p) - size * 0.5 + radius; float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius; float w = max(fwidth(d), 0.001);
	vec4 c = use_tex ? texture(TEXTURE, UV) : mix(a, b, mix(UV.x, UV.y, vertical));
	c.rgb = max(turn(c.rgb, hue), 0.0);
	c.rgb += shine * smoothstep(2.0, 0.0, abs(d + 1.5)) * smoothstep(0.5, 0.0, UV.y);
	if (border > 0.0) c.rgb = mix(c.rgb, vec3(1.0), smoothstep(-border - w, -border, d));
	COLOR = vec4(c.rgb, c.a * smoothstep(0.0, -w, d)) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
