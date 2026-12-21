// Two instanced strips share this pass. Tall, braided flux loops rise from
// the disk. Short strips follow individual grains on inclined orbits.
// Zero-alpha premultiplied emission leaves the existing occlusion buffer intact.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform sampler2D bh_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 u_eye;
uniform vec3 u_right;
uniform vec3 u_up;
uniform vec3 u_fwd;
uniform vec2 u_center;
uniform vec2 u_size;
uniform float u_focus;
uniform float u_clock;
uniform float u_gain;
uniform float u_shadow;

varying vec3 emission;
varying float depth_fade;
varying float family;
varying vec3 turbulence;

vec3 loop_path(vec4 seed, float t, float lift, float azimuth) {
	float side = seed.x < 0.5 ? 1.0 : -1.0;
	float spread = seed.y - 0.5;
	float phase = t * 3.14159265;
	float arch = sin(phase);
	float turns = 2.0 * phase + u_clock * 0.46 + seed.x * 17.0;
	float twist = sin(turns + seed.z * 2.0) * arch;
	float ripple = sin(turns * 3.0 + seed.y + 1.2 * twist) * arch;
	ripple += 0.36 * sin(turns * 5.0 - 2.9 * seed.z + 0.8 * ripple) * arch;
	float radius = 6.3 + 2.5 * cos(phase) + spread * 0.9 + twist * 0.64 + 0.12 * ripple;
	float angle = azimuth + 0.78 * cos(phase) + 0.65 * arch + 0.11 * twist + 0.2 * spread + 0.02 * ripple;
	float height = arch * (lift + spread * 0.91 + 0.53 * twist + 0.12 * ripple) * side;
	return vec3(radius * cos(angle), height, radius * sin(angle));
}

vec3 grain_path(vec4 seed, float t, float azimuth) {
	float radius = 3.2 + seed.y * 9.0;
	float angle = azimuth + t * (0.004 + 0.026 * seed.z * seed.z);
	float height = (seed.x - 0.5) * (0.45 + 5.0 * seed.y) * sin(angle + seed.z * 29.0);
	return vec3(radius * cos(angle), height, radius * sin(angle));
}

vec2 project_point(vec3 p) {
	vec3 rel = p - u_eye;
	return u_center + vec2(dot(rel, u_right), -dot(rel, u_up)) * u_focus / max(dot(rel, u_fwd), 1.0);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float t = UV.x;
	family = seed.w;
	turbulence = vec3(t * 1.25 - 0.16 * u_clock, seed.y * 0.37 + seed.x * 3.0, seed.z);
	vec3 p;
	vec3 next;
	float width;
	if (family < 0.75) {
		float epoch = seed.x * 47.0 + u_clock * (0.39 + 0.21 * seed.x);
		float rise = 0.5 + 0.5 * sin(epoch);
		float lift = 1.4 + 3.56 * rise;
		float phi = seed.x * 23.5 + u_clock * (0.18 + seed.x * 0.1);
		float current = fract((0.24 + 0.07 * seed.x) * u_clock + seed.x * 19.7 + 0.16 * seed.y);
		vec3 tint = mix(vec3(1.0, 0.20, 0.024), vec3(0.035, 0.46, 1.0), smoothstep(0.18, 0.86, seed.x));
		if (family < 0.25) {
			float knot = exp(-abs(t - current) * 44.0);
			float shimmer = 0.52 + 0.48 * sin(23.0 * t + seed.z * 2.5 - u_clock * 3.1);
			float power = sin(t * PI) * rise * rise * (0.035 + 0.135 * shimmer + 1.1 * knot);
			emission = tint * power * (0.54 - 0.47 * seed.z);
			width = 0.009 + 0.159 * seed.z * seed.z;
		} else {
			// Hot grains trace the same arched path as the gas. Fade at both
			// footpoints before wrapping, with just a short trail at speed.
			float age = fract(seed.y * 19.3 + seed.z * 2.2 + u_clock * (0.21 + 0.11 * seed.z));
			t = age + (t - 0.5) * (0.0026 + 0.004 * seed.z);
			float glint = 0.5 + 0.5 * cos(13.0 * age + 3.0 * seed.x + seed.z * 9.0);
			emission = mix(tint, vec3(1.0), 0.18) * sin(age * PI) * rise * rise * (0.22 + 1.2 * glint * glint);
			width = 0.005 + 0.008 * seed.z;
		}
		p = loop_path(seed, t, lift, phi);
		next = loop_path(seed, t + 0.003, lift, phi);
	} else {
		float omega = 0.82 / (1.0 + 3.8 * seed.y);
		float phi = seed.x * 138.0 + u_clock * omega;
		p = grain_path(seed, t, phi);
		next = grain_path(seed, t + 0.05, phi);
		float glow = 0.5 + 0.5 * cos(2.2 * phi + seed.z * 10.0);
		emission = mix(vec3(1.0, 0.39, 0.048), vec3(0.28, 0.72, 1.0), smoothstep(0.64, 1.0, seed.x));
		emission *= (0.06 + glow * glow) * (0.06 + 1.0 * seed.z * seed.z);
		width = 0.005 + 0.011 * seed.z;
	}
	vec2 center = project_point(p);
	vec2 dir = project_point(next) - center;
	vec2 normal = vec2(-dir.y, dir.x) / max(length(dir), 0.0001);
	// Avoid a bright cusp where a loop turns directly towards the eye.
	if (family < 0.75) {
		float depth = max(dot(p - u_eye, u_fwd), 1.0);
		float spread = length(dir) * depth / max(length(next - p) * u_focus, 0.001);
		emission *= smoothstep(0.025, 0.46, spread);
	}
	float half_width = max(1.12, u_shadow * width);
	VERTEX = center + (2.0 * UV.y - 1.0) * half_width * normal;
	depth_fade = smoothstep(-0.45, 0.45, dot(p, u_fwd));
	emission *= u_gain * min(1.0, width * u_shadow / half_width);
}

void fragment() {
	vec2 uv = FRAGCOORD.xy / u_size;
	float behind = texture(bh_tex, uv).a * depth_fade;
	float d = length(FRAGCOORD.xy - u_center) / u_shadow;
	float side = 2.0 * UV.y - 1.0;
	float falloff = exp(-side * side * 4.0);
	if (family < 0.25) {
		// A narrow core and a soft, turbulent envelope share the same orbit.
		vec2 uv_flow = turbulence.xy + vec2(0.0, side * turbulence.z * 0.12);
		// Keep the same thread scale on small viewports without a row of
		// single-pixel highlights when the quality scaler pulls back.
		float lod = clamp(log2(84.0 / u_shadow), 0.0, 2.2);
		vec2 wind = textureLod(noise_tex, uv_flow, 2.7 + lod).rg;
		float wisps = textureLod(noise_tex, uv_flow * vec2(2.3, 3.7) + wind * 0.18, 1.6 + lod).r;
		vec2 threads = uv_flow * vec2(4.0, 13.0) + 0.27 * wind + vec2(wisps * 0.3, -0.08 * u_clock);
		vec2 fragments = textureLod(noise_tex, threads, 2.6 + lod).gb;
		float edge = side + turbulence.z * ((wisps - 0.5) * 0.9 + (fragments.y - 0.5) * 0.36);
		float heat = smoothstep(0.39, 0.81, wind.x * 0.7 + wisps * 0.3);
		falloff = exp(-edge * edge * 5.0) * (0.035 + 4.2 * heat * wisps);
		falloff *= mix(0.24, 2.1, smoothstep(0.17, 0.62, fragments.x));
		falloff *= 1.0 - smoothstep(0.62, 1.0, abs(side));
	} else {
		falloff *= sin(UV.x * PI);
	}
	COLOR = vec4(emission * falloff * (1.0 - behind) * smoothstep(1.0, 1.14, d), 0.0);
}
