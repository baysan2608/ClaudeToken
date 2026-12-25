// Ice: opaque, flat facets, with a fake interior: fracture veils and hairline cracks sampled at two depths behind the
// surface (parallax), frost gathering on edges and up-facing faces, cold light passing through thin parts.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;     // R veils, G frost, B clouding, A hairlines
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
uniform float grow = 1.0;       // 0..1 crystals push out while freezing
uniform float melt = 0.0;       // rounds and wets the surface
uniform float seed = 0.0;

varying vec3 v_p;
varying vec3 v_n;

void vertex() {
	float k = smoothstep(0.0, 1.0, grow);
	VERTEX *= mix(vec3(0.55), vec3(1.0), k);
	VERTEX = mix(VERTEX, normalize(VERTEX) * 0.62, melt * 0.6);
	v_p = VERTEX;
	v_n = NORMAL;
}

vec4 tri(vec3 p, vec3 w) {
	return texture(ice_tex, p.zy) * w.x + texture(ice_tex, p.xz) * w.y + texture(ice_tex, p.xy) * w.z;
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n = normalize(NORMAL);
	vec3 on = normalize(v_n);
	vec3 w = pow(abs(on), vec3(4.0));
	w /= w.x + w.y + w.z;
	mat3 to_obj = transpose(mat3(VIEW_MATRIX * MODEL_MATRIX));
	vec3 vo = normalize(to_obj * v);
	vec3 p = v_p * 0.48 + seed;
	vec4 s0 = tri(p, w);
	vec4 s1 = tri((v_p - vo * 0.22) * 0.55 + seed + 0.31, w);
	vec4 s2 = tri((v_p - vo * 0.50) * 0.40 + seed + 0.67, w);
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - nv, 3.0);
	vec3 deep = mix(vec3(0.030, 0.120, 0.170), vec3(0.10, 0.27, 0.33), s2.b);
	vec3 c = deep;
	c += vec3(0.42, 0.62, 0.68) * s2.r * 0.35;
	c = mix(c, vec3(0.62, 0.80, 0.86), s1.r * 0.38 + s1.a * 0.55);
	float up = clamp((INV_VIEW_MATRIX * vec4(n, 0.0)).y, 0.0, 1.0);
	float frost = clamp(s0.g * (0.30 + 0.65 * up) + s0.a * 0.55 + fres * 0.35 - melt * 0.6, 0.0, 1.0);
	c = mix(c, vec3(0.80, 0.88, 0.92), frost * 0.75);
	// sun leaking through the crystal
	vec3 lv = normalize(mat3(VIEW_MATRIX) * sun_dir);
	float back = pow(clamp(dot(v, -lv) * 0.5 + 0.5, 0.0, 1.0), 2.0) * (1.0 - nv * 0.5);
	ALBEDO = c;
	EMISSION = (vec3(0.05, 0.17, 0.20) * back + vec3(0.02, 0.05, 0.06) * (0.4 + s1.r)) * sun_color * 0.6 + vec3(0.30, 0.38, 0.46) * fres * 0.35;
	ROUGHNESS = mix(0.10, 0.62, frost) * (1.0 - 0.5 * melt);
	SPECULAR = 0.7;
}
