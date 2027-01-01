shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

varying vec3 fish;
varying vec3 sight;
varying flat vec3 glint;

// Each group follows a different current. Positions and tangents are
// evaluated in metres so the shoals pass both in front of and behind
// the pod, with a much faster apparent speed near the camera.
void vertex() {
	float id = float(INSTANCE_ID);
	vec3 rng = sea_random(id);
	vec3 scatter = sea_random(id + 202.71) - 0.5;
	float t = dive_time;
	float theta = TAU * rng.x;
	float v = TAU * rng.z;
	int group = INSTANCE_ID % 10;
	vec3 p;
	vec3 tangent;
	float size = 0.21 + 0.23 * rng.y;
	vec3 silver = vec3(0.59, 0.94, 1.0);
	vec3 copper = vec3(1.0, 0.57, 0.165);
	vec3 tint;
	if (group < 4) {
		// A dark counter-current against the backlit surface.
		float x = 26.5 - 48.0 * rng.x - 2.84 * (t - 4.8);
		float arc = x * 0.168 + t * 0.73;
		p = vec3(x, 9.33 + 2.27 * sin(arc), -23.0 + 6.0 * cos(arc * 0.53));
		p += vec3(0.0, 2.61 * scatter.y + 0.84 * sin(v), 3.16 * scatter.z + 1.7 * cos(v));
		tangent = vec3(-1.0, 0.20 * cos(arc), -0.28 * sin(arc * 0.53));
		tint = silver * 0.77;
		size *= 1.39;
	} else if (group < 8) {
		// The far side of a long, tilted circle disappears into the blue.
		float a = theta + 0.27 * t + 0.16 * sin(2.0 * theta);
		float r = 13.6 + 2.7 * scatter.x + 1.1 * sin(v);
		p = vec3(r * sin(a), -6.4 + 1.44 * sin(a * 3.0 + t * 0.59), -26.0 + r * cos(a));
		p.y += scatter.y * 2.44 + 0.73 * cos(v);
		tangent = vec3(cos(a), 0.53 * cos(a * 3.0 + t * 0.59), -sin(a));
		tint = mix(silver, ocean_light(), rng.x);
		size *= 1.35;
	} else if (group == 8) {
		// A close shoal of golden fish traces a rising S below the calf.
		float x = -14.8 + 12.6 * rng.x + 2.28 * (t - 2.94);
		float bend = 0.44 * x - 0.34 * t;
		p = vec3(x, -3.93 + 1.11 * sin(bend), -8.1 - 1.3 * cos(0.46 * x));
		p += scatter * vec3(0.7, 1.23, 1.8);
		tangent = vec3(1.0, 0.32 * cos(bend), 0.60 * sin(0.46 * x));
		tint = mix(copper, vec3(1.0, 0.92, 0.58), rng.y * rng.y);
		size *= 1.09;
	} else {
		float x = 2.53 * (t - 10.8) - 14.1 + 16.3 * rng.x;
		float bend = x * 0.32 - 0.49 * t;
		p = vec3(x, 0.53 + 1.73 * sin(bend), -10.5 - 1.7 * cos(bend));
		p += scatter * vec3(0.92, 1.53, 2.16);
		tangent = vec3(1.0, 0.22 * cos(bend), 0.21 * sin(bend));
		tint = mix(silver, vec3(0.26, 0.79, 0.97), rng.y);
		size *= 1.24;
	}
	float phase = t * (8.8 + 3.2 * rng.x) + 21.2 * scatter.z;
	p.y += 0.13 * sin(phase * 0.24 + v);
	p.z += 0.18 * cos(phase * 0.27);
	tangent.yz += vec2(0.16 * cos(phase * 0.24 + v), 0.194 * sin(phase * 0.45));
	float startled = 0.0;
	if (visitor.z < 1.0) {
		// Project the centre once per fish. Offset the entire body in
		// view space, so a tap divides the shoal without stretching it.
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
		vec2 q = clip.xy / max(0.1, clip.w) * vec2(0.5, -0.5 * sign(PROJECTION_MATRIX[1].y)) + 0.5 - visitor.xy;
		q.x *= abs(PROJECTION_MATRIX[1].y / PROJECTION_MATRIX[0].x);
		float distance = length(q);
		float pressure = visitor.z - 0.74 * distance;
		startled = smoothstep(-0.05, 0.16, pressure) * (1.0 - smoothstep(0.11, 0.74, pressure));
		startled *= 1.0 - smoothstep(0.13, 0.40, distance);
		vec2 escape = vec2(q.x, -q.y) / max(distance, 0.001) * startled;
		p += mat3(INV_VIEW_MATRIX) * vec3(escape * 0.079 * clip.w, 0.0);
		tangent.xy += escape * 0.83;
	}
	vec3 nose = normalize(tangent);
	vec3 side = normalize(cross(nose, vec3(0.0, 1.0, 0.0)));
	vec3 top = normalize(cross(side, nose));
	fish = VERTEX;
	float tail = 0.43 - fish.x;
	float sway = 0.15 * tail * tail * sin(phase - 3.4 * tail);
	vec3 world = p + size * (nose * fish.x + top * fish.y + side * (fish.z + sway));
	sight = world - CAMERA_POSITION_WORLD;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
	float flash = pow(max(0.0, cos(phase * 0.43 + v)), 10.0);
	glint = tint * (0.86 + 1.26 * flash + startled + 0.28 * activity.y);
}

void fragment() {
	float stripe = exp(-abs(fish.y - 0.012) * 37.0);
	float belly = 1.0 - smoothstep(-0.083, 0.093, fish.y);
	vec3 color = glint * (0.32 + 0.64 * stripe + 0.51 * belly + abs(fish.z) * 2.9);
	color += vec3(0.026, 0.13, 0.28) * (0.54 + 0.62 * smoothstep(-0.11, 0.145, fish.y));
	color *= 1.0 - 0.86 * (1.0 - smoothstep(0.009, 0.04, length(fish.xy - vec2(0.27, 0.031))));
	ALBEDO = through_water(color, sight);
}
