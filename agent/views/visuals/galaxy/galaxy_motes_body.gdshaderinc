
// GALAXY foreground motes — port of `Motes` in `src/gpu/DepthLayers.ts`.
//
// A few hundred specks of dust between the lens and the subject. Always out of focus, they
// parallax hard against every camera move and are hurled past the lens by a detonation: the
// strongest depth cue in the frame. The browser integrates their springs on the CPU; this
// port evaluates the same drift and blast displacement per vertex.

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"

#ifdef GALAXY_INK
// Motes are authored at ~0.03 for the additive pass; ink needs the same light spent as coverage.
const float GALAXY_INK_GAIN = 12.0;
#endif

uniform float uTime = 0.0;
uniform float fade = 1.0;
uniform float uBlast = 0.0;
uniform float uBlastAge = 99.0;
uniform float uFocusDist = 9.0;
uniform float uAperture = 1.3;
uniform float uPixelRatio = 1.0;
uniform float uViewScale = 1.0;
uniform float uIntensity = 1.0;
uniform vec3 cam_pos = vec3(0.0, 0.0, 8.0);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 frame_center = vec2(640.0, 360.0);
uniform float focal = 640.0;

varying vec3 v_color;
varying float v_alpha;

void vertex() {
	uint id = uint(INSTANCE_ID) + 1u;
	vec4 a = hash_seeds(hash_u(id * 0x27d4eb2fu));
	vec4 b = hash_seeds(hash_u(id * 0x165667b1u + 0x9e3779b9u));

	vec2 g1 = gauss2(b.xy);
	vec2 g2 = gauss2(vec2(b.z, a.z));
	vec3 dir = normalize(vec3(g1, g2.x) + 1e-5);
	vec3 home = dir * (3.2 + pow(a.x, 0.7) * 13.0) * vec3(1.0, 0.6, 1.0);
	vec3 p = home + dir * sin(uTime * 0.21 + a.w * 9.0) * 0.03;

	// detonation: dust is hurled outward, then drifts back to its home
	if (uBlast > 0.001) {
		p += dir * uBlast * (1.0 - exp(-max(uBlastAge, 0.0) * 3.0)) / 3.0 * (5.0 + a.y * 14.0);
	}

	vec3 d = p - cam_pos;
	float depth = max(dot(d, cam_forward), 0.08);
	vec2 screen = frame_center + vec2(dot(d, cam_right), -dot(d, cam_up)) * (focal / depth);

	// always out of focus: the circle of confusion is the sprite
	float coc = abs(depth - uFocusDist) * uAperture * 2.4 * uViewScale * uPixelRatio;
	float px = clamp(3.0 + coc, 3.0, 28.0);
	float near_fade = smoothstep(1.2, 3.2, depth);
	vec3 tint = a.y < 0.45 ? vec3(1.0, 0.72, 0.4) : vec3(0.55, 0.75, 1.0);
	float bright = 0.25 + pow(a.z, 3.0) * 1.2;
	float behind = step(0.08, dot(d, cam_forward));

	VERTEX = screen + (UV - 0.5) * px;
	v_color = tint * bright * uIntensity * near_fade * 9.0 / (px * px * 0.05 + 9.0) * 0.05;
	v_alpha = fade * behind;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	if (r > 1.0) {
		discard;
	}
	float disc = (1.0 - smoothstep(0.86, 1.0, r)) * (0.55 + 0.6 * smoothstep(0.5, 0.96, r));
#ifdef GALAXY_INK
	// Light theme: a mote is authored nearly transparent for the additive pass, so the ink pass
	// spends that same light at a far higher gain as a soft grey speck on the page.
	float ink = clamp(galaxy_ink_level(v_color) * v_alpha * GALAXY_INK_GAIN * disc, 0.0, 0.34);
	COLOR = vec4(galaxy_ink_tint(v_color), ink);
#else
	COLOR = vec4(v_color * disc * v_alpha, 1.0);
#endif
}
