// Lanterns that hang (LooseField), for env_metal_core: bronze and panes in one mesh, each lantern a damped pendulum of its own. Nothing is counted by the
// processor while they swing: the pushes of WorldForce, the wind and the last blow are all worked out here. The same sums as LooseField.lean().
//   UV2.x: 1 on a pane, .y: number of the lantern, 31: a fitting of the wall
uniform vec4 lamp_at[32];        // where it hangs from; w: how freely (0: it stands)
uniform vec4 lamp_told[32];      // the last blow: how far it leans to x and z (rad), when; w: when it went out (0: never)
uniform float wind = 0.0;        // rad, all the time
uniform float calm = 1.0;        // reduced motion: less of everything
uniform float pane_power = 1.0;  // power in env_glow_core
uniform float pale = 0.35;
#include "env_push.gdshaderinc"

const float LAMP_OUT = 4.0;      // s in which it is quite dark, as in LooseField
const float LAMP_BACK = 2.5;     // ... and in which it glimmers up again

varying mediump vec2 v_pane;     // 1 on a pane; how bright

vec2 lamp_lean(vec3 at, vec4 told) {
	vec3 drift;
	vec4 air = env_pushed(at, drift);
	float age = max(push_clock - told.z, 0.0);
	vec2 a = 0.30 * air.xz + told.xy * exp(-0.9 * age) * sin(4.6 * age);
	float t = TIME + at.x * 0.7 + at.z * 1.1;
	a += wind * vec2(0.7 + 0.5 * sin(t * 1.3) + 0.6 * sin(t * 4.3), 0.6 * sin(t * 3.9 + 1.0) - 0.3 * sin(t * 0.9));
	return clamp(a * calm, vec2(-0.9), vec2(0.9));
}

float lamp_lit(float out_at) {
	float age = push_clock - out_at;
	if (out_at <= 0.0 || age < 0.0) return 1.0;
	float back = clamp((age - LAMP_OUT) / LAMP_BACK, 0.0, 1.0);
	return max(1.0 - smoothstep(0.0, 0.18, age), back * back * (0.75 + 0.25 * sin(age * 31.0) * (1.0 - back)));
}

void lantern_step(inout vec3 at, inout vec3 n, inout vec3 t, inout vec3 b, vec2 mark, out vec2 pane) {
	int i = int(mark.y + 0.5);
	pane = vec2(mark.x, 1.0);
	if (i > 30) return;
	vec4 from = lamp_at[i];
	pane.y = lamp_lit(lamp_told[i].w);
	if (from.w > 0.0) {
		vec2 a = lamp_lean(from.xyz, lamp_told[i]) * from.w;
		float r = max(length(a), 1e-4);
		vec3 axis = vec3(-a.y, 0.0, a.x) / r;      // what hangs below leans to a
		float c = cos(r), s = sin(r);
		vec3 d = at - from.xyz;
		at = from.xyz + d * c + cross(axis, d) * s + axis * dot(axis, d) * (1.0 - c);
		n = n * c + cross(axis, n) * s + axis * dot(axis, n) * (1.0 - c);
		t = t * c + cross(axis, t) * s + axis * dot(axis, t) * (1.0 - c);
		b = b * c + cross(axis, b) * s + axis * dot(axis, b) * (1.0 - c);
	}
}
