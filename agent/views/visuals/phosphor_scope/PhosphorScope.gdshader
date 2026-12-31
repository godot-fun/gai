shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform vec2 resolution;
uniform vec4 frame;
uniform vec3 spots; // X shared by the two beams, upper Y, lower Y.
uniform float aperture;
uniform bool light_theme;
uniform vec4 primary : source_color;
uniform vec4 secondary : source_color;
uniform vec4 error_color : source_color;

varying flat float opacity;

void vertex() {
	// The texture alpha stores beam energy. Keep the inherited fade separate.
	opacity = COLOR.a;
}

float hairline(float x) {
	return 1.0 - smoothstep(0.0, 1.18, abs(x));
}

// Keep just the ten time divisions and the two central axes. Avoid
// stacking their intensities at intersections or drawing a perimeter.
float graticule(vec2 px, vec2 extent) {
	vec2 cell = extent / vec2(5.0, 3.0);
	vec2 dist = abs(fract(px / cell + 0.5) - 0.5) * cell;
	float major = 0.036 * hairline(min(dist.x, dist.y));
	float axis = 0.056 * hairline(min(abs(px.x), abs(px.y)));
	vec2 fade = 1.0 - smoothstep(vec2(0.65), vec2(1.0), abs(px) / extent);
	return max(major, axis) * fade.x * fade.y;
}

// Only a writing spot should reach white. Adjacent traces can overlap
// without producing a second hot point, especially on light paper.
float highlight(vec2 px, float pitch) {
	vec3 pen = spots * frame.zww;
	float dx = abs(px.x - pen.x) / pitch;
	if (dx > 8.0) {
		return 0.0;
	}
	vec2 dy = abs(px.y - pen.yz);
	float y = min(dy.x,dy.y) / pitch;
	return exp(-0.146*(dx*dx + y*y)) * smoothstep(0.28,0.48,aperture);
}

float grain(vec2 px) {
	return fract(52.982 * fract(dot(floor(px), vec2(0.06711056, 0.00583715)))) - 0.5;
}

// The blue component decays first, so the hottest part of each trace
// is cooler in hue. Error pulses have their own independent coating.
vec3 phosphor_color(vec3 power) {
	float signal = power.r + power.g;
	float hue = power.g / max(0.004,signal);
	vec3 green = primary.rgb * mix(vec3(1.0,1.0,0.66), vec3(0.34,1.0,1.66), smoothstep(0.02,0.39,hue));
	vec3 blue = secondary.rgb * mix(vec3(0.40,0.95,0.84), vec3(0.25,0.935,1.43), smoothstep(0.62,0.98,hue));
	vec3 dye = mix(green,blue,smoothstep(0.39,0.61,hue));
	return dye * signal + error_color.rgb*power.b;
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	vec2 px = UV * resolution - frame.xy;
	vec2 p = px / frame.zw;
	float pitch = clamp(min(frame.w,frame.z)/460.0,0.55,2.0);
	float scale = smoothstep(0.23,0.8,aperture);
	vec4 filament = texture(TEXTURE, UV);
	vec3 power = filament.rgb;
	power = power / (1.0 - power*0.57);
	// Use the chat background as the screen. Only the light from the
	// phosphor and the fine scale are composited over the interface.
	float field = (1.0-smoothstep(0.32,1.12,abs(p.y))) * scale;
	vec3 tint = light_theme ? vec3(-0.042,-0.008,-0.021) : vec3(-0.022,0.009,0.007);
	vec3 screen = reading.rgb + tint*field;

	// The same deflection envelope opens the beam from a single point
	// and returns it there after both channels collapse.
	float focus = smoothstep(0.0,0.085,aperture)*(1.0-smoothstep(0.22,0.385,aperture));
	if (focus > 0.0) {
		vec2 r = abs(px/pitch);
		float width = 0.01 + smoothstep(0.055,0.34,aperture);
		float sweep = 1.0 - smoothstep(0.58*width,width,abs(p.x));
		float center = 1.0 - smoothstep(0.08,0.26,aperture);
		float beam = exp(-0.52*r.y*r.y)*sweep;
		float halo = (0.22*exp(-0.22*r.y) + 0.045*exp(-0.053*r.y))*sweep;
		float spot = (1.6*exp(-0.043*dot(r,r)) + 0.84*exp(-0.084*length(r)))*center;
		power.rg += vec2(0.675,0.325)*(beam + halo + spot)*focus;
		filament.a = max(filament.a, min(1.0,beam + spot)*focus);
	}

	float noise = grain(px) + 0.4 * grain(px*0.6);
	vec3 ink = phosphor_color(power);
	float energy = dot(power,vec3(1.0));
	float glint = highlight(px,pitch) * smoothstep(0.09,0.57,energy);
	// Let the traces and their afterglow obscure the grid.
	float grid = graticule(px,frame.zw)*scale*(1.0-smoothstep(0.008,0.16,energy));

	if (light_theme) {
		screen -= vec3(0.52,0.37,0.44)*grid;
		vec3 pigment = ink/max(0.001,energy);
		// Light paper needs concentrated color at the core and a much
		// more transparent wash in the surrounding glass.
		float wash = max(0.0,energy-filament.a);
		screen = mix(screen,pigment,1.0-exp(-1.61*wash));
		screen = mix(screen,pigment*0.57,1.0-exp(-3.25*filament.a));
		screen = mix(screen,vec3(0.97,1.0,1.0),glint);
	} else {
		screen += vec3(0.24,0.59,0.39)*grid;
		float core = smoothstep(0.11,0.99,filament.a);
		// Roll off all three channels together before adding the glint.
		// This preserves the phosphor hue on sustained, high-current edges.
		float gain = 1.55 / (1.0 + 0.82*max(0.0,energy - 0.36));
		vec3 radiance = (ink*gain + vec3(0.46,0.51,0.54)*core + 2.06*glint)*(1.0+0.075*noise);
		vec3 knee = max(vec3(0.0), radiance - 0.48);
		screen += radiance - knee + 0.52*(1.0-exp(-1.94*knee));
	}
	screen += field*noise*0.008;
	COLOR = vec4(screen, opacity * (1.0-reading.a));
}
