// Light in the air round something that burns as hard as a sun: a soft halo and streaks that turn in it, one card towards the lens.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 color = vec3(1.0, 0.42, 0.12);
uniform float power = 1.0;
uniform float rays = 1.0;

void vertex() {
	vec3 at = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = at + vec3(VERTEX.xy * s, 0.0);
	VERTEX *= 1.0 - min(s * 0.4 / max(length(at), 0.1), 0.5);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x) / 6.2831853;
	mediump float n = texture(grunge_tex, vec2(a * 3.0, r * 0.35 - TIME * 0.10)).r * 0.6 + texture(grunge_tex, vec2(a * 7.0 + 0.3, r * 0.2 - TIME * 0.17)).g * 0.4;
	float f = 1.0 - r;
	mediump float halo = f * f * f * 1.1 + pow(f, 9.0) * 1.8;
	mediump float streak = f * f * smoothstep(0.42, 0.80, n) * rays;
	ALBEDO = color * (halo + streak * 0.55) * power;
}
