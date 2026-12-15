shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"
#include "Flight.gdshaderinc"

// Corresponds to Ink in PhoenixPlumage.gd.
const int PRIMARY = 0;
const int COVERT = 1;
const int PLUME = 2;
const int SILK = 3;
const int BLADE = 4;
const int JEWEL = 5;
const int FACE = 6;
const int EYE = 7;
const int IRIS = 8;

varying flat int kind;
varying flat float heat;
varying flat float seed;
varying float reveal;
varying float sheen;
varying vec3 surface;

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	heat = COLOR.g;
	seed = COLOR.b;
	vec2 pose = VERTEX;
	float reach = length(pose * vec2(0.0015, 0.00165));
	float lag = CUSTOM0.x == TAIL ? 0.27 * smoothstep(0.0, 350.0, -pose.y) : 0.0;
	reveal = smoothstep(0.56, 1.06, finish - 0.45 * reach - seed * 0.095);
	reveal *= 1.0 - smoothstep(3.29, 3.58, finish - lag);
	sheen = 0.34 * sin(pose.x * 0.021 + pose.y * 0.012 - finish * 3.44);
	sheen += 0.75 * bell((reach - (finish - 0.84) * 1.23) * 5.0);
	surface = project_plume(pose, CUSTOM0, finish);
	VERTEX = surface.xy;
}

vec3 enamel(float t) {
	vec3 dark = night ? vec3(0.021, 0.058, 0.142) : vec3(0.025, 0.124, 0.203);
	vec3 body = night ? vec3(0.006, 0.341, 0.429) : vec3(0.024, 0.40, 0.455);
	vec3 edge = night ? vec3(0.26, 0.962, 0.887) : vec3(0.12, 0.702, 0.585);
	return mix(mix(dark, body, smoothstep(0.1, 0.62, t)), edge, smoothstep(0.51, 1.0, t));
}

void fragment() {
	float edge = min(1.0, abs(UV.x));
	float u = clamp(UV.x, -1.0, 1.0);
	float t = UV.y;
	float aa = max(0.001, fwidth(UV.x));
	float ridge = bell(u * 18.0);
	float rim = smoothstep(0.84, 1.0, edge);
	float tip = smoothstep(0.61, 1.0, t);
	float arch = pow(max(0.0, sin(t * PI)), 0.44);
	float line = t - (edge - 0.23 * u * u) * 0.124 * arch;
	float etch = sin(line * 286.0 + 3.5 * seed);
	float barb = 0.5 + 0.5 * etch;
	float shaft = (1.0 - smoothstep(0.002, max(0.041, aa), edge)) * 0.62;
	// Recover the changing surface normal from the projected depth. The two
	// vanes meet at a shallow ridge along the rachis.
	vec3 dx = dFdx(surface);
	vec3 dy = dFdy(surface);
	vec3 n = cross(dx, dy);
	n = normalize(n * sign(n.z) + vec3(0.0, 0.0, 0.0001));
	vec3 crosswise = normalize(dx * dFdx(UV.x) + dy * dFdy(UV.x) + vec3(0.00001));
	n = normalize(n + crosswise * (u * 0.31 + sign(u) * 0.21 + 0.033 * etch));
	vec3 lamp = normalize(vec3(moon_center() - surface.xy, 553.0 - surface.z));
	vec3 half_ray = normalize(lamp + vec3(0.0, 0.0, 1.0));
	float reflection = clamp(dot(n, half_ray), 0.0, 1.0);
	float glint = pow(reflection, 38.0);
	float key = clamp(dot(n, lamp), 0.0, 1.0);
	float facet = 0.52 * (key - 0.49) + 0.08 * u + 0.04 * step(0.0, u);
	float value = 0.14 + facet + heat * 0.26 + 0.36 * t + 0.09 * barb + sheen * 0.41 + 0.082 * seed;
	vec3 ink = mix(enamel(value), gold(value), smoothstep(0.30, 0.82, heat));
	float shine = max(shaft, rim * 0.92);
	float opacity = 1.0;
	if (kind == PRIMARY || kind == PLUME) {
		float streak = smoothstep(0.75, 1.0, barb);
		float pattern = 0.24 * streak + 0.25 * smoothstep(0.0, 0.75, edge);
		ink = mix(ink, gold(value + 0.09), smoothstep(0.61, 0.99, t) + 0.24 * pattern);
		shine += pattern * 0.53;
		opacity = 0.87 + 0.13 * streak;
		if (kind == PLUME) {
			float d = length(vec2(u * 1.30, (t - 0.78) * 10.5));
			ink = mix(ink, enamel(0.52 + 0.32 * d), 1.0 - smoothstep(0.64, 0.83, d));
			shine += 0.96 * bell((d - 0.83) * 9.0) + 0.7 * bell(d * 3.1);
		}
	} else if (kind == COVERT) {
		shine += 0.28 * bell((line - 0.76) * 20.0);
	} else if (kind == FACE) {
		ink = gold(0.85 + 0.13 * u - 0.34 * edge + 0.07 * barb);
		shine = 0.72 * rim;
	} else if (kind == SILK) {
		ink = gold(0.75 + 0.27 * sin(7.2 * t - finish * 3.4 + seed * 4.1));
		shine = 0.19 + 0.46 * ridge;
		opacity = 0.46 + 0.54 * arch;
	} else if (kind == BLADE) {
		shine = 0.38 * ridge + rim;
	} else if (kind == IRIS) {
		// Reconstruct a radial iris inside the almond-shaped eyelids.
		vec2 q = vec2((t - 0.55) * 3.43, u * arch);
		float r = length(q);
		float pupil = 1.0 - smoothstep(0.41, 0.59, r);
		float spokes = 0.08 * sin(14.0 * atan(q.y, q.x + 0.001));
		vec3 iris = mix(enamel(0.61 + spokes), gold(0.93 + spokes), smoothstep(0.47, 0.81, r));
		float ring = 1.0 - smoothstep(0.85, 1.11, r);
		ink = mix(vec3(0.05, 0.07, 0.11), iris, ring * (1.0 - pupil));
		shine = 0.18 * rim + 0.54 * bell((r - 0.88) * 11.0);
	} else if (kind == JEWEL) {
		ink = gold(1.0);
		shine = 0.0;
	} else if (kind == EYE) {
		ink = vec3(0.044, 0.053, 0.094);
		shine = 0.0;
	}
	ink = mix(ink, gold(0.87 + 0.18 * sheen + 0.11 * tip), clamp(shine, 0.0, 1.0));
	if (kind <= PLUME) {
		vec3 highlight = mix(gold(0.91), vec3(1.0, 0.983, 0.87), night ? 0.80 : 0.33);
		ink = mix(ink, highlight, glint * (0.47 + 0.27 * ridge + 0.14 * barb));
		ink *= 0.77 + 0.23 * smoothstep(0.04, 0.61, t);
	}
	float cover = 1.0 - smoothstep(1.0 - aa * 0.60, 1.0 + aa * 0.60, abs(UV.x));
	cover *= min(1.0, 1.96 / aa);
	COLOR = vec4(ink, opacity * reveal * cover);
}
