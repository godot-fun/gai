#include "res://agent/views/visuals/murmuration/MurmurationLight.gdshaderinc"

uniform sampler2D flight : filter_linear, repeat_disable;
uniform float population;
uniform vec3 orbit_form;
uniform int layer_size;
uniform float pixel_ratio = 1.0;
uniform float glide;
uniform bool has_wind;
uniform vec4 wind_path[12]; // cursor, pressure and age
uniform vec4 pulses[4]; // normalized tool position, strength, age
uniform int pulse_count;
uniform bool has_wake;
uniform vec4 wake[7]; // centre, half span and strength

#include "res://agent/views/visuals/murmuration/MurmurationFigure.gdshaderinc"
#include "res://agent/views/visuals/murmuration/MurmurationDuet.gdshaderinc"
#include "res://agent/views/visuals/murmuration/MurmurationAscent.gdshaderinc"
#include "res://agent/views/visuals/murmuration/MurmurationRoosts.gdshaderinc"

#ifdef SUN_VIEW
varying flat vec4 layers;
#else
uniform sampler2D volume : filter_linear, repeat_disable;
varying flat vec4 pigment;
varying flat vec4 pose;
varying flat float glint;
varying flat float shutter;
varying flat vec2 wings;
#endif

// Both passes share the same perspective, poses, pressure fronts and air
// currents. Project along the moving key light onto an orthographic plane.
vec2 light_plane(vec2 point, float z) {
	float time = motion.x;
	vec2 direction = vec2(0.144 * sin(time * 0.52 + 1.41), 0.183 + 0.043 * cos(time * 0.37));
	return 0.5 + (point + (z - 0.5) * direction * canvas.z - 0.5 * canvas.xy) * 0.76 / canvas.xy;
}

// Stable independent coordinates for each bird, including during window resizes.
vec3 seeds(float index) {
	vec3 p = fract(vec3(index) * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// Two four-row frames, followed by their velocities. Hardware interpolation
// between stations lets the birds drift longitudinally without stair steps.
vec3 section(float x, float row, vec3 lane) {
	float y = row + lane.z * 0.25;
	vec3 center = textureLod(flight, vec2(x, y + 0.5 / 16.0), 0.0).xyz;
	vec3 span = textureLod(flight, vec2(x, y + 1.5 / 16.0), 0.0).xyz;
	vec3 bend = textureLod(flight, vec2(x, y + 2.5 / 16.0), 0.0).xyz;
	vec3 depth = textureLod(flight, vec2(x, y + 3.5 / 16.0), 0.0).xyz;
	return center + span * lane.x + bend * (lane.x * lane.x - 0.34) + depth * lane.y;
}

void vertex() {
	// Submit the finer, more distant sheet first to keep the flying
	// silhouettes of the nearer birds legible through the folds.
	float distant = float(INSTANCE_ID < layer_size);
	float id = float(INSTANCE_ID - layer_size) + 2.0 * float(layer_size) * distant;
	vec3 a = seeds(id + 1.0);
	vec3 b = seeds(id + 17167.0);
	vec3 c = seeds(id + 37591.0);
	float t = motion.x;
	float unit = canvas.z;
	float phase = TAU * c.z;
	float wander = 0.012 * sin(t * (0.51 + b.z) + phase);
	float u = clamp(0.84 * a.x + 0.16 * b.x + wander, 0.0, 1.0);
	float border = 0.5 / float(textureSize(flight, 0).x);
	float outer = smoothstep(0.77, 1.0, b.z);
	float s = (2.0 * a.y - 1.0) * (0.97 + outer * 0.64);
	float d = (a.z + c.y - 1.0) * (0.33 + 0.81 * outer);
	s += 0.067 * sin(t * (1.03 + c.y) + phase);
	d += 0.053 * cos(phase + t * 1.73);
	float branch = step(0.755, b.y);
	// Thin streams circulate through a heavier, slower sheet. Different
	// wavelengths keep a formation alive even at the top of a turn.
	float curl = 15.6 * u - t * 1.41 + 3.3 * d + 1.9 * sin(5.8 * u - 0.72 * t);
	float fold = 12.5 * s + 2.9 * sin(curl + s) - t * 0.82;
	float sweep = 0.5 + 0.5 * cos(fold);
	float air = 1.0 - glide;
	s += air * (0.133 * sin(curl) - 0.063 * sin(fold) + 0.054 * cos(21.0 * u + 2.3 * s - 2.0 * t));
	d += air * (0.116 * cos(curl + s) + 0.076 * sin(fold));
	u = clamp(u + air * 0.012 * sin(curl + 4.1 * s), 0.0, 1.0);
	float orbit = smoothstep(0.10, 0.94, motion.z);
	float spiral = TAU * (u * 24.6 - 0.93 * s + 0.37 * s * s) + 2.96 * t;
	u = clamp(u - 0.0047 * sin(spiral) * orbit, 0.0, 1.0);
	float vane = 0.0;
	if (glide > 0.0) {
		u = mix(u, 0.966 * a.x + 0.034 * b.x + 0.16 * wander, glide * 0.78);
		vane = preen(u, s, branch, outer, phase);
	}
	float undercurrent = distant * (1.0 - max(glide, duet));
	s += undercurrent * 0.093 * cos(curl + 2.87 * s);
	d -= undercurrent * (0.17 + 0.087 * sin(fold));
	float x = mix(border, 1.0 - border, u);
	vec3 lane = vec3(s, d, branch);
	vec3 point = section(x, 0.0, lane);
	vec3 velocity = section(x, 0.5, lane);
	vec2 pos = point.xy;
	vec2 axis = pos - 0.5 * canvas.xy;
	float perspective = 1.0 / (1.0 - 0.20 * air * clamp(point.z / unit, -0.7, 0.7));
	pos += axis * (perspective - 1.0);
	velocity.xy += 0.20 * air * axis * (velocity.z / unit);
	float depth = clamp(0.44 + point.z / unit * 0.72 + (c.x - 0.5) * 0.53, 0.0, 1.0);
	vec2 wind = vec2(cos(phase), sin(phase));
	pos += wind * (0.0038 + 0.032 * outer) * unit * (1.0 - 0.68 * glide);
	velocity.xy += wind * unit * (0.019 + 0.053 * outer);

	vec4 dancer = vec4(0.0);
	if (duet > 0.0) {
		dancer = dance(a, b, phase, outer, pos, velocity, depth);
	}
	vec4 satellite = vec4(0.0);
	int group = INSTANCE_ID % 23;
	if (has_sites && group < 12) {
		satellite = circle_site(group, a, phase, s, pos, velocity, depth);
	}

	// Success rolls a warm crest through the flock. An error punches a gap
	// through it, displacing individual birds, then letting the gap heal.
	float flash = 0.0;
	float alarm = 0.0;
	if (has_wake) {
		vec2 displacement = vec2(0.0);
		for (int j = 0; j < 7; j++) {
			vec4 current = wake[j];
			vec2 offset = pos - current.xy;
			float radius = current.z + unit * (0.042 + 0.009 * float(j));
			float radial = length(offset) / radius;
			float w = current.w * (1.0 - smoothstep(0.06, 1.11, radial));
			vec2 tangent = vec2(-offset.y, offset.x);
			displacement += w * (offset + tangent * (1.38 * d + 0.21)) * (0.22 + 0.46 * depth);
			flash = max(flash, w * smoothstep(0.11, 0.72, radial) * 1.21);
		}
		pos += displacement;
		velocity.xy += displacement * 4.6;
	}
	if (has_wind) {
		// Integrate over segments, including the space between samples of a
		// fast stroke. The two sides separate, curl and finally close again.
		vec2 push = vec2(0.0);
		float pressure = 0.0;
		float area = 0.0;
		for (int j = 0; j < 11; j++) {
			vec4 head = wind_path[j];
			vec4 tail = wind_path[j + 1];
			vec2 delta = (head.xy - tail.xy) / unit;
			vec2 offset = (pos - tail.xy) / unit;
			float f = clamp(dot(offset, delta) / max(0.00001, dot(delta, delta)), 0.0, 1.0);
			vec2 away = offset - delta * f;
			float age = mix(tail.w, head.w, f);
			float r = length(away) / (0.168 + 0.094 * age);
			float influence = (1.0 - smoothstep(0.11, 1.0, r)) * (1.0 - smoothstep(0.02, 1.0, age));
			float w = mix(tail.z, head.z, f) * influence;
			vec2 radial = away / max(0.032, length(away));
			vec2 tangent = delta / max(length(delta), 0.012);
			float side = dot(tangent, vec2(away.y, -away.x));
			float roll = clamp(40.0 * side, -1.0, 1.0) * sin(PI * age);
			vec2 turn = vec2(-radial.y, radial.x) * roll + 0.41 * tangent;
			push += w * w * (radial * cos(4.23 * age) + turn + wind * 0.14);
			pressure = max(pressure, w);
			area += w * w;
			flash = max(flash, w * (0.43 + 0.84 * smoothstep(0.04, 0.47, r)));
		}
		vec2 drift = push * pressure / max(0.048, area);
		pos += unit * drift * (0.089 + 0.024 * depth);
		velocity.xy += unit * drift * 0.49;
	}
	for (int i = 0; i < pulse_count; i++) {
		vec4 event = pulses[i];
		vec2 away = (pos - event.xy * canvas.xy) / unit;
		float dist = length(away);
		float age = event.w - dist * 0.78;
		float crest = smoothstep(0.0, 0.17, age) * (1.0 - smoothstep(0.17, 0.57, age));
		float strength = event.z * event.z * (1.0 - smoothstep(0.18, 0.83, dist));
		float spread = smoothstep(0.0, 0.37, age) * (1.0 - smoothstep(0.37, 1.07, age));
		vec2 evade = (away / max(0.035, dist) + wind * 0.75) * strength;
		pos += unit * evade * (0.12 + 0.21 * a.z) * spread;
		velocity.xy += unit * evade * (crest - spread * 0.51);
		alarm = max(alarm, crest * strength * step(0.8, event.z));
		flash = max(flash, crest * (0.62 + 0.36 * event.z) * (1.0 - smoothstep(1.13, 1.55, event.w)));
	}
	float takeoff = 0.0;
	vec4 phoenix = vec4(0.0);
	if (completed) {
		phoenix = ascend(a, b, c, phase, pos, velocity, depth, takeoff);
	}
	float exit = completed ? 0.0 : max(0.0, motion.w - (1.0 - u) * 0.38);
	vec2 escape = vec2(0.62, -1.04 - depth * 0.19) * canvas.xy;
	pos += escape * exit * exit;
	velocity.xy += escape * (2.0 * exit);

	float flap = sin(t * (19.6 + 9.7 * b.x) + phase);
	float bank = 0.5 + 0.5 * sin(9.1 * u - t * 1.72 + s * 0.95 + 0.74 * c.y);
	float span = 0.48 + 0.29 * bank + 0.18 * flap;
	float far = 1.0 - smoothstep(0.73, 0.89, c.x);
	float r = (0.69 + 0.85 * depth + 4.73 * pow(c.x, 11.0)) * unit / 672.0;
	r *= 1.0 - 0.41 * distant;
	r *= 1.0 - (0.19 * duet + 0.16 * takeoff) * smoothstep(0.82, 1.0, c.x);
	float radius = max(1.55 / pixel_ratio, r);
	float alive = 1.0 - smoothstep(0.66 + 0.34 * population, 0.75 + 0.34 * population, c.y);
	float fade = smoothstep(0.003 * unit, 0.077 * unit, pos.y - canvas.w);
	fade *= 1.0 - smoothstep(canvas.y - 0.073 * unit, canvas.y, pos.y);
	fade *= 1.0 - smoothstep(1.02, 1.42, motion.w);
	float z = clamp(depth - 0.24 * distant + 0.075, 0.0, 1.0);
	vec2 light_uv = light_plane(pos, z);
#ifdef SUN_VIEW
	// Splat optical thickness into three overlapping depth intervals. The
	// interpolated weights always sum to one and ignore unhatched birds.
	vec3 weights = max(vec3(0.0), 1.0 - abs(2.0 * z - vec3(0.0, 1.0, 2.0)));
	float density = (0.018 + 0.007 * bank) * (1.0 - 0.52 * distant);
	layers = vec4(weights, density * alive * fade);
	VERTEX = light_uv * canvas.xy + (UV * 2.0 - 1.0) * (unit * 0.0112);
#else
	float opacity = (1.0 - distant * (0.079 + 0.29 * max(glide, duet))) * (0.41 + depth * 0.44) * (0.74 + 0.26 * bank) * (1.0 - 0.35 * far);
	opacity *= (ink ? 1.06 : 1.0) * mix(1.0, 0.82, motion.z) * min(1.0, r / radius);
	vec3 color = plumage(u, s, depth, b.z, flash);
	float reflection = 0.5 + 0.5 * cos(19.8 * u + s * 3.1 - t * 3.03 + 0.57 * sin(curl));
	float crest = pow(reflection, 9.0) * smoothstep(0.19, 0.86, sweep);
	color *= (ink ? 0.88 : 0.65) + 0.33 * sweep;
	color = mix(color, pearl_color.rgb, 0.73 * crest);
	opacity *= 1.0 + air * (0.61 * crest - 0.18 * (1.0 - sweep));
	if (glide > 0.0) {
		vec4 shape = branch > 0.5 ? body_light(u, s, phase) : wing_light(abs(2.0 * u - 1.0), s, vane, phase);
		color = mix(color, shape.rgb, glide);
		opacity *= mix(1.0, shape.a, glide);
	}
	if (duet > 0.0) {
		color = mix(color, dancer.rgb, duet);
		opacity *= mix(1.0, dancer.a, duet);
	}
	if (orbit > 0.0) {
		float arc = u * 7.82 + t * 1.17;
		float facing = 0.5 + 0.5 * cos(arc + 0.33 * s - t * 0.41);
		float inner = 1.0 - smoothstep(-0.89, 0.10, s);
		float ribbon = pow(0.5 + 0.5 * cos(spiral + 0.18 * phase), 3.0);
		float edge = pow(facing, 5.0);
		float opal = smoothstep(0.21, 1.0, facing + 0.33 * s + 0.29 * ribbon);
		vec3 whorl = mix(shadow_color.rgb * 0.56, plume_color.rgb, opal);
		whorl = mix(whorl, pearl_color.rgb, clamp(0.76 * edge + 0.71 * inner * ribbon, 0.0, 1.0));
		float copper = smoothstep(0.22, 0.91, inner + 0.51 * branch + 0.19 * ribbon - 0.41 * edge);
		whorl = mix(whorl, sun_color.rgb, copper);
		whorl = mix(whorl, pearl_color.rgb, 0.72 * inner * edge);
		float seam = smoothstep(0.07, 0.91, 0.5 + 0.5 * sin(arc * 3.0 - t * 0.67));
		vec3 braid = mix(shadow_color.rgb, sun_color.rgb, clamp(0.24 * ribbon + 0.76 * seam, 0.0, 1.0));
		braid = mix(braid, pearl_color.rgb, 0.71 * inner * edge + 0.27 * ribbon);
		whorl = mix(whorl, braid, orbit_form.y * (0.44 + 0.44 * seam));
		float bloom = 0.5 + 0.5 * cos(arc * 5.0);
		vec3 flower = mix(plume_color.rgb, sun_color.rgb, smoothstep(0.52, 1.0, bloom));
		flower = mix(flower, pearl_color.rgb, 0.64 * ribbon);
		whorl = mix(whorl, flower, orbit_form.z * (0.53 + 0.31 * edge));
		color = mix(color, whorl, orbit * 0.94);
		opacity *= 1.0 + orbit * (0.65 * inner + 0.24 * ribbon);
	}
	// Only intervening birds can shade this one. A thin sunlit edge turns
	// silver, with a colder half-tone where a second sheet folds in front.
	vec3 density = textureLod(volume, light_uv, 0.0).rgb;
	vec3 towards_sun = smoothstep(vec3(0.0), vec3(0.47), vec3(0.13, 0.57, 1.03) - z);
	float occluded = 1.0 - exp(-1.94 * dot(towards_sun, density));
	float lit = 1.0 - occluded;
	float rim_light = smoothstep(0.22, 0.87, density.r + density.g) * lit * lit;
	float weight = 1.0 - 0.48 * max(max(glide, duet), takeoff);
	color = mix(color, satellite.rgb, satellite.a);
	opacity *= 1.0 + 0.42 * satellite.a;
	color = mix(color, phoenix.rgb, takeoff);
	opacity *= mix(1.0, phoenix.a, takeoff);
	vec3 shade = mix(color * vec3(0.40, 0.51, 0.67), color * 1.17, lit);
	shade = mix(shade, pearl_color.rgb, rim_light * (0.16 + 0.42 * crest));
	if (ink) {
		shade = color * (0.58 + 0.60 * lit);
	}
	color = mix(color, shade, weight);
	color = mix(color, sun_color.rgb, max(sunset(u), flash * 0.81) * (1.0 - takeoff));
	color = mix(color, ink ? vec3(0.638, 0.110, 0.072) : vec3(1.0, 0.214, 0.072), alarm * 0.89);
	// A few turning wings catch the light. Their reflection moves across
	// adjacent birds and broadens very briefly at grazing angles.
	glint = 0.0;
	if (int(id) % 67 == 0 && !ink && distant < 0.5) {
		float incidence = 0.5 + 0.5 * cos(phase + 4.11 * t + 4.3 * u);
		glint = (0.38 + 0.62 * lit) * pow(incidence, 17.0) * (0.19 + 0.53 * reflection + 0.31 * flash + 0.34 * glide + 0.45 * duet + 0.91 * takeoff);
	}
	float flare = 1.0 + glint * 0.021 * unit / radius;
	color = mix(color, vec3(1.0, 0.97, 0.83), min(0.84, 1.01 * glint));
	opacity += glint;
	pigment = vec4(color, COLOR.a * min(1.0, opacity) * alive * fade);
	// Retain a finite edge softness at high supersampling rates. Without
	// it the narrowest quills can flash on a single subpixel sample.
	float softness = mix(0.58, 0.81, smoothstep(1.0, 2.0, pixel_ratio));
	pose = vec4(span, softness / (radius * pixel_ratio), 0.38 + bank * 0.42 + 0.35 * flash, flare);
	wings = vec2(0.102 * flap * sin(7.4 * u - 0.87 * t + s), 0.118 * sin(phase + t * 0.73));
	vec2 heading = velocity.xy / max(length(velocity.xy), 0.001);
	// The longitudinal extent is in bird radii. The short exposure follows
	// each velocity, independent of display refresh and the camera zoom.
	float speed = length(velocity.xy);
	float fast = smoothstep(0.13, 0.60, speed / unit);
	float focus = smoothstep(2.12, 5.01, r * 672.0 / unit);
	float exposure = mix(0.00371 + 0.00243 * fast, 0.00178 + 0.00135 * fast, focus);
	shutter = min(mix(3.85, 0.62, focus), speed * exposure * (1.0 - 0.34 * takeoff) / radius);
	VERTEX = pos + along_heading((UV * 2.0 - 1.0) * radius * vec2(flare + shutter, flare), heading);
#endif
}
