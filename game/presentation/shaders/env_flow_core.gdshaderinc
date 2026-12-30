// Running water in the fountain and the floor channel. UV in metres with v along the flow. UV2.x = foam weight (2 = a spray card, whose UV
// runs 0..1), UV2.y = position across the stream, -1..1, used to tear the edges of the falling sheet into strands.
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 deep = vec3(0.08, 0.16, 0.16);
uniform vec3 light = vec3(0.95, 0.80, 0.66);
uniform float speed = 0.9;

varying vec3 v_n;

void vertex() {
#ifdef ENV_FADE
	v_fade = env_fade((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
#endif
	v_n = NORMAL;
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	if (UV2.x > 1.5) {      // spray where the water lands
		vec2 u = vec2(UV.x * 2.0 - 1.0, UV.y);
		float m1 = texture(grunge_tex, vec2(u.x * 0.21 + 0.13, u.y * 0.20 - TIME * 0.21)).r;
		float m2 = texture(grunge_tex, vec2(u.x * 0.55, u.y * 0.45 - TIME * 0.45)).b;
		float env = (1.0 - u.x * u.x) * smoothstep(0.0, 0.10, u.y) * pow(1.0 - u.y, 1.6);
		ALBEDO = light * 1.05;
		ALPHA = clamp(env * (smoothstep(0.30, 0.75, m1) * 0.75 + smoothstep(0.62, 0.85, m2) * 0.8), 0.0, 0.85);
	} else {
		float fall = 1.0 - abs(v_n.y);
		float s = UV2.y;
		float v = UV.y;
		// strands: noise stretched far along the fall, a finer set running faster over it
		float g1 = texture(grunge_tex, vec2(UV.x * 1.25, v * 0.20 - TIME * 0.62 * speed)).r;
		float g2 = texture(grunge_tex, vec2(UV.x * 3.10 + 0.37, v * 0.34 - TIME * 1.05 * speed)).a;
		float strand = g1 * 0.6 + g2 * 0.4;
		// ripples: two crossing wave sets carried down the channel
		vec4 a = texture(ripple_tex, vec2(UV.x * 0.9, v * 0.55 - TIME * 0.20 * speed));
		vec4 b = texture(ripple_tex, vec2(UV.x * 1.9 + 0.31, v * 1.15 - TIME * 0.46 * speed));
		vec2 slope = (a.rg - 0.5) * 1.3 + (b.rg - 0.5) * 1.0;
		vec3 n = normalize(NORMAL + (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz * (1.0 - fall) * 1.6);
		// the channel is a hand deep: its tiles show through the water, and at the flat angle of the court's lens so does what stands over it, the
		// sky or, low down, the wall. Crests glitter only where they turn to the sky, thin foam rides along both sides
		float fres = 0.02 + 0.98 * pow(1.0 - abs(dot(n, VIEW)), 5.0);
		float up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).y;
		vec3 over = mix(deep + light * 0.10, light * 0.80, smoothstep(0.12, 0.42, up));
		float crest = smoothstep(0.08, 0.26, slope.y + slope.x * 0.6);
		float edge_foam = smoothstep(0.62, 1.0, abs(s)) * smoothstep(0.46, 0.64, g2 + (b.b - 0.25) * 0.4);
		float churn = UV2.x * smoothstep(0.35, 0.70, a.b + g2 * 0.55);
		float flat_foam = clamp(edge_foam * 0.30 + churn * 0.75, 0.0, 1.0);
		vec3 cc = mix(deep * (0.8 + 0.9 * b.b), over, clamp(fres + crest * 0.14, 0.0, 1.0));
		float ca = clamp(0.40 + fres * 0.5 + crest * 0.10 + flat_foam * 0.5, 0.0, 0.92);

		// fall: clear glassy lip, opening into bright strands with gaps, frayed at both edges
		float drop = smoothstep(0.02, 0.85, v);
		float torn = abs(s) + (g1 - 0.5) * 0.75 * (0.25 + drop) + (g2 - 0.5) * 0.35;
		float sheet = 1.0 - smoothstep(0.70, 0.98, torn);
		float bright = smoothstep(0.46 - 0.10 * UV2.x, 0.70, strand);
		float gap = smoothstep(0.30, 0.44, strand + 0.16 * (1.0 - drop));
		vec3 fc = mix(deep * 1.5 + light * 0.10, light * 1.05, clamp(bright * 0.95 + UV2.x * 0.18, 0.0, 1.0));
		float fa = sheet * mix(0.22, 1.0, gap) * clamp(0.34 + bright * 0.62 + UV2.x * 0.20, 0.0, 0.96);

		ALBEDO = mix(mix(cc, light, flat_foam), fc, fall);
		ALPHA = mix(ca, fa, fall);
	}
}
