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

#include "env_weather.gdshaderinc"

uniform vec4 fire_dark[3];           // fires that give less light than was baked: x, z, how much is missing (0..1), reach (m)
uniform int fires_dark = 0;          // (a reach below 0: a lantern that is out)

// What is left at `p` of the baked light of fires.
float env_fires(vec2 p) {
	float left = 1.0;
	for (int i = 0; i < fires_dark; i++) {
		if (fire_dark[i].w < 0.0) continue;
		vec2 d = p - fire_dark[i].xy;
		left *= 1.0 - fire_dark[i].z * exp(-dot(d, d) / (fire_dark[i].w * fire_dark[i].w));
	}
	return left;
}

// ... and of the baked light of lanterns.
float env_lamplit(vec2 p) {
	float left = 1.0;
	for (int i = 0; i < fires_dark; i++) {
		if (fire_dark[i].w > 0.0) continue;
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

// Fog between the camera and the point; xyz = light to add, w = how much of the surface is left.
vec4 env_fog(vec3 world, vec3 cam) {
	vec3 d = world - cam;
	float len = length(d);
	float left = exp(-len * fog.a);
	float s = max(dot(d, sun_dir) / len, 0.0);
	s *= s; s *= s;
	float hid = env_sheets(world, len);
	vec3 lit = fog.rgb * (1.0 + 0.8 * flash.w);      // far lightning stands in the wet air
	return vec4(mix((lit + fog_glow * s * s) * (1.0 - left), env_sheet_color(lit), hid), left * (1.0 - hid));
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
