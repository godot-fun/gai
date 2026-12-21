
// GALAXY particle field — direct port of `src/shaders/particle.vert.glsl` and
// `src/shaders/particle.frag.glsl`, with the GPGPU state folded into closed form.
//
// The WebGL original keeps velocity in a texture and integrates springs, collapse gravity,
// vortex and blast impulses on the GPU. Godot's renderer has no ping-pong compute pass for a
// 2D canvas, so this port expresses the same motion analytically: the blended form target,
// the turbulent flow field, the collapse pull and the blast impulse are evaluated per vertex,
// which keeps every particle on the GPU and costs one draw call.
//
#include "res://agent/views/visuals/galaxy/galaxy_shapes.gdshaderinc"

#ifdef GALAXY_INK
// The additive pass writes alpha 1 and sums light; the ink pass has to turn that same light into
// coverage, so a star that sums to a barely visible 0.19 lands at roughly 0.6 of ink.
const float GALAXY_INK_GAIN = 3.4;
#endif

uniform float immersion = 0.0;
uniform float fade = 1.0;
uniform float uBirth = 1.0;
uniform float uCollapse = 0.0;
uniform float uHorizon = 0.3;
uniform float uConsume = 0.0;
uniform float uBlast = 0.0;
uniform float uBlastAge = 99.0;
uniform float uEnergy = 0.0;
uniform float uTurb = 0.15;
uniform float uRecover = 1.0;

uniform float uPointSize = 2.3;
uniform float uPixelRatio = 1.0;
uniform float uViewScale = 1.0;
uniform float uAlphaScale = 0.14;
uniform float uFocusDist = 9.0;
uniform float uAperture = 1.3;
uniform float uSpikes = 1.0;

uniform vec3 cam_pos = vec3(0.0, 0.0, 8.0);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 frame_center = vec2(640.0, 360.0);
uniform float focal = 640.0;

varying vec3 v_color;
varying float v_alpha;
varying float v_bokeh;
varying float v_spike;
varying float v_haze;

void vertex() {
	uint id = uint(INSTANCE_ID) + 1u;
	vec4 a = hash_seeds(hash_u(id * 0x9e3779b9u));
	vec4 b = hash_seeds(hash_u(id * 0x85ebca6bu + 0x165667b1u));

	// ── target from (blended) form ──
	float mt = morph_progress(a, b);
	Shape sh = mixed_shape(a, b);
	vec3 p = sh.pos;
	vec3 col = sh.color;
	float size = sh.size;
	float alpha = sh.alpha;
	float transition = sin(PI * mt);

	// ── turbulence: the same flow field the velocity pass samples ──
	float turb = uTurb + transition * 2.2 + (1.0 - uRecover) * 2.6 + (1.0 - uBirth) * 1.5;
	if (turb > 0.02) {
		p += flow_noise(p * 0.32 + vec3(0.0, uTime * 0.06, uTime * 0.02)) * (turb * 0.22);
	}
	// a morph swirls the swarm before it settles
	p = galaxy_rot_y(p, transition * 0.45);

	// Collapse toward each star's orbit, not a straight chord through the
	// nucleus. The core settles first and the outer arms trail behind it.
	float birth = 1.0;
	if (uBirth < 1.0) {
		vec3 disk = galaxy_rot_x(p, -GALAXY_TILT);
		float radius = length(disk.xz);
		float delay = 0.33 * smoothstep(0.0, 4.1, radius) + 0.18 * b.y;
		birth = smoothstep(delay, delay + 0.49, uBirth);
		float remaining = 1.0 - birth;
		disk.xz *= 1.0 + (0.55 + 1.4 * b.x) * remaining;
		disk.y += (a.z - 0.5) * 5.0 * remaining;
		disk = galaxy_rot_y(disk, -remaining * (1.15 + 0.86 * b.w));
		p = galaxy_rot_x(disk, GALAXY_TILT);
		birth = smoothstep(0.0, 0.52, uBirth) * (0.24 + 0.76 * birth);
	}

	// ── gravitational collapse: everything is pulled into a shrinking accretion disk ──
	float cs = smoothstep(0.0, 0.55, uCollapse);
	if (cs > 0.0) {
		Shape hole = hole_shape(a, b, mix(1.0, 0.5, uCollapse));
		p = mix(p, hole.pos, cs);
		col = mix(col, hole.color, cs);
		size = mix(size, hole.size, cs);
		alpha = mix(alpha, hole.alpha, cs);
		float heat = uCollapse * (1.0 - smoothstep(0.3, 2.6, length(p)));
		col = mix(col, vec3(1.0, 0.62, 0.28) * 1.3, heat * 0.5);
	}
	// matter that fell through the horizon is gone; uConsume widens the band the hole eats
	float band = uHorizon * (1.0 + uConsume * 1.6);
	float consumed = smoothstep(0.02, 0.35, uCollapse) * (1.0 - smoothstep(uHorizon * 0.55, band, length(p)));
	consumed *= 1.0 - smoothstep(0.001, 0.2, uBlast);

	// ── detonation impulse (single frame in the original; integrated here) ──
	float speed_now = 0.0;
	if (uBlast > 0.001) {
		vec3 jitter = (vec3(a.z, b.y, a.y) - 0.5) * 0.8;
		vec3 dir = normalize(p + jitter + 1e-4);
		vec3 disk_normal = galaxy_rot_x(vec3(0.0, 1.0, 0.0), DISK_TILT);
		float planar = step(b.x, 0.55);
		dir = normalize(mix(dir, dir - disk_normal * dot(dir, disk_normal) * 0.94, planar));
		float rnd = hash11(a.w * 91.7 + b.x * 13.1);
		float speed = uBlast * (4.0 + 17.0 * pow(rnd, 2.2));
		float age = max(uBlastAge, 0.0);
		// impulse speed, then the recovery spring hauls the matter back
		speed_now = speed * exp(-age * 1.6);
		p += dir * speed * (1.0 - exp(-age * 3.2)) / 3.2 * exp(-age * 1.1);
	}

	// ── stellar luminosity function: many faint stars, a handful of brilliant ones ──
	float h1 = hash11(b.x * 71.3 + a.w * 17.9);
	float scintillation = sin(uTime * (0.68 + a.y) + 41.0 * b.z);
	float lum = 0.72 + (2.5 + 0.38 * scintillation) * pow(h1, 7.0);
	float tj = hash11(a.z * 53.1 + b.y * 9.7) - 0.5;
	col *= lum * vec3(1.0 + tj * 0.28, 1.0 + tj * 0.04, 1.0 - tj * 0.32);

	// kinetic energy → white-hot ice-blue streaks
	float hot = smoothstep(3.0, 22.0, speed_now);
	col = mix(col, vec3(0.78, 0.9, 1.0) * 1.5, hot * 0.55);
	col *= 1.0 + transition * 0.7 + uEnergy;

	// ── camera: perspective projection in pixels ──
	vec3 d = p - cam_pos;
	float depth = dot(d, cam_forward);
	vec2 screen = frame_center + vec2(dot(d, cam_right), -dot(d, cam_up)) * (focal / max(depth, 0.08));
	if (depth < 0.05) {
		alpha = 0.0;
	}

	// ── optics: depth of field. Out-of-focus stars spread into dim discs. ──
	float defocus = depth - uFocusDist;
	float coc = abs(defocus) * uAperture * uViewScale * uPixelRatio;
	// aerial perspective: the far side of a structure cools and recedes
	col *= mix(vec3(1.0), vec3(0.62, 0.74, 1.0), smoothstep(1.5, 9.0, defocus) * 0.6);

	// The wide lens resolves individual disk stars. Cap magnification so
	// the few nearest particles cannot wash out the field during the dive.
	float scale = 9.0 / max(depth, 0.1);
	float resolved = min(3.4, 2.45 / max(depth, 0.1));
	float px = uPointSize * size * uPixelRatio * uViewScale * mix(scale, resolved, immersion);
	alpha *= mix(1.0, 0.76 * smoothstep(0.08, 0.45, depth), immersion);
	px *= (1.0 + hot * 0.5) * (0.85 + 0.15 * lum);
	if (px < 1.85) {
		alpha *= px / 1.85;
		px = 1.85;
	}

	// The brightest in-focus stars catch the telescope's diffraction spikes. Every term here has
	// to be continuous: a hard threshold on the focus disc would make a spiked star pop in and
	// out mid-morph, and those stars are the brightest thing on screen.
	// the rank is a constant of the particle: a narrow ramp only softens the edge of the
	// population, it never animates. What used to animate was the focus gate below.
	float star_rank = smoothstep(0.9972, 0.9986, hash11(a.y * 113.7 + b.z * 29.3));
	float focus_gate = 1.0 - smoothstep(1.5, 8.0, coc);
	float spike = star_rank * focus_gate * uSpikes;
	float total = sqrt(px * px + coc * coc);
	// energy is conserved as the disc grows
	float energy = (px * px) / (total * total);
	if (spike > 0.001) {
		// the halo swells into a spiked star, and its energy grows with it, both gradually
		float star_total = max((25.0 + 35.0 * pow(b.x, 5.0)) * uPixelRatio * uViewScale, total);
		total = mix(total, star_total, spike);
		energy = mix(energy, max(energy * 5.0, 0.1), spike);
		col *= 1.0 + 0.45 * spike;
	}
	alpha *= max(energy, 0.035);
	total = min(total, 96.0);

	// A stable subset of stars illuminates the surrounding gas. Expand these
	// sprites in place so even the moving forms have a soft, coloured envelope.
	float haze = step(0.82, hash11(a.x * 37.2 + b.y * 51.3)) * (1.0 - star_rank);
	float veil = max(total, 23.0 * uViewScale);
	alpha *= mix(1.0, min(1.0, 6.0 * total * total / (veil * veil)), haze);
	total = mix(total, veil, haze);

	alpha *= birth * (1.0 - consumed) * uAlphaScale * fade;
	alpha *= stellar_transmission((screen - frame_center) / focal);

	// Project the short exposure along the outward impulse during a blast.
	vec2 offset = (UV - 0.5) * total;
	vec2 radial = screen - frame_center;
	vec2 axis = radial / max(length(radial), 1.0);
	float streak = hot * (1.0 - spike) * (1.0 - haze) * 3.0;
	offset += axis * dot(offset, axis) * streak;
	VERTEX = screen + offset;
	alpha /= sqrt(1.0 + streak);
	v_haze = haze;
	v_color = col;
	v_alpha = alpha;
	v_bokeh = smoothstep(3.0, 12.0, coc) * (1.0 - spike) * (1.0 - haze);
	v_spike = spike;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float d = dot(c, c);
	if (d > 1.0) {
		discard;
	}
	float r = sqrt(d);

	// in focus: hot core + soft halo
	float shape = exp(-d * 5.5) + exp(-d * 1.8) * 0.18;
	// defocused: a flat lens disc with a faintly brighter rim, like real bokeh
	float disc = (1.0 - smoothstep(0.82, 1.0, r)) * (0.7 + 0.7 * smoothstep(0.55, 0.95, r));
	shape = mix(shape, disc * 0.6, v_bokeh);
	shape = mix(shape, exp(-d * 5.5), v_haze);

	if (v_spike > 0.001) {
		// six-point diffraction spikes + a faint horizontal strut, faded in by the same weight
		// the vertex shader used to swell the sprite
		float fall = (1.0 - r) * (1.0 - r);
		float sp = exp(-abs(c.x) * 80.0)
			+ exp(-abs(dot(c, vec2(0.5, 0.8660254))) * 80.0)
			+ exp(-abs(dot(c, vec2(0.5, -0.8660254))) * 80.0);
		sp += exp(-abs(c.y) * 140.0) * 0.45;
		float star_shape = exp(-d * 162.0) * 6.1 + exp(-d * 23.0) * 0.44
			+ exp(-d * 6.0) * 0.056 + sp * fall * 1.32;
		shape = mix(shape, star_shape, v_spike);
	}
#ifdef GALAXY_INK
	// Light theme: the brightness the additive variant would have summed is spent as alpha, so the
	// same composition lands on white chat as ink instead of vanishing into it.
	float level = galaxy_ink_level(v_color) * v_alpha * GALAXY_INK_GAIN;
	// the arm dust sums to a very small number: lift the dim population instead of losing it
	float ink = clamp(pow(level, 0.82) * shape, 0.0, 0.88);
	COLOR = vec4(galaxy_ink_tint(v_color), ink);
#else
	COLOR = vec4(v_color * shape * v_alpha, 1.0);
#endif
}
