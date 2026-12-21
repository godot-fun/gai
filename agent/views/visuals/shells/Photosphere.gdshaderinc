// Surface coordinates rotate with the photosphere. The 3D lattice keeps
// granulation continuous around the poles and across the longitude seam.
float plasma(vec3 q) {
	return textureLod(turbulence, q / float(textureSize(turbulence, 0).x), 0.0).r;
}

float convection(vec3 q) {
	float n = 0.0;
	float a = 0.51;
	for (int i = 0; i < 5; i++) {
		n += a * plasma(q);
		q = q.yzx * 2.14 + vec3(3.7, 8.3, 1.9);
		q.xy = spin(q.xy, 0.73);
		a *= 0.51;
	}
	return n;
}

vec3 photosphere(vec3 normal, float mu, float t, float giant) {
	vec3 q = normal;
	q.xy = spin(q.xy, -0.39);
	q.xz = spin(q.xz, TAU * t * 2.0 + q.y * q.y * 0.83);
	vec3 anchor = vec3(fract(star_seed * 0.0317), 0.35, 0.67) * 57.0;
	vec3 p = q * 3.5 + anchor;
	vec3 drift = vec3(cos(TAU * t * 3.0), sin(TAU * t * 3.0), cos(TAU * t * 2.0));
	vec3 swirl = vec3(convection(p + drift * 0.56), convection(p.zxy + 9.7), convection(p.yzx - drift * 0.42)) - 0.5;
	vec3 field = p + swirl * 1.26;
	float cell = convection(field * 2.7 + 0.38 * drift);
	float fibrils = convection(field * 6.2 + 1.9 * swirl + cell * 1.9);
	float grains = convection(q * 94.0 + 4.5 * swirl + drift);
	float lanes = exp(-abs(fibrils - 0.49) * 28.0);
	float spots = smoothstep(0.46, 0.64, swirl.x - swirl.y + 0.36 * (cell - 0.5));
	float temp = (cell - 0.5) * 0.91 + (fibrils - 0.5) * 0.48 + (grains - 0.5) * 0.39 + 0.105 * lanes;
	temp += 0.52 - giant * 0.105 - spots * 0.39;
	temp *= 0.33 + 0.69 * pow(max(mu, 0.0), 0.45);
	vec3 dark = vec3(0.25, 0.018, 0.007);
	vec3 flame = mix(vec3(1.0, 0.51, 0.064), vec3(0.99, 0.19, 0.027), giant);
	vec3 lit = mix(dark, flame, smoothstep(0.06, 0.49, temp));
	lit = mix(lit, vec3(1.0, 0.95, 0.62), smoothstep(0.43, 0.72, temp));
	return lit + vec3(0.84, 0.32, 0.05) * pow(1.0 - clamp(mu, 0.0, 1.0), 8.0);
}

// Thin magnetic arches rooted at pairs of points on the limb. Secondary
// strands follow each arch with a slightly different height and lifetime.
float prominences(vec2 radial, float r, float t) {
	float result = 0.0;
	for (int i = 0; i < 11; i++) {
		float id = float(i);
		float angle = id * 2.4 + 0.22 * sin(7.0 * id) + t * 1.6;
		vec2 local = spin(radial, angle);
		if (local.x < 0.84) {
			continue;
		}
		float age = fract(t * (3.0 + mod(id, 4.0)) + id * 0.618);
		float life = pulse_window(age, vec4(0.0, 0.22, 0.62, 1.0));
		float size = 0.042 + 0.19 * pow(fract(id * 0.384 + 0.5), 1.6);
		float shear = 0.65 * sin(id * 17.5) + 0.27 * cos(id * 13.0 + age * 5.0);
		float u = (local.y - shear * (r - 1.0)) / size;
		float height = size * (0.26 + 1.75 * age);
		float noise = convection(vec3(radial * 20.0, r * 17.0 + age * 2.0)) - 0.5;
		float v = (r - 0.986) / height;
		float d = length(vec2(u + 0.19 * sin(v * 5.0 + id), v)) - 1.0 + noise * 0.83;
		float braid = 0.11 * sin(8.0 * u + id - age * 12.0 + noise);
		float plasma_flow = 0.65 + 0.35 * sin(u * 5.0 - 13.0 * age + noise * 4.0);
		result += smoothstep(0.84, 0.955, local.x) * life * plasma_flow * (exp(-abs(d) * 23.0) + 0.66 * exp(-abs(d + 0.18 + braid) * 24.0)
			+ 0.5 * exp(-abs(d - braid) * 31.0) + 0.38 * exp(-abs(d) * 3.0));
	}
	return result;
}

#include "MagneticArc.gdshaderinc"

// Bright convective boundaries spread over the red supergiant before it
// implodes. These move with the sphere and disappear with the photosphere.
vec3 dying_surface(vec3 color, vec3 normal, float mu) {
	float heat = pulse_window(blast_age, vec4(-2.85, -1.04, -0.82, -0.22));
	if (heat <= 0.0) {
		return color;
	}
	vec3 q = normal * 4.7 + vec3(fract(star_seed * 0.17) * 13.1, blast_age * 0.48, 0.0);
	float eddy = convection(q);
	float tear = convection(q * 2.7 + eddy * 1.8 - 0.33 * blast_age);
	float veins = gaussian((eddy + 0.18 * tear - 0.605) * 31.0);
	float knots = smoothstep(0.49, 0.79, tear + 0.42 * (eddy - 0.50));
	float rupture = heat * (0.63 * veins + 1.24 * knots + 0.27 * gaussian(mu * 6.7));
	return color * (1.0 - 0.43 * heat) + vec3(1.23, 0.87, 0.49) * rupture;
}

// The brief blue-white breakout outruns the matter. The glare contracts
// as the hot leading edge grows, keeping the blast front legible.
vec3 breakout_light(vec2 delta) {
	float age = blast_age;
	float life = pulse_window(age, vec4(-0.115, 0.064, 2.2, 4.7));
	if (life <= 0.0) {
		return vec3(0.0);
	}
	float r = length(delta);
	float flash = exp(-max(0.0, age - 0.09) * 3.14);
	float burn = exp(-max(0.0, age) * 1.31);
	vec2 direction = delta / max(r, 0.0001);
	float rays = convection(vec3(direction * 27.0, r * 2.3 - age * 3.8));
	float shafts = pow(max(0.0, 1.62 * rays), 4.0);
	float glow = exp(-r * (10.6 + 6.8 * age)) * (2.6 * burn + 2.41 * flash);
	float sweep = exp(-abs(delta.y) * 142.0 - abs(delta.x) * 2.1);
	float crosslight = exp(-abs(delta.x) * 279.0 - abs(delta.y) * 10.8);
	vec3 core = vec3(0.78, 0.92, 1.0) * (glow + (sweep + 0.68 * crosslight) * (1.69 * flash + 0.36 * burn));
	vec3 halo = vec3(0.31, 0.53, 1.0) * (0.65 + 0.84 * shafts) * flash * exp(-r * 2.6);
	float engine = pulse_window(age, vec4(0.16, 0.82, 1.91, 3.23));
	vec3 afterglow = vec3(1.0, 0.83, 0.56) * (1.79 + 1.46 * shafts) * exp(-r * 14.1);
	afterglow += vec3(0.67, 0.84, 1.0) * (sweep * 0.78 + crosslight * 0.52 + exp(-r * 31.0) * 2.33);
	return life * (core + halo + vec3(1.0, 0.54, 0.27) * shafts * burn * exp(-r * 6.7)) + afterglow * engine;
}

// Intersect the camera ray with a sphere. The impact parameter also gives
// the projected limb and angular size, including at the closest approach.
vec4 star_light(vec3 ray, vec2 screen, float focal, float t) {
	vec3 eye = eye_position() / stellar_radii.x;
	vec3 center = camera_space(-eye);
	vec2 delta = screen - (camera_path.yz + center.xy * focal / max(0.001, -center.z)) * vec2(1.0, -1.0);
	float b = -dot(eye, ray);
	float r = length(cross(eye, ray));
	float close = near_surface();
	float time = t * STELLAR_SECONDS;
	float giant = smoothstep(0.39, 0.62, t);
	float remnant = pulse_window(blast_age, vec4(-0.54, -0.04, 21.0, 29.0));
	float hot = smoothstep(0.103, 0.25, t) * (1.0 - smoothstep(-1.0, -0.115, blast_age));
	float halo = exp(-max(r - 1.0, 0.0) * 2.1) * (1.0 - smoothstep(3.0, 4.0, r));
	float aa = max(0.00001, fwidth(r) * 0.71);
	float disc = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, r)) * pulse_window(t, vec4(0.02, 0.14, 0.85, 0.98)) * step(0.0, b);
	vec3 fire = mix(vec3(1.0, 0.57, 0.17), vec3(1.0, 0.21, 0.06), giant);
	vec3 color = vec3(0.0);
	float mu = sqrt(max(0.0, 1.0 - r * r));
	float limit = b > 0.0 && r < 1.0 ? b - mu : 8.0;
	if (disc > 0.0) {
		vec3 normal = eye + ray * (b - mu);
		if (close < 1.0) {
			color = photosphere(normal * vec3(1.0, -1.0, 1.0), mu, t, giant);
			color = dying_surface(color, normal, mu);
		}
		if (close > 0.0) {
			float footprint = max(0.0, b - mu) / (focal * render_size.y * max(mu, 0.03));
			color = mix(color, granulation(normal, ray, mu, time, footprint), close);
		}
		color = mix(color, vec3(0.78, 0.92, 1.0), remnant) * disc;
	}
	if (close < 1.0 && b > 0.0 && r > 1.0 - aa && r < 4.0 && hot > 0.0) {
		vec2 radial = delta / max(0.00001, length(delta));
		float corona = convection(vec3(radial * 12.0, t * 13.0 + r * 0.86));
		float filaments = convection(vec3(radial * 54.0, t * 19.0 + r * 2.1));
		float rays = pow(0.13 + corona * 1.12, 3.0) * (0.25 + filaments);
		float loops = r < 1.65 ? prominences(radial, r, t) * (1.0 - smoothstep(1.43, 1.65, r)) : 0.0;
		float spicules = exp(-abs(r - 1.0) * 43.0) * pow(1.62 * filaments, 3.0);
		color += fire * hot * (1.0 - close) * (1.0 - disc) * (halo * rays * 0.66 + loops * 1.35 + spicules + 0.58 * exp(-abs(r - 1.0) * 31.0));
	}
	if (close > 0.0) {
		float altitude = max(0.0, length(eye + ray * max(0.0, b)) - 1.0);
		vec3 tangent = eye + ray * max(0.0, b);
		float mist = convection(tangent * 46.0 + vec3(0.0, 0.0, -0.28 * time));
		float limb = exp(-altitude * 188.0) * (0.29 + 1.23 * mist);
		color += vec3(1.0, 0.24, 0.042) * close * (1.0 - disc) * (limb + 0.12 * mist);
		float jitter = fract(52.982 * fract(dot(screen * render_size.y, vec2(0.06711, 0.005837))));
		vec4 jets = spicules(eye, ray, b, r, limit, time, jitter);
		color = color * (1.0 - jets.a * close) + jets.rgb * close;
		color += prominences_3d(eye, ray, limit, time) * close;
	}
	float birth = pulse_window(t, vec4(0.137, 0.193, 0.201, 0.28));
	vec3 tint = mix(fire, vec3(0.46, 0.78, 1.0), remnant);
	if (center.z < 0.0) {
		color += tint * (0.17 * hot * (1.0 - close) * exp(-r * 0.72) + birth * exp(-length(delta) * 9.0) * 0.75);
		color += stellar_point(delta / (1.0 + 2.1 * birth)) * (1.0 - hot) * (0.35 + 0.65 * remnant + birth);
		color += breakout_light(delta);
	}
	return vec4(color, disc);
}
