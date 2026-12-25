// Static sky that feeds ambient light and metal reflections. No TIME here on purpose: the radiance map is built once.
shader_type sky;

#include "env_sky_common.gdshaderinc"

uniform vec3 ground_near = vec3(0.30, 0.22, 0.15);   // light coming back up from the sunlit paving
uniform vec3 ground_far = vec3(0.42, 0.33, 0.28);
uniform vec3 fires = vec3(0.0);      // open fires standing low around the court, most of them east and west: ambient light for fighters and stones
uniform vec3 rim = vec3(0.0);        // night: cool light from behind and below the moon, for the edges of whoever stands before it
uniform float energy = 1.0;

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = env_sky_gradient(d);
	vec4 cl = env_clouds(d, 0.0);
	c = mix(c, cl.rgb, cl.a);
	vec3 g = mix(ground_far, ground_near, smoothstep(0.0, 0.5, -d.y));
	c = mix(g, c, smoothstep(-0.06, 0.04, d.y));
	c += fires * smoothstep(-0.60, -0.10, d.y) * (1.0 - smoothstep(0.05, 0.60, d.y)) * mix(0.55, 1.0, d.x * d.x);
	float m = max(dot(d, normalize(vec3(sun_dir.x, 0.35, sun_dir.z))), 0.0);
	c += rim * m * m * m;
	COLOR = c * energy;
}
