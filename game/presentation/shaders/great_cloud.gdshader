// The cloud the funnel hangs from (GreatFx): a slab that turns, seen from below; dark in the middle, torn at the rim, its edge catching the low sun.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float strong = 1.0;
uniform float burns = 0.0;
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);

varying vec2 v_p;
varying mediump vec4 v_air;
varying highp vec3 v_w;

void vertex() {
	v_p = VERTEX.xz;
	float r = length(v_p);
	VERTEX.y += (1.0 - r) * -0.10 + 0.05 * sin(atan(v_p.y, v_p.x) * 3.0 + TIME * 0.4);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_air = wild_air(v_w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	float r = length(v_p);
	float a = atan(v_p.y, v_p.x) + 1.9 * (1.0 - r) + TIME * mix(0.55, 0.16, r);
	vec2 q = vec2(cos(a), sin(a)) * r;
	mediump vec4 g = texture(grunge_tex, q * 0.55 + 0.5);
	mediump vec4 g2 = texture(grunge_tex, q * 1.45 + g.rg * 0.18);
	mediump float n = g.r * 0.60 + g2.g * 0.45;
	mediump float d = smoothstep(0.10, 0.62, (1.0 - r) * 1.25 + (n - 0.5) * 0.95);
	mediump float deep = smoothstep(0.0, 0.8, 1.0 - r);
	vec3 view = normalize(v_w - INV_VIEW_MATRIX[3].xyz);
	mediump float toward = pow(clamp(dot(normalize(view.xz), normalize(sun_dir.xz)) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	mediump vec3 c = mix(cloud_shade * 0.95, cloud_shade * 0.34, deep) * (0.65 + 0.8 * g2.r);
	c += sun_color * vec3(0.40, 0.27, 0.18) * (1.0 - d) * (0.25 + 0.75 * toward) * 0.8;
	c += vec3(1.9, 0.50, 0.08) * burns * deep * g2.b * 0.7;
	ALBEDO = mix(c, c * v_air.a + v_air.rgb, 0.6);
	ALPHA = d * strong * 0.96;
}
