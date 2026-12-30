// The air that carries a rider, shown by the dust it has taken up: one low whirl about one axis under his feet, narrow at the floor and open above, its dust
// wound into arms. Two shells of a wide bowl; no edge of the mesh is ever seen.
//   mesh RideFX.tubes() with two shells: UV.x 0 floor .. 1 top, UV.y round the axis, UV2.x which shell
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 at = vec3(0.0);
uniform vec3 lean = vec3(0.0);          // m its top lags behind its foot
uniform float radius = 0.55;
uniform float high = 0.42;
uniform float turned = 0.0;             // rad
uniform float dense = 1.0;
uniform float seed = 0.0;
uniform vec3 dust = vec3(0.47, 0.40, 0.31);
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
uniform float sunlit = 1.0;             // 0 in the shadow of a wall
uniform vec3 sky_color = vec3(0.34, 0.38, 0.44);

varying vec2 v_uv;
varying vec3 v_n;
varying float v_shell;
varying float v_lit;

void vertex() {
	float shell = UV2.x;
	float u = UV.x;
	float a = UV.y * TAU;
	float s = a - turned * mix(1.0, 1.5, shell) + u * 1.4;
	float bump = textureLod(noise_tex, vec2(UV.y * 2.0 - turned * 0.10 + seed, u * 0.5 + shell * 0.3), 2.0).r - 0.5;
	float r = radius * mix(1.0, 0.60, shell) * (0.42 + 0.58 * pow(u, 0.6)) * (1.0 + 0.55 * bump);
	vec3 o = vec3(cos(a), 0.0, sin(a));
	vec3 p = at + o * r + vec3(0.0, 0.015 + high * mix(1.0, 1.25, shell) * u * (1.0 + 0.7 * bump), 0.0) + lean * u * u;
	vec3 n = normalize(o + vec3(0.0, -0.45, 0.0));
	v_uv = vec2(UV.y, u);
	v_shell = shell;
	v_lit = 0.55 + 0.45 * dot(o, sun_dir);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v_n = normalize(mat3(VIEW_MATRIX) * n);
	NORMAL = v_n;
}

void fragment() {
	float wind = v_uv.x * 3.0 + v_uv.y * 0.75 - turned * 0.4775;          // three arms, wound up
	float arm = texture(noise_tex, vec2(wind * 0.3333 + seed, v_uv.y * 0.32 + v_shell * 0.4)).r;
	float grain = texture(noise_tex, vec2(wind * 1.0, v_uv.y * 1.1 - turned * 0.08 + seed)).g;
	float t = abs(fract(wind) * 2.0 - 1.0);
	float d = smoothstep(0.15, 0.95, arm * 0.75 + t * 0.55 + grain * 0.35 - 0.25);
	float nv = abs(dot(normalize(v_n), normalize(VIEW)));
	float al = d * smoothstep(0.12, 0.85, nv) * smoothstep(0.0, 0.10, v_uv.y) * (1.0 - smoothstep(0.45, 1.0, v_uv.y + 0.25 * (0.5 - arm)));
	ALBEDO = dust * (sun_color * sunlit * 0.62 * v_lit * (0.30 + 0.95 * t) + sky_color * (0.45 + 0.6 * t));
	ALPHA = clamp(al * dense * 1.6, 0.0, 0.94);
}
