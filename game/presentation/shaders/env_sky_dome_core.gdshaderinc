// The visible sky: gradient, sun, drifting cloud decks and the rendered mesa backdrop, in one opaque full-sky draw.
// Drawn on an inward sphere pinned to the far plane, after everything opaque (render_priority), so walls and trees hide it before it
// costs anything. It must write depth: without that the engine moves it to the transparent pass, over flames and effects. Reads: one for the backdrop plus 3, 2 or 1 cloud layers by ENV_TIER.
#include "env_sky_common.gdshaderinc"

uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 vista_lat = vec2(-6.0, 30.0);    // elevation range of the strip, degrees
uniform vec3 vista_tint = vec3(1.0);
uniform vec3 far_glow = vec3(0.0);            // storm only: rare, slow glow deep inside the far cloud bank (never a flash, never a bolt)

varying vec3 v_dir;
varying flat vec4 v_glow;                     // xyz: direction of the current glow, w: its strength

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_dir = VERTEX;
	vec4 clip = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz * 50.0, 1.0);
	clip.z = clip.w * 1e-6;   // reversed Z: just in front of the far plane
	POSITION = clip;
	// one swell of light about every 11 s, a second and a half long, low over the horizon
	float cell = floor(TIME / 11.0);
	float t = TIME - cell * 11.0 - 2.0 - 5.0 * hash1(cell);
	float az = hash1(cell + 7.0) * TAU;
	v_glow = far_glow.r <= 0.0 ? vec4(0.0) : vec4(normalize(vec3(sin(az), 0.17, -cos(az))), smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.4, 1.7, t)) * (0.6 + 0.4 * sin(t * 9.0)));
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 c = env_sky_gradient(d);
	vec4 cl = env_clouds(d, TIME);
	float sd = dot(d, sun_dir);
	float disc = smoothstep(0.99940, 0.99975, sd) * sun_disc;
	c += sun_glow * disc * 5.0;
	c = mix(c, cl.rgb, cl.a * (1.0 - 0.5 * disc));
	if (v_glow.w > 0.0) {
		float g = max(dot(d, v_glow.xyz), 0.0);
		g *= g; g *= g; g *= g; g *= g;
		c += far_glow * g * v_glow.w * (0.35 + 0.65 * cl.a) * (0.4 + dot(cl.rgb, vec3(0.8)));
	}
	float lat = 57.2958 * d.y * (1.0 + 0.1667 * d.y * d.y);      // asin, good to 0.2 degrees below the top of the strip
	vec4 v = texture(vista_tex, vec2(UV.x, clamp((vista_lat.y - lat) / (vista_lat.y - vista_lat.x), 0.002, 0.995)));   // the top row is fully transparent
	c = mix(c, v.rgb * (1.0 / 0.62) * vista_tint, v.a);
	ALBEDO = c;
}
