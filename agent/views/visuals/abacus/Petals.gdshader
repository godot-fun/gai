shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://agent/views/visuals/abacus/Metal.gdshaderinc"
#include "res://agent/views/visuals/abacus/StrikeLight.gdshaderinc"

// A pair of repoussé leaves behind each rod. The two mirrored halves of a
// petal meet between neighbouring rods just before the brass clasp shuts.
uniform vec4 curvature;
uniform vec4 arrest_cue;
uniform float phase;
uniform float assembly;
uniform vec3 pulse;
uniform float flare;
varying float open;
varying float sector;
varying vec3 plate;

vec3 leaf(vec2 uv, float x, float spread) {
	float t = uv.y;
	float u = uv.x * 2.0 - 1.0;
	float y = mix(2.94, -2.94, t);
	float s = clamp((t - 0.35374) * 1.547, 0.0, 1.0);
	float face = 1.0 - abs(u);
	float ridge = pow(max(0.0, sin(PI * s)), 0.63);
	float height = 0.19 * cos(face * 5.83) * ridge + 0.081 * cos(18.0 * face) * ridge;
	float lift = 0.24 * (1.0 - face * face) + 0.14 * sin(t * PI) - 0.87;
	// The leaves concertina into narrow blades behind the rods.
	float pivot = x + 0.5 * u * spread;
	float a = curvature.x * pivot;
	float half_sine = sin(a * 0.5);
	float r = curvature.y - y;
	return vec3(r * sin(a), y + 2.0 * half_sine * half_sine * r - curvature.z, lift + height - abs(u) * (1.0 - spread) * 0.62);
}

void vertex() {
	sector = float(INSTANCE_ID) - 4.0;
	float delay = 0.056 * abs(sector);
	float deploy = smoothstep(-1.08 + delay, -0.664 + delay, strike_light.z);
	float drive = strike_light.w * (1.0 - smoothstep(1.3, 1.9, strike_light.z));
	open = mix(smoothstep(0.065, 0.83, curvature.w), deploy, drive);
	float reveal = smoothstep(0.17, 0.93, assembly);
	float width = open * reveal;
	plate = leaf(UV, sector, width);
	vec3 du = leaf(UV + vec2(0.001, 0.0), sector, width) - plate;
	vec3 dv = leaf(UV + vec2(0.0, 0.001), sector, width) - plate;
	NORMAL = normalize(cross(dv, du) + vec3(0.0, 0.0, 0.0000001));
	VERTEX = plate * smoothstep(0.0, 0.97, assembly);
}

float wire(float d, float size, float aa) {
	return 1.0 - smoothstep(max(0.0, size - 0.43 * aa), size + 0.67 * aa, abs(d));
}

// The scalloped enamel cells taper towards the pointed gold tip.
void fragment() {
	float u = 1.0 - 2.0 * abs(UV.x - 0.5);
	bool outer = UV.y > 0.35374;
	float t = outer ? (UV.y - 0.35374) / 0.64626 : 1.0 - UV.y / 0.35374;
	float aa = max(0.0007, fwidth(u) + 0.48 * fwidth(t));
	float arch = pow(max(0.0, sin(PI * t)), 0.66);
	float w = (outer ? 0.80 : 0.66) * arch * (1.04 - 0.32 * t);
	float v = t + 0.064 * sin(t * 2.0 * PI);
	float y = (t - 0.464) * (outer ? 2.08 : 1.9);
	float middle = length(vec2(u * 1.17, y));
	float lobe = u - w;
	float edge = u - (0.56 + 0.41 * sin(PI * t * 0.76));
	float crown = abs(t - 0.94) * 4.0 + u - 0.278;
	float curve = u - 0.42 * sin(PI * pow(t, 1.77));
	float eye = u * 1.24 + abs(y) + 0.077 * y;
	float border = wire(lobe, 0.021, aa) + 0.60 * wire(lobe + 0.057, 0.006, aa);
	float spine = wire(curve, 0.014, aa) * smoothstep(0.29, 0.57, t);
	float veins = wire(u - 0.61 * w, 0.009, aa) + 0.80 * wire(u - 0.71 * w, 0.006, aa);
	float ribs = (0.55 * wire(edge, 0.011, aa) + wire(edge + 0.06, 0.018, aa));
	float stem = wire(u, 0.006, aa) * smoothstep(0.27, 0.37, abs(y));
	float cap = wire(crown, 0.017, aa);
	float cell = wire(eye - 0.336, 0.011, aa) + 0.74 * wire(eye - 0.386, 0.007, aa);
	float trim = max(max(border, ribs), max(veins, max(spine, stem))) + cap + cell;
	float lines = 0.0;
	if (outer) {
		// Overlapping barbs in the two side panels.
		float path = t * 11.0 + 3.7 * u * u - 1.6 * u + sin(19.0 * t) * 0.12;
		float quill = abs(fract(path) - 0.5);
		float mask = smoothstep(0.40, 0.54, eye) * smoothstep(0.01, 0.12, -lobe);
		lines = mask * (0.22 * wire(quill, 0.021, aa * 3.0) + 0.16 * pow(1.0 - 2.0 * quill, 2.0));
		float shrine = length(vec2(u * 1.14, y + 0.014)) - 0.168;
		trim += wire(shrine, 0.016, aa) + 0.58 * wire(shrine - 0.043, 0.008, aa);
		trim += 0.67 * wire(crown - 0.104, 0.006, aa);
	}
	float petal = min(lobe, crown);
	float openwork = min(petal, min(abs(edge + 0.06) - 0.021, abs(edge) - 0.016));
	if (openwork > 0.025 || open < 0.001 || assembly < 0.17) { discard; }

	vec3 n = normalize(NORMAL);
	vec3 r = reflect(-VIEW, n);
	float stress = exp(-2.1 * abs(pulse.x - sector)) * pulse.y;
	float ray = pow(0.5 + 0.5 * cos(phase * 2.16 - sector * 1.396 + t * 4.0), 3.0);
	float shiver = 0.35 + 0.38 * ray + 0.43 * flare + 0.45 * stress;
	float grain = stone_noise(vec2(u, t) * vec2(51.0, 95.0) + sector);
	float highlight = sparkle(r, vec3(0.13, 0.64, 0.73), 22.0);
	float cloison = 0.12 + 0.42 * (0.5 + 0.5 * n.y) + 0.21 * ray + 0.18 * grain;
	float feather = pow(0.5 + 0.5 * sin(127.0 * v + u * 10.0), 10.0);
	float backdrop = max(0.0, 1.0 - 1.1 * u);
	vec3 blue = vec3(0.03, 0.234, 0.355);
	vec3 verdigris = vec3(0.019, 0.58, 0.55);
	vec3 enamel = mix(blue, verdigris, 0.31 + 0.63 * t + 0.10 * feather);
	enamel *= (cloison + 0.44 * highlight) * (0.38 + 0.69 * backdrop);
	enamel *= (0.84 - 0.57 * smoothstep(0.71, 0.90, u)) * (1.0 - 0.52 * exp(-abs(lobe) * 31.0));
	enamel += vec3(0.019, 0.077, 0.11);
	if (eye < 0.336) {
		enamel = mix(vec3(0.02, 0.049, 0.17), vec3(0.066, 0.23, 0.44), cloison * 0.85 + highlight * 0.39);
	}
	if (outer && middle < 0.153) {
		// A garnet cabochon and a high white catchlight.
		vec2 uv = vec2(u * 1.16, y) * 6.57;
		float edge_light = exp(-abs(length(uv) - 0.77) * 12.0);
		float facet = 0.5 + 0.5 * cos(atan(uv.y, uv.x + 0.001) * 9.0);
		float lamp = pow(max(0.0, 1.0 - length(uv - vec2(0.19, -0.48))), 8.0);
		enamel = mix(vec3(0.19, 0.007, 0.07), vec3(1.0, 0.16, 0.046), 0.26 + 0.37 * uv.y + edge_light * facet + stress);
		enamel += vec3(1.0, 0.78, 0.53) * (lamp + 0.25 * edge_light + 0.33 * ray);
	}
	vec3 gilt = mix(brass(n, r, 0.93), vec3(1.0, 0.78, 0.35), 0.57);
	gilt *= 0.52 + 0.61 * shiver + 0.38 * highlight;
	vec3 color = mix(enamel, gilt, clamp(trim + lines, 0.0, 1.0));
	color += vec3(0.21, 1.0, 0.87) * (ray + 0.73 * stress) * 0.13 * exp(-abs(lobe) * 22.0);
	color *= 1.0 - 0.49 * smoothstep(0.79, 0.98, u);
	vec2 echo = reflection_at(length(plate.xy), sector);
	float wire_light = min(1.0, trim + lines * 0.61);
	color *= 1.0 - 0.85 * eclipse();
	color += vec3(0.05, 0.68, 0.57) * strike_light.x * wire_light * 0.38;
	color += vec3(0.117, 0.91, 0.97) * (0.11 + wire_light) * (echo.x + 0.33 * echo.y);
	color += vec3(1.0, 0.62, 0.19) * (strike_light.y + 0.56 * echo.y) * (0.061 + wire_light);
	float current = 0.5 + 0.5 * cos(sector * 0.69813 - 1.72);
	vec3 halo = mix(vec3(0.07, 0.91, 1.0), vec3(1.0, 0.562, 0.121), current);
	color += arrest() * (halo * wire_light * 0.91 + 0.19 * enamel + 0.21 * gilt * trim);
	// Leave a dark ground around the nine empty mortises. Light runs
	// along the engraving only once the steel has hit the two banks.
	float dt = arrest_cue.x;
	float isolate = smoothstep(-0.491, -0.24, dt) * (1.0 - smoothstep(0.127, 0.35, dt));
	float radius = length(plate.xy);
	float wave = 2.47 + 7.13 * (1.0 - exp(-6.7 * max(0.0, dt)));
	float load = exp(-2.17 * abs(radius - wave)) * smoothstep(0.0, 0.03, dt);
	load *= 1.0 - smoothstep(0.218, 0.394, dt);
	float falling = abs(radius - 9.442 * (1.0 - arrest_cue.y));
	float return_wave = exp(-1.88 * falling) * smoothstep(0.004, 0.134, arrest_cue.y);
	color *= 1.0 - 0.743 * isolate * strike_light.w;
	color += halo * (wire_light + 0.137) * (load * 1.47 + return_wave * 1.18) * strike_light.w;
	ALBEDO = color;
}
