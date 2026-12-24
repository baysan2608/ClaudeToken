// Held globe of water: a sphere with real oscillation modes, a strong lens (the scene behind appears flipped and
// magnified), bright sun caustic on the far side, slow internal swirl and drifting bubbles.
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float flow = 0.0;
uniform float wobble = 1.0;         // oscillation amplitude
uniform vec3 stretch = vec3(0.0);   // object-space elongation from acceleration
uniform float frozen = 0.0;

varying vec3 v_obj;

vec3 globe(vec3 d) {
	float t = flow;
	float m2 = (1.5 * d.y * d.y - 0.5) * sin(t * 5.1);
	float m2b = (d.x * d.x - d.z * d.z) * sin(t * 4.3 + 1.0);
	float m3 = d.x * d.y * d.z * 3.0 * sin(t * 7.3 + 2.0);
	float rip = sin(dot(d, vec3(7.0, 4.0, 5.0)) + t * 6.0) * 0.25 + sin(dot(d, vec3(-5.0, 9.0, 3.0)) - t * 7.5) * 0.18;
	float r = 1.0 + wobble * (0.075 * m2 + 0.055 * m2b + 0.06 * m3 + 0.030 * rip);
	vec3 p = d * r;
	p += stretch * dot(p, stretch) ;
	return p;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	vec3 t = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 b = cross(d, t);
	vec3 p = globe(d);
	vec3 pt = globe(normalize(d + t * 0.06));
	vec3 pb = globe(normalize(d + b * 0.06));
	vec3 n = normalize(cross(pt - p, pb - p));
	NORMAL = dot(n, d) < 0.0 ? -n : n;
	VERTEX = p;
	v_obj = d;
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	vec2 u1 = vec2(atan(v_obj.z, v_obj.x) * 0.31831, v_obj.y * 0.55);
	vec4 a = texture(flow_tex, v_obj.xy * 0.42 + vec2(flow * 0.05, -flow * 0.09));
	vec4 b = texture(flow_tex, v_obj.zy * 0.60 + vec2(-flow * 0.07, flow * 0.05));
	vec2 rip = (a.rg + b.rg - 1.0) * 0.26;
	vec3 n = normalize(n0 + vec3(rip, 0.0));
	float nv = clamp(dot(n0, v), 0.0, 1.0);
	// internal swirl seen deeper in the volume (parallax toward the centre)
	vec2 in_uv = v_obj.xy * 0.33 - n0.xy * 0.20 + vec2(flow * 0.03, flow * 0.02);
	vec4 deep = texture(flow_tex, in_uv + (a.rg - 0.5) * 0.12);
	float bub = smoothstep(0.92, 0.98, texture(flow_tex, v_obj.xy * 1.7 - n0.xy * 0.5 + vec2(0.0, -flow * 0.22)).b) * nv;
	float foam = bub * 0.30;
	vec4 w = water_shade(n, v, SCREEN_UV, 0.25 + 0.75 * nv, 0.24 * (1.0 - 0.45 * nv), foam, deep.a * (0.4 + nv),
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	// frost creeping over the surface while it freezes
	float fr = smoothstep(1.0 - frozen, 1.15 - frozen, a.b * 0.6 + b.a * 0.3 + 0.15) * step(0.001, frozen);
	ALBEDO = mix(w.rgb, vec3(0.78, 0.88, 0.94) * (0.55 + 0.45 * n0.y), fr * 0.8);
	ALPHA = max(w.a, fr);
}
