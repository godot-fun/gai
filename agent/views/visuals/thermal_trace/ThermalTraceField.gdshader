shader_type canvas_item;
render_mode blend_disabled;

#include "ThermalShade.gdshaderinc"

uniform sampler2D previous_frame_tex : repeat_disable, filter_nearest;
uniform sampler2D state_tex : repeat_disable, filter_linear;
uniform sampler2D plate_tex : repeat_disable, filter_linear;
uniform float sensitivity = 3.5;
uniform float previous_strength = 0.0;
uniform float seconds = 0.0;
uniform float dt;
uniform bool reset = true;
uniform int hotspot_count = 0;
uniform vec4 hotspots[16]; // UV center, radius in screen heights, heat
uniform vec3 contact; // Last contact UV and normalized age
uniform vec4 button_uv; // Hovered button center and half extents
uniform float button_heat = 0.0;
uniform vec4 stroke; // Previous and current pointer in screen UV
uniform float stroke_heat = 0.0;
uniform float stroke_width = 0.004;

// Reconstruct the UI from exactly the pixel centers sampled by the display.
// Fade the two endpoints by the previous exposure before solving for ink.
float measure(vec2 uv, vec2 pixels) {
	vec2 center = (floor(uv * pixels) + 0.5) / pixels;
	float y = dot(texture(previous_frame_tex, center).rgb, LUMA);
	vec4 plate = texture(plate_tex, center);
	float paper = dot(isotherms(plate), LUMA);
	float ink = dot(ink_color(plate.a), LUMA);
	paper = mix(paper_level(), paper, previous_strength);
	ink = mix(ink_level(), ink, previous_strength);
	return clamp((y - paper) / (ink - paper), 0.0, 1.0);
}

// A warm face with a hotter rim. Work in field pixels so even small icon
// buttons stay recognizable. Hold a temperature instead of adding it each
// frame, so a long hover cannot keep heating the rest of the screen.
float button_print(vec2 uv, vec2 extent, float detail) {
	vec2 bounds = button_uv.zw * extent;
	float minor = min(bounds.x, bounds.y);
	float radius = minor * 0.43;
	vec2 d = abs(uv - button_uv.xy) * extent - bounds + radius;
	float dist = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
	float face = 1.0 - smoothstep(-0.85, 0.55, dist);
	float width = clamp(minor * 0.18, 0.48, 1.0);
	float rim = 1.0 - smoothstep(0.0, 1.85 * width, abs(dist + 0.92 * width));
	return button_heat * face * (0.43 + 0.59 * rim + 0.25 * smoothstep(0.018, 0.22, detail));
}

void fragment() {
	vec2 pixels = vec2(textureSize(previous_frame_tex, 0));
	vec2 extent = vec2(textureSize(state_tex, 0));
	vec2 spread = 0.25 / extent;
	vec4 samples = vec4(
		measure(UV - spread, pixels), measure(UV + spread, pixels),
		measure(UV + vec2(-spread.x, spread.y), pixels),
		measure(UV + vec2(spread.x, -spread.y), pixels));
	float ink = dot(samples, vec4(0.25));
	float detail = dot(abs(samples - ink), vec4(0.25));
	vec4 last = texture(state_tex, UV);
	// Resolve subtle changes on cool controls. Hot plates have less contrast
	// between paper and ink, so allow more room for quantization there.
	float noise = mix(0.012, 0.029, smoothstep(0.13, 0.72, last.r + last.b));
	float motion = max(abs(ink - last.g) - noise, 0.0) * smoothstep(0.86, 1.0, previous_strength);
	float deposit = min(1.28, sensitivity * motion) * exp(-2.0 * last.r);
	float pen = 0.0;
	vec2 metric = vec2(pixels.x / pixels.y, 1.0);
	for (int i = 0; i < hotspot_count; i++) {
		vec4 spot = hotspots[i];
		vec2 offset = (UV - spot.xy) * metric / spot.z;
		float r2 = dot(offset, offset);
		deposit += spot.w * (exp(-r2 * 1.4) + 0.49 * exp(-r2 * 0.21) * smoothstep(0.035, 0.28, detail));
	}
	if (contact.z < 1.0) {
		float distance_uv = length((UV - contact.xy) * metric);
		float radius = 0.029 + 0.205 * contact.z * (1.55 - 0.55 * contact.z);
		float ring = 1.0 - smoothstep(0.002, 0.019, abs(distance_uv - radius));
		deposit += ring * (1.0 - contact.z) * dt * (0.56 + 10.8 * smoothstep(0.023, 0.26, detail));
	}
	if (stroke_heat > 0.0) {
		vec2 a = (UV - stroke.xy) * metric;
		vec2 b = (stroke.zw - stroke.xy) * metric;
		float t = clamp(dot(a, b) / max(0.0000001, dot(b, b)), 0.0, 1.0);
		vec2 d = (a - b * t) / stroke_width;
		float r2 = dot(d, d);
		pen = stroke_heat * (1.19 * exp(-r2 * 2.4) + 0.38 * exp(-r2 * 0.38));
	}
	// A single oblique warm-up picks out the silhouettes already on screen.
	if (seconds < 1.7 && sensitivity > 0.0) {
		float scan = (UV.y * 0.83 + UV.x * 0.17) - (seconds * 0.76 - 0.12);
		float wake = exp(-scan * scan * 290.0) * smoothstep(0.026, 0.25, detail + ink * 0.29);
		deposit += wake * 9.4 * dt;
	}
	float edge = max(detail, 0.36 * smoothstep(0.17, 0.96, ink));
	// Keep a screen-fixed record in green, even as heat flows past it.
	float button = button_heat > 0.0 ? button_print(UV, extent, detail) : 0.0;
	float core = max(max(button, pen), min(1.58, last.r + deposit));
	float air = max(max(button * 0.24, pen * 0.12), min(1.1, last.b + deposit * 0.68));
	COLOR = reset ? vec4(0.0, ink, 0.0, edge) : vec4(core, ink, air, edge);
}
