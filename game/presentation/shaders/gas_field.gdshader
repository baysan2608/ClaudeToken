// Every ball of fire, wisp of soot and cloud of steam in the game: sprites that play the books of baked gas (vfx_book.gdshaderinc), one draw for all.
// Written once at spawn by GasField; flight, growth and the page of the book are worked out here from `now`.
// Instance: col 0 velocity, col 1 (first size, last size, drag), col 2 (gravity, floor world y, spin rad/s), origin = where it is born. Sizes are metres in the
// court per metre in the book. COLOR = (page of the book at birth 0..1, page at the end 0..1, strength, cover); strength = how hot (fire) or how light (steam, soot).
// INSTANCE_CUSTOM = (birth, life, what, seed); what = 2 * kind + film of the book, kind 0 fire, 1 steam, 2 soot.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"
#include "res://presentation/shaders/vfx_book.gdshaderinc"

uniform sampler2D ball_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D wisp_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D wisp_motion : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 ball_frame = vec4(-1.0, -1.0, 2.0, 2.0);      // what a cell shows, metres: left, bottom, width, height
uniform vec4 wisp_frame = vec4(-1.0, 0.0, 2.0, 2.0);
uniform vec2 ball_grid = vec2(8.0);
uniform vec2 wisp_grid = vec2(8.0);
uniform float ball_last = 31.0;
uniform float wisp_last = 31.0;
uniform float ball_reach = 0.06;
uniform float wisp_reach = 0.06;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.6);                // toward the sun, world space
uniform vec3 sun_color = vec3(1.5, 1.25, 1.0);
uniform vec3 sky_color = vec3(0.34, 0.38, 0.44);
uniform vec4 focus = vec4(0.0);                            // chest of the watched fighter (w = 1): gas in front of it thins out
uniform vec4 own = vec4(0.0);                              // chest of the player himself (w = 1): fire in front of him thins out

varying vec2 v_at;
varying vec2 v_noise;
varying flat vec4 v_book;       // moment, first cell, fire?, soot?
varying flat vec3 v_sun;        // in the card's own axes
varying flat vec4 v_gas;        // strength, cover, age 0..1, seed
varying vec3 v_watch;           // where the pixel lies beside the watched fighter (1 = his outline), how far in front of him
varying vec3 v_own;             // the same beside the player
varying vec2 v_edge;            // height over the floor / depth of the fade; metres above the floor

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / INSTANCE_CUSTOM.y;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float seed = INSTANCE_CUSTOM.w;
		float what = INSTANCE_CUSTOM.z;
		bool fire = what < 1.5;
		bool soot = what > 3.5;
		Flight f = field_drift(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, age);
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, 1.0 - (1.0 - k) * (1.0 - k) * (fire ? 1.0 - k : 1.0));
		vec4 frame = fire ? ball_frame : wisp_frame;
		float page = mix(COLOR.r, COLOR.g, k) * (fire ? ball_last : wisp_last);
		// only the part of the cell that holds gas at this moment: empty corners cost as much as fire
		float whole = smoothstep(0.0, 10.0, page);
		vec2 lo = fire ? mix(vec2(0.22, 0.26), vec2(0.105, 0.12), whole) : vec2(0.05, clamp(0.63 - 0.035 * page, 0.10, 1.0));
		vec2 hi = fire ? mix(vec2(0.79, 0.86), vec2(0.915, 0.935), whole) : vec2(0.94, 0.99);
		v_at = mix(lo, hi, UV);
		vec2 p = frame.xy + vec2(v_at.x, 1.0 - v_at.y) * frame.zw;
		float flip = seed > 0.5 ? 1.0 : -1.0;
		vec3 vp = (VIEW_MATRIX * vec4(f.pos, 1.0)).xyz;
		vec2 up = normalize((mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0)).xy + vec2(0.0, 1e-4));
		float turn = (fract(seed * 7.13) - 0.5) * (fire ? 2.2 : 0.25) + MODEL_MATRIX[2].z * age;
		if (fire) {
			// thrown hard it is drawn out along its way; it becomes round where it comes to rest
			vec2 vv = (mat3(VIEW_MATRIX) * f.vel).xy;
			float sp = length(vv);
			float st = 1.0 + min(sp * 0.05, 0.55);
			vec2 e = vv / max(sp, 0.001);
			p = vec2(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));
			p = vec2(p.x * up.y * flip + p.y * up.x, p.y * up.y - p.x * up.x * flip);
			p += e * dot(p, e) * (st - 1.0) - vec2(-e.y, e.x) * dot(p, vec2(-e.y, e.x)) * (1.0 - 1.0 / st);
		} else {
			p = vec2(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));
			p = vec2(p.x * up.y * flip + p.y * up.x, p.y * up.y - p.x * up.x * flip);
		}
		vp.xy += p * size;
		vec3 l = normalize(mat3(VIEW_MATRIX) * sun_dir);
		vec2 right = vec2(up.y, -up.x) * flip;
		v_sun = vec3(dot(l.xy, right), dot(l.xy, up), l.z);
		v_noise = v_at * frame.zw * 0.55 + vec2(seed * 7.0, seed * 3.0 - age * 0.35);
		v_book = vec4(page, mod(what, 2.0) * ((fire ? ball_last : wisp_last) + 1.0), fire ? 1.0 : 0.0, soot ? 1.0 : 0.0);
		// gas that flies past the lens must not fill the picture
		float near = fire ? smoothstep(1.0, 3.0, -vp.z) : smoothstep(0.5, 1.8, -vp.z);
		float come = fire ? smoothstep(0.0, 0.05, k) : smoothstep(0.0, 0.30, k);
		float go = 1.0 - smoothstep(fire ? 0.72 : 0.50, 1.0, k);
		v_gas = vec4(COLOR.b * (fire ? 1.0 - 0.30 * smoothstep(0.45, 1.0, k) : 1.0), COLOR.a * near * come * go, k, seed);
		v_watch = gas_watch(vp, focus, VIEW_MATRIX);
		v_own = gas_watch(vp - vec3(0.0, 0.0, 0.2), own, VIEW_MATRIX);
		float wy = (INV_VIEW_MATRIX * vec4(vp, 1.0)).y - MODEL_MATRIX[2].y;
		v_edge = vec2(min((wy + 0.01) / (0.05 + size * 0.20), 1.0e3), wy);
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

void fragment() {
	vec2 dx = dFdx(v_at);
	vec2 dy = dFdy(v_at);
	mediump vec4 n = texture(noise_tex, v_noise);
	mediump float thin = v_gas.y * smoothstep(0.0, 1.0, v_edge.x);
	mediump float before = gas_before(v_watch);
	mediump vec4 c;
	if (v_book.z > 0.5) {
		vec2 warp = (n.ra - 0.5) * 0.016;                       // finer than the texels of the book: tongues stay sharp close to the lens
		mediump vec2 g = book_glide(ball_tex, v_at, v_book.x, v_book.y, ball_last, false, ball_grid, ball_reach, warp, dx, dy);
		mediump float k = (n.r + n.g - 1.0) * 0.5;
		mediump float a = clamp(g.y + k * 0.5 * g.y * (1.0 - g.y), 0.0, 1.0);
		c = book_flame(vec2(clamp(g.x * v_gas.x + k * 0.14, 0.0, 1.0), a), thin * mix(1.0, 0.40, before * smoothstep(0.10, 0.40, v_gas.z)) * gas_torn(n.r + 0.5 * (n.g - 0.5), gas_before(v_own)));
	} else {
		mediump vec4 g = book_glide_steam(wisp_tex, wisp_motion, v_at, v_book.x, v_book.y, wisp_last, wisp_grid, wisp_reach, (n.ra - 0.5) * 0.010, dx, dy);
		mediump float a = g.a * thin * mix(1.0, 0.40, before);
		mediump vec3 lit = book_lit(g, v_sun, sun_color * 0.55, sky_color * 0.9);
		if (v_book.w > 0.5) {
			lit *= vec3(0.075, 0.064, 0.056) * v_gas.x;
		} else {
			lit *= v_gas.x;
			a *= 1.0 - smoothstep(1.00, 1.70, v_edge.y);          // steam is gone below head height
		}
		c = vec4(lit * a, a);
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
