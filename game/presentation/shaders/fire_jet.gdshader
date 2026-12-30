// A thrown flame seen from the side: one card that holds the axis of the jet and plays the book gas_jet (vfx_book.gdshaderinc). One quad, one layer, three reads
// of the book and one of noise, coloured by vfx_blackbody. The card turns round its axis to face the eye and keeps the axis in depth, so what flies away grows small. Seen
// closer to its axis than about 19 degrees it is not used: there a flame is a string of balls (gas_field.gdshader). Driven by FireBurstFX.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_book.gdshaderinc"

uniform sampler2D book : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 grid = vec2(4.0, 9.0);
uniform float last = 11.0;
uniform bool loops = false;
uniform float reach = 0.22;
uniform vec4 frame = vec4(-0.1, -0.92, 5.2, 2.04);         // what a cell shows, metres in the book: left, bottom, width, height
uniform float first = 0.0;                                 // cell of moment 0 of the view that is shown
uniform float view_sine = 1.0;                             // sine of the angle that view was taken at
uniform float moment = 0.0;
uniform vec3 axis = vec3(0.0, 0.0, -1.0);                  // world direction of the throw, length 1
uniform vec2 size = vec2(1.0);                             // metres in the court per metre in the book: along the way, across it
uniform float head = 5.0;                                  // metres along the way the flame may reach: nothing burns beyond (a guard stands there)
uniform float root = 0.0;                                  // metres along the way it has let go of, and 0.4 more
uniform float fade = 1.0;
uniform float seed = 0.0;
uniform vec4 focus = vec4(0.0);                            // chest of the watched fighter (w = 1)
uniform vec4 own = vec4(0.0);                              // chest of the player himself (w = 1)

varying vec2 v_at;
varying vec2 v_along;      // metres along the way, distance from the lens
varying vec3 v_watch;
varying vec3 v_own;

void vertex() {
	vec3 o = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 ax = normalize(mat3(VIEW_MATRIX) * axis);
	vec3 up = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	// only the part of the cell that holds gas at this moment: empty corners cost as much as fire
	v_at = mix(vec2(0.01, 0.12), vec2(min(0.27 + 0.16 * moment, 0.96), 0.93), UV);
	vec2 p = frame.xy + vec2(v_at.x, 1.0 - v_at.y) * frame.zw;
	vec3 mid = normalize(o + ax * 2.2 * size.x);
	float c = dot(ax, mid);
	float s = sqrt(max(1.0 - c * c, 0.0004));
	vec3 right = (ax - mid * c) / s;
	vec3 rise = cross(right, mid);
	float side = dot(rise, up);
	rise *= side < -0.05 || (side < 0.05 && seed > 0.5) ? -1.0 : 1.0;     // gas rises; one thrown straight up may lie either way round
	float along = p.x / view_sine * size.x;
	vec3 vp = o + right * along * s + mid * c * clamp(along, 0.0, 5.2 * size.x) + rise * p.y * size.y;
	v_along = vec2(along, -vp.z);
	v_watch = gas_watch(vp, focus, VIEW_MATRIX);
	v_own = gas_watch(vp - vec3(0.0, 0.0, 0.2), own, VIEW_MATRIX);        // what leaves his own hand burns beside him and stays
	VERTEX = vp;
	POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
}

void fragment() {
	vec2 dx = dFdx(v_at);
	vec2 dy = dFdy(v_at);
	mediump vec4 n = texture(noise_tex, v_at * frame.zw * vec2(0.80, 0.95) + vec2(seed * 7.0 - moment * 0.05, moment * 0.045));
	vec2 warp = (n.rg - 0.5) * 0.11 / frame.zw;
	mediump vec2 g = book_glide(book, v_at, moment, first, last, loops, grid, reach, warp, dx, dy);
	mediump float k = (n.r + n.g - 1.0) * 0.5;
	mediump float a = clamp(g.y + k * 1.1 * g.y * (1.0 - g.y), 0.0, 1.0);
	// near the lens a texel of the book is many pixels wide: tear its soft edge with noise as fine as the screen shows
	vec2 texel = max(abs(dx), abs(dy)) * vec2(256.0, 80.0);
	mediump float big = smoothstep(0.55, 0.20, max(texel.x, texel.y));
	mediump vec4 fine = textureGrad(noise_tex, v_at * frame.zw * vec2(2.6, 3.4) + vec2(seed * 3.0 - moment * 0.12, moment * 0.10), dx * frame.zw * vec2(2.6, 3.4), dy * frame.zw * vec2(2.6, 3.4));
	mediump float tear = (fine.r + fine.g * 0.6 - 0.8) * big;
	a = mix(a, smoothstep(0.22, 0.62, a + tear * 0.55), big * 0.85);
	float there = (1.0 - smoothstep(head - 0.16, head, v_along.x + (n.r - 0.5) * 0.10)) * smoothstep(root - 0.42, root - 0.10, v_along.x + (n.g - 0.5) * 0.2);
	there *= smoothstep(1.0, 3.0, v_along.y) * mix(1.0, 0.55, gas_before(v_watch) * smoothstep(3.0, 6.0, moment)) * gas_torn(n.r + 0.5 * (n.g - 0.5), gas_before(v_own));
	mediump vec4 c = book_flame(vec2(clamp(g.x + k * 0.26 + tear * 0.22, 0.0, 1.0), a), fade * there);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
