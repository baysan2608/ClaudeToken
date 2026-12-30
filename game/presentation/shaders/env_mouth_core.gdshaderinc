// Fire seen through the mouth of a kiln: an ember bed and the flames that lick over it. The light it throws on brick and paving is baked
// (tools/blender_env/kiln_parts.py, channel G); this only draws the fire itself. Opaque, two texture reads.
// UV: x metres from the middle of the mouth, y height over the bed as a share of the opening; COLOR.a: how hot it burns; UV2.x: 1 flames, 0 bed.
#include "env_common.gdshaderinc"
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
uniform float motion : hint_range(0.0, 1.0) = 1.0;

uniform vec4 cold = vec4(0.0);          // x, z, radius and 1..0 how cold: a kiln nobody has lit (Quiet Hour)

varying mediump float v_lit;
uniform vec4 mouth_at[12];              // of the fires that can be used (ArenaView.burn): x, z, how strongly it burns (0..1.4), how high it stands
uniform int mouths = 0;

varying vec2 v_now;                     // the last two of its own mouth
varying vec3 v_id;                      // x: phase, y: flicker, z: height
varying mediump vec4 v_fog;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ENV_FADE
	v_fade = env_fade(w);
#endif
	v_lit = 1.0 - cold.w * step(length(w.xz - cold.xy), cold.z);
	vec2 c = floor((w.xz + 0.5) * 0.7);
	v_id = vec3(fract(sin(dot(c, vec2(12.99, 78.23))) * 437.58) * 7.0, 0.0, w.y);
	v_id.y = env_flicker(TIME * motion + v_id.x * 3.0);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_now = vec2(1.0);
	float near = 1.6;
	for (int i = 0; i < mouths; i++) {
		float d = distance(w.xz, mouth_at[i].xy);
		if (d < near) {
			near = d;
			v_now = mouth_at[i].zw;
		}
	}
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	float t = TIME * motion;
	float fire = UV2.x;
	float x = UV.x + v_id.x;
	float y = clamp(UV.y, 0.0, 1.0);
	// two sheets of the same noise, stretched upwards and rising at different speeds: where both are bright a tongue stands
	mediump vec4 g = texture(grunge_tex, vec2(x * 1.55 + 0.05 * sin(t * 2.1 + y * 5.0), mix(v_id.z * 3.1, y * 0.34 - t * 0.36, fire)));
	mediump vec4 g2 = texture(grunge_tex, vec2(x * 0.80 + 0.37, mix(v_id.z * 1.3 + 0.2, y * 0.20 - t * 0.21, fire)));
	// bed: coals glow through a crust of ash, breathing slowly
	mediump float crack = smoothstep(0.34, 0.68, 0.6 * g.r + 0.4 * g2.g + 0.07 * sin(t * 1.3 + g2.b * 14.0));
	mediump vec3 bed = mix(vec3(0.16, 0.014, 0.002), vec3(1.05, 0.24, 0.026), crack * crack);
	// flames: high in the middle and low at the jambs, thinning into dark red heat under the vault
	mediump float n = 0.55 * g.r + 0.45 * g2.r;
	mediump float on = min(v_now.x, 1.0);
	mediump float more = max(v_now.x - 1.0, 0.0);
	mediump float reach = (0.92 - 1.05 * min(UV.x * UV.x * 1.6, 0.6) + 0.10 * sin(t * 1.7 + v_id.x) + 0.9 * more) * mix(0.12, 1.0, v_now.y) * mix(0.6, 1.0, on);
	mediump float body = clamp((n * 2.1 - 0.42) - (y / max(reach, 0.2)) * 0.95 + 0.42 + 0.35 * more, 0.0, 1.0) * smoothstep(0.0, 0.25, on);
	mediump float hot = body * body * (3.0 - 2.0 * body);
	mediump vec3 fl = mix(vec3(0.16, 0.016, 0.003), vec3(1.00, 0.20, 0.016), smoothstep(0.0, 0.62, hot));
	fl = mix(fl, vec3(1.55, 0.62, 0.10), smoothstep(0.55, 1.0, hot));
	fl *= mix(0.30, 1.0, smoothstep(0.10, 0.24, y + (g2.g - 0.5) * 0.06));      // a dark line of charred wood between embers and flames
	fl *= on * (1.0 + 0.8 * more);
	bed *= mix(vec3(0.24, 0.055, 0.016), vec3(1.0), on * on) * (1.0 + 0.6 * more);      // put out: a red rest between dark coals
	ALBEDO = mix(vec3(0.010, 0.009, 0.010) * (0.4 + g.g), mix(bed, fl, fire) * COLOR.a * power * v_id.y, v_lit) * v_fog.a + v_fog.rgb;
}
