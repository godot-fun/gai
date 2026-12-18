shader_type canvas_item;
render_mode unshaded;
#include "clearance.gdshaderinc"

uniform bool light_board;
uniform float defocus;
uniform float speed;
uniform vec3 horizon;
uniform mat3 turn;
uniform vec3 lens;
uniform vec2 spark_uv;
uniform float impact;
uniform float ignition;
uniform vec4 accent : source_color;
uniform vec2 cursor_uv = vec2(-1.0);
uniform float pointer_fade = 0.0;

varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 scene = texture(TEXTURE, UV);
	// The focus plane intersects the processor. On a low track the foreground
	// and far edge fall out of focus more quickly than on a top-down shot.
	float blur = smoothstep(0.13, 0.50, abs(UV.y - 0.50)) * defocus;
	if (blur > 0.02) {
		vec2 radius = TEXTURE_PIXEL_SIZE * (blur * 0.0034 / TEXTURE_PIXEL_SIZE.y);
		vec4 sum = vec4(0.0);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.39996;
			vec2 offset = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 12.0);
			sum += texture(TEXTURE, UV + offset * radius);
		}
		scene = mix(scene, sum / 12.0, min(1.0, blur * 4.0));
	}
	vec2 p = (UV - 0.5) * 2.0;
	// Combine forward travel with the angular motion of the camera. Hold the
	// moving spark in focus while nearby components sweep across the sensor.
	if (speed > 0.0) {
		vec2 delta = UV - spark_uv;
		vec3 last = turn * vec3(p * lens.xy * vec2(1.0, -1.0), -1.0);
		vec2 old_uv = 0.5 + 0.5 * last.xy * vec2(1.0, -1.0) / (lens.xy * max(0.25, -last.z));
		vec2 motion = delta * 0.043 + (UV - old_uv) * lens.z;
		float stretch = smoothstep(0.08, 0.54, length(delta)) * speed;
		float extent = length(motion * vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0));
		vec2 step_uv = motion * (stretch * 0.04 / max(0.04, extent)) / 12.0;
		// Interleave the samples so a fast pan has no visible ladder of edges.
		float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
		vec3 shutter = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			shutter += texture(TEXTURE, UV - step_uv * (float(i) + jitter)).rgb;
		}
		scene.rgb = mix(scene.rgb, shutter / 12.0, stretch * 0.91);
		// A shallow film of light at the actual horizon rolls with the camera.
		float altitude = dot(horizon, vec3(p, 1.0));
		float haze = exp(-abs(altitude) * 5.8) * speed * max(0.0, 1.0 - scene.a);
		scene.rgb += vec3(0.075, 0.33, 0.55) * sqrt(haze);
		scene.a += haze * 0.82;
		vec2 d = (UV - spark_uv) * vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0);
		float glint = exp(-abs(d.x) * 6.0 - abs(d.y) * 195.0);
		scene.rgb += (accent.rgb + vec3(0.18)) * glint * 0.68 * speed;
	}
	if (ignition > 0.0) {
		// Pull short rays from lit tracks. Keep the source geometry sharp.
		float noise = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
		vec3 rays = vec3(0.0);
		for (int i = 0; i < 18; i++) {
			float t = (float(i) + noise) / 18.0;
			vec2 delta = p * (0.074 + 0.17 * impact) * t * t;
			vec3 lamp = texture(TEXTURE, UV - delta).rgb;
			rays += max(lamp - 0.33, vec3(0.0)) * (1.0 - t * 0.6);
		}
		scene.rgb += rays * ignition * (0.145 + 0.115 * impact);
		if (light_board) {
			scene.rgb += (1.0 - scene.a) * vec3(0.39, 0.70, 0.88);
		}
		scene.a += (1.0 - scene.a) * min(1.0, length(rays) * ignition * 0.19);
	}
	float shock = exp(-dot(p, p) * 2.0) * impact;
	scene.rgb += (accent.rgb + vec3(0.36)) * shock * 0.235;
	float vignette = 1.0 - smoothstep(0.65, 1.47, length(p)) * 0.45;
	float detail = clearance(SCREEN_UV, SCREEN_PIXEL_SIZE * 1.6);
	float visibility = 1.0 - pointer_fade * (1.0 - smoothstep(0.035, 0.17, length(UV - cursor_uv)));
	float bright = max(max(scene.r, scene.g), scene.b);
	float structure = light_board ? 1.0 - smoothstep(0.27, 0.77, min(min(scene.r, scene.g), scene.b)) : smoothstep(0.074, 0.34, bright);
	float alpha = mix(0.38, 0.98, mix(structure, 1.0, ignition)) * vignette * visibility * detail;
	COLOR = vec4(scene.rgb, scene.a * alpha * opacity);
}
