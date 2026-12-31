// A fire whirl: three tongues of flame that climb in a screw round one axis, torn at their upper edges, darker towards the top where they burn out.
// Two shells (whirl_path.gdshaderinc), the near side of each: with the far side seen through it the arms cross and look woven; no edge of the mesh is ever seen: where a shell turns away from the eye it thins out.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/whirl_path.gdshaderinc"

varying vec3 v_uv;        // round the axis, height 0..1, shell
varying vec3 v_n;
varying float v_near;

void vertex() {
	float shell = UV2.x;
	float u = UV.x;
	float a = UV.y * TAU;
	float up = whirl_up();
	float h = u * high * up * mix(1.0, 0.86, shell);
	float bump = textureLod(noise_tex, vec2(UV.y * 2.0 + seed, u * 0.8 - (age + before) * 0.9 + shell * 0.4), 1.0).r - 0.5;
	float grow = 0.34 + 0.66 * pow(u, 0.75) + 0.55 * exp(-u * 15.0);         // its foot spreads over the paving
	float r = radius * mix(1.0, 0.52, shell) * grow * (1.0 + 0.95 * bump * (0.35 + u)) * whirl_wide() * (1.0 + 0.35 * gone);
	vec3 o = vec3(cos(a), 0.0, sin(a));
	vec3 n = normalize(o - vec3(0.0, 1.0, 0.0) * radius * 0.5 / high);
	VERTEX = (VIEW_MATRIX * vec4(whirl_axis(h) + o * r + vec3(0.0, 0.03, 0.0), 1.0)).xyz;
	v_uv = vec3(UV.y, u, shell);
	v_n = mat3(VIEW_MATRIX) * n;
	v_near = smoothstep(1.2, 3.0, -VERTEX.z);
	NORMAL = normalize(v_n);
}

void fragment() {
	float u = v_uv.y;
	float turned = whirl_turned() / TAU * mix(1.0, 1.35, v_uv.z);
	float wind = (v_uv.x - turned) * 3.0 - u * mix(3.1, 3.5, v_uv.z) + v_uv.z * 0.5;            // three arms; turning, they climb
	// along an arm and across it: flame runs up the arm, faster than the arm turns
	float across = abs(fract(wind) * 2.0 - 1.0);
	across = mix(across, 0.80 + 0.2 * across, v_uv.z);            // the inner shell is one core of fire, the outer one the arms round it
	vec2 q = vec2((v_uv.x - turned) * 2.0 - u * mix(1.7, 1.95, v_uv.z) + seed, u * 0.95 - (age + before) * 2.3);
	float n1 = texture(noise_tex, q).r;
	float n2 = texture(noise_tex, q * vec2(3.0, 2.3) + vec2(0.37, -(age + before) * 0.8)).r;
	float gas = n1 * 0.74 + n2 * 0.26;
	float nv = abs(dot(normalize(v_n), normalize(VIEW)));
	float body = smoothstep(0.04, 0.55, nv);
	float core = v_uv.z * (1.0 - smoothstep(0.50, 0.92, u + 0.5 * (n1 - 0.5)));         // inside it burns without a gap up to two thirds of its height
	float eat = 0.08 + 0.66 * u * u * u + (0.70 + 0.55 * u) * gone + 0.35 * smoothstep(0.30, 0.0, u) * gone;        // dying it is torn from the top and from its edges ...
	float m = across * 1.25 + (gas - 0.5) * mix(1.7 + 0.9 * u, 1.0, core) - eat + mix(0.0, 0.12, v_uv.z) + 0.34 * core + 0.30 * smoothstep(0.35, 0.0, u) * (1.0 - gone);
	float cover = smoothstep(0.0, 0.70, m) * body;
	cover *= smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.80, 1.0, u + 0.25 * (0.5 - n1)));
	float heat = smoothstep(0.02, 0.95, m) * mix(1.0, 0.66, u);
	heat = mix(heat * mix(0.60, 1.0, smoothstep(0.36, 0.62, n2 * 0.6 + n1 * 0.4)), max(heat, 0.55 + 0.45 * smoothstep(0.30, 0.65, gas)), core * (1.0 - 0.6 * gone));
	vec3 fire = vfx_blackbody(0.38 + 0.44 * smoothstep(0.0, 0.9, heat) + 0.18 * smoothstep(0.62, 0.98, heat) * (1.0 - 0.8 * u));
	float ash = smoothstep(0.55, 1.0, u + 0.6 * gone) * (1.0 - heat);
	fire = mix(fire, vec3(0.070, 0.030, 0.020) * expo, ash * 0.75);
	float soot = smoothstep(0.10, 0.70, across + (n1 - 0.5) * 1.6 - 0.25) * (smoothstep(0.35, 0.95, u) * 0.55 + 0.35 * gone) * body
			* (1.0 - smoothstep(0.55, 1.0, gone)) * (1.0 - smoothstep(0.85, 1.0, u)) * smoothstep(0.0, 0.12, u) * (1.0 - cover);          // ... into its own soot
	ALBEDO = (fire * cover * mix(1.0, mix(1.15, 0.70, u), v_uv.z) + vec3(0.050, 0.038, 0.032) * expo * soot) * v_near;
	ALPHA = clamp(cover * 0.90 + soot, 0.0, 1.0) * v_near;
}
