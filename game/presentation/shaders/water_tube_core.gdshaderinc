// The skin of a body of water (vfx/water_body.gd): one static mesh shaped here from up to 20 masses along a line. Every mass has a chord: the way
// the water is spread out there, from a thick rolled lead to a thin hem. Short chord: a heavy band. Long chord: a sheet that thins, tears into
// holes and runs out into threads. The cross-section keeps its area whatever the shape, so the drawn water is as much as there is.
//   mesh (WaterBody.skin_mesh): UV = (along 0..1, round the section 0..1), UV2.x = 0 for the body, 1.. for the threads that hang off the hem
#include "res://presentation/shaders/water_surface.gdshaderinc"
const int MASSES = 20;
uniform vec4 node[20];         // xyz world, w = area of the section (m2)
uniform vec4 chord[20];        // xyz lead -> hem (m), w = how torn 0..1, + 2 when the link to the next mass is broken
uniform float arc[20];          // m along the water (its own length, not the way it is stretched just now)
uniform int count = 2;
uniform float flow = 0.0;       // s, for what runs over the skin
uniform float seed = 0.0;
uniform float frozen = 0.0;
uniform float froth = 1.0;      // how much of its foam it keeps: scraps that have left the body are drops, not lumps of white
uniform float bold = 0.0;       // 0 .. 1, water that is only seen for a moment (thrown, or running along the floor): it takes more of the light and foams at its rims
uniform float burst = 0.0;      // 0 .. 1, it has just struck somebody: thin, torn and white with air, no longer a body that takes light
uniform float iced = 1000.0;     // m along the water from where on it is ice (a lance that freezes from its tip back)

varying vec2 v_uv;              // metres along, share of the chord
varying float v_thick;
varying float v_tear;
varying float v_lean;
varying float v_thread;
varying vec3 v_along;

struct Place {
	vec3 at;
	vec3 to;       // chord
	vec3 way;      // along the line
	float area;
	float tear;
	float cap;     // 0 at a closed end .. 1
	float past;    // m past the last mass of a piece, with the sign of `way`
	float s;
};

bool broken(int i) {      // between mass i and i + 1
	return i < 0 || i >= count - 1 || chord[i].w > 1.5;
}

// The quads between the last ring of one piece and the first of the next: one mesh is all of them, so these span the air between the two.
bool between(float u, float rings) {
	float i = floor(u * rings);
	int a = int(floor(i / rings * float(count)));
	int b = int(floor((i + 1.0) / rings * float(count)));
	return a != b && broken(a);
}

// How far a section is a sheet (1) and not a band (0).
float lean_of(float wide, float area) {
	float r = sqrt(area * 0.32);
	return smoothstep(3.6, 8.0, wide / max(r, 0.002));
}

Place place_at(float u) {
	Place o;
	float f = clamp(u, 0.0, 1.0) * float(count) - 0.5;       // every mass owns half a link to either side; past an end or a break this is its cap
	int i = int(floor(f));
	float t = f - float(i);
	int b = clamp(i, 0, count - 1);
	int c = clamp(i + 1, 0, count - 1);
	vec3 pb = node[b].xyz;
	vec3 pc = node[c].xyz;
	vec3 pa = broken(b - 1) ? pb : node[max(b - 1, 0)].xyz;
	vec3 pd = broken(c) ? pc : node[min(c + 1, count - 1)].xyz;
	if (broken(i)) {
		bool first = t < 0.5;
		int m = first ? b : c;
		float k = first ? t * 2.0 : (1.0 - t) * 2.0;           // 0 at the mass .. 1 at its tip
		o.area = node[m].w;
		o.to = chord[m].xyz;
		o.tear = fract(chord[m].w * 0.5) * 2.0;
		vec3 w = first ? pb - pa : pd - pc;
		float l = length(w);
		o.way = l > 1e-3 ? w / l : normalize(cross(o.to, vec3(0.31, 0.95, 0.05)) + vec3(1e-4));
		float r = max(sqrt(o.area * 0.32) * 1.7, mix(0.42, 0.20, lean_of(length(o.to), o.area)) * length(o.to));
		o.at = (first ? pb : pc) + o.way * r * k * (first ? 1.0 : -1.0);
		o.cap = sqrt(max(1.0 - k * k, 0.0));
		o.past = r * k * (first ? 1.0 : -1.0);
		o.s = arc[m] + r * k * (first ? 1.0 : -1.0);
	} else {
		vec3 q = 0.5 * (2.0 * pb + (pc - pa) * t + (2.0 * pa - 5.0 * pb + 4.0 * pc - pd) * t * t + (3.0 * pb - pa - 3.0 * pc + pd) * t * t * t);
		vec3 w = 0.5 * ((pc - pa) + 2.0 * (2.0 * pa - 5.0 * pb + 4.0 * pc - pd) * t + 3.0 * (3.0 * pb - pa - 3.0 * pc + pd) * t * t);
		float e = t * t * (3.0 - 2.0 * t);
		o.at = q;
		o.way = normalize(w + vec3(1e-5));
		o.area = mix(node[b].w, node[c].w, e);
		o.to = mix(chord[b].xyz, chord[c].xyz, e);
		o.tear = mix(fract(chord[b].w * 0.5), fract(chord[c].w * 0.5), e) * 2.0;
		o.cap = 1.0;
		o.past = 0.0;
		o.s = mix(arc[b], arc[c], t);
	}
	return o;
}

// Soft uneven -0.5 .. 0.5, one lump per unit: no kinks in it, so none in the skin.
float lumps(vec2 q) {
	q *= TAU;
	return 0.21 * sin(q.x + 1.3 * sin(q.y * 0.71 + 0.9)) + 0.17 * sin(q.y * 1.13 - 1.1 * sin(q.x * 0.63 + 2.1)) + 0.12 * sin(q.x * 1.71 + q.y * 1.37 + 4.0);
}

// Point of the skin; x: 0 lead .. 1 hem, side: -1 .. 1 (0 = in the sheet)
vec3 skin(Place o, float x, float side, out float thick, out float lean) {
	float wide = max(length(o.to), 1e-3);
	vec3 c = o.to / wide;
	wide = max(wide, 0.9 * sqrt(o.area));                // (a chord that turns over passes through nothing: never thicker than round)
	lean = lean_of(wide, o.area);
	float torn = smoothstep(0.05, 0.30, o.tear);
	// a run of water is never even: swells travel along it, and the hem has long and short places
	float swell = lumps(vec2(o.s * 0.55 - flow * 0.22, 0.17 + seed));
	float neck = lumps(vec2(o.s * 1.25 - flow * 0.55, 0.71 + seed * 1.3));
	float bent = o.s + 0.10 * swell;
	// (a band has long rags only: short ones on it are thorns)
	float ragged = lumps(vec2(o.s * mix(1.1, 1.9, lean) + seed, 0.63 - flow * 0.10)) + 0.7 * lumps(vec2(bent * mix(2.3, 4.7, lean), 0.21 + seed)) + 0.35 * lean * lumps(vec2(bent * 9.1, seed - flow * 0.3));
	// a sheet runs out in tongues: a few long ones, between them it is short. A torn band does so too, only less.
	float tongue = 0.42 + 2.3 * pow(clamp(0.5 + 0.62 * ragged, 0.0, 1.0), 3.0);
	float body = 1.0 + 0.85 * swell + 0.75 * neck + 0.50 * ragged;
	wide *= mix(body, tongue, max(lean, 0.45 * torn));
	vec3 n = normalize(cross(o.way, c) + vec3(1e-5));
	float t0 = o.area / (wide * mix(0.785, 0.393, lean)) * (1.0 + 0.55 * swell + 0.5 * neck);
	float edge = sqrt(max(x * (1.0 - x), 0.0)) * 2.0;
	thick = t0 * edge * mix(1.0, 1.0 - x, lean);
	// A band is a rope of two or three strands that lie round each other: ridges and furrows along it, one turn in a metre or so. Nothing on it may
	// run straight across: that would be the rings of a hose.
	float round_ = atan(side * edge, 1.0 - 2.0 * x);
	float turn = o.s * 5.5 + 3.0 * neck - flow * 1.1 + seed * 6.0;
	float rope = (0.30 * cos(2.0 * round_ + turn) + 0.24 * cos(3.0 * round_ - 0.6 * turn + 1.7) + 0.10 * cos(5.0 * round_ + 1.4 * turn)) * (0.75 + 0.9 * swell) * (1.0 - lean);
	float slant = lumps(vec2(o.s * 1.1 - flow * 0.5 + x * 1.5 + 0.3 * side, x * 1.7 - o.s * 0.9 + 0.4 * side + seed)) + 0.6 * lumps(vec2(o.s * 1.9 + flow * 0.7 - x * 2.3, x * 2.6 + o.s * 1.7 - 0.7 * side + seed));
	float fine = lumps(vec2(o.s * 2.9 - flow * 0.9 + x * 1.5 + 0.3 * side, x * 1.7 - o.s * 1.9 + 0.4 * side + seed)) + 0.6 * lumps(vec2(o.s * 4.7 + flow * 1.3 - x * 2.3, x * 2.6 + o.s * 3.7 - 0.7 * side + seed));
	fine = mix(slant, fine, max(lean, torn * 0.6));
	float flutter = (lumps(vec2(o.s * 0.9 + seed, x * 0.30 - flow * 0.55)) * 0.55 + lumps(vec2(o.s * 2.3, x * 0.7 - flow * 0.9 + seed)) * 0.25) * x * wide * mix(0.25, 0.75, lean);
	float dent = lumps(vec2(o.s * 0.9 + 0.5 * side - flow * 0.3, x * 0.8 + side * 0.31 + seed)) * t0 * 0.55 * edge * (1.0 - 0.7 * lean);
	dent += fine * (0.007 + 0.10 * t0) * edge;
	// thrown water is all humps and hollows, as deep as it is thick
	flutter += smoothstep(0.02, 0.20, o.tear) * lean * (fine * 0.055 + lumps(vec2(o.s * 8.3 - x * 3.0 + seed, x * 4.1 + o.s * 5.0 + flow * 2.0)) * 0.030) * edge;
	thick *= o.cap * (1.0 + rope);
	// an end runs out in tongues, never in a round knob
	float reach = 0.35 + 2.2 * pow(clamp(0.5 + 0.9 * lumps(vec2(x * 1.35 + seed * 2.0, o.s * 0.2 - flow * 0.15)), 0.0, 1.0), 2.0);
	vec3 p = o.at + o.way * (o.past * (reach - 1.0)) + c * ((x - mix(0.5, 0.10, lean)) * wide * mix(1.0, o.cap, 0.85) * (1.0 + 0.8 * rope));
	p -= o.way * x * wide * 0.9 * torn * (1.0 - lean) * o.cap * (0.7 + ragged);                    // and they trail along it
	return p + n * (side * (0.5 * thick + dent * abs(side) * o.cap) + flutter * o.cap);
}

vec3 body_point(float u, float a, out Place o, out float thick, out float lean, out float x) {
	o = place_at(u);
	x = 0.5 - 0.5 * cos(a);
	return skin(o, x, sign(sin(a)) * min(1.0, abs(sin(a)) * 1e3), thick, lean);
}

// Thin water beside the thick. Off the hem of a sheet: a thread as long as it is torn, that ends in a drop. In a band: strings that leave the rope,
// run beside it and come back, and a drip here and there.
vec3 thread_point(float id, float k, float a, out float r, out Place o) {
	float h1 = fract(sin(id * 12.9898 + seed * 3.7) * 43758.5453);
	float h2 = fract(h1 * 97.13 + 0.17);
	float u0 = (id - 0.5 + 0.7 * (h1 - 0.5)) / 14.0;
	o = place_at(u0);
	float thick;
	float lean;
	float band = 1.0 - lean_of(length(o.to), o.area);
	bool string = mod(id, 2.0) < 0.5 && band > 0.5;
	vec3 at;
	vec3 c;
	vec3 n;
	if (string) {
		float drift = fract(h2 + flow * (0.10 + 0.10 * h1));                      // it comes and goes
		o = place_at(u0 + (k - 0.5) * (0.07 + 0.09 * h2));
		c = o.to / max(length(o.to), 1e-3);
		n = normalize(cross(o.way, c) + vec3(1e-5));
		float turn = o.s * 5.0 + id * 2.4 + 1.3 * flow;
		float off = sin(k * PI);
		float big = sqrt(o.area);
		at = o.at + (c * cos(turn) * 0.95 + n * sin(turn) * 0.55) * big * (0.40 + off * (0.60 + 1.4 * h2 * sin(drift * PI)));
		r = (0.0050 + 0.0110 * h1) * (0.35 + 0.65 * off) * sin(drift * PI) * o.cap * band * (1.0 + 0.45 * sin(k * 17.0 + id * 4.0 - flow * 5.0));
		c = o.way;
		n = normalize(cross(c, vec3(0.31, 0.93, 0.19)));
		lean = 0.0;
	} else {
		float under = o.to.y < 0.0 ? 0.86 : 0.14;
		vec3 root = skin(o, mix(under, 0.86, 1.0 - band), 0.0, thick, lean);
		float wide = length(o.to);
		float loose = max(lean, 0.7 * smoothstep(0.10, 0.35, o.tear));
		c = normalize(mix(vec3(0.0, -0.05, 0.0), o.to, lean) + vec3(1e-5));
		float drip = 0.34 * h2 * smoothstep(0.25, 1.0, fract(flow * (0.7 + 0.8 * h1) + h2));
		float l = mix(drip, min(wide, 0.42) * (0.25 + 0.95 * h2 * h2) * smoothstep(0.03, 0.30, o.tear) * step(0.25, h1), loose) * o.cap;
		n = normalize(cross(o.way, c) + vec3(1e-5));
		float s = k * l;
		at = root + c * s + (n * lumps(vec2(s * 1.3 - flow * 0.5, id * 0.137)) + o.way * lumps(vec2(id * 0.211, s * 1.1 - flow * 0.4))) * 0.5 * s;
		r = (0.0035 + 0.0055 * h2) * (1.0 - 0.55 * k + 1.15 * smoothstep(0.70, 0.90, k)) * sqrt(max(1.0 - smoothstep(0.90, 1.0, k), 0.0)) * smoothstep(0.02, 0.10, l);
		r *= 1.0 + 0.5 * sin(k * 23.0 + id * 4.0 - flow * 9.0) * k;
	}
	return at + (n * cos(a) + normalize(cross(c, n) + vec3(1e-5)) * sin(a)) * r;
}

vec3 shape(vec2 uv, float id, out Place o, out float thick, out float lean, out float x) {
	float a = uv.y * TAU;
	if (id < 0.5) {
		return body_point(uv.x, a, o, thick, lean, x);
	}
	float r;
	vec3 p = thread_point(id, uv.x, a, r, o);
	thick = r * 2.0;
	lean = 0.0;
	x = 0.5;
	return p;
}

#ifndef SHADOW_ONLY
void vertex() {
	Place o;
	Place q;
	float th;
	float ln;
	float x;
	float t1;
	float l1;
	float x1;
	vec3 p = shape(UV, UV2.x, o, th, ln, x);
	float du = UV2.x < 0.5 ? 0.006 : 0.03;
	vec3 pu = shape(vec2(min(UV.x + du, 1.0), UV.y), UV2.x, q, t1, l1, x1) - shape(vec2(max(UV.x - du, 0.0), UV.y), UV2.x, q, t1, l1, x1);
	vec3 pa = shape(vec2(UV.x, UV.y + 0.02), UV2.x, q, t1, l1, x1) - shape(vec2(UV.x, UV.y - 0.02), UV2.x, q, t1, l1, x1);
	vec3 n = cross(pa, pu);
	n = dot(n, n) > 1e-16 ? normalize(n) : normalize(o.to + vec3(1e-4));
	v_uv = vec2(o.s, x * max(length(o.to), 0.02));
	v_thick = th;
	v_tear = o.tear + 0.55 * (1.0 - o.cap) * smoothstep(0.02, 0.15, o.tear);       // its ends are torn, not rounded off
	v_lean = ln * mix(1.0, x, sqrt(max(o.cap, 0.0)));
	v_thread = min(UV2.x, 1.0);
	v_along = normalize(mat3(VIEW_MATRIX) * o.way);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	if (v_thread < 0.01 && between(UV.x, 120.0)) {
		discard;
	}
	vec3 v = normalize(-VERTEX);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	// the skin runs with the water: along the line in a band, from lead to hem in a sheet
	vec2 q = v_uv * vec2(1.0, 0.8) + vec2(-flow * 0.30 * (1.0 - v_lean), -flow * 0.55 * v_lean) + seed;
	vec4 a = texture(tear_tex, q.yx * vec2(2.4, 0.85), -0.5);
	vec4 b = texture(tear_tex, q.yx * vec2(4.6, 2.7) + vec2(0.11, 0.37 - flow * 0.4), -1.2);
	float cut = v_tear * 0.92 + v_lean * (0.18 + 0.60 * v_lean) - 0.02 + 0.16 * burst * (1.0 - v_lean);
	float left = a.b - cut * (1.0 - v_thread);
	float px = fwidth(a.b) + 0.02;
	float al = smoothstep(0.0, px, left + 0.5 * px);
	if (al < 0.02) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.22, left);
	float fr = max(smoothstep(1.0 - frozen, 1.25 - frozen, 0.25 + 0.5 * a.b + 0.4 * b.a) * step(0.001, frozen),
			smoothstep(-0.05, 0.03, v_uv.x - iced + 0.08 * (a.b - 0.5)));
	n0 = normalize(mix(n0, floor(n0 * 2.2 + 0.5) + n0 * 0.35, fr * 0.85));                  // ice breaks the round into faces
	n0 = normalize(n0 - v_along * dot(v_along, n0) * 0.80 * (1.0 - v_lean) * (1.0 - fr));      // (no swell of a band shines as a bar across it)
	vec3 along = normalize(v_along - n0 * dot(v_along, n0) + vec3(1e-5));
	vec3 across = cross(n0, along);
	// held, the skin is smooth and swells slowly; thrown and torn it is broken all over
	float calm = (1.0 - smoothstep(0.10, 0.34, v_tear + 0.4 * v_lean)) * (1.0 - burst);
	vec2 sl = mix(1.0, 0.70, calm) * ((a.gr - 0.5) * (1.1 + 1.1 * rim + 0.8 * v_lean) + (b.gr - 0.5) * (1.0 + 0.6 * v_lean) * (1.0 - 0.5 * calm));
	vec3 n = normalize(n0 + (along * sl.x + across * sl.y) * mix(1.0, 0.35, v_thread));
	float web = 0.02 + 2.3 * pow(smoothstep(0.10, 1.0, a.b * 0.75 + b.b * 0.25), 4.0);        // the film is a few millimetres: as good as clear
	float thick = v_thick * mix(mix(0.55 + 0.9 * a.b, 0.10 + 1.25 * a.b * a.b + 0.55 * b.b, 1.0 - smoothstep(0.10, 0.34, v_tear)), web, v_lean) + 0.008 * rim;       // a sheet is a web of threads with a film between them
	float foam = rim * smoothstep(0.25, 0.8, v_tear + 0.5 * v_lean) * 0.42 + smoothstep(0.30, 0.9, v_tear) * 0.30 + 0.22 * v_thread
			+ 0.42 * smoothstep(0.06, 0.35, v_tear) * mix(smoothstep(0.20, 0.80, b.a), 0.10 + 0.9 * smoothstep(0.72, 0.95, a.b), clamp((-VERTEX.z - 3.0) / 6.0, 0.0, 1.0));      // fast water is full of air, in streaks
	thick *= 1.0 + 1.1 * bold * (1.0 - 0.7 * v_lean);
	foam += bold * 0.50 * rim * (0.35 + 0.65 * b.a);
	foam += v_lean * (0.55 * smoothstep(0.02, 0.30, web) * (0.30 + 0.70 * b.a) + 0.30 * rim) * smoothstep(0.02, 0.12, v_tear);          // what one sees of it: its threads, white with air, and its torn edge
	foam = min(foam * mix(froth, 1.0, 0.5 * bold), mix(0.40, 1.0, froth)) * (1.0 - 0.85 * calm);
	foam = max(foam, burst * (1.9 * smoothstep(0.34, 0.70, 0.6 * a.b + 0.4 * b.a) * (0.45 + 0.55 * b.a) + 1.1 * rim));
	thick = mix(thick, min(thick, 0.010), burst);
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), thick, foam, mix(b.a, a.a, clamp((-VERTEX.z - 3.0) / 6.0, 0.0, 1.0)),
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	// half frozen in the hands: it goes white and dull from within
	vec3 ice = vec3(0.66, 0.80, 0.88) * (0.26 + 0.42 * sun_color * sunlit * clamp(dot(n, normalize(mat3(VIEW_MATRIX) * sun_dir)) * 0.7 + 0.3, 0.0, 1.0));
	ALBEDO = mix(w.rgb, ice, fr * 0.80);
	ALPHA = max(w.a, fr) * al;
}
#endif
