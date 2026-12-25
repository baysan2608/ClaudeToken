// Shared by the environment shaders: theme light terms and the analytic sky used by the dome, the radiance sky and the water.
uniform vec3 bounce_color = vec3(0.9, 0.62, 0.4);   // sunlight after one bounce (linear), weights the baked bounce channel
uniform vec3 lamp_color = vec3(1.0, 0.55, 0.22);    // lantern / brazier light (linear), weights the baked lamp channel

uniform float lamp_spread : hint_range(0.0, 1.0) = 0.0;   // 0: pools of light at the lamps; 1: reaches along walls and wet paving (dark weather)

vec3 env_lamps(float baked) {
	return lamp_color * mix(baked * baked, baked, lamp_spread);
}

// slow, irregular lamp breathing; cheap enough for every surface (three sines)
float env_flicker(float t) {
	return 0.90 + 0.05 * sin(t * 7.3) + 0.03 * sin(t * 13.1 + 1.7) + 0.02 * sin(t * 23.7 + 0.4);
}
