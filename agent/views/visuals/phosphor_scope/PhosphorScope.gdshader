shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform vec2 resolution;
uniform vec4 frame;
uniform float aperture;
uniform float trigger;
uniform float trigger_x;
uniform float failure;
uniform bool light_theme;
uniform vec4 primary : source_color;
uniform vec4 secondary : source_color;
uniform vec4 error_color : source_color;

float hairline(float x) {
	return 1.0 - smoothstep(0.0, 1.18, abs(x));
}

float distance_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return min(0.0, max(d.x,d.y)) + length(max(d,vec2(0.0))) - radius;
}

vec2 repeat_line(vec2 p, vec2 step_size) {
	return abs(fract(p / step_size + 0.5) - 0.5) * step_size;
}

// The etched scale is ten divisions wide, with fifths on the axes.
float graticule(vec2 px, vec2 extent, float pitch) {
	vec2 p = abs(px);
	vec2 cell = extent / vec2(5.0, 3.0);
	vec2 major = repeat_line(px, cell);
	vec2 minor = repeat_line(px, cell*0.2);
	float border = max(p.x-extent.x, p.y-extent.y);
	float grid = 0.19 * hairline(min(major.x,major.y));
	grid += 0.22 * hairline(length(minor));
	grid += 0.12 * hairline(length(major) - 0.48*pitch);
	grid += 0.29 * hairline(min(p.x, p.y));
	vec2 ticks = 1.0 - smoothstep(vec2(5.0*pitch), vec2(5.0*pitch + 1.0), p);
	grid += 0.61 * (hairline(minor.x)*ticks.y + hairline(minor.y)*ticks.x);
	grid += 0.17 * hairline(border);
	vec2 ends = 1.0 - smoothstep(vec2(3.0*pitch), vec2(3.0*pitch + 1.0), abs(p - extent));
	grid += 0.38 * (hairline(minor.y)*ends.x + hairline(minor.x)*ends.y);
	float guide = hairline(p.y-extent.y*0.80) * step(0.73,fract(px.x*10.0/cell.x));
	grid += 0.088 * guide;
	return min(grid, 1.0) * (1.0 - smoothstep(0.0, 1.2, border));
}

float grain(vec2 px) {
	return fract(52.982 * fract(dot(floor(px), vec2(0.06711056, 0.00583715)))) - 0.5;
}

// Position tabs for both traces, time origin at the top, trigger level at right.
vec3 indicators(vec2 px, vec2 extent, float pitch) {
	vec2 p = (vec2(px.x,abs(px.y)) - vec2(-extent.x,extent.y*0.41667))/pitch;
	float arrow = max(p.x + abs(p.y)*1.17 + 1.5, -p.x - 11.8);
	vec2 t = (px + vec2(-trigger_x*extent.x,extent.y))/pitch;
	float origin = max(1.5+t.y+1.22*abs(t.x), -t.y-11.8);
	vec2 s = (px - vec2(extent.x,-extent.y*0.41667))/pitch;
	float level = max(1.5-s.x+1.17*abs(s.y), s.x-11.8);
	float marker = 1.0 - smoothstep(-0.6,0.6,arrow*pitch);
	vec3 color = (px.y < 0.0 ? primary.rgb : secondary.rgb)*marker;
	float cursor = hairline(t.x*pitch)*step(abs(px.y),extent.y)*step(0.64,fract(t.y/11.0));
	color += mix(secondary.rgb,error_color.rgb,failure) * (1.0 - smoothstep(-0.6,0.6,origin*pitch)+cursor*0.36*trigger);
	color += mix(primary.rgb,error_color.rgb,failure) * (0.55+0.45*trigger) * (1.0 - smoothstep(-0.6,0.6,level*pitch));
	return color;
}

vec3 glass(vec3 under, vec2 p, float edge, float pitch) {
	float d = edge / pitch;
	float inside = 1.0 - smoothstep(-0.6, 0.6, d);
	float radius = dot(p,p);
	float well = 1.0 - smoothstep(0.22,2.2,radius);
	float shadow = exp(-abs(d)*0.057);
	float lip = exp(-abs(d-2.0)*0.39);
	float rim = exp(-abs(d-7.0)*0.65);
	float top = clamp(0.46 - 0.45*p.y - 0.18*p.x,0.0,1.0);
	float sheen = exp(-abs(d+3.0)*0.12)*top;
	float reflection = 0.12 + 0.85 * pow(max(0.0, -p.y * 0.78), 8.0);
	float overhead = p.y + 0.14*p.x*p.x - 0.18*p.x;
	float gleam = smoothstep(0.54,1.1,-p.y - 0.47*p.x)*smoothstep(0.21,0.36,-p.x);
	gleam *= 0.87*smoothstep(0.65,0.91,-overhead) + 0.13*smoothstep(0.82,0.85,-overhead);
	float shine = 0.17 + 0.83*pow(max(0.0,cos(p.x*4.64 + p.y*1.25)),8.0);
	float bead = exp(-abs(d+2.7)*0.74) * (0.29+0.61*pow(abs(p.y)*0.78,4.0));
	float window = smoothstep(0.27,1.0, -0.73*p.y - 0.51*p.x);
	vec3 tint;
	if (light_theme) {
		tint = vec3(0.45,0.75,0.67) + vec3(0.22,0.16,0.17)*well;
		tint = mix(under,tint,0.52+0.16*shadow);
		tint -= vec3(0.20,0.15,0.17)*shadow;
	} else {
		tint = vec3(0.003,0.037,0.032) + vec3(0.012,0.068,0.042)*well;
		tint = 0.43*under + tint;
		tint *= 1.0 - 0.69*shadow;
	}
	tint += vec3(0.58,0.96,0.87)*(0.13*sheen*reflection + 0.013*window + 0.084*gleam + 0.28*bead*shine);
	vec3 color = mix(under,tint,inside);
	color += vec3(0.78,0.97,0.93)*rim*(0.065+0.19*top*shine);
	color *= 1.0 - 0.57*lip;
	return color;
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	vec2 q = (UV*resolution - frame.xy)/frame.zw;
	// Curve the scale and its traces together. Text stays on flat glass.
	vec2 p = q * (vec2(1.0) + 0.032*q.yx*q.yx + 0.014*q*q);
	vec2 px = p * frame.zw;
	float pitch = clamp(frame.w/345.0,0.52,2.6);
	float edge = distance_box(px,frame.zw * vec2(1.127,1.223), 0.204*frame.w);
	float on = smoothstep(0.04,0.62,aperture);
	vec3 color = reading.rgb;
	if (edge < 24.0*pitch) {
		color = mix(color,glass(color,p,edge,pitch),on);
		float grid = graticule(px, frame.zw, pitch);
		vec3 tabs = indicators(px,frame.zw,pitch);
		vec3 power = texture(TEXTURE,(px+frame.xy)/resolution).rgb;
		vec3 bounce = texture(TEXTURE,(0.985*px+frame.xy+vec2(1.0,-3.5)*pitch)/resolution).rgb;
		power += 0.061 * bounce;
		float focus = smoothstep(0.0,0.07,aperture)*(1.0-smoothstep(0.2,0.46,aperture));
		if (focus > 0.0) {
			vec2 r = abs(px/pitch);
			float width = 0.02+smoothstep(0.04,0.36,aperture);
			float line = (exp(-r.y*0.96)+0.086*exp(-r.y*0.102))*(1.0-smoothstep(0.63*width,width,abs(p.x)));
			float dot_light = 1.88*exp(-length(r)*0.117)*(1.0-smoothstep(0.11,0.26,aperture));
			power.r += (line + dot_light)*focus;
		}
		float noise = grain(px) + 0.4 * grain(px*0.6);
		float grain_size = 1.0 - smoothstep(-16.0,0.0,edge/pitch);
		vec3 ink = primary.rgb*power.r + secondary.rgb*power.g + error_color.rgb*power.b;
		float energy = dot(power,vec3(1.0));
		float scale = smoothstep(0.23,0.8,aperture);
		if (light_theme) {
			color -= scale * vec3(0.52,0.37,0.44)*grid;
			color = mix(color,tabs,scale*min(1.0,visual_peak(tabs)*1.33));
			vec3 dye = ink/max(0.001,energy);
			color = mix(color,dye*0.64,1.0-exp(-2.75*energy));
			color += smoothstep(0.67,1.21,energy)*mix(vec3(0.34,0.57,0.47), vec3(0.52,0.23,0.20), power.b);
		} else {
			color += scale * (vec3(0.24,0.59,0.39)*grid + tabs*0.86);
			float core = smoothstep(0.64,1.32,energy);
			color += (ink*1.35 + vec3(0.58,0.62,0.62)*core)*(1.0+0.22*noise);
		}
		color += on*grain_size*noise*0.031;
	}
	float mask = 1.0 - smoothstep(17.0*pitch, 24.0*pitch, edge);
	COLOR = vec4(color,COLOR.a*mask*(1.0-reading.a));
}
