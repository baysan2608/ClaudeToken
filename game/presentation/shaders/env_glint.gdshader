// Small lights that belong to an hour: dew on the copings of a clear morning, moths round the lamps and embers out of the kilns at night. One MultiMesh a
// court, all of it in the vertex shader. Instance origin = where it belongs; INSTANCE_CUSTOM = (three chances, kind: 0 dew, 1 moth, 2 ember).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 dew = vec3(2.8, 2.5, 2.0);
uniform vec3 moth = vec3(1.0, 0.74, 0.44);
uniform vec3 ember = vec3(2.4, 0.52, 0.05);

varying mediump vec3 v_c;
varying mediump float v_kind;

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	vec3 p = MODEL_MATRIX[3].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float d = distance(p, eye);
	vec2 size;
	if (id.w < 0.5) {                  // a drop shows the sun only to a lens that stands just right: it lights up and goes out as one walks
		vec3 look = (p - eye) / d;
		float turn = dot(look, normalize(id.xyz - 0.5)) * 95.0 + id.x * 40.0 + TIME * 0.35;
		float s = max(sin(turn), 0.0);
		s *= s; s *= s;
		size = vec2(0.0019 * d + 0.004) * (0.7 + 0.6 * id.y);
		v_c = dew * s * s * (0.5 + 0.8 * id.z) * (1.0 - smoothstep(20.0, 34.0, d));
	} else if (id.w < 1.5) {           // round the lamp in loops that never close, wings beating
		float t = TIME * (1.1 + 0.9 * id.x) + id.y * 50.0;
		float r = 0.20 + 0.30 * id.z + 0.12 * sin(t * 1.7);
		vec3 off = vec3(sin(t * 2.3 + sin(t * 1.1) * 1.4) * r, 0.16 * sin(t * 3.1 + id.x * 9.0) + 0.10 * sin(t * 1.3), cos(t * 1.9 + sin(t * 0.7) * 1.8) * r);
		p += off;
		size = vec2(0.030 * (0.25 + 0.75 * abs(sin(TIME * 34.0 + id.y * 20.0))), 0.017) * (0.8 + 0.4 * id.z);
		size = max(size, vec2(0.0019 * d));
		v_c = moth * (1.0 - smoothstep(0.25, 0.75, length(off))) * (1.0 - smoothstep(16.0, 28.0, d));
	} else {                           // out of the mouth, up the draught, dying on the way
		float life = fract(TIME * (0.26 + 0.20 * id.y) + id.x);
		vec3 into = -normalize(vec3(p.x, 0.0, p.z) * step(vec3(12.0), abs(p)) + vec3(1e-4));
		p += into * (0.3 + 1.2 * id.z) * sqrt(life) + vec3(sin(life * 9.0 + id.y * 30.0) * 0.16 * life, (0.7 + 2.3 * id.y) * life, cos(life * 7.0 + id.z * 30.0) * 0.16 * life);
		size = vec2(0.011 + 0.0029 * d) * (1.0 - 0.5 * life);
		v_c = ember * mix(vec3(1.0), vec3(0.7, 0.35, 0.2), life) * smoothstep(0.0, 0.08, life) * (1.0 - life) * (1.0 - life);
	}
	vec2 e = step(vec2(15.3), abs(eye.xz)) * sign(eye.xz);
	vec2 o = step(vec2(15.2), abs(MODEL_MATRIX[3].xz)) * sign(MODEL_MATRIX[3].xz);
	if (dot(e, o) > 0.5) v_c = vec3(0.0);      // that side of the court has sunk before the lens
	v_kind = id.w;
	vec3 q = p + right * VERTEX.x * size.x + up * VERTEX.y * size.y;
	POSITION = max(v_c.r, v_c.g) < 0.01 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
}

void fragment() {
	mediump vec2 u = UV * 2.0 - 1.0;
	mediump float r = dot(u, u);
	ALBEDO = v_c;
	ALPHA = max(1.0 - r, 0.0) * (v_kind > 0.5 && v_kind < 1.5 ? 1.0 : max(1.0 - r, 0.0));
}
