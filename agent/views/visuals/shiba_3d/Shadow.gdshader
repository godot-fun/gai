shader_type spatial;
render_mode unshaded, cull_disabled;
// Contact points are in the actor's ground frame. Project the height
// into a wider, fainter penumbra as each foot leaves the ground.
uniform vec3 pads[4];
uniform vec3 belly;
uniform vec3 chin;
uniform float airborne;
uniform bool light_theme;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

float contact(vec3 point, float radius, float height) {
	float h = smoothstep(0.0, height, point.y);
	float d = distance(ground, point.xz) / (radius + 0.16*h);
	return (1.0 - smoothstep(0.18, 1.0, d)) * (1.0 - h);
}

void fragment() {
	vec2 center = mix(belly.xz, chin.xz, 0.29);
	float spread = length((ground - center)*vec2(1.0, 0.87));
	float soft = 1.0 - smoothstep(0.14, 1.48 + 0.16*airborne, spread);
	float shade = max(contact(belly, 1.03, 0.66), contact(chin, 0.84, 0.52))*0.34;
	for (int i = 0; i < 4; i++) {
		float pad = 0.30*contact(pads[i], 0.48, 0.27) + 0.12*contact(pads[i], 0.29, 0.09);
		shade = max(shade, pad);
	}
	// Keep the floor warm on paper and cool on a dark chat surface.
	ALBEDO = light_theme ? vec3(0.185, 0.085, 0.095) : vec3(0.028, 0.017, 0.045);
	// Peak opacity is 0.66, below the sticker's opaque silhouette cutoff.
	ALPHA = (mix(0.24, 0.11, airborne)*soft + shade)*(1.0 - smoothstep(1.47, 1.73, length(ground)));
	ALPHA *= light_theme ? 0.71 : 1.0;
}
