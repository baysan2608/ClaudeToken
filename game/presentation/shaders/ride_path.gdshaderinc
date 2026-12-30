// The way of a ride (vfx/ride_fx.gd): places on the floor STEP apart, the last one where the rider is now, each with the direction he had there.
// Everything a ride leaves or stands on is laid along this line, so it follows the curve whatever its shape.
const int SPOTS = 32;
uniform vec4 spot[32];          // xyz world, w = s of `now` at which he passed
uniform vec4 way[32];           // x, z of his direction, z = how hard he turned (-1 .. 1, + to the left), w = 1 on stone, 0 over the pool
uniform vec4 tip;               // the last place: where the rider is now (in the arrays it is not kept)
uniform vec4 tip_way = vec4(0.0, 0.0, 0.0, 1.0);
uniform int spots = 2;
uniform float reach = 0.0;      // m between the last but one and the last
uniform float ridden = 0.0;     // m in all
uniform float now = 0.0;

struct Way {
	vec3 at;
	vec3 dir;
	vec3 right;
	float turn;
	float stone;
	float age;
	float m;        // m from the start
};

// f: 0 the first place .. spots - 1 the rider
Way way_at(float f) {
	Way o;
	f = clamp(f, 0.0, float(spots - 1));
	int i = clamp(int(floor(f)), 0, max(spots - 2, 0));
	int j = min(i + 1, spots - 1);
	float t = f - float(i);
	float t2 = t * t;
	float t3 = t2 * t;
	vec4 sj = j == spots - 1 ? tip : spot[j];
	vec4 wj = j == spots - 1 ? tip_way : way[j];
	vec3 a = spot[i].xyz;
	vec3 b = sj.xyz;
	vec3 da = vec3(way[i].x, 0.0, way[i].y);
	vec3 db = vec3(wj.x, 0.0, wj.y);
	float l = distance(a, b);
	o.at = a * (2.0 * t3 - 3.0 * t2 + 1.0) + da * l * (t3 - 2.0 * t2 + t) + b * (3.0 * t2 - 2.0 * t3) + db * l * (t3 - t2);
	o.dir = normalize(mix(da, db, t) + vec3(1e-5, 0.0, 0.0));
	o.right = cross(o.dir, vec3(0.0, 1.0, 0.0));
	o.turn = mix(way[i].z, wj.z, t);
	o.stone = mix(way[i].w, wj.w, t);
	o.age = max(now - mix(spot[i].w, sj.w, t), 0.0);
	return o;
}

// `back` m behind the rider (before him if it is negative: straight on)
Way way_behind(float back, float step_m) {
	float b = clamp(back, 0.0, ridden);
	float last = float(spots - 1);
	float f = b < reach ? last - b / max(reach, 1e-3) : last - 1.0 - (b - reach) / step_m;
	Way o = way_at(f);
	o.at -= o.dir * (back - b);
	o.m = ridden - back;
	return o;
}
