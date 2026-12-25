// Thick molten rock moving over the ground. A static grid (UV.x = 0 nose .. 1 tail, UV.y = across) is laid along a path given
// in uniforms and shaped here: a tall, lobed, steep front that bulges over the floor, thinning to a cooled tail behind it.
// The surface is a melt carrying crust: the cover threshold rises with distance from the front and toward the banks, so skins
// become rafts, rafts jam into plates and only hairline fissures stay bright. Near the front the crust rides on the flow (it
// moves faster than the front and rolls under it); farther back it is welded to the ground.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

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
varying vec2 v_skin;               // extra texture length down the steep faces (front, bank), so nothing stretches there
varying float v_edge;              // 0 centre .. 1 bank
varying float v_h;                 // height above the ground
varying vec3 v_along;
varying vec3 v_across;

const float NOSE = 0.42;
const float TIP = 0.30;             // width of the very front, as a part of the full width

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

vec3 surface(float s, float x, out float h_out, out vec2 skin_out) {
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
	float plan = mix(TIP, 1.0, sqrt(clamp(1.0 - (1.0 - cap) * (1.0 - cap), 0.0, 1.0)));   // a blunt front, not a point
	// where the pour began: a ragged rounded lobe that sinks into the floor
	float tl = clamp((len - s) / min(0.75, len * 0.5), 0.0, 1.0);
	float tail_n = texture(crust_tex, vec2(x * 0.23 + seed * 0.17, 0.37 + seed * 0.29)).r - 0.5;
	tl = clamp(tl - (tail_n * 0.8 + 0.12) * (1.0 - tl) * smoothstep(0.0, 0.2, tl), 0.0, 1.0);
	plan *= sqrt(clamp(1.0 - (1.0 - tl) * (1.0 - tl), 0.0, 1.0));
	float round_off = 1.0 - smoothstep(0.0, NOSE, back);
	// toes: the front advances in three or four fat lobes, not as a clean arc
	float lob = sin(x * 4.6 + seed * 3.0) * 0.55 + sin(x * 8.7 + seed * 7.0 + 1.0) * 0.30 + sin(x * 2.1 - seed) * 0.35;
	float near = 1.0 - smoothstep(0.0, 1.0, s);
	vec3 c = p.xyz + fw * (s < 0.0 ? -s : 0.0) - fw * round_off * x * x * 0.34 + fw * lob * 0.125 * near * (1.0 - x * x * 0.4);
	float edge_n = texture(crust_tex, vec2(seed * 0.3 + 0.2 * sign(x), (travel - s) * 0.22)).r - 0.5;
	float wob = 1.0 + edge_n * 0.30 * smoothstep(0.1, 0.8, s) + 0.07 * sin((travel - s) * 4.1 + sign(x) * 1.3) + 0.05 * sin((travel - s) * 9.7 - sign(x) * 0.7);
	float hw = max(p.w, 0.02) * plan * wob * mix(0.45, 1.0, grow);
	// height along the flow: steep snout, full body for a metre, long thin tail
	float snout = pow(clamp(back / 0.62, 0.0, 1.0), 0.60);
	float body = mix(h_tail, h_front * mix(0.62, 1.0, melt), exp(-pow(max(s - 0.10, 0.0) / 1.15, 1.35)));
	float endt = sqrt(smoothstep(0.0, 1.0, tl));
	float h = body * snout * endt * mix(1.7, 1.0, grow);
	float crown = h;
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
	q += fw * lean * h * 0.10 * smoothstep(0.08, 0.30, back);
	h_out = h;
	// arc length: how far the skin runs down from the crown to this point, forward over the snout and sideways over the bank
	skin_out = vec2((body - crown / mix(1.7, 1.0, grow)) * (1.0 - smoothstep(0.2, 0.7, s)), max(crown - h, 0.0) * sign(x) * smoothstep(0.25, 0.6, ax));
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
	vec2 g;
	vec3 p = surface(s, x, h, g);
	float h2;
	vec2 g2;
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
	v_sx = vec2(s, x * path_at(max(s, 0.0)).w * mix(TIP, 1.0, sqrt(1.0 - (1.0 - cp) * (1.0 - cp))));
	v_skin = g;
	v_edge = abs(x);
	v_h = h;
	v_along = normalize(mat3(VIEW_MATRIX) * -ps + vec3(1e-6));
	v_across = normalize(mat3(VIEW_MATRIX) * px + vec3(1e-6));
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	float s = v_sx.x;
	float d = max(s + NOSE, 0.0);
	float sc = 0.62;
	// texture coordinates in metres of skin, so plates keep their shape over the front and down the banks
	vec2 at = vec2(v_sx.y + v_skin.y, s - v_skin.x);
	vec2 warp = vec2(0.0, 0.05 * sin(v_sx.y * 5.0 + seed));
	vec2 uv_ride = vec2(at.x, roll - at.y) * sc + warp + seed * 0.37;
	vec2 uv_weld = vec2(at.x, travel - at.y) * sc * 0.92 + seed * 0.61;
	float weld = smoothstep(0.75, 1.9, s);
	// parallax: the crust stands a few centimetres proud of the melt
	vec3 v = normalize(VIEW);
	vec2 slide = vec2(dot(v, normalize(v_across)), dot(v, normalize(v_along))) / max(dot(v, normalize(NORMAL)), 0.35);
	slide /= max(length(slide), 1.0);
	float proud = mix(texture(crust_tex, uv_ride, 2.5).r, texture(crust_tex, uv_weld, 2.5).r, weld) - 0.65;
	slide *= proud * 0.045 * sc;
	vec4 cr = mix(textureGrad(crust_tex, uv_ride + slide, dFdx(uv_ride), dFdy(uv_ride)),
			textureGrad(crust_tex, uv_weld + slide, dFdx(uv_weld), dFdy(uv_weld)), weld);
	float skin_n = texture(crust_tex, uv_ride * 1.7 + 0.3).b;
	float grain = texture(detail_tex, uv_ride * 2.6).b;
	// --- crust cover: how much skin has frozen here. Only the fresh toe is open; behind it plates close to cracks.
	float cover = mix(0.55, 0.83, smoothstep(0.02, 0.55, d));
	cover = mix(cover, 0.965, smoothstep(0.8, 2.8, d));
	cover += 0.10 * smoothstep(0.62, 1.0, v_edge) * smoothstep(0.15, 0.7, d);
	cover += 0.08 * (skin_n - 0.5);
	cover = mix(cover, 1.08, smoothstep(0.0, 1.0, crust * crust));
	cover = min(cover, 1.10);
	float e = mix(0.045, 0.018, smoothstep(0.1, 1.2, d));
	float open = smoothstep(cover - e, cover + e, cr.g);
	float depth = clamp((cr.g - cover) / max(1.0 - cover, 0.10), 0.0, 1.0);
	// --- temperature of whatever is exposed: orange, and yellow only at the bottom of the deepest rifts
	float fresh = 1.0 - smoothstep(0.0, 0.7, d);
	float T = mix(0.45, 0.59, smoothstep(0.0, 0.6, depth)) + 0.24 * smoothstep(0.85, 1.0, depth) + 0.05 * fresh + 0.10 * (skin_n - 0.5);
	T *= mix(0.62, 1.0, smoothstep(0.0, 0.75, melt)) * mix(1.0, 0.80, smoothstep(1.0, 4.0, d));
	vec3 em = vfx_blackbody(T) * open * (0.85 + 0.50 * depth);
	// thin skin next to a fissure still lets a dull red through
	float halo = smoothstep(cover - 0.20, cover, cr.g) * (1.0 - open);
	em += vfx_blackbody(0.32) * halo * halo * 0.70 * melt * (1.0 - smoothstep(1.5, 4.0, d) * 0.7);
	// the foot of the flow is chilled by the floor and shaded by the body above it
	float foot = smoothstep(0.0, 0.085, v_h);
	em *= mix(0.25, 1.0, foot) * smoothstep(0.0, 0.10, melt);
	// --- crust body: basalt plates of different ages, raised above the melt
	float cold = smoothstep(0.75, 1.0, crust);
	vec3 plate = mix(vec3(0.020, 0.018, 0.018), vec3(0.062, 0.054, 0.049), cr.b);
	plate *= 0.30 + 0.85 * smoothstep(0.15, 0.85, cr.r) + 0.40 * grain;
	plate = mix(plate, plate * 1.35 + vec3(0.005, 0.0045, 0.004), cold * 0.8);          // cold basalt greys as dust settles on it
	plate *= 1.0 - 0.82 * smoothstep(mix(0.72, 0.80, cold), mix(0.90, 0.95, cold), cr.g);   // gaps between plates stay dark when they close
	plate *= mix(0.45, 1.0, foot);
	ALBEDO = plate * (1.0 - open * 0.92);
	EMISSION = em;
	float raise = mix(0.55 + 0.45 * cr.r + 0.06 * grain, 0.14 * skin_n, open);
	raise -= 0.40 * smoothstep(0.80, 0.97, cr.g) * (1.0 - open);
	NORMAL = vfx_bump(VERTEX, normalize(NORMAL), raise, mix(0.045, 0.060, smoothstep(0.8, 2.4, d)));
	ROUGHNESS = mix(0.80 + 0.12 * cr.b, 0.38, open);
	SPECULAR = 0.45;
}
