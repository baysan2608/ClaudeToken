// Glide trail: a camera-facing ribbon of torn, dusty air that follows a moving point and falls apart into threads with age.
//   VERTEX = point (world space; node is top_level)  NORMAL = tangent
//   UV = (side 0/1, distance along m)   COLOR = (half width / 0.5 m, age 0..1 (0 = newest), 0, 1)
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float flow = 0.0;
uniform float opacity = 0.46;
uniform float expo = 1.0;             // see vfx_common.gdshaderinc
uniform vec3 tint = vec3(0.60, 0.53, 0.43);
uniform vec3 shade = vec3(0.17, 0.145, 0.13);

varying float v_across;
varying float v_age;
varying float v_dist;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tdir = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - wpos;
	vec3 side = cross(tdir, to_cam);
	side = side / max(length(side), 1e-5);
	float s = UV.x * 2.0 - 1.0;
	float hw = COLOR.r * 0.5;
	wpos += side * s * hw;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
	v_across = s;
	v_age = COLOR.g;
	v_dist = UV.y;
}

void fragment() {
	float f1 = texture(noise_tex, vec2(v_across * 0.30 + 0.5, v_dist * 0.16 - flow * 0.12)).r;
	float f2 = texture(noise_tex, vec2(v_across * 0.85 + 0.2, v_dist * 0.42 - flow * 0.30)).a;
	float n = f1 * 0.6 + f2 * 0.4;
	float soft = 1.0 - v_across * v_across;
	float life = (1.0 - v_age) * smoothstep(0.0, 0.08, v_age + 0.04);
	float keep = smoothstep(0.0, 0.20, n - mix(0.70, 0.30, soft * life));
	ALBEDO = mix(shade, tint, smoothstep(-0.9, 0.7, v_across + (f1 - 0.5) * 2.2)) * expo;
	ALPHA = clamp(soft * keep * life * 1.5, 0.0, 1.0) * opacity;
}
