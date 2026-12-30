// The face at work (game/presentation/anim/fighter_face.gd). A handful of soft pushes on the rest pose, in metres, the same handles tools/blender/faces.py
// uses for the sculpts; the normals follow. Place: x to the character's left, y up from 1.6 m, z forward.

void push_face(inout vec3 d, inout vec3 bend, vec3 at, vec3 n, vec3 centre, vec3 r, vec3 way) {
	vec3 q = (at - centre) / r;
	float w = exp(-dot(q, q));
	d += way * w;
	bend += 2.0 * q / r * (w * dot(way, n));          // minus the slope of w times the push along the normal
}

void bend_face(inout vec3 vertex, inout vec3 normal, vec3 rest, vec4 a, vec4 b, mat3 turn) {
	if (rest.z < 0.0) return;
	float s = rest.x < 0.0 ? -1.0 : 1.0;
	vec3 p = vec3(abs(rest.x), rest.yz);
	vec3 n = normalize(transpose(turn) * normal);
	n.x *= s;
	float side = 1.0 + b.y * s;                        // 0 .. 2: more on one side than on the other
	vec3 d = vec3(0.0);
	vec3 bend = vec3(0.0);
	float down = max(a.x, 0.0);
	float up = max(-a.x, 0.0);
	push_face(d, bend, p, n, vec3(0.014, 0.051, 0.090), vec3(0.016, 0.011, 0.03), vec3(-0.0030, -0.0050, 0.0016) * down + vec3(-0.0004, 0.0052, 0.0006) * up);
	push_face(d, bend, p, n, vec3(0.040, 0.053, 0.078), vec3(0.018, 0.011, 0.03), vec3(0.0, -0.0026, 0.0004) * down + vec3(0.0, 0.0030, 0.0) * up);
	push_face(d, bend, p, n, vec3(0.032, 0.0245, 0.080), vec3(0.017, 0.0070, 0.03), vec3(0.0, 0.0019, 0.0006) * a.y);
	push_face(d, bend, p, n, vec3(0.032, 0.0425, 0.080), vec3(0.017, 0.0050, 0.03), vec3(0.0, -0.0013, 0.0004) * a.y);
	push_face(d, bend, p, n, vec3(0.040, 0.0010, 0.070), vec3(0.018, 0.015, 0.03), vec3(0.0004, 0.0024, 0.0022) * (a.y * 0.6 + max(a.w, 0.0) * 0.7 * side));
	push_face(d, bend, p, n, vec3(0.0245, -0.0345, 0.083), vec3(0.012, 0.012, 0.03), vec3(0.0052, 0.0066, -0.0026) * max(a.w, 0.0) * side + vec3(0.0006, 0.0052, 0.0) * min(a.w, 0.0));
	push_face(d, bend, p, n, vec3(0.013, -0.0260, 0.095), vec3(0.010, 0.0085, 0.03), vec3(0.0006, 0.0036, 0.0004) * b.x);
	// the jaw swings on its hinge below the ears; from the lower lip down to where the chin becomes neck
	float jaw = smoothstep(-0.0340, -0.0415, p.y) * smoothstep(-0.112, -0.080, p.y) * smoothstep(-0.005, 0.055, p.z) * smoothstep(0.075, 0.030, p.x);
	d += vec3(0.0, -0.0135, -0.0045) * jaw * a.z;
	push_face(d, bend, p, n, vec3(0.0, -0.0300, 0.096), vec3(0.015, 0.005, 0.02), vec3(0.0, 0.0016, 0.0) * a.z);
	d.x *= s;
	n += bend;
	n.x *= s;
	vertex += turn * d;
	normal = normalize(turn * n);
}

// What the mesh is too coarse for: the inside of the mouth, the teeth, the lines.
void paint_face(inout vec3 base, inout float ao, inout vec2 bump, vec3 rest, vec4 a, vec4 b) {
	if (rest.z < 0.03) return;
	float x = abs(rest.x);
	float side = 1.0 + b.y * sign(rest.x);
	float wide = 0.0225 + 0.002 * a.w;
	float along = clamp(1.0 - x * x / (wide * wide), 0.0, 1.0);
	float gape = clamp(a.z + 0.35 * b.x, 0.0, 1.0);
	float mid = -0.0368;
	float tall = 0.0034 * sqrt(along) * smoothstep(0.02, 0.35, gape);
	float inside = smoothstep(0.0007, -0.0007, abs(rest.y - mid) - tall) * step(0.0002, tall);
	float row = 0.0030 * smoothstep(0.0, 0.45, along) * clamp(0.35 + b.x, 0.0, 1.0);       // how much of the upper row is bared
	float tooth = smoothstep(mid + tall - row - 0.0004, mid + tall - row + 0.0004, rest.y) * smoothstep(0.05, 0.30, along);
	float gap = 0.80 + 0.20 * smoothstep(0.0, 0.0009, abs(mod(x, 0.0074) - 0.0037));
	vec3 mouth = mix(vec3(0.045, 0.014, 0.012), vec3(0.36, 0.31, 0.25) * gap * (0.45 + 0.55 * along), tooth);
	base = mix(base, mouth, inside);
	ao = mix(ao, 0.75, inside);
	bump *= 1.0 - inside;
	// between the brows, across the forehead, from the nose to the corners of the mouth
	float frown = exp(-pow((x - 0.0068) / 0.0011, 2.0)) * smoothstep(0.034, 0.041, rest.y) * smoothstep(0.063, 0.052, rest.y) * max(a.x, 0.0);
	float brow = exp(-pow((mod(rest.y - 0.004 * cos(rest.x * 60.0), 0.010) - 0.005) / 0.0011, 2.0)) * smoothstep(0.066, 0.072, rest.y) * smoothstep(0.098, 0.090, rest.y) * smoothstep(0.045, 0.030, x) * max(-a.x, 0.0);
	float t = clamp((-0.012 - rest.y) / 0.024, 0.0, 1.0);
	float cheek = exp(-pow((x - mix(0.0185, 0.0310, t * t * 0.6 + t * 0.4)) / 0.0017, 2.0)) * smoothstep(0.0, 0.25, t) * smoothstep(1.0, 0.75, t) * clamp(max(a.w, 0.0) * side + b.x, 0.0, 1.0);
	float line = clamp(0.40 * frown + 0.22 * brow + 0.30 * cheek, 0.0, 0.6);
	base *= 1.0 - line * vec3(0.80, 1.0, 1.0);
	ao *= 1.0 - 0.5 * line;
}
