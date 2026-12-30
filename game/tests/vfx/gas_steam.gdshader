// One card of baked steam or smoke (GasBooks "steam"), upright, turned to the eye, lit by the sun and the sky of the court. The node's place is where the gas
// comes out of the floor. One quad, one layer, three reads.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_book.gdshaderinc"

uniform sampler2D book : filter_linear_mipmap, repeat_disable;
uniform sampler2D motion : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0);
uniform float last = 31.0;
uniform bool loops = false;
uniform float reach = 0.2;
uniform float moment = 0.0;
uniform float first = 0.0;
uniform vec4 frame = vec4(-1.0, -1.0, 2.0, 2.0);
uniform float size = 1.0;
uniform float fade = 1.0;
uniform float flip = 1.0;
uniform vec3 tint = vec3(1.0);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.6);
uniform vec3 sun_color = vec3(1.5, 1.25, 1.0);
uniform vec3 sky_color = vec3(0.34, 0.38, 0.44);

varying vec2 v_at;
varying flat vec3 v_sun;
varying float v_near;

void vertex() {
	vec3 o = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 up = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	vec3 right = normalize(cross(vec3(0.0, 0.0, -1.0), up)) * flip;
	vec2 p = frame.xy + vec2(UV.x, 1.0 - UV.y) * frame.zw;
	VERTEX = o + (right * p.x + up * p.y) * size;
	vec3 l = normalize(mat3(VIEW_MATRIX) * sun_dir);
	v_sun = vec3(dot(l, right), dot(l, up), l.z);
	v_sun = normalize(v_sun);
	v_at = UV;
	v_near = smoothstep(0.35, 1.4, -VERTEX.z);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	mediump vec4 g = book_glide_steam(book, motion, v_at, moment, first, last, grid, reach, vec2(0.0), dFdx(v_at), dFdy(v_at));
	ALBEDO = tint * book_lit(g, v_sun, sun_color * 0.55, sky_color * 0.9);
	ALPHA = g.a * fade * v_near;
}
