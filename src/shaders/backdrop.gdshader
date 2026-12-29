shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear; uniform float hue = 0.0; uniform float beat = 0.0; uniform float fever = 0.0; uniform float flash = 0.0;
vec3 turn(vec3 c, float h) { float a = h * 6.28318; vec3 k = vec3(0.57735); return c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a)); }
void fragment() { vec3 c = texture(tex, UV).rgb; ALBEDO = max(turn(c, hue), 0.0) * (0.92 + (0.38 + 0.5 * fever) * beat + 0.25 * fever) + vec3(0.55, 0.6, 1.0) * flash * 0.35; }
