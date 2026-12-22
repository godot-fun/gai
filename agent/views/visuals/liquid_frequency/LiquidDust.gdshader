shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// The strip samples the trajectory at several ages. A projected tangent
// controls the local width even when the camera looks down an orbit.
#include "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
#include "res://agent/views/visuals/liquid_frequency/LiquidState.gdshaderinc"

uniform float u_phase = 0.0;
uniform float u_trail = 0.05;
uniform float u_explode = 0.0;
uniform float u_burst_age = 0.0;
uniform float u_gather = 0.0;
uniform float u_gather_rate = 0.0;
uniform mat3 u_launch = mat3(1.0);
uniform float u_width = 0.009;
uniform float u_intensity = 1.0;
uniform bool u_light_theme = false;

varying vec2 v_uv;
varying vec3 v_tint;
varying float v_bright;
varying float v_head;
varying float v_soft;

vec3 dust_pos(vec4 s, float ph, float age) {
	float group = min(floor(s.w * 3.0), 2.0);
	float r = 1.55 + s.x * s.x * 2.1;
	float speed = (0.35 + 0.65 * s.y) * 1.3 / sqrt(r);
	float a = s.z * 6.2832 + ph * speed * (group == 1.0 ? -1.0 : 1.0);
	float lane = fract(s.w * 3.0);
	float wave = 0.075 * sin(a * 3.0 + ph * 0.28 + group * 2.1);
	float width = 0.042 + 0.19 * s.x * s.x;
	vec3 p = vec3(cos(a) * r, (lane - 0.5) * width * r + wave, sin(a) * r);
	p.yz = lf_rot2(0.22 + group * 0.32) * p.yz;
	p.xy = lf_rot2(group * 0.45 - 0.3) * p.xy;
	p += 0.08 * sin(p.yzx * 1.3 + ph * 0.25 + s.w * 6.0);

	if (u_mode_w.z > 0.001) {
		// Three finer streams rotate around the crystal trefoil's moving tangent.
		float u = s.z * 6.283185 + ph * (0.25 + 0.11 * s.x);
		float c = cos(2.0 * u);
		float b = sin(2.0 * u);
		float radius = 2.0 + cos(3.0 * u);
		float slope = -3.0 * sin(3.0 * u);
		vec3 knot = vec3(radius * c, 1.1 * sin(3.0 * u), radius * b) * 0.52;
		knot *= 1.0 + u_bass * 0.22 + u_kick * 0.12;
		vec3 tangent = normalize(vec3(slope * c - 2.0 * radius * b, 3.3 * cos(3.0 * u), slope * b + 2.0 * radius * c));
		vec3 binormal = normalize(cross(tangent, vec3(0.0, 1.0, 0.0)));
		float phase = 4.0 * u + 2.0944 * group + ph * 0.45 + lane * 0.52;
		float tube = 0.05 + 0.10 * s.y * s.y + 0.028 * sin(3.0 * u + ph);
		knot += (cos(phase) * binormal + sin(phase) * cross(binormal, tangent)) * tube;
		knot += (s.xyw - 0.5) * (0.014 + 0.24 * lane * lane);
		knot.yz = lf_rot2(1.05) * knot.yz;
		p = mix(p, transpose(u_rot) * knot, u_mode_w.z);
	}
	if (u_mode_w.w > 0.001) {
		float rin = mix(2.7, 0.47, age) * (1.0 - 0.6 * u_collapse);
		float ai = s.z * 6.283185 + age * (16.0 + age * 18.0);
		float h = (s.y - 0.5) * 0.085 + 0.018 * sin(ai * 2.0 - ph * 0.45);
		vec3 disk = vec3(cos(ai), h, sin(ai)) * rin;
		disk.yz = lf_rot2(0.32) * disk.yz;
		disk.xy = lf_rot2(-0.18) * disk.xy;
		p = mix(p, disk, u_mode_w.w);
	}
	return p;
}

// Six shearing arms launch at different speeds. The more distant particles
// keep turning as the center starts to recapture the slower grains.
vec3 ejecta(vec4 s, float lag) {
	float age = max(0.0, u_burst_age - lag);
	float flight = 1.0 - exp(-2.4 * age);
	float gather = max(0.0, u_gather - lag * u_gather_rate);
	float pull = smoothstep(0.0, 0.86 + 0.12 * s.x, gather);
	float reach = (2.51 + 0.34 * (s.y - 0.5)) * (1.0 - 0.15 * u_mode_w.y);
	float radius = (0.07 + flight * (0.14 + reach * s.x * (0.71 + 0.29 * s.x))) * (1.0 - 0.96 * pull);
	float scatter = s.w - 0.5;
	float plume = scatter * scatter;
	float angle = floor(s.z * 6.0) * (LF_PI / 3.0) + (0.17 + plume * 2.2) * (s.y - 0.5)
		+ age * (1.58 - 0.71 * s.x) + 1.8 * pull - 0.96 * radius;
	float height = scatter * (0.055 + plume * 2.0) + 0.13 * sin(2.0 * angle + age);
	vec3 p = radius * vec3(cos(angle), height, sin(angle));
	p.yz = lf_rot2(1.12) * p.yz;
	return u_launch * p;
}

vec3 position_at(vec4 seed, float lag, float age, float rate) {
	// Clamp to this particle's own birth. No strip can bridge the disk on a wrap.
	vec3 p = dust_pos(seed, u_phase - lag, max(0.0, age - rate * lag));
	if (u_explode > 0.001) {
		float blend = u_explode * smoothstep(0.0, 0.16, u_burst_age);
		p = mix(p, ejecta(seed, lag), blend);
	}
	return p;
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float kind = fract(dot(seed, vec4(17.13, 4.119, 1.7, 6.7)));
	float bead = smoothstep(0.89, 0.98, kind);
	float thread = 1.0 - smoothstep(0.07, 0.28, kind);
	float filament = max(u_mode_w.z + u_mode_w.w, u_explode);
	float rate = 0.057 * (0.5 + seed.y);
	float age = fract(seed.x + u_phase * rate);
	float span = u_trail * (0.48 + 0.93 * seed.y + thread * 2.15) * (1.0 - 0.77 * bead);
	float along = VERTEX.x + 0.5;
	float lag = span * (1.0 - along);
	vec3 p = position_at(seed, lag, age, rate);
	vec3 prev = position_at(seed, lag + 0.003, age, rate);
	vec3 view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec3 velocity = mat3(VIEW_MATRIX) * (p - prev);
	vec2 tangent = velocity.xy - view.xy * (velocity.z / view.z);
	float speed = length(tangent);
	vec2 axis = speed > 1e-6 ? tangent / speed : vec2(1.0, 0.0);
	float pixel = max(1e-5, -2.0 * view.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	float width = u_width * (0.35 + 0.27 * seed.x + bead * 0.94 - thread * 0.10) / pixel;
	float defocus = smoothstep(1.3, 3.3, abs(length(CAMERA_POSITION_WORLD) + view.z)) * (0.34 + bead);
	float diameter = max(width, 2.1) + 1.85 * defocus;
	float path = speed * span / 0.003 / pixel;
	float extra = max(0.0, diameter * 1.55 - path);
	view.xy += pixel * (vec2(-axis.y, axis.x) * diameter * VERTEX.y * 2.0 + axis * extra * (along - 0.5));
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	v_uv = VERTEX.xy + 0.5;
	v_soft = defocus;
	v_head = bead;
	float twinkle = 0.68 + 0.32 * sin(u_time * (1.6 + 3.4 * seed.z) + seed.x * 40.0);
	float sweep = max(0.0, sin(6.2832 * (seed.z * 3.0 - u_phase * 0.18 + seed.w * 0.11)));
	float hot = pow(sweep, 8.0);
	float focus = mix(0.13, 1.0, smoothstep(0.81, 1.54, length(view.xy)));
	focus = mix(focus, 1.0, max(u_mode_w.z, u_explode));
	focus *= mix(1.0, smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(0.91, 1.0, age)), u_mode_w.w * (1.0 - u_explode));
	float strength = (0.36 + 0.68 * seed.y + bead * 0.65) * (0.61 + 1.7 * filament);
	float launch = smoothstep(0.11, 0.61, u_burst_age);
	float spread = mix(1.0, 0.09 + 0.91 * launch, u_explode);
	v_bright = spread * twinkle * strength * (0.88 + hot * 0.8) * min(width / diameter, 1.0) * focus * (0.78 + 0.83 * bead + thread * 0.6);
	float warm = smoothstep(0.89, 0.987, fract(seed.w * 7.3 + seed.y * 2.8));
	vec3 tint = mix(vec3(0.28, 0.66, 1.0), vec3(0.05, 0.38, 1.0), filament * 0.82);
	tint = mix(tint, vec3(0.85, 0.95, 1.0), 0.32 * hot + 0.43 * bead);
	tint = mix(tint, vec3(1.0, 0.55, 0.24), warm);
	v_tint = mix(tint, vec3(1.0, 0.38, 0.08), u_explode * (1.0 - u_gather) * smoothstep(0.55, 1.0, seed.y));
}

void fragment() {
	float x = v_uv.x;
	float y = 2.0 * v_uv.y - 1.0;
	float across = lf_gauss(y, 0.31 + v_soft * 0.07);
	float head = lf_gauss(x - 0.79, 0.10 + 0.09 * v_head);
	float trail = smoothstep(0.0, 0.91, x) * (1.0 - smoothstep(0.8, 1.0, x));
	float core = mix(trail, head, v_head * 0.70) + 0.32 * head;
	float halo = 0.1 * lf_gauss(y, 0.68) * core;
	float a = (across * core + halo) * v_bright * u_intensity;
	if (a < 0.005) {
		discard;
	}
	vec3 light = v_tint * (1.48 + head * 0.92 + across * 0.4);
	if (u_light_theme) {
		// On paper-white surfaces the trail needs a dark silver body. Only
		// the moving tip catches a highlight from the overhead strip.
		vec3 steel = v_tint * vec3(0.068, 0.092, 0.17);
		light = mix(steel, light, head * (0.08 + 0.75 * v_head));
	}
	ALBEDO = pow(clamp(light / LF_HDR_MAX, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
	ALPHA = 1.0 - exp(-a * 1.65);
}
