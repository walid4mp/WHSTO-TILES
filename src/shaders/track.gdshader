shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// One quad draws the whole runway: glass, lanes, rails, hit line, rings and lane flashes.
uniform vec4 press; uniform vec4 burst; uniform float scroll; uniform float beat; uniform float danger; uniform float fever; uniform float hue;
varying vec3 w;
vec3 turn(vec3 c, float h) { float a = h * 6.28318; vec3 k = vec3(0.57735); return max(c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a)), 0.0); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float line(float d, float r) { float a = fwidth(d); return smoothstep(r + a, r - a, abs(d)) * min(1.0, r * 2.0 / max(a, 0.0001) + 0.25); }
void fragment() {
	float far = clamp(-w.z / 62.0, 0.0, 1.0); float x = w.x / 1.12 + 2.0; int l = int(clamp(floor(x), 0.0, 3.0));
	float inside = step(abs(w.x), 2.26);
	vec3 c = mix(vec3(0.030, 0.022, 0.12), vec3(0.20, 0.10, 0.62), pow(far, 1.5)); float a = 0.80;
	c += vec3(0.16, 0.12, 0.45) * exp(-abs(w.x) * 1.6) * 0.35 * (0.6 + 0.4 * beat);
	c += vec3(0.20, 0.34, 1.0) * (press[l] * 0.55 + burst[l] * 0.5) * exp(min(w.z, 0.0) * 0.16) * smoothstep(2.6, 0.8, w.z);
	float g = abs(fract((w.z - scroll) / 4.0) - 0.5) - 0.5; c += vec3(0.25, 0.22, 0.7) * line(g * 4.0, 0.012) * 0.45;
	for (int i = 1; i < 4; i++) c += vec3(0.42, 0.40, 0.95) * line(w.x - (float(i) - 2.0) * 1.12, 0.010) * 0.7;
	vec3 rl = mix(vec3(0.25, 0.55, 1.0), vec3(1.0, 0.2, 0.35), danger); vec3 rr = mix(vec3(0.62, 0.32, 1.0), vec3(1.0, 0.2, 0.35), danger);
	vec3 r = turn(w.x < 0.0 ? rr : rl, hue * (1.0 - danger));
	vec3 hot = 0.5 + 0.5 * cos(6.28318 * (w.z * 0.05 + scroll * 0.25 + vec3(0.0, 0.33, 0.67))); r = mix(r, hot * 1.3, fever * 0.75 * (1.0 - danger)); float e = abs(abs(w.x) - 2.26);
	vec3 add = r * (line(e, 0.032) * 1.6 + exp(-e * 9.0) * (0.45 + 0.3 * beat + 0.35 * fever));
	add += hot * fever * exp(-abs(fract((w.z - scroll * 2.0) / 8.0) - 0.5) * 14.0) * 0.16 * inside;
	add += vec3(0.75, 0.82, 1.0) * (line(w.z, 0.05) + exp(-abs(w.z) * 5.0) * 0.38) * inside;
	vec2 q = vec2((fract(x) - 0.5) * 1.12, w.z - 0.78); float ring = length(q) - 0.40;
	add += mix(vec3(0.5, 0.52, 1.0), vec3(1.0), press[l]) * (line(ring, 0.03) + exp(-abs(ring) * 14.0) * (0.12 + press[l] * 0.6)) * inside;
	float end = smoothstep(1.0, 0.72, far);
	ALBEDO = (c * a * inside + add) * end; ALPHA = a * inside * end;
}
