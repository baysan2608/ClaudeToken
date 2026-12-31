// The way of a cyclone that carries fire or water (WhirlFX): a funnel that runs out from `at` along `to` and stays there turning; it leans back while
// it travels and wanders a little. The same way as the dust it has taken up (field_whirl, vfx_field.gdshaderinc), so the two are one wind.
//   mesh RideFX.tubes() with two shells: UV.x 0 floor .. 1 top, UV.y round the axis, UV2.x which shell
uniform vec3 at = vec3(0.0);
uniform vec3 to = vec3(0.0, 0.0, -3.0);
uniform vec3 whirl_meets = vec3(0.0);       // m from its straight way to whoever it takes on it: it goes through them 0.13 s after it starts
uniform float radius = 0.55;            // m at the top
uniform float high = 2.4;
uniform float age = 0.0;                // s
uniform float gone = 0.0;               // 0 .. 1: it falls apart
uniform float seed = 0.0;
// what stood already while the wind was wound up, when it is let go: s that it had turned, and its height and width as a share of the whole
uniform float before = 0.0;
uniform float had = 0.0;
uniform float was = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
const float TURN = -11.0;               // rad/s

// where the axis is at the height h (m)
vec3 whirl_axis(float h) {
	float lag = exp(-age * 9.0);
	vec2 c = to.xz * (1.0 - lag - lag * h * 0.22) + vec2(sin(age * 4.3 + h * 1.3), cos(age * 3.7 + h * 1.6)) * 0.07 * h;
	float b = age / 0.13;
	c += whirl_meets.xz * b * b * exp(1.0 - b * b);
	return at + vec3(c.x, h, c.y);
}

float whirl_turned() {
	return TURN * (age * (0.55 + 0.45 * exp(-age * 1.1)) + before * (0.55 + 0.45 * exp(-before * 1.1)));
}

float whirl_up() {
	return 1.0 - (1.0 - had) * exp(-age * 6.0);
}

float whirl_wide() {
	return mix(was, 1.0, smoothstep(-0.05, 0.20, age));
}
