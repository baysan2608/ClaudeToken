// Boulders, blocks of the ruins and the teeth of rock a great form leaves (WildThings). The picture is laid on from three sides in the thing's own
// space and in metres, so it neither swims when the thing flies nor stretches when it is thirty metres long.
// COLOR.r how open a place is, COLOR.g how worn an edge.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;

#include "wild_common.gdshaderinc"

uniform sampler2D stone_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D soil_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 fades = vec2(0.0, 9000.0);
uniform float beds = 1.0;            // 1: the picture has beds and stands upright, 0: blocks
uniform float raw = 0.0;             // 1: fresh out of the ground
uniform vec4 heat[4];                // where it glows: x, y, z, radius (a sun has struck here) ...
uniform float heat_k[4];
uniform int heat_n = 0;

varying highp vec3 v_p;
varying vec3 v_n;                    // in its own space
varying vec3 v_wn;
varying highp vec3 v_w;
varying mediump vec4 v_air;
varying mediump vec2 v_paint;
varying mediump float v_there;
varying mediump float v_tone;
varying mediump float v_burnt;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	v_p = VERTEX * size + INSTANCE_CUSTOM.z * vec3(7.0, 3.0, 11.0);
	v_n = NORMAL;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_paint = COLOR.rg;
	v_tone = INSTANCE_CUSTOM.z;
	v_burnt = INSTANCE_CUSTOM.x;
	float d = distance(MODEL_MATRIX[3].xz, eye.xz);
	float far = fades.y * (beds > 0.5 && raw < 0.5 ? max(size, 0.6) : 1.0);
	float near = fades.x * (beds > 0.5 && raw < 0.5 ? max(size, 0.6) : 1.0);
	v_there = (fades.x > 0.0 ? smoothstep(near - 3.0, near + 0.5, d) : 1.0) * (1.0 - smoothstep(far - 0.5, far + 3.0, d));
	v_air = wild_air(v_w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	if (v_there < 0.99) {
		float lot = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (lot > v_there) discard;
	}
	vec3 k = abs(v_n);
	k = max(k - 0.25, 0.0);
	k /= k.x + k.y + k.z;
	float s = beds > 0.5 ? 0.25 : 0.55;
	vec3 q = v_p * s;
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	mediump vec4 c = vec4(0.0);
	mediump vec3 bump = vec3(0.0);
	mediump vec2 m;
	if (k.z > 0.02) {
		c += textureGrad(stone_color, q.xy, dx.xy, dy.xy) * k.z;
		m = textureGrad(stone_detail, q.xy, dx.xy, dy.xy).rg * 2.0 - 1.0;
		bump += vec3(m.x, m.y, 0.0) * k.z;
	}
	if (k.x > 0.02) {
		c += textureGrad(stone_color, q.zy, dx.zy, dy.zy) * k.x;
		m = textureGrad(stone_detail, q.zy, dx.zy, dy.zy).rg * 2.0 - 1.0;
		bump += vec3(0.0, m.y, m.x) * k.x;
	}
	if (k.y > 0.02) {
		c += textureGrad(stone_color, q.xz * 0.9, dx.xz, dy.xz) * k.y;
		m = textureGrad(stone_detail, q.xz * 0.9, dx.xz, dy.xz).rg * 2.0 - 1.0;
		bump += vec3(m.x, 0.0, m.y) * k.y;
	}
	mediump vec4 g = texture(grunge_tex, v_p.xz * 0.06 + v_p.y * vec2(0.031, 0.047));
	mediump vec3 a = c.rgb * (0.84 + 0.30 * v_tone) * (0.80 + 0.42 * g.r);
	a = mix(a, a * 1.38 + 0.03, v_paint.y * 0.6);                          // worn edges are paler
	a = mix(a, a * vec3(0.74, 0.62, 0.54), raw * smoothstep(0.45, 0.75, g.g) * 0.8);      // damp, unweathered rock
	vec3 wn = normalize(v_wn);
	mediump float top = smoothstep(0.62, 0.88, wn.y + (g.b - 0.5) * 0.4) * mix(0.75, 0.55, raw);
	if (top > 0.02) {
		mediump vec3 e = texture(soil_color, v_w.xz * 0.37).rgb;
		a = mix(a, mix(e, vec3(0.16, 0.15, 0.07), 0.45 * (1.0 - raw)), top);
	}
	mediump float foot = raw * (1.0 - smoothstep(0.0, 2.2, v_w.y - wild_ground(v_w.xz) + (g.r - 0.5) * 2.0));
	a = mix(a, vec3(0.105, 0.070, 0.045), foot * 0.75);                       // earth still clings to it
	a *= mix(1.0, 0.22, v_burnt);
	vec3 n = normalize(v_wn + (mat3(MODEL_MATRIX) * bump) / length(MODEL_MATRIX[0].xyz) * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	mediump float ao = c.a * mix(0.35, 1.0, v_paint.x);
	mediump vec3 e = a * (wild_ambient(n) + shadow_fill + bounce_color * (0.22 * max(-n.y, 0.0) + 0.05)) * ao;
	for (int i = 0; i < heat_n; i++) {
		mediump float h = heat_k[i] * (1.0 - smoothstep(0.3, 1.0, distance(v_w, heat[i].xyz) / heat[i].w));
		e += vec3(3.0, 0.5, 0.05) * h * h * smoothstep(0.3, 0.8, g.b + h * 0.5);
	}
	ALBEDO = a * mix(0.6, 1.0, ao) * v_air.a;
	EMISSION = e * v_air.a + v_air.rgb;
	ROUGHNESS = 0.9;
}

void light() {
	mediump float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * (nl * 0.31831);
}
