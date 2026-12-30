// What the fight does to cloth, leaves and hanging things: the last pushes that WorldForce (presentation/world_force.gd) keeps, for vertex shaders.
// A push of zero moves nothing: every term is multiplied with its strength. Constants as in WorldForce.
global uniform mat4 push_at;       // columns: x, z, radius, birth of a push of air (those of water: push_ring, env_water_core)
global uniform mat4 push_how;      // columns: strength of the push of air, of that of water; zw: blows in the ground, two columns each: x, z | birth, strength
global uniform float push_clock;   // stands still while a contact is held
uniform int pushes = 4;            // how many of them this tier looks at

// xyz: how far something hanging at `w` swings away from the centre, as a damped pendulum (m per unit of strength); w: how hard the air still shakes it.
// drift: where something lying loose has been carried by now: up and out at once, back over some seconds.
vec4 env_pushed(vec3 w, out vec3 drift) {
	vec4 sum = vec4(0.0);
	drift = vec3(0.0);
	for (int i = 0; i < pushes; i++) {
		float power = push_how[i].x;
		vec4 a = push_at[i];
		vec2 d = w.xz - a.xy;
		float r = length(d);
		float age = push_clock - a.w - r / 14.0;
		if (power > 0.0 && age > 0.0) {
			d /= max(r, 0.3);
			power *= 1.0 - smoothstep(0.3 * a.z, a.z, r);
			float left = power * exp(-1.7 * age);
			sum.xz += d * left * sin(5.4 * age);
			sum.w += left * min(age * 8.0, 1.0);
			drift.xz += d * power * min(age * 1.6, 1.0) * exp(-0.8 * max(age - 0.7, 0.0));
			drift.y += power * max(age * exp(-2.6 * age) * 7.0 - age * 0.22, 0.0);
		}
	}
	return sum;
}

// How high (0..1) what lies loose at `w` is off the floor, from the blows that run out through it (WorldForce.shake, hop_at).
float env_shaken(vec3 w) {
	float up = 0.0;
	for (int i = 0; i < 4; i += 2) {
		float power = push_how[i + 1].w;
		if (power > 0.0) {
			float r = distance(w.xz, push_how[i].zw);
			float u = (push_clock - push_how[i + 1].z - r / 18.0) / 0.30;
			if (u > 0.0 && u < 1.0) up = max(up, power * (1.0 - smoothstep(2.2, 4.0, r)) * 4.0 * u * (1.0 - u));
		}
	}
	return up;
}
