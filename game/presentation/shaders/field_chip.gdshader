// Rock chips, clods, ice shards, cinders and wind-blown leaves: one MultiMesh of 20-triangle fragments with
// closed-form ballistics and three bounces. Opaque, lit, casts shadows.
// kind 0 stone, 1 clod (rough earth), 2 ice, 3 hot stone (glow cools with age), 4 leaf / grit (flutters).
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_col;
varying vec3 v_k;      // x life phase, y kind, z seed
varying vec3 v_obj;

vec3 rot(vec3 v, vec3 ax, float a) {
	return v * cos(a) + cross(ax, v) * sin(a) + ax * dot(ax, v) * (1.0 - cos(a));
}

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float k = age / life;
	float kind = INSTANCE_CUSTOM.z;
	float seed = INSTANCE_CUSTOM.w;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float size = MODEL_MATRIX[1].x * (1.0 - smoothstep(0.82, 1.0, k));
		vec3 sc = vec3(0.75 + 0.6 * field_hash(seed, 1.0), 0.7 + 0.5 * field_hash(seed, 2.0), 0.7 + 0.6 * field_hash(seed, 3.0));
		if (kind > 1.5 && kind < 2.5) {
			sc = vec3(0.55, 1.5 + 0.8 * seed, 0.35);      // splinters
		}
		Flight f;
		vec3 ax = normalize(vec3(field_hash(seed, 4.0), field_hash(seed, 5.0), field_hash(seed, 6.0)) - 0.5 + vec3(0.001));
		float ang;
		if (kind > 3.5) {
			sc = vec3(1.0, 0.07, 0.42);
			f = field_drift(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, age);
			float w = seed * 30.0 + age * 6.0;
			f.pos += vec3(sin(w), 0.5 * sin(w * 1.7), cos(w * 0.8)) * 0.12 * min(age * 2.0, 1.0);
			float land = smoothstep(MODEL_MATRIX[2].y + 0.10, MODEL_MATRIX[2].y + 0.01, f.pos.y);
			f.pos.y = max(f.pos.y, MODEL_MATRIX[2].y + 0.012);
			ang = (seed * 6.28 + age * MODEL_MATRIX[2].z) * (1.0 - land);
		} else {
			float rest = kind > 0.5 && kind < 1.5 ? 0.18 : 0.38;
			f = field_bounce(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, max(MODEL_MATRIX[2].x, 1.0), MODEL_MATRIX[2].y + size * 0.42, rest, age);
			ang = seed * 6.28 + f.spin * MODEL_MATRIX[2].z;
		}
		vec3 p = rot(VERTEX * sc * size, ax, ang) + f.pos;
		vec3 n = rot(normalize(NORMAL / sc), ax, ang);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
		v_obj = MODEL_MATRIX[3].xyz * 0.37;
		v_obj += normalize(n) * 0.11 + vec3(UV, 0.0);
		v_col = COLOR.rgb;
		v_k = vec3(k, kind, seed);
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	vec4 d = texture(detail_tex, v_obj.xy + v_obj.zx * 0.6);
	float kind = v_k.y;
	vec3 c = v_col * (0.62 + 0.76 * d.a) * (0.75 + 0.5 * d.b);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	if (kind > 1.5 && kind < 2.5) {
		float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
		ALBEDO = v_col * (0.55 + 0.45 * d.b);
		EMISSION = v_col * (0.10 + 0.30 * f);
		ROUGHNESS = 0.12;
		SPECULAR = 0.8;
	} else if (kind > 2.5 && kind < 3.5) {
		float T = 0.78 * exp(-v_k.x * 3.4) * (0.7 + 0.5 * d.a);
		EMISSION = vfx_blackbody(T) * 1.15;
		ALBEDO = c * 0.5;
	} else if (kind > 3.5) {
		ROUGHNESS = 0.8;
		BACKLIGHT = v_col * 0.4;
	}
}
