// Shared by the environment shaders: theme light terms and the analytic sky used by the dome, the radiance sky and the water.
uniform vec3 bounce_color = vec3(0.9, 0.62, 0.4);   // sunlight after one bounce (linear), weights the baked bounce channel
uniform vec3 lamp_color = vec3(1.0, 0.55, 0.22);    // lantern / brazier light (linear), weights the baked lamp channel

uniform float lamp_spread : hint_range(0.0, 1.0) = 0.0;   // 0: pools of light at the lamps; 1: reaches along walls and wet paving (dark weather)

vec3 env_lamps(float baked) {
	return lamp_color * mix(baked * baked, baked, lamp_spread);
}

uniform vec4 haze = vec4(0.0);       // rgb: air colour beyond the walls (linear), a: most it may hide
const float HAZE_START = 17.4;       // metres from the court centre, just outside the boundary walls
const float HAZE_LENGTH = 28.0;

// Evening air between the court and whatever stands outside it. Measured from the court, not the camera, so the wall and the
// buildings behind it keep two separate value bands wherever the player stands; 0 anywhere inside.
float env_haze(vec3 world) {
	return haze.a * (1.0 - exp(-max(max(abs(world.x), abs(world.z)) - HAZE_START, 0.0) / HAZE_LENGTH));
}

// slow, irregular lamp breathing; cheap enough for every surface (three sines)
float env_flicker(float t) {
	return 0.90 + 0.05 * sin(t * 7.3) + 0.03 * sin(t * 13.1 + 1.7) + 0.02 * sin(t * 23.7 + 0.4);
}
