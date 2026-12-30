// The shadow of a body of water: the same shape as its skin (water_tube_core.gdshaderinc), with gaps, because water lets most of the light through.
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
#define SHADOW_ONLY
#define WATER_LITE
#include "res://presentation/shaders/water_tube_core.gdshaderinc"

void vertex() {
	Place o;
	float th;
	float ln;
	float x;
	vec3 p = shape(UV, UV2.x, o, th, ln, x);
	v_uv = vec2(o.s, x * max(length(o.to), 0.02));
	v_tear = o.tear;
	v_lean = ln * x;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (between(UV.x, 40.0)) {
		discard;
	}
	vec2 q = v_uv * vec2(1.0, 0.8) + vec2(-flow * 0.30 * (1.0 - v_lean), -flow * 0.55 * v_lean) + seed;
	// (finer along it than the tears of the skin: a lash is drawn out to three times its length, and its gaps with it)
	if (texture(tear_tex, q.yx * vec2(3.2, 2.1)).b < max(0.68, v_tear * 0.92 + v_lean * (0.18 + 0.60 * v_lean))) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
