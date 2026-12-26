shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scenery : repeat_disable, filter_linear;
uniform sampler2D pines : repeat_disable, filter_linear;
uniform sampler2D mountains : repeat_disable, filter_linear;
uniform float detail;
uniform float split;
uniform float water_span;

#include "res://agent/views/visuals/aurora_fjord/FjordCommon.gdshaderinc"
#include "res://agent/views/visuals/aurora_fjord/Moonlight.gdshaderinc"

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec2 moon_xy;
varying vec2 peak_uv;
varying vec3 bank_xy;

void vertex() {
	peak_uv = mountain_uv(UV);
	moon_xy = (UV-moon_position())*vec2(view_aspect,1.0)/MOON_RADIUS;
	float height = clamp(view_aspect*0.32,0.257,0.62);
	float scale = max(0.74/0.32,view_aspect/height) / BANK_WIDTH;
	bank_xy = vec3(UV.x*scale,(1.0-UV.x)*scale,1.0+(UV.y-1.0)/height);
}

vec3 foreground(vec3 scene, vec2 screen) {
	// Keep tree proportions stable as the viewport widens. In a narrow
	// portrait, constrain both banks to the outside thirds of the lake.
	vec2 footprint = fwidth(bank_xy.xz);
	vec2 bank_uv = vec2(min(bank_xy.x,bank_xy.y),bank_xy.z);
	bool west = screen.x < 0.5;
	float limit = west ? bank_split(bank_uv.y) : 1.0-bank_split(1.0-bank_uv.y);
	if (bank_uv.y >= 0.0 && bank_uv.x < limit-0.018) {
		float flex = max(0.83-bank_uv.y,0.0);
		if (!west) bank_uv = 1.0-bank_uv;
		float gust = sin(wind*2.5 + 9.0*screen.x);
		float ripple = sin(wind*4.5 + screen.y*12.0 + screen.x*37.0);
		bank_uv.x += 0.0081*(gust+0.39*ripple)*flex*flex;
		bank_uv.y += 0.0013*ripple*flex;
		vec4 bank = sample_surface(pines,bank_uv,footprint);
		vec3 bark = dawn ? vec3(0.36,0.51,0.56) : vec3(0.13,0.34,0.39);
		vec3 frost = dawn ? vec3(0.82,0.81,0.80) : vec3(0.26,0.39,0.53);
		vec3 base = dawn ? vec3(0.067,0.095,0.14) : vec3(0.003,0.009,0.018);
		vec3 shore = base*bank.a + bark*bank.r + frost*bank.g;
		scene = scene * (1.0-bank.a) + shore*vignette(screen);
	}
	return scene;
}

void fragment() {
	float y = UV.y < shore_line ? UV.y * split / shore_line
		: 1.0 + (UV.y - 1.0) * (1.0 - split) / water_span;
	vec4 scene = textureLod(scenery,vec2(UV.x,y),0.0);

	vec4 under = textureLod(screen_texture,SCREEN_UV,0.0);
	vec3 source = under.rgb;
	float luma = dot(source, LUMA);
	float background = dawn ? smoothstep(0.49, 0.94, luma) : 1.0 - smoothstep(0.16, 0.58, luma);
	// Four bilinear taps cover the pixels adjacent to a glyph, without asking
	// the renderer to generate a mip chain of the entire application every frame.
	vec2 step_uv = SCREEN_PIXEL_SIZE * 1.5;
	vec3 adjacent = textureLod(screen_texture, SCREEN_UV + step_uv, 0.0).rgb
		+ textureLod(screen_texture, SCREEN_UV - step_uv, 0.0).rgb
		+ textureLod(screen_texture, SCREEN_UV + vec2(step_uv.x, -step_uv.y), 0.0).rgb
		+ textureLod(screen_texture, SCREEN_UV + vec2(-step_uv.x, step_uv.y), 0.0).rgb;
	float local = dot(adjacent * 0.25, LUMA);
	float reading = dawn ? 1.0 - smoothstep(0.72, 0.94, local) : smoothstep(0.14, 0.32, local);
	float strokes = smoothstep(0.03, 0.32, length(adjacent * 0.25 - source));
	float mask = background * (1.0 - 0.67 * max(reading, strokes));

	float clear_sky = 1.0;
	// Reapply exactly the light reserved in Lake, now at display resolution.
	if (detail > 0.0 && peak_uv.y > 0.0 && peak_uv.y < 1.0) {
		vec4 land = textureLod(mountains,peak_uv,0.0);
		land.a = ground_cover(land);
		clear_sky = 1.0-land.a;
		float fog = land.g * (1.0+0.5*mist) / max(land.a,0.001);
		scene.rgb += snow_tint() * (detail*land.r*(1.0-fog)*vignette(UV));
	}
	float r2 = dot(moon_xy,moon_xy);
	float pixel = fwidth(moon_xy.y);
	if (!dawn && detail > 0.0 && UV.y < 0.57 && clear_sky > 0.0) {
		vec2 p = UV*vec2(view_aspect,1.0);
		float transmission = star_visibility(p.y,scene.rgb,sqrt(r2)*MOON_RADIUS);
		scene.rgb += star_cores(p,pixel*MOON_RADIUS)*(1.50*detail*clear_sky*transmission);
	}
	if (!dawn && detail > 0.0 && r2 < 1.0) {
		float amount = (1.0-smoothstep(0.92,1.0,r2))*min(0.94,1.22*detail)*clear_sky;
		scene.rgb = mix(scene.rgb,moon_color(moon_xy,pixel)*vignette(UV),amount);
	}
	scene.rgb = foreground(scene.rgb,UV);
	// The screen read already contains the destination. Apply the fade here
	// and write once instead of asking the hardware to blend it again.
	COLOR = vec4(mix(source, scene.rgb, COLOR.a * scene.a * mask), mix(under.a, 1.0, COLOR.a));
}
