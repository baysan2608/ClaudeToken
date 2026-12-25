// Heat shimmer above molten rock (quality 2 only): one camera-facing quad that bends the opaque scene by a few pixels in slow, broad
// waves drifting upward. The bend grows toward the middle of the quad, shrinks with distance and is exactly zero at the edges; what stands
// in front of the hot air is left alone. Adds no colour.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float strength = 1.0;

const float MAX_BEND = 0.0042;      // of the screen height: 3 px at 720p

varying float v_dist;

void vertex() {
	vec3 c = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 sz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 p = c + vec3(1.0, 0.0, 0.0) * VERTEX.x * sz.x + normalize(vec3(up.xy, up.z * 0.2)) * (VERTEX.y + 0.5) * sz.y;
	v_dist = -c.z;
	VERTEX = p;
}

float gap(vec2 uv, mat4 inv_p, float here) {      // metres from the hot air to the surface behind it (negative = in front)
	vec4 q = inv_p * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return here - q.z / q.w;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float m = (1.0 - smoothstep(0.0, 1.0, abs(c.x))) * smoothstep(1.0, 0.45, UV.y) * smoothstep(0.0, 0.35, UV.y);
	// smooth sums of long waves instead of a texture: nothing in the bend is finer than about 30 pixels
	float px = 720.0 / VIEWPORT_SIZE.y;
	vec2 q = FRAGCOORD.xy * px / 46.0;
	float t = TIME * 2.1;
	vec2 bend = vec2(sin(q.y * 1.00 + t + 0.6 * sin(q.x * 0.55 + t * 0.31)) + 0.6 * sin(q.y * 1.63 + t * 1.42 + q.x * 0.35),
			0.45 * sin(q.x * 0.70 + q.y * 0.45 + t * 0.80)) / 1.6;
	bend *= m * strength * MAX_BEND * clamp(3.5 / max(v_dist, 0.5), 0.25, 1.0);
	bend.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	bend *= smoothstep(0.0, 0.6, gap(SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z));
	vec2 uv = SCREEN_UV + bend;
	uv = gap(uv, INV_PROJECTION_MATRIX, VERTEX.z) > 0.0 ? uv : SCREEN_UV;       // never drag a nearer silhouette into the air behind it
	ALBEDO = textureLod(screen_tex, uv, 0.0).rgb;
	ALPHA = smoothstep(0.0, 0.10, m);
}
