// Shared by the environment shaders: theme light, air, and the one lighting function they all use.
// Everything that varies slowly is computed per vertex; the engine's own ambient, reflection and fog code is switched off
// (ambient_light_disabled, fog_disabled), because a sky reduced to four colours and fog along the vertices look the same here.
uniform vec3 bounce_color = vec3(0.9, 0.62, 0.4);   // sunlight after one bounce (linear), weights the baked bounce channel
uniform vec3 lamp_color = vec3(1.0, 0.55, 0.22);    // lantern / brazier light (linear), weights the baked lamp channel
uniform float lamp_spread : hint_range(0.0, 1.0) = 0.0;   // 0: pools of light at the lamps; 1: reaches along walls and wet paving (dark weather)
uniform vec3 shadow_fill = vec3(0.0);                // light scattered around the court into its shadows (linear)
// sky light as a first-order harmonic: mean and how it changes along x, y, z (tools/textures/fit_ambient.py)
uniform vec3 amb_c = vec3(0.4);
uniform vec3 amb_x = vec3(0.0);
uniform vec3 amb_y = vec3(0.1);
uniform vec3 amb_z = vec3(0.0);
uniform vec4 haze = vec4(0.0);       // rgb: air colour beyond the walls (linear), a: most it may hide
uniform vec4 fog = vec4(0.0);        // rgb: fog colour (linear), a: density per metre
uniform vec3 fog_glow = vec3(0.0);   // sunlight scattered towards a camera that looks into the sun
uniform vec3 sun_dir = vec3(-0.795, 0.517, 0.318);   // court -> sun, normalised

global uniform vec4 weather;          // Weather: x how far the sheets of rain have drifted, y how thick they are, z the gust 0..1, w how full the hollows of the paving are
uniform vec4 fire_dark[3];           // fires that give less light than was baked: x, z, how much is missing (0..1), reach (m)
uniform int fires_dark = 0;

// What is left at `p` of the baked light of fires.
float env_fires(vec2 p) {
	float left = 1.0;
	for (int i = 0; i < fires_dark; i++) {
		vec2 d = p - fire_dark[i].xy;
		left *= 1.0 - fire_dark[i].z * exp(-dot(d, d) / (fire_dark[i].w * fire_dark[i].w));
	}
	return left;
}

const float HAZE_START = 17.4;       // metres from the court centre, just outside the boundary walls
const float HAZE_LENGTH = 28.0;

vec3 env_lamps(float baked) {
	return lamp_color * mix(baked * baked, baked, lamp_spread);
}

vec3 env_ambient(vec3 n) {
	return amb_c + amb_x * n.x + amb_y * n.y + amb_z * n.z;
}

// Grey sheets of rain that drift across what is far away, one behind the other, thicker in a gust: how much of it they hide. Drawn as air on the
// surfaces themselves, so they cost no layer. Nothing nearer than the rival ever stands is touched.
float env_sheets(vec3 world, float len) {
	float away = weather.y * smoothstep(13.0, 30.0, len);
	if (away <= 0.0) {
		return 0.0;
	}
	float a = world.x * 0.115 + world.z * 0.052 - weather.x;
	float b = world.z * 0.094 - world.x * 0.047 - weather.x * 1.37;
	float s = 0.5 + 0.5 * sin(a + 1.3 * sin(b * 0.61));
	float t = 0.5 + 0.5 * sin(b + 2.0 + 0.9 * sin(a * 0.43));
	return away * min(s * s * s + 0.7 * t * t * t * t, 1.0) * (1.0 - 0.72 * smoothstep(3.5, 13.0, world.y));
}

// Fog between the camera and the point; xyz = light to add, w = how much of the surface is left.
vec4 env_fog(vec3 world, vec3 cam) {
	vec3 d = world - cam;
	float len = length(d);
	float left = exp(-len * fog.a);
	float s = max(dot(d, sun_dir) / len, 0.0);
	s *= s; s *= s;
	float hid = env_sheets(world, len);
	return vec4(mix((fog.rgb + fog_glow * s * s) * (1.0 - left), mix(fog.rgb, vec3(dot(fog.rgb, vec3(0.3, 0.5, 0.2))), 0.45) * 0.26, hid), left * (1.0 - hid));
}

// Evening air between the court and whatever stands outside it. Measured from the court, not the camera, so the wall and the
// buildings behind it keep two separate value bands wherever the player stands; 0 anywhere inside.
float env_haze(vec3 world) {
	return haze.a * (1.0 - exp(-max(max(abs(world.x), abs(world.z)) - HAZE_START, 0.0) / HAZE_LENGTH));
}

vec4 env_air(vec3 world, vec3 cam) {
	vec4 f = env_fog(world, cam);
	float h = env_haze(world);
	return vec4(f.rgb + haze.rgb * h * f.a, f.a * (1.0 - h));
}

// slow, irregular lamp breathing (three sines, evaluated per vertex)
float env_flicker(float t) {
	return 0.90 + 0.05 * sin(t * 7.3) + 0.03 * sin(t * 13.1 + 1.7) + 0.02 * sin(t * 23.7 + 0.4);
}
