// Ground mist of the morning: a few wide soft banks, knee-high, that wander over the paving. They stand upright towards the lens, thin out before it
// comes near, shine where one looks into the sun, and open round the legs of people: `who` holds where two of them stand (xy) and where the air
// behind them has not closed yet (zw). One MultiMesh, one texture read. INSTANCE_CUSTOM = (place in the court, own chance, size).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "env_common.gdshaderinc"
#include "env_push.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 who[2];
uniform vec3 tint = vec3(0.5);
uniform vec3 glow = vec3(0.3);
uniform float density = 0.30;
uniform float room = 30.0;
uniform vec2 wind = vec2(0.22, -0.09);

varying mediump float v_a;
varying mediump vec3 v_c;
varying vec4 v_at;                    // xy: place on the paving, zw: noise

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	vec2 at = mod(id.xy * room + wind * TIME * (0.6 + 0.8 * id.z), room) - room * 0.5;
	vec2 e = room * 0.5 - abs(at);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 p = vec3(at.x, 0.0, at.y);
	float d = distance(p, eye);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - p));
	float half_w = 2.1 + 1.6 * id.w;
	vec3 w = p + side * VERTEX.x * half_w + vec3(0.0, (VERTEX.y * 0.5 + 0.5) * (0.50 + 0.28 * id.z), 0.0);
	vec3 drift;
	vec4 blown = env_pushed(w, drift);
	w += drift * 0.8;
	v_a = density * smoothstep(0.0, 3.0, min(e.x, e.y)) * smoothstep(7.0, 10.0, d) * (0.6 + 0.4 * id.w) * (1.0 - 0.8 * min(blown.w, 1.0));
	float s = max(dot(normalize(p - eye), sun_dir), 0.0);
	v_c = tint + glow * (0.25 + s * s * s);
	v_at = vec4(w.xz, VERTEX.x * half_w * 0.17 + id.z * 9.0, w.y * 0.32 + id.w * 5.0);
	POSITION = v_a < 0.004 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

float apart(vec2 p, vec4 b) {          // m from the line between where somebody is and where the air has yet to close
	vec2 l = b.zw - b.xy;
	return length(p - b.xy - l * clamp(dot(p - b.xy, l) / max(dot(l, l), 1e-3), 0.0, 1.0));
}

void fragment() {
	mediump vec2 u = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	mediump float n = textureLod(grunge_tex, v_at.zw + vec2(TIME * 0.007, 0.0), 3.5).r;
	mediump float a = (1.0 - u.x * u.x) * (1.0 - u.x * u.x) * smoothstep(0.0, 0.14, u.y) * smoothstep(1.0, 0.18, u.y + (n - 0.5) * 0.7);
	a *= smoothstep(0.18, 0.62, n + 0.30 * (1.0 - u.y));
	a *= smoothstep(0.35, 1.9, min(apart(v_at.xy, who[0]), apart(v_at.xy, who[1])));
	ALBEDO = v_c;
	ALPHA = v_a * a;
}
