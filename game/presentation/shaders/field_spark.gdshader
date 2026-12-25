// Embers, metal/stone sparks, electric sparks and heat motes: quads stretched along their screen-space
// velocity. Embers cover what is behind them (premultiplied) and keep their orange against a bright court; the rest adds light. COLOR.rgb = colour at birth, COLOR.a = brightness.
// kind 0 ember (black-body cooling, flutters), 1 spark (hard, bounces), 2 mote (soft, slow).
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

varying vec2 v_uv;
varying vec3 v_col;
varying float v_soft;
varying float v_cover;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float k = age / life;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float kind = INSTANCE_CUSTOM.z;
		float seed = INSTANCE_CUSTOM.w;
		vec3 p0 = MODEL_MATRIX[3].xyz;
		Flight f;
		if (kind > 0.5 && kind < 1.5) {
			f = field_bounce(p0, MODEL_MATRIX[0].xyz, max(MODEL_MATRIX[2].x, 0.5), MODEL_MATRIX[2].y + 0.01, 0.42, age);
		} else {
			f = field_drift(p0, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, age);
			float w = seed * 50.0 + age * (5.0 + 5.0 * seed);
			vec3 fl = vec3(sin(w), sin(w * 0.7 + 1.0) * 0.5, cos(w * 1.1)) * MODEL_MATRIX[2].z;
			f.pos += fl * min(age, 0.6);
			f.pos.y = max(f.pos.y, MODEL_MATRIX[2].y + 0.012);
		}
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, k);
		vec3 vp = (VIEW_MATRIX * vec4(f.pos, 1.0)).xyz;
		vec3 vv = mat3(VIEW_MATRIX) * f.vel;
		vec2 d = vv.xy;
		float sp = length(d);
		d = sp > 0.05 ? d / sp : vec2(0.0, 1.0);
		float stretch = kind > 1.5 ? 0.012 : (kind < 0.5 ? 0.012 : 0.022);     // embers are crumbs, not lines
		// never thinner than about a pixel: distant sparks dim instead of aliasing
		float px = -vp.z * 0.0016;
		float w2 = max(size, px);
		float dim = clamp(size / w2, 0.25, 1.0);
		float len = w2 + min(sp * stretch, 0.45);
		vec2 c = VERTEX.xy * 2.0;
		vp.xy += d * c.y * len + vec2(-d.y, d.x) * c.x * w2;
		vp.z += 0.02;
		v_uv = c;
		float tw = 0.75 + 0.25 * sin(seed * 90.0 + age * (30.0 + 30.0 * seed));
		vec3 col = COLOR.rgb;
		float fade = 1.0 - smoothstep(0.55, 1.0, k);
		float show = tw * fade * dim * smoothstep(0.0, 0.04, k);
		if (kind < 0.5) {   // cooling: amber -> orange -> dull red
			col = vfx_blackbody(mix(0.92, 0.42, smoothstep(0.0, 0.9, k)));
			v_col = col * show * min(0.6 + 0.2 * COLOR.a, 1.1);
			v_cover = show * 0.85;
		} else {
			v_col = col * COLOR.a * show * expo;
			v_cover = 0.0;
		}
		v_soft = kind > 1.5 ? 1.0 : 0.0;
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

void fragment() {
	float x = v_uv.x * v_uv.x;
	float y = v_uv.y * v_uv.y;
	float tail = 0.35 + 0.65 * smoothstep(-1.0, 0.7, v_uv.y);           // a hot head and a tail that thins to nothing
	float body = exp(-x * 5.0 / (tail * tail)) * (1.0 - smoothstep(0.45, 1.0, v_uv.y)) * smoothstep(-1.0, 0.5, v_uv.y);
	float d = max(1.0 - x - y, 0.0);
	float a = mix(body, d * d, v_soft);
	a *= 1.0 - smoothstep(0.85, 1.0, max(abs(v_uv.x), abs(v_uv.y)));
	ALBEDO = v_col * a;
	ALPHA = v_cover * a;
}
