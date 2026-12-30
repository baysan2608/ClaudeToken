// What stands, runs or falls in the pool does to its skin (WadeFX): one patch of water per wader laid over the pool, raised where the legs push it,
// and clear wherever nothing happens. All of them are one draw.
//   VERTEX  metres round the wader, -z the way he goes
//   COLOR   a: 0 a wader (r, g how much of the left and right shin cuts the surface; b speed / 8 m/s)
//              0.5 a stone or a wall that is moved through it (r radius / 2 m, b speed / 8)      1 a place something went in
//   INSTANCE_CUSTOM  the shins at the surface: left x, z, right x, z (a wader), or age s, power, by chance, radius m (a place)
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;     // B clouding, G grain: tears the foam
uniform float now = 0.0;
uniform vec4 pool_rect = vec4(-99.0, -99.0, 99.0, 99.0);             // min x, min z, max x, max z
uniform vec4 dry[4];
uniform int dry_count = 0;
uniform vec3 sky_top = vec3(0.30, 0.40, 0.55);
uniform vec3 sky_low = vec3(0.52, 0.48, 0.44);
uniform vec3 ground_c = vec3(0.30, 0.25, 0.19);
uniform vec3 light = vec3(0.9);                                      // on white foam

varying vec3 v_world;
varying vec2 v_p;
varying flat vec4 v_how;
varying flat vec4 v_at;

// One thing of radius `ra` that goes with `v` m/s through the water, at `d` from it: height of the skin in m, and foam 0..1
vec2 round_it(vec2 d, float ra, float on, float v) {
	float r = length(d);
	float out_ = max(r - ra, 0.0);
	float ahead = -d.y / max(r, 0.01);
	float big = ra / 0.055;
	float grow = sqrt(big);
	float h = 0.011 * exp(-out_ * 40.0);                                                    // it climbs a little on what stands in it
	h += sin(out_ * 40.0 / grow - now * 9.0) * exp(-out_ * 4.5) * 0.0042 * (0.35 + min(v, 2.0)) * smoothstep(0.0, 0.05, out_);
	float bow = (out_ - 0.035 * grow - 0.008 * v) / (0.030 * grow + 0.004 * v);
	float crest = exp(-bow * bow) * smoothstep(-0.25, 0.85, ahead) * min(0.017 * v, 0.080) * min(grow, 2.4);
	h += crest;
	float b = max(d.y, 0.0);
	float bent = sin(b * 11.0 - now * 7.0 + d.x * 5.0) * 0.022 * smoothstep(0.1, 0.6, b);
	float arm = (abs(d.x) - ra - 0.02 - b * 0.34 + bent) / (0.038 * grow + 0.11 * b);
	float wake = exp(-arm * arm) * (0.72 + 0.28 * sin(b * 17.0 - now * 9.0)) * exp(-b * 1.45 / grow) * smoothstep(0.0, 0.10, b) * min(0.015 * v, 0.050) * min(grow, 2.0);
	h += wake;
	float behind = smoothstep(ra + 0.03 + 0.16 * b, 0.0, abs(d.x)) * smoothstep(0.0, 0.12, d.y);
	h += behind * exp(-b * 1.4 / grow) * (sin(b * 26.0 / grow - now * 14.0) * 0.010 - 0.012) * min(v * 0.4, 1.0);
	float foam = smoothstep(1.4, 4.5, v) * (crest * 10.0 / min(grow, 2.4) + wake * 15.0 + behind * exp(-b * 2.2 / grow) * 0.55);
	return vec2(h, foam) * on;
}

vec2 all_(vec2 p) {
	if (v_how.a > 0.75) {                                           // where something went in: the hollow it left closes, rises and rocks itself still
		float r = length(p) / max(v_at.w, 0.05);
		float a = v_at.x;
		float rock = -cos(a * 8.5) * exp(-a * 2.6) * exp(-r * r * 1.6) * 0.14 * v_at.y;
		float wide = 0.75 + 1.5 * (1.0 - exp(-a * 2.2));
		return vec2(rock, smoothstep(wide, wide * 0.35, r) * exp(-a * 1.25) * min(v_at.y * 1.6, 1.3));
	}
	float v = v_how.b * 8.0;
	if (v_how.a > 0.25) {
		return round_it(p, v_how.r * 2.0, 1.0, v);
	}
	vec2 l = round_it(p - v_at.xy, 0.055, v_how.r, v);
	vec2 r = round_it(p - v_at.zw, 0.055, v_how.g, v);
	return vec2(l.x + r.x, max(l.y, r.y));
}

void vertex() {
	v_how = COLOR;
	v_at = INSTANCE_CUSTOM;
	v_p = VERTEX.xz;
	float edge = smoothstep(1.0, 0.75, max(abs(v_p.x) / 1.3, v_p.y < 0.0 ? -v_p.y / 1.2 : v_p.y / 2.4));
	VERTEX.y += all_(v_p).x * edge;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = v_world.xz;
	if (w.x < pool_rect.x || w.y < pool_rect.y || w.x > pool_rect.z || w.y > pool_rect.w) {
		discard;
	}
	for (int i = 0; i < dry_count; i++) {
		if (w.x > dry[i].x && w.y > dry[i].y && w.x < dry[i].z && w.y < dry[i].w) {
			discard;
		}
	}
	float edge = smoothstep(1.0, 0.70, max(abs(v_p.x) / 1.3, v_p.y < 0.0 ? -v_p.y / 1.2 : v_p.y / 2.4));
	const float STEP = 0.012;
	vec2 here = all_(v_p);
	vec2 slope = vec2(all_(v_p + vec2(STEP, 0.0)).x - here.x, all_(v_p + vec2(0.0, STEP)).x - here.x) / STEP * edge;
	float steep = length(slope);
	mat3 m = mat3(MODEL_MATRIX);
	vec3 n = normalize(m * vec3(-slope.x, 1.0, -slope.y));
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	float k = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.05 + 0.95 * k * k * k * k;
	float ry = reflect(-v, n).y;
	vec3 sky = mix(ground_c, mix(sky_low, sky_top, smoothstep(0.10, 0.75, ry)), smoothstep(-0.05, 0.22, ry));
	// the skin bends towards the sky here and away from it there: light on one side of every wave, the dark of the water on the other
	float moved = smoothstep(0.02, 0.26, steep);
	float dark = moved * smoothstep(0.0, 0.5, dot(n.xz, v.xz) * 2.0) * 0.45;
	float shine = moved * clamp(fres * 0.9 + 0.03, 0.0, 0.34);
	vec4 a = texture(ice_tex, w * 1.9 + vec2(now * 0.05, 0.0));
	vec4 b = texture(ice_tex, w.yx * 4.3 - vec2(0.0, now * 0.09));
	float torn = a.b * 0.6 + b.g * 0.55;
	float foam = here.y * edge;
	foam = clamp(smoothstep(0.86 - foam * 0.48, 1.02 - foam * 0.40, torn) * smoothstep(0.02, 0.25, foam), 0.0, 1.0);
	if (v_how.a > 0.75) {                                           // bubbles that come up after a stone, and burst
		vec2 q = w * 17.0;
		vec2 c = floor(q);
		float h1 = fract(sin(dot(c, vec2(12.99, 78.23))) * 43758.5);
		float h2 = fract(h1 * 57.31);
		float up = fract(now * (0.9 + h2) + h1);
		float ring = distance(fract(q), vec2(0.3) + 0.4 * vec2(h1, h2));
		float size = 0.10 + 0.24 * up * h2;
		float skin = smoothstep(size, size - 0.05, ring) * (0.35 + 0.65 * smoothstep(size - 0.14, size - 0.03, ring));
		foam = max(foam, skin * step(0.45, h2) * smoothstep(1.0, 0.5, length(v_p) / (v_at.w * 1.5)) * smoothstep(0.25, 0.5, v_at.x) * smoothstep(2.6, 1.2, v_at.x) * min(v_at.y * 1.4, 1.0));
	}
	float al = 1.0 - (1.0 - dark) * (1.0 - shine);
	vec3 c = (vec3(0.012, 0.050, 0.055) * light * dark * (1.0 - shine) + sky * shine) / max(al, 1e-3);
	c = mix(c, vec3(0.78, 0.87, 0.90) * light, foam);
	ALBEDO = c;
	ALPHA = max(al, foam * 0.80);
}
