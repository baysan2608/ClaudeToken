// A flock of rock doves beyond the walls: they wheel over the town, come down one after the other to a coping, sit there for a while and go up again.
// One MultiMesh, moved here; no simulation, no texture. Instance transform = the place where this bird sits; INSTANCE_CUSTOM = random numbers.
// Mesh (ArenaView._build_birds): head towards -z, UV.x = how far out on the wing (0 at the body), UV.y = 1 on the tail.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "env_common.gdshaderinc"

uniform vec3 centre = vec3(20.0, 11.0, 0.0);     // the middle of the wheel
uniform vec3 plumage = vec3(0.075, 0.080, 0.095);
uniform float round_s = 64.0;                    // s from one rest to the next

varying mediump vec4 v_c;

vec3 on_wing(vec4 id, float t) {      // where the bird would be if it flew all the time
	float r = 8.0 + 3.5 * id.x + 1.6 * sin(t * 0.21 + id.y * 6.0);
	float a = t * 0.62 + id.z * 1.5 + 0.25 * sin(t * 0.37 + id.x * 5.0);
	return centre + vec3(cos(a) * r, 1.8 * sin(t * 0.33 + id.z * 3.0) + 2.2 * id.y + 1.2 * sin(a), sin(a) * r * 1.25);
}

float aloft(vec4 id, float t) {      // 0: sits, 1: flies with the others
	float q = mod(t + id.w * 6.0, round_s);
	return smoothstep(0.0, 5.0, q) * (1.0 - smoothstep(38.0, 45.0, q));
}

vec3 place(vec4 id, vec3 seat, float t) {
	float up = aloft(id, t);
	vec3 p = mix(seat, on_wing(id, t), up);
	p.y += 1.4 * up * (1.0 - up);
	return p;
}

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	vec3 seat = MODEL_MATRIX[3].xyz;
	float t = TIME + 20.0;
	vec3 p = place(id, seat, t);
	vec3 go = place(id, seat, t + 0.12) - p;
	vec3 turn = place(id, seat, t + 0.40) - place(id, seat, t + 0.28) - go;
	float up = aloft(id, t);
	float sits = 1.0 - smoothstep(0.0, 0.02, up);
	float look = id.x * 6.283 + 0.7 * floor(sin(t * 0.7 + id.y * 9.0) * 1.5);
	vec3 f = normalize(mix(go + vec3(0.0001, 0.0, 0.0), vec3(cos(look), 0.45, sin(look)), sits));
	vec3 s = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
	s = normalize(s + vec3(0.0, clamp(dot(turn, s) * 9.0, -0.6, 0.6), 0.0));      // leans into the turn
	vec3 u = cross(s, f);
	float work = clamp(0.35 + go.y * 6.0 + 0.8 * sin(t * 0.9 + id.z * 20.0) + 2.0 * up * (1.0 - up) * 2.0, 0.0, 1.0);      // beats when it climbs or lands, glides between
	float beat = sin(t * (30.0 + 5.0 * id.x) + id.y * 20.0) * mix(0.10, 0.85, work) + 0.18;
	float x = VERTEX.x * mix(1.0, 0.22, sits);
	vec3 q = vec3(x, VERTEX.y + abs(x) * beat * (1.0 - sits), VERTEX.z + UV.x * 0.10 * sits);
	vec3 w = p + s * q.x + u * q.y - f * q.z + vec3(0.0, 0.07 * sits, 0.0);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec4 air = env_air(w, cam);
	vec3 c = plumage * (0.8 + 0.7 * id.y) * (amb_c * 2.6 + amb_y * 1.5 * u.y) + plumage * fog_glow * 2.0;
	v_c = vec4(c * air.a + air.rgb, 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	ALBEDO = v_c.rgb;
}
