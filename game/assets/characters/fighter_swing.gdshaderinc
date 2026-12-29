// The air in their clothes: moves the free edges of the garments (ClothSwing gives the numbers, fighter_post_import.gd says what is free).
// Included by the fighter's surface and by the plain one that casts its shadow, so that both move alike.
// All in skeleton space, m: how far a hem that hangs free leans away on the left and on the right side; the same for the two shins;
// swing_l.w: height of the small wave that runs down it, swing_r.w: the clock it runs by; swing_tip: how far the end of a panel lags behind.
uniform vec4 swing_l = vec4(0.0);
uniform vec4 swing_r = vec4(0.0);
uniform vec3 swing_leg_l = vec3(0.0);
uniform vec3 swing_leg_r = vec3(0.0);
uniform vec3 swing_tip = vec3(0.0);

const float BEND = 2.05;          // rad, what the end of a panel turns at most; its middle half of it: 59 degrees from hanging for the whole
const float BEND_BY = 2.6;        // 1/m
const float PANEL = 0.25;         // `kind` from here on: a skirt, a coat tail, an apron, and how long it is, m

// The turn that takes "down" to "down and along dir" (dir level).
vec3 lean(vec3 v, vec3 dir, float s, float c) {
	float a = dot(v, dir);
	return v + dir * (a * (c - 1.0) - v.y * s) + vec3(0.0, v.y * (c - 1.0) + a * s, 0.0);
}

// out_: away from the body there; free: 0 sewn on .. 1 the hem; side: 0.5 + m to the left; high: height / 2;
// kind: PANEL and more, else below it the wide part of a trouser leg (2.5 * m of air between cloth and leg), 0: cuffs, mantles
void swing_cloth(inout vec3 at, inout vec3 n, inout vec3 t, inout vec3 b, vec3 out_, float free, float side, float high, float kind) {
	bool leg = kind > 0.002 && kind < PANEL;
	float ph = high * 27.0 + side * 15.0 + swing_r.w * 11.0;
	float wave = swing_l.w * free;
	vec3 a = mix(swing_r.xyz, swing_l.xyz, smoothstep(0.38, 0.62, side));
	if (kind >= PANEL) {
		// A strip of cloth bends more and more towards its end, as an arc does, and keeps its length.
		a += swing_tip * free * free;
		a += out_ * max(a.y, 0.0) * 0.8;                              // falling opens it
		a.y = 0.0;
		float o = dot(a, out_);
		a += out_ * (0.4 * length(a - out_ * o) - min(o, 0.0));       // never into the body, and it flares as it slides round a leg
		a.y = 0.0;
		float far = length(a);
		vec3 d = out_ * wave * (0.9 + sin(ph) + 0.6 * sin(ph * 1.7 + 1.3));
		if (far > 1e-4) {
			vec3 dir = a / far;
			float all = BEND * (1.0 - exp(-BEND_BY * far));
			float here = all * free;
			float s = sin(here);
			float c = cos(here);
			d += (dir * (1.0 - c) + vec3(0.0, here - s, 0.0)) * (kind / all);
			n = lean(n, dir, s, c);
			t = lean(t, dir, s, c);
			b = lean(b, dir, s, c);
		}
		at += d;
	} else {
		if (leg) {
			a = side > 0.5 ? swing_leg_l : swing_leg_r;
		}
		vec3 d = a * free * (0.45 + 0.55 * free);
		float o = dot(d, out_);
		d += out_ * ((leg ? 0.1 : 0.3) * length(d - out_ * o) - min(o + (leg ? kind * 0.4 : 0.0), 0.0));
		wave *= leg ? 1.6 : 1.0;
		ph *= leg ? 1.5 : 1.0;
		d += out_ * wave * (0.9 + sin(ph) + 0.6 * sin(ph * 1.7 + 1.3));
		d.y = leg ? d.y * 0.3 : d.y + dot(d.xz, d.xz) * 1.1;
		at += d;
		n += vec3(0.0, 1.6 * dot(d, n), 0.0);
	}
	n = normalize(n + out_ * cos(ph) * wave * 7.0);
}
