// Nine identical curved steel leaves. In units of the clear aperture the
// cutting edge is a circle going through the leaf's pivot under the barrel.
// The triangle (optical axis, pivot, arc centre) gives its actual rotation.
const float PITCH = TAU / 9.0;
const float PIVOT = 1.065;
const float ARC = 1.74;

float leaf_angle(float radius, float offset) {
	float cos_angle = (ARC * ARC - offset * offset - radius * radius) / (2.0 * offset * radius);
	return acos(clamp(cos_angle, -1.0, 1.0));
}

// Resolve overlaps analytically. At any radius the most recent leading
// edge owns the pixel. The neighbouring leaf casts a shadow on its tail.
vec3 iris(vec3 behind, vec2 point, float aa) {
	float opening = mix(0.042, 1.055, aperture);
	float r = max(length(point), 0.0001);
	if (r < opening - 0.13 || r < 0.001) {
		return behind;
	}
	float offset = ARC - opening;
	float pivot_angle = leaf_angle(PIVOT, offset);
	float sweep = leaf_angle(r, offset);
	float theta = atan(point.y, point.x) - pivot_angle + 0.17;
	float sector = mod(theta + sweep, PITCH);
	float blade = sector - sweep;
	vec2 direction = vec2(cos(blade), sin(blade));
	vec2 uv = r * direction;
	vec2 axis = vec2(dot(point, direction), dot(point, vec2(-direction.y, direction.x))) / r;
	float edge = length(uv + vec2(offset, 0.0)) - ARC;
	float nearest = mod(theta + 0.5 * PITCH, PITCH) - 0.5 * PITCH;
	float rim = sqrt(r * r + offset * offset + 2.0 * offset * r * cos(nearest)) - ARC;
	float across = sector / PITCH;
	float overlap = r * (PITCH - sector);
	float cut = min(abs(edge), abs(rim));
	float oiled = dot(axis, normalize(KEY_LIGHT - tilt * 2.9));
	float grazing = dot(axis, vec2(0.58, -0.815));
	float polish = strip(oiled - 0.23, 0.49) + 0.38 * strip(grazing - 0.65, 0.25);
	float brushed = 0.5 + 0.5 * sin(870.0 * edge + uv.y * 45.0);
	float grain = fract(52.982 * fract(dot(uv * 173.0, vec2(0.06711, 0.00584)))) - 0.5;
	vec3 steel = mix(vec3(0.14, 0.177, 0.218), vec3(0.43, 0.495, 0.55), polish * 0.78);
	if (light_theme) {
		steel = mix(steel, vec3(0.79, 0.84, 0.875), 0.39 + 0.11 * grazing);
	}
	steel += vec3(0.060, 0.048, 0.037) * oiled;
	steel += (grain * 0.023 + (brushed - 0.5) * 0.018 * (1.0 - smoothstep(0.001, 0.003, aa)));
	steel *= 1.02 - 0.48 * across - 0.28 * strip(overlap, 0.067) - 0.19 * strip(overlap, 0.008);
	steel *= (0.64 + 0.36 * smoothstep(0.1, 0.67, r)) * (1.0 - 0.84 * smoothstep(0.81, 1.06, r));
	// Rolled edges catch a narrow strip of warm light on the far side.
	float width = max(0.0017, aa * 1.12);
	vec3 glint = mix(SILVER, GOLD, smoothstep(0.18, 0.92, grazing));
	steel += glint * (0.2 + 0.43 * strip(oiled, 0.56)) * strip(cut - width, width);
	steel *= 1.0 - 0.28 * strip(cut - 0.010, 0.0024);
	steel += (0.24 * glint + 0.34 * accent.rgb) * strip(rim, 0.013);
	steel += 0.32 * accent.rgb * strip(rim, 0.086) * (1.0 - aperture);

	// Each rivet is fixed in its leaf and orbits the pin as it opens.
	vec2 post = PIVOT * vec2(cos(pivot_angle), -sin(pivot_angle));
	vec2 fix = uv - post - vec2(0.135, 0.135);
	float bolt = length(fix);
	float seat = 1.0 - smoothstep(0.021 - aa, 0.021 + aa, bolt);
	vec2 sun = normalize(KEY_LIGHT - 2.0 * tilt);
	float spec = dot(axis * fix.x + vec2(-axis.y, axis.x) * fix.y, sun) / max(bolt, aa);
	steel = mix(steel, SILVER * (0.38 + 0.33 * spec), seat);
	steel += SILVER * (0.17 - spec * 0.23) * strip(bolt - 0.029, aa * 1.3);
	steel *= 1.0 - 0.78 * strip(bolt, 0.010);
	vec3 opening_light = behind * (1.0 - 0.48 * strip(rim, 0.044));
	opening_light += accent.rgb * (0.15 - 0.10 * aperture) * strip(rim, 0.023);
	vec3 leaves = mix(opening_light, steel, smoothstep(-aa, aa, rim));
	return mix(leaves, behind, smoothstep(0.965, 1.0, aperture));
}
