// Sky colour for a direction (linear). Used by env_sky_dome (visible sky), env_sky (static radiance) and env_water (reflections).
// ENV_TIER (default 2) sets how many cloud layers are read: 3, 2 or 1.
#ifndef ENV_TIER
#define ENV_TIER 2
#endif
uniform vec3 sky_zenith = vec3(0.10, 0.17, 0.34);
uniform vec3 sky_mid = vec3(0.34, 0.38, 0.48);
uniform vec3 sky_horizon = vec3(0.80, 0.56, 0.42);
uniform vec3 sun_glow = vec3(1.0, 0.55, 0.26);
uniform vec3 sun_dir = vec3(-0.795, 0.517, 0.318);   // court -> sun, normalised
uniform vec3 cloud_lit = vec3(1.0, 0.72, 0.52);
uniform vec3 cloud_shade = vec3(0.34, 0.33, 0.44);
uniform float cloud_cover : hint_range(0.0, 2.0) = 0.7;
uniform float sun_disc = 1.0;
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;

vec3 env_sky_gradient(vec3 d) {
	float h = max(d.y, 0.0);
	vec3 c = mix(sky_horizon, sky_mid, smoothstep(0.0, 0.22, h));
	c = mix(c, sky_zenith, smoothstep(0.12, 0.85, h));
	float sd = max(dot(d, sun_dir), 0.0);
	float s2 = sd * sd;
	float s4 = s2 * s2;
	float s10 = s4 * s4 * s2;
	float s80 = s10 * s10;
	s80 *= s80;
	s80 *= s80;
	// broad scatter hugs the horizon on the sun side, tight halo around the disc
	float side = 0.5 + 0.5 * dot(normalize(d.xz + 1e-4), normalize(sun_dir.xz));
	c += sun_glow * (0.34 * side * side * side * (1.0 - smoothstep(0.0, 0.55, h)) + 0.30 * s10 + 0.55 * s80 * s10);
	return c;
}

vec4 env_clouds(vec3 d, float t) {
	// flat decks overhead: perspective squeezes them into layered bars near the horizon, as in a real evening sky
	float inv = 1.0 / (max(d.y, 0.0) + 0.075);
	vec2 p = d.xz * inv;
	vec4 lo = texture(cloud_tex, p * 0.085 + vec2(0.0011, -0.0004) * t);
#if ENV_TIER >= 1
	vec4 lo2 = texture(cloud_tex, p * 0.23 + vec2(0.0022, -0.0007) * t + 0.37);
#else
	vec4 lo2 = lo;
#endif
#if ENV_TIER >= 2
	float hi = texture(cloud_tex, p * 0.047 + vec2(0.0005, 0.0002) * t + 0.61).b;
#else
	float hi = lo2.b;
#endif
	float cov = clamp((lo.r * 0.85 + lo2.r * 0.35 - 0.18) * cloud_cover, 0.0, 1.0);
	float light = clamp(lo.g * 0.7 + lo2.g * 0.4 - 0.05, 0.0, 1.0);
	float sd = max(dot(d, sun_dir), 0.0);
	sd *= sd; sd *= sd; sd *= sd;
	vec3 c = mix(cloud_shade, cloud_lit, light) + sun_glow * sd * (0.25 + 0.6 * (1.0 - cov));
	c *= mix(vec3(1.0), mix(vec3(1.26, 1.0, 0.78), vec3(1.0), smoothstep(0.05, 0.42, d.y)), sun_disc);      // low decks catch the evening light all round
	float fade = smoothstep(0.0, 0.10, d.y);
	float a = cov * (0.35 + 0.65 * fade);
	vec3 hc = mix(cloud_lit, cloud_shade, 0.25);
	float ha = hi * 0.42 * fade * cloud_cover * (1.0 - a);
	return vec4((c * a + hc * ha) / max(a + ha, 1e-4), a + ha);
}
