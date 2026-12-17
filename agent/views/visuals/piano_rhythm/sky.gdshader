shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "nocturne.gdshaderinc"

uniform vec2 span;
uniform vec2 whale_frame;
uniform vec3 whale;
uniform vec2 moon;
uniform float horizon;

float star_field(vec2 p, float rate, float depth) {
	vec2 uv = p * rate + vec2(0.19, -0.09) * motion * depth;
	vec3 c = fract(floor(uv).xyx * vec3(0.1031, 0.1030, 0.0973));
	c += dot(c, c.yxz + 33.33);
	c = fract((c.xxy + c.yxx) * c.zyx);
	vec2 d = (fract(uv) - 0.09 - c.xy * 0.82) * (44.0 - 30.0 * c.z);
	float light = 0.29 + 0.71 * pow(0.5 + 0.5 * cos(motion * (1.2 + c.y) + 63.0 * c.z), 3.0);
	float aa = clamp(fwidth(uv.x) * 14.0, 0.82, 3.0);
	float core = exp2(-dot(d, d) * 3.9 / (aa * aa)) / aa;
	float halo = exp2(-dot(d, d) * 0.39);
	return (core + 0.21 * halo) * light * smoothstep(0.18, 0.85, c.z);
}

// The lunar disc is a relief, including its dim earthlit side. Two fine
// orbits and a row of twelve stars form a rotating chromatic scale.
vec4 lunation(vec2 q, float tide, vec3 gold) {
	float r = length(q);
	float aa = max(0.004, fwidth(r));
	float phase = 0.34 + 0.13 * cos(0.4 * motion) - 1.08 * resolve;
	float z = sqrt(max(0.0, 1.0 - r * r));
	float sun = dot(q, vec2(0.81, -0.586)) - phase * z;
	vec2 sphere = q * (1.0 + 0.19 * (1.0 - z));
	float relief = marble(sphere * 4.2 + 14.0);
	float rocks = marble(sphere * 19.0 + 3.9 * relief);
	float craters = smoothstep(0.46, 0.62, relief * 0.71 + rocks * 0.29);
	float texture_luma = 0.73 + 0.24 * craters + 0.14 * (rocks - 0.46) + 0.067 * noise_at(sphere * 113.0);
	float terminator = smoothstep(-0.067, 0.13, sun + 0.24 * (rocks - 0.48));
	float lit = terminator * (0.57 + 0.43 * smoothstep(0.0, 0.63, sun));
	float edge = bell((r - 1.0) / (aa * 1.35));
	float corona = bell((r - 1.0) * 13.0);
	float disk = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	vec3 night = mix(vec3(0.035, 0.082, 0.21), vec3(0.26, 0.36, 0.57), 0.27 * craters + 0.26 * tide);
	vec3 day = mix(vec3(0.91, 0.83, 0.84), vec3(0.73, 0.52, 0.68), 0.35 * craters);
	vec3 sunlit = daylight ? mix(vec3(0.95, 0.81, 0.64), vec3(0.96, 0.49, 0.31), 1.0 - texture_luma) : vec3(1.10, 0.96, 0.79) * texture_luma;
	vec3 disc_color = mix(daylight ? day : night, sunlit, lit);
	float alpha = (0.43 + 0.54 * lit) * disk;
	float angle = atan(q.y, q.x + 0.00001);
	float orbit = angle + 0.062 * motion;
	float phase_mark = orbit * 12.0 / TAU;
	float signet = abs(fract(phase_mark + 0.5) - 0.5);
	float ray = abs(r - 1.20);
	float loop = bell((r - 1.043) / (0.62 * aa)) * (0.26 + 0.27 * cos(angle * 3.0 + 1.0));
	loop += bell(ray / (0.62 * aa)) * (0.22 + 0.16 * cos(angle * 4.0 - 0.63 * motion));
	float teeth = bell((fract(phase_mark * 12.0 + 0.5) - 0.5) * 7.1);
	loop += teeth * 0.32 * smoothstep(0.0, 0.013, r - 1.16) * (1.0 - smoothstep(1.19, 1.20, r));
	float twinkle = 0.5 + 0.5 * sin(5.0 * orbit + 1.72 * motion);
	float jewel = bell((signet * 0.58 + ray * 0.90) / (0.009 + 0.006 * twinkle + aa));
	float point = length(vec2(signet * 0.65, ray));
	float aura = bell(point * 20.0);
	float flame = max(0.0, dot(q / max(0.01, r), vec2(0.82, -0.572)));
	// C is at twelve o'clock. Octaves resonate on the same jewel,
	// including the five accidentals on their own semitone positions.
	float response = 0.0;
	if (ray < 0.27) {
		for (int i = 0; i < 8; ++i) {
			vec4 note = strikes[i];
			float age = clock - note.y;
			if (note.z > 0.0 && age >= 0.0 && age < 1.32) {
				float pitch = note.w - 0.062 * motion - 0.5 * PI;
				vec2 local = q - 1.20 * vec2(cos(pitch), sin(pitch));
				float falloff = bell(2.7 * age) * note.z;
				float star = bell(local.x * 144.0) * bell(local.y * 7.3) + bell(local.y * 144.0) * bell(local.x * 7.3);
				response += falloff * (1.50 * star + 0.68 * bell(length(local) * 11.0));
			}
		}
	}
	float trim = loop + 0.79 * jewel + 0.41 * edge + 0.14 * corona + 0.25 * aura + response;
	trim *= 0.57 + 0.43 * flame + 0.26 * tide;
	vec3 light = mix(gold, vec3(1.0, 0.97, 0.89), min(1.0, 0.69 * edge + jewel * twinkle + response * 0.49));
	float glow = bell((r - 1.0) * 4.2) * flame * (0.32 + 0.33 * tide);
	vec3 color = disc_color * alpha + light * (trim + glow);
	if (daylight) {
		color = mix(disc_color * alpha, gold, min(1.0, trim * 1.36)) + 0.20 * glow * gold;
	}
	return vec4(color, min(1.0, alpha + trim + glow));
}

void fragment() {
	vec2 p = UV * span;
	vec2 uv = p / span.y;
	float tide = resonance(UV.x, 0.13);
	float radius = min(span.x * 0.129, span.y * 0.194);
	vec2 q = (p - moon) / radius;
	float r = length(q);
	float halo = exp2(-0.40 * r * r);
	float h = horizon - UV.y;
	vec3 gold = mix(daylight ? vec3(0.72, 0.34, 0.065) : vec3(1.0, 0.672, 0.286), amber, 0.31);
	gold = mix(gold, finale, resolve);
	vec3 cool = mix(vec3(0.080, 0.38, 0.98), lagoon, 0.27);

	// A band of cold vapour descends behind the sound. The largest
	// eddies travel most slowly, so the mist rolls instead of sliding.
	vec2 flow = uv * vec2(2.4, 3.8) + vec2(motion * 0.020, 9.6);
	float cloud = marble(flow + vec2(0.0, 0.041 * motion));
	float folds = marble(flow * 2.37 + 1.74 * cloud - vec2(0.027 * motion, 0.0));
	float filament = marble(flow * 6.9 + 1.85 * folds);
	float haze = 0.52 * cloud + 0.32 * folds + 0.16 * filament;
	float fog = smoothstep(0.33, 0.75, haze);
	float belt = 0.68 - 0.31 * UV.x + 0.076 * sin(8.4 * UV.x + 0.23 * motion);
	float streak = UV.y - belt + 0.44 * (cloud - 0.5);
	float milky_way = bell(streak * 5.2) * (0.23 + 0.77 * fog);
	float thread = bell((streak + (folds - 0.5) * 0.24) * 13.0) * fog;
	float glow = (0.135 + 0.035 * swell) * milky_way + 0.128 * thread;
	float dawn = bell(h * 8.6) * (0.30 + 0.70 * fog);
	float mist = bell(h * 30.0) * (0.42 + 0.58 * folds);
	float sea_fire = 0.081 * dawn + 0.079 * mist;
	vec3 purple = vec3(0.42, 0.22, 0.93);
	vec3 light = mix(purple, cool, 0.5 + 0.5 * cos(1.15 + UV.x * 11.5 + folds * 2.3));
	vec3 cast = mix(light, gold, min(0.84, 0.76 * halo + 0.35 * dawn));
	float stars = star_field(uv, 24.0, 0.40) + 0.48 * star_field(uv, 53.0, 0.76);
	stars *= 0.32 + 0.91 * milky_way;
	float ocean = clamp(glow + sea_fire + 0.17 * halo + stars, 0.0, 1.0);
	vec3 sky = cast * (glow + sea_fire) + vec3(0.072, 0.23, 0.64) * (0.09 * fog + 0.19 * halo);
	sky += mix(vec3(0.70, 0.91, 1.0), gold, 0.36) * stars;
	if (daylight) {
		ocean = clamp(1.32 * ocean, 0.0, 1.0);
		sky = mix(vec3(0.33, 0.33, 0.70), cast, 0.32) * ocean;
	}
	vec4 world = vec4(sky, ocean);
	if (r < 1.94) {
		vec4 moonlight = lunation(q, tide, gold);
		world = moonlight + (1.0 - moonlight.a) * world;
	}
	// Distant silhouettes in the sea mist. Parallax is deliberately
	// slight here to keep a still horizon under the travelling staff.
	for (int i = 0; i < 3; i++) {
		float row = float(i);
		vec2 coast = vec2(uv.x * (4.5 + 2.7 * row) + 0.012 * row * motion, 71.35 + 11.0 * row);
		float relief = marble(coast) + 0.064 * noise_at(coast * 32.0);
		float bank = abs(UV.x - 0.63);
		float hill = (0.115 - 0.029 * row) * max(0.0, relief - 0.25) * (0.22 + 1.82 * bank);
		float ridge = hill + (2.0 - row) * 0.008;
		float mask = smoothstep(-0.0016, 0.0016, ridge - h) * smoothstep(-0.005, 0.019, h);
		vec3 ink = daylight ? mix(vec3(0.48, 0.49, 0.70), gold, halo * 0.37) : mix(vec3(0.054, 0.13, 0.263), gold, 0.15 * halo);
		ink *= 1.0 - row * 0.23;
		world = mix(world, vec4(ink, 1.0), mask * (daylight ? 0.17 : 0.50));
	}

	// Reveal the skin through the same cloud of plankton that leaves it.
	vec2 b = (p - whale.xy) / whale.z;
	vec2 w = b / whale_frame + 0.5;
	if (min(w.x, w.y) >= 0.0 && max(w.x, w.y) <= 1.0) {
		vec4 body = texture(TEXTURE, w);
		float entry = smoothstep(0.34, 1.40, clock + 0.40 * (filament - 0.5) + 0.31 * b.x);
		float crystal = noise_at(w * vec2(217.0, 146.0));
		float exit_time = 0.107 + 0.345 * crystal + 0.128 * filament;
		float leave = smoothstep(exit_time - 0.12, exit_time + 0.11, resolve);
		body.rgb = mix(body.rgb, finale * body.a, 0.59 * smoothstep(0.0, 0.26, resolve));
		body *= entry * (1.0 - leave);
		world = body + (1.0 - body.a) * world;
	}
	float reveal = smoothstep(0.01, 0.98, clock) * (1.0 - smoothstep(0.62, 1.0, resolve));
	COLOR = world * reveal * smoothstep(-0.010, 0.003, h) * smoothstep(0.0, 0.14, UV.y);
}
