// Thick molten rock moving over the ground. A static grid (UV.x = 0 nose .. 1 tail, UV.y = across) is laid along a path given
// in uniforms and shaped here: a tall, lobed, steep front that bulges over the floor, thinning to a cooled tail behind it.
// The surface is a melt carrying crust: the cover threshold rises with distance from the front and toward the banks, so skins
// become rafts, rafts jam into plates and only hairline fissures stay bright. Near the front the crust rides on the flow (it
// moves faster than the front and rolls under it); farther back it is welded to the ground.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform sampler2D crust_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 path[16];             // xyz ground position, w half width; evenly spaced, nose -> tail
uniform float len = 1.0;           // metres, nose -> tail
uniform float h_front = 0.40;
uniform float h_tail = 0.075;
uniform float melt = 1.0;
uniform float crust = 0.0;
uniform float travel = 0.0;        // metres covered by the front (ground-fixed pattern anchor)
uniform float roll = 0.0;          // metres covered by the surface (front-fixed drifting pattern)
uniform float u_time = 0.0;
uniform float grow = 1.0;          // birth: spreads from a drop into the full front
uniform float seed = 0.0;
uniform float moving = 0.0;

varying vec2 v_sx;                 // x metres behind the nose, y metres across
varying float v_edge;              // 0 centre .. 1 bank
varying float v_h;                 // height above the ground
varying vec3 v_along;
varying vec3 v_across;

const float NOSE = 0.42;

vec4 path_at(float s) {
	float f = clamp(s / len, 0.0, 1.0) * 15.0;
	int i = int(min(floor(f), 14.0));
	float t = f - float(i);
	vec4 a = path[max(i - 1, 0)];
	vec4 b = path[i];
	vec4 c = path[i + 1];
	vec4 d = path[min(i + 2, 15)];
	return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t);
}

vec3 surface(float s, float x, out float h_out, out vec3 ground) {
	// s from -NOSE (tip) to len; x -1..1
	vec4 p = path_at(max(s, 0.0));
	vec3 fw = path_at(max(s, 0.0) - 0.12).xyz - path_at(max(s, 0.0) + 0.12).xyz;
	if (s < 0.12) {
		fw = path_at(0.0).xyz - path_at(min(0.30, len)).xyz;
	}
	fw.y = 0.0;
	fw = length(fw) > 1e-4 ? normalize(fw) : vec3(0.0, 0.0, 1.0);
	vec3 sd = vec3(-fw.z, 0.0, fw.x);
	float back = s + NOSE;                                        // distance from the very tip
	float cap = clamp(back / (NOSE + 0.30), 0.0, 1.0);
	float plan = mix(0.52, 1.0, sqrt(clamp(1.0 - (1.0 - cap) * (1.0 - cap), 0.0, 1.0)));   // a blunt front, not a point
	float round_off = 1.0 - smoothstep(0.0, NOSE, back);
	// toes: the front advances in three or four fat lobes, not as a clean arc
	float lob = sin(x * 4.6 + seed * 3.0) * 0.55 + sin(x * 8.7 + seed * 7.0 + 1.0) * 0.30 + sin(x * 2.1 - seed) * 0.35;
	float near = 1.0 - smoothstep(0.0, 1.0, s);
	vec3 c = p.xyz + fw * (s < 0.0 ? -s : 0.0) - fw * round_off * x * x * 0.26 + fw * lob * 0.125 * near * (1.0 - x * x * 0.4);
	float edge_n = texture(crust_tex, vec2(seed * 0.3 + 0.2 * sign(x), (travel - s) * 0.22)).r - 0.5;
	float wob = 1.0 + edge_n * 0.62 * smoothstep(0.1, 0.8, s) + 0.07 * sin((travel - s) * 4.1 + sign(x) * 1.3) + 0.05 * sin((travel - s) * 9.7 - sign(x) * 0.7);
	float hw = max(p.w, 0.02) * plan * wob * mix(0.45, 1.0, grow);
	// height along the flow: steep snout, full body for a metre, long thin tail
	float snout = pow(clamp(back / 0.62, 0.0, 1.0), 0.60);
	float body = mix(h_tail, h_front * mix(0.62, 1.0, melt), exp(-pow(max(s - 0.10, 0.0) / 1.15, 1.35)));
	float endt = smoothstep(len, len - min(0.6, len * 0.4), s);
	float h = body * snout * mix(0.35, 1.0, endt) * mix(1.7, 1.0, grow);
	// cross section: broad crown, steep banks; the tail keeps levees and a sunken middle
	float ax = abs(x);
	float prof = pow(clamp(1.0 - pow(ax, 3.2), 0.0, 1.0), 0.55);
	prof *= 1.0 - 0.28 * smoothstep(0.8, 2.6, s) * (1.0 - smoothstep(0.35, 0.8, ax));
	// slow swells and folds: pressure ridges bunch up behind the front
	float fold = sin((roll - s) * 11.0 + lob * 2.0 + x * 1.4) * 0.5 + sin((roll - s) * 6.3 - x * 2.3 + seed) * 0.5;
	float ride = texture(crust_tex, vec2(x * p.w * 0.55 + seed, (roll - s) * 0.55)).r - 0.5;
	h *= prof;
	h += prof * near * (0.026 * fold + 0.060 * ride) * snout;
	// swelling blisters that rise and sink
	vec2 bc = vec2(x * p.w * 2.2, (roll - s) * 2.2);
	vec2 bi = floor(bc);
	vec2 bh = vfx_hash22(bi + seed * 13.0);
	float ph = fract(u_time * (0.35 + 0.35 * bh.x) + bh.y * 7.0);
	float bl = 1.0 - smoothstep(0.0, 0.32, length(fract(bc) - 0.5 - (bh - 0.5) * 0.3));
	h += bl * step(0.55, bh.x) * smoothstep(0.0, 0.55, ph) * (1.0 - smoothstep(0.86, 0.95, ph)) * 0.055 * near * prof * melt;
	// overhang: the crown of the snout leans over its foot
	float lean = (1.0 - smoothstep(0.0, 0.55, back)) * prof;
	vec3 q = c + sd * x * hw;
	q.y = p.y + h - 0.012;
	q += fw * lean * h * 0.35;
	h_out = h;
	ground = p.xyz;
	return q;
}

float s_of(float a) {
	float l = len;
	return -NOSE + (NOSE + l) * mix(a * a * 0.72 + a * 0.28, a, clamp(1.0 - l / 6.0, 0.0, 0.8)) ;
}

void vertex() {
	float x = UV.y * 2.0 - 1.0;
	x = sign(x) * (1.0 - pow(1.0 - abs(x), 1.45));        // denser rows on the banks
	float s = s_of(UV.x);
	float h;
	vec3 g;
	vec3 p = surface(s, x, h, g);
	float h2;
	vec3 g2;
	float es = 0.045;
	float ex = 0.05;
	vec3 ps = surface(s + es, x, h2, g2) - surface(max(s - es, -NOSE), x, h2, g2);
	vec3 px = surface(s, min(x + ex, 1.0), h2, g2) - surface(s, max(x - ex, -1.0), h2, g2);
	vec3 n = cross(px, ps);
	n = dot(n, n) > 1e-14 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	if (n.y < 0.0 && s > -0.1) {
		n = -n;
	}
	float cp = clamp((s + NOSE) / (NOSE + 0.30), 0.0, 1.0);
	v_sx = vec2(s, x * path_at(max(s, 0.0)).w * mix(0.52, 1.0, sqrt(1.0 - (1.0 - cp) * (1.0 - cp))));
	v_edge = abs(x);
	v_h = h;
	v_along = normalize(mat3(VIEW_MATRIX) * -ps + vec3(1e-6));
	v_across = normalize(mat3(VIEW_MATRIX) * px + vec3(1e-6));
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	float s = v_sx.x;
	float sc = 0.62;
	vec2 warp = vec2(0.0, 0.05 * sin(v_sx.y * 5.0 + seed));
	vec2 uv_ride = vec2(v_sx.y, roll - s) * sc + warp + seed * 0.37;
	vec2 uv_weld = vec2(v_sx.y, travel - s) * sc * 0.92 + seed * 0.61;
	float weld = smoothstep(0.75, 1.9, s);
	vec4 cr = mix(texture(crust_tex, uv_ride), texture(crust_tex, uv_weld), weld);
	vec4 streak = texture(crust_tex, uv_ride * vec2(1.7, 0.75) + 0.3);
	float grain = texture(detail_tex, uv_ride * 2.6).b;
	// --- crust cover: how much skin has frozen here
	float d = max(s + NOSE, 0.0);
	float cover = mix(0.33, 0.76, smoothstep(0.0, 1.1, d));
	cover = mix(cover, 0.955, smoothstep(0.9, 3.0, d));
	cover += 0.20 * smoothstep(0.62, 1.0, v_edge) * smoothstep(0.15, 0.7, d);
	cover += 0.10 * (streak.b - 0.5);
	cover = mix(cover, 1.06, smoothstep(0.0, 1.0, crust * crust));
	cover = min(cover, 1.08);
	float e = mix(0.085, 0.030, smoothstep(0.2, 1.8, d));
	float open = smoothstep(cover - e, cover + e, cr.g);
	float depth = clamp((cr.g - cover) / max(1.0 - cover, 0.10), 0.0, 1.0);
	// --- temperature of whatever is exposed
	float fresh = 1.0 - smoothstep(0.0, 0.85, d);
	float T = mix(0.40, 0.76, depth) + 0.09 * fresh + 0.10 * (streak.a - 0.5);
	T *= mix(0.62, 1.0, smoothstep(0.0, 0.75, melt)) * mix(1.0, 0.80, smoothstep(1.0, 4.0, d));
	// the melt has a dark translucent skin of its own: long stretched wrinkles
	float wrinkle = smoothstep(0.35, 0.75, streak.a) * (1.0 - fresh * 0.55);
	T -= 0.16 * wrinkle * (1.0 - depth);
	vec3 em = vfx_blackbody(T) * open * (0.75 + 1.05 * depth + 0.30 * fresh);
	// thin skin next to a fissure still lets a dull red through
	float halo = smoothstep(cover - 0.32, cover, cr.g) * (1.0 - open);
	em += vfx_blackbody(0.33) * halo * 0.75 * melt * (1.0 - smoothstep(1.5, 4.0, d) * 0.7);
	// light leaking out where the flow meets the floor
	em += vfx_blackbody(0.62) * smoothstep(0.055, 0.0, v_h) * (1.0 - smoothstep(0.5, 1.8, d)) * melt * 0.55;
	em *= smoothstep(0.0, 0.10, melt);
	// --- crust body: basalt plates of different ages, raised above the melt
	vec3 plate = mix(vec3(0.018, 0.016, 0.016), vec3(0.052, 0.045, 0.041), cr.b * (0.55 + 0.45 * weld));
	plate *= 0.20 + 0.95 * cr.r + 0.45 * grain;
	plate *= 1.0 - 0.75 * smoothstep(0.58, 0.88, cr.g);                 // seams between plates stay dark when they close
	plate = mix(plate, vec3(0.062, 0.054, 0.048) * (0.6 + 0.6 * grain), smoothstep(0.75, 1.0, crust) * 0.55);
	ALBEDO = plate * (1.0 - open * 0.92);
	EMISSION = em;
	float raise = mix(0.62 + 0.38 * cr.r + 0.10 * grain, 0.10 + 0.20 * streak.a, open);
	NORMAL = vfx_bump(VERTEX, normalize(NORMAL), raise, mix(0.050, 0.080, smoothstep(0.8, 2.4, d)));
	ROUGHNESS = mix(0.80 + 0.12 * cr.b, 0.32 + 0.25 * wrinkle, open);
	SPECULAR = 0.45;
}
