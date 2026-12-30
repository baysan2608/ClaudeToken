// Pool surface. Clear water over the real basin: looking down you see the tiles, at a grazing angle it mirrors the sky.
// The mirror is analytic: each reflected ray either clears the court walls (sky, mesas, sun glitter) or lands on them, where a baked
// panorama of the four walls (tools/blender_env/build_court.py) shows arches, stone and lamps. No screen copy.
// Foam only where water falls in or was just struck; elsewhere the surface meets the stone in a thin dark line. Rings spread from the inlets and
// from whatever pushes the water (WorldForce).
//   ENV_TIER 2: 7 reads (swell, two ripples, sparks, walls, backdrop, one cloud layer)
//   ENV_TIER 1: 4 reads (swell, ripple, walls, backdrop)      ENV_TIER 0: 2 reads (still ripple, walls)
#include "env_sky_common.gdshaderinc"

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
#if ENV_TIER >= 1
uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear_mipmap;
#endif
uniform sampler2D walls_tex : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform vec4 pool_rect = vec4(7.0, -5.0, 13.0, 3.0);  // min x, min z, max x, max z
uniform vec4 dry[4];                                  // islands inside it, same layout
uniform int dry_count = 0;
uniform vec4 inlets = vec4(13.0, 0.0, 99.0, 99.0);    // up to two places where water runs in (x, z)
uniform float wall_dist = 16.0;
uniform vec3 wall_sky = vec3(0.4);                    // light on the walls from the sky and from the sun
uniform vec3 wall_sun = vec3(1.0);
uniform vec3 wall_lamp = vec3(1.0, 0.5, 0.2);
uniform vec3 water_color = vec3(0.030, 0.115, 0.120); // light scattered back by the water itself
uniform float ripple = 0.10;
uniform float turbidity = 1.5;                        // opacity per metre of water crossed
uniform float water_depth = 0.25;
uniform float shelf_depth = 0.45;                     // depth of the inner step, as a share of water_depth
uniform float rain = 0.0;
uniform float wobble = 0.65;                          // how far the ripples bend what is mirrored and what lies below
#if ENV_TIER >= 1
global uniform mat4 push_ring;                        // see env_push.gdshaderinc
global uniform mat4 push_how;
global uniform float push_clock;
#endif

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
#if ENV_TIER == 0
	float t = 0.0;
#else
	float t = TIME;
#endif
	float dist = length(VERTEX);
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);

	// swell first: metre-long waves that are still there when the fine ripples have averaged out in the mip-maps
	vec4 r1 = texture(ripple_tex, p * 0.31 + vec2(0.018, 0.011) * t);
	vec2 n1 = r1.rg - 0.5;
#if ENV_TIER >= 1
	vec2 n0 = texture(ripple_tex, p * 0.085 + vec2(0.0075, 0.0045) * t).rg - 0.5;
#else
	vec2 n0 = n1.yx * 0.6;
#endif
#if ENV_TIER == 2
	vec3 r2 = texture(ripple_tex, p * 0.83 + vec2(-0.027, 0.022) * t * (1.0 + 2.0 * rain) + 0.3).rgb;
	vec2 n2 = (r2.rg - 0.5) * (1.0 + 0.8 * rain);
#else
	vec3 r2 = r1.gbr;
	vec2 n2 = n1.yx * 0.5;
#endif
	vec2 slope = (n0 * 1.7 + n1 * 1.2 + n2 * 0.7) * ripple * wobble;
	float churn = 0.0;

	// the nearest stone, which way it lies, and how much nearer than the next: rings come back from it
	vec4 dm = vec4(p - pool_rect.xy, pool_rect.zw - p);
	float rim = min(min(dm.x, dm.z), min(dm.y, dm.w));
	vec2 to_rim = rim == dm.x ? vec2(-1.0, 0.0) : (rim == dm.z ? vec2(1.0, 0.0) : (rim == dm.y ? vec2(0.0, -1.0) : vec2(0.0, 1.0)));
	float next_rim = rim == dm.x || rim == dm.z ? min(dm.y, dm.w) : min(dm.x, dm.z);
	for (int i = 0; i < dry_count; i++) {
		vec4 q4 = vec4(dry[i].xy - p, p - dry[i].zw);
		vec2 q = max(q4.xy, q4.zw);
		float d = max(q.x, q.y);
		if (d < rim) {
			next_rim = rim;
			rim = d;
			to_rim = q.x > q.y ? vec2(q4.x > q4.z ? 1.0 : -1.0, 0.0) : vec2(0.0, q4.y > q4.w ? 1.0 : -1.0);
		} else {
			next_rim = min(next_rim, d);
		}
	}
#if ENV_TIER >= 1
	vec2 i0 = p - inlets.xy;
	vec2 i1 = p - inlets.zw;
	vec2 to_in = dot(i0, i0) < dot(i1, i1) ? i0 : i1;
	float rd = length(to_in);
	slope += to_in / max(rd, 0.05) * (sin(rd * 17.0 - t * 6.0) * exp(-rd * 1.15) * 0.085);
	churn = exp(-rd * 2.2);
	for (int i = 0; i < 2 + ENV_TIER; i++) {      // struck water: a train of three rings runs out from the place, white water where it was struck
		float power = push_how[i].y;
		if (power > 0.0) {
			vec2 o = p - push_ring[i].xy;
			float r = length(o);
			float age = push_clock - push_ring[i].w;
			float q = r - 1.25 * age;
			float amp = power * exp(-0.85 * age) / (0.7 + 0.45 * r);
			slope += o / max(r, 0.05) * (sin(q * 21.0) * exp(-q * q * 9.0) * amp * 0.42);
			float over = dot(p + to_rim * rim - push_ring[i].xy, to_rim);       // how far the rim is from the place
			if (power > 0.4 && over > 0.0 && age > over * 0.8) {                  // as if a second one ran in from behind the stone
				o = p - push_ring[i].xy - to_rim * (2.0 * over);
				r = length(o);
				q = r - 1.25 * age;
				slope += o / max(r, 0.05) * (sin(q * 21.0) * exp(-q * q * 9.0) * power * exp(-0.60 * age) / (0.7 + 0.45 * r) * 0.36 * smoothstep(0.0, 0.5, next_rim - rim));
			}
			churn = max(churn, power * exp(-r * r * 5.0 / (0.25 + power) - 2.6 * age));
		}
	}
#endif
#if ENV_TIER == 2
	if (rain > 0.0 && dist < 14.0) {      // one drop per 32 cm cell, each on its own clock, spreading for half a second
		vec2 cell = floor(p * 3.1);
		vec2 h = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)))) * 43758.55);
		float age = fract(TIME * 0.9 + h.x + h.y * 3.0);
		vec2 q = (fract(p * 3.1) - 0.3 - 0.4 * h) / 3.1;
		float qd = length(q);
		float ring = (qd - age * 0.22) * 55.0;
		slope += q / max(qd, 0.01) * sin(ring) * exp(-ring * ring * 0.18) * (1.0 - smoothstep(0.0, 0.62, age)) * (1.0 - smoothstep(5.0, 13.0, dist)) * 0.20;
	}
#endif
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	float nv = clamp(dot(n, v), 0.02, 1.0);
	float f1 = 1.0 - nv;
	float fres = 0.03 + 0.97 * f1 * f1 * f1 * f1;
	vec3 r = reflect(-v, n);
	r.y = abs(r.y) + 0.004;

	// where does the reflected ray meet the courtyard box?
	vec2 far = (sign(r.xz) * wall_dist - p) / (r.xz + sign(r.xz) * 1e-4);
	bool side = far.x < far.y;
	float hit = min(far.x, far.y);
	float hy = v_world.y + r.y * hit;
	float along = side ? p.y + r.z * hit : p.x + r.x * hit;
	float row = side ? (r.x > 0.0 ? 1.0 : 3.0) : (r.z > 0.0 ? 2.0 : 0.0);
	along = row < 1.5 ? along : -along;
	float hv = clamp(hy / 5.2, 0.02, 0.985);
	vec4 wl = textureLod(walls_tex, vec2(along / 32.0 + 0.5, (row + 1.0 - hv) * 0.25), 0.6);
	vec3 wall = wall_sky * wl.r + wall_sun * wl.g + wall_lamp * wl.b;
	vec3 sky = env_sky_gradient(r);
#if ENV_TIER == 2
	{
		vec2 cp = r.xz / (r.y + 0.075);
		vec4 cl = texture(cloud_tex, cp * 0.085 + vec2(0.0011, -0.0004) * TIME);
		float cov = clamp((cl.r * 1.2 - 0.18) * cloud_cover, 0.0, 1.0);
		sky = mix(sky, mix(cloud_shade, cloud_lit, clamp(cl.g * 1.1 - 0.05, 0.0, 1.0)), cov * (0.35 + 0.65 * smoothstep(0.0, 0.10, r.y)));
	}
#endif
#if ENV_TIER >= 1
	float lat = 57.3 * r.y * (1.0 + 0.17 * r.y * r.y);
	vec4 vis = texture(vista_tex, vec2(atan(r.x, -r.z) / TAU + 0.5, clamp((30.0 - lat) / 36.0, 0.002, 0.995)));
	sky = mix(sky, vis.rgb / 0.62, vis.a);
#endif
	vec3 refl = mix(sky, wall, wl.a * (1.0 - smoothstep(4.9, 5.2, hy)));
	vec3 glint = vec3(0.0);
#if ENV_TIER >= 1
	if (sun_disc > 0.0) {
		float sd = max(dot(r, sun_dir), 0.0);
		glint = sun_glow * (pow(sd, 420.0) * 9.0 + pow(sd, 60.0) * 0.35);
		// broken glitter: small steep facets that lean towards the sun, grouped into streaks by the swell
		vec2 sh = normalize(sun_dir.xz);
		float lean = dot(n1 + n2, sh);
		float away = smoothstep(5.0, 15.0, dist);              // far ripples average out, so fewer and softer ones have to do
		float facet = smoothstep(mix(0.075, 0.035, away), mix(0.24, 0.13, away), lean) * smoothstep(-0.02, 0.06, dot(n0, sh));
#if ENV_TIER == 2
		// a finer octave, squeezed along the view, cuts each facet into short soft sparks a few centimetres long
		vec2 vd = normalize(v.xz + 1e-4);
		vec2 fp = vec2(dot(p, vd) * 0.9, dot(p, vec2(-vd.y, vd.x)) * 2.6);
		float spark = texture(ripple_tex, fp * 1.15 + vec2(0.05, 0.031) * t).b;
		facet *= mix(smoothstep(0.14, 0.50, spark), 0.5, away * 0.6);
#else
		facet *= 0.5;
#endif
		glint += sun_glow * facet * facet * mix(7.0, 2.6, away);
	}
#endif

	float foam = clamp(churn * smoothstep(-0.08, 0.20, n2.y + n1.x * 0.7) * smoothstep(0.10, 0.36, r1.b + r2.b * 0.8 + churn * 0.25) * 1.05, 0.0, 1.0);
	float line = 1.0 - smoothstep(0.010, 0.030 + 0.03 * n1.x + fwidth(rim), rim);      // wet stone, scum and shade where the surface ends

	// light bends down into the water, so even a grazing look crosses little of it and the tiles stay visible
	float shelf = 1.0 - smoothstep(0.22, 0.62, rim);      // the inner step lies half as deep
	float path = water_depth * mix(1.0, shelf_depth, shelf) / sqrt(1.0 - (1.0 - v.y * v.y) * 0.5625);
	float body = 1.0 - exp(-turbidity * path);
	vec3 scatter = water_color * mix(vec3(1.0), vec3(1.7, 1.6, 1.45), shelf) * (1.0 + 2.2 * n0.y + 1.2 * n1.y);
	// premultiplied composition of mirror over tinted water, then back to straight alpha
	float a = fres + (1.0 - fres) * body;
	vec3 c = (refl * fres + scatter * (1.0 - fres) * body) / max(a, 1e-3);
	c = mix(c, water_color * 0.25, line * 0.75);
	a = max(a, line * 0.70);
	c = mix(c, cloud_lit * 0.80, foam);
	a = max(a, foam * 0.9);
	c += glint;
	a = clamp(a + dot(glint, vec3(0.33)) * 0.22, 0.0, 1.0);
	ALBEDO = c;
	ALPHA = a;
}
