shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/sidebar/ink_brush.gdshaderinc"

uniform vec4 surface : source_color;
uniform vec2 rect_size;
uniform float padding;
uniform float label_end;
uniform vec2 motion;
uniform float contact = 0.0;

// Keep the ink low under long titles. Where the paper is blank, the stroke
// opens into a mountain wash edged in gold. The fibers stay on the paper.
vec3 paint_paper(vec2 point, float px, float depth) {
	vec2 uv = point / rect_size;
	float x = (rect_size.x - point.x) * px;
	float y = 1.0 - uv.y;
	float free = smoothstep(0.0, 0.76, (point.x - label_end) * px);
	// Let the ridge sink before the row's actions reappear.
	float side = free * (1.0 - smoothstep(1.5, 3.9, x)) * (1.0 - contact);
	float flow = sin(2.4 * x + 1.45 * seconds) * 0.031 + motion.y * 0.079;
	float grain = hash(floor(point)) - 0.5;
	float fibers = noise_ink(vec2(x * 14.0, y * 91.0));
	vec2 sample_at = vec2(x + motion.x * 0.14, y - flow);
	float wet = pigment(sample_at * vec2(3.35, 5.5));
	float stone = pigment(sample_at * vec2(6.4, 3.1) + 17.2);
	float pulse = smoothstep(0.0, 0.29, seconds);
	float soak = 1.0 - smoothstep(pulse - 0.04, pulse + 0.17, abs(uv.x - origin) + 0.09 * (wet - 0.5));
	vec3 tone = mix(mineral.rgb, accent.rgb, 0.43 + grain * 0.11);
	vec3 paper = mix(surface.rgb, tone, (night ? 0.088 : 0.060) + 0.028 * wet);
	vec3 deep = night ? mix(tone, surface.rgb, 0.55) : mix(tone * 0.42, vec3(0.025, 0.09, 0.16), 0.46);
	vec3 pale = night ? mix(tone, vec3(0.95, 0.99, 0.87), 0.4) : mix(tone, vec3(1.0), 0.30);
	vec3 gold = ink_gold();
	float rise = 0.38 + 0.135 * sin(x * 3.34 + 0.27) + 0.084 * cos(x * 5.8) + flow;
	float edge = 0.045 + 0.105 * wet + side * rise;
	float back = edge + (stone - 0.42) * (0.05 + 0.51 * side) + 0.075 * side;
	float front = edge * 0.46 + side * (0.105 * sin(x * 4.2 - 0.5) + 0.28 * (stone - 0.5));
	float bank = 1.0 - smoothstep(back - px, back + px * 2.0, y);
	float ridge = 1.0 - smoothstep(front - px, front + px, y);
	float wash = exp(-max(0.0, y - back) * 13.0);
	float room = max(side, 1.0 - smoothstep(0.12, 0.22, y));
	float path = 0.086 + 0.047 * sin(x * 3.1 + 1.2) + 0.021 * (wet - 0.5) + side * (rise - 0.04);
	float hair = 1.0 - smoothstep(0.0, 1.47 * px, abs(y - path));
	float glaze = exp(-abs(y - path) * 20.0);
	vec3 color = mix(paper, tone, wash * (0.26 + 0.28 * wet));
	color = mix(color, pale, bank * (0.28 + 0.49 * wet));
	color = mix(color, deep, ridge * (0.61 + 0.36 * fibers));
	color = mix(color, gold, (hair * (0.60 + 0.28 * fibers) + glaze * 0.12));
	color = mix(paper, color, room * soak);
	float rim = 1.0 - smoothstep(0.0, 1.25 + wet * 1.4, depth);
	float halo = exp(-max(0.0, depth) * px * 15.0);
	color = mix(color, tone, halo * (0.20 + 0.25 * wet));
	color = mix(color, mix(deep, gold, stone * fibers), rim * (0.5 + 0.45 * soak) * (1.0 - 0.72 * contact));
	return color + grain * 0.029 + (fibers - 0.5) * 0.011;
}

void fragment() {
	float px = 1.0 / max(1.0, rect_size.y);
	vec2 point = UV * (rect_size + 2.0 * padding) - padding;
	float depth = paper_depth(point, rect_size);
	vec4 color = vec4(0.0);
	if (depth < 0.65) {
		float drop = 0.07 * (point.y - 0.5 * rect_size.y);
		float shadow = (0.25 - 0.19 * contact) * exp(-max(0.0, -depth - drop) * px * 12.0);
		color = vec4(night ? vec3(0.0) : vec3(0.035, 0.09, 0.13), shadow);
	}
	if (depth > -0.5) {
		color = mix(color, vec4(paint_paper(point, px, depth), 1.0), smoothstep(-0.5, 0.65, depth));
	}
	COLOR = vec4(color.rgb, COLOR.a * color.a);
}
