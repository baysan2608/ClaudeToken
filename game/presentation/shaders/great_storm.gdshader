// The storm that walks (GreatFx): a funnel of cloud and dust, drawn twice, the inner one dense, the outer one rags. UV.x round it, UV.y up it.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 foot = vec3(0.0);
uniform vec2 lean = vec2(0.0);        // m its head hangs behind (or ahead)
uniform float high = 50.0;
uniform vec2 radii = vec2(2.0, 14.0); // at the foot, and what it gains up to the head (Great.funnel)
uniform float tip = 0.0;              // how far down from the clouds it has come: 1 only the head, 0 it stands on the ground
uniform float strong = 1.0;
uniform float shell = 0.0;            // 1: the rags
uniform float burns = 0.0;
uniform float wet = 0.0;
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);
uniform vec3 dust_color = vec3(0.46, 0.37, 0.28);
uniform vec3 cloud_color = vec3(0.34, 0.34, 0.37);

varying vec2 v_uv;
varying mediump vec3 v_n;
varying mediump vec4 v_air;
varying highp vec3 v_w;

void vertex() {
	float y = UV.y;
	float t = TIME;
	float a = UV.x * 6.2831853;
	float r = radii.x + pow(y, 1.35) * radii.y;
	float n = textureLod(grunge_tex, vec2(UV.x * 2.0 - t * 0.5, y * 1.5 - t * 0.2), 2.0).r;
	r *= (1.0 + 0.30 * shell) * (0.86 + 0.34 * n) * mix(0.55, 1.0, strong);
	vec3 c = foot + vec3(lean.x, 0.0, lean.y) * y * y;
	float sway = y * (1.0 - 0.55 * y) * high * 0.055;
	c += vec3(sin(t * 1.25 + y * 5.0), 0.0, cos(t * 1.05 + y * 4.2)) * sway;
	c += vec3(sin(t * 2.9 + y * 11.0), 0.0, cos(t * 2.6 + y * 10.0)) * sway * 0.25;
	vec3 out_ = vec3(cos(a), 0.0, sin(a));
	v_n = normalize(out_ - vec3(0.0, radii.y / high * 1.2 * pow(max(y, 0.02), 0.35), 0.0));
	vec3 w = c + out_ * r + vec3(0.0, y * high, 0.0);
	w.y = max(w.y, wild_ground(w.xz) - 0.4);
	v_w = w;
	v_uv = vec2(UV.x, y);
	v_air = wild_air(w, INV_VIEW_MATRIX[3].xyz);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * v_n;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float y = v_uv.y;
	float t = TIME;
	float turns = mix(1.5, 0.62, y);
	vec2 q = vec2(v_uv.x * 3.0 + y * 2.4 - t * turns, y * 2.2 - t * 0.30);
	mediump vec4 g = texture(grunge_tex, q);
	mediump vec4 g2 = texture(grunge_tex, vec2(v_uv.x * 7.0 + y * 6.5 - t * turns * 1.6, y * 1.1 - t * 0.22) + g.rg * 0.10);
	mediump float n = g.r * 0.6 + g2.g * 0.5;
	vec3 view = normalize(v_w - INV_VIEW_MATRIX[3].xyz);
	mediump float face = abs(dot(view, normalize(v_n)));
	mediump float body = smoothstep(0.06, 0.55, face);
	mediump float a = shell > 0.5 ? smoothstep(0.50, 0.85, n) * 0.55 * body : mix(0.55, 1.0, smoothstep(0.25, 0.70, n)) * body * 0.90;
	a *= smoothstep(tip - 0.10, tip + 0.12, y + (g.b - 0.5) * 0.12) * strong;
	a *= 1.0 - smoothstep(0.86, 1.0, y);
	a *= smoothstep(0.0, 0.03, y) * 0.5 + 0.5;
	mediump vec3 tint = mix(dust_color, cloud_color, smoothstep(0.05, 0.65, y + (g.r - 0.5) * 0.3));
	tint = mix(tint, vec3(0.72, 0.80, 0.84), wet * (1.0 - 0.6 * y));
	mediump float lit = clamp(dot(normalize(v_n), sun_dir) * 0.55 + 0.45, 0.0, 1.0);
	lit *= 0.55 + 0.9 * (g2.g * 0.6 + g.b * 0.4);
	mediump vec3 c = tint * (sun_color * lit * 0.30 + amb_c * 1.15);
	if (burns > 0.0) {
		mediump float h = clamp(n * 1.25 - 0.22 - y * 0.55, 0.0, 1.0) * burns;
		c = mix(c, vec3(1.0, 0.20 + 0.50 * h, 0.02 + 0.22 * h * h) * (h * h * 9.0 + h * 1.5), smoothstep(0.12, 0.40, h));
		a = max(a, smoothstep(0.15, 0.5, h) * body * strong);
	}
	ALBEDO = c * v_air.a + v_air.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * smoothstep(1.0, 5.0, -VERTEX.z);
}
