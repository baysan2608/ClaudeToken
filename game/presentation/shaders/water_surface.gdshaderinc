// Shared look of water in the air: the skin of WaterBody, the guard, thrown sheets. The including file declares shader_type /
// render_mode and may #define WATER_LITE to drop the screen read (quality 0: tinted alpha instead of refraction).
// How much brighter far away: thrown water is many small faces, a guard is one broad pane somebody stands behind.
#ifdef PANE
const float FAR_GLINT = 0.12;
const float FAR_FOAM = 0.65;
const float CORE = 0.0;
#else
const float FAR_GLINT = 0.30;
const float FAR_FOAM = 0.62;
#ifdef SHEET
const float CORE = 0.38;
#else
const float CORE = 1.0;
#endif                        // how dark a thick lump of it is: light that enters one is thrown about and mostly does not come out towards the eye
#endif
#ifndef WATER_LITE
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#endif
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
uniform vec3 sky_top = vec3(0.30, 0.40, 0.55);
uniform vec3 sky_low = vec3(0.52, 0.48, 0.44);

// ---- Water in the air (skin of WaterBody, thrown sheets): clear, it takes the colour of what is behind it, and it is bright only where the sun
// strikes it. No tint worth the name, no outline, no even rim.
uniform sampler2D tear_tex : filter_linear_mipmap, repeat_enable;     // bake/bake_water.py: RG slope of the skin, B when it tears, A froth
uniform vec3 ground_c = vec3(0.30, 0.25, 0.19);      // what the floor and the walls send back, for what the skin mirrors downwards
uniform float sunlit = 1.0;                           // 0 in the shadow of a wall

// n, v, p in view space (v towards the eye); thick in metres; foam and froth 0..1; proj = the camera's P[0][0], P[1][1]
vec4 clear_water(vec3 n, vec3 v, vec3 p, vec2 screen_uv, vec2 proj, float thick, float foam, float froth, vec3 light_v, vec3 up_v) {
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float k = 1.0 - nv;
	float fres = min(0.02 + 0.98 * k * k * k * k * k, 0.55);
	vec3 r = reflect(-v, n);
	float ry = dot(r, up_v);
	vec3 sky = mix(sky_low, sky_top, smoothstep(0.02, 0.60, ry));
	vec3 about = mix(ground_c, sky, smoothstep(-0.16, 0.10, ry));
	vec3 h = normalize(light_v + v);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float a2 = nh * nh; a2 *= a2; a2 *= a2; a2 *= a2;           // ^16
	float a3 = a2 * a2; a3 *= a3; a3 *= a3; a3 *= a3;           // ^256
	vec3 sun = sun_color * sunlit;
	// far away many small faces share a pixel: the glint is wider there and weaker, never gone
	float far = clamp((-p.z - 1.5) / 7.0, 0.0, 1.0);
	vec3 c = about * fres + sun * (a3 * 7.0 * (1.0 - 0.6 * far) + a2 * a2 * (0.10 + FAR_GLINT * far));
	// A lump of water is a lens: where its skin leans it does not show what is behind it but what lies far to the side, upside down: the bright sky
	// in its lower half, the floor in its upper one, and the sun itself where it stands in the way. That is what makes clear water plain to see.
	vec3 lean = n - v * nv;
	float lens = smoothstep(0.18, 0.85, length(lean)) * smoothstep(0.004, 0.034, thick);
	vec3 rd = normalize(-v - lean * 1.7);
	float ru = dot(rd, up_v);
	float rs = clamp(dot(rd, light_v), 0.0, 1.0); rs *= rs; rs *= rs; rs *= rs;
	vec3 pale = mix(sky_low, sky_top, smoothstep(0.1, 0.8, ru));
	pale = mix(pale, vec3(dot(pale, vec3(0.30, 0.55, 0.15))), 0.78);                      // (many ways through it end in haze and walls, not in the blue)
	vec3 aside = mix(ground_c * mix(0.75, 0.42, smoothstep(-0.05, -0.8, ru)), pale * 0.95, smoothstep(-0.10, 0.14, ru)) + sun * rs * 1.3;
	vec3 white = vec3(0.80, 0.88, 0.94) * (0.20 + 0.46 * sun * (0.62 + 0.55 * clamp(dot(n, light_v), 0.0, 1.0)));
	float f = clamp(foam * (0.45 + 0.95 * froth) * mix(0.45, FAR_FOAM, far), 0.0, 0.92);          // near by one sees the bubbles apart, and through between them
	// crests that stand in the sun: small, hard and white, in the streaks where the skin is broken
	float crest = CORE * smoothstep(0.42, 0.75, froth) * smoothstep(0.25, 0.75, dot(n, normalize(light_v + 0.5 * up_v)));
	c += mix(sun, vec3(dot(sun, vec3(0.30, 0.55, 0.15))), 0.6) * crest * mix(0.20, 0.62, far);
	// (a sheet is dark in its ridges only; far away these are finer than a pixel, and the whole of it is as dark as they are on the average)
	float core = CORE * (mix(0.46 * smoothstep(0.002, 0.032, thick), (0.88 * smoothstep(0.0001, 0.0026, thick) - 0.24 * smoothstep(0.030, 0.075, thick)), clamp((-p.z - 1.5) / 3.0, 0.0, 1.0)) + 0.16 * smoothstep(0.25, 0.8, length(lean)));
#ifdef WATER_LITE
	// nothing behind it can be read here: what it darkens is a dark film, what it mirrors is laid over it, and where it is thin there is nothing
	float film = clamp(0.02 + 1.15 * core + 0.9 * thick, 0.0, 0.78);
	float side = lens * 0.30;
	float a = clamp(film + side + fres * 0.7 + (a3 * 4.0 + crest * 0.8), 0.0, 0.92);
	c += ground_c * vec3(0.16, 0.23, 0.26) * film + aside * side * 0.8;
	return vec4(mix(c / max(a, 0.05), white, f), max(a, f));
#else
	float bend = (0.010 + 1.9 * min(thick, 0.10)) * 0.5 / max(-p.z, 0.6);         // a thin sheet hardly moves what is behind it
	vec2 off = clamp(-n.xy * vec2(1.0, -1.0) * proj * bend, vec2(-0.14), vec2(0.14));
	vec3 bg = textureLod(screen_tex, screen_uv + off, 0.0).rgb;
	// in a grey light the sky is far brighter than the floor, and whole faces of it would pass for plates of glass
	const vec3 Y = vec3(0.30, 0.55, 0.15);
	float most = dot(bg, Y) * 2.0 + 0.06;
	aside *= min(1.0, mix(most, dot(bg, Y) * 1.15 + 0.05, CORE) / max(dot(aside, Y), 1e-3));
	c -= about * fres * (1.0 - min(1.0, most * 1.3 / max(dot(about, Y), 1e-3)));
	vec3 through = exp(-vec3(2.2, 0.80, 0.50) * thick);
	bg = bg * (1.0 - core * vec3(1.10, 0.93, 0.84)) + vec3(0.003, 0.009, 0.013) * dot(sun, Y) * core;
	aside *= 1.0 - 0.72 * core * vec3(1.05, 0.95, 0.88);
	c += mix(bg, aside, lens * 0.72) * through * (1.0 - fres) + vec3(0.03, 0.09, 0.11) * sun * (1.0 - through.r) * 0.35 * min(1.0, dot(bg, Y) * 3.0) * (1.0 - core);
	return vec4(mix(c, white, f), 1.0);
#endif
}
