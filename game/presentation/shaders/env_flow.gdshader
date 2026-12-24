// Running water in the fountain and the floor channel. UV in metres with v along the flow, UV2.x = foam.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 deep = vec3(0.08, 0.16, 0.16);
uniform vec3 light = vec3(0.95, 0.80, 0.66);
uniform float speed = 0.9;

varying vec3 v_n;

void vertex() {
	v_n = NORMAL;
}

void fragment() {
	float fall = 1.0 - abs(v_n.y);
	float sp = mix(0.35, 1.35, fall) * speed;
	vec2 uv = vec2(UV.x * mix(1.3, 2.6, fall), UV.y * mix(0.9, 0.42, fall));
	vec4 a = texture(ripple_tex, uv - vec2(0.0, TIME * sp * 0.55));
	vec4 b = texture(ripple_tex, uv * 1.7 + vec2(0.31, -TIME * sp * 0.95));
	float streak = clamp((a.r + b.g - 0.85) * 2.4, 0.0, 1.0);
	float foam = clamp(UV2.x * 1.1 * smoothstep(0.35, 0.75, a.g * 0.6 + b.r * 0.55) + streak * 0.35 * fall, 0.0, 1.0);
	float fres = pow(1.0 - abs(dot(normalize(NORMAL + vec3(a.rg - 0.5, 0.0) * 0.5), VIEW)), 3.0);
	ALBEDO = mix(mix(deep, light, streak * 0.35 + fres * 0.45), light, foam);
	ALPHA = clamp(mix(0.42, 0.30, fall) + foam * 0.6 + fres * 0.35, 0.0, 0.95);
}
