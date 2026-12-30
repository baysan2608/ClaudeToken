// The air that carries a rider, shown by the dust it has taken up: one low whirl about one axis under his feet, narrow at the floor and open above, its dust
// wound into arms. Two shells of a wide bowl; their edges are dust, not mesh.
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
	float r = radius * mix(1.0, 0.60, shell) * (0.42 + 0.58 * pow(u, 0.6)) * (1.0 + 0.35 * bump);
	vec3 o = vec3(cos(a), 0.0, sin(a));
	vec3 p = at + o * r + vec3(0.0, 0.015 + high * mix(1.0, 1.25, shell) * u * (1.0 + 0.5 * bump), 0.0) + lean * u * u;
	// the true slope of the bowl: where it turns away from the eye it has to thin out, or its outline is drawn
	float out_ = radius * mix(1.0, 0.60, shell) * 0.348 * pow(max(u, 0.02), -0.4);
	vec3 n = normalize(o * high * mix(1.0, 1.25, shell) - vec3(0.0, 1.0, 0.0) * (out_ + dot(lean, o) * 2.0 * u));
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
	float wisp = texture(noise_tex, vec2(v_uv.x * 5.0 - turned * 0.55 + v_uv.y * 1.6, v_uv.y * 1.3 + seed + v_shell * 0.5)).r;
	float t = abs(fract(wind) * 2.0 - 1.0);
	float d = smoothstep(0.15, 0.95, arm * 0.75 + t * 0.55 + grain * 0.35 - 0.25);
	float nv = abs(dot(normalize(v_n), normalize(VIEW)));
	// both ends of a shell are eaten away by the noise long before the mesh ends, so neither its foot nor its lip draws a line
	float v = v_uv.y;
	float foot = smoothstep(0.10, 0.52, v + 0.55 * (grain - 0.5) + 0.35 * (arm - 0.5)) * smoothstep(0.02, 0.22, v);
	float lip = (1.0 - smoothstep(0.30, 0.95, v + 0.80 * (0.5 - arm) + 0.45 * (0.5 - grain))) * (1.0 - smoothstep(0.75, 1.0, v));
	float al = d * smoothstep(0.08, 0.70, nv) * foot * lip;
	ALBEDO = dust * (sun_color * sunlit * 0.62 * v_lit * (0.30 + 1.25 * t) + sky_color * (0.45 + 0.9 * t));
	ALPHA = 0.90 * (1.0 - exp(-3.2 * al * (0.35 + 1.1 * wisp))) * dense;         // (no flat cap: that filled whole faces with one tone and showed their edge)
}
