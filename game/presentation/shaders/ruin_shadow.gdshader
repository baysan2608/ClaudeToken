// Shadow of free-standing cover that has been hurt: a rough hull for every part (RuinField). Drawn into the shadow map only.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 ruin_at[64];
uniform vec4 ruin_place[64];
uniform vec4 ruin_turn[64];
uniform vec4 ruin_state[64];

void vertex() {
	int p = int(CUSTOM0.w + 0.5);
	vec4 q = normalize(ruin_turn[p]);
	vec3 v = VERTEX - ruin_at[p].xyz;
	v -= sign(v) * min(abs(v), vec3(0.07)) * ruin_place[p].w;             // a hull reaches over the hollows of the part and would shade them
	v.y -= 0.07 * ruin_state[p].z * step(ruin_state[p].z, 1.5) * step(0.0, v.y);
	VERTEX = ruin_state[p].w > 0.3 ? (v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v)) * ruin_state[p].w + ruin_place[p].xyz : vec3(0.0, -50.0, 0.0);
	VERTEX -= INV_VIEW_MATRIX[2].xyz * 0.08 * ruin_place[p].w;            // ... and stands a hand behind it, seen from the light: broken faces are rough
}
