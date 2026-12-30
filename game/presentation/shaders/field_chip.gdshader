// Rock chips, clods, ice shards, cinders and wind-blown leaves: one MultiMesh of 20-triangle fragments with
// closed-form ballistics and three bounces. Opaque, lit, casts shadows. In the last bounces a fragment turns onto the nearer of its two flat
// faces and lies at that height; when its time is over it goes into the ground, at its full size.
// kind 0 stone, 1 clod (rough earth), 2 ice, 3 hot stone (glow cools with age), 4 leaf / grit (flutters), 5 leaf and 6 grit in a whirl.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_col;
varying vec3 v_k;      // x age, y kind, z seed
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
		float size = MODEL_MATRIX[1].x * (kind > 3.5 ? 1.0 - smoothstep(0.90, 1.0, k) : 1.0);
		vec3 sc = vec3(0.80 + 0.6 * field_hash(seed, 1.0), 0.50 + 0.35 * field_hash(seed, 2.0), 0.75 + 0.6 * field_hash(seed, 3.0));      // y: the thin way
		if (kind > 1.5 && kind < 2.5) {
			sc = vec3(0.55, 0.35, 1.5 + 0.8 * seed);      // splinters
		}
		Flight f;
		vec3 ax = normalize(vec3(field_hash(seed, 4.0), field_hash(seed, 5.0), field_hash(seed, 6.0)) - 0.5 + vec3(0.001));
		float ang;
		vec3 lay = vec3(1.0, 0.0, 0.0);      // the last turn: about this,
		float lay_by = 0.0;                  // ... by this much
		if (kind > 4.5) {
			bool leaf = kind < 5.5;
			sc = leaf ? vec3(1.0, 0.07, 0.42) : sc;
			f.pos = field_whirl(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].x, MODEL_MATRIX[1].z, MODEL_MATRIX[2].z, age);
			// it lets go of them: they are flung off and flutter or drop to the floor
			float off = max(age - life * (0.55 + 0.25 * seed), 0.0);
			vec3 way = normalize(vec3(f.pos.x - MODEL_MATRIX[3].x - MODEL_MATRIX[0].x, 0.0, f.pos.z - MODEL_MATRIX[3].z - MODEL_MATRIX[0].z) + 1e-4);
			f.pos += way * off * 1.6 - vec3(0.0, (leaf ? 1.1 : 5.0) * off + (leaf ? 0.6 : 4.0) * off * off, 0.0);
			f.pos.y = max(f.pos.y, MODEL_MATRIX[2].y + 0.012);
			ang = seed * 6.28 + age * (leaf ? 7.0 : 15.0) * step(MODEL_MATRIX[2].y + 0.02, f.pos.y);
		} else if (kind > 3.5) {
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
			if (f.settle > 0.0) {
				vec3 w = rot(vec3(0.0, 1.0, 0.0), ax, ang);
				float side = w.y < 0.0 ? -1.0 : 1.0;
				lay = normalize(cross(w, vec3(0.0, side, 0.0)) + vec3(1e-5, 0.0, 0.0));
				float s = smoothstep(0.0, 1.0, f.settle);
				lay_by = acos(clamp(w.y * side, -1.0, 1.0)) * s * 0.96;          // (nothing lies quite level)
				f.pos.y += s * size * (0.62 * sc.y - 0.42 - 0.05);
			}
			f.pos.y -= smoothstep(life - 1.0, life, age) * size * 1.3 * sc.y;
		}
		vec3 p = rot(rot(VERTEX * sc * size, ax, ang), lay, lay_by) + f.pos;
		vec3 n = rot(rot(normalize(NORMAL / sc), ax, ang), lay, lay_by);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
		v_obj = MODEL_MATRIX[3].xyz * 0.37;
		v_obj += normalize(n) * 0.11 + vec3(UV, 0.0);
		v_col = COLOR.rgb;
		v_k = vec3(age, kind, seed);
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
		float T = 0.78 * exp(-v_k.x * 2.1) * (0.7 + 0.5 * d.a);
		EMISSION = vfx_blackbody(T) * 1.15;
		ALBEDO = c * 0.5;
	} else if (kind > 3.5 && kind < 5.5) {
		ROUGHNESS = 0.8;
		BACKLIGHT = v_col * 0.4;
	}
}
