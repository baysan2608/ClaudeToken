// What Weather (presentation/weather.gd) tells every shader of a court, and the grey sheets of rain in the distance.
global uniform vec4 weather;          // x: how far the sheets of rain have drifted, y: how thick they are, z: the gust 0..1, w: how full the hollows of the paving are
global uniform vec4 flash;            // lightning far away: xyz towards it, w how bright it is now (0..1, the player's slider for flashes included)

// Grey sheets of rain that drift across what is far away, one behind the other, thicker in a gust: how much of it they hide. Drawn as air on the
// surfaces themselves, so they cost no layer. Nothing nearer than the rival ever stands is touched.
float env_sheets(vec3 world, float len) {
	float away = weather.y * smoothstep(13.0, 30.0, len);
	if (away <= 0.0) {
		return 0.0;
	}
	float lean = world.y * 0.016;      // they hang from the clouds and trail behind the wind
	float a = world.x * 0.115 + world.z * 0.052 - weather.x - lean;
	float b = world.z * 0.094 - world.x * 0.047 - weather.x * 1.37 - lean;
	float s = 0.5 + 0.5 * sin(a + 1.3 * sin(b * 0.61));
	float t = 0.5 + 0.5 * sin(b + 2.0 + 0.9 * sin(a * 0.43));
	return away * min(s * s * s + 0.7 * t * t * t * t, 1.0) * (1.0 - 0.30 * smoothstep(3.5, 13.0, world.y));
}

// darker and less blue than the haze: a pale sheet would take the rival's outline away
vec3 env_sheet_color(vec3 air) {
	return mix(air, vec3(dot(air, vec3(0.3, 0.5, 0.2))), 0.45) * 0.26;
}
