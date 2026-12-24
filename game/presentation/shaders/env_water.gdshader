// Pool surface. Clear water over the real basin: looking down you see the tiles, at a grazing angle it mirrors the sky.
// The mirror is analytic: each reflected ray either clears the court walls (sky, sun glitter) or lands on them, so the pool
// sits in its courtyard instead of showing painted clouds. Rim foam, wind ripples and rings around the channel inlet.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

#include "env_sky_common.gdshaderinc"

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 pool_rect = vec4(7.0, -5.0, 13.0, 3.0);  // min x, min z, max x, max z
uniform vec2 inlet = vec2(13.0, 0.0);
uniform float wall_dist = 16.0;
uniform float wall_top = 3.5;
uniform vec4 wall_light = vec4(0.4, 0.9, 0.2, 0.2);   // how sunlit the north, east, south and west walls are
uniform vec3 wall_color = vec3(0.46, 0.36, 0.25);
uniform vec3 water_color = vec3(0.030, 0.115, 0.120); // light scattered back by the water itself
uniform float ripple = 0.10;
uniform float turbidity = 2.6;                        // opacity per metre of water crossed
uniform float water_depth = 0.25;
uniform float motion : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME;
	vec2 n1 = texture(ripple_tex, p * 0.31 + vec2(0.018, 0.011) * t).rg - 0.5;
	vec2 n2 = texture(ripple_tex, p * 0.83 + vec2(-0.027, 0.022) * t + 0.3).rg - 0.5;
	vec2 to_in = p - inlet;
	float rd = length(to_in);
	float ring = sin(rd * 17.0 - t * 6.0) * exp(-rd * 1.15) * motion;
	vec2 slope = (n1 * 1.3 + n2 * 0.8) * ripple + to_in / max(rd, 0.05) * ring * 0.085;
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	float nv = clamp(dot(n, v), 0.02, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - nv, 5.0);
	vec3 r = reflect(-v, n);
	r.y = abs(r.y) + 0.004;

	// where does the reflected ray meet the courtyard box?
	vec2 far = (sign(r.xz) * wall_dist - p) / (abs(r.xz) + 1e-4) * sign(r.xz) * sign(r.xz);
	far = abs((sign(r.xz) * wall_dist - p) / (r.xz + sign(r.xz) * 1e-4));
	bool x_wall = far.x < far.y;
	float hy = v_world.y + r.y * min(far.x, far.y);
	float lit = x_wall ? (r.x > 0.0 ? wall_light.y : wall_light.w) : (r.z > 0.0 ? wall_light.z : wall_light.x);
	vec3 wall = wall_color * lit * mix(0.62, 1.0, smoothstep(0.0, 0.9, hy)) * mix(1.0, 0.45, smoothstep(2.90, 2.96, hy) * (1.0 - smoothstep(3.10, 3.16, hy)));
	vec3 sky = env_sky_gradient(r);
	vec4 cl = env_clouds(r, t);
	sky = mix(sky, cl.rgb, cl.a);
	float lat = degrees(asin(clamp(r.y, 0.0, 1.0)));
	vec4 vis = texture(vista_tex, vec2(atan(r.x, -r.z) / TAU + 0.5, clamp((30.0 - lat) / 36.0, 0.0, 0.995)));
	sky = mix(sky, vis.rgb / 0.62, vis.a);
	vec3 refl = mix(wall, sky, smoothstep(wall_top - 0.08, wall_top + 0.08, hy));
	float sd = max(dot(r, sun_dir), 0.0);
	vec3 glint = sun_glow * (pow(sd, 420.0) * 9.0 + pow(sd, 60.0) * 0.35) * sun_disc;

	// distance to the rim: soft broken foam and a wet, slightly brighter meniscus
	vec2 dm = min(p - pool_rect.xy, pool_rect.zw - p);
	float rim = min(dm.x, dm.y);
	float fw = 0.045 + 0.055 * (n1.x + n2.y + 0.5);
	float foam = (1.0 - smoothstep(fw * 0.35, fw, rim)) * 0.55;
	float broken = smoothstep(-0.10, 0.22, n2.x + n1.y * 0.6);
	foam = foam * mix(0.35, 1.0, broken) + exp(-rd * 2.6) * smoothstep(-0.05, 0.25, n2.y + n1.x * 0.7) * 0.7;
	foam = clamp(foam, 0.0, 1.0);

	float path = water_depth / max(v.y, 0.12);
	float body = 1.0 - exp(-turbidity * path);
	vec3 scatter = water_color * (0.75 + 0.5 * n1.y);
	// premultiplied composition of mirror over tinted water, then back to straight alpha
	float a = fres + (1.0 - fres) * body;
	vec3 c = (refl * fres + scatter * (1.0 - fres) * body) / max(a, 1e-3);
	c = mix(c, cloud_lit * 0.62, foam);
	a = max(a, foam * 0.8);
	c += glint * 1.0;
	a = clamp(a + dot(glint, vec3(0.33)) * 0.5, 0.0, 1.0);
	ALBEDO = c;
	ALPHA = a;
}
