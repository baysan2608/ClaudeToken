// Heat shimmer above molten rock (quality 2 only): one camera-facing quad that bends the opaque scene by under half a per cent
// of the screen, strongest low and centred, gone at the edges. Adds no colour.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D flow_tex : filter_linear_mipmap, repeat_enable;
uniform float strength = 1.0;

void vertex() {
	vec3 c = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 sz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 p = c + vec3(1.0, 0.0, 0.0) * VERTEX.x * sz.x + normalize(vec3(up.xy, up.z * 0.2)) * (VERTEX.y + 0.5) * sz.y;
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float m = (1.0 - smoothstep(0.25, 1.0, abs(c.x))) * smoothstep(0.0, 0.6, UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
	vec2 a = texture(flow_tex, vec2(UV.x * 0.8, UV.y * 0.7 + TIME * 0.42)).rg;
	vec2 b = texture(flow_tex, vec2(UV.x * 1.5 + 0.3, UV.y * 1.1 + TIME * 0.63)).rg;
	vec2 off = (a + b - 1.0) * 0.0085 * m * strength;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.15, m);
}
