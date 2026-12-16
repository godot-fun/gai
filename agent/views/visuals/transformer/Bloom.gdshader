shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D light : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night;
uniform bool captions;

// Only the private optical plate contributes to the scattering. For a paper
// appearance use the same intensities as dye density instead of adding white.
void fragment() {
	vec3 detail = textureLod(light, SCREEN_UV, 0.0).rgb;
	vec3 near = textureLod(light, SCREEN_UV, 2.0).rgb;
	vec3 mid = textureLod(light, SCREEN_UV, 4.05).rgb;
	vec3 air = textureLod(light, SCREEN_UV, 6.15).rgb;
	vec3 glow = near*0.43 + mid*0.51 + air*0.49;
	if (!night) { glow *= 0.54; }
	vec3 energy = detail + glow*(1.0-detail);
	float peak = max(energy.r,max(energy.g,energy.b));
	vec3 chroma = energy/max(peak,0.001);
	float alpha = clamp(peak,0.0,1.0);
	vec3 paint = min(energy,vec3(1.0));
	if (!night) {
		float white = min(chroma.r,min(chroma.g,chroma.b));
		vec3 ink = chroma * vec3(0.76,0.54,0.89);
		ink = mix(ink,vec3(0.28,0.37,0.55),white*0.78);
		float amber = smoothstep(0.12,0.63,chroma.r-chroma.b);
		ink = mix(ink,vec3(0.79,0.42,0.056),amber);
		alpha = min(1.0,peak*1.38);
		paint = ink * alpha;
	}
	// Gently recess the upper edge only when the optional guide is open.
	float space = captions ? smoothstep(0.088,0.174,SCREEN_UV.y) : 1.0;
	COLOR = vec4(paint,alpha)*space;
}
