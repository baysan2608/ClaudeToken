// The wind of the place, for everything that hangs or grows: gusts cross the court and the town as one wave, about 6 m/s along WIND, so a banner,
// the laundry behind it and the pine after that feel the same gust one after the other. tools/blender_env/check_fit.py repeats env_gust.
const vec2 WIND = vec2(0.92, -0.39);

float env_gust(vec3 w, float t) {      // 0: a lull, 1: the height of a gust
	float d = dot(w.xz, WIND);
	float across = dot(w.xz, vec2(0.39, 0.92));
	return smoothstep(-0.7, 1.5, sin(d * 0.21 - t * 1.25 + 0.6 * sin(across * 0.11)) + 0.6 * sin(d * 0.083 - t * 0.47 + 1.3));
}
