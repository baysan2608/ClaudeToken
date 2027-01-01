// Flames on grass and trees of the open land (WildFires), one upright card each, turned about its own axis towards the lens. COLOR.r how hard it burns,
// COLOR.g a number of its own, COLOR.b how wide it is for its height.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 storm = vec4(0.0);

varying vec2 v_uv;
varying mediump vec3 v_how;
varying mediump vec4 v_air;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float high = MODEL_MATRIX[1].y;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 to = cam.xz - foot.xz;
	to /= max(length(to), 0.01);
	vec3 side = vec3(to.y, 0.0, -to.x);
	float up = UV.y;
	vec3 w = foot + side * VERTEX.x * high * COLOR.b + vec3(0.0, up * high, 0.0);
	float t = TIME * 1.7 + COLOR.g * 30.0;
	w.xz += vec2(0.92, -0.39) * up * up * high * (0.22 + 0.10 * sin(t * 1.3));
	if (storm.w > 0.0) {
		vec2 d = storm.xy - foot.xz;
		float r = length(d);
		vec2 n = d / max(r, 1.0);
		w.xz += (vec2(n.y, -n.x) + n) * up * up * high * 0.7 * storm.w * (1.0 - smoothstep(0.1 * storm.z, storm.z * 1.6, r));
	}
	w += normalize(cam - w) * 0.35;
	v_uv = vec2(VERTEX.x + 0.5, up);
	v_how = COLOR.rgb;
	v_air = wild_air(w, cam);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	POSITION = COLOR.r < 0.02 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float t = TIME + v_how.g * 17.0;
	float up = v_uv.y;
	vec2 p = vec2((v_uv.x - 0.5) * v_how.b, up);
	mediump vec4 a = texture(grunge_tex, vec2(p.x * 0.50 + v_how.g * 5.0, up * 0.30 - t * 0.55));
	mediump vec4 b = texture(grunge_tex, vec2(p.x * 1.25 - v_how.g * 3.0, up * 0.75 - t * 1.05));
	float x = (v_uv.x - 0.5) * 2.0 + (a.g - 0.5) * 0.9 * up;
	// several tongues stand side by side, each as high as it just is, and their tips tear off
	mediump float tongue = texture(grunge_tex, vec2(x * v_how.b * 0.24 + v_how.g * 7.0, t * 0.17)).r * 0.65 + texture(grunge_tex, vec2(x * v_how.b * 0.62 + v_how.g * 2.0, t * 0.31)).g * 0.5;
	mediump float top = (0.10 + 1.05 * smoothstep(0.28, 0.86, tongue)) * (1.0 - x * x) * (0.60 + 0.40 * v_how.r);
	mediump float n = a.r * 0.5 + b.g * 0.5;
	mediump float f = smoothstep(0.0, 0.34, top - up * 0.92 + (n - 0.52) * (0.30 + 0.75 * up));
	f *= smoothstep(0.0, 0.20, up + (b.r - 0.5) * 0.20) * min(v_how.r * 2.5, 1.0);
	mediump float core = smoothstep(0.30, 0.95, f) * smoothstep(0.30, 0.66, n + 0.10 * (1.0 - up));      // veins of deeper red run up through it
	mediump vec3 c = mix(vec3(0.78, 0.055, 0.004), vec3(1.0, 0.22, 0.016), smoothstep(0.05, 0.60, f));
	c = mix(c, vec3(1.0, 0.44, 0.075), core * (1.0 - 0.65 * up));
	ALBEDO = c * f * (0.62 + 0.72 * core) * v_air.a;
	ALPHA = f * 0.84;
}
