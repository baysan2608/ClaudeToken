// The visible sky: gradient, sun, drifting cloud decks and the rendered mesa backdrop, in one opaque full-sky draw.
// Drawn on an inward sphere pinned to the far plane, after everything opaque (render_priority), so walls and trees hide it before it
// costs anything. It must write depth: without that the engine moves it to the transparent pass, over flames and effects. Reads: one for the backdrop plus 3, 2 or 1 cloud layers by ENV_TIER.
#include "env_sky_common.gdshaderinc"
#include "env_weather.gdshaderinc"

uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 vista_lat = vec2(-6.0, 30.0);    // elevation range of the strip, degrees
uniform vec3 vista_tint = vec3(1.0);
uniform float mist_share : hint_range(0.0, 1.0) = 0.5;
uniform vec3 far_glow = vec3(0.0);            // storm only: the colour of lightning deep inside the far clouds (`flash`; no trunk, never a bolt)
uniform vec3 rain_air = vec3(0.0);            // colour of the sheets of rain before the hills

uniform vec4 moon = vec4(0.0);                // night only: xyz direction, w its radius in radians; 0: no moon
uniform float stars = 0.0;

varying vec3 v_dir;
varying mediump float v_sheet;                // rain hanging before the hills and the low sky

void vertex() {
	v_dir = VERTEX;
	vec4 clip = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz * 50.0, 1.0);
	clip.z = clip.w * 1e-6;   // reversed Z: just in front of the far plane
	POSITION = clip;
	vec3 far = INV_VIEW_MATRIX[3].xyz + VERTEX * vec3(70.0, 0.0, 70.0);
	v_sheet = env_sheets(far + vec3(0.0, VERTEX.y * 60.0, 0.0), 70.0) * (1.0 - smoothstep(0.08, 0.52, VERTEX.y));
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 c = env_sky_gradient(d);
	vec4 cl = env_clouds(d, TIME);
	float sd = dot(d, sun_dir);
	float disc = smoothstep(0.99940, 0.99975, sd) * sun_disc;
	c += sun_glow * disc * 5.0;
	if (stars > 0.0) {      // one star in about every fourth cell of a grid over the dome; faint ones by far the most
		vec2 q = d.xz / (max(d.y, 0.0) + 0.42) * 19.0;
		vec2 cell = floor(q);
		vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5453);
		float r = length(q - cell - 0.2 - 0.6 * h.xy);
		float mag = smoothstep(0.74, 1.0, h.z);
		float tw = 0.85 + 0.15 * sin(TIME * (2.0 + 3.0 * h.x) + h.y * 40.0);
		c += mix(vec3(0.75, 0.86, 1.0), vec3(1.0, 0.86, 0.70), step(0.8, h.y)) * (1.0 - smoothstep(0.02, 0.026 + 0.045 * mag, r)) * step(0.74, h.z) * (0.10 + mag * mag * mag * 1.3)
			* tw * stars * smoothstep(0.03, 0.30, d.y);
	}
	float veil = 1.0;
	if (moon.w > 0.0) {
		float a = acos(clamp(dot(d, moon.xyz), -1.0, 1.0)) / moon.w;      // 1 at the rim
		if (a < 1.1) {
			vec3 side = normalize(cross(moon.xyz, vec3(0.0, 1.0, 0.0)));
			vec2 m = vec2(dot(d, side), dot(d, cross(side, moon.xyz))) / moon.w;
			float sea = textureLod(cloud_tex, m * 0.11 + 0.23, 2.0).r;
			vec3 face = vec3(1.0, 0.95, 0.84) * (1.10 - 0.42 * smoothstep(0.25, 0.75, sea)) * (0.80 + 0.20 * sqrt(max(1.0 - a * a, 0.0)));
			float in_disc = 1.0 - smoothstep(0.965, 1.0, a);
			c = mix(c, face * 1.25, in_disc);
			veil = 1.0 - 0.72 * in_disc;
		}
		c += vec3(0.30, 0.38, 0.52) * (0.30 / (1.0 + a * a * 0.55) + 0.05 / (1.0 + a * 0.18)) * step(0.0, a);
	}
	c = mix(c, cl.rgb, cl.a * (1.0 - 0.5 * disc) * veil);
	if (flash.w > 0.0) {      // from inside: bright where the bank is thick around it, its folds stay dark, a breath of it on the whole deck
		float g = max(dot(d, flash.xyz), 0.0);
		g *= g; g *= g;
		float wide = g;
		g *= g; g *= g;
		c += far_glow * flash.w * (0.07 + 0.26 * wide + 1.15 * g) * (0.25 + 0.75 * cl.a) * (0.15 + dot(cl.rgb, vec3(1.1)));
	}
	float lat = 57.2958 * d.y * (1.0 + 0.1667 * d.y * d.y);      // asin, good to 0.2 degrees below the top of the strip
	vec4 v = texture(vista_tex, vec2(UV.x, clamp((vista_lat.y - lat) / (vista_lat.y - vista_lat.x), 0.002, 0.995)));   // the top row is fully transparent
	v.rgb *= 1.0 / 0.62;
#if ENV_TIER >= 2
	// the mist in the valley is never still: it thickens and thins along the feet of the rocks, a bank passing in about a minute
	float mist = texture(cloud_tex, vec2(UV.x * 5.0 - TIME * 0.0011, lat * 0.035 + 0.13)).r;
	v.rgb = mix(v.rgb, sky_horizon * 0.55 + cloud_lit * 0.25, clamp(mist * 1.5 - 0.35, 0.0, 1.0) * mist_share * smoothstep(6.5, 2.0, lat));
#endif
	c = mix(c, v.rgb * vista_tint, v.a * step(lat, vista_lat.y));
	if (v_sheet > 0.0) c = mix(c, rain_air * (1.0 + 0.8 * flash.w), v_sheet);
	ALBEDO = c;
}
