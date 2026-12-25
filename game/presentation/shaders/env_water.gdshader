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
uniform float turbidity = 1.5;                        // opacity per metre of water crossed
uniform float water_depth = 0.25;
uniform float motion : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * motion;                              // the lowest tier holds the water still and skips five of seven reads
	float dist = length(VERTEX);
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);

	// swell first: metre-long waves that are still there when the fine ripples have averaged out in the mip-maps
	vec2 n0 = texture(ripple_tex, p * 0.085 + vec2(0.0075, 0.0045) * t).rg - 0.5;
	vec4 r1 = texture(ripple_tex, p * 0.31 + vec2(0.018, 0.011) * t);
	vec2 n1 = r1.rg - 0.5;
	vec3 r2 = motion > 0.0 ? texture(ripple_tex, p * 0.83 + vec2(-0.027, 0.022) * t + 0.3).rgb : r1.gbr;
	vec2 n2 = motion > 0.0 ? r2.rg - 0.5 : n1.yx * 0.5;
	vec2 to_in = p - inlet;
	float rd = length(to_in);
	float ring = sin(rd * 17.0 - t * 6.0) * exp(-rd * 1.15) * motion;
	vec2 slope = (n0 * 1.7 + n1 * 1.2 + n2 * 0.7) * ripple + to_in / max(rd, 0.05) * ring * 0.085;
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	float nv = clamp(dot(n, v), 0.02, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - nv, 4.2);
	vec3 r = reflect(-v, n);
	r.y = abs(r.y) + 0.004;

	// where does the reflected ray meet the courtyard box? There it sees plinth, masonry bays, pilasters and pale coping
	vec2 far = abs((sign(r.xz) * wall_dist - p) / (r.xz + sign(r.xz) * 1e-4));
	bool x_wall = far.x < far.y;
	float hit = min(far.x, far.y);
	float hy = v_world.y + r.y * hit;
	float along = x_wall ? p.y + r.z * hit : p.x + r.x * hit;
	float lit = x_wall ? (r.x > 0.0 ? wall_light.y : wall_light.w) : (r.z > 0.0 ? wall_light.z : wall_light.x);
	float pil = 1.0 - smoothstep(0.30, 0.55, abs(fract(along * 0.25) - 0.5) * 4.0);      // pilasters at 2, 6, 10, 14 m
	vec3 wall = wall_color * lit * (0.70 + 0.42 * pil);
	wall = mix(vec3(0.045, 0.045, 0.050) * (0.4 + lit), wall, smoothstep(0.30, 0.60, hy));
	wall = mix(wall, wall_color * 1.40 * lit, smoothstep(2.9, 3.2, hy));
	vec3 sky = env_sky_gradient(r);
	if (motion > 0.0) {
		vec4 cl = env_clouds(r, TIME);
		sky = mix(sky, cl.rgb, cl.a);
		float lat = degrees(asin(clamp(r.y, 0.0, 1.0)));
		vec4 vis = texture(vista_tex, vec2(atan(r.x, -r.z) / TAU + 0.5, clamp((30.0 - lat) / 36.0, 0.0, 0.995)));
		sky = mix(sky, vis.rgb / 0.62, vis.a);
	}
	vec3 refl = mix(wall, sky, smoothstep(wall_top - 0.35, wall_top + 0.45, hy));
	float sd = max(dot(r, sun_dir), 0.0);
	vec3 glint = sun_glow * (pow(sd, 420.0) * 9.0 + pow(sd, 60.0) * 0.35) * sun_disc;
	// broken glitter: small steep facets that lean towards the sun, grouped into streaks by the swell
	float lean = dot(n1 + n2, normalize(sun_dir.xz));
	float away = smoothstep(5.0, 15.0, dist);              // far ripples average out, so fewer and softer ones have to do
	// a finer octave, squeezed along the view, cuts each facet into short soft sparks a few centimetres long
	vec2 vd = normalize(v.xz + 1e-4);
	vec2 fp = vec2(dot(p, vd) * 0.9, dot(p, vec2(-vd.y, vd.x)) * 2.6);
	float spark = motion > 0.0 ? texture(ripple_tex, fp * 1.15 + vec2(0.05, 0.031) * t).b : 0.5;
	float facet = smoothstep(mix(0.075, 0.035, away), mix(0.24, 0.13, away), lean) * smoothstep(-0.02, 0.06, dot(n0, normalize(sun_dir.xz)));
	facet *= mix(smoothstep(0.14, 0.50, spark), 0.5, away * 0.6);
	glint += sun_glow * facet * facet * mix(7.0, 2.6, away) * sun_disc;

	// rim: a bright meniscus where the water climbs the stone, then broken foam reaching 15-20 cm out
	vec2 dm = min(p - pool_rect.xy, pool_rect.zw - p);
	float rim = min(dm.x, dm.y);
	float reach = 0.165 + 0.30 * n1.x + 0.22 * n2.y + 0.25 * n0.x;
	float lace = smoothstep(0.16, 0.42, r1.b + r2.b * 0.8);
	float foam = (1.0 - smoothstep(reach * 0.45, max(reach, 0.03), rim)) * mix(0.30, 0.95, lace);
	float meniscus = 1.0 - smoothstep(0.018, 0.045 + fwidth(rim), rim);
	foam = max(foam, meniscus * 0.80) + exp(-rd * 2.2) * smoothstep(-0.08, 0.20, n2.y + n1.x * 0.7) * 0.85;
	foam = clamp(foam, 0.0, 1.0);

	// light bends down into the water, so even a grazing look crosses little of it and the tiles stay visible
	float shelf = 1.0 - smoothstep(0.22, 0.62, rim);      // the inner step lies half as deep
	float path = water_depth * mix(1.0, 0.45, shelf) / sqrt(1.0 - (1.0 - v.y * v.y) * 0.5625);
	float body = 1.0 - exp(-turbidity * path);
	vec3 scatter = water_color * mix(vec3(1.0), vec3(1.7, 1.6, 1.45), shelf) * (1.0 + 2.2 * n0.y + 1.2 * n1.y);
	// premultiplied composition of mirror over tinted water, then back to straight alpha
	float a = fres + (1.0 - fres) * body;
	vec3 c = (refl * fres + scatter * (1.0 - fres) * body) / max(a, 1e-3);
	c = mix(c, cloud_lit * 0.80, foam);
	a = max(a, foam * 0.9);
	c += glint;
	a = clamp(a + dot(glint, vec3(0.33)) * 0.22, 0.0, 1.0);
	ALBEDO = c;
	ALPHA = a;
}
