// The head of an air blast: compressed air as a bowl-shaped front, wide and torn, that races out and thins as it goes. Drawn as threads that
// run round the bowl (noise stretched along the angle), pale on their lit side and slate on the other, so it reads on sunlit paving, against a
// dark wall and from behind as well as from the side it is coming to. Never a closed ring.
// VfxMesh.dome(), UV = (-1..1, -1..1), bulge toward -Z = the way it flies.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float age : hint_range(0.0, 1.0) = 0.0;      // 0 leaves the palm .. 1 gone
uniform float seed = 0.0;
uniform float opacity = 0.90;
uniform float expo = 1.0;             // see vfx_common.gdshaderinc
uniform vec3 tint = vec3(0.92, 0.97, 0.955);
uniform vec3 shade = vec3(0.170, 0.205, 0.225);

varying float v_near;

void vertex() {
	VERTEX.z *= 1.0 + 0.9 * age;           // drawn out like a bell as it travels
	v_near = smoothstep(0.9, 2.4, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
}

void fragment() {
	float r = length(UV);
	float turn = atan(UV.y, UV.x) / 6.2831853;
	// long threads round the bowl, wound a little inwards: slow along the angle, quick across. Whole turns only, so there is no seam.
	float a = textureLod(noise_tex, vec2(turn + seed + r * 0.45, r * 2.1 - age * 0.80 + seed), 1.0).r;
	float b = textureLod(noise_tex, vec2(turn * 2.0 - seed + r * 0.70, r * 3.8 - age * 1.50), 1.0).r;
	float n = a * 0.60 + b * 0.40;
	// whole arcs of it are missing: a closed circle belongs to the perfect guard
	float gap = textureLod(noise_tex, vec2(turn + seed * 3.1, seed * 1.7 + 0.2), 4.0).r;
	n -= 0.30 * smoothstep(0.47, 0.37, gap);
	float rim = smoothstep(0.22, 0.80, r) * (1.0 - smoothstep(0.84, 1.08, r + (a - 0.5) * 0.45));
	float keep = smoothstep(0.0, 0.14, n - mix(0.70, 0.44, rim) - 0.16 * smoothstep(0.35, 1.0, age));
	float lit = smoothstep(-0.45, 0.55, (b - 0.50) * 3.0 + UV.y * 0.55);
	ALBEDO = mix(shade, tint, lit) * expo;
	float fade = smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.50, 1.0, age));
	ALPHA = clamp(keep * smoothstep(0.0, 0.35, rim) * fade * v_near, 0.0, 1.0) * opacity;
}
