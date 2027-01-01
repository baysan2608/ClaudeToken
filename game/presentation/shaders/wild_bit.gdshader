// Clods, stones and splinters thrown about in the open land (WildBits): each flies, bounces twice and lies until it sinks into the ground, all of it
// worked out here. col 0 velocity, col 1 size and spin axis, col 2 height of the ground where it comes down, gravity, glow. COLOR: its colour,
// a: how long it is in proportion. CUSTOM: birth, life, seed, whether it is water (1: a drop that is gone when it lands).
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;

varying mediump vec3 v_a;
varying mediump vec3 v_e;
varying mediump vec4 v_air;
varying mediump vec2 v_uv2;

mat3 turned(vec3 k, float a) {
	float s = sin(a);
	float c = cos(a);
	float i = 1.0 - c;
	return mat3(vec3(c + k.x * k.x * i, k.y * k.x * i + k.z * s, k.z * k.x * i - k.y * s),
		vec3(k.x * k.y * i - k.z * s, c + k.y * k.y * i, k.z * k.y * i + k.x * s),
		vec3(k.x * k.z * i + k.y * s, k.y * k.z * i - k.x * s, c + k.z * k.z * i));
}

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	if (age >= 0.0 && age < life) {
		vec3 v0 = MODEL_MATRIX[0].xyz;
		float size = MODEL_MATRIX[1].x;
		float floor_y = MODEL_MATRIX[2].x + size * 0.3;
		float g = MODEL_MATRIX[2].y;
		vec3 p0 = MODEL_MATRIX[3].xyz;
		float y0 = max(p0.y - floor_y, 0.0);
		float vh = sqrt(max(v0.y * v0.y + 2.0 * g * y0, 0.0));
		float t1 = (v0.y + vh) / g;
		vec3 p;
		float spun = age;
		if (age < t1) {
			p = p0 + v0 * age - vec3(0.0, 0.5 * g * age * age, 0.0);
		} else {
			float r = age - t1;
			vec2 h = v0.xz * 0.45;
			float vy = vh * 0.30;
			p = vec3(p0.x + v0.x * t1, floor_y, p0.z + v0.z * t1);
			float d1 = 2.0 * vy / g;
			if (r < d1) {
				p += vec3(h.x * r, vy * r - 0.5 * g * r * r, h.y * r);
				spun = t1 + r * 0.6;
			} else {
				p.xz += h * d1 + h * 0.4 * (1.0 - exp(-(r - d1) * 5.0)) * 0.3;
				spun = t1 + d1 * 0.6;
			}
			p.y = max(p.y, wild_ground(p.xz) + size * 0.25);
			p.y -= size * 1.6 * smoothstep(life - 1.2, life, age);
			if (INSTANCE_CUSTOM.w > 0.5) size = 0.0;
		}
		vec3 axis = normalize(vec3(sin(seed * 51.0), cos(seed * 37.0), sin(seed * 23.0 + 1.0)) + 1e-3);
		mat3 turn = turned(axis, seed * 20.0 + spun * (3.0 + 9.0 * fract(seed * 7.3)));
		vec3 form = VERTEX * vec3(1.0, COLOR.a, 1.0 - 0.3 * fract(seed * 13.7));
		vec3 n = turn * NORMAL;
		vec3 w = p + turn * form * size;
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		v_air = wild_air(w, cam);
		v_a = COLOR.rgb;
		float glow = MODEL_MATRIX[2].z * exp(-age * 0.9);
		v_e = v_a * (wild_ambient(n) + shadow_fill) + vec3(3.2, 0.62, 0.06) * glow;
		if (INSTANCE_CUSTOM.w > 0.5) v_e += env_sky_gradient(reflect(normalize(w - cam), n)) * 0.5;
		v_uv2 = VERTEX.xz * 0.4 + seed;
		VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	mediump float g = texture(grunge_tex, v_uv2).r;
	ALBEDO = v_a * (0.6 + 0.8 * g) * v_air.a;
	EMISSION = v_e * (0.6 + 0.8 * g) * v_air.a + v_air.rgb;
	ROUGHNESS = 0.9;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * (clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * 0.31831);
}
