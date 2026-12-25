// Fire seen through the mouth of a kiln: an ember bed and the flames that lick over it. The light it throws on brick and paving is baked
// (tools/blender_env/kiln_parts.py, channel G); this only draws the fire itself. Opaque, one texture read.
// UV: x metres from the middle of the mouth, y height over the bed as a share of the opening; COLOR.a: how hot it burns; UV2.x: 1 flames, 0 bed.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
uniform float motion : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_id;                      // x: phase, y: flicker, z: height
varying mediump vec4 v_fog;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 c = floor((w.xz + 0.5) * 0.7);
	v_id = vec3(fract(sin(dot(c, vec2(12.99, 78.23))) * 437.58) * 7.0, 0.0, w.y);
	v_id.y = env_flicker(TIME * motion + v_id.x * 3.0);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	float t = TIME * motion;
	float fire = UV2.x;
	vec2 q = vec2(UV.x * 0.55 + v_id.x, mix(v_id.z * 1.7, UV.y * 0.30 - t * 0.42, fire));
	mediump vec4 g = texture(grunge_tex, q);
	// bed: coals glow through a crust of ash, breathing slowly
	mediump float crack = smoothstep(0.38, 0.62, g.r + 0.10 * sin(t * 1.3 + g.b * 14.0));
	mediump vec3 bed = mix(vec3(0.30, 0.030, 0.004), vec3(1.15, 0.27, 0.030), crack);
	// flames: white-gold at the foot, tongues torn off by the draught, the vault above in dark red light
	float y = clamp(UV.y, 0.0, 1.0);
	mediump float body = 1.0 - smoothstep(0.10, 0.95, y + (g.r - 0.5) * 0.95 + abs(UV.x) * 0.22);
	mediump vec3 fl = mix(vec3(0.34, 0.040, 0.006), vec3(1.00, 0.22, 0.018), smoothstep(0.05, 0.55, body));
	fl = mix(fl, vec3(1.70, 0.72, 0.12), smoothstep(0.60, 1.0, body));
	ALBEDO = mix(bed, fl, fire) * COLOR.a * power * v_id.y * v_fog.a + v_fog.rgb;
}
