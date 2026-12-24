// Standing water on the floor: an irregular shallow film. The stone below shows through darkened (alpha), the sky and sun
// reflect on top. frozen turns the film into frosted, cracked ice. One alpha-blended quad, no screen read.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled;

uniform sampler2D flow_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
uniform vec3 sky_top = vec3(0.34, 0.42, 0.55);
uniform vec3 sky_low = vec3(0.60, 0.54, 0.48);
uniform float seed = 0.0;
uniform float fade = 1.0;
uniform float spread = 1.0;
uniform float frozen = 0.0;

varying vec3 v_world;
varying float v_scale;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_scale = length(MODEL_MATRIX[0].xyz) * 0.5;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float an = atan(c.y, c.x);
	// lobed outline: several soft bays, never an ellipse
	float lobe = 0.080 * sin(an * 2.0 + seed) + 0.070 * sin(an * 3.0 + seed * 2.3) + 0.045 * sin(an * 5.0 - seed * 1.7) + 0.025 * sin(an * 9.0 + seed * 4.0);
	float rim = (0.84 + lobe) * mix(0.35, 1.0, spread);
	float d = (rim - r) * v_scale;                 // metres inside the shore line
	vec2 wp = v_world.xz;
	vec4 a = texture(flow_tex, wp * 0.55 + vec2(TIME * 0.030, TIME * 0.018));
	vec4 b = texture(flow_tex, wp * 0.90 - vec2(TIME * 0.022, -TIME * 0.035));
	float wet = smoothstep(-0.10, 0.02, d);        // damp stone just outside the film
	float film = smoothstep(0.0, 0.035, d);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float men = 1.0 - smoothstep(0.0, 0.07, d);    // meniscus: the surface curls down at the shore
	vec2 out_dir = c / max(r, 1e-3);
	vec3 n = normalize(vec3((a.r + b.r - 1.0) * 0.16 + out_dir.x * men * 0.55, 1.0, (a.g + b.g - 1.0) * 0.16 + out_dir.y * men * 0.55));
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - nv, 3.6);
	vec3 rf = reflect(-v, n);
	vec3 sky = mix(sky_low, sky_top, smoothstep(0.0, 0.7, rf.y));
	float hs = clamp(dot(rf, sun_dir), 0.0, 1.0);
	float glint = pow(hs, 420.0) * 7.0 + pow(hs, 24.0) * 0.10;
	float depth = smoothstep(0.0, 0.45, d);
	vec3 water_c = mix(vec3(0.020, 0.030, 0.032), vec3(0.022, 0.085, 0.105), depth);
	float caustic = b.a * a.b * depth * 0.16;
	vec3 col = water_c + sky * fres * film * 0.55 + sun_color * glint * film + vec3(0.25, 0.45, 0.45) * caustic;
	col += sky * smoothstep(0.03, 0.0, abs(d - 0.012)) * 0.07;
	float al = wet * 0.60 + film * (0.10 + 0.16 * depth) + fres * film * 0.75;
	if (frozen > 0.001) {
		vec4 ice = texture(ice_tex, wp * 0.55);
		float fr = smoothstep(1.0 - frozen, 1.2 - frozen, 0.35 + 0.35 * ice.g + (1.0 - depth) * 0.4);
		vec3 ic = mix(vec3(0.20, 0.36, 0.44), vec3(0.72, 0.82, 0.88), clamp(ice.g * 0.55 + ice.a * 0.7 + (1.0 - depth) * 0.4, 0.0, 1.0));
		ic = ic * (0.45 + 0.35 * sun_color * max(sun_dir.y, 0.2)) + sky * fres * 0.6 + sun_color * pow(hs, 50.0) * 0.8;
		col = mix(col, ic, fr * film);
		al = mix(al, 0.90, fr * film);
	}
	ALBEDO = col;
	ALPHA = clamp(al, 0.0, 1.0) * fade;
}
