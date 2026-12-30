// Holes torn into the paving (GroundBreak): what the floor shader shows instead of flat stone. Included by env_ground_core.
// A hole is a rounded bowl of earth on a line (a point for a stone, 2 m for a wall) under the flagstones that were lifted off it; where those lay the
// sand bed is bare, SLAB below the surface. The slabs themselves are a mesh (ground_slab.gdshader).
const int PITS = 6;                  // as GroundBreak.MAX ...
const int PIT_BOXES = 20;            // ... and GroundBreak.PIECES
uniform vec4 pit_at[6];              // x, z, radius of the bowl (m), how far open 0..1
uniform vec4 pit_way[6];             // cos, sin of the line's yaw, half its length (m), reach squared
uniform vec4 pit_box[120];           // the flagstones that are off: min x, z, max x, z; twenty to a hole
uniform int pit_boxes[6];            // how many of the twenty
uniform float pit_dig[6];            // m its bowl is deep
uniform int pit_mate[6];             // the hole whose bowl runs into this one (a furrow out of its trench), -1: none
uniform int pits = 0;                // slots in use

float pit_lump(vec2 q) {
	vec2 k = q * 11.0;
	return sin(k.x + 1.7 * sin(k.y * 0.8)) * sin(k.y * 1.3 + 1.1 * sin(k.x * 0.7));
}

bool pit_bare(int i, vec2 w) {
	for (int k = 0; k < pit_boxes[i]; k++) {
		vec4 b = pit_box[i * PIT_BOXES + k];
		if (w.x > b.x && w.y > b.y && w.x < b.z && w.y < b.w) return true;
	}
	return false;
}

// How far from the border of the flagstone that lay there, in 6 cm.
float pit_within(int i, vec2 w) {
	float d = 0.0;
	for (int k = 0; k < pit_boxes[i]; k++) {
		vec4 b = pit_box[i * PIT_BOXES + k];
		vec2 e = min(w - b.xy, b.zw - w);
		d = max(d, min(e.x, e.y));
	}
	return min(d / 0.06, 1.0);
}

// 0 at the rim of the bowl .. 1 in its middle
float pit_deep(int i, vec2 w) {
	vec2 q = w - pit_at[i].xy;
	q = vec2(q.x * pit_way[i].x + q.y * pit_way[i].y, q.y * pit_way[i].x - q.x * pit_way[i].y);
	q.x -= clamp(q.x, -pit_way[i].z, pit_way[i].z);
	return 1.0 - smoothstep(0.30, 1.0, length(q) / pit_at[i].z + 0.09 * pit_lump(w * 0.8));
}

// Height of the ground (m).
float pit_height(int i, vec2 w) {
	if (!pit_bare(i, w)) return 0.0;
	float lump = pit_lump(w);
	float bowl = pit_deep(i, w);
	float dug = pit_dig[i] * bowl;
	if (pit_mate[i] >= 0) {
		float other = pit_deep(pit_mate[i], w);
		dug = max(dug, pit_dig[pit_mate[i]] * other);
		bowl = max(bowl, other);
	}
	return (-SLAB - 0.008 * (1.0 + lump) * (1.0 - bowl) - dug * (1.0 + 0.15 * lump)) * pit_at[i].w;
}

// Whether the look along `v` at the floor point `w` goes into hole `i`; where it ends, and how the light finds that place.
bool pit_look(int i, vec2 w, vec3 v, inout vec3 hit, inout vec3 n, inout float occ, inout float key) {
	if (!pit_bare(i, w)) return false;
#if ENV_TIER == 0
	float flat_deep = pit_deep(i, w);
	if (pit_mate[i] >= 0) flat_deep = max(flat_deep, pit_deep(pit_mate[i], w));
	hit = vec3(w.x, -SLAB - 0.10 * flat_deep, w.y);
	occ = mix(0.62, 0.22, flat_deep);
	key = mix(0.45, 0.10, flat_deep);
	return true;
#else
	float deep = max(pit_dig[i], pit_mate[i] >= 0 ? pit_dig[pit_mate[i]] : 0.0);
	float most = SLAB * 1.3 + deep * 1.15;
	vec2 run = v.xz / max(-v.y, 0.10);
	float z0 = 0.0;
	float z1 = most;
	for (int k = 1; k <= 12; k++) {
		float z = most * float(k) / 12.0;
		if (pit_height(i, w + run * z) >= -z) { z1 = z; break; }
		z0 = z;
	}
	for (int k = 0; k < 4; k++) {
		float z = (z0 + z1) * 0.5;
		if (pit_height(i, w + run * z) >= -z) z1 = z; else z0 = z;
	}
	vec2 at = w + run * z1;
	hit = vec3(at.x, -z1, at.y);
	const float NEXT = 0.018;
	vec2 g = vec2(pit_height(i, at + vec2(NEXT, 0.0)) - pit_height(i, at - vec2(NEXT, 0.0)), pit_height(i, at + vec2(0.0, NEXT)) - pit_height(i, at - vec2(0.0, NEXT))) / (2.0 * NEXT);
	g = clamp(g, vec2(-2.5), vec2(2.5));
	n = normalize(vec3(-g.x, 1.0, -g.y));
	vec2 s = sun_dir.xz / max(sun_dir.y, 0.2);
	mediump float lit = 1.0;
	for (int k = 1; k <= 5; k++) {
		float up = z1 * float(k) / 5.0;
		lit = min(lit, 1.0 - smoothstep(0.0, 0.025, pit_height(i, at + s * up) + z1 - up));
	}
	key = lit;
	occ = mix(0.95, 0.14, clamp(z1 / max(most, 0.45), 0.0, 1.0)) * mix(0.82, 1.0, pit_within(i, at));
	return true;
#endif
}
