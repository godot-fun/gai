// Shared iridescence. Moving bands of light follow a turn through the flock,
// so even the smallest silhouettes describe the roll of the sheet.
uniform vec4 shadow_color : source_color;
uniform vec4 plume_color : source_color;
uniform vec4 pearl_color : source_color;
uniform vec4 sun_color : source_color;
uniform bool ink;
uniform vec4 motion; // elapsed seconds, stream heat, orbit weight, departure seconds
uniform vec4 canvas; // width, height, short side, toolbar height

float sunset(float u) {
	float age = motion.w - 0.48 * (1.0 - u);
	return 0.68 * smoothstep(0.0, 0.28, age) * (1.0 - smoothstep(0.28, 0.85, age));
}

vec3 plumage(float u, float lane, float depth, float phase, float flash) {
	float roll = 6.9 * u + 0.48 * lane - 1.17 * motion.x;
	float ripple = 0.5 + 0.5 * sin(roll * 1.87 + 0.87 * sin(roll * 1.43) + phase * 0.66);
	float gleam = smoothstep(0.57, 1.0, ripple + (depth - 0.5) * 0.55 + motion.y * 0.12);
	float warmth = 0.5 + 0.5 * cos(roll * 0.78 - 0.38 * motion.x + 0.75 * phase);
	float gold = smoothstep(0.81, 0.99, warmth) * (0.45 + 0.55 * depth);
	float shade = smoothstep(0.12, 0.91, 0.49 + 0.36 * sin(roll + 0.94) + 0.28 * (depth - 0.4));
	vec3 base = mix(shadow_color.rgb, plume_color.rgb, shade);
	base = mix(base, pearl_color.rgb, gleam * 0.78);
	return mix(base, sun_color.rgb, max(gold, flash));
}

vec2 along_heading(vec2 p, vec2 heading) {
	return p.x * heading + p.y * vec2(-heading.y, heading.x);
}
