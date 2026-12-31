shader_type canvas_item;
render_mode unshaded, blend_disabled;

// The parent has not yet drawn this frame. The back buffer holds the last
// charge map, retained between updates by CLEAR_MODE_NEVER.
// Keep a single physical pixel per cell, even when the history is capped.
// Filtering across a stroke would let the next erase read its own feedback.
uniform sampler2D panel : repeat_disable, filter_nearest;
uniform sampler2D previous : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool night;
uniform bool reset;
uniform float interval;
uniform vec4 frame;
uniform vec4 driven;
uniform vec2 extent;

void fragment() {
	vec3 printed = texture(panel, frame.xy + UV * frame.zw).rgb;
	float value = dot(printed, vec3(0.299, 0.587, 0.114));
	// The partial waveform keeps each pixel on its side of mid-gray.
	// This prevents the panel from sensing its own echo as a new stroke.
	float depth = night ? value : 1.0 - value;
	float ink = step(0.5, depth);
	vec4 charge = vec4(ink, 0.0, 0.0, 0.0);
	vec2 pos = UV * extent;
	bool pulse = all(greaterThanEqual(pos, driven.xy)) && all(lessThan(pos, driven.zw));
	if (!reset && !pulse) {
		vec4 last = textureLod(previous, SCREEN_UV, 0.0);
		// Ignore rounding on the two gray steps either side of the threshold.
		if (abs(depth - 0.5) < 0.009) {
			ink = last.r;
			charge.r = ink;
		}
		// Scrolling clears and deposits ink across many rows at once. Let
		// that residue go quickly, while an isolated edit can linger.
		vec2 area = textureLod(previous, SCREEN_UV, 7.5).gb;
		float scroll = smoothstep(0.004, 0.030, min(area.x, area.y));
		charge.g = max(last.r - ink, last.g - interval * 2.15) * (1.0 - 0.76 * scroll);
		charge.b = max(ink - last.r, last.b - interval * 7.5) * (1.0 - 0.52 * scroll);

		// Drive adjacent capsules as a group. A broad erasure tells us the
		// layout just moved, so keep the weaker residual without re-flashing.
		vec2 cell = textureLod(previous, SCREEN_UV, 2.6).gb;
		vec2 line = textureLod(previous, SCREEN_UV, 4.3).gb;
		float changed = cell.y * 0.47 + line.y * 0.94;
		float move = max(scroll, smoothstep(0.015, 0.093, line.x));
		charge.a = smoothstep(0.013, 0.143, changed) * (1.0 - 0.86 * move);
	}
	COLOR = charge;
}
