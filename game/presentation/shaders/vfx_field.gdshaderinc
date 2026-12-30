// Shared vertex-side motion for the VFX fields (vfx_fields.gd). Every particle is one MultiMesh instance
// written ONCE at spawn; the whole flight is evaluated here, so a field costs no CPU per frame.
// Instance packing (MODEL_MATRIX = instance transform, field node at identity):
//   col 0 = velocity (m/s)             col 1 = (start size, end size, drag 1/s)
//   col 2 = (gravity m/s2 down, floor world y, spin rad/s)     origin = spawn position
//   INSTANCE_CUSTOM = (birth time, life, kind, seed 0..1)      COLOR = tint, opacity / intensity
uniform float now = 0.0;

struct Flight {
	vec3 pos;
	vec3 vel;
	float spin;    // integrated spin time (slows with every bounce)
	float ground;  // 0 airborne .. 1 resting on the floor
	float settle;  // bouncing things: 0 turning .. 1 lying; from the second time they leave the floor on they turn no further
};

float field_hash(float s, float k) {
	return fract(sin(s * 127.1 + k * 311.7) * 43758.5453);
}

// Drag flight (soft particles, sparks): v' = -k v - g
Flight field_drift(vec3 p0, vec3 v0, float k, float g, float t) {
	Flight f;
	k = max(k, 0.001);
	float e = exp(-k * t);
	vec3 vt = vec3(0.0, -g / k, 0.0);
	f.pos = p0 + (v0 - vt) * ((1.0 - e) / k) + vt * t;
	f.vel = (v0 - vt) * e + vt;
	f.spin = t;
	f.ground = 0.0;
	f.settle = 0.0;
	return f;
}

// Ballistic flight with up to three bounces on a horizontal floor (closed form).
Flight field_bounce(vec3 p0, vec3 v0, float g, float floor_y, float rest, float t) {
	Flight f;
	float y0 = max(p0.y - floor_y, 0.0);
	float vh = sqrt(max(v0.y * v0.y + 2.0 * g * y0, 0.0));
	float t1 = (v0.y + vh) / g;
	if (t < t1) {
		f.pos = p0 + v0 * t - vec3(0.0, 0.5 * g * t * t, 0.0);
		f.vel = v0 - vec3(0.0, g * t, 0.0);
		f.spin = t;
		f.ground = 0.0;
		f.settle = 0.0;
		return f;
	}
	vec3 p = vec3(p0.x + v0.x * t1, floor_y, p0.z + v0.z * t1);
	vec2 h = v0.xz * 0.55;
	float vy = vh * rest;
	float s = t1;
	float r = t - t1;
	float sr = 0.6;
	f.settle = clamp((r - 2.0 * vy / g) / max(0.16, 2.0 * vy * rest * (1.0 + rest) / g), 0.0, 1.0);
	for (int i = 0; i < 3; i++) {
		float dur = 2.0 * vy / g;
		if (r < dur) {
			f.pos = p + vec3(h.x * r, vy * r - 0.5 * g * r * r, h.y * r);
			f.vel = vec3(h.x, vy - g * r, h.y);
			f.spin = s + r * sr;
			f.ground = 0.0;
			return f;
		}
		p.xz += h * dur;
		s += dur * sr;
		r -= dur;
		h *= 0.5;
		vy *= rest;
		sr = 0.0;
	}
	float slide = 1.0 - exp(-r * 9.0);
	p.xz += h * slide / 9.0;
	f.pos = p;
	f.vel = vec3(0.0);
	f.spin = s;
	f.ground = 1.0;
	return f;
}

// What a whirl of air has taken up: it runs out along `to` and stays there turning, a funnel that leans back while it travels and wanders a little.
//   to.xz (m), to.y how high this one climbs, r1 its distance from the axis at 1 m, w rad/s, th where it starts
vec3 field_whirl(vec3 p0, vec3 to, float r1, float w, float th, float t) {
	float go = 1.0 - exp(-t * 7.0);
	float h = to.y * (1.0 - exp(-t * (dot(to.xz, to.xz) > 0.01 ? 5.0 : 10.0))) + 0.05;      // what lifts a fighter goes up with them
	float r = r1 * (0.22 + 0.44 * h) * smoothstep(-0.05, 0.22, t) * (1.0 + 0.35 * smoothstep(0.95, 1.7, t));
	float a = th + w * t * (0.55 + 0.45 * exp(-t * 1.1)) - h * 0.9;
	vec2 c = p0.xz + to.xz * go - to.xz * exp(-t * 7.0) * h * 0.22 + vec2(sin(t * 4.3 + h * 1.3), cos(t * 3.7 + h * 1.6)) * 0.07 * h;
	return vec3(c.x + cos(a) * r, p0.y + h, c.y + sin(a) * r);
}
