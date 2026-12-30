shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform bool light_board;
uniform float defocus;
uniform float speed;
uniform vec3 horizon;
uniform mat3 turn;
uniform vec3 lens;
uniform mat3 fan_plane;
uniform mat3 to_fan;
uniform float fan_shutter;
uniform float orbit_shutter;
uniform mat3 to_previous;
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

// Intersect a lens ray with the GPU. Differentiate the perspective
// projection along the tangent of the nearest rotor, including foreshortening.
vec2 fan_motion(vec3 ray) {
	vec3 hit = to_fan * ray;
	if (hit.z <= 0.0) {
		return vec2(0.0);
	}
	vec2 q = hit.xy / hit.z;
	float hub = clamp(round(q.x / 144.0), -1.0, 1.0);
	q.x -= hub * 144.0;
	float amount = 1.0 - smoothstep(60.5, 64.0, length(q));
	vec3 arc = fan_plane * vec3(-q.y, q.x, 0.0);
	vec2 projected = (arc.xy + ray.xy * arc.z) * hit.z / lens.xy;
	return projected * vec2(0.5, -0.5) * ((abs(hub) * 2.0 - 1.0) * amount * fan_shutter);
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
	// Follow the apparent motion of the PCB. The short, centered exposure
	// leaves the CPU and the slower parts of the turn in sharp focus.
	if (orbit_shutter > 0.0) {
		vec3 last = to_previous * vec3(p, 1.0);
		vec2 motion = 0.5 * (p - last.xy / max(0.25, last.z)) * orbit_shutter;
		float pixels = length(motion / TEXTURE_PIXEL_SIZE);
		float limit = 0.007 / max(TEXTURE_PIXEL_SIZE.x, TEXTURE_PIXEL_SIZE.y);
		motion *= limit / max(limit, pixels);
		if (pixels > 0.45) {
			vec4 streak = vec4(0.0);
			for (int i = 0; i < 10; i++) {
				streak += texture(TEXTURE, UV + motion * ((float(i) - 4.5) * 0.1));
			}
			float mix_in = smoothstep(0.45, 2.3, pixels) * smoothstep(0.04, 0.44, length(p));
			scene = mix(scene, streak * 0.1, 0.72 * mix_in);
		}
	}
	// Combine forward travel with the angular motion of the camera. Hold the
	// moving spark in focus while nearby components sweep across the sensor.
	if (speed > 0.0 || fan_shutter > 0.0) {
		vec2 delta = UV - spark_uv;
		vec3 ray = vec3(p * lens.xy * vec2(1.0, -1.0), -1.0);
		vec3 last = turn * ray;
		vec2 old_uv = 0.5 + 0.5 * last.xy * vec2(1.0, -1.0) / (lens.xy * max(0.25, -last.z));
		// Widen the peripheral streaks only on the punch out of the fan.
		float burst = smoothstep(1.0, 1.6, speed);
		vec2 motion = delta * (0.043 + burst * 0.047) + (UV - old_uv) * lens.z;
		float stretch = smoothstep(0.08, 0.54, length(delta)) * speed;
		float extent = length(motion * vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0));
		float limit = 0.04 + burst * 0.022;
		vec2 step_uv = motion * (stretch * limit / max(limit, extent)) / 12.0;
		vec2 spin = vec2(0.0);
		if (fan_shutter > 0.0) {
			spin = fan_motion(ray) * smoothstep(0.018, 0.070, length(delta));
			stretch = max(stretch, smoothstep(0.0, 0.012, length(spin)));
		}
		// Interleave the samples so a fast pan has no visible ladder of edges.
		float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
		vec3 shutter = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float t = float(i) + jitter;
			shutter += texture(TEXTURE, UV - step_uv * t - spin * (t / 12.0 - 0.5)).rgb;
		}
		scene.rgb = mix(scene.rgb, shutter / 12.0, min(1.0, stretch * 0.91));
		// A shallow film of light at the actual horizon rolls with the camera.
		float altitude = dot(horizon, vec3(p, 1.0));
		float haze = exp(-abs(altitude) * 5.8) * max(min(1.0, speed), 0.72 * smoothstep(0.0, 0.20, fan_shutter)) * max(0.0, 1.0 - scene.a);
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
		float coverage = 0.0;
		for (int i = 0; i < 18; i++) {
			float t = (float(i) + noise) / 18.0;
			vec2 delta = p * (0.074 + 0.17 * impact) * t * t;
			vec4 lamp = texture(TEXTURE, UV - delta);
			rays += max(lamp.rgb - 0.33, vec3(0.0)) * (1.0 - t * 0.6);
			coverage += lamp.a * (1.0 - t);
		}
		scene.rgb += rays * ignition * (0.145 + 0.115 * impact);
		if (light_board) {
			scene.rgb += (1.0 - scene.a) * vec3(0.39, 0.70, 0.88);
		} else {
			// Backscatter follows the projected silhouette, even at a shallow angle.
			float veil = (1.0 - scene.a) * smoothstep(0.0, 4.8, coverage);
			scene.rgb += vec3(0.13, 0.33, 0.68) * veil;
			scene.a += veil * 0.33 * ignition;
		}
		scene.a += (1.0 - scene.a) * min(1.0, length(rays) * ignition * 0.19);
	}
	float shock = exp(-dot(p, p) * 2.0) * impact;
	scene.rgb += (accent.rgb + vec3(0.36)) * shock * 0.235;
	float vignette = 1.0 - smoothstep(0.65, 1.47, length(p)) * 0.45;
	float visibility = 1.0 - pointer_fade * (1.0 - smoothstep(0.035, 0.17, length(UV - cursor_uv)));
	visibility *= 1.0 - protected_ui(SCREEN_UV).a;
	float bright = max(max(scene.r, scene.g), scene.b);
	float structure = light_board ? 1.0 - smoothstep(0.27, 0.77, min(min(scene.r, scene.g), scene.b)) : smoothstep(0.074, 0.34, bright);
	float alpha = mix(0.38, 0.98, mix(structure, 1.0, ignition)) * vignette * visibility;
	COLOR = vec4(scene.rgb, scene.a * alpha * opacity);
}
