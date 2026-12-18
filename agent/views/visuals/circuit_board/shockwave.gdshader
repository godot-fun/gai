shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec2 half_size;
uniform vec4 signal_color : source_color;
uniform float radius;
uniform float strength;
uniform float source_height;

varying vec2 board_pos;
varying float lag;
varying float ripple;

// Unroll a cylinder into a raised annulus. Its front breaks above the
// traces while its wake hugs the solder mask and passes behind devices.
void vertex() {
	vec2 dir = normalize(VERTEX.xz);
	float a = atan(dir.y, dir.x);
	lag = mix(-38.0, 132.0, VERTEX.y + 0.5);
	float phase = radius * 0.037;
	ripple = sin(a * 19.0 + phase) + 0.57 * sin(a * 41.0 - phase) + 0.32 * cos(a * 93.0 + phase);
	float r = max(0.01, radius - lag);
	float crest = exp(-abs(lag - 5.0) * 0.085);
	float wake = exp(-abs(lag - 34.0) * 0.052);
	board_pos = dir * r;
	// Flow over the die stack and the square package before skimming the PCB.
	float socket = max(abs(board_pos.x), abs(board_pos.y));
	float height = 35.5 * (1.0 - smoothstep(92.0, 109.0, socket));
	height = mix(source_height, height, smoothstep(22.0, 72.0, r));
	height += 1.8 + (13.0 + 4.0 * ripple) * crest + 3.5 * wake;
	VERTEX = vec3(board_pos.x, height, board_pos.y);
}

void fragment() {
	float outside = length(max(abs(board_pos) - half_size, vec2(0.0)));
	float falloff = 1.0 - smoothstep(4.0, 140.0, outside);
	float arc = atan(board_pos.y, board_pos.x);
	float d = lag - 2.1 * ripple;
	float width = max(1.2, fwidth(d) * 0.6);
	float rim = 1.0 - smoothstep(0.8, 0.8 + width, abs(d));
	float leader = exp(-abs(lag + 8.0 + ripple * 2.6) * 0.33);
	float echo = exp(-abs(d - 24.0 - 2.9 * ripple) * 0.32);
	float filament = exp(-abs(d - 52.0 + ripple * 4.0) * 0.43);
	float rays = pow(0.5 + 0.5 * sin(arc * 128.0 + sin(arc * 23.0) * 6.0), 9.0);
	float along = 0.5 + 0.5 * sin(14.0 * arc - radius * 0.026);
	float foam = exp(-abs(d) * 0.067) + smoothstep(0.0, 10.0, d) * exp(-abs(d) * 0.026) * (0.36 + 0.52 * rays);
	vec3 electric = mix(signal_color.rgb, vec3(0.17, 0.32, 1.0), 0.54);
	vec3 color = electric * (foam * 0.49 + echo * (0.47 + along));
	color += vec3(1.0, 0.84, 0.53) * (rim + filament * along * 0.71);
	color += vec3(1.0, 0.46, 0.085) * leader * (0.77 + 0.55 * along);
	color += vec3(0.38, 0.26, 0.96) * exp(-abs(d - 41.0) * 0.044) * (0.25 + 0.32 * along);
	ALBEDO = color;
	ALPHA = strength * falloff * smoothstep(10.0, 49.0, length(board_pos)) * (1.0 - smoothstep(95.0, 130.0, lag));
}
