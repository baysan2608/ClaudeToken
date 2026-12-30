// One card of baked fire (GasBooks: jet, ball, spread, stand) or of smoke rising as a thread. One quad, one layer, three reads of the book and one of
// noise. The card turns to the eye by itself; the node's place is where the gas comes from, the node's +y the way it is thrown or rises.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_book.gdshaderinc"

uniform sampler2D book : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 grid = vec2(8.0);
uniform float last = 31.0;
uniform bool loops = false;
uniform float reach = 0.2;
uniform float moment = 0.0;
uniform float first = 0.0;
uniform vec4 frame = vec4(-1.0, -1.0, 2.0, 2.0);   // what the cell shows, metres: left, bottom, width, height
uniform float size = 1.0;                          // metres in the court per metre in the book
uniform float fade = 1.0;
uniform float turn = 0.0;                          // radians, only for a ball
uniform float flip = 1.0;                          // -1 = mirrored
uniform float view_sine = 0.0;                     // sine of the angle a jet is seen at in this film; 0 = the card simply faces the eye, its up is the node's +y
uniform float smoke = 0.0;                         // 1 = the book holds smoke: x is light
uniform vec3 smoke_light = vec3(0.6);
uniform float grain = 0.5;                         // a push finer than the texels of the book, so that a flame close to the lens keeps sharp tongues

varying vec2 v_at;
varying float v_near;

void vertex() {
	vec3 o = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 ax = normalize(mat3(MODELVIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	vec3 up = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	vec2 p = frame.xy + vec2(UV.x, 1.0 - UV.y) * frame.zw;
	if (view_sine > 0.0) {
		// thrown gas: the card holds the axis in depth, so what flies away grows small and what comes near grows large
		vec3 mid = normalize(o + ax * 2.4 * size);
		float c = dot(ax, mid);
		float s = sqrt(max(1.0 - c * c, 0.0004));
		vec3 right = (ax - mid * c) / s;
		vec3 rise = cross(right, mid);
		rise *= dot(rise, up) < 0.0 ? -1.0 : 1.0;
		p.x *= s / view_sine;                           // between two views: the length follows the true angle
		float along = clamp(p.x / s, 0.0, 5.2);
		VERTEX = o + (right * p.x + rise * p.y + mid * c * along) * size;
	} else {
		vec3 eye = normalize(o);
		vec3 top = normalize(ax - eye * dot(ax, eye));
		vec3 right = cross(eye, top);
		p = vec2(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));
		VERTEX = o + (right * p.x * flip + top * p.y) * size;
	}
	v_at = UV;
	v_near = smoothstep(0.35, 1.2, -VERTEX.z);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 dx = dFdx(v_at);
	vec2 dy = dFdy(v_at);
	vec2 q = v_at * frame.zw;
	mediump vec4 n = texture(noise_tex, q * vec2(0.9, 0.7) + vec2(first * 0.013, moment * 0.045));
	vec2 warp = (n.ra - 0.5) * 0.035 * grain / frame.zw;
	mediump vec2 g = book_glide(book, v_at, moment, first, last, loops, grid, reach, warp, dx, dy);
	mediump float k = (n.r + n.g - 1.0) * grain;
	mediump float a = clamp(g.y + k * 0.5 * g.y * (1.0 - g.y), 0.0, 1.0);
	mediump vec4 c;
	if (smoke > 0.5) {
		c = vec4(smoke_light * g.x * a * fade, a * fade);
	} else {
		c = book_flame(vec2(clamp(g.x + k * 0.10, 0.0, 1.0), a), fade);
	}
	ALBEDO = c.rgb * v_near;
	ALPHA = c.a * v_near;
}
