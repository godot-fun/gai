shader_type canvas_item;
render_mode unshaded;

uniform vec2 aspect;
uniform vec2 focus;
uniform vec2 center;
uniform float aperture;
uniform vec3 impact;
uniform vec2 pressure;
uniform sampler2D silhouettes : filter_linear, repeat_disable;
uniform mat3 to_dragon;
uniform vec3 gate = vec3(0.0, 0.0, 1.0);
uniform mat3 previous;
uniform float shutter;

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
float subject() {
	if (aperture + impact.x + abs(impact.z) < 0.001) { return 0.0; }
	vec4 surface = texture(silhouettes, matte_coord);
	return surface.b * smoothstep(0.0, 0.45, surface.a);
}

void fragment() {
	vec2 uv = UV;
	vec2 v = (uv - focus) * aspect;
	vec2 ray = (uv - center) * aspect;
	float r = length(ray);
	float layer = subject();
	float edge = smoothstep(0.18, 0.94, length(v));
	float depth = aperture * (1.0 - layer) * (0.17 + 0.83 * edge);
	vec2 flow = velocity * (0.39 + 0.61 * edge) * (1.0 - 0.78 * layer);
	float impulse = impact.y * 0.41 + abs(impact.z) + pressure.y * 0.56;
	float shock = smoothstep(0.18, 0.727, r) * impulse;
	flow += (uv - center) * (0.021 * shock + 0.0018 * impact.x) * (1.0 - 0.77 * layer);
	flow *= min(1.0, 0.045 / max(0.00001, length(flow * aspect)));
	// A disk of taps integrates defocus and the shutter together.
	// Squaring before integration preserves the bright speculars.
	float coc = depth * 0.00284;
	vec4 plate = texture(TEXTURE, uv);
	if (dot(flow, flow) >= 0.00000022 || coc >= 0.00041) {
		vec4 sum = vec4(0.0);
		float total = 0.0;
		for (int i = 0; i < 17; i++) {
			float f = float(i);
			float t = (f - 8.0) * 0.0625;
			float radius = sqrt(fract(0.411764706 * f + 0.70588235));
			float angle = 2.39996323 * f;
			vec2 tap = vec2(cos(angle), sin(angle)) * (coc * radius) / aspect;
			vec4 light = textureLod(TEXTURE, clamp(uv + t * flow + tap, vec2(0.0001), vec2(0.9999)), 0.0);
			float w = (1.0 - 2.11 * t * t) * (1.0 - 0.36 * radius * radius);
			sum += vec4(light.rgb * light.rgb, light.a) * w;
			total += w;
		}
		sum /= total;
		plate = vec4(sqrt(max(vec3(0.0), sum.rgb)), sum.a);
	}
	float energy = 0.92 * aperture + 0.44 * impact.x + 0.39 * shock;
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
	COLOR = vec4(plate.rgb / max(plate.a, 0.001), opacity * plate.a);
}
