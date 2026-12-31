// Thick molten rock moving over the ground. A static grid (UV.x = 0 nose .. 1 tail, UV.y = across) is laid along a path given
// in uniforms and shaped here: a steep front of three or four fat lobes that bulge over a toe pressed on the floor and break out one
// after the other (never more than 0.1 m from the simulated front), thinning to a cooled tail behind it. It ages with the distance from
// the front: bright melt, then a thin skin that wrinkles into ropes and tears where the flow bends, and plates only behind 2 m. The surface is a melt carrying crust: the cover threshold follows the simulated heat first and the distance
// from the front second, so skins become rafts, rafts jam into plates, and glowing fissures stay between them until the rock is cold.
// Near the front the crust rides on the flow (it moves faster than the front and rolls under it); farther back it is welded to the ground.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform sampler2D crust_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 path[16];             // xyz ground position, w half width; evenly spaced, nose -> tail
uniform float len = 1.0;           // metres, nose -> tail
uniform float h_front = 0.40;
uniform float h_tail = 0.075;
uniform float melt = 1.0;          // liquid part of the simulated body
uniform float heat = 1.0;          // its temperature (1 = melting point); keeps falling after the last melt has set
uniform float travel = 0.0;        // metres covered by the front (ground-fixed pattern anchor)
uniform float roll = 0.0;          // metres covered by the surface (front-fixed drifting pattern)
uniform float u_time = 0.0;
uniform float grow = 1.0;          // birth: spreads from a drop into the full front
uniform vec3 poured_at = vec3(0.0); // where the ball of melt hung that it is poured from ...
uniform float ball = 0.0;          // ... its radius, 0: none ...
uniform float born = 1.0;          // ... and how far it has come down, 0..1
uniform float seed = 0.0;

varying vec2 v_at;                 // metres of skin: x across, y behind the nose (runs on down the steep faces, so nothing stretches there)
varying vec2 v_sx;                 // x metres behind the tip, y 0 centre .. 1 rim
varying float v_h;                 // height above the ground
varying vec3 v_nrm;                // kept apart: the engine flips NORMAL on back faces
varying vec3 v_along;
varying vec3 v_across;
varying float v_bend;              // how sharply the flow turns here
varying float v_toe;               // 1 where a small tongue runs out of the bank
varying float v_lobe;              // 1 on the crown of a lobe of the front, 0 in the crease between two

const float NOSE = 0.42;            // length of the rounded front cap
const float LOBES = 3.6;            // across the front
const float BEAT = 0.4;             // s between two lobes that break out

// how far the lobe number i stands before (+) or behind (-) the front, metres: it breaks out fast, then the rest catches up with it
float reach(float i) {
	float ph = fract(u_time / (BEAT * 4.0) + 0.29 + i * 0.618);
	return (smoothstep(0.0, 0.16, ph) * (1.0 - smoothstep(0.22, 1.0, ph)) - 0.45) * 0.17;
}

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

// The ball it is poured from: x runs right round it, so its underside is what the flow's two banks are later. That comes down first and opens; the
// back and the crown follow. q: where this point of the flow will be; ground: the floor there.
vec3 falling(vec3 q, float ground, float s, float x, vec3 fw, vec3 sd, inout vec2 at, inout float h) {
	float along = s < 0.0 ? 0.2 * acos(clamp(-s / NOSE, 0.0, 1.0)) / 1.5707963 : 0.2 + 0.8 * clamp(s / len, 0.0, 1.0);
	float th = along * PI;
	float ph = x * PI;
	vec3 b = poured_at + ball * (fw * cos(th) + (sd * sin(ph) + vec3(0.0, cos(ph), 0.0)) * sin(th));
	float k = clamp(born * 1.7 - 0.7 * mix(0.5 + 0.5 * cos(ph), along, 0.35), 0.0, 1.0);
	float spread = smoothstep(0.0, 1.0, k);
	at = mix(vec2(ph * sin(th) * ball, th * ball - NOSE), at, spread);
	q = mix(b, q, vec3(spread, k * k, spread));
	h = q.y - ground;
	return q;
}

// s: metres behind the shoulder of the front, -NOSE at the very tip; x: -1..1 across. The rim (rho = 1) is always on the floor.
vec3 surface(float s, float x, out float h_out, out vec2 at_out, out float rho_out, out float lobe_out, out float toe_out) {
	vec4 p = path_at(max(s, 0.0));
	vec3 fw = path_at(max(s, 0.0) - 0.12).xyz - path_at(max(s, 0.0) + 0.12).xyz;
	if (s < 0.12) {
		fw = path_at(0.0).xyz - path_at(min(0.30, len)).xyz;
	}
	fw.y = 0.0;
	fw = length(fw) > 1e-4 ? normalize(fw) : vec3(0.0, 0.0, 1.0);
	vec3 sd = vec3(-fw.z, 0.0, fw.x);
	// plan: half an ellipse in front, a ragged rounded lobe where the pour began
	float tip = 1.0 - clamp((s + NOSE) / NOSE, 0.0, 1.0);        // 1 at the tip, 0 at the shoulder
	float plan = pow(max(1.0 - pow(tip, 2.6), 0.0), 0.42);          // blunt: a front that pushes, not a prow that cuts
	float tl = clamp((len - s) / min(0.75, len * 0.5), 0.0, 1.0);
	float tail_n = textureLod(crust_tex, vec2(x * 0.23 + seed * 0.17, 0.37 + seed * 0.29), 5.0).r - 0.5;
	tl = clamp(tl - (tail_n * 0.8 + 0.12) * (1.0 - tl) * smoothstep(0.0, 0.2, tl), 0.0, 1.0);
	float taper = sqrt(clamp(1.0 - (1.0 - tl) * (1.0 - tl), 0.0, 1.0));
	float lat = x * plan;
	float rho = min(sqrt(tip * tip + lat * lat), 1.0);
	vec2 out2 = rho > 1e-3 ? vec2(lat, tip) / rho : vec2(0.0);     // which way is out: across, forward
	// fat lobes of different widths, their creases wandering slowly along the flow
	float lane = (lat + 1.0) * 0.5 * LOBES + 0.22 * sin(lat * 3.1 + seed * 2.0) + 0.26 * sin((travel - max(s, 0.0)) * 0.9 + seed) + 3.0;
	float lf = fract(lane) - 0.5;
	float lobe = 1.0 - 16.0 * lf * lf * lf * lf;                   // blunt toes with narrow creases between them
	float near = 1.0 - smoothstep(0.0, 1.0, s);
	float pillow = 1.0 - smoothstep(1.0, 3.2, s);
	// banks swell and pinch over metres, never in teeth
	float side = sign(x);
	float wob = 1.0 + 0.105 * sin((travel - s) * 1.7 + side * 1.3 + seed) + 0.060 * sin((travel - s) * 3.1 - side * 0.7);
	// and every hand's breadth a small tongue has run out of them
	float far_in = smoothstep(0.10, 0.6, s);
	float rag = (textureLod(crust_tex, vec2(side * 0.21 + seed * 0.31, (travel - s) * 0.62), 4.0).b - 0.5) * 0.30;
	float tz = (travel - s) * 1.05 + side * 17.3 + seed * 5.0;
	float th = vfx_hash11(floor(tz) + 3.1);
	float tf = (fract(tz) - 0.5 - 0.16 * (th - 0.5)) / mix(0.22, 0.44, fract(th * 7.0));
	float toe = step(0.36, th) * smoothstep(1.0, 0.45, abs(tf)) * far_in * (1.0 - smoothstep(len - 0.9, len - 0.4, s));
	float edge = smoothstep(0.35, 1.0, abs(x));
	// never more than 0.1 m wider than the flow of the simulation
	float hw = min(max(p.w, 0.02) * wob + rag * far_in * edge - 0.05 * far_in, p.w + 0.02) + 0.08 * toe * edge;
	hw = max(hw, 0.02) * taper * mix(0.45, 1.0, grow);
	toe_out = toe;
	// height along the flow: full body behind the front, long thin tail
	float body = mix(h_tail, h_front * mix(0.66, 1.0, melt), exp(-pow(max(s - 0.10, 0.0) / 1.45, 1.35)));
	float crown = body * sqrt(smoothstep(0.0, 1.0, tl)) * mix(1.7, 1.0, grow);
	float prof = pow(clamp(1.0 - pow(rho, 3.0), 0.0, 1.0), 0.52);
	prof *= 1.0 - 0.24 * smoothstep(1.4, 3.6, s) * (1.0 - smoothstep(0.35, 0.8, rho));       // the tail keeps levees and a sunken middle
	float h = crown * prof * (1.0 - 0.30 * (1.0 - lobe) * pillow * smoothstep(0.0, 0.35, 1.0 - rho * 0.7));
	h *= 1.0 + 0.9 * reach(floor(lane)) / 0.10 * 0.16 * lobe * near;                       // the lobe that breaks out swells
	// slow swells and pressure ridges bunching up behind the front
	float fold = sin((roll - s) * 9.0 + x * 1.4 + lobe) * 0.5 + sin((roll - s) * 5.3 - x * 2.3 + seed) * 0.5;
	float ride = textureLod(crust_tex, vec2(lat * p.w * 0.55 + seed, (roll - s) * 0.55), 5.0).r - 0.5;
	h += prof * (0.013 * fold + 0.060 * ride) * near;
	// swelling blisters that rise and sink
	vec2 bc = vec2(lat * p.w * 2.2, (roll - s) * 2.2);
	vec2 bi = floor(bc);
	vec2 bh = vfx_hash22(bi + seed * 13.0);
	float ph = fract(u_time * (0.35 + 0.35 * bh.x) + bh.y * 7.0);
	float bl = 1.0 - smoothstep(0.0, 0.32, length(fract(bc) - 0.5 - (bh - 0.5) * 0.3));
	h += bl * step(0.55, bh.x) * smoothstep(0.0, 0.55, ph) * (1.0 - smoothstep(0.86, 0.95, ph)) * 0.055 * near * prof * melt;
	// the skin bulges over its own toe
	float over = 0.045 * smoothstep(0.62, 0.90, rho) * (1.0 - smoothstep(0.975, 1.0, rho)) * clamp(crown / 0.35, 0.0, 1.0);
	float nose = (NOSE * (0.86 + 0.16 * lobe) + reach(floor(lane)) * smoothstep(0.0, 0.5, lobe) * melt) * mix(0.8, 1.0, grow);
	vec3 q = p.xyz + fw * (tip * nose + out2.y * over) + sd * (lat * hw + out2.x * over);
	q.y = p.y + h - 0.030;
	h_out = h;
	rho_out = rho;
	lobe_out = lobe;
	at_out = vec2(lat * hw, s < 0.0 ? -tip * nose : s) + vec2(out2.x, -out2.y) * max(crown - h, 0.0) * smoothstep(0.35, 0.7, rho);
	if (ball > 0.0) {
		q = falling(q, p.y, s, x, fw, sd, at_out, h_out);
	}
	return q;
}

float s_of(float a) {
	if (a <= 0.2) {
		return -NOSE * cos(a / 0.2 * 1.5707963);       // even steps round the front
	}
	float t = (a - 0.2) / 0.8;
	return len * mix(t, t * t * (3.0 - 2.0 * t), 0.5);
}

void vertex() {
	float x = UV.y * 2.0 - 1.0;
	x = sign(x) * (1.0 - (1.0 - abs(x)) * (1.0 - abs(x)));        // denser rows on the banks
	float s = s_of(UV.x);
	float h;
	vec2 at;
	float rho;
	float lobe;
	float toe;
	vec3 p = surface(s, x, h, at, rho, lobe, toe);
	// the normal is taken a little inside the rim and the tip, where the grid never collapses
	float sn = clamp(s, -NOSE * 0.96, len - 0.03);
	float xn = clamp(x, -0.97, 0.97);
	float h2;
	vec2 a2;
	float r2;
	float l2;
	float t2;
	vec3 ps = surface(sn + 0.03, xn, h2, a2, r2, l2, t2) - surface(max(sn - 0.03, -NOSE * 0.995), xn, h2, a2, r2, l2, t2);
	vec3 px = surface(sn, xn + 0.03, h2, a2, r2, l2, t2) - surface(sn, xn - 0.03, h2, a2, r2, l2, t2);
	vec3 n = cross(ps, px);
	n = dot(n, n) > 1e-16 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	v_at = at;
	v_sx = vec2(s + NOSE, rho);
	v_h = h;
	v_lobe = lobe;
	v_toe = toe;
	vec3 d0 = path_at(max(s - 0.35, 0.0)).xyz - path_at(max(s, 0.0) + 0.01).xyz;
	vec3 d1 = path_at(max(s, 0.0)).xyz - path_at(max(s, 0.0) + 0.35).xyz;
	v_bend = s > 0.35 && s < len - 0.4 ? smoothstep(0.05, 0.45, 1.0 - dot(normalize(d0.xz + 1e-5), normalize(d1.xz + 1e-5))) : 0.0;
	v_along = normalize(mat3(VIEW_MATRIX) * -ps + vec3(1e-6));
	v_across = normalize(mat3(VIEW_MATRIX) * px + vec3(1e-6));
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	v_nrm = NORMAL;
}

void fragment() {
	float d = v_sx.x;                  // metres behind the tip
	float sc = 0.50;
	vec3 nrm = normalize(v_nrm);
	// folds bow downstream, because the middle of a flow runs faster than its banks, and wander, so they never line up as stripes
	vec2 at = vec2(v_at.x * 1.55 + 0.16 * sin(v_at.y * 2.3 + seed), v_at.y + 0.62 * v_at.x * v_at.x + 0.09 * sin(v_at.x * 6.0 + v_at.y * 1.1 + seed));
	vec2 uv_ride = vec2(at.x * 1.25, (roll - at.y) * 0.55) * sc * 1.25 + seed * 0.37;       // drawn out along the flow
	vec2 uv_weld = vec2(at.x, travel - at.y) * sc * 0.92 + seed * 0.61;
	float weld = smoothstep(1.7, 2.9, d);
	// parallax: the crust stands a few centimetres proud of the melt
	vec3 v = normalize(VIEW);
	vec2 slide = vec2(dot(v, normalize(v_across)), dot(v, normalize(v_along))) / max(dot(v, nrm), 0.35);
	slide /= max(length(slide), 1.0);
	float proud = mix(textureLod(crust_tex, uv_ride, 3.0).r, textureLod(crust_tex, uv_weld, 3.0).r, weld) - 0.65;
	slide *= proud * 0.045 * sc;
	// fissures are read one mip sharper than the screen asks for: seen from the player's shoulder they must not average away
	vec2 dx = dFdx(uv_ride);
	vec2 dy = dFdy(uv_ride);
	vec4 cr = mix(textureGrad(crust_tex, uv_ride + slide, dx * 0.5, dy * 0.5),
			textureGrad(crust_tex, uv_weld + slide, dFdx(uv_weld) * 0.5, dFdy(uv_weld) * 0.5), weld);
	float far = smoothstep(0.012, 0.05, max(length(dx), length(dy)));
	vec4 skin = texture(crust_tex, uv_ride * 1.7 + 0.3);
	float grain = texture(detail_tex, uv_ride * 2.6).b;
	// ropes: the skin is pushed together behind the front, its folds hang downstream like cloth. They fade before they get finer than a pixel
	float bow = (roll - at.y) - 0.55 * v_at.x * v_at.x + 0.42 * (textureLod(crust_tex, uv_ride * 0.8 + 0.6, 4.0).b - 0.5) + 0.05 * (skin.r - 0.5);
	float wave = bow * 30.0 + 2.2 * sin(bow * 5.0 + v_at.x * 3.0);
	float ropes = 0.5 + 0.5 * sin(wave);
	ropes = mix(ropes, 0.5 + 0.5 * sin(wave * 2.3 + v_at.x * 9.0), 0.28);
	float rope_there = (1.0 - smoothstep(0.7, 2.4, fwidth(bow) * 30.0)) * smoothstep(0.25, 0.85, d) * (1.0 - smoothstep(1.9, 3.0, d));
	ropes = mix(0.5, ropes, rope_there);
	// --- crust cover = the part of the surface that has skinned over (the order map is equalised, so a threshold is an area)
	float cooled = 1.0 - smoothstep(0.0, 0.70, melt);              // the whole flow setting, from the simulation
	float front = mix(0.50, 0.24, grow);                            // starts as closed as the ball it was poured from
	float patch = textureLod(crust_tex, uv_weld * 0.42 + 0.29, 5.0).b;                          // whole stretches have closed already, others not yet
	float cover = mix(front, 0.64, smoothstep(0.7, 2.6, d));
	cover = mix(cover, 0.84, smoothstep(2.6, 6.0, d));
	cover += 0.75 * (patch - 0.5) * smoothstep(1.4, 2.4, d);
	cover += 0.05 * smoothstep(0.75, 1.0, v_sx.y) * smoothstep(1.0, 2.0, d) + 0.12 * (skin.b - 0.5);
	cover += 0.20 * (0.5 - ropes) - 0.22 * v_bend * (1.0 - smoothstep(0.45, 0.75, ropes));      // the skin tears between two folds, most of all in a bend
	cover -= 0.10 * (1.0 - v_lobe) * (1.0 - smoothstep(0.25, 0.8, d));                          // fresh melt wells up in the creases of the front
	cover = mix(cover, mix(0.84, 0.92, smoothstep(1.0, 3.5, d)), cooled);
	float residue = smoothstep(0.05, 0.60, heat);                   // set rock: fissures die from orange to dull red to black
	cover = min(mix(1.06, cover, smoothstep(0.0, 0.5, residue)), 1.06);
	float e = mix(0.105, 0.020, smoothstep(0.6, 2.4, d));
	float open = smoothstep(cover - e, cover + e, cr.g);
	open = mix(open, clamp(1.0 - cover, 0.0, 1.0) * 1.3, far * 0.6);
	float depth = clamp((cr.g - cover) / max(1.0 - cover, 0.10), 0.0, 1.0);
	// --- temperature of what is exposed: orange, amber only where the melt is deepest, red where a new skin forms
	float T = mix(0.66, 0.80, exp(-d * 0.55)) + 0.05 * (ropes - 0.5) + mix(0.18, 0.09, exp(-d * 0.8)) * depth - 0.11 * smoothstep(0.35, 0.85, skin.a) * (1.0 - depth) + 0.08 * (skin.b - 0.5);
	T += 0.08 * smoothstep(0.80, 1.0, depth) * (1.0 - smoothstep(1.0, 4.0, d));
	T = mix(T, T * 0.84, smoothstep(1.2, 4.0, d));
	T *= mix(0.78, 1.0, smoothstep(0.0, 0.55, melt)) * mix(0.45, 1.0, residue);
	vec3 em = vfx_blackbody(T) * open;
	// thin skin next to a fissure lets the heat through, and the plates themselves stay cherry red while there is melt under them
	float halo = smoothstep(cover - 0.30, cover, cr.g) * (1.0 - open);
	float under = 1.6 * residue * smoothstep(0.0, 0.5, melt) * (1.0 - 0.75 * smoothstep(0.8, 4.5, d));
	em += vfx_blackbody((0.20 + 0.20 * halo) * mix(0.55, 1.0, residue)) * (0.9 * halo + 0.75 * under * (0.35 + 0.65 * cr.b)) * (1.0 - open) * step(0.02, residue);
	// --- the first two metres have no plates and no cracks yet. The nose is open melt with a few rafts of skin drifting on it; behind it the skin closes,
	// and what is seen is its folds: dark crests, melt shining between them
	float young = (1.0 - smoothstep(1.75, 2.10, d + 1.5 * (patch - 0.5) + 0.35 * (cr.g - 0.5))) * smoothstep(0.25, 0.75, melt) * residue;
	float raft = 0.5 + 2.3 * (textureLod(crust_tex, vec2(uv_ride.x * 0.9, uv_ride.y * 1.3) + 0.17, 4.0).b - 0.5) + 0.30 * (cr.r - 0.65) + 0.25 * (skin.a - 0.5);
	float rim = smoothstep(0.74, 0.95, v_sx.y + 0.22 * (skin.b - 0.5)) * smoothstep(0.35, 0.9, d) * (1.0 - v_toe);       // the bank cools first
	float skinned = mix(0.17, 0.80, smoothstep(0.55, 1.9, d)) + 0.12 * (1.0 - grow) + 0.5 * rim;
	float bare = smoothstep(skinned - 0.10, skinned + 0.10, raft + 0.45 * (0.5 - ropes) * smoothstep(0.5, 1.2, d));
	// brightest where it is torn open, on the steep face of the front and between its lobes; the flatter crown already loses its glow
	float level = clamp(dot(nrm, normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0))), 0.0, 1.0);
	float melted = mix(0.85, 0.73, smoothstep(0.0, 1.5, d)) - 0.13 * smoothstep(0.35, 1.0, level) + 0.04 + 0.22 * (skin.a - 0.60) * (1.0 - 0.7 * rim) + 0.16 * (raft - 0.5) + 0.05 * (1.0 - v_lobe) * (1.0 - smoothstep(0.4, 1.0, d)) - 0.24 * smoothstep(0.35, 0.95, ropes) * rope_there + 0.05 * v_toe;
	float leather = 0.34 + 0.30 * (0.5 - ropes) + 0.10 * (skin.a - 0.5) * (1.0 - rim) + 0.10 * (cr.r - 0.6) - 0.12 * rim - 0.06 * smoothstep(1.0, 2.2, d);
	em = mix(em, vfx_blackbody(mix(leather, min(melted + 0.18 * (skin.b - 0.55) * (1.0 - smoothstep(0.6, 1.2, d)), 0.90), bare)), young);
	open = mix(open, bare, young);
	// the toe is chilled by the floor: red while it flows, a dark line of contact once it has set
	float foot = smoothstep(0.0, 0.055, v_h);
	em = mix(mix(em * 0.12, vfx_blackbody(0.46) * residue, 0.75 * smoothstep(0.1, 0.6, melt)), em, foot) * smoothstep(0.02, 0.25, residue);
	// --- crust body: basalt plates of different ages, raised above the melt; dust greys them only once they are cold
	float cold = 1.0 - residue;
	vec3 plate = mix(vec3(0.013, 0.012, 0.013), vec3(0.040, 0.036, 0.035), cr.b);
	plate *= 0.30 + 0.85 * smoothstep(0.15, 0.85, cr.r) + 0.40 * grain;
	plate = mix(plate, plate * 1.45 + vec3(0.005, 0.0045, 0.004), cold * 0.8);
	plate *= 1.0 - 0.82 * smoothstep(mix(0.72, 0.80, cold), mix(0.90, 0.95, cold), cr.g);   // gaps between plates stay dark when they close
	plate *= mix(0.25, 1.0, foot);
	ALBEDO = plate * (1.0 - open);
	EMISSION = em;
	float raise = mix(0.55 + 0.45 * cr.r + 0.06 * grain, 0.16 * skin.a, open);
	raise -= 0.40 * smoothstep(0.80, 0.97, cr.g) * (1.0 - open);
	raise += 1.3 * (ropes - 0.5) * mix(1.0, 0.6, open);
	NORMAL = vfx_bump(VERTEX, nrm, raise, mix(0.040, 0.055, smoothstep(0.8, 2.4, d)) * (1.0 - far * 0.6));
	ROUGHNESS = mix(0.84 + 0.10 * cr.b, 0.50, open);
	SPECULAR = mix(0.30, 0.12, open);       // melt shines by itself: the low sun must not bleach it to cream
}
