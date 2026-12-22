float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(i), grain(i + vec2(1.0, 0.0)), f.x),
		mix(grain(i + vec2(0.0, 1.0)), grain(i + 1.0), f.x), f.y);
}

float wash_noise(vec2 p) {
	const mat2 turn = mat2(vec2(1.70, 1.31), vec2(-1.31, 1.70));
	float f = 0.54 * noise(p);
	p = turn * p + 11.0;
	f += 0.27 * noise(p);
	p = turn * p - 23.0;
	return f + 0.13 * noise(p) + 0.06 * noise(turn * p);
}

// Keep colours premultiplied within the scroll, including during the reveal.
vec4 glaze(vec4 ground, vec3 pigment, float opacity) {
	return mix(ground, vec4(pigment, 1.0), clamp(opacity, 0.0, 1.0));
}

// A faint warm ground shows between the washes. The long strands and
// fine pulp are fixed to the paper, independent of the moving water and sky.
vec4 xuan_paper(vec2 xy, float fibre) {
	vec2 q = xy * min(1.0, 1000.0 / extent.y);
	vec2 slant = vec2(q.x + 0.41 * q.y, q.y - 0.41 * q.x);
	float thread = noise(slant * vec2(0.064, 0.94));
	float pulp = noise(q * 0.213) - 0.5;
	float stain = noise(slant * 0.011) - 0.5;
	float grainy = 0.55 * (fibre - 0.5) + 0.34 * pulp + 0.21 * stain;
	float fleck = smoothstep(0.81, 0.985, thread) * smoothstep(0.24, 0.46, pulp + stain);
	float tooth = clamp(0.52 + grainy + 0.57 * fleck, 0.0, 1.4);
	vec3 colour = night ? vec3(0.43, 0.52, 0.59) : vec3(0.718, 0.558, 0.334);
	if ((season == AUTUMN || season == DESERT) && !night) {
		colour = vec3(0.817, 0.543, 0.261);
	} else if ((season == WINTER || season == PLUM) && !night) {
		colour = vec3(0.489, 0.594, 0.634);
	}
	if (season == BAMBOO || season == LOTUS || season == JADE) {
		colour = night ? vec3(0.35, 0.52, 0.57) : vec3(0.51, 0.56, 0.35);
	}
	float layer = (night ? 0.032 : 0.096) * tooth * smoothstep(0.0, 1.15, spread);
	return vec4(colour * layer, layer);
}

// A pigment's strongest absorption determines coverage. Removing the
// unpainted white before blending preserves the original mineral colours.
float darkest(vec3 c) {
	return min(c.r, min(c.g, c.b));
}

float load_ink(sampler2D plate, vec2 uv, float lod) {
	return max(0.0, 0.976 - darkest(textureLod(plate, uv, lod).rgb)) * 1.06;
}

#include "Texture.gdshaderinc"

vec4 paint_plate(vec4 ground, sampler2D plate, vec2 uv, vec2 size, float strength, float age, float water) {
	if (age < -0.29 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return ground;
	}
	vec2 footprint = vec2(textureSize(plate, 0)) / (size * extent);
	float lod = max(0.0, log2(max(footprint.x, footprint.y)) - 0.18);
	vec3 colour = textureLod(plate, uv, lod).rgb;
	float base = darkest(colour);
	float ink = max(0.0, 0.976 - base) * 1.06;
	if (ink < 0.002 && age >= 0.59 && !night) {
		return ground;
	}
	float chroma = smoothstep(0.034, 0.15, max(colour.r, max(colour.g, colour.b)) - base);
	vec3 mineral = (colour - base) / max(0.03, ink);
	float bloom = ink;
	if (night || age < 0.59) {
		bloom = load_ink(plate, uv, lod + 2.6);
	}
	// The wet edge travels ahead of the dry brush. Only the pigment changes,
	// so ridges, bark and needles never slide around on the paper.
	float edge = 1.0 - smoothstep(-0.14, 0.59, age);
	float cover = smoothstep(-0.209, 0.155, age);
	if (ink > 0.024 && ink < 0.955) {
		vec2 texel = uv * vec2(textureSize(plate, 0));
		float detail = 1.0 - smoothstep(1.54, 3.33, lod);
		ink += texture_stroke(texel, ink, (0.642 + 0.256 * edge) * detail);
	}
	if (age < 0.51) {
		// A pale bleed advances into the fibres before the dark tide line
		// and the sharp bristles arrive. Dry paper needs no extra sample.
		vec2 tendrils = wick_load(plate, uv, lod, age, ink);
		cover = smoothstep(-0.256, 0.123, tendrils.y);
		ink = max(0.0, ink + tendrils.x);
		float seep = load_ink(plate, uv, lod + 4.32);
		float rim = 1.0 - smoothstep(0.0, 0.23, abs(age - 0.053));
		bloom = mix(bloom, seep, 0.86 * (1.0 - smoothstep(-0.25, 0.25, age)));
		// Dry bristles arrive ahead of the water. Long skips break the
		// stroke along the direction of the fibres, then partially fill in.
		vec2 texel = uv * extent * size;
		float hairs = noise(vec2(0.054 * texel.x, (texel.y + 0.43 * texel.x) * 0.94));
		float skip = smoothstep(0.42, 0.87, hairs) * (1.0 - smoothstep(0.0, 0.37, age));
		cover *= 1.0 - 0.71 * skip;
		ink += 0.61 * rim * max(seep, bloom);
		cover += (1.0 - cover) * 0.23 * rim;
	}
	ink = mix(ink, bloom, edge * 0.79);
	// The front of a new wash breaks into the old ink. Deposit colour
	// in the pores but keep the paper gaps along the dry leading edge.
	if (water > 0.018) {
		float pore = noise(uv * size * extent * 0.317);
		float dilute = load_ink(plate, uv, lod + 1.93);
		float line = max(0.0, ink - dilute);
		float rim = smoothstep(0.02, 0.19, abs(dilute - ink));
		float join = max(0.0, dilute - ink) * (0.16 + 0.37 * pore);
		ink += min(1.0, water) * (0.32 * line + join + 0.063 * rim * pore);
		mineral = mix(mineral, max(vec3(0.0), mineral * vec3(0.88, 0.93, 0.97)), min(1.0, water) * rim);
	}
	ink = clamp(ink * (1.0 + 0.16 * water + 0.32 * edge), 0.0, 1.0);
	if (night) {
		// Preserve the direction of the ink (dark strokes stay dark). The
		// surrounding fog carries the silhouette, pale cuts catch moonlight.
		float pool = load_ink(plate, uv, lod + 4.61);
		float light = smoothstep(0.14, 0.57, pool) * smoothstep(0.09, 0.43, bloom);
		float body = max(smoothstep(0.0, 0.72, ink), 0.87 * light);
		float shadow = smoothstep(0.0, 0.96, ink);
		vec3 silver = mix(vec3(0.765, 0.86, 0.855), vec3(0.003, 0.009, 0.018), shadow);
		vec3 dye = colour * vec3(0.81, 0.78, 0.82) + 0.18 * mineral;
		return glaze(ground, mix(silver, dye, chroma * 0.89), strength * cover * body);
	}
	vec3 tone = mix(vec3(0.19, 0.26, 0.265), vec3(0.027, 0.036, 0.042), smoothstep(0.10, 0.88, ink));
	if (season == SPRING || season == BAMBOO || season == LOTUS) {
		tone += vec3(-0.044, 0.031, 0.004) * (1.0 - ink);
	} else if (season == AUTUMN || season == DESERT) {
		tone += vec3(0.176, 0.042, -0.015) * (1.0 - ink);
	}
	return glaze(ground, mix(tone, mineral, chroma * 0.95), ink * strength * cover);
}
