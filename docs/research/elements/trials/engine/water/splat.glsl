#[vertex]
#version 450
layout(set = 0, binding = 0, std430) readonly buffer P { vec4 pos[]; };
layout(set = 0, binding = 1, std430) readonly buffer V { vec4 vel[]; };
layout(set = 0, binding = 2, std430) readonly buffer Q { vec4 old[]; };
layout(push_constant, std430) uniform PC { mat4 m; vec4 k; vec4 kx; } pc;  // clip of the cut-out; k = half size x, y in clip*w, radius m
layout(location = 0) out vec2 c; layout(location = 1) out vec3 zs;
void main() {
	vec2 q = vec2[6](vec2(-1,-1), vec2(1,-1), vec2(1,1), vec2(-1,-1), vec2(1,1), vec2(-1,1))[gl_VertexIndex];
	vec4 p = pc.m * vec4(pos[gl_InstanceIndex].xyz, 1.0);
	c = q; float s1 = 0.36 + 0.66 * smoothstep(0.15, 1.9, old[gl_InstanceIndex].w);   // alone in the air: a small drop
	zs = vec3(p.w, vel[gl_InstanceIndex].w, 0.5 + 0.5 * s1);
	// stretched along its flight, like a drop in a photograph
	vec4 v = pc.m * vec4(vel[gl_InstanceIndex].xyz, 0.0);
	vec2 d = v.xy / pc.k.xy; float s = length(d) + 1e-5; d /= s; float st = 1.0 + min(s * 0.07, 0.9);
	q = d * q.x * st + vec2(-d.y, d.x) * q.y / sqrt(st);
	gl_Position = vec4(p.xy + q * pc.k.xy * pc.k.z * s1, 0.5 * p.w, p.w);
	// the matrix handed in already has the picture the right way up for the target
}
#[fragment]
#version 450
layout(location = 0) in vec2 c; layout(location = 1) in vec3 zs; layout(location = 0) out vec4 o;
layout(push_constant, std430) uniform PC { mat4 m; vec4 k; vec4 kx; } pc;
void main() {
	float r = dot(c, c); if (r > 1.0) discard;
	float w = (1.0 - r) * (1.0 - r);
	o = vec4(w * pc.k.w * zs.z, w * zs.x, w * zs.y, w);
}
