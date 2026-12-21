shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size;
uniform float label_end;
uniform float action;
uniform float seconds;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform bool night;

varying vec2 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	// Leave the regular hover fill alone when gliding past rows.
	float appear = smoothstep(0.07, 0.44, seconds);
	float px = 1.0 / max(1.0, rect_size.y);
	float available = max(1.0, rect_size.x - action);
	float x = (available - point.x) * px;
	float y = 1.0 - point.y * px;

	// Lift the first crest from the lower edge as the pointer comes to rest.
	float room = smoothstep(0.0, 0.95, (point.x - label_end) * px);
	room *= 0.48 + 0.52 * smoothstep(0.07, 0.65, seconds);

	// A long label leaves less height for the crests. Spread them across more of the row.
	float crowded = 1.0 - smoothstep(0.0, 2.3, (available - label_end) * px);
	float reach = min(available * px * 0.96, 4.5 + 2.6 * crowded);
	float span = smoothstep(0.0, 0.58, x) * (1.0 - smoothstep(0.45 * reach, reach, x));

	// Beneath a long title, keep all motion inside the bottom fifth of the row.
	float mask = span * appear * (1.0 - smoothstep(0.13, 0.20, y - 0.40 * room));
	if (mask > 0.0) {
		float tide = sin(2.5 * x - 1.22 * seconds);
		float swell = sin(3.4 * x + 0.85 * seconds + 0.6);
		float a = abs(y - (0.095 + 0.052 * tide + room * (0.16 + 0.065 * tide)));
		float b = abs(y - (0.058 + 0.030 * swell + room * (0.105 + 0.050 * swell)));
		float crest = 1.0 - smoothstep(0.0, 1.48 * px, a);
		float echo = 1.0 - smoothstep(0.0, 1.18 * px, b);
		float haze = exp(-10.0 * a) + 0.5 * exp(-14.0 * b);
		vec3 ink = mix(accent.rgb, mineral.rgb, 0.50 + 0.32 * swell);
		// Limit the combined intensity where the two ripples cross.
		float peak = 0.33 + 0.085 * crowded + 0.065 * tide;
		float strength = min(0.56, peak * crest + 0.17 * echo + 0.14 * haze);
		COLOR.rgb = mix(COLOR.rgb, ink, mask * strength * (night ? 0.89 : 0.97));
	}
}
