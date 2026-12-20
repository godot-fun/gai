shader_type canvas_item;
render_mode unshaded;

// Coordinates are in units of the outer dial radius. Only this local quad
// is shaded, with no screen copy or dependency on the underlying chat.
uniform vec4 accent : source_color;
uniform vec4 spectrum : source_color;
uniform vec4 surface : source_color;
uniform vec4 glint : source_color;
uniform float clock_seconds;
uniform float tilt;
uniform float energy;
uniform float resolution;
uniform float hub_radius;
uniform float current_phase;
// Each packet stores horizontal position, original lane height and gain.
uniform vec3 packets[4];
uniform float intake_span;
uniform float impact;
uniform float settling;
uniform float charge;
uniform float pinch;
uniform float flash;
uniform vec2 reflected;
uniform float iris_pass;
uniform float quiet;
uniform bool light_mode;
// Run time and crossfade into an early completion.
uniform vec2 opening;

mat2 turn(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

#include "res://agent/views/visuals/quantum_circuit/QuantumLens.gdshaderinc"

// A moving crest and a longer wake, periodic across the azimuth seam.
float wake(float angle, float phase) {
	float lag = mod(phase - angle + PI, TAU) - PI;
	return exp(-abs(lag) * (lag < 0.0 ? 11.0 : 1.65)) * (1.0 - smoothstep(2.4, PI, abs(lag)));
}

// Intersect the refracted sightline with a smaller concentric sphere.
// The near and far intersections carry currents at different optical depths.
vec3 shell_hit(vec3 origin, vec3 ray, float radius, float side) {
	float along = -dot(origin, ray);
	float discriminant = along * along + radius * radius - 1.0;
	return (origin + ray * (along + side * sqrt(max(0.0, discriminant)))) / radius;
}

// A warped great circle with a braided bundle of smaller filaments.
// All phases are periodic in longitude so the seam stays invisible.
float current(vec3 n, float phase, float t, float px) {
	float a = atan(n.z, n.x + 0.00001);
	float d = n.y + 0.19 * sin(3.0 * a - t) + 0.08 * sin(5.0 * a + 1.4 * t);
	float spread = 0.078 * sin(2.0 * a - t * 0.8) + 0.032 * sin(7.0 * a + t);
	float crest = wake(a, phase);
	float w = max(px, 0.0035);
	float strands = beam(d, w) + 0.56 * beam(d + spread, w);
	strands += 0.32 * beam(d - spread * 0.76, w) + 0.17 * beam(d + 1.75 * spread, w);
	float silk = 0.5 + 0.5 * sin(110.0 * d + 2.0 * sin(9.0 * a - t * 1.5));
	strands += 0.22 * silk * beam(d, 0.09) * (1.0 - smoothstep(0.005, 0.015, px));
	float halo = beam(d, 0.065) * 0.32 + beam(d, 0.18) * 0.14;
	return (strands + halo) * (0.48 + 1.94 * crest + 0.61 * wake(a, phase + PI));
}

// Cylindrical coordinates give each particle its own radius and angular
// velocity. Wrap cell IDs at the angle seam to keep the orbit continuous.
float orbit_dust(vec2 p, float t, float pixel) {
	float r = length(p);
	float band = floor(r * 24.0);
	float seed = fract(sin(band * 63.37) * 276.32);
	float inner = 1.0 - smoothstep(12.0, 18.0, band);
	float phase = atan(p.y, p.x + 0.00001) / TAU + t * (0.008 + 0.018 * seed);
	phase += inner * current_phase * (0.036 + seed * 0.028);
	float id = mod(floor(phase * 48.0), 48.0);
	vec2 jitter = fract(sin(vec2(id * 87.31 + band, band * 94.72 + id)) * 432.17);
	vec2 local = vec2(fract(phase * 48.0), fract(r * 24.0)) - 0.5;
	local -= (jitter - 0.5) * 0.55;
	local *= vec2(TAU * r / 48.0, 1.0 / 24.0);
	float spark = 0.5 + 0.5 * sin(t * 2.0 + seed * 20.0 + id);
	float point = 1.0 - smoothstep(0.0, min(pixel * 1.65, 0.011), length(local));
	float envelope = smoothstep(0.30, 0.52, r) * (1.0 - smoothstep(1.12, 1.66, r));
	return point * envelope * spark * smoothstep(0.54, 0.85, jitter.x);
}

// Reflection of two strip lights on curved glass, with a dark gap between
// them. The light rig stays fixed while the structures inside turn.
float reflection(vec3 n) {
	vec3 ray = reflect(vec3(0.0, 0.0, -1.0), n);
	ray.xy = turn(0.66) * ray.xy;
	float key = beam(ray.y + 0.92, 0.024) + 0.36 * beam(ray.y + 0.87, 0.009);
	return key * smoothstep(-0.42, 0.28, ray.z) * beam(ray.x + 0.16, 0.29);
}

// A spiral of luminous gas seen through the pupil. Its radial shear keeps
// the wisps turning faster at the axis than at the shell. Integer angular
// frequencies close the seam; attenuate fine harmonics on small displays.
vec3 vortex(vec2 p, float phase, float px, float detail) {
	p.xy = turn(-0.42) * p.xy;
	p.y *= 1.16;
	float r = max(length(p), 0.01);
	float a = atan(p.y, p.x + 0.00001);
	float twist = a + 2.8 * log(r) + (0.58 - 0.15 * r) * sin(phase * 0.27) + phase * 0.51;
	float curl = sin(3.0 * twist + 0.45 * sin(5.0 * a + r * 13.0 - phase));
	float turbulence = 0.43 * sin(7.0 * twist + r * 16.0 + phase * 0.24)
		+ 0.24 * sin(13.0 * twist + 2.7 * curl - phase * 0.45)
		+ 0.12 * sin(31.0 * twist + 3.1 * curl + r * 11.0);
	float flow = twist + 0.15 * turbulence + 0.09 * sin(3.0 * a - phase);
	float gas = pow(0.5 + 0.5 * cos(3.0 * flow), 2.0);
	float knots = 0.5 + 0.5 * cos(9.0 * flow + turbulence * 2.0 + phase);
	float stream = beam(sin(1.5 * flow), max(0.024, px * 4.2));
	float fine = 0.5 + 0.5 * cos(32.0 * flow + turbulence * 3.0);
	float falloff = smoothstep(0.19, 0.31, r) * (1.0 - smoothstep(0.39, 0.95, r));
	float vortices = sin(17.0 * twist + 8.0 * r + turbulence * 2.0);
	float eddies = 0.5 + 0.5 * cos(5.0 * a + 14.0 * r + 1.7 * vortices - phase);
	float density = gas * (0.18 + knots * 0.48 + fine * 0.32 * detail * smoothstep(0.2, 1.0, r / (px * 92.0))) + stream * (0.52 + 0.87 * knots);
	vec3 color = mix(spectrum.rgb, accent.rgb, 0.5 + 0.5 * cos(flow + phase * 0.37));
	density *= 0.84 + 0.46 * eddies;
	return (color * density + glint.rgb * stream * knots * 0.46) * falloff;
}

vec3 glass(vec3 n, float r, float px, float t, float detail, vec3 hue) {
	vec3 ray = refract(vec3(0.0, 0.0, -1.0), n, 0.76);
	vec3 rear = shell_hit(n, ray, 0.94, 1.0);
	vec3 near = shell_hit(n, ray, 0.81, -1.0);
	rear.xy = turn(0.74 + 0.21 * cos(t * 0.36)) * rear.xy;
	rear.yz = turn(0.35 + 0.39 * cos(t * 0.55)) * rear.yz;
	near.xy = turn(-0.63 + 0.27 * sin(t * 0.43)) * near.xy;
	near.yz = turn(0.78 + 0.29 * sin(t * 0.5)) * near.yz;
	float back = current(rear, -current_phase * 0.86, -t * 0.6, px * 1.8);
	float front = current(near, current_phase, t * 0.72, px * 1.5);
	near.xy = turn(1.62) * near.xy;
	float crossflow = current(near, -current_phase * 0.65, t * 0.51, px * 1.2);
	float power = (0.81 + 0.62 * energy) * detail * (1.0 - 0.84 * settling);
	power *= (1.0 + 0.57 * charge) * (1.0 - 0.72 * pinch) * (1.0 - 0.85 * quiet);
	// Wide, soft reflection at the top, transmitted light opposite the key.
	float fresnel = pow(1.0 - n.z, 2.4);
	float key = reflection(n);
	float pin = pow(clamp(dot(n, normalize(vec3(-0.57, -0.62, 0.54))), 0.0, 1.0), 320.0);
	float glancing = pow(clamp(dot(n, normalize(vec3(0.64, 0.72, 0.26))), 0.0, 1.0), 44.0);
	float skylight = pow(max(0.0, -n.y), 3.0);
	float caustic = beam(n.z - 0.46, 0.078) * pow(max(0.0, n.y), 2.0);
	float rim = fresnel * 0.68 + caustic * 0.52;
	float hot = (0.74 - 0.32 * quiet) * beam(r - hub_radius - 0.05, 0.046);
	vec3 base = mix(surface.rgb, hue, 0.045 + 0.14 * skylight + rim * 0.52 + hot);
	float through = 0.30 + 0.60 * n.z;
	vec3 flux = spectrum.rgb * (back * through + 0.33 * crossflow);
	flux += accent.rgb * (front + 0.23 * crossflow);
	vec3 gas = vortex(n.xy * (0.85 + 0.15 * n.z), current_phase + charge * 1.8 + pinch, px, detail);
	flux += gas * 1.27;
	float brightest = max(front, max(back * through, crossflow * 0.56));
	vec3 film = 1.0 - exp(-power * (flux + 0.38 * brightest * brightest * glint.rgb));
	if (light_mode) {
		base = mix(base, hue, clamp(power * (brightest * 0.75 + length(gas) * 0.75), 0.0, 0.82));
	} else {
		base += (1.0 - base) * film;
	}
	vec3 reflection_color = light_mode ? vec3(1.0) : glint.rgb;
	return mix(base, reflection_color, clamp(key * 0.55 + rim * 0.38 + 0.12 * skylight + pin * 0.88 + glancing * 0.34, 0.0, 0.95));
}

// Dark aperture and bevels at the axis of the sphere. A pair of traveling
// highlights keeps the typography stationary against the moving light.
vec3 aperture(vec2 p, float r, float px, float t, vec3 hue, vec3 base) {
	float d = r - hub_radius;
	float a = atan(p.y, p.x + 0.00001);
	float facing = 0.5 + 0.5 * cos(a + 2.24);
	float highlight = pow(facing, 7.0) + pow(1.0 - facing, 12.0);
	float sweep = wake(a, t * 0.97) + wake(a, t * 0.97 + PI);
	float outer = beam(d - 0.044, px) * (0.16 + 0.84 * sweep);
	float marks = smoothstep(0.18, 0.37, cos(48.0 * a - t * 1.4));
	outer += marks * beam(d - 0.027, 0.006) * (0.2 + 0.55 * sweep) * smoothstep(90.0, 190.0, resolution);
	vec3 metal = mix(surface.rgb, hue, 0.11 + 0.68 * highlight);
	metal = mix(metal, glint.rgb, beam(d, px) * (0.42 + 0.57 * highlight));
	vec3 face = mix(surface.rgb, hue, 0.04 + 0.14 * facing * smoothstep(-0.14, 0.0, d));
	metal = mix(face, metal, smoothstep(-0.029, -0.019, d));
	vec3 body = mix(metal, base, smoothstep(0.004, 0.026, d));
	return mix(body, glint.rgb, outer);
}

// Concentric brushed edges reflect the two counter-rotating sweep heads.
// Keeping these details outside the glass separates it from the instrument.
vec2 bezel(vec2 p, float r, float px, float t) {
	float a = atan(p.y, p.x + 0.00001);
	float key = pow(abs(cos(a + 2.28)), 9.0);
	float rotor = wake(a, 0.52 * t) + wake(-a, 0.37 * t + PI);
	float bevel = beam(r - 0.807, px) + 0.58 * beam(r - 0.831, px);
	float ledge = beam(r - 0.954, px) + 0.56 * beam(r - 1.035, px);
	float grooves = (0.5 + 0.5 * cos(144.0 * a)) * beam(r - 0.92, 0.019);
	float shine = 0.11 + key * 0.53 + rotor * 0.46;
	float strength = (bevel + ledge) * shine + grooves * (0.11 + 0.52 * rotor);
	return vec2(strength, 0.72 * key + 0.36 * rotor);
}

// Continue each incoming filament through the shell. The projected slope
// keeps the beam thickness constant as it bends sharply toward the aperture.
float intake(vec2 p, float edge, float px) {
	float u = clamp(1.0 + p.x / intake_span, 0.0, 1.0);
	float bend = 1.0 - u * u * (3.0 - 2.0 * u);
	float slope = 6.0 * u * (1.0 - u) / intake_span;
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 packet = packets[i];
		if (packet.x < -1.46 || packet.z <= 0.0) {
			continue;
		}
		float gain = packet.z * smoothstep(-1.46, -0.74, packet.x);
		float dx = packet.x - p.x;
		float dy = p.y - packet.y * bend;
		float d = dy * inversesqrt(1.0 + slope * slope * packet.y * packet.y);
		float lag = exp(-max(0.0, dx) * 3.5) * smoothstep(-0.056, 0.0, dx);
		// Hold the four contact filaments until the iris closes.
		float ripple = 0.5 + 0.5 * cos((-p.x * 0.08 - packet.y * 0.03) * resolution + clock_seconds * 21.0);
		lag += (0.34 + 0.93 * pow(ripple, 4.0)) * charge * smoothstep(-0.44, -0.06, packet.x);
		float trail = (0.72 * beam(d, 1.04 * px) + 0.30 * beam(d, 0.044)) * lag;
		float tip = beam(length(vec2(dx * 0.66, dy)), max(0.014, 1.22 * px));
		float glow = beam(length(vec2(dx, dy)), 0.073);
		float spill = beam(edge, 0.016) * beam(length(vec2(dx, dy)), 0.14);
		sum += gain * (trail + 1.62 * tip + 0.36 * glow + 0.61 * spill);
	}
	// Compress overlapping beams smoothly so four arrivals keep distinct tips.
	return 1.0 - exp(-1.18 * sum);
}

// Gentle pulse for individual packets during reasoning. The final burst
// uses the larger shock surface so its front travels beyond the dial.
float discharge(vec2 p, float r, float px) {
	float attack = smoothstep(0.0, 0.08, impact);
	float tail = 1.0 - impact;
	float radius = mix(hub_radius, 1.55, 1.0 - tail * tail);
	float d = r - radius;
	float wave = beam(d, max(1.4 * px, 0.014)) + 0.31 * beam(d + 0.022, 0.078);
	wave += 0.28 * beam(d + 0.105, px);
	float contact_flash = beam(p.y, 1.32 * px) * beam(p.x, 0.83);
	contact_flash += 0.38 * beam(p.y, 0.06) * beam(p.x, 1.06);
	contact_flash += 0.82 * beam(r - hub_radius, 0.11);
	return min(1.0, 0.52 * attack * tail * (wave + tail * tail * contact_flash));
}

// Reflections of four converging arcs in the rotating interior. The crest
// sinks into the stationary hub and leaves a dark annulus around it.
vec3 compress_iris(vec3 body, vec2 p, float r, float px, vec3 hue) {
	float a = atan(p.y, p.x + 0.00001);
	float d = r - hub_radius;
	float band = mix(0.29, 0.048, pinch);
	float swirl = a - current_phase * 0.84 + d * 4.9 - 1.18 * pinch;
	float anchor = 0.5 + 0.5 * cos(4.0 * swirl);
	float boundary = d - band - 0.046 * sin(swirl * 4.0) * (1.0 - pinch);
	float fine = max(px, 0.007);
	float crest = beam(boundary, fine) * (0.36 + anchor);
	float knot = pow(anchor, 27.0) * beam(boundary, 1.84 * fine);
	crest += beam(boundary + 0.039, fine) * (0.26 + 0.25 * anchor);
	crest += beam(boundary, 0.084) * (0.20 + 0.76 * pow(anchor, 5.0));
	float trapped = beam(d - 0.025, fine) * (0.55 + pinch);
	float corona = 0.5 + 0.5 * cos(4.0 * a - current_phase * 4.7);
	float etch = beam(d - band - 0.065, fine) * (0.16 + 0.84 * corona);
	trapped += pinch * (etch + 0.41 * beam(d - 0.054, 0.055) * corona);
	float exposure = (crest + trapped + 1.67 * knot) * charge + beam(d, 0.12) * flash;
	float curtain = smoothstep(0.025, 0.18, d) * pinch;
	body = mix(body, surface.rgb, 0.57 * curtain);
	vec3 plasma = mix(hue, glint.rgb, 0.16 + 0.61 * anchor + 0.17 * pinch);
	body = mix(body, plasma, (1.0 - exp(-1.85 * exposure)) * smoothstep(0.0, fine * 2.0, d));
	return mix(body, light_mode ? glint.rgb : vec3(1.0), knot * charge);
}

// A plane of returning light traverses the volume. Project its intersection
// with the spherical shell onto a near and a rear caustic. The bright edges
// race around the circumference while the body of the wave stays translucent.
vec2 crossing(vec2 p, float r, float edge, float px) {
	float front = reflected.x;
	float dx = p.x - front;
	float radius = r - edge;
	float z = sqrt(max(0.0, radius * radius - r * r));
	float behind = smoothstep(-0.014, 0.06, dx);
	float phase = p.y * 19.0 + 2.9 * sin(p.y * 7.0 + 3.5 * front);
	float distortion = z * (0.22 - 0.054 * sin(phase) + 0.02 * sin(27.0 * r + 2.0 * phase));
	float near = dx - distortion * smoothstep(0.0, 0.31, abs(p.y));
	float far = dx + 0.21 * z * sin(p.y * 4.4);
	float waves = 0.5 + 0.5 * cos(phase + 36.0 * near);
	float sheet = beam(near, 1.3 * px) + 0.38 * beam(near - 0.022, px) + 0.22 * beam(far, 1.5 * px);
	float veil = beam(near, 0.075) * (0.22 + waves * 0.42);
	veil += behind * beam(dx - 0.12, 0.18) * (0.10 + 0.25 * pow(waves, 4.0));
	float skin = beam(edge, 1.51 * px) + 0.29 * beam(edge + 0.035, 1.03 * px);
	float contact = (skin + 0.47 * beam(edge, 0.061)) * (beam(dx, 0.035) + 0.47 * beam(dx - 0.058, 0.14));
	float inside = smoothstep(0.003, 0.079, -edge);
	float film = (0.41 + 0.59 * waves) * sheet * inside;
	return vec2(0.77 * veil * inside + 0.64 * contact, 0.72 * film + 1.85 * contact);
}

// The pulse skirts the opaque inscription. Two caustics sweep along the
// bevel and reunite on the left, revealing the refracted exit ray.
vec2 iris_echo(vec2 p, float r, float px) {
	float a = abs(atan(p.y, p.x + 0.00001));
	float angle = iris_pass * PI;
	float lag = angle - a;
	float d = r - hub_radius;
	float gain = beam(reflected.x - hub_radius * cos(angle), 0.114);
	float arc = exp(-max(0.0, lag) * 1.29) * smoothstep(-0.09, 0.24, lag);
	float head = beam(lag, 0.162);
	float line = beam(d - 0.022, 1.12 * px) + 0.46 * beam(d - 0.055, px);
	float wave = d - 0.033 - 0.066 * sin(a) * sin(a + 1.84 * lag);
	float arch = beam(wave, 1.1 * px) + 0.34 * beam(wave - 0.018, px);
	float trail = line * (0.88 * arc + 0.91 * head) + arch * arc;
	float bloom = beam(d - 0.027, 0.067) * (0.49 * arc + 1.48 * head);
	vec2 delta = vec2(p.x, abs(p.y)) - vec2(cos(angle), sin(angle)) * (hub_radius + 0.026);
	float tip = beam(length(delta), 0.029);
	float flare = beam(delta.y, 1.26 * px) * beam(delta.x, 0.21);
	return vec2(bloom + 0.46 * trail, 3.1 * tip + 0.97 * trail + 0.60 * flare) * gain;
}

// Fine counter-curving rays reconnect the iris to the left-hand track.
// Both the ray and its reflection end exactly on the equator of the lens.
vec2 exit_ray(vec2 p, float r, float edge, float px) {
	float dx = p.x - reflected.x;
	float lag = max(0.0, dx);
	float u = clamp((-p.x - hub_radius) / max(0.05, r - edge - hub_radius), 0.0, 1.0);
	float split = sin(PI * u) * (0.094 + 0.039 * sin(dx * 16.0 + u * 3.9));
	float y = abs(p.y);
	float strands = beam(y - split, px) + 0.33 * beam(y - split * 0.56, px * 0.89);
	float tail = smoothstep(-0.022, 0.06, dx) * exp(-lag * 3.1);
	float jet = beam(p.y, px) + 0.36 * beam(p.y, 0.032);
	float falloff = smoothstep(0.0, 0.092, -p.x - hub_radius + 0.041) * (1.0 - smoothstep(0.04, 0.25, edge));
	float point = beam(length(vec2(dx * 0.74, p.y)), 0.026);
	float spark = beam(dx, 0.12) * (0.65 * beam(p.y, 0.113) + jet);
	float surge = tail * (0.92 * jet + 0.62 * strands);
	return vec2(0.81 * surge + spark, 1.78 * point + 0.86 * spark + 0.57 * surge) * falloff;
}

// Reuse the diffraction pattern of the last returning point. The streak now
// opens to the left, along the direction in which the register wakes up.
vec3 seed_light(vec2 p, float r, float pixel, float t) {
	float scale = clamp(31.0 / resolution, 0.14, 0.78);
	float exposure = smoothstep(0.0, 0.29, t) * (1.0 - smoothstep(0.31, 0.48, t));
	float age = mix(1.12, 0.36, smoothstep(0.0, 0.30, t));
	return lens_focus(vec2(-p.x, p.y) / scale, r / scale, 0.0, pixel / scale, age, exposure);
}

// The seed opens the pupil. A second wave runs over the curved shell.
// Projecting a latitude to screen space slows it down at the silhouette.
vec3 ignition(vec2 p, float r, float sphere, float px, float angle, float t, float iris, float latitude) {
	vec3 light = seed_light(p, r, px, t);
	float a = angle - 7.5 * t;
	float b = angle + 5.8 * t;
	float split = 0.5 + 0.5 * sin(2.0 * a + r * 12.0);
	float key = pow(0.5 + 0.5 * cos(a * 2.0 - 0.25), 5.0);
	float glinting = pow(0.5 + 0.5 * sin(b * 3.0), 10.0);
	float d = r - iris;
	float lip = beam(d, max(0.006, px)) * (0.52 + 1.41 * key);
	float bevel = beam(d + iris * (0.06 + 0.18 * split), px) * (0.21 + 0.54 * glinting);
	float pupil = smoothstep(0.23, 0.35, t) * (1.0 - smoothstep(0.42, 0.67, t));
	light += vec3(0.46 * beam(d, 0.09), bevel, lip + 0.42 * bevel) * pupil;

	float edge = r - latitude;
	float sheet = smoothstep(0.35, 0.47, t) * (1.0 - smoothstep(0.60, 0.86, t));
	float curl = 0.5 + 0.5 * cos(a * 2.0 - edge * 4.0);
	float offset = 0.022 * sin(3.0 * b + 4.6 * r) + 0.055 * (curl - 0.5);
	float outside = smoothstep(hub_radius * 0.92, hub_radius + 0.18, r);
	float dr = edge - offset * (1.0 - smoothstep(0.50, 0.69, t));
	float shell = beam(dr, max(0.006, px)) * (0.31 + 1.23 * glinting + 0.83 * key);
	float fringe = beam(dr + 0.014 + 0.072 * curl, px) * (0.32 + 0.58 * key);
	float film = beam(dr, 0.083) * (0.21 + 0.65 * curl) + beam(edge, 0.21) * 0.19;
	light += vec3(film, 0.72 * fringe + 0.21 * film, shell + 0.37 * fringe) * sheet * outside;
	// Two caustics skim the rim before handing the light to the wiring.
	float contact = smoothstep(0.41, 0.55, t) * (1.0 - smoothstep(0.55, 0.76, t));
	float rim = beam(r - sphere, max(px, 0.008)) + 0.43 * beam(r - sphere, 0.06);
	float azimuth = asin(clamp(abs(p.y) / max(0.001, r), 0.0, 1.0));
	float arc = beam(azimuth - smoothstep(0.50, 0.79, t) * 1.78, 0.27);
	float chord = beam(p.y, px) * beam(abs(p.x) - sphere, 0.49) * (1.0 - smoothstep(0.96, 1.61, r));
	float halo = beam(p.y, 0.066) * beam(abs(p.x) - sphere, 0.26);
	light += vec3(0.48 * halo, 0.31 * rim * arc, 1.26 * arc * rim + 0.74 * chord) * contact * outside;
	return light;
}

// Open the dial only after the glass is lit. In a fast run the completion
// sweep crossfades this entire exposure into the usual running core.
vec4 awaken(vec2 p, float r, float sphere, float pixel, vec3 hue, vec4 body) {
	float t = opening.x;
	float iris = hub_radius * smoothstep(0.215, 0.432, t);
	float latitude = mix(hub_radius, sphere, sin(1.5707963 * smoothstep(0.358, 0.665, t)));
	float a = atan(p.y, p.x + 0.00001);
	float shell_gain = smoothstep(0.24, 0.44, t) * (1.0 - smoothstep(iris + latitude - hub_radius - 0.072, iris + latitude - hub_radius + 0.052, r));
	float edge = smoothstep(0.45, 0.69, t) * beam(r - sphere, 0.11);
	float angle = acos(clamp(abs(p.x) / max(0.001, r), 0.0, 1.0));
	float dial = smoothstep(0.50, 0.78, t - 0.16 * angle - 0.17 * max(0.0, r - sphere));
	float visibility = max(max(shell_gain, edge), dial);
	vec3 light = ignition(p, r, sphere, pixel, a, t, iris, latitude);
	if (t > 0.21 && t < 0.67 && r < 1.40) {
		float release = smoothstep(0.21, 0.63, t);
		float scale = max(0.56, hub_radius * 1.24);
		vec3 dust = lens_grains(r / scale, a, release, pixel / scale, 0.66 - t, 1.0 - release);
		light += dust * smoothstep(22.0, 65.0, resolution) * (1.0 - smoothstep(0.93, 1.39, r));
	}
	// Before the interior turns on, a grazing reflection describes the
	// unlit surface. Its two tips meet the outgoing equatorial caustics.
	float grazing = smoothstep(0.085, 0.32, t) * (1.0 - smoothstep(0.41, 0.64, t));
	float azimuth = a + 0.78 - 0.91 * smoothstep(0.14, 0.56, t);
	float facing = abs(cos(azimuth));
	float lobe = pow(facing, 7.0);
	float rim = beam(r - sphere, pixel) + 0.49 * beam(r - sphere, 0.034);
	float seam = r - sphere + 0.057 - 0.045 * lobe;
	float arc = beam(seam, max(pixel, 0.005)) * pow(facing, 3.0);
	float shine = beam(seam + 0.021, 0.058) * lobe;
	light += vec3(0.096 * shine, 0.15 * rim * lobe, 0.17 * arc + 0.24 * lobe * rim) * grazing;
	float total = dot(light, vec3(1.0));
	vec3 tint = mix(hue, spectrum.rgb, min(0.83, light.y / max(0.0001, total)));
	vec3 white = light_mode ? mix(hue, glint.rgb, 0.69) : mix(glint.rgb, vec3(1.0), 0.94);
	vec3 color = mix(tint, white, 1.0 - exp(-1.61 * light.z));
	float opacity = 1.0 - exp(-total * (light_mode ? 0.66 : 1.25));
	float alpha = body.a * visibility;
	vec3 lit = mix(body.rgb, color, opacity / max(0.00001, opacity + alpha * (1.0 - opacity)));
	return mix(vec4(lit, opacity + alpha * (1.0 - opacity)), body, opening.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 3.4;
	float r = length(p);
	float t = clock_seconds;
	float px = 1.0 / max(resolution, 24.0);
	float sphere = max(0.735 + 0.009 * sin(t * 2.3) - settling * 0.06 - 0.092 * pinch + 0.072 * flash, hub_radius + px);
	float edge = r - sphere;
	float mask = 1.0 - smoothstep(-px, px, edge);
	float detail = smoothstep(26.0, 86.0, resolution);
	float side = 0.5 + 0.5 * sin(dot(p, vec2(3.1, -2.0)) + t * 0.57);
	vec3 hue = mix(accent.rgb, spectrum.rgb, side);
	vec3 light = glint.rgb;
	vec3 rgb = hue;
	float haze = beam(edge, 0.16) * (1.0 - smoothstep(1.02, 1.65, r));
	float alpha = haze * (0.22 + 0.14 * energy) * (1.0 - 0.69 * quiet);
	if (edge < px) {
		vec2 xy = p / sphere;
		vec3 n = normalize(vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy)))));
		vec3 body = glass(n, r, px, t, detail, hue);
		if (charge + flash > 0.0 && detail > 0.0) {
			body = mix(body, compress_iris(body, p, r, px, hue), detail);
		}
		body = aperture(p, r, px, t, hue, body);
		rgb = mix(hue, body, mask);
		alpha = max(alpha, mask * 0.97);
	}
	float rim = beam(edge, 1.12 * px) + 0.29 * beam(edge + 0.022, px);
	rim *= 1.0 - 0.45 * quiet;
	rgb = mix(rgb, mix(hue, light, 0.55), min(1.0, rim));
	alpha = max(alpha, rim);
	if (p.x < 0.0 && r < 1.25) {
		float arrival = intake(p, edge, px) * smoothstep(23.0, 54.0, resolution);
		arrival *= smoothstep(0.0, 0.17, -p.x) * smoothstep(hub_radius, hub_radius + 0.09, r);
		arrival *= 1.0 - smoothstep(1.0, 1.25, r);
		rgb = mix(rgb, light, arrival);
		alpha = max(alpha, arrival);
	}
	if (r > 0.77 && r < 1.06) {
		vec2 trim = bezel(p, r, px, t);
		float reflection_gain = clamp(trim.x * detail * (1.0 - 0.73 * quiet), 0.0, 1.0);
		rgb = mix(rgb, mix(hue, light, trim.y), reflection_gain);
		alpha = max(alpha, reflection_gain);
	}
	// Foreshortened orbital belt. The back half passes behind the glass.
	vec2 belt = turn(tilt) * p;
	belt.y *= 3.75;
	float orbit = length(belt);
	float width = max(px, fwidth(orbit) * 0.62);
	float az = atan(belt.y, belt.x + 0.00001);
	float surge = wake(az, current_phase) + 0.54 * wake(az, current_phase + PI);
	float orbit_radius = 1.32 - 0.21 * pinch + 0.094 * flash;
	float lane = orbit - orbit_radius;
	float broad = beam(lane, 0.072);
	float streak = beam(lane, width) + 0.22 * broad;
	streak += (0.28 + 0.34 * surge) * beam(lane + 0.072, width);
	streak += 0.16 * beam(lane - 0.038, width) * (0.5 + 0.5 * cos(11.0 * az - t * 3.0));
	float front = smoothstep(-0.2, 0.2, belt.y);
	float visible = (1.0 - mask * (1.0 - front)) * detail * (1.0 - 0.62 * pinch) * (1.0 - 0.84 * quiet);
	streak *= visible * (0.27 + front * 0.43 + surge * 1.42);
	// Optical bloom follows the leading packet in screen space so the
	// highlight stays round as it traverses the ends of the ellipse.
	vec2 delta = belt - turn(current_phase) * vec2(orbit_radius, 0.0);
	delta.y /= 3.75;
	float spark = (beam(length(delta), 0.019) + 0.31 * beam(length(delta), 0.098)) * visible;
	vec2 optical = turn(-tilt) * delta;
	float flare = beam(optical.y, max(0.004, px)) * beam(optical.x, 0.22);
	spark += flare * visible * (0.26 + 0.36 * energy);
	spark *= 1.0 - quiet;
	vec3 plasma = mix(hue, light, min(1.0, 0.31 + surge * 0.78));
	rgb = mix(rgb, plasma, min(1.0, streak + spark));
	alpha = max(alpha, streak + spark);
	if (impact < 1.0) {
		float wave = discharge(p, r, px) * smoothstep(hub_radius * 0.84, hub_radius, r);
		rgb = mix(rgb, light, wave);
		alpha = max(alpha, wave);
	}
	if (reflected.y > 0.0 && abs(reflected.x) < 1.44 && r < 1.14) {
		vec2 radiance = crossing(p, r, edge, px) * detail;
		radiance += iris_echo(p, r, px) * mix(0.31, 1.0, detail);
		if (p.x < 0.0) {
			radiance += exit_ray(p, r, edge, px) * detail;
		}
		radiance *= reflected.y * smoothstep(-0.013, 0.026, r - hub_radius);
		radiance *= (1.0 - smoothstep(0.89, 1.14, r)) * (1.0 - smoothstep(0.98, 1.44, abs(reflected.x)));
		float luminosity = radiance.x + radiance.y;
		float exposure = 1.0 - exp(-luminosity * (light_mode ? 0.64 : 1.28));
		vec3 white = light_mode ? mix(hue, light, 0.64) : mix(light, vec3(1.0), 0.84);
		vec3 color = mix(hue, white, 1.0 - exp(-1.51 * radiance.y));
		rgb = mix(rgb, color, exposure);
		alpha = max(alpha, exposure);
	}
	float dust = orbit_dust(p, t, px) * detail * (1.0 - 0.32 * mask) * (1.0 - pinch) * (1.0 - quiet);
	alpha = max(alpha, dust * 0.85);
	rgb = mix(rgb, light, dust);
	if (light_mode) {
		alpha *= 0.71 + mask * 0.26;
	}
	// In compact windows the belt approaches the center. Protect the label.
	float center_mask = 1.0 - smoothstep(hub_radius * 0.72, hub_radius * 0.96, r);
	rgb = mix(rgb, surface.rgb, center_mask * 0.9);
	rgb = mix(rgb, hue, center_mask * (0.16 * flash + 0.075 * pinch) * smoothstep(0.0, hub_radius, r));
	alpha = max(alpha, center_mask);
	float crop = 1.0 - smoothstep(1.55, 1.7, r);
	vec4 body = vec4(rgb, clamp(alpha, 0.0, 1.0));
	float pixel = clamp(fwidth(p.x) * 0.83, 0.0015, 0.045);
	if (opening.x < 1.21 && opening.y < 1.0) {
		body = awaken(p, r, sphere, pixel, hue, body);
	}
	COLOR = vec4(body.rgb, body.a * crop * COLOR.a);
}
