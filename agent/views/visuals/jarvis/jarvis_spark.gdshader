shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_current.gdshaderinc"

varying vec3 tint;
varying float strength;

void vertex() {
	int id = int(INSTANCE_CUSTOM.x);
	vec3 seed = INSTANCE_CUSTOM.yzw;
	float u = seed.x;
	float time = motion.y;
	float scale = max(0.81, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 900.0);
	float pixel = (2.0 * camera_distance / PROJECTION_MATRIX[1][1]) / VIEWPORT_SIZE.y;
	float a = u * TAU;
	vec3 p;
	float head;
	vec3 tangent;
	float size;
	float tail;
	if (id == 3) {
		// A deep, sparse shell of grit. Its velocity and parallax depend on
		// distance. The leading few specks pass close to the objective.
		float z = 1.84 * seed.y - 1.0;
		a += time * (0.052 + 0.079 * seed.z) * sign(z);
		float r = 0.49 + 0.74 * sqrt(seed.z);
		p = vec3(polar(a) * r, z);
		p.xy *= 1.0 - z * 0.204;
		p.xy += activity.xy * 0.049 * z;
		head = sq(0.5 + 0.5 * sin(seed.z * 67.0 + motion.x * 1.74));
		size = (0.29 + 0.67 * seed.y * head) * smoothstep(0.26, 0.95, deployment);
		tail = 0.1;
		tangent = vec3(-sin(a), cos(a), 0.0);
		tint = mix(COBALT, ICE, 0.31 + seed.y * 0.51);
		strength = (0.22 + 0.45 * head) * (0.26 + 0.67 * seed.y);
	} else {
		float speed = id == 0 ? 0.72 : (id == 1 ? -0.46 : -0.86);
		a = a * (id == 0 ? 2.0 : 1.0) + time * speed * (0.72 + 0.41 * seed.z);
		vec2 lane = wake(id, a, seed.yz);
		float spread = 0.67 + 1.14 * seed.z;
		p = path(id, a, lane * spread);
		vec3 ahead = path(id, a + 0.004, wake(id, a + 0.004, seed.yz) * spread);
		tangent = safe_unit(ahead - p);
		head = crest(id, a + seed.y * 0.5);
		float reveal = assemble(id);
		float twinkle = 0.5 + 0.5 * sin(17.0 * a + 21.0 * seed.y + 2.5 * time);
		size = (0.41 + 0.74 * pow(seed.y, 5.0) + 0.34 * head) * smoothstep(0.28, 0.92, reveal);
		size *= 0.74 + 0.36 * twinkle;
		tail = (0.084 + 0.56 * head) * scale + 8.5 * (1.0 - reveal);
		tint = mix(track_color(id, a), GOLD, smoothstep(0.84, 0.96, seed.z));
		strength = (0.61 + 0.37 * twinkle + head) * (0.4 + 0.61 * depth_light(p));
	}
	size *= scale * pixel * (1.0 - 0.5 * form.w);
	VERTEX = p + (VERTEX + tangent * (tail * dot(tangent, VERTEX))) * size;
}

void fragment() {
	float glint = sq(saturate(dot(normalize(NORMAL), VIEW)));
	vec3 color = tint * (0.78 + 0.39 * glint) + ICE * (0.36 * glint);
	ALBEDO = light_theme ? tint * (0.21 + 0.35 * strength) : finish_light(color * strength);
}
