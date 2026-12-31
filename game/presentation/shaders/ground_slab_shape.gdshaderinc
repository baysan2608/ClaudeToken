// The pieces of paving round a hole (GroundBreak), all of them one MultiMesh: a prism whose corners are in the instance, turned up about its outer edge.
// The whole pose follows from `pit_now` of its hole, so a slab costs the processor nothing.
//   instance basis and origin: six corners (x, z), counter-clockwise from above, the last one repeated if there are fewer
//   COLOR = angle (rad), hinge: direction outwards (rad) and its distance from the world's origin along it (m), floor y
//   INSTANCE_CUSTOM = hole, lean along the hinge (m per m), gap at the hinge (m), hop (0..1)
//   VERTEX.xy = corner, ring (0 face, 1 its worn edge, 2 below)    UV = side, part (0 face, 1 edge, 2 side, 3 underside)
uniform vec4 pit_now[7];             // of the hole: share of the angle, m thrown up, 0 = gone; the last: of what a sliding wall pushes before it
varying vec2 v_rest;                 // where on the floor it came from
varying float v_face;                // 1 on the face that was walked on
varying float v_deep;                // m under that face
varying vec3 v_wn;
varying flat float v_bow;             // 1: it stands before a sliding wall, freshly broken

vec2 slab_corner(mat4 m, int i) {
	i = i > 5 ? i - 6 : i;
	if (i == 0) return m[0].xy;
	if (i == 1) return vec2(m[0].z, m[1].x);
	if (i == 2) return m[1].yz;
	if (i == 3) return m[2].xy;
	if (i == 4) return vec2(m[2].z, m[3].x);
	return m[3].yz;
}

void vertex() {
	vec4 st = pit_now[int(INSTANCE_CUSTOM.x + 0.5)];
	v_bow = step(5.5, INSTANCE_CUSTOM.x);
	int c = int(VERTEX.x + 0.5);
	vec2 at = slab_corner(MODEL_MATRIX, c);
	vec2 mid = (slab_corner(MODEL_MATRIX, 0) + slab_corner(MODEL_MATRIX, 2) + slab_corner(MODEL_MATRIX, 4)) / 3.0;
	int s = int(UV.x + 0.5);
	vec2 along = slab_corner(MODEL_MATRIX, s + 1) - slab_corner(MODEL_MATRIX, s);
	vec2 side = length(along) > 0.001 ? normalize(vec2(along.y, -along.x)) : normalize(at - mid + 1e-4);
	side *= sign(dot(side, slab_corner(MODEL_MATRIX, s) - mid) + 1e-5);
	float ring = VERTEX.y;
	if (ring < 0.5) at += normalize(mid - at) * 0.016;
	float y = ring < 0.5 ? 0.0 : (ring < 1.5 ? -0.009 : -SLAB);
	v_rest = at;
	v_deep = y;
	v_face = UV.y < 0.5 ? 1.0 : (UV.y < 1.5 ? 0.9 : 0.0);
	vec3 n = UV.y < 0.5 ? vec3(0.0, 1.0, 0.0) : (UV.y < 1.5 ? normalize(vec3(side.x, 2.8, side.y)) : (UV.y < 2.5 ? vec3(side.x, 0.0, side.y) : vec3(0.0, -1.0, 0.0)));
	vec2 out_ = vec2(cos(COLOR.y), sin(COLOR.y));
	vec2 tan_ = vec2(-out_.y, out_.x);
	float a = COLOR.x * st.x;
	float ca = cos(a);
	float sa = sin(a);
	float lean = INSTANCE_CUSTOM.y * st.x;
	if (IN_SHADOW_PASS) {
		// Its shadow comes from the side that is turned away from the light. With the lit face in the shadow map as well, that one, tilted, is covered with a fine weave.
		vec3 up = vec3(out_.x * sa - tan_.x * lean * ca, ca, out_.y * sa - tan_.y * lean * ca);
		y = dot(up, INV_VIEW_MATRIX[2].xyz) > 0.0 ? -SLAB : 0.0;
	}
	float d = dot(at, out_) - COLOR.z;
	float t = dot(at - mid, tan_);
	vec2 turned = vec2(d * ca + y * sa, -d * sa + y * ca);
	vec3 w;
	w.xz = out_ * (COLOR.z + turned.x - INSTANCE_CUSTOM.z * st.x) + tan_ * dot(at, tan_);
	w.y = COLOR.w + turned.y + t * lean + st.y * INSTANCE_CUSTOM.w + 0.002;
	vec2 nn = vec2(dot(n.xz, out_), n.y);
	nn = vec2(nn.x * ca + nn.y * sa, -nn.x * sa + nn.y * ca);
	n = vec3(out_.x * nn.x, nn.y, out_.y * nn.x) + vec3(tan_.x, 0.0, tan_.y) * (dot(n.xz, tan_) - lean * nn.y);
	if (st.z < 0.004) w = vec3(0.0, -60.0, 0.0);
	v_wn = normalize(n);
	v_world = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * v_wn);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_lamp = lamp_color * env_flicker(TIME);
}
