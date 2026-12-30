// The small things of a court that can fall and break (LooseField), for env_surface_core: one mesh a side, every thing in its place.
// Whole and at rest nothing is moved and every corner has the light that was baked for it.
//   UV2.x: skin (0 clay, 1 glaze, 2 wood, 3 weathered wood), .y: number of the thing, 63: never moves     On a shard (MultiMesh) INSTANCE_CUSTOM.x is the skin, .w is 1.
uniform vec4 loose_mid[64];      // the middle of a thing where it was built
uniform vec4 loose_at[64];       // ... where it is now; w: 0 = it has never moved, up to 1 = it lies in the open, below 0 = it is in shards
uniform vec4 loose_turn[64];     // quaternion
uniform sampler2D wood_tex : source_color, repeat_enable, filter_linear_mipmap;
#if ENV_TIER == 2
uniform sampler2D wood_detail_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
#endif
uniform vec4 skin_tint[5];       // rgb, w: how much two pieces differ; the last one is ash and grain

varying mediump vec4 v_skin;     // tint, w: 1 on wood
varying mediump float v_differ;

vec3 loose_turned(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void loose_step(inout vec3 at, inout vec3 n, inout vec3 t, inout vec3 b, inout vec4 light, vec2 mark, vec4 own, out vec4 paint, out float differ) {
	int skin = int((own.w > 0.5 ? own.x : mark.x) + 0.5);
	paint = vec4(skin_tint[skin].rgb, skin == 2 || skin == 3 ? 1.0 : 0.0);
	differ = skin_tint[skin].w;
	int i = int(mark.y + 0.5);
	if (own.w < 0.5 && i < 63 && loose_at[i].w != 0.0) {
		if (loose_at[i].w < 0.0) {
			at = vec3(0.0, -50.0, 0.0);
		} else {
			vec4 q = loose_turn[i];
			at = loose_turned(q, at - loose_mid[i].xyz) + loose_at[i].xyz;
			n = loose_turned(q, n);
			t = loose_turned(q, t);
			b = loose_turned(q, b);
			// faces that were hidden in the wall were baked black: out here they get what the thing had on the average
			light.gb = max(light.gb, vec2(floor(loose_mid[i].w) / 64.0, fract(loose_mid[i].w)) * min(1.0, 4.0 * loose_at[i].w));
			light.r = mix(light.r, max(light.r, 0.50 + 0.16 * n.y), loose_at[i].w);
		}
	}
}
