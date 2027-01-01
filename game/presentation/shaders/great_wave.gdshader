// The great wave (GreatFx): a breaker as high as a house. The mesh is a strip: UV.x which column of Great.data.cols (a fraction between two), and across
// it the profile of a wave, once as it curls over (VERTEX.zy, in heights of the wave) and once as a steep hump (UV2), NORMAL.zy and CUSTOM0.xy their
// normals, CUSTOM0.zw how much longer the way from the end of the back is along the water than along the ground. What floats on it stays where it is in the
// land while the wave goes through under it, so on the front it climbs and on the back it falls behind.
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
uniform float back = 1.0;            // how much of its long back there is yet
uniform float run = 0.0;             // m it has gone
uniform float most = 10.0;           // m, the height of its highest column
uniform float mud = 0.0;             // earth it has taken up
uniform vec3 deep_color = vec3(0.028, 0.118, 0.130);
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);

varying highp vec3 v_w;
varying mediump vec3 v_n;
varying vec4 v_at;                   // across in m, along the profile 0..1, height in heights, height in m
varying highp float v_far;           // m along the water, over the land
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
	float n1 = textureLod(grunge_tex, vec2(x * 0.011 + 0.3, run * 0.004), 2.0).r;
	float n2 = textureLod(grunge_tex, vec2(x * 0.030, run * 0.011 + 0.4), 2.0).g;
	float k = clamp(curl * 1.3 - 0.95 * (1.0 - smoothstep(0.30, 0.62, n1)), 0.0, 1.0);
	vec2 p = mix(UV2, VERTEX.zy, k);
	vec2 nn = mix(CUSTOM0.xy, NORMAL.zy, k);
	float h = at.w * (1.0 + 0.20 * (n2 - 0.5) * smoothstep(0.35, 0.95, p.y));      // the crest is uneven, the back is not pleated by it
	float behind = smoothstep(0.02, -0.15, p.x);
	p.x = min(p.x, 0.0) * back + max(p.x, 0.0);
	float up = smoothstep(0.3, 1.0, p.y);
	vec3 w = at.xyz + dir * p.x * h + vec3(0.0, p.y * h - 0.15, 0.0);
	// the back heaves with what has just gone through it
	float heave = textureLod(ripple_tex, vec2(x * 0.011, (p.x * h + run) * 0.016), 4.0).r - 0.5;
	w.y += heave * h * 0.22 * behind * smoothstep(0.02, 0.35, p.y);
	w += dir * (n2 - 0.5) * up * h * 0.20;
	// the foot and the back lie on the ground wherever that goes
	float low = 1.0 - smoothstep(0.0, 0.22, p.y);
	float ground = max(wild_ground(w.xz), 0.0);
	w.y = max(w.y, ground + p.y * h * 0.8 + 0.02);
	w.y = mix(w.y, ground + p.y * h + 0.05, low);
	vec4 a = column(c - 0.5);
	vec4 b = column(c + 0.5);
	float slope = (b.w - a.w + b.y - a.y) / 3.0;
	vec3 n = normalize(dir * nn.x + vec3(0.0, nn.y, 0.0) - side * slope * max(nn.y, 0.2) * up);
	v_n = n;
	v_w = w;
	v_at = vec4(x, UV.y, p.y, h);
	v_far = dot(w, dir) + mix(CUSTOM0.w, CUSTOM0.z, k) * most;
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
	vec2 q = vec2(v_at.x, v_far);
	float face = smoothstep(0.50, 0.62, s);                       // front of the crest
	float front = smoothstep(0.86, 1.0, s);
	float lip = smoothstep(0.24, 0.40, s) * (1.0 - smoothstep(0.58, 0.70, s));
	float pull = mix(1.0, 0.45, face);                            // the face is drawn out as it rises
	mediump vec4 g1 = texture(grunge_tex, q * vec2(0.031, 0.031 * pull));
	mediump vec4 g2 = texture(grunge_tex, q * vec2(0.097, 0.097 * pull) + (g1.rg - 0.5) * 0.10);
	mediump vec4 g3 = texture(grunge_tex, q * vec2(0.31, 0.31 * pull) + (g2.rg - 0.5) * 0.08);
	mediump vec2 r = (texture(ripple_tex, q * 0.055).rg * 2.0 - 1.0) * 1.1 + (texture(ripple_tex, q * 0.17 + 0.31).rg * 2.0 - 1.0) * 0.8 + (texture(ripple_tex, q * 0.55 + 0.7).rg * 2.0 - 1.0) * 0.45;
	float rear = 1.0 - smoothstep(0.40, 0.56, s);                 // the long back, dark and smooth: what broke lies on it in streaks, drawn out behind the crest
	n = normalize(n + (side * r.x + cross(side, n) * r.y) * mix(0.36, 0.20, rear));
	mediump float c = max(dot(-view, n), 0.0);
	mediump float fresnel = 0.02 + 0.80 * pow(1.0 - c, 5.0);
	vec3 rf = reflect(view, n);
	rf.y = abs(rf.y) + 0.02;
	rf = normalize(rf);
	vec3 sky = env_sky_gradient(rf) * mix(0.30, 0.85, smoothstep(0.0, 0.4, rf.y));
	// where it is thin the light comes through: green glass under the lip, most of all against the sun
	mediump float thin = smoothstep(0.35, 1.0, v_at.z) * (0.25 + 0.75 * face);
	mediump float against = 0.25 + 0.75 * pow(clamp(dot(view, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	mediump float lit = max(dot(n, sun_dir), 0.0);
	vec3 glass = vec3(0.045, 0.20, 0.165) * (sun_color * 0.34 * against + amb_c * 0.8);
	vec3 body = deep_color * (amb_c * 1.5 + sun_color * 0.25 * lit) * (0.7 + 0.6 * g1.b);
	body = mix(body, glass, thin * 0.8);
	vec3 earth = vec3(0.17, 0.125, 0.082) * (amb_c * 1.3 + sun_color * 0.30 * (lit * 0.6 + 0.25));
	body = mix(body, earth, mud * (1.0 - 0.75 * thin) * (0.45 + 0.55 * g1.g));
	vec3 col = mix(body, sky, fresnel);
	float sd = max(dot(rf, sun_dir), 0.0);
	col += sun_glow * (pow(sd, 140.0) * 4.0 + pow(sd, 18.0) * 0.25);
	// foam: a torn net on the back and the face, thick where it breaks, on the lip and where it ploughs into the land
	mediump float net = 1.0 - smoothstep(0.03, 0.13, abs(g2.r - 0.5 + (g3.g - 0.5) * 0.22));
	mediump float where = smoothstep(0.34, 0.62, g1.g * 0.75 + g2.b * 0.35 + 0.10 * v_at.z);
	mediump float foam = net * where * 0.85;
	mediump float boil = g3.r * 0.5 + g2.g * 0.5;
	foam = max(foam, smoothstep(0.42, 0.66, boil + lip * 0.34 * (0.5 + 0.5 * v_curl) - 0.14));
	foam = max(foam, smoothstep(0.34, 0.60, boil + front * 0.55 - 0.20));
	float tail = 1.0 - smoothstep(0.02, 0.20, s);                 // the thin end of the back: a sheet of foam that is lost in the grass
	foam = max(foam, smoothstep(0.40, 0.68, boil + tail * 0.22 - 0.06) * step(0.01, tail));
	mediump vec4 g4 = texture(grunge_tex, q * vec2(0.083, 0.015) + (g1.rg - 0.5) * 0.09);
	float fresh = smoothstep(0.10, 0.46, s);
	mediump float lace = (1.0 - smoothstep(0.02, 0.05 + 0.14 * fresh, abs(g4.r - 0.5 + (g3.g - 0.5) * 0.20))) * smoothstep(0.36, 0.62, g1.g * 0.55 + g4.b * 0.25 + 0.24 * fresh);
	lace = max(lace * (0.45 + 0.45 * fresh), smoothstep(0.54, 0.76, boil * 0.7 + fresh * fresh * 0.34 * g4.g) * 0.9);
	float hem = 1.0 - smoothstep(0.015, 0.11, s);
	foam = mix(foam, max(lace, smoothstep(0.44, 0.72, boil + hem * 0.48 - 0.32)), rear);
	foam = clamp(foam, 0.0, 1.0);
	vec3 white = vec3(0.80, 0.85, 0.87) * (amb_c * 1.05 + sun_color * 0.24 * (lit * 0.75 + 0.25)) * (0.55 + 0.75 * g3.r);
	white = mix(white, white * vec3(0.78, 0.66, 0.53), mud * 0.75);
	col = mix(col, white, foam * 0.94);
	// its ends are torn, no line
	float there = min(smoothstep(0.0, 0.17, s), 1.0 - smoothstep(0.965, 1.0, s)) * smoothstep(0.10, 0.9, v_at.w);
	if (there < 0.98 && there * 1.15 < boil * 0.75 + g1.r * 0.3) discard;
	ALBEDO = vec3(0.0);
	EMISSION = col * v_air.a + v_air.rgb;
	ROUGHNESS = 1.0;
}
