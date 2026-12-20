shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixThunder.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform sampler2D vapor : filter_linear, repeat_enable;
uniform int source_slot;
uniform bool revealed;
uniform vec2 eye_uv;
uniform bool light_mode;

void fragment() {
	vec4 hit = impacts[source_slot];
	float age = lightning_age(hit);
	float pulse = (hit.w > 4.5 ? cloud_glow(age) : lightning_glow(age)) * smoothstep(0.0, 0.063, age);
	// A diffuse flash lights the cloud from behind. Curl the foreground
	// streamers across it faster than the billows in the distance.
	float scale = min(storm.x, storm.y);
	vec2 p = (UV - 0.5) * storm.xy / scale;
	vec2 drift = vec2(0.023, -0.005) * storm.w;
	float warp = textureLod(vapor, p * vec2(0.37, 0.63) - drift, 0.0).r - 0.5;
	vec2 flow = p * vec2(0.44, 0.79) + warp * vec2(0.16, 0.18) - 1.6 * drift;
	float cloud = textureLod(vapor, flow, 0.0).r;
	float wisp = textureLod(vapor, 2.47 * flow + 0.16 * cloud - drift, 0.0).r;
	float lace = textureLod(vapor, 5.6 * flow + 0.18 * wisp, 0.0).r;
	float mass = 0.62 * cloud + 0.29 * wisp + 0.09 * lace + 0.18 * warp;
	vec2 d = (UV - vec2(hit.x, hit.y * 0.65)) * vec2(1.65, 1.46);
	float light = exp2(-1.17 * dot(d, d));
	float bank = smoothstep(0.18, 0.86, mass);
	float silver = 1.0 - smoothstep(0.015, 0.32, abs(mass - 0.49));
	float source = exp2(-5.4 * dot(d, d));
	float glow = (0.37 + light * 0.63) * (0.24 + 0.37 * silver + 0.48 * wisp);
	float diffusion = smoothstep(0.17, 0.47, mass) * (1.0 - smoothstep(0.51, 0.79, mass));
	vec3 haze = light_mode ? vec3(0.09, 0.31, 0.48) : vec3(0.53, 0.79, 0.98);
	vec3 mist = light_mode ? vec3(0.34, 0.53, 0.61) : vec3(0.105, 0.22, 0.37);
	vec3 rgb = mix(mist, haze, 0.24 + 0.76 * glow);
	float alpha = (0.04 + glow * 0.41) * (0.43 + 0.57 * bank);
	alpha += source * diffusion * 0.18;
	if (light_mode) { alpha *= 0.64; }
	if (revealed) {
		vec4 coil = textureLod(shadow_map, UV, 0.0);
		vec2 pixel = 2.65 / vec2(textureSize(shadow_map, 0));
		float rim = (textureLod(shadow_map, UV + pixel, 0.0).a +
				textureLod(shadow_map, UV - pixel, 0.0).a +
				textureLod(shadow_map, UV + vec2(pixel.x, -pixel.y), 0.0).a +
				textureLod(shadow_map, UV + vec2(-pixel.x, pixel.y), 0.0).a) * 0.25;
		// The charge rolls along the coil. The head and the far loop are
		// never equally exposed, even in the brightest part of the flash.
		float reveal = smoothstep(0.022, 0.122, age) * (1.0 - smoothstep(0.455, 0.825, age));
		float front = 1.0 - smoothstep(0.41, 0.81, mass + 0.23 * (lace - 0.5));
		float clarity = (0.21 + front * 0.79) * (0.85 + 0.15 * light);
		float arrival = smoothstep(0.0, 0.12, age - abs(UV.x - hit.x) * 0.19);
		clarity *= 0.43 + 0.57 * arrival;
		// The far side of a loop recedes into vapor. A few luminous fins
		// can still show through when the rest of the body is lost.
		float depth = smoothstep(0.18, 0.98, coil.g);
		float shade = (0.72 * coil.a + 0.28 * rim) * reveal * clarity * (0.30 + 0.70 * depth);
		float edge = abs(coil.a - rim);
		float contour = smoothstep(0.05, 0.57, edge);
		float scales = smoothstep(0.09, 0.48, coil.r);
		float accent = (scales * 0.73 + contour * 0.83) * (0.48 + 0.52 * coil.g);
		vec3 body = light_mode ? vec3(0.03, 0.20, 0.25) : vec3(0.008, 0.042, 0.086);
		vec3 line = light_mode ? vec3(0.03, 0.28, 0.39) : vec3(0.41, 0.82, 0.90);
		float arc = min(1.0, accent * clarity * reveal * (0.68 + depth * 0.47));
		rgb = mix(rgb, body, min(1.0, 1.35 * shade));
		rgb = mix(rgb, line, arc);
		alpha += shade * (0.16 + 0.14 * coil.g) + arc * 0.36;
		float eye = coil.b * (0.035 + 0.965 * coil.r) * reveal;
		eye *= 1.0 - smoothstep(0.30, 0.58, age);
		vec3 ember = light_mode ? vec3(0.70, 0.28, 0.045) : vec3(1.0, 0.84, 0.50);
		vec2 iris = (UV - eye_uv) * storm.xy / scale;
		float reflection = exp2(-dot(iris, iris) * 1035.0) * reveal * (1.0 - smoothstep(0.31, 0.58, age));
		rgb = mix(rgb, ember, max(eye, 0.27 * reflection));
		alpha = max(alpha, eye * 0.75);
	}
	COLOR = vec4(rgb, min(1.0, alpha) * pulse * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
