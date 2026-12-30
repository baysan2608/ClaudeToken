// One look for all samples: absorption by real thickness, refraction of the picture behind, sky mirror, sun glint, foam.
// #define NO_SCREEN: no screen read, the ray is bent into a small picture of the court instead (no pass break on a tile GPU).
#ifdef NO_SCREEN
uniform samplerCube court : source_color, filter_linear_mipmap;
uniform vec3 box_lo = vec3(-9.0, 0.0, -9.0);
uniform vec3 box_hi = vec3(9.0, 9.0, 9.0);
uniform vec3 court_at = vec3(0.0, 1.6, 0.0);
#else
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
#endif
uniform vec3 sun_dir = vec3(0.55, 0.62, 0.56);
uniform vec3 sun_color = vec3(1.7, 1.45, 1.15);
uniform vec3 sky_top = vec3(0.36, 0.48, 0.66);
uniform vec3 sky_low = vec3(0.56, 0.50, 0.44);

#ifdef NO_SCREEN
vec3 court_ray(vec3 p, vec3 d) {
	vec3 t = max((box_lo - p) / d, (box_hi - p) / d);
	return textureLod(court, p + d * min(t.x, min(t.y, t.z)) - court_at, 0.0).rgb;
}
#endif

// n, v in view space, thick in metres, foam 0..1, p in view space
vec3 water_look(vec3 n, vec3 v, vec3 p, float thick, float foam, vec2 suv, mat4 view, mat4 inv_view) {
	vec3 up = mat3(view) * vec3(0.0, 1.0, 0.0);
	vec3 l = normalize(mat3(view) * sun_dir);
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float k = 1.0 - nv;
	float fres = 0.02 + 0.98 * k * k * k * k * k;
	vec3 r = reflect(-v, n);
	float ry = dot(r, up);
	vec3 trans = exp(-vec3(5.2, 1.5, 0.75) * thick);
#ifdef NO_SCREEN
	vec3 wp = (inv_view * vec4(p, 1.0)).xyz;
	vec3 bg = court_ray(wp, mat3(inv_view) * refract(-v, n, 0.75) + vec3(1e-4));
	vec3 sky = court_ray(wp, mat3(inv_view) * r + vec3(1e-4));
#else
	vec2 off = -n.xy * vec2(1.0, -1.0) * (0.10 + 0.55 * thick) * vec2(0.46, 1.0) * clamp(4.0 / max(-p.z, 1.0), 0.2, 1.0);
	vec3 bg = texture(screen_tex, suv + off).rgb;
	vec3 sky = mix(sky_low, sky_top, smoothstep(-0.1, 0.5, ry)) * mix(0.45, 1.25, smoothstep(-0.4, 0.4, ry));
#endif
	vec3 h = normalize(l + v);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float spec = pow(nh, 420.0) * 14.0 + pow(nh, 60.0) * 0.35;
	float back = clamp(dot(n, -l) * 0.5 + 0.5, 0.0, 1.0);
	vec3 body = vec3(0.02, 0.105, 0.13) * sun_color * (1.0 - trans) * (0.55 + 1.2 * back * back);
	vec3 c = bg * trans * (1.0 - fres) + body + sky * fres + sun_color * spec;
	vec3 white = vec3(0.86, 0.90, 0.92) * (0.36 + 0.42 * sun_color * clamp(dot(n, l) * 0.5 + 0.5, 0.0, 1.0));
	return mix(c, white, clamp(foam, 0.0, 1.0));
}
