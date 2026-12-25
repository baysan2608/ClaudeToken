// Guarding water: a wave thrown up in front of the fighter and held there. It stands in a rounded crest of foam, falls in heavy folds, and its
// lower edge runs out into strings and gaps instead of ending in a line; the middle is thin enough to see the opponent through.
// VERTEX = unit dome patch, UV = (-1..1, -1..1) across the sheet.
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float flow = 0.0;
uniform float open01 = 1.0;      // spreads out from the centre when raised
uniform float hit01 = 0.0;       // impact ripple phase 0..1 (0 = none)
uniform vec2 hit_at = vec2(0.0);

varying vec2 v_c;

void vertex() {
	vec2 c = UV;
	float o = open01;
	float ripple = sin(c.y * 7.0 - flow * 9.0 + sin(c.x * 4.0 + flow * 2.0)) * 0.018 + sin(c.x * 9.0 + flow * 5.0) * 0.012;
	if (hit01 > 0.0) {
		float d = distance(c, hit_at);
		ripple += sin((d - hit01 * 1.8) * 16.0) * exp(-(d - hit01 * 1.8) * (d - hit01 * 1.8) * 16.0) * 0.10 * (1.0 - hit01);
	}
	VERTEX = VERTEX * vec3(o, o, 1.0) + NORMAL * ripple;
	v_c = c;
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	float facing = dot(n0, v);
	vec2 c = v_c;
	// water falls: everything slides down the sheet. Two or three heavy folds wander slowly, finer ripples run faster on them.
	float drift = texture(flow_tex, vec2(c.x * 0.16 + 0.2, c.y * 0.09 + flow * 0.13)).r - 0.5;
	float ph = c.x * 5.0 + drift * 5.0 + 0.7 * sin(flow * 0.8);
	float fold = sin(ph) * 0.7 + sin(ph * 1.9 + 1.3) * 0.3;
	float slope = cos(ph) * 0.7 + cos(ph * 1.9 + 1.3) * 0.57;
	vec4 a = texture(flow_tex, vec2(c.x * 0.27, c.y * 0.17 + flow * 0.34));
	vec4 b = texture(flow_tex, vec2(c.x * 0.52 + 0.4, c.y * 0.24 + flow * 0.52));
	vec2 rip = (a.rg + b.rg - 1.0);
	// up in view space, so the folds light correctly from any side
	vec3 across = normalize(cross(VIEW_MATRIX[1].xyz, n0) + vec3(1e-4, 0.0, 0.0));
	vec3 n = normalize(n0 + across * (slope * 0.30 + rip.x * 0.26) + VIEW_MATRIX[1].xyz * rip.y * 0.12);
	// outline: a crest above, strings of different length below
	float strings = texture(flow_tex, vec2(c.x * 0.34 + 0.13, 0.35 + flow * 0.045)).b * 0.6 + (0.5 + 0.5 * sin(c.x * 9.0 + drift * 8.0 + 1.0)) * 0.4;
	float side = sqrt(max(1.0 - c.x * c.x, 0.0));
	float crest = (0.86 + 0.05 * sin(c.x * 4.0 + flow * 1.7) + 0.10 * (a.b - 0.5)) * side;
	float hem = -(0.30 + 0.62 * strings) * side;
	float top = 1.0 - smoothstep(crest - 0.05, crest + 0.02, c.y);
	float low = smoothstep(hem - 0.05, hem + 0.16, c.y + 0.10 * (b.b - 0.5));
	float fall = smoothstep(0.15, -0.75, c.y);                              // 0 in the upper half .. 1 at the hem
	float gaps = smoothstep(0.52 * fall - 0.10, 0.52 * fall + 0.10, a.b * 0.45 + b.b * 0.25 + 0.5 * (fold * 0.5 + 0.5) + 0.10);
	float inside = top * low * gaps * smoothstep(1.0, 0.90, abs(c.x));
	float lip = smoothstep(crest - 0.20, crest - 0.02, c.y);
	float foam = lip * (0.45 + 0.50 * b.b);
	foam += smoothstep(0.62, 0.95, fold * 0.5 + 0.5) * smoothstep(0.42, 0.85, b.b) * 0.40;            // white water running down the folds
	foam += fall * (1.0 - smoothstep(0.0, 0.30, c.y - hem)) * 0.35;
	if (hit01 > 0.0) {
		float d = distance(c, hit_at);
		foam += exp(-(d - hit01 * 1.8) * (d - hit01 * 1.8) * 49.0) * (1.0 - hit01) * 0.7;
	}
	foam = clamp(foam, 0.0, 0.92);
	float thick = 0.16 + 0.18 * (fold * 0.5 + 0.5) + 0.34 * lip;
	vec3 sun_v = normalize(mat3(VIEW_MATRIX) * sun_dir);
	vec4 w = water_shade(n, v, SCREEN_UV, thick, 0.011, foam, b.a * 0.7, sun_v, normalize(VIEW_MATRIX[1].xyz));
	// clear blue of the element, carried by the folds: reads as a guard from behind without hiding the opponent
	float lit = 0.45 + 0.55 * clamp(dot(n, sun_v) * 0.5 + 0.5, 0.0, 1.0);
	vec3 light_c = mix(vec3(dot(sun_color, vec3(0.33))), sun_color, 0.35);      // the evening sun must not turn it green
	vec3 blue = vec3(0.050, 0.26, 0.52) * light_c * lit * (0.62 + 0.38 * fold);
	ALBEDO = mix(w.rgb, blue, (0.34 + 0.20 * fold) * (1.0 - foam));
	ALPHA = clamp(w.a * inside * mix(0.30, 1.0, smoothstep(0.08, 0.50, facing)) * mix(0.84, 1.0, max(lip, foam)), 0.0, 1.0);
}
