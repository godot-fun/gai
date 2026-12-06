// Shared constants, hash/noise helpers, procedural star field, equirect sky sampling
// and the heat ramp for EVENT HORIZON. Ported from the WebGL film's GLSL chunks.

const float EH_PI = 3.14159265359;
const float EH_TAU = 6.28318530718;

float eh_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 eh_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

vec2 eh_hash21(float n) {
	return fract(sin(vec2(n * 12.9898, n * 78.233)) * 43758.5453);
}

float eh_hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 eh_hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float eh_vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = eh_hash13(i);
	float n100 = eh_hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = eh_hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = eh_hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = eh_hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = eh_hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = eh_hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = eh_hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y), mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

float eh_fbm3(vec3 p, int oct) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 8; i++) {
		if (i >= oct) {
			break;
		}
		s += a * eh_vnoise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

vec3 eh_star_tint(float t, float cool) {
	vec3 c = mix(vec3(1.0, 0.66, 0.42), vec3(1.0, 0.94, 0.86), smoothstep(0.0, 0.45, t));
	c = mix(c, vec3(0.72, 0.84, 1.0), smoothstep(0.55, 1.0, t));
	return mix(c, vec3(0.78, 0.86, 1.0), cool);
}

// Crisp procedural point stars evaluated on the (already lensed) ray direction.
// Width follows the pixel footprint so they stay about one pixel at any resolution.
vec3 eh_star_layer_px(vec3 d, float scale, float density, float pix_ang, float gain, float cool) {
	vec3 c = floor(d * scale);
	float h = eh_hash13(c + 0.37);
	if (h > density) {
		return vec3(0.0);
	}
	vec3 sp = normalize(c + 0.3 + eh_hash33(c + 4.1) * 0.4);
	float ang = length(d - sp);
	float mag = pow(eh_hash13(c + 9.7), 6.0);
	float w = max(pix_ang * 0.5, 0.00012);
	float core = exp(-(ang * ang) / (w * w));
	float halo = exp(-ang / (w * 5.0)) * 0.02 * mag;
	return eh_star_tint(eh_hash13(c + 2.3), cool) * (core + halo) * (0.05 + mag * 6.0) * gain;
}

vec3 eh_star_field(vec3 d, float pix_ang, float density, float gain, float cool) {
	vec3 col = eh_star_layer_px(d, 190.0, 0.012 * density, pix_ang, 0.5 * gain, cool);
	col += eh_star_layer_px(d, 70.0, 0.03 * density, pix_ang, 1.0 * gain, cool);
	return col;
}

// Equirectangular baked sky. v = 0 at the north pole, u wraps the longitudes.
vec2 eh_sky_uv(vec3 d) {
	float u = atan(d.z, d.x) / EH_TAU + 0.5;
	float v = acos(clamp(d.y, -1.0, 1.0)) / EH_PI;
	return vec2(u, v);
}

vec3 eh_heat_ramp(float t) {
	t = clamp(t, 0.0, 1.3) * 4.0;
	vec3 c0 = vec3(0.26, 0.018, 0.006);
	vec3 c1 = vec3(0.92, 0.20, 0.035);
	vec3 c2 = vec3(1.00, 0.52, 0.15);
	vec3 c3 = vec3(1.00, 0.80, 0.52);
	vec3 c4 = vec3(1.00, 0.95, 0.88);
	vec3 c5 = vec3(0.80, 0.88, 1.00);
	if (t < 1.0) {
		return mix(c0, c1, t);
	}
	if (t < 2.0) {
		return mix(c1, c2, t - 1.0);
	}
	if (t < 3.0) {
		return mix(c2, c3, t - 2.0);
	}
	if (t < 4.0) {
		return mix(c3, c4, t - 3.0);
	}
	return mix(c4, c5, min(t - 4.0, 1.0));
}

vec3 eh_aces(vec3 x) {
	return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3(0.0), vec3(1.0));
}

vec3 eh_to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

float eh_smooth(float a, float b, float x) {
	float t = clamp((x - a) / (b - a), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}
