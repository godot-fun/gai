// Match InkPage.Passage. Keep one shared screen-space front on both pages
// even where the artwork itself has been mirrored.
const int PETAL_PASS = 1;
const int MIRROR_PASS = 2;
const int FROST_PASS = 3;
const int BRANCH_PASS = 4;
const int CLOUD_PASS = 5;
const int SUNSET_PASS = 6;
const int SMOKE_PASS = 7;
const int RINSE_PASS = 8;
const int MOON_PASS = 9;
uniform int passage_kind = 0;
uniform sampler2D next_range : filter_linear_mipmap, repeat_disable;
uniform sampler2D next_shore : filter_linear_mipmap, repeat_disable;
uniform sampler2D next_tree : filter_linear_mipmap, repeat_disable;

float passing_mist(vec2 uv, float aspect, float fibre) {
	if (passage >= 1.0) {
		return outgoing ? 0.0 : 1.0;
	}
	vec2 plane = vec2(aspect, 1.0);
	float billow = wash_noise(uv * vec2(aspect * 3.9, 5.5));
	vec2 start = min(seam.xy, vec2(0.0));
	float travel = dot(uv, seam.xy) - start.x - start.y;
	float progress = passage;
	float soft = 0.132;
	float tooth = 0.31;
	if (seam.z > 0.0) {
		float limit = length(max(seam.zw, 1.0 - seam.zw) * plane);
		travel = length((uv - seam.zw) * plane) / limit;
		if (passage_kind == PETAL_PASS) {
			progress = smoothstep(0.24, 0.97, passage);
			tooth = 0.116;
			soft = 0.092;
		}
	} else if (passage_kind == MIRROR_PASS) {
		// The real shore stays put until the new reflection has passed.
		progress = smoothstep(0.37, 1.0, passage);
		travel = 1.0 - uv.y;
		soft = 0.11;
	} else if (passage_kind == FROST_PASS) {
		travel = 1.0 - uv.y + 0.12 * (uv.x - 0.5);
		tooth = 0.42;
	} else if (passage_kind == BRANCH_PASS) {
		travel = 1.0 - uv.x + 0.09 * sin(uv.y * 7.1 + 0.3);
		tooth = 0.25;
	} else if (passage_kind == CLOUD_PASS) {
		travel = 1.0 - uv.y + 0.083 * sin(uv.x * 6.4);
		soft = 0.188;
	} else if (passage_kind == SUNSET_PASS) {
		travel = 0.72 * uv.x + 0.28 * uv.y;
	} else if (passage_kind == SMOKE_PASS) {
		travel = abs(uv.x - 0.763) / 0.763 + (uv.y - 0.4) * 0.11;
		tooth = 0.30;
	} else if (passage_kind == RINSE_PASS) {
		travel = 0.25 * uv.x + 0.75 * uv.y;
	}
	float d = mix(-0.43, 1.43, progress) - travel;
	d += tooth * (billow - 0.5) + 0.023 * (fibre - 0.5);
	return smoothstep(-soft, soft, outgoing ? -d : d);
}

// A second, inverted shore appears on the old water before the snow reaches
// the sky. A moving ripple refracts the three incoming plates independently.
vec4 winter_in_water(vec4 under, vec2 p, float fibre) {
	if (!outgoing || passage_kind != MIRROR_PASS || p.y < far_bank || passage < 0.014) {
		return under;
	}
	float depth = (p.y - far_bank) / (1.0 - far_bank);
	float crest = noise(vec2(13.5 * p.x, depth * 60.0 - 8.0 * passage));
	float drift = noise(vec2(17.0 * p.x, depth * 31.0 + 13.0 * passage));
	float front_y = depth - mix(-0.11, 1.18, smoothstep(0.0, 0.435, passage));
	float wake = 1.0 - smoothstep(0.0, 0.245, abs(front_y));
	float veil = (1.0 - smoothstep(-0.18, 0.16, front_y)) * smoothstep(0.0, 0.052, depth);
	vec2 ray = vec2(p.x, 1.0 - depth);
	ray += vec2(crest - 0.5, drift - 0.5) * (0.025 + 0.084 * wake);
	float ridge = load_ink(next_range, ray, 0.95) * 0.59;
	float cabin = load_ink(next_shore, vec2(2.15 * ray.x - 1.15, ray.y - 0.03), 0.71);
	float twig = load_ink(next_tree, vec2(3.8 * ray.x, ray.y * 0.32 + 0.66), 1.1);
	float ink = clamp(ridge + cabin + twig, 0.0, 1.0);
	vec3 snow = night ? vec3(0.11, 0.16, 0.21) : vec3(0.965, 0.973, 0.97);
	vec3 colour = mix(snow, night ? vec3(0.68, 0.76, 0.81) : vec3(0.077, 0.103, 0.13), ink);
	colour += (0.11 + wake * 0.3) * (crest + 0.21 * fibre - 0.6);
	return glaze(under, colour, veil * (0.88 - 0.28 * wake));
}

vec4 passage_veil(vec4 paint, vec2 p, float cloud, float fibre) {
	if (passage >= 1.0 || passage_kind == 0) {
		return paint;
	}
	float bloom = smoothstep(0.04, 0.52, passage) * (1.0 - smoothstep(0.52, 0.965, passage));
	if (passage_kind == RINSE_PASS && outgoing) {
		float grey = dot(paint.rgb, vec3(0.24, 0.65, 0.11));
		paint.rgb = mix(paint.rgb, vec3(grey), smoothstep(0.0, 0.41, passage));
	} else if (passage_kind == CLOUD_PASS || passage_kind == SMOKE_PASS) {
		float density = smoothstep(0.15, 0.86, cloud) * 0.64 + 0.33;
		vec3 fog = night ? vec3(0.414, 0.51, 0.565) : paper_colour;
		paint = glaze(paint, fog, bloom * density);
	} else if (passage_kind == PETAL_PASS) {
		vec2 q = (p - seam.zw) * vec2(extent.x / extent.y, 2.91);
		float grain_flow = noise(p * vec2(19.0, 87.0) + vec2(0.0, 1.7 * passage));
		float band = length(q) - 1.5 * max(0.0, passage - 0.25) + 0.019 * (grain_flow - 0.46);
		float ring = sin(band * 132.0) * (1.0 - smoothstep(0.0, 0.066, abs(band)));
		paint = glaze(paint, night ? MOON : vec3(0.29, 0.38, 0.4), max(0.0, ring) * bloom * (0.09 + 0.36 * smoothstep(0.27, 0.67, grain_flow + 0.09 * fibre)));
	}
	return paint;
}
