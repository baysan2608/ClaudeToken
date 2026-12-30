#[compute]
#version 450
// Live fire: a small two-dimensional flow (velocity, heat, soot) solved every frame on the GPU. Steps chosen by pc.step.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D src;       // velocity m/s (rg), heat, soot
layout(set = 0, binding = 1) uniform sampler2D aux;       // r pressure, g divergence, b curl
layout(set = 0, binding = 2, rgba16f) uniform restrict writeonly image2D dst;
layout(push_constant, std430) uniform PC { int step; float dt; float cell; float time; vec4 jet; vec4 jet2; } pc;  // jet: x, y in metres, direction; jet2: speed, radius, on, seconds since the blow
void main() {
	ivec2 i = ivec2(gl_GlobalInvocationID.xy), sz = textureSize(src, 0);
	if (any(greaterThanEqual(i, sz))) return;
	vec2 t = 1.0 / vec2(sz), uv = (vec2(i) + 0.5) * t;
#define S(o) textureLod(src, uv + vec2(o) * t, 0.0)
#define A(o) textureLod(aux, uv + vec2(o) * t, 0.0)
	vec4 o = vec4(0);
	if (pc.step == 0) {                                      // carried along, cooled, lifted, fed
		vec2 v = S(ivec2(0)).xy;
		vec2 b = uv - v * pc.dt * t / pc.cell, m = uv - v * 0.5 * pc.dt * t / pc.cell;
		b = uv - textureLod(src, m, 0.0).xy * pc.dt * t / pc.cell;
		o = textureLod(src, b, 0.0);
		float cl = A(ivec2(1,0)).b, cr = A(ivec2(-1,0)).b, cu = A(ivec2(0,1)).b, cd = A(ivec2(0,-1)).b, c = A(ivec2(0)).b;
		vec2 g = vec2(abs(cl) - abs(cr), abs(cu) - abs(cd)); g /= length(g) + 1e-3;
		o.xy += vec2(g.y, -g.x) * c * pc.cell * 9.0 * pc.dt * 6.0;   // keeps the curls a coarse grid would lose
		o.y += o.z * 7.5 * pc.dt; o.xy *= 1.0 - 0.35 * pc.dt;
		// small eddies the grid would lose, stronger where it burns, carried along with the jet
		vec2 w0 = vec2(i) * pc.cell; float tm = pc.time;
		o.y += o.z * sin(w0.x * 31.0 - tm * 190.0 + sin(w0.y * 43.0 + tm * 21.0) * 1.7) * 26.0 * pc.dt;
		o.x += o.z * sin(w0.y * 37.0 + tm * 33.0 + sin(w0.x * 27.0 - tm * 150.0) * 1.9) * 18.0 * pc.dt;
		float burn = o.z; o.z = max(o.z - (1.15 + 1.7 * burn * burn * burn) * pc.dt, 0.0); o.w = max(o.w + (burn > 0.12 && burn < 0.5 ? 0.9 : 0.0) * pc.dt - 0.5 * o.w * pc.dt, 0.0);
		vec2 p = vec2(uv.x, uv.y) * vec2(sz) * pc.cell - pc.jet.xy, d = pc.jet.zw; float along = dot(p, d), ac = dot(p, vec2(-d.y, d.x));
		float r = pc.jet2.y; float k = pc.jet2.z * smoothstep(r, r * 0.3, abs(ac)) * smoothstep(-0.03, 0.02, along) * smoothstep(0.16, 0.05, along);
		float w = 0.70 + 0.50 * sin(pc.time * 47.0 + ac * 75.0) * sin(pc.time * 31.0 + ac * 40.0);
		o.x += pc.jet2.z * (d.x * 5.5 - o.x) * exp(-ac * ac / 0.0676) * clamp(1.0 - o.z * 2.0, 0.0, 1.0) * exp(-pc.jet2.w * 4.0) * 0.35;   // the blow drives air ahead of the fire: no mushroom
		o = mix(o, vec4(d * pc.jet2.x + vec2(-d.y, d.x) * sin(pc.time * 23.0) * 1.8, 1.25 * w, 0.0), clamp(k, 0.0, 1.0));
	} else if (pc.step == 1) {                               // divergence and curl
		vec2 l = S(ivec2(-1,0)).xy, r = S(ivec2(1,0)).xy, d = S(ivec2(0,-1)).xy, u = S(ivec2(0,1)).xy;
		// hot gas swells: the source of a flame's puffs
		float swell = max(S(ivec2(0)).z - 0.6, 0.0) * 1.6;
		o = vec4(A(ivec2(0)).r * 0.8, 0.5 * (r.x - l.x + u.y - d.y) * pc.cell - swell * pc.cell * pc.cell, (r.y - l.y - u.x + d.x) * 0.5 / pc.cell, 0.0);
	} else if (pc.step == 2) {                               // pressure, one relaxation
		vec4 a = A(ivec2(0)); o = a; o.r = (A(ivec2(-1,0)).r + A(ivec2(1,0)).r + A(ivec2(0,-1)).r + A(ivec2(0,1)).r - a.g) * 0.25;
		if (i.x == 0 || i.y == sz.y - 1 || i.x == sz.x - 1) o.r = 0.0;
	} else {                                                 // the flow after the pressure pushed back
		o = S(ivec2(0)); o.xy -= 0.5 * vec2(A(ivec2(1,0)).r - A(ivec2(-1,0)).r, A(ivec2(0,1)).r - A(ivec2(0,-1)).r) / pc.cell;
		if (i.y == 0) o.y = max(o.y, 0.0);
	}
	imageStore(dst, i, o);
}
