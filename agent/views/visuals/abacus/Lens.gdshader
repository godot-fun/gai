shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Scoring.gdshaderinc"
#include "res://agent/views/visuals/abacus/Pressure.gdshaderinc"

uniform vec2 aspect;
uniform vec2 focus;
uniform vec2 center;
uniform float aperture;
uniform float breach;
uniform vec3 glide;
uniform vec3 impact;
uniform vec2 pressure;
uniform sampler2D silhouettes : filter_linear, repeat_disable;
uniform mat3 to_dragon;
uniform vec3 gate = vec3(0.0, 0.0, 1.0);
uniform mat3 previous;
uniform float shutter;
#include "res://agent/views/visuals/abacus/GlassShutter.gdshaderinc"

varying vec2 matte_coord;
varying vec2 velocity;
varying float opacity;

void vertex() {
	matte_coord = 0.5 + ((to_dragon * vec3(UV, 1.0)).xy - 0.5 - gate.xy) * gate.z;
	velocity = ((previous * vec3(UV, 1.0)).xy - UV) * shutter;
	opacity = COLOR.a;
}

// Keep the face, near claws and gold threads in focus as the landscape
// recedes. The second camera records the silhouette of the actual mesh.
vec2 dragon_offset(vec2 offset) {
	return (to_dragon * vec3(offset, 0.0)).xy * gate.z;
}

vec2 subject(vec2 at) {
	if (aperture + breach + impact.x + abs(impact.z) < 0.001) { return vec2(0.0); }
	vec4 surface = texture(silhouettes, at);
	return surface.bg * smoothstep(0.0, 0.45, surface.a);
}

void fragment() {
	vec3 shine;
	float bevel;
	float pixel = fwidth(UV.y) * aspect.y;
	vec2 slit = score_glass((UV - 0.5) * aspect, pixel, shine, bevel);
	vec3 spray;
	float under;
	float split_light;
	vec2 bend = cross_front((UV - center) * aspect, pixel, spray, under, split_light);
	vec2 uv = clamp(UV + (slit + bend) / aspect, vec2(0.0001), vec2(0.9999));
	vec2 v = (uv - focus) * aspect;
	vec2 ray = (uv - center) * aspect;
	float r = length(ray);
	vec2 sensor = matte_coord + dragon_offset(uv - UV);
	vec2 clear = subject(sensor);
	float layer = mix(clear.x, clear.y, glide.z);
	float edge = smoothstep(0.18, 0.94, length(v));
	float depth = aperture * (1.0 - layer) * (0.17 + 0.83 * edge);
	depth += breach * (1.0 - layer) * (0.94 + edge);
	// Throw the far side of the back out of focus. The top of the
	// moving ridge stays crisp as the shutter drags along its tangent.
	float graze = glide.z * (1.0 - clear.y);
	depth += graze * (0.63 + 0.48 * edge);
	float pinned = smoothstep(0.0, 0.51, scrape.x) * clear.y;
	vec2 flow = velocity * (0.39 + 0.61 * edge) * (1.0 - 0.78 * layer) * (1.0 - 0.976 * pinned);
	float impulse = impact.y * 0.41 + abs(impact.z) + pressure.y * 0.56;
	float shock = smoothstep(0.18, 0.727, r) * impulse;
	flow += (uv - center) * (0.021 * shock + 0.0018 * impact.x) * (1.0 - 0.77 * layer);
	flow -= 0.41 * bend / aspect;
	flow += glide.xy / aspect * graze * (0.0031 + 0.012 * edge);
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
			if (scrape.x > 0.001) {
				// The wrist moves in camera space. Don't drag it across
				// the vanishing background when integrating the shutter.
				float nail = textureLod(silhouettes, sensor + dragon_offset(point - uv), 0.0).g;
				w *= 1.0 - 0.99 * smoothstep(0.0, 0.52, scrape.x) * abs(nail - clear.y);
			}
			sum += vec4(light.rgb * light.rgb, light.a) * w;
			total += w;
		}
		sum /= total;
		plate = vec4(sqrt(max(vec3(0.0), sum.rgb)), sum.a);
	}
	float energy = 0.92 * aperture + 0.44 * impact.x + 0.39 * shock;
	if (breach > 0.0) {
		plate.rgb *= vec3(1.0) - breach * (1.0 - layer) * vec3(0.41, 0.32, 0.21);
	}
	if (pressure.x > 0.001) {
		// Hold the last breath as a silhouette against the weld. Leave
		// the pupils, hot streams and metal highlights above the shadow.
		float luma = dot(plate.rgb, vec3(0.299, 0.587, 0.114));
		float body = 1.0 - smoothstep(0.42, 0.95, luma / max(0.01, plate.a));
		float umbra = body * (0.41 + 0.26 * edge) * (1.0 - 0.58 * layer);
		plate.rgb *= vec3(1.0) - pressure.x * umbra * vec3(1.07, 0.94, 0.71);
	}
	if (energy > 0.0001) {
		// The lens breathes at the edge of the frame. Preserve a clear
		// window over the subject rather than blurring the whole stage.
		vec2 axis = 2.0 * uv - 1.0;
		float outer = dot(axis, axis);
		float shade = min(0.37, 0.148 * energy * outer + 0.124 * depth);
		plate.rgb *= 1.0 - shade * (1.0 - 0.82 * layer);
		float fringe = (0.00082 * shock + 0.00031 * energy * edge) * outer;
		if (fringe > 0.00019) {
			vec2 split = fringe * axis / aspect;
			float red = textureLod(TEXTURE, uv + split, 0.0).r;
			float blue = textureLod(TEXTURE, uv - split, 0.0).b;
			plate.rb = mix(plate.rb, vec2(red, blue), 0.21 * (1.0 - layer));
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
	plate.rgb = plate.rgb * (1.0 - bevel) + shine;
	plate.a = max(plate.a, min(1.0, max(max(shine.r, shine.g), shine.b) + bevel));
	if (broken > 0.0) {
		vec4 shard = expose_glass(UV, aspect, pixel) * broken;
		plate = plate * (1.0 - shard.a) + shard;
	}
	COLOR = vec4(plate.rgb / max(plate.a, 0.001), opacity * plate.a);
}
