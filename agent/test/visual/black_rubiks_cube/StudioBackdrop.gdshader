shader_type canvas_item;
render_mode unshaded;

uniform float aspect = 1.7778;
uniform float shadow_scale = 1.0;

// A matte studio sweep for the isolated reel. Keep all background colour
// in this preview, outside the transparent viewport used by the live effect.
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	vec2 wall = p + vec2(0.33, 0.27);
	float key = exp(-dot(wall, wall) * 2.25);
	float skirt = smoothstep(0.075, 0.49, p.y);
	float field = exp(-3.9 * p.x * p.x);
	float bounce = 0.36 + 0.64 * field;
	vec3 shade = COLOR.rgb;
	float dark = 1.0 - smoothstep(0.24, 0.76, shade.g);
	vec3 polished = vec3(0.026, 0.032, 0.044) + vec3(0.113, 0.135, 0.168) * key;
	polished += skirt * bounce * vec3(0.054, 0.055, 0.058);
	polished *= 1.0 - 0.38 * smoothstep(0.33, 1.13, length(p));
	vec3 pale = shade * (0.85 + 0.18 * key + 0.05 * skirt);
	float shade_y = (p.y - 0.468) * 19.5;
	float shadow = exp(-13.4 * p.x * p.x / (shadow_scale * shadow_scale) - shade_y * shade_y);
	vec3 studio = mix(pale, polished, dark) * (1.0 - 0.63 * shadow);
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5;
	COLOR.rgb = studio + 0.005 * grain;
}
