shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/turing_bloom/Bloom.gdshaderinc"

varying vec3 n;
varying vec2 field_uv;
varying flat vec4 flower_data;
varying flat vec3 gene;
varying flat float departure;

// Integrate an arc along the midrib, then cup and pleat it across the grain.
// The outer whorls peel back first. Buds and open flowers share the same mesh.
vec3 petal(vec2 st, float angle, float tier, float phase, vec3 dna, float opening) {
	float t = st.x;
	float u = st.y;
	float arch = max(0.0, sin(PI * t));
	float edge = u * u;
	float broad = (0.161 + 0.132 * smoothstep(0.0, 0.33, tier)) * (0.86 + 0.28 * dna.y);
	float width = broad * pow(arch, 0.61 - 0.21 * tier) * (0.64 + 0.74 * t);
	float fold = phase + 2.8 * t + 1.66 * u;
	float rim = 0.57 * sin(fold * 2.0 + 6.0 * u) + 0.32 * sin(17.0 * u - fold + 2.0 * t) + 0.11 * sin(29.0 * u + phase);
	float spread = opening * (0.94 + 0.11 * sin(phase));
	float start = 0.12 + spread * (0.79 - 0.68 * tier + 0.34 * (dna.z - 0.5));
	float bend = mix(-0.26, 1.12 + 0.72 * dna.x - 0.88 * tier, spread);
	float theta = start + bend * t * 0.5;
	float arc = 0.5 * bend * t;
	float span = t * (1.0 - arc * arc * (0.166667 - arc * arc * 0.008333));
	float radius = span * sin(theta);
	float height = span * cos(theta);
	width *= 0.57 + 0.43 * opening;
	float lateral = width * u + arch * t * (0.1 + 0.2 * (dna.x - 0.5));
	height += width * (edge * (0.53 + 0.29 * sin(fold)) + u * (0.37 * sin(phase + t * 3.5) + 0.26));
	height += rim * (0.048 * t + 0.105 * edge) * arch - 0.073 * t * t;
	radius += 0.005 + 0.035 * arch * edge * sin(phase + 11.0 * t);
	float twist = 0.48 * t + 0.08 * sin(phase + 2.0 * t) + (1.0 - opening) * t;
	vec2 p = turn(angle + twist) * vec2(radius, lateral);
	return vec3(p, height) * (1.16 - 0.58 * tier) * (0.87 + 0.21 * dna.x);
}

void vertex() {
	int index = INSTANCE_ID / 30;
	int id = INSTANCE_ID % 30;
	vec4 flower = blooms[index];
	vec4 trait = traits[index];
	float tier = (id < 10 ? 0.0 : (id < 18 ? 1.0 : (id < 25 ? 2.0 : 3.0))) / 3.0;
	float count = id < 10 ? 10.0 : (id < 18 ? 8.0 : (id < 25 ? 7.0 : 5.0));
	vec3 dna = variation(float(id) + 17.3 * trait.x);
	float phase = trait.x + 5.0 * dna.x + field_time * (0.58 + dna.z * 0.31);
	float angle = (float(id) + 0.27 * dna.y) * TAU / count + tier * 2.41 + trait.x;
	float base_angle = angle;
	angle += 0.13 * sin(field_time * 0.47 + tier * 3.8 + trait.x);
	float fade = wither(trait.w);
	float age = flower.w - (tier + dna.z) * 0.29;
	// The outer tiers loosen first, then turn in the breeze and shed their
	// light. Tool buds stay at their own site until their pollen is gone.
	departure = smoothstep(0.09 + 0.21 * tier + 0.15 * dna.y, 0.85 + 0.15 * tier, dissolve);
	float opening = smoothstep(-0.2, 1.27 + 0.62 * tier, age) * min(1.0, 1.0 - fade + 0.68 * departure);
	opening *= 0.94 + 0.08 * pattern_mix;
	vec2 st = vec2(UV.x, UV.y * 2.0 - 1.0);
	vec3 p = petal(st, angle, tier, phase, dna, opening);
	vec3 dx = petal(st + vec2(0.002, 0.0), angle, tier, phase, dna, opening);
	vec3 dy = petal(st + vec2(0.0, 0.002), angle, tier, phase, dna, opening);
	vec3 normal = normalize(cross(dx - p, dy - p) + vec3(0.0, 0.0, 1e-10));
	vec2 flight = vec2(0.0);
	if (departure > 0.0) {
		mat2 roll = turn((dna.x - 0.52) * 4.8 * departure);
		p.yz = roll * p.yz;
		normal.yz = roll * normal.yz;
		vec2 radial = turn(angle + trait.y + 0.45 + 0.31 * departure) * vec2(1.0, 0.0);
		flight = (radial * (0.42 + 0.65 * dna.y) + vec2(0.32, -0.63) * departure) * departure;
	}
	n = pose(normal, trait);
	VERTEX = project_bloom(pose(p, trait), flower, trait) + flower.z * flight;
	float depth = index == 2 ? 1.0 : (index == 0 ? 0.72 : 0.92);
	flower_data = vec4(tier, depth * smoothstep(-0.14, 0.35, age) * (1.0 - max(departure, fade)), trait.w, trait.x);
	gene = dna;
	// Pattern coordinates belong to the unfolded petal. Bending never slides
	// a spot across the surface, even on the narrow tips.
	field_uv = 0.5 + (dna.xy - 0.5) * 0.32 + turn(base_angle)
		* vec2((st.x - 0.5) * 0.55, st.y * (0.088 + 0.058 * sin(PI * st.x)));
}

void fragment() {
	float t = UV.x;
	float u = 2.0 * UV.y - 1.0;
	float side = abs(u);
	float tier = flower_data.x;
	float edge_dist = min((1.0 - side) / max(fwidth(u), 0.0001), (1.0 - t) / max(fwidth(t), 0.0001));
	float pixel = max(fwidth(t), fwidth(u) * 0.34);
	float cover = smoothstep(0.0, 0.87, edge_dist) * flower_data.y;
	float rim = exp(-0.72 * edge_dist * edge_dist);
	float lip = smoothstep(0.86, 1.0, side);
	vec3 normal = normalize(n);
	if (normal.z < 0.0) normal = -normal;
	vec3 light = normalize(vec3(-0.44, -0.79, 0.57));
	float incidence = dot(normal, light);
	float fresnel = pow(1.0 - abs(normal.z), 2.0);
	float specular = pow(max(0.0, dot(normal, normalize(light + vec3(0.0, 0.0, 1.0)))), 37.0);

	vec3 tissue = texture(field_tex, field_uv).rgb;
	float catalyst = smoothstep(0.065, 0.395, tissue.g);
	float d = tissue.g - 0.216;
	// Widen the narrow seam and conserve its energy on oblique petals.
	float footprint = fwidth(d);
	float bandwidth = 1.0 + 1800.0 * footprint * footprint;
	float ridge = exp(-940.0 * d * d);
	float seam = exp(-6100.0 * d * d / bandwidth) * inversesqrt(bandwidth);
	float relief = clamp((dFdx(d) * 0.45 + dFdy(d)) * 11.0, -1.0, 1.0);
	float growth = max(0.0, tissue.g - tissue.b);
	float vein = u + 0.105 * sin(u * 4.0 + t * 2.0 + gene.y) - 0.09 * t + 0.024 * tissue.r;
	float frequency = vein * 153.0 + 0.74 * cos(vein * 38.0 + 7.0 * gene.x);
	float threads = pow(0.5 + 0.5 * cos(frequency), 6.0) * (1.0 - smoothstep(0.8, 3.0, fwidth(frequency)));
	float midrib = exp(-112.0 * abs(u + 0.03 * sin(6.0 * t)));
	float glint = wave(t);
	float release = exp(-27.0 * pow(abs(t + 0.13 - departure * 1.54), 2.0)) * smoothstep(0.0, 0.22, departure);
	float shade = 0.29 + 0.59 * smoothstep(-0.5, 1.0, incidence) + 0.18 * t;
	float iridescence = clamp(0.12 + 0.57 * normal.y - 0.35 * normal.x + 0.48 * t + 0.18 * catalyst, 0.0, 1.0);
	float variety = sin(flower_data.w + 0.63);
	vec3 deep = vec3(0.027, 0.056, 0.221);
	vec3 jade = mix(vec3(0.06, 0.71, 0.98), tissue_color.rgb, 0.54) + vec3(0.0, 0.06, 0.07);
	vec3 amber = vec3(1.0, 0.57, 0.19);
	vec3 pearl = vec3(0.91, 1.0, 0.97);
	vec3 violet = mix(vec3(0.86, 0.125, 0.48), vec3(0.274, 0.208, 0.93), 0.5 + variety * 0.5);
	if (light_mode) {
		deep = vec3(0.13, 0.24, 0.56);
		jade = mix(vec3(0.08, 0.79, 0.93), tissue_color.rgb, 0.42);
		amber = vec3(0.94, 0.46, 0.08);
		violet += 0.08;
	}
	float blush = smoothstep(0.35, 0.95, 0.28 * t + 0.57 * tier + gene.y * 0.39 + 0.16 * pattern_mix - 0.14 * variety);
	vec3 pigment = mix(deep, jade, iridescence);
	pigment = mix(pigment, violet, blush * (0.86 + 0.068 * catalyst));
	pigment = mix(pigment, jade, 0.39 * smoothstep(0.49, 1.1, incidence + 0.26 * tissue.r));
	float heart = 1.0 - smoothstep(0.13, 0.57, t + 0.16 * side);
	vec3 warm = mix(vec3(0.95, 0.27, 0.38), amber, heart);
	pigment = mix(pigment, warm, heart * (0.28 + 0.61 * tier));
	pigment = mix(pigment, amber, smoothstep(0.0, 0.49, flower_data.z) * 0.66);
	pigment = mix(pigment, amber, smoothstep(0.09, 0.88, departure) * 0.77);
	pigment = mix(pigment, error_color.rgb, smoothstep(0.0, 0.18, -flower_data.z));
	vec3 luminous = mix(pigment, pearl, 0.57);
	vec3 line_color = mix(luminous, vec3(1.0, 0.75, 0.39), smoothstep(0.56, 0.95, t + tier * 0.17));
	float translucence = 0.51 + 0.26 * catalyst + 0.15 * tier + fresnel * 0.15 + lip * 0.18;
	float opacity = min(1.0, translucence);
	float strength = 0.48 + 0.32 * catalyst + 0.12 * tissue.r + glint * 0.29;
	float fibre = (0.12 + 0.19 * catalyst + 0.2 * glint) * threads + 0.24 * midrib;
	float luster = ridge * (0.108 + 0.18 * relief) + 0.74 * growth + fibre + 0.71 * specular + 0.32 * fresnel;
	float border = 0.11 * lip + 0.97 * rim + 0.081 * t * t;
	border *= (0.74 + 0.35 * cos(t * 17.0 + gene.z * 8.0)) * (1.0 - smoothstep(0.06, 0.17, pixel));
	vec3 color = pigment * shade * strength * opacity + luminous * luster + line_color * border;
	float fire = smoothstep(0.32, 1.0, gene.z + t * 0.29 + 0.4 * pattern_mix - 0.43 * tissue.b - 0.41);
	vec3 enamel = mix(luminous, vec3(1.0, 0.72, 0.28), fire);
	color += enamel * seam * (0.165 + 0.36 * fire);
	color += amber * 0.21 * heart * tier;
	color += vec3(1.0, 0.7, 0.32) * release * (0.14 + 0.49 * threads + rim);
	if (light_mode) {
		vec3 ink = mix(pigment * (0.49 + 0.65 * shade), pearl, 0.028 + (1.0 - catalyst) * 0.27 + 0.16 * glint);
		ink = mix(ink, deep * 0.65, 0.36 * (1.0 - t) + 0.12 * ridge + seam * 0.19);
		color = mix(ink + luminous * (0.02 + luster * 0.68), mix(pigment * 0.42, amber, 0.7 * tier), rim) * opacity;
	}
	if (breeze.w > 0.002) {
		// A grazing light follows the cursor across the pleats.
		vec2 local = (breeze.xy - SCREEN_UV / SCREEN_PIXEL_SIZE) / breeze.z;
		float falloff = exp(-2.3 * dot(local, local)) * breeze.w;
		vec3 halfway = normalize(vec3(local, 0.78));
		float flash = pow(max(0.0, dot(normal, halfway)), 16.0);
		vec3 sun = mix(pearl, vec3(1.0, 0.78, 0.42), 0.56 + 0.44 * flash);
		color += sun * (0.78 * flash + 0.12 + 0.36 * seam + 0.28 * threads) * falloff * opacity;
	}
	COLOR = vec4(color, opacity) * cover;
}
