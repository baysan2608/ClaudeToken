// What flows round somebody who gathers a great form (GreatFx): three ribbons that wind from a ring on the ground (a, r0) up to b (r1).
// what 0 fire, 1 water, 2 wind. UV.x along, UV.y across, UV2.x a number of its own.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 a = vec3(0.0);
uniform vec3 b = vec3(0.0, 8.0, 0.0);
uniform vec2 radii = vec2(2.6, 1.0);
uniform vec2 width = vec2(0.5, 1.2);
uniform float turns = 0.8;
uniform float spin = 2.4;
uniform float grown = 1.0;
uniform float what = 0.0;
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);

varying vec2 v_uv;
varying float v_own;
varying mediump vec4 v_air;
varying mediump float v_side;
varying vec3 v_w;
varying vec3 v_n;

vec3 way(float s, float own) {
	float ang = 6.2831853 * (own + turns * s) + TIME * spin + 0.5 * sin(TIME * 1.3 + own * 17.0 + s * 3.0);
	float r = mix(radii.x, radii.y, s * s * (3.0 - 2.0 * s)) * (1.0 + 0.22 * sin(s * 7.0 + own * 31.0 - TIME * 2.1));
	return mix(a, b, pow(s, 1.0 + 0.5 * step(what, 0.5))) + vec3(cos(ang), 0.0, sin(ang)) * r;
}

void vertex() {
	float s = UV.x * mix(0.15, 1.0, grown);
	float own = UV2.x;
	vec3 p = way(s, own);
	vec3 along = normalize(way(s + 0.02, own) - p + vec3(0.0, 1e-4, 0.0));
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 side = normalize(cross(along, cam - p));
	float w = mix(width.x, width.y, s) * sin(3.1415927 * clamp(UV.x * 0.94 + 0.06, 0.0, 1.0)) * grown;
	p += side * (UV.y - 0.5) * w;
	v_uv = vec2(s, UV.y);
	v_own = own;
	v_side = UV.y * 2.0 - 1.0;
	v_w = p;
	v_n = normalize(cam - p);
	v_air = wild_air(p, cam);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	POSITION = grown < 0.02 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float t = TIME;
	float len = distance(a, b) * 0.16 + turns;
	mediump vec4 g = texture(grunge_tex, vec2(v_uv.x * len * 0.9 - t * 0.55, v_uv.y * 0.22 + v_own * 3.7));
	mediump vec4 h = texture(grunge_tex, vec2(v_uv.x * len * 2.1 - t * 0.95, v_uv.y * 0.50 + v_own * 7.1));
	mediump float n = g.r * 0.6 + h.g * 0.4;
	mediump float edge = 1.0 - v_side * v_side;
	mediump float ends = smoothstep(0.0, 0.10, v_uv.x) * (1.0 - smoothstep(0.90, 1.0, v_uv.x));
	if (what < 0.5) {
		mediump float f = smoothstep(0.50, 1.05, n * 1.05 + edge * 0.62 - 0.12) * ends;
		mediump vec3 c = vec3(1.0, 0.18 + 0.44 * f, 0.015 + 0.22 * f * f) * (f * f * 3.0 + f * 0.7);
		ALBEDO = c * v_air.a;
		ALPHA = f * 0.35;
	} else if (what < 1.5) {
		mediump float body = smoothstep(0.30, 0.62, edge + (n - 0.5) * 0.9) * ends;
		vec3 view = -v_n;
		vec3 nn = normalize(v_n + vec3(g.g - 0.5, 0.35 + (h.r - 0.5), g.b - 0.5) * 1.5 + vec3(0.0, v_side * 0.6, 0.0));
		mediump float fres = 0.04 + 0.96 * pow(1.0 - max(dot(nn, v_n), 0.0), 4.0);
		mediump float spark = pow(max(dot(reflect(view, nn), sun_dir), 0.0), 60.0);
		mediump vec3 c = vec3(0.06, 0.20, 0.23) * (amb_c * 2.2) + env_sky_gradient(reflect(view, nn)) * fres * 0.9 + sun_color * spark * 0.9;
		mediump float foam = smoothstep(0.60, 0.85, h.r + (1.0 - edge) * 0.35);
		c = mix(c, (amb_c + sun_color * 0.25) * 0.85, foam * 0.7);
		ALBEDO = (c * v_air.a + v_air.rgb) * body;
		ALPHA = body * mix(0.72, 0.95, foam);
	} else {
		mediump float f = smoothstep(0.55, 1.0, n + edge * 0.40 - 0.05) * ends * edge * 0.45;
		mediump vec3 c = (amb_c * 1.1 + sun_color * 0.16);
		ALBEDO = (c * v_air.a + v_air.rgb) * f;
		ALPHA = f;
	}
}
