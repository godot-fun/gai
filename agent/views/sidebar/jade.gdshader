shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform bool night;
uniform vec2 flow = vec2(0.0);
uniform vec2 touch = vec2(0.0);
uniform float pointer_y = 0.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	// The native rounded grabber supplies its own UVs and antialiasing.
	vec2 pixel = fwidth(UV);
	float x = (UV.x - 0.5) / max(0.25, 1.0 - 2.0 * pixel.x);
	float y = UV.y;
	float tip = min(y, 1.0 - y);
	float length_ratio = pixel.x / max(pixel.y, 0.0001);
	float grain = sin(12.0 * y + 1.6 * x) + 0.53 * sin(29.0 * y + 2.6 * x + 1.2);
	float vein = sin(5.6 * y - 2.1 * x + 0.66 * grain);
	float polish = exp(-abs(x + 0.21 + 0.06 * grain) * 9.0);
	float cap = exp(-tip * min(52.0, length_ratio * 1.8));
	float caustic = exp(-abs(x - 0.29 - 0.06 * vein) * 7.0);
	// A broad reflection travels with the scroll. Dragging catches a smaller pool under the pointer.
	float glow = 0.5 + 0.5 * cos(TAU * (y - flow.x) + x * 0.69 + 0.22 * grain);
	vec2 contact = smoothstep(vec2(0.0), vec2(1.0), touch);
	float trail = flow.y * (1.0 - contact.y) * glow * glow * glow * glow;
	float radius = clamp(0.24 * length_ratio, 0.25, 7.0);
	float spot = 1.0 - smoothstep(0.0, radius, abs(local_y - pointer_y) * pixel.x);
	float focus = spot * (0.28 * contact.x + 0.51 * contact.y);

	vec3 stone = mix(accent.rgb, mineral.rgb, 0.51 + 0.26 * vein);
	vec3 pearl = night ? vec3(1.0, 0.95, 0.77) : vec3(1.0, 0.92, 0.68);
	vec3 jade = mix(stone, night ? vec3(0.28, 0.82, 0.72) : vec3(0.0, 0.47, 0.42), 0.26);
	vec3 color = jade * (0.67 + 0.10 * grain + 0.10 * vein + 0.11 * contact.x);
	color = mix(color, jade, 0.28 + 0.35 * caustic);
	float sheen = (night ? 0.53 : 0.41) * polish + 0.18 * caustic + 0.44 * cap;
	// Preserve a shaded side when the pointer covers a very short grabber.
	float side = smoothstep(-0.04, 0.32, x);
	float gleam = min(0.86, sheen + (0.52 * trail + 0.73 * focus) * (1.0 - 0.82 * side));
	color = mix(color, pearl, gleam);
	float opacity = (night ? 0.56 : 0.64) + 0.058 * vein + 0.039 * grain + 0.25 * sheen;
	opacity += 0.19 * contact.x + 0.21 * flow.y + 0.33 * focus;
	if (!night) {
		color = mix(color, 0.59 * jade, 0.76 * side);
		opacity = max(opacity, 0.82 * side);
	}
	COLOR = vec4(color, COLOR.a * min(opacity, 1.0));
}
