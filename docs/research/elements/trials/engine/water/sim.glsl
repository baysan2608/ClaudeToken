#[compute]
#version 450
// Sample A: position based water (double density relaxation) on the GPU. Six small steps in one file, chosen by pc.step.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) buffer P { vec4 pos[]; };      // xyz, w = place along the body 0 tail .. 1 tip
layout(set = 0, binding = 1, std430) buffer V { vec4 vel[]; };      // xyz, w = speed for the picture
layout(set = 0, binding = 2, std430) buffer Q { vec4 old[]; };      // xyz before the step, w density
layout(set = 0, binding = 3, std430) buffer N { vec4 nxt[]; };      // new xyz, w near density
layout(set = 0, binding = 4, std430) buffer H { int head[]; };
layout(set = 0, binding = 5, std430) buffer L { int link[]; };
layout(set = 0, binding = 6, std430) buffer S { vec4 sp[32]; };     // 16 spine points (xyz, radius), 16 velocities (xyz, hold 0..1)
layout(push_constant, std430) uniform PC { int step; int n; float dt; float h; float hold; float time; vec4 body; float rho0; float wide; float wild; float visc; } pc;
const int G = 32;
int cell(ivec3 c) { c &= G - 1; return (c.z * G + c.y) * G + c.x; }
vec4 at(float u, int o) { float f = clamp(u, 0.0, 1.0) * 15.0; int i = min(int(f), 14); return mix(sp[o + i], sp[o + i + 1], f - float(i)); }
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (pc.step == 0) { if (i < G * G * G) head[i] = -1; return; }
	if (i >= pc.n) return;
	if (pc.step == 1) {
		vec3 p = pos[i].xyz, v = vel[i].xyz;
		float u = pos[i].w;
		vec4 s = at(u, 0), sv = at(u, 16);
		vec3 tg = normalize(at(min(u + 0.04, 1.0), 0).xyz - at(max(u - 0.04, 0.0), 0).xyz + vec3(1e-5));
		// a band, not a rope: every particle has its place across it too; the same water covers far more of the picture
		float la = fract(float(i) * 0.754877) * 2.0 - 1.0, wd = pc.wide * 4.0 * u * (1.0 - u) * (0.35 + 1.3 * u) * sv.w;
		vec3 bi = vec3(0, 1, 0) - tg * tg.y + 0.25 * vec3(tg.z, 0, -tg.x); bi /= length(bi) + 1e-5;
		s.xyz += bi * la * wd + cross(tg, bi) * (1.0 - la * la) * wd * 0.45;
		vec3 d = s.xyz - p; float l = length(d) + 1e-6;
		// some of it hangs loose, falls behind and drips
		float loose = fract(float(i) * 0.569840);
		float k = pc.hold * sv.w * (loose < pc.wild ? 0.10 + 0.5 * loose / pc.wild : 1.0);
		// held: pulled to the line only from outside its radius, carried along with it, turning about it like a rope
		vec3 a = vec3(0, -9.81, 0) * (1.0 - 0.94 * k);
		a += k * (d / l) * max(l - s.w * 0.55, 0.0) * 420.0;
		a += k * (sv.xyz + cross(tg, -d / l) * 1.1 - v) * 15.0;
		v += a * pc.dt;
		float m = length(v); if (m > 16.0) v *= 16.0 / m;
		old[i].xyz = p; p += v * pc.dt;
		vec2 c = p.xz - pc.body.xy; float r = length(c);           // a person: water does not go through
		if (p.y < 1.85 && r < pc.body.z) p.xz = pc.body.xy + c / (r + 1e-6) * pc.body.z;
		p.y = max(p.y, 0.006);
		pos[i].xyz = p;
		int id = cell(ivec3(floor(p / pc.h)));
		link[i] = atomicExchange(head[id], int(i));
		return;
	}
	vec3 p = pos[i].xyz; ivec3 b = ivec3(floor(p / pc.h));
	if (pc.step == 2) {
		float r1 = 0.0, r2 = 0.0; int cnt = 0;
		for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++)
			for (int j = head[cell(b + ivec3(x, y, z))]; j >= 0 && cnt < 160; j = link[j]) { cnt++;
				float q = 1.0 - distance(pos[j].xyz, p) / pc.h;
				if (q > 0.0 && j != int(i)) { r1 += q * q; r2 += q * q * q; } }
		old[i].w = r1; nxt[i].w = r2;
		return;
	}
	if (pc.step == 3) {
		vec3 dp = vec3(0), dv = vec3(0); float ws = 0.0; int cnt = 0;
		float ri = clamp(old[i].w / pc.rho0 - 1.0, -0.35, 1.5), ni = nxt[i].w / (pc.rho0 * 0.5);
		for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++)
			for (int j = head[cell(b + ivec3(x, y, z))]; j >= 0 && cnt < 160; j = link[j]) { cnt++;
				if (j == int(i)) continue;
				vec3 e = p - pos[j].xyz; float l = length(e), q = 1.0 - l / pc.h;
				if (q <= 0.0) continue;
				float rj = clamp(old[j].w / pc.rho0 - 1.0, -0.35, 1.5), nj = nxt[j].w / (pc.rho0 * 0.5);
				dp += e / (l + 1e-5) * pc.h * (0.020 * (ri + rj) * q + 0.024 * (ni + nj) * q * q);
				dv += (vel[j].xyz - vel[i].xyz) * q; ws += q; }
		float m = length(dp); if (m > 0.2 * pc.h) dp *= 0.2 * pc.h / m;
		nxt[i].xyz = p + dp + dv / (ws + 1.0) * pc.visc * pc.dt;
		return;
	}
	// step 4: the way it went is the speed it has
	vec3 q = nxt[i].xyz; q.y = max(q.y, 0.006);
	vec3 v = (q - old[i].xyz) / pc.dt;
	if (q.y < 0.012) v.xz *= 1.0 - 2.5 * pc.dt;
	vel[i] = vec4(v, mix(vel[i].w, length(v), 0.3)); pos[i].xyz = q;
}
