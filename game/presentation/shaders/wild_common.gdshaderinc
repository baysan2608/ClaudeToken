// The open land (presentation/wild): its air, its sky light and the ground around the lens as pictures. Every shader there starts with this.
#include "env_sky_common.gdshaderinc"

uniform vec3 bounce_color = vec3(0.6, 0.45, 0.3);
uniform vec3 shadow_fill = vec3(0.0);
uniform vec3 amb_c = vec3(0.4);                      // sky light: mean, and how it changes along x, y, z (as env_common)
uniform vec3 amb_x = vec3(0.0);
uniform vec3 amb_y = vec3(0.1);
uniform vec3 amb_z = vec3(0.0);
uniform vec4 air = vec4(0.0005, 0.0016, 26.0, 1.0);  // x: haze a metre everywhere, y: more of it down at the water, z: m until that is thinner by e, w: how bright
uniform vec3 near_air = vec3(0.27, 0.26, 0.30);      // colour of the first hundred metres of it
uniform vec3 eye = vec3(0.0);                        // the lens for which the tiles were chosen (also in the shadow pass)

uniform highp sampler2D ground_tex : filter_nearest, repeat_enable;        // GROUND x GROUND samples, one a metre, laid round the lens: height ...
uniform sampler2D tone_tex : filter_linear, repeat_enable;                 // ... and torn up, burnt, wet, frozen
const float GROUND = 256.0;                          // as WildView.GROUND

vec3 wild_ambient(vec3 n) {
	return amb_c + amb_x * n.x + amb_y * n.y + amb_z * n.z;
}

// Air between the lens and a point: xyz light to add, w what is left of what is behind it. It is as bright as the sky just over the horizon in
// that direction, so the far hills melt into it; it lies thick in the valleys and thin on the heights.
vec4 wild_air(vec3 w, vec3 cam) {
	vec3 d = w - cam;
	float len = length(d);
	vec3 dir = d / max(len, 0.01);
	float h0 = max(cam.y, -2.0) / air.z;
	float h1 = max(w.y, -2.0) / air.z;
	float dh = h1 - h0;
	float thick = abs(dh) > 0.02 ? (exp(-h0) - exp(-h1)) / dh : exp(-h0);
	float left = exp(-len * (air.x + air.y * thick));
	vec3 far = env_sky_gradient(normalize(vec3(dir.x, 0.035, dir.z)));
	vec3 c = mix(near_air, far, smoothstep(0.0, 0.75, 1.0 - left)) * air.w;
	return vec4(c * (1.0 - left), left);
}

// The height of the ground at xz, exactly as its mesh is cut, while it is within the picture round the lens.
float wild_ground(vec2 xz) {
	vec2 c = floor(xz);
	vec2 f = xz - c;
	ivec2 i = ivec2(mod(c, GROUND));
	ivec2 j = ivec2(mod(c + 1.0, GROUND));
	float h00 = texelFetch(ground_tex, i, 0).r;
	float h11 = texelFetch(ground_tex, j, 0).r;
	if (f.x > f.y) {
		float h10 = texelFetch(ground_tex, ivec2(j.x, i.y), 0).r;
		return h00 + (h10 - h00) * f.x + (h11 - h10) * f.y;
	}
	float h01 = texelFetch(ground_tex, ivec2(i.x, j.y), 0).r;
	return h00 + (h11 - h01) * f.x + (h01 - h00) * f.y;
}

vec4 wild_tone(vec2 xz) {
	return textureLod(tone_tex, (xz + 0.5) / GROUND, 0.0);
}
