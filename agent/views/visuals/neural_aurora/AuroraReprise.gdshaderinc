// An earlier composition, re-rendered at its own local time. The same
// viewport serves both the passage and the recollection, never recursively.
uniform sampler2D beyond : repeat_disable, filter_linear;
uniform int echo_kind;
uniform float echo_weight;

const int MOONGLASS = 1;
const int UNDERCURRENT = 2;
const int CABIN = 3;
const int ORBIT = 4;
const int GEM = 5;
const int IMPRINT = 6;

// The flock covers a central rectangle in panoramic and very tall windows.
// Feather the edge of the clustered wings and their reflection together.
float imprint_aperture(vec2 p) {
	vec2 distance_to_center = abs(p) / min(extent, vec2(1.75));
	float width = 0.024 + 0.113 * smoothstep(1.75, 2.37, max(extent.x, extent.y));
	return 1.0 - smoothstep(0.5 - width, 0.5, max(distance_to_center.x, distance_to_center.y));
}

// Each location has a time to settle and a time to lift off. The wing
// trajectories and their reflected light use the same advancing front.
vec2 imprint_times(vec2 p) {
	vec2 q = p / min(extent, vec2(1.75));
	float angle = TAU * voyage.z;
	vec2 axis_uv = turn(angle) * q;
	float x = axis_uv.x;
	float y = axis_uv.y;
	float r = length(q);
	float a = r * 1.72;
	float b = 0.5 + y;
	if (staging == 1 || staging == 5) {
		a = 0.5 + x + 0.096 * sin(y * 16.0);
		b = 1.0 - r * 1.71;
	} else if (staging == 2 || staging == 6) {
		a = abs(x) * 1.8;
		b = 0.5 - y + 0.08 * cos(x * 15.0);
	} else if (staging == 3 || staging == 7) {
		a = r * 1.48 + 0.31 * sin(21.0 * r + angle);
		b = 0.5 + x;
	}
	if (staging >= 4) {
		a = 1.0 - a;
		b = 1.0 - b;
	}
	return vec2(0.323, 0.558) + vec2(0.121, 0.105) * clamp(vec2(a, b), 0.0, 1.0);
}

// Decode the straight-alpha view back into the stage's emitted light.
vec3 recall(vec2 p) {
	vec2 uv = vec2(0.5) + p / extent;
	vec4 frame = textureLod(beyond, uv, 0.0);
	float inside = 1.0 - smoothstep(0.483, 0.5, max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
	return -log(max(vec3(0.03), 1.0 - frame.rgb * frame.a)) * inside;
}

vec3 beneath(vec3 lake, vec2 p, float d, float slope, float t) {
	float height = max(0.19, 0.5 * extent.y - shoreline());
	float u = d / height;
	vec2 center = vec2(-0.271 * mirror_x() * sin(0.497 * t + 2.71 * voyage.z), 0.472);
	vec2 q = vec2(p.x - center.x, (u - center.y) * 0.971);
	q.x += 0.014 * sin(31.0 * d + 3.61 * t);
	q.y += 0.061 * slope + 0.01 * sin(q.x * 33.0 - 3.71 * t);
	vec3 memory = recall(q * (0.813 + 0.036 * cos(t)));
	float veil = smoothstep(0.037, 0.213, u) * (1.0 - smoothstep(0.823, 1.0, u));
	veil *= 1.0 - smoothstep(0.387, 0.826, abs(q.x));
	vec3 caustic = mix(vec3(0.263, 0.774, 1.0), vec3(1.0, 0.81, 0.36), voyage.z);
	float shiver = noise(q * vec2(21.3, 178.2) + slope * 3.1 - vec2(t, t * 2.76));
	vec3 ghost = memory * (0.689 + 0.43 * caustic) * (0.341 + 0.331 * shiver + 0.347 * slope);
	return mix(lake, lake * 0.493 + ghost, veil * echo_weight);
}
