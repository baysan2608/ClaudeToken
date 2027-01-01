// The great wave (GreatFx): a breaker as high as a house. The mesh is a strip: UV.x which column of Great.data.cols (a fraction between two), and across
// it the profile of a wave, once as it curls over (VERTEX.zy, in heights of the wave) and once as a steep hump (UV2), NORMAL.zy and CUSTOM0.xy their normals.
shader_type spatial;
render_mode cull_disabled, depth_draw_always, ambient_light_disabled, fog_disabled, specular_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 cols[40];               // x, y, z of the foot of a column, w how high the water is there
uniform int col_n = 23;
uniform vec3 dir = vec3(0.0, 0.0, 1.0);
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform float curl = 1.0;            // 0: a swell, 1: it breaks
uniform float run = 0.0;             // m it has gone
uniform float mud = 0.0;             // earth it has taken up
uniform vec3 deep_color = vec3(0.030, 0.105, 0.110);
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);

varying highp vec3 v_w;
varying mediump vec3 v_n;
varying vec4 v_at;                   // column in m, along the profile 0..1, height in heights, height in m
varying mediump vec4 v_air;
varying mediump float v_curl;

vec4 column(float c) {               // through four of them, so that the crest has no corners
	float i = floor(c);
	float f = c - i;
	int n = col_n - 1;
	vec4 a = cols[clamp(int(i) - 1, 0, n)];
	vec4 b = cols[clamp(int(i), 0, n)];
	vec4 d = cols[clamp(int(i) + 1, 0, n)];
	vec4 e = cols[clamp(int(i) + 2, 0, n)];
	return b + 0.5 * f * (d - a + f * (2.0 * a - 5.0 * b + 4.0 * d - e + f * (3.0 * (b - d) + e - a)));
}

void vertex() {
	float c = UV.x;
	vec4 at = column(c);
	float x = c * 3.0;
	float n1 = textureLod(grunge_tex, vec2(x * 0.021 + 0.3, TIME * 0.05), 0.0).r;
	float n2 = textureLod(grunge_tex, vec2(x * 0.067, TIME * 0.11 + 0.4), 0.0).g;
	float k = clamp(curl * 1.25 - 0.95 * (1.0 - smoothstep(0.25, 0.70, n1)), 0.0, 1.0);
	vec2 p = mix(UV2, VERTEX.zy, k);
	vec2 nn = mix(CUSTOM0.xy, NORMAL.zy, k);
	float h = at.w * (0.86 + 0.30 * n2 + 0.10 * sin(x * 0.31 + TIME * 1.1));
	float up = smoothstep(0.3, 1.0, p.y);
	vec3 w = at.xyz + dir * p.x * h + vec3(0.0, p.y * h - 0.15, 0.0);
	w += (dir * (n2 - 0.5) * 0.5 + vec3(0.0, sin(x * 1.7 + TIME * 5.0) * 0.03, 0.0)) * up * h * 0.35;
	// the foot and the back lie on the ground wherever that goes
	float low = 1.0 - smoothstep(0.0, 0.22, p.y);
	float ground = max(wild_ground(w.xz), 0.0);
	w.y = max(w.y, ground + p.y * h * 0.8 + 0.02);
	w.y = mix(w.y, ground + p.y * h + 0.03, low);
	vec4 a = column(c - 0.5);
	vec4 b = column(c + 0.5);
	float slope = (b.w - a.w + b.y - a.y) / 3.0;
	vec3 n = normalize(dir * nn.x + vec3(0.0, nn.y, 0.0) - side * slope * max(nn.y, 0.2) * up);
	v_n = n;
	v_w = w;
	v_at = vec4(x, UV.y, p.y, h);
	v_curl = k;
	v_air = wild_air(w, INV_VIEW_MATRIX[3].xyz);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	POSITION = at.w < 0.12 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 view = normalize(v_w - INV_VIEW_MATRIX[3].xyz);
	vec3 n = normalize(v_n);
	if (dot(n, view) > 0.0) n = -n;
	float s = v_at.y;
	// water runs up the face and is flung over; on the back it lies in long streaks
	vec2 q = vec2(v_at.x * 0.10, s * v_at.w * 0.16 + TIME * 0.55);
	mediump vec2 r = (texture(ripple_tex, q).rg * 2.0 - 1.0) + (texture(ripple_tex, q * vec2(2.7, 1.3) + 0.31).rg * 2.0 - 1.0) * 0.7;
	n = normalize(n + (side * r.x + cross(side, n) * r.y) * 0.34);
	mediump vec4 g = texture(grunge_tex, vec2(v_at.x * 0.045, s * v_at.w * 0.05 + TIME * 0.20));
	mediump vec4 g2 = texture(grunge_tex, vec2(v_at.x * 0.16 + g.r * 0.10, s * v_at.w * 0.085 + TIME * 0.42));
	float face = smoothstep(0.50, 0.66, s);                       // front of the crest
	float front = smoothstep(0.84, 1.0, s);
	float lip = smoothstep(0.34, 0.47, s) * (1.0 - smoothstep(0.58, 0.70, s));
	mediump float c = max(dot(-view, n), 0.0);
	mediump float fresnel = 0.02 + 0.90 * pow(1.0 - c, 5.0);
	vec3 rf = reflect(view, n);
	rf.y = abs(rf.y) + 0.02;
	vec3 sky = env_sky_gradient(normalize(rf)) * mix(0.35, 0.9, smoothstep(0.0, 0.4, rf.y));
	// where it is thin the light comes through: green glass under the lip, most of all against the sun
	mediump float thin = smoothstep(0.28, 1.0, v_at.z) * (0.45 + 0.55 * face);
	mediump float against = 0.35 + 0.65 * pow(clamp(dot(view, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	vec3 glass = vec3(0.10, 0.42, 0.34) * (sun_color * 0.34 * against + amb_c * 0.9);
	vec3 body = deep_color * (amb_c * 2.6 + sun_color * 0.34 * max(dot(n, sun_dir), 0.0)) + deep_color * 0.6;
	body = mix(body, glass, thin * 0.85);
	vec3 earth = vec3(0.20, 0.145, 0.095) * (amb_c * 1.6 + sun_color * 0.30 * max(dot(n, sun_dir) * 0.6 + 0.4, 0.0));
	body = mix(body, earth, mud * (1.0 - 0.75 * thin) * (0.55 + 0.45 * g.b));
	vec3 col = mix(body, sky, fresnel);
	float sd = max(dot(normalize(rf), sun_dir), 0.0);
	col += sun_glow * (pow(sd, 120.0) * 5.0 + pow(sd, 16.0) * 0.35);
	// foam: torn lace on the face, thick on the lip and at the foot, long rags down the back
	mediump float lace = smoothstep(0.52, 0.66, g2.g * 0.62 + g.r * 0.42) * (0.25 + 0.75 * smoothstep(0.35, 0.95, v_at.z));
	mediump float thick = max(lip * smoothstep(0.30, 0.62, g2.r * 0.6 + g.g * 0.5 + 0.18 * v_curl), smoothstep(0.30, 0.55, front + g2.b * 0.5 - 0.25) * front * 1.3);
	mediump float back = (1.0 - face) * (1.0 - lip) * smoothstep(0.46, 0.64, g.r * 0.7 + g2.g * 0.4) * 0.75;
	mediump float foam = clamp(max(max(lace * 0.75 * face, thick), back), 0.0, 1.0);
	mediump float lit = max(dot(n, sun_dir) * 0.6 + 0.4, 0.0);
	vec3 white = vec3(0.86, 0.90, 0.91) * (amb_c * 1.25 + sun_color * 0.27 * lit) * (0.72 + 0.5 * g2.r);
	white = mix(white, white * vec3(0.80, 0.70, 0.58), mud * 0.7);
	col = mix(col, white, foam);
	// its edges are torn, no line
	float edge = min(smoothstep(0.0, 0.16, s), 1.0 - smoothstep(0.95, 1.0, s));
	edge *= smoothstep(0.12, 0.9, v_at.w);
	if (edge < 0.999 && edge < 0.15 + 0.85 * g2.r) discard;
	ALBEDO = vec3(0.0);
	EMISSION = col * v_air.a + v_air.rgb;
	ROUGHNESS = 1.0;
}
