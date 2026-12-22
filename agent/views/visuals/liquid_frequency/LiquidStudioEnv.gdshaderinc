// Studio chrome environment shared by every metal surface of LIQUID FREQUENCY: the raymarched
// liquid, the crystal shards and the orbit rings. All layers sample the same moving light rig.
//
// The environment is analytic instead of a cubemap: infinitely sharp strip-light reflections are
// what makes chrome read as chrome, and every light can be animated per frame — flashes on the
// agent's beats, sweeps with the stream activity.

#define LF_PI 3.14159265359
// The Compatibility renderer writes an unshaded ALBEDO straight into an LDR target, so the metal
// encodes `linear / LF_HDR_MAX` gamma 2.2 and the grading pass decodes it back. That keeps roughly
// 1.6 stops of highlight headroom (blown-out strip-light reflections) in an 8-bit buffer.
#define LF_HDR_MAX 3.0

uniform mat3 u_env_rot;
uniform float u_env_i : hint_range(0.0, 4.0) = 1.0;
uniform float u_env_flash : hint_range(0.0, 4.0) = 0.0;
uniform float u_env_phase = 0.0;
uniform vec3 u_rim_dir = vec3(0.0, 0.0, -1.0);
uniform float u_rim_str : hint_range(0.0, 8.0) = 1.4;
uniform vec3 u_key_dir = vec3(0.4330, 0.7698, 0.3849);
uniform vec3 u_accent : source_color = vec3(0.62, 0.74, 1.0);

mat2 lf_rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

// Polynomial smooth-min: the metaball union every mode is built from.
float lf_smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float lf_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float lf_s_rect(vec2 p, vec2 b, float w) {
	vec2 q = abs(p) - b;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	return 1.0 - smoothstep(-w, w, d);
}

float lf_ang_diff(float a, float b) {
	float d = a - b;
	return mod(d + LF_PI, 2.0 * LF_PI) - LF_PI;
}

// Studio cards in reflected direction space. Graded edges keep the curvature visible
// even when a broad light fills most of a lobe.
float lf_gauss(float d, float width) {
	float q = d / width;
	return exp(-q * q);
}

// Convolution of a Gaussian light strip and the specular footprint.
// Keeping the integral fixed is particularly important on the thin outer torus.
float lf_strip(float offset, float width, float blur) {
	float variance = width * width + blur * blur;
	return width * inversesqrt(variance) * exp(-offset * offset / variance);
}

vec3 lf_studio_env(vec3 dir, float rough) {
	vec3 d = u_env_rot * dir;
	float y = d.y;
	float az = atan(d.z, d.x);
	float w = max(0.004, rough * 0.77);
	vec3 ice = vec3(0.19, 0.62, 1.0);
	vec3 amber = vec3(1.0, 0.47, 0.23);
	vec3 silver = vec3(0.82, 0.91, 1.0);

	// A dark sweep beneath the subject and a reflected silver floor.
	float floor_line = y + 0.68 + 0.13 * d.x - 0.095 * d.z;
	vec3 c = vec3(0.004, 0.008, 0.020);
	c += vec3(0.14, 0.21, 0.32) * smoothstep(0.10, 0.95, y);
	c += vec3(0.022, 0.043, 0.119) * lf_gauss(floor_line + 0.06, 0.27);
	float wing = 0.34 + 0.66 * smoothstep(-0.78, 0.64, d.x);
	c += silver * wing * (0.23 * lf_strip(floor_line, 0.066, w) + 0.48 * lf_strip(floor_line + 0.115, 0.009, w));
	c += ice * (0.24 + 0.76 * d.z * d.z) * 0.14 * lf_strip(floor_line - 0.125, 0.023, w);

	// A dark flag on one side of the blue horizon gives a crisp line
	// flanked by a broader gradient. It stays continuous around the sphere.
	float horizon = y + 0.08 + 0.15 * d.z * d.x + 0.09 * d.x;
	float band = 0.44 + 0.56 * (0.5 + 0.5 * sin(d.z * 5.0 + d.x + u_env_phase));
	c *= 1.0 - 0.62 * lf_strip(horizon - 0.065, 0.033, w);
	c += ice * band * (0.16 * lf_strip(horizon + 0.06, 0.115, w) + 1.55 * lf_strip(horizon, 0.021, w));
	c += vec3(0.27, 0.47, 1.0) * band * 1.14 * lf_strip(horizon + 0.059, 0.009, w);
	c += silver * band * 0.89 * lf_strip(horizon - 0.028, 0.006, w);

	// The overhead softbox has a graduated diffuser and a narrow accent
	// along the long side. A space between the cards stays deliberately dark.
	vec2 top = d.xz / max(y, 0.05);
	top *= lf_rot2(0.45);
	float gate = smoothstep(0.12, 0.46, y);
	float box = lf_s_rect(top - vec2(0.05, 0.0), vec2(1.22, 0.37), 0.069 + 2.1 * w);
	float ramp = smoothstep(-0.42, 0.35, top.y);
	float baffle = 1.0 - 0.90 * lf_strip(top.y - 0.22, 0.044, 1.5 * w);
	c += vec3(1.0, 0.986, 0.965) * box * gate * baffle * (0.07 + 2.25 * ramp * ramp);
	c += gate * silver * 1.9 * lf_strip(top.y + 0.46, 0.028, 1.6 * w) * lf_gauss(top.x - 0.1, 0.95);
	float key = lf_ang_diff(az, 0.83 + 0.32 * y);
	c += silver * 0.72 * lf_gauss(key, 0.55) * lf_strip(y - 0.36, 0.22, w);

	// Silver, ice and champagne cards sweep at different angular speeds.
	for (int i = 0; i < 3; i++) {
		float a = float(i) * 2.094 + 1.93 + u_env_phase * (i == 1 ? -0.8 : 1.0);
		float x = lf_ang_diff(az, a + (i == 1 ? -0.6 : 0.35) * y);
		float mask = 1.0 - smoothstep(0.49, 0.94, abs(y - 0.05));
		float gain = 0.62 + 0.38 * sin(4.3 * y + float(i) * 2.3);
		vec3 tint = i == 0 ? silver : (i == 1 ? ice : amber);
		float shoulder = lf_strip(x + 0.095, 0.16, w) * 0.31;
		float strip = lf_strip(x, 0.038 + 0.019 * gain, w);
		float edge = lf_strip(x - 0.112, 0.010, w);
		float echo = lf_strip(x + 0.22, 0.014, w);
		c += mask * gain * (tint * (shoulder + (3.1 + u_env_flash * 1.55) * strip + echo * 0.58)
			+ mix(tint, silver, 0.68) * edge * 1.8);
	}

	float rim = max(dot(dir, u_rim_dir), 0.0);
	float grazing = pow(rim, 23.0) * 0.9 + pow(rim, 8.0) * 0.16;
	vec3 env = c * u_env_i + mix(ice, u_accent, 0.42) * grazing * u_rim_str;
	// High-curvature pixels see a mixture of studio directions.
	return mix(env, vec3(0.15, 0.21, 0.32) * u_env_i, smoothstep(0.09, 0.42, rough) * 0.86);
}

// Polished chrome: Schlick Fresnel over a silver F0, mirror env + sharp key spec.
vec3 lf_chrome_f(vec3 n, vec3 rd) {
	float NoV = clamp(dot(n, -rd), 0.0, 1.0);
	vec3 F0 = vec3(0.84, 0.86, 0.89);
	return F0 + (vec3(1.0) - F0) * pow(1.0 - NoV, 5.0);
}

vec3 lf_chrome(vec3 n, vec3 rd, float rough, float occ) {
	vec3 r = reflect(rd, n);
	vec3 col = lf_studio_env(r, rough) * lf_chrome_f(n, rd);
	vec3 h = normalize(u_key_dir - rd);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float r2 = 0.00075 + rough * rough;
	float spec = 0.0055 / r2 * exp((nh - 1.0) / r2);
	col += vec3(1.0, 0.98, 0.95) * (spec + pow(nh, 97.0) * 0.23) * u_env_i;
	return col * occ;
}
