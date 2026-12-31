shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Pressure.gdshaderinc"

uniform vec2 aspect;
uniform vec2 focus;
uniform vec2 center;
uniform float aperture;
uniform vec3 impact;
uniform vec2 pressure;
uniform mat3 previous;
uniform float shutter;
#include "res://agent/views/visuals/abacus/GlassShutter.gdshaderinc"

varying vec2 velocity;
varying float opacity;

void vertex() {
	velocity = ((previous * vec3(UV, 1.0)).xy - UV) * shutter;
	opacity = COLOR.a;
}

void fragment() {
	float pixel = fwidth(UV.y) * aspect.y;
	vec3 spray;
	float under;
	float split_light;
	vec2 bend = cross_front((UV - center) * aspect, pixel, spray, under, split_light);
	vec2 uv = clamp(UV + bend / aspect, vec2(0.0001), vec2(0.9999));
	vec2 v = (uv - focus) * aspect;
	vec2 ray = (uv - center) * aspect;
	float r = length(ray);
	float edge = smoothstep(0.18, 0.94, length(v));
	float depth = aperture * edge;
	vec2 flow = velocity * (0.39 + 0.61 * edge);
	float impulse = impact.y * 0.41 + abs(impact.z) + pressure.y * 0.56;
	float shock = smoothstep(0.18, 0.727, r) * impulse;
	flow += (uv - center) * (0.021 * shock + 0.0018 * impact.x);
	flow -= 0.41 * bend / aspect;
	flow *= min(1.0, 0.045 / max(0.00001, length(flow * aspect)));
	// A disk of taps integrates defocus and the shutter together.
	// Squaring before integration preserves the bright speculars.
	float coc = depth * 0.00284;
	vec4 plate = texture(TEXTURE, uv);
	if (dot(flow, flow) >= 0.00000022 || coc >= 0.00041) {
		vec4 sum = vec4(0.0);
		float total = 0.0;
		// Cover long exposures at high output resolutions without
		// breaking the engraved rails into a string of bright replicas.
		float spread = (length(flow * aspect) + 2.0 * coc) / pixel;
		int samples = spread > 43.0 ? 65 : (spread > 18.0 ? 37 : 17);
		float span = 1.0 / float(samples - 1);
		for (int i = 0; i < samples; i++) {
			float f = float(i);
			float t = f * span - 0.5;
			float radius = sqrt(fract(0.41391 * f + 0.68867));
			float angle = 2.39996323 * f;
			vec2 tap = vec2(cos(angle), sin(angle)) * (coc * radius) / aspect;
			vec2 point = clamp(uv + t * flow + tap, vec2(0.0001), vec2(0.9999));
			vec4 light = textureLod(TEXTURE, point, 0.0);
			float w = (1.0 - 2.11 * t * t) * (1.0 - 0.36 * radius * radius);
			sum += vec4(light.rgb * light.rgb, light.a) * w;
			total += w;
		}
		sum /= total;
		plate = vec4(sqrt(max(vec3(0.0), sum.rgb)), sum.a);
	}
	float energy = 0.92 * aperture + 0.44 * impact.x + 0.39 * shock;
	if (pressure.x > 0.001) {
		// The weld and engraved highlights stay bright as the sky dims.
		float luma = dot(plate.rgb, vec3(0.299, 0.587, 0.114));
		float body = 1.0 - smoothstep(0.42, 0.95, luma / max(0.01, plate.a));
		float umbra = body * (0.41 + 0.26 * edge);
		plate.rgb *= vec3(1.0) - pressure.x * umbra * vec3(1.07, 0.94, 0.71);
	}
	if (energy > 0.0001) {
		// The lens breathes at the edge of the frame. Preserve a clear
		// window over the subject rather than blurring the whole stage.
		vec2 axis = 2.0 * uv - 1.0;
		float outer = dot(axis, axis);
		float shade = min(0.37, 0.148 * energy * outer + 0.124 * depth);
		plate.rgb *= 1.0 - shade;
		float fringe = (0.00082 * shock + 0.00031 * energy * edge) * outer;
		if (fringe > 0.00019) {
			vec2 split = fringe * axis / aspect;
			float red = textureLod(TEXTURE, uv + split, 0.0).r;
			float blue = textureLod(TEXTURE, uv - split, 0.0).b;
			plate.rb = mix(plate.rb, vec2(red, blue), 0.21);
		}
	}
	if (split_light > 0.00019) {
		vec2 step_uv = split_light * (uv - center) / max(0.06, r);
		float hot = textureLod(TEXTURE, uv + step_uv, 0.0).r;
		float cold = textureLod(TEXTURE, uv - step_uv, 0.0).b;
		plate.rb = mix(plate.rb, vec2(hot, cold), 0.57);
	}
	plate.rgb *= 1.0 - under;
	plate.rgb += spray * (1.0 - 0.68 * plate.rgb);
	plate.a = max(plate.a, min(1.0, max(max(spray.r, spray.g), spray.b)));
	if (broken > 0.0) {
		vec4 shard = expose_glass(UV, aspect, pixel) * broken;
		plate = plate * (1.0 - shard.a) + shard;
	}
	COLOR = vec4(plate.rgb / max(plate.a, 0.001), opacity * plate.a);
}
