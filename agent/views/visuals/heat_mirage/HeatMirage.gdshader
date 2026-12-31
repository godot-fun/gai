shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"
#include "res://agent/views/visuals/heat_mirage/Air.gdshaderinc"
#include "res://agent/views/visuals/heat_mirage/Sunset.gdshaderinc"
#include "res://agent/views/visuals/heat_mirage/Salt.gdshaderinc"

uniform vec2 resolution;

// White cards and pale code surfaces are only a few percent away from
// the light canvas. Keep their margins and spaces between glyphs quiet.
float clear_space(vec4 reading, vec2 uv) {
	float contrast = visual_peak(abs(reading.rgb - paper.rgb));
	float card = smoothstep(0.004, 0.021, contrast);
	float area = visual_peak(abs(reading.rgb - textureLod(ui, uv, 5.4).rgb));
	float text = smoothstep(0.016, 0.089, area);
	float tint = visual_peak(reading.rgb) - min(reading.r, min(reading.g, reading.b));
	float gain = light_theme ? mix(0.61,0.04,smoothstep(0.006,0.021,tint)) : 0.13;
	return (1.0 - reading.a)*(1.0 - gain*card)*(1.0 - 0.43*text);
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	float unit = min(resolution.y, resolution.x*0.92);
	float pixel = 1.0 / unit;
	vec2 center = vec2(mix(0.52, 0.60, smoothstep(0.67,1.6,resolution.x/resolution.y)), 0.616);
	vec2 world = (UV - center) * resolution * vec2(1.0,-1.0) * pixel;
	vec2 p = world;
	p.y -= 0.022*activity.x + 0.003*sin(clock.x*0.54);
	vec3 air = convection(p);
	vec3 wave = pressure(p, air.z);
	vec2 ray = optical_path(p, air.xy, wave.x);
	vec3 scene = sunlight(ray, pixel, activity.z);
	scene = skyline(scene, ray, pixel, activity.z);
	if (p.y < 0.0) {
		scene = flats(scene, p, activity.z);
	}
	vec3 fire = mix(vec3(1.0,0.56,0.19), vec3(1.0,0.095,0.041), min(1.0,wave.z*1.8));
	scene += fire*wave.y*(0.57 + air.z*0.22);
	scene += inversion(p, air.z);
	if (world.y < 0.0) {
		scene = sand(scene, world, pixel, max(-0.525, 0.176 - center.x*resolution.x*pixel));
	}
	float near = dust(world, vec2(0.062,0.018), 17.0, pixel);
	float far = dust(world, vec2(0.024,0.006), 42.0, pixel);
	float drift = 0.15 + 0.85*bell((world.y + 0.112)*5.0);
	scene += vec3(1.0,0.71,0.29)*(near + 0.48*far)*drift*(0.59 + activity.y*0.55 + wave.y);

	// Borrow only defocused light from the live desktop. The sharp glyphs
	// stay on the original pixel grid even inside a pressure front.
	vec2 offset = (air.xy + vec2(0.003,-0.009)*wave.x)*unit*SCREEN_PIXEL_SIZE;
	vec3 spill = textureLod(ui, SCREEN_UV + offset, 2.1).rgb - reading.rgb;
	scene += clamp(spill, vec3(-0.09), vec3(0.09)) * bell(p.y*4.7);

	float edge = smoothstep(0.0,0.37,UV.y) * (1.0 - smoothstep(0.84,1.0,UV.y));
	float reach = clock.z*0.91;
	float distance_to_haze = length(p*vec2(0.26,1.0)) + 0.048*air.z;
	float open = smoothstep(0.0,0.22,reach - distance_to_haze);
	float coverage = clear_space(reading, SCREEN_UV)*edge*open;
	float grain = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
	COLOR = vec4(scene + (grain - 0.5)*0.017, COLOR.a * coverage);
}
