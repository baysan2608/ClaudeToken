// A waterspout: a sleeve of water drawn up from the pool, wound into ropes that climb round the axis, torn between them and all to pieces at the top.
// Two shells (whirl_path.gdshaderinc) with the skin of all water in the air (water_surface.gdshaderinc).
#include "res://presentation/shaders/water_surface.gdshaderinc"
#include "res://presentation/shaders/whirl_path.gdshaderinc"

varying vec4 v_uv;        // round the axis, height 0..1, shell, rope
varying vec3 v_up;
varying float v_near;

vec3 skin(float k, float u, float shell, float turned, out float rope) {
	float a = k * TAU;
	float up = 1.0 - exp(-age * 6.0);
	float fall = gone * gone;
	float h = u * high * up * mix(1.0, 0.80, shell) * (1.0 - 0.72 * fall);
	float wind = 3.0 * (a - turned * mix(1.0, 1.3, shell)) - u * mix(20.0, 25.0, shell);
	rope = 0.5 + 0.5 * sin(wind + 0.9 * sin(wind * 0.33 + 1.0));
	float foot = exp(-u * 9.0);
	float r = radius * mix(1.0, 0.55, shell) * (0.30 + 0.70 * pow(u, 0.85) + 0.55 * foot) * (1.0 + 0.8 * fall);
	r *= 0.74 + 0.44 * rope;
	r *= 1.0 + 0.30 * (textureLod(noise_tex, vec2(k * 2.0 - turned * 0.32, u * 1.3 - age * 0.8 + seed), 1.0).r - 0.5) * (0.4 + u);
	r *= smoothstep(-0.05, 0.20, age);
	return whirl_axis(h) + vec3(cos(a) * r, 0.02, sin(a) * r);
}

void vertex() {
	float turned = whirl_turned();
	float rope;
	float r2;
	vec3 p = skin(UV.y, UV.x, UV2.x, turned, rope);
	vec3 n = cross(skin(UV.y, UV.x + 0.02, UV2.x, turned, r2) - p, skin(UV.y + 0.012, UV.x, UV2.x, turned, r2) - p);
	n = dot(n, n) > 1e-14 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	v_uv = vec4(UV.y, UV.x, UV2.x, rope);
	v_up = normalize(mat3(VIEW_MATRIX) * (skin(UV.y + 0.05, UV.x + 0.05, UV2.x, turned, r2) - p));
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	v_near = smoothstep(1.2, 2.6, -VERTEX.z);
}

void fragment() {
	vec3 v = normalize(-VERTEX);
	vec3 n0 = normalize(NORMAL);
	n0 = dot(n0, v) < 0.0 ? -n0 : n0;
	float u = v_uv.y;
	float turned = whirl_turned() / TAU * mix(1.0, 1.3, v_uv.z);
	// what lies on the skin runs up along the ropes
	vec2 q = vec2((v_uv.x - turned) * 2.0 - u * mix(2.1, 2.65, v_uv.z) + seed, u * 0.9 - age * 1.0);
	vec4 a = texture(tear_tex, q);
	vec4 b = texture(tear_tex, q * vec2(3.0, 2.2) + vec2(0.3, 0.6));
	float thin = 0.30 + 0.50 * smoothstep(0.45, 1.0, u) + 0.85 * gone - 0.46 * v_uv.w - 0.20 * exp(-u * 8.0) + 0.95 * smoothstep(0.10, 0.0, u + 0.10 * (b.b - 0.5));
	float left = a.b * 0.75 + b.b * 0.35 - thin - 0.10;
	float al = smoothstep(0.0, 0.06 + fwidth(left), left) * v_near;
	al *= 1.0 - smoothstep(0.90, 1.0, u);
	if (al < 0.02) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.20, left);
	vec3 along = normalize(v_up - n0 * dot(v_up, n0) + vec3(1e-5));
	vec2 sl = (a.gr - 0.5) * 1.3 + (b.gr - 0.5) * 0.7;
	vec3 n = normalize(n0 + along * sl.x + cross(n0, along) * sl.y);
	float froth = mix(b.a, a.a, clamp((-VERTEX.z - 3.0) / 6.0, 0.0, 1.0));
	float foam = clamp(0.20 + 0.55 * smoothstep(0.66, 1.0, v_uv.w) + 0.45 * rim + 0.35 * smoothstep(0.55, 1.0, u) + 0.75 * exp(-u * 8.0), 0.0, 1.0);
	foam *= smoothstep(0.10, 0.70, froth * 0.8 + 0.6 * foam);
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), mix(0.02, 0.13, v_uv.w) * (0.65 + 0.7 * a.b), foam, froth,
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
#ifdef WATER_LITE
	w.rgb = mix(w.rgb, dot(w.rgb, vec3(0.30, 0.55, 0.15)) * vec3(0.40, 1.16, 1.28), 0.62 * (1.0 - foam * 0.8));
#endif
	ALBEDO = w.rgb;
	ALPHA = w.a * al;
}
