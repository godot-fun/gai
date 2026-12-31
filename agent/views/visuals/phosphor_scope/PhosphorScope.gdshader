shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform vec2 resolution;
uniform float aperture;
uniform float sweep;
uniform vec2 pulses;
uniform vec4 frame;
uniform bool light_theme;
uniform vec4 primary : source_color;
uniform vec4 secondary : source_color;
uniform vec4 flash : source_color;
uniform vec4 error_color : source_color;
uniform float failure;

float hairline(float d) {
	return 1.0 - smoothstep(0.0, 1.14, abs(d));
}

float spacing(float x, float cell) {
	return abs(fract(x / cell + 0.5) - 0.5) * cell;
}

float graticule(vec2 px, float span, float r) {
	float cell = span * 0.16;
	vec2 p = abs(px);
	vec2 grid = abs(fract(p/cell + 0.5) - 0.5)*cell;
	float marks = 0.050*hairline(min(grid.x, grid.y));
	marks += 0.205 * hairline(length(grid) - 0.24);
	marks += 0.087 * hairline(min(p.x, p.y));
	marks += 0.27 * (hairline(spacing(p.y, 0.2*cell)) * (1.0 - smoothstep(2.0, 3.0, p.x))
		+ hairline(spacing(p.x, 0.2*cell)) * (1.0 - smoothstep(2.0, 3.0, p.y)));
	if (r > 0.67 && r < 0.88) {
		float arc = span*0.8 * atan(p.x, max(p.y, 0.0001));
		float angle = span*0.8*TAU;
		float major = hairline(spacing(arc, angle/36.0));
		float minor = hairline(spacing(arc, angle/180.0));
		float rim = (r - 0.8)*span;
		float azimuth = atan(px.y, px.x);
		float cursor = cos(2.0*azimuth - 0.86*sweep);
		float marker = smoothstep(0.74, 1.0, cursor);
		marks += (0.13 + 0.37*marker)*hairline(rim);
		marks += (0.074 + 0.12*marker)*hairline(rim - 0.032*span);
		marks += 0.36 * hairline(rim - 0.044*span) * smoothstep(0.88, 0.9, cursor);
		marks += hairline(spacing(azimuth*span - 0.43*sweep*span, PI*span))
			* (1.0 - smoothstep(0.032, 0.035, abs(r - 0.837)));
		marks += ((0.21 + marker*0.35)*minor + 0.19*major) * smoothstep(-1.0, 0.0, rim)
			* (1.0-smoothstep(3.0+major*7.0, 4.0+major*7.0, rim));
	}
	return marks * (1.0 - smoothstep(0.76, 1.5, r));
}

float wave(vec2 px, float span, float r, float progress) {
	float d = (r - progress*1.91)*span;
	float impulse = smoothstep(0.0, 0.07, progress) * (1.0 - smoothstep(0.36, 0.91, progress));
	float angle = atan(px.y, px.x + 0.00001);
	float bars = pow(max(cos(84.0*angle), 0.0), 9.0);
	float streak = 0.46 + 0.54*sin(angle*14.0 + sweep);
	float rim = 0.35*hairline(d) + 0.13*exp(-abs(d)*0.06);
	float echo = 0.19*hairline(d + 0.034*span) * streak;
	return impulse * (rim + echo + 0.48*bars*streak*exp(-abs(d + 3.0)*0.2));
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	vec2 px = UV*resolution - frame.xy;
	float span = frame.z;
	float r = length(px) / span;
	vec3 power = texture(TEXTURE, UV).rgb;
	float on = smoothstep(0.12, 0.82, aperture);
	float marks = graticule(px, span, r) * on;
	float ring = 0.0;
	if (pulses.x < 0.91) {
		ring += wave(px, span, r, pulses.x);
	}
	if (pulses.y < 0.91) {
		ring += wave(px, span, r, pulses.y);
	}
	float focus = (1.0 - smoothstep(0.14, 0.46, aperture)) * smoothstep(0.0, 0.12, aperture);
	float line = focus * exp(-abs(px.y)*0.83) * (1.0 - smoothstep(0.0, 0.64, abs(px.x)/span));
	line += focus * exp(-length(px)*0.092);
	power += vec3(ring, line, 0.46*line);
	vec3 warm = mix(flash.rgb, error_color.rgb, failure);
	vec3 ink = warm*power.r + primary.rgb*power.g + secondary.rgb*power.b;
	float energy = dot(power, vec3(1.0));
	float scan = 0.96 + 0.04*cos(px.y*PI);
	vec3 scale = mix(primary.rgb, secondary.rgb, 0.52);
	float lens = (1.0 - smoothstep(0.0, 1.35, r)) * on;
	float grain = fract(52.982 * fract(dot(floor(px), vec2(0.06711056, 0.00583715)))) - 0.5;
	vec3 color;
	float coverage;
	if (light_theme) {
		coverage = clamp(1.26*energy + marks*1.16, 0.0, 1.0);
		color = (ink + scale*marks) / max(energy + marks, 0.001);
		color *= 1.0 - 0.49*smoothstep(0.52, 1.72, energy);
	} else {
		vec3 field = scale * (marks + 0.045*lens) + grain*0.018*lens;
		float hot = smoothstep(0.68, 1.66, energy);
		vec3 glow = 1.35 * ink * scan + vec3(0.77,0.80,0.75)*hot;
		color = reading.rgb * (1.0 - 0.39*lens) + field + glow;
		coverage = 1.0;
	}
	float art = 1.0 - reading.a;
	COLOR = vec4(color, COLOR.a * coverage * (art + 0.24*art*(1.0 - art)));
}
