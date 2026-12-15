shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_field.gdshaderinc"

varying vec3 local;
varying vec3 local_eye;

void vertex() {
	local = VERTEX;
	local_eye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	float r = optics.x * 0.556;
	local_eye = (local_eye - vec3(0.0, 0.0, optics.x * 0.121)) / max(r, 0.0001);
	VERTEX = VERTEX * r + vec3(0.0, 0.0, optics.x * 0.121);
}

// Evaluate the turbulent density in disk coordinates. Advect the inner
// material faster than the outer edge and filter the last octave in screen space.
float turbulence(float distance, vec2 direction, float time) {
	float radial = distance * 23.0;
	float drift = time / (1.2 + abs(distance));
	vec2 q = turn(drift) * direction;
	float curl = 1.8 * q.x + sin(radial * 0.4 - drift + q.y * 3.2);
	float phase = radial + 1.3 * curl + 0.43 * sin(3.2 * radial + 7.0 * q.y - time);
	float filament = stripe(sin(phase * 1.63 + q.x * 6.3), 0.21);
	float fibers = stripe(sin(phase * 2.63 + curl * 3.1), 0.14);
	float eddy = 0.46 + 0.29 * sin(phase) + 0.21 * cos(phase * 1.8 + q.y * 4.5);
	return 0.27 + eddy + 0.92 * filament + 0.68 * fibers * detail;
}

vec3 accretion(vec2 xy, float radius, float t) {
	vec2 p = turn(-0.26 - 0.13 * sin(t * 0.44) + 0.3 * form.z) * xy;
	float r = length(p);
	float x = r - radius;
	vec2 unit = p / max(r, 0.001);
	float bend = sq(radius / max(r, radius));
	// The near edge sweeps across the lower third of the shadow. The far
	// edge is mapped onto an Einstein arc above and below the aperture.
	float y = p.y + 0.175 + 0.019 * sin(p.x * 4.6 - t * 0.42);
	float u = y * (3.9 + 0.46 * sin(t * 0.72)) / (0.69 + sq(p.x));
	float v = x * (3.2 - 1.97 * abs(unit.x)) + 0.16 * unit.y * sin(2.4 * unit.x - t);
	float brightness = 0.77 - 0.42 * p.x;
	float body = turbulence(v, unit, t * 2.1);
	float near_edge = turbulence(u, vec2(p.x, 0.71), t);
	float skirt = exp2(-max(0.0, v) * 3.5) * smoothstep(-0.12, 0.03, x);
	float disk = exp2(-4.2 * abs(u)) * (0.25 + 0.75 * smoothstep(0.0, 0.67, abs(p.x)));
	float dust = bell(u * 2.32 - 0.06) * (0.47 + 0.81 * near_edge);
	float bridge = stripe(u - 0.04 * sin(p.x * 5.5 + t), 0.039) + 0.54 * stripe(u - 0.095, 0.019);
	vec3 gas = mix(COBALT, primary.rgb, 0.4 + 0.4 * bend);
	gas = mix(gas, CHAMPAGNE, 0.64 * smoothstep(0.09, 0.81, p.x));
	vec3 edge = mix(ICE, CHAMPAGNE, smoothstep(-0.17, 0.86, p.x));
	vec3 plume = body * skirt * (gas * 0.85 + 0.27 * ICE * bend);
	return brightness * (plume + gas * (disk + 0.51 * dust) + edge * (1.27 * bridge + 0.75 * disk * near_edge));
}

void fragment() {
	vec3 ray = normalize(local - local_eye);
	vec3 closest = local - dot(local, ray) * ray;
	vec2 p = closest.xy;
	float t = motion.y;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float pulse = exp2(-6.0 * wave.w) + abs(optics.z);
	float radius = 0.357 + optics.y * 0.112 + 0.012 * sin(t * 2.7);
	float x = r - radius;
	float caustic = 0.5 + 0.5 * sin(a * 3.0 - 0.55 * t + sin(2.0 * a + 0.28 * t));
	float rim = stripe(x, 0.014) + 0.34 * stripe(x - 0.048, 0.007);
	vec3 tint = mix(COBALT, primary.rgb, 0.59 + 0.39 * sin(a * 2.0 - 0.48 * t));
	vec3 light = accretion(p, radius, t);
	light += tint * (0.41 * bell(x / 0.074) + 0.13 * bell((x + 0.051) / 0.066));
	light += (ICE + primary.rgb * 0.66) * rim * (1.24 + 0.82 * caustic + pulse);
	light += mix(COBALT, primary.rgb, 0.76) * stripe(x + 0.047, 0.006) * 0.6;
	light += vec3(0.1, 0.41, 0.95) * (0.24 * bell(r * 6.0));
	float star = bell(r / (0.041 + 0.014 * pulse + 0.008 * optics.w));
	float beam = stripe(p.y, 0.006) * exp2(-5.4 * abs(p.x));
	float crossbeam = stripe(p.x, 0.005) * exp2(-11.0 * abs(p.y));
	light += (vec3(1.7) + ICE * 1.55) * star;
	light += (beam + 0.72 * crossbeam) * (0.83 + pulse * 0.55) * ICE;
	light += primary.rgb * (0.52 + 0.64 * pulse) * exp2(-14.0 * r);
	light += mix(CHAMPAGNE, FAULT, step(optics.z, -0.001)) * abs(optics.z) * exp2(-5.0 * abs(x));
	ALBEDO = finish_light(light + NIGHT * 0.22);
}
