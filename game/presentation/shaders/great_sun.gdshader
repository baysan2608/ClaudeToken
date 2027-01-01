// The sun somebody gathers over their head (GreatFx): a ball of fire whose surface seethes, with flames that lick off it.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float seethe = 1.0;
uniform float shine = 1.0;

varying vec3 v_d;
varying mediump vec4 v_air;
varying mediump float v_lick;

void vertex() {
	vec3 d = normalize(VERTEX);
	vec4 g = textureLod(grunge_tex, d.xz * 0.35 + vec2(d.y * 0.4, -d.y * 0.5 - TIME * 0.16 * seethe), 1.0);
	v_lick = g.r;
	VERTEX = d * (0.93 + 0.20 * smoothstep(0.45, 0.95, g.r) * (0.6 + 0.4 * d.y));
	v_d = d;
	v_air = wild_air((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec3 d = normalize(v_d);
	vec3 k = abs(d);
	k = k * k * k;
	k /= k.x + k.y + k.z;
	float t = TIME * 0.09 * seethe;
	mediump float a = texture(grunge_tex, d.yz * 0.55 + t).r * k.x + texture(grunge_tex, d.xz * 0.55 - t).r * k.y + texture(grunge_tex, d.xy * 0.55 + vec2(t, -t)).r * k.z;
	float u = t * 2.3 + a * 0.35;
	mediump float b = texture(grunge_tex, d.yz * 1.5 - u).g * k.x + texture(grunge_tex, d.xz * 1.5 + u).g * k.y + texture(grunge_tex, d.xy * 1.5 + vec2(-u, u)).g * k.z;
	mediump float h = clamp(a * 0.75 + b * 0.55 - 0.18, 0.0, 1.0);
	mediump float rim = 1.0 - abs(dot(normalize(VIEW), normalize(NORMAL)));
	mediump vec3 c = mix(vec3(0.95, 0.12, 0.010) * 1.1, vec3(1.0, 0.46, 0.09) * 3.4, smoothstep(0.22, 0.55, h));
	c = mix(c, vec3(1.0, 0.84, 0.52) * 7.5, smoothstep(0.55, 0.86, h));
	c += vec3(1.0, 0.35, 0.05) * rim * rim * 2.4;
	ALBEDO = c * shine * v_air.a;
}
