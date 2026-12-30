// Smoke over the chimneys: soft puffs that rise, lean with the wind, spread and thin out. One MultiMesh for the whole court, moved in the
// vertex shader; instance transform = chimney mouth and its width, INSTANCE_CUSTOM = (phase, random, random, -). One texture read.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 smoke_color = vec3(0.10, 0.12, 0.17);     // lit by sky and moon (linear)
uniform vec3 fire_color = vec3(1.0, 0.36, 0.10);       // light from the fire below, at the mouth of the chimney
uniform float density = 0.5;
uniform float wind = 1.0;

varying float v_a;
varying mediump vec3 v_c;
varying vec2 v_n;

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	float s = length(MODEL_MATRIX[0].xyz);
	float life = fract(TIME * 0.075 + id.x);
	float rise = 1.0 - (1.0 - life) * (1.0 - life);
	vec3 p = MODEL_MATRIX[3].xyz + vec3(0.0, 0.1 + rise * (4.2 + 1.5 * id.y), 0.0);
	p += vec3(0.85, 0.0, -0.25) * life * life * (2.0 + 3.2 * wind);
	p.xz += vec2(sin(life * 7.0 + id.z * 20.0), cos(life * 6.0 + id.y * 20.0)) * 0.22 * life;
	float r = s * (0.9 + 0.4 * id.y) + life * 1.7 * min(s, 1.0);      // a kitchen's chimney gives a thinner thread than a kiln's
	float a = id.z * TAU + life * (id.y - 0.5) * 2.4;
	vec2 q = vec2(VERTEX.x * cos(a) - VERTEX.y * sin(a), VERTEX.x * sin(a) + VERTEX.y * cos(a)) * r;
	vec3 w = p + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
	v_a = density * mix(0.55, 1.0, smoothstep(0.3, 0.8, s)) * smoothstep(0.0, 0.07, life) * pow(1.0 - life, 1.4);
	float glow = exp(-life * 9.0) * (0.6 - 0.4 * VERTEX.y) * smoothstep(0.4, 0.8, s);
	v_c = smoke_color + fire_color * glow;
	vec4 f = env_air(w, INV_VIEW_MATRIX[3].xyz);
	v_c = v_c * f.a + f.rgb;
	v_n = id.yz * 7.0 + VERTEX.xy * 0.16;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	mediump float n = texture(grunge_tex, v_n + TIME * 0.006).r;
	ALBEDO = v_c;
	ALPHA = v_a * smoothstep(1.0, 0.15, d + (n - 0.5) * 0.9);
}
