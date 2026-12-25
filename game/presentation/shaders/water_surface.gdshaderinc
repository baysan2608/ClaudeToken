// Shared look of liquid water for the globe, stream, shield and puddle. The including file declares shader_type /
// render_mode and may #define WATER_LITE to drop the screen read (quality 0: tinted alpha instead of refraction).
#ifndef WATER_LITE
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#endif
uniform sampler2D flow_tex : filter_linear_mipmap, repeat_enable;     // RG ripple normal, B foam web, A caustic lines
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
uniform vec3 absorb = vec3(0.78, 0.22, 0.12);        // per metre-ish of water, tuned for small volumes
uniform vec3 body_color = vec3(0.012, 0.066, 0.100); // light scattered back out of the volume
uniform vec3 sky_top = vec3(0.30, 0.40, 0.55);
uniform vec3 sky_low = vec3(0.52, 0.48, 0.44);

// n, v: view space (v toward the eye). thick: 0..1 path length through the water. foam: 0..1.
// Returns the finished colour (rgb) and coverage (a).
vec4 water_shade(vec3 n, vec3 v, vec2 screen_uv, float thick, float bend, float foam, float caustic, vec3 light_v, vec3 up_v) {
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.025 + 0.975 * pow(1.0 - nv, 4.0);
	vec3 r = reflect(-v, n);
	float ry = dot(r, up_v);
	vec3 sky = mix(sky_low, sky_top, smoothstep(-0.05, 0.6, ry)) * mix(0.35, 1.0, smoothstep(-0.5, 0.05, ry));
	vec3 h = normalize(light_v + v);
	float spec = pow(clamp(dot(n, h), 0.0, 1.0), 260.0) * 9.0 + pow(clamp(dot(n, h), 0.0, 1.0), 40.0) * 0.35;
	// light that went through and gathers on the far side of the volume
	float through = pow(clamp(dot(n, -light_v), 0.0, 1.0), 2.0) * (1.0 - nv * 0.6);
	vec3 scatter = body_color * sun_color * (0.35 + 0.65 * clamp(dot(n, light_v) * 0.5 + 0.5, 0.0, 1.0)) + vec3(0.09, 0.34, 0.42) * sun_color * through * 0.20;
	scatter += vec3(0.38, 0.58, 0.62) * sun_color * caustic * caustic * (0.06 + 0.50 * through);
	vec3 foam_c = vec3(0.80, 0.86, 0.88) * (0.22 + 0.42 * sun_color * clamp(dot(n, light_v) * 0.6 + 0.4, 0.0, 1.0));
	vec3 refl = sky * fres + sun_color * spec;
#ifdef WATER_LITE
	float a = clamp(0.42 + 0.40 * thick + fres * 0.5 + foam, 0.0, 0.96);
	vec3 c = scatter * (1.1 + thick) + refl;
	c = mix(c, foam_c, foam);
	return vec4(c, a);
#else
	vec2 off = -n.xy * bend;
	vec3 bg;
	bg.r = textureLod(screen_tex, screen_uv + off * 0.985, thick * 1.2).r;
	bg.g = textureLod(screen_tex, screen_uv + off, thick * 1.2).g;
	bg.b = textureLod(screen_tex, screen_uv + off * 1.02, thick * 1.2).b;
	vec3 trans = exp(-absorb * thick * 1.15);
	vec3 c = bg * trans * (1.0 - fres) + scatter * (0.35 + 0.95 * thick) + refl;
	c = mix(c, foam_c, clamp(foam, 0.0, 1.0));
	return vec4(c, 1.0);
#endif
}
