#include "jarvis_metal.gdshaderinc"

// The three tracks have different topology but share a frame with their
// physical rails, edge currents and orbiting particulate matter.
uniform vec3 axes[3];
uniform vec4 ports[3];
uniform float spin;

float route_level(int i) {
	return ports[i / 4][i % 4];
}

vec3 pose(vec3 v, int id) {
	v.xz = turn(axes[id].y) * v.xz;
	v.yz = turn(axes[id].x) * v.yz;
	v.xy = turn(axes[id].z) * v.xy;
	return v;
}

float assemble(int id) {
	float delay = id == 0 ? 0.47 : (id == 1 ? 0.61 : 0.54);
	float u = smoothstep(delay, delay + 0.32, deployment);
	return u + (1.0 - u) * sin(PI * u) * 0.37 + 0.026 * bell((deployment - delay - 0.32) / 0.051);
}

// The closed track has one half twist. The sensor arc follows the pointer,
// while the articulated third track shares a plane with the tool sockets.
vec3 path(int id, float a, vec2 offset) {
	float t = motion.y;
	float free = 1.0 - form.w;
	float radial;
	float z;
	if (id == 0) {
		float phase = a * 2.0 + t * 0.44;
		float wave_r = sin(phase + 0.45 * cos(3.0 * a + t * 0.41));
		radial = 1.045 + (0.098 + 0.066 * form.x) * wave_r * free;
		z = 0.18 * sin(2.0 * a - 0.57 * t) * free;
		radial -= 0.13 * form.z;
		offset = turn(0.5 * a + t * 0.36) * offset;
	} else if (id == 1) {
		radial = 1.243 + 0.018 * cos(3.0 * a + 0.39 * t) * free;
		z = (0.073 + 0.073 * form.x) * sin(3.0 * a + 0.29 * t) * free;
	} else {
		radial = 1.137 + 0.029 * sin(3.0 * a - 0.3 * t) * free + 0.04 * form.z;
		z = (0.16 * sin(a * 3.0 + 0.26 * t) + 0.04 * sin(6.0 * a)) * (1.0 - form.z) * free;
	}
	// The three independent tracks interlock around a six-lobed seal.
	if (form.w > 0.0 && behavior.z > 0.5) {
		float phase = a * 3.0 + float(id) * TAU / 3.0;
		float lock = smoothstep(0.18, 1.0, form.w);
		radial = mix(radial, 1.038 + 0.178 * cos(phase), lock);
		z = mix(z, 0.092 * sin(phase), lock);
	} else if (form.w > 0.0 && behavior.z < -0.5) {
		// Three pieces of the outer track slip out of register on a fault.
		float fault = smoothstep(0.13, 0.86, form.w);
		float split = 3.0 * a + float(id) * 0.42;
		radial -= (0.091 + 0.078 * sin(split)) * fault;
		z += 0.173 * cos(split) * fault;
	} else if (form.w > 0.0) {
		// Stop the three rails in sequence, nest them around the iris.
		float start = float(id) * 0.13;
		float brake = smoothstep(start, start + 0.74, form.w);
		radial = mix(radial, 0.714 + 0.075 * float(id), brake);
		z *= 1.0 - brake;
	}
	float unfold = assemble(id);
	vec3 p = vec3((radial + offset.x) * polar(a + 1.7 * (1.0 - unfold)), z + offset.y);
	p = pose(p, id);
	float r = length(p);
	float over = max(r - 1.245, 0.0);
	p *= 1.0 - sq(over) / ((over + 0.081) * max(0.001, r));
	p *= max(0.0001, unfold);
	// A steeply inclined track may pass in front of the shutter, never
	// across its pupil. Ease it around the projected rim in camera space.
	float rho = length(p.xy);
	float radius = 0.93 * optics.x * (1.0 - p.z / camera_distance);
	float overlap = max(0.0, radius + 0.052 - rho);
	p.xy *= 1.0 + smoothstep(0.1, 0.36, p.z) * sq(overlap) / ((overlap + 0.052) * max(0.001, rho));
	return p;
}

float crest(int id, float a) {
	float speed = id == 0 ? 0.72 : (id == 1 ? -0.46 : -0.86);
	float x = a - speed * motion.y + float(id) * 1.8;
	return exp2(-12.0 * (1.0 - cos(2.0 * x))) + 0.32 * exp2(-2.6 * (1.0 - cos(2.0 * x + speed)));
}

vec3 track_color(int id, float a) {
	float factor = 0.46 + 0.46 * sin(a * 3.0 + motion.y * 0.55 + float(id));
	vec3 tint = mix(COBALT, primary.rgb, factor);
	if (id == 2) {
		float work = 0.26 * form.z;
		for (int j = 0; j < 12; ++j) {
			float phi = spin + float(j) * (TAU / 12.0);
			work += route_level(j) * exp2(-11.0 * (1.0 - cos(a - phi)));
		}
		tint = mix(tint, GOLD, saturate(work));
	}
	return mix(tint, mix(primary.rgb, CHAMPAGNE, id == 2 ? 0.62 : 0.0), form.w);
}

// Wisps orbit the mechanical centerline and share its velocity. The band widens
// behind a bright crest and narrows as the tracks settle at the end of a run.
vec2 wake(int id, float a, vec2 seed) {
	float t = motion.y;
	float breeze = sin(2.0 * a - 0.54 * t + 0.33 * sin(t * 0.7 + a));
	float wind = 3.0 * a + seed.x * TAU + 0.62 * t;
	float max_width = id == 1 ? 0.045 : 0.134;
	float width = (0.026 + max_width * (0.53 + 0.47 * breeze)) * (0.29 + 0.71 * seed.y);
	return width * polar(wind) * (1.0 - 0.81 * form.w);
}
