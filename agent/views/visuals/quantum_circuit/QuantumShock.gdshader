shader_type canvas_item;
render_mode unshaded;

// Distances are in dial radii, age is in seconds from ignition. This pass
// has no screen texture and only runs in the local rect during the finale.
uniform vec2 origin;
uniform vec2 span;
uniform float pixel;
uniform float aperture;
uniform vec2 meter;
uniform vec4 accent : source_color;
uniform vec4 spectral : source_color;
uniform vec4 result : source_color;
uniform vec4 glint : source_color;
uniform vec4 surface : source_color;
uniform bool light_mode;
uniform float age;
uniform float charge;
uniform float pinch;
uniform float flash;
uniform float settle;
uniform float tilt;
uniform vec4 fronts;

float falloff(float d, float w) {
	float s = d / w;
	return 1.0 / (1.0 + s * s);
}

// Each angular cell owns one particle. Tangential width stays in pixels
// while its radial trail changes length with its velocity.
float ejecta(float r, float a, float px, float count, float seed, bool inward) {
	float cell = (a + seed) * count / TAU;
	float id = mod(floor(cell), count);
	vec3 randoms = fract(sin(vec3(37.78, 21.07, 89.04) * id + seed) * vec3(1361.0, 2789.0, 1123.0));
	float v = (fract(cell) - 0.5 - (randoms.x - 0.5) * 0.62) * TAU * r / count;
	float t = inward ? (age + 0.77 - randoms.x * 0.31) / 0.49 : (age - randoms.x * 0.095) / 0.82;
	float life = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.45, 1.0, t));
	t = clamp(t, 0.0, 1.0);
	float speed = 0.84 + 2.06 * randoms.y;
	float radius = inward ? aperture + speed * (1.0 - t * t) : 0.38 + speed * t * (2.0 - t);
	float d = (radius - r) * (inward ? -1.0 : 1.0);
	float w = max(0.0035, px * (0.62 + randoms.z * 0.50));
	float trail = 0.014 + (inward ? t : 1.0 - t) * speed * 0.057;
	float point = falloff(d, w * 1.7) + 0.64 * falloff(d, trail) * smoothstep(-w, w, d);
	return point * falloff(v, w) * life * (0.25 + randoms.z);
}

// A blue leading edge, a hot crest and torn sheets of luminous gas.
// The angular field is continuous across the polar seam. Fine ripples
// are attenuated on small dials to keep moving arcs from shimmering.
vec3 shock(float r, float a, float px) {
	float t = age;
	float detail = 1.0 - smoothstep(0.009, 0.026, px);
	float billow = sin(7.0 * a + t * 3.0) + 0.57 * sin(13.0 * a - t * 4.0);
	float curl = sin(19.0 * a + billow * 2.3 - t * 4.0);
	float grain = sin(37.0 * a + 1.83 * curl + t * 5.0) * detail;
	float drift = billow + 0.56 * curl + 0.23 * grain;
	float breakup = smoothstep(0.52, 2.65, fronts.x);
	float d = r - fronts.x - (0.004 + 0.023 * breakup) * drift;
	float hot = 0.5 + 0.5 * cos(4.0 * a + 1.6 * billow - t * 3.0);
	float lobe = 0.52 + 0.48 * cos(3.0 * a - 0.8 * drift - t * 2.1);
	float edge = max(0.0055, px * 1.08);
	float blade = falloff(d, edge) * (0.36 + 1.94 * hot * hot);
	float rim = falloff(d - 0.023 - 0.011 * curl, max(0.005, px));
	float film = falloff(d + 0.025, 0.054);
	float depth = max(0.0, -d);
	float cavity = smoothstep(0.0, 0.025, depth) * exp(-depth * 5.9);
	float twist = 28.0 * depth + 2.6 * drift + 1.1 * sin(9.0 * a - 22.0 * depth + t * 4.0);
	float eddies = 0.5 + 0.5 * cos(twist + 0.67 * sin(3.0 * twist + 2.0 * curl));
	float threads = 0.5 + 0.5 * cos(3.6 * twist + 5.0 * grain + 1.2 * curl);
	float folds = eddies * eddies * (0.62 + 0.38 * threads) * cavity;
	float veil = 0.16 * falloff(d, 0.16) + 0.87 * folds + 0.26 * film;
	float blue = (1.29 * rim + 0.42 * film + 0.51 * cavity) * (0.45 + 0.55 * hot);
	vec3 light = vec3(veil, blue, blade + folds * hot * 1.27) * fronts.y;
	light *= (0.52 + 0.73 * lobe) * (1.0 - smoothstep(0.48, 0.86, abs(d)));
	float echo = r - fronts.z + 0.022 * drift;
	float arcs = 0.5 + 0.5 * sin(5.0 * a - t * 6.0 + 0.58 * billow);
	light += vec3(0.40 * falloff(echo, 0.09), 0.53 * falloff(echo + 0.04, edge),
		0.83 * falloff(echo, edge) * arcs) * fronts.w * (1.0 - smoothstep(0.25, 0.46, abs(echo)));
	return light;
}

// The last four currents tension the glass from the outside in. A rotating
// caustic contracts to the pupil and vanishes as the pressure is released.
vec3 implosion(float r, float a, float px) {
	float t = clamp((age + 0.39) / 0.37, 0.0, 1.0);
	float envelope = smoothstep(0.0, 0.29, t) * (1.0 - smoothstep(-0.018, 0.025, age));
	float sink = t * (0.26 + t * 0.74);
	float radius = mix(1.11, aperture + 0.052, sink);
	float angle = a - 1.34 * sink + 2.4 * (r - radius);
	float key = 0.5 + 0.5 * sin(4.0 * angle + 0.72);
	float crest = key * key * key;
	float d = r - radius - 0.044 * (1.0 - sink) * sin(4.0 * angle - 0.34);
	float edge = falloff(d, px) * (0.32 + 1.75 * crest);
	float filament = falloff(d - 0.027 - 0.036 * key, px) * (0.25 + 0.63 * crest);
	float haze = falloff(d, 0.054) * (0.13 + 0.72 * crest);
	float knot = falloff(d, 2.6 * px) * pow(crest, 9.0);
	return vec3(0.69 * haze, filament + 0.42 * haze, edge + 2.53 * knot) * envelope;
}

// Light shafts are fixed in angle and unfurl as the pressure front opens.
vec3 ignition(vec2 p, float r, float a, float px) {
	// Below the resolution of a spoke, blend it into the broad skylight.
	float detail = smoothstep(17.0, 98.0, r / px);
	float fan = 0.5 + 0.5 * sin(a * 27.0 + 3.7 * sin(11.0 * a) + 1.6 * cos(19.0 * a));
	float ribs = pow(fan, 5.0) + 0.28 * pow(0.5 + 0.5 * cos(53.0 * a + 2.4 * fan), 4.0);
	float broad = 0.5 + 0.5 * sin(a * 11.0 - 2.0 * cos(3.0 * a));
	ribs = mix(0.12 + 0.5 * broad * broad, ribs, detail);
	float lobe = 0.5 + 0.5 * cos(a * 4.0 + 1.43 * sin(a * 3.0));
	float range = 1.23 + 0.80 * lobe + 2.6 * age;
	float rays = ribs * falloff(r - aperture, 0.63) * (1.0 - smoothstep(0.42, range, r));
	rays *= 0.46 + 1.21 * lobe;
	float flare = falloff(p.y, max(0.005, 0.91 * px)) * falloff(p.x, 1.61);
	float fringe = falloff(abs(p.y) - 0.035, max(0.004, 0.67 * px)) * falloff(p.x, 1.12);
	float streak = falloff(p.y, 0.055) * falloff(p.x, 1.59);
	float cone = falloff(p.y + 0.36 * p.x, 0.017) * falloff(p.x, 1.15);
	float glow = falloff(r - aperture, 0.40);
	float bloom = glow * glow * (0.75 + 0.25 * lobe);
	float iris = falloff(r - aperture - 0.055, px * 1.43);
	float taper = 1.0 - smoothstep(1.74, 4.25, abs(p.x));
	vec3 lens = vec3(0.57 * streak, 0.90 * fringe + streak + 0.55 * cone, 2.67 * flare) * taper;
	vec3 nova = vec3(0.44 * glow + rays * 0.72, 0.66 * glow + rays * 0.48, 1.23 * bloom + 1.14 * rays + 1.13 * iris);
	nova *= 1.0 - smoothstep(1.04, 2.63, r);
	return (lens + nova) * flash;
}

// Release a thin sheet in the plane of the existing orbital belt. The
// far side is occluded by the sphere. The nearer edge crosses over the glass.
vec3 equator(vec2 p, float r, float px) {
	float t = clamp((age - 0.17) / 0.53, 0.0, 1.0);
	vec2 axis = vec2(cos(tilt), sin(tilt));
	vec2 q = vec2(dot(p, vec2(axis.x, -axis.y)), dot(p, axis.yx));
	float radius = 1.32 + 2.55 * t * (2.0 - t);
	float y = q.y * 3.75;
	float projected = length(vec2(q.x, y));
	float width = length(vec2(q.x, y * 3.75)) / max(0.001, projected);
	float d = (projected - radius) / max(width, 1.0);
	float near_side = smoothstep(-0.12, 0.12, q.y);
	float visible = mix(smoothstep(0.69, 0.79, r), 1.0, near_side);
	float power = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.23, 1.0, t));
	power *= visible * (0.38 + 0.62 * near_side);
	float tangent = falloff(q.y, 0.19);
	float thread = falloff(d, 0.98 * px) + 0.29 * falloff(d + 0.047, px);
	float haze = falloff(d + 0.035, 0.087);
	float edge = falloff(d - 0.018, max(0.004, px));
	float jet = falloff(abs(q.x) - radius, 0.085) * tangent;
	float tip = falloff(q.y, 0.012) * falloff(abs(q.x) - radius, 0.48);
	return vec3(0.33 * haze + 0.65 * jet, 0.58 * edge + 0.47 * haze + 0.71 * tip,
		thread * (0.81 + 1.25 * tangent) + 0.93 * jet + 0.61 * tip) * power;
}

void fragment() {
	vec2 p = UV * span - origin;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float px = max(pixel * 0.76, 0.0035);
	float detail = 1.0 - smoothstep(0.012, 0.035, pixel);
	vec3 light = vec3(0.0);
	float shadow = 0.0;
	if (charge > 0.0) {
		float focus = max(charge, pinch) * (1.0 - smoothstep(0.0, 0.05, age));
		float arc = a + 0.42 * r + 0.87 * age;
		float inflow = ejecta(r, arc, px, 113.0, 1.17, true) * detail;
		float lens = falloff(r - aperture - 0.035, 0.042);
		float glimmer = falloff(p.y, px * 1.32) * falloff(p.x, 0.75);
		light = vec3(0.15 * lens, inflow + 0.29 * lens, 1.71 * inflow + pinch * (0.42 * lens + 0.34 * glimmer)) * focus;
		if (age > -0.39 && age < 0.025) {
			light += implosion(r, a, px) * detail;
		}
		shadow = pinch * 0.48 * smoothstep(aperture + 0.11, aperture + 0.54, r) * (1.0 - smoothstep(1.16, 2.06, r));
	}
	if (age >= 0.0) {
		if (flash > 0.0) {
			light += ignition(p, r, a + 0.28 * age * (1.0 - r), px);
		}
		if (abs(r - fronts.x) < 0.86 || abs(r - fronts.z) < 0.46) {
			light += shock(r, a, px);
		}
		if (age > 0.17 && age < 0.70) {
			light += equator(p, r, px) * detail;
		}
		float particles = ejecta(r, a, px, 131.0, 2.6, false);
		particles += 0.74 * ejecta(r, a, px, 71.0, 0.73, false);
		light += vec3(0.39, 0.56, 1.51) * particles * detail;
	}
	float total = dot(light, vec3(1.0));
	vec3 hue = mix(accent.rgb, result.rgb, settle);
	vec3 edge = mix(spectral.rgb, result.rgb, settle * 0.65);
	float gain = mix(0.46, 1.0, detail);
	float exposure = 1.0 - exp(-gain * total * (light_mode ? 0.67 : 1.19));
	vec3 tint = mix(hue, edge, light.y / max(0.0001, light.x + light.y));
	vec3 white = light_mode ? mix(edge, glint.rgb, 0.49) : mix(glint.rgb, vec3(1.0), 0.86);
	float shine = light.z / max(0.0001, total);
	float shoulder = 1.0 - exp(-0.61 * light.z);
	vec3 rgb = mix(tint, white, mix(shine, 1.0, shoulder));
	float opacity = shadow * (1.0 - exposure) + exposure;
	rgb = mix(surface.rgb, rgb, exposure / max(opacity, 0.0001));
	// Protect the badge, the output socket and the edge of the chat overlay.
	vec2 margin = min(UV, 1.0 - UV) * span;
	float boundary = smoothstep(0.0, 0.39, min(margin.x, margin.y));
	float mask = smoothstep(aperture - 0.009, aperture + 0.046, r);
	if (light_mode) {
		mask *= 1.0 - 0.28 * flash;
	}
	float socket = length(p - vec2(meter.x, 0.0)) - meter.y;
	mask *= 1.0 - smoothstep(0.22, 0.46, age) * (1.0 - smoothstep(-3.0 * pixel, 12.0 * pixel, socket));
	COLOR = vec4(rgb, opacity * mask * boundary * COLOR.a);
}
