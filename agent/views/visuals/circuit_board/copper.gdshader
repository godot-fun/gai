shader_type spatial;
render_mode unshaded, cull_disabled;

// Each ribbon stores arc length and bus index in UV. A packet lights up the
// metal itself, including corners, so its trail respects the depth buffer.
uniform vec4 lanes[80];
uniform vec4 signal_color : source_color;
uniform float wave;
uniform float startup;
#include "supply.gdshaderinc"
uniform bool light_board;
varying vec2 board_pos;

void vertex() {
	board_pos = VERTEX.xz;
}

void fragment() {
	float radius = length(board_pos);
	vec4 lane = lanes[clamp(int(UV.y + 0.5), 0, 79)];
	float gap = (lane.x - UV.x) * lane.y;
	float wake = smoothstep(-4.0, 1.0, gap) * (1.0 - smoothstep(0.0, 90.0, gap));
	float head = exp(-abs(gap) * 0.36);
	float crest = exp(-abs(radius - wave) * 0.037);
	vec3 light = vec3(0.16, 0.9, 1.0);
	if (lane.w > 3.5) {
		light = signal_color.rgb;
	} else if (lane.w > 2.5) {
		light = vec3(1.0, 0.19, 0.32);
	} else if (lane.w > 1.5) {
		light = vec3(1.0, 0.57, 0.12);
	} else if (lane.w > 0.5) {
		light = vec3(0.12, 1.0, 0.61);
	}
	vec3 metal = COLOR.rgb * (light_board ? 0.46 : 0.60);
	// Catch light on the plated edges only while the track spans several pixels.
	float close = 1.0 - smoothstep(0.10, 0.32, fwidth(UV2.x));
	float edge = smoothstep(0.40, 0.495, abs(UV2.x - 0.5));
	float seam = 1.0 - smoothstep(0.03, 0.12, abs(mod(UV.x, 12.0) - 6.0));
	metal *= 1.0 + close * (0.35 * edge - 0.16 * seam - 0.48 * UV2.y);
	metal += close * vec3(0.20, 0.22, 0.24) * edge * (1.0 - UV2.y);
	vec3 glow = signal_color.rgb * (crest * 0.68 + lane.z * 0.30);
	glow += light * wake + head * 0.85;
	float voltage = voltage_at(radius);
	vec3 current = mix(signal_color.rgb, vec3(1.0, 0.60, 0.21), 1.0 - step(1.0, mod(UV.y + 0.01, 5.0)));
	glow += ignition * (current * 0.69 + vec3(0.06)) + contact_flash(radius) * vec3(1.0, 0.89, 0.65);
	float hot = 1.0 - smoothstep(startup - 55.0, startup + 80.0, radius);
	ALBEDO = metal * (0.47 + 0.03 * voltage) + (metal * 0.5 + glow) * hot * voltage;
}
