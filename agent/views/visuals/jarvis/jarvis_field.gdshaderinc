// Shared world-space motion keeps every connection welded to the surface of its node.
uniform vec4 primary : source_color = vec4(0.0, 1.0, 0.91, 1.0);
uniform vec4 secondary : source_color = vec4(0.0, 0.48, 1.0, 1.0);
uniform vec4 signal_color : source_color = vec4(1.0, 0.68, 0.18, 1.0);
uniform bool light_theme = false;
uniform float camera_distance;
uniform float core_radius;
uniform float deployment = 1.0;
// Elapsed time, integrated signal speed, phase energy and signed particle travel.
uniform vec4 motion;
uniform vec4 wave;
// Reasoning, generation, tool execution and final alignment.
uniform vec4 form;
uniform vec3 tool_axis;
// Pointer location in shell radii, its influence and filtered stream intensity.
uniform vec4 activity;
// The first twelve outer sites and the twelve conduit bundles share their ids.
uniform float routes[12];

float hub_light(int site) {
	return site < 12 ? routes[site % 12] : 0.0;
}

float sq(float x) {
	return x * x;
}

// Compress only the last part of a radial excursion. Keep both the position
// and its first derivative continuous as moving particles approach the edge.
vec3 contain(vec3 p, float limit, float feather) {
	float r = length(p);
	float over = max(r - (limit - feather), 0.0);
	return p * (1.0 - sq(over) / ((over + feather) * max(r, 0.00001)));
}

vec3 spin_about(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	return v * c + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - c);
}

float attention(vec3 p) {
	vec2 cursor = (p.xy / (1.0 - p.z / camera_distance)) - activity.xy;
	return activity.z * exp2(-13.0 * dot(cursor, cursor)) * smoothstep(-0.3, 0.48, p.z);
}

// The inner and outer hubs receive the same packet as the intervening fibers.
float packet_position(float seed) {
	return 1.74 * fract(seed + motion.w * 0.58) - 0.37;
}

float arrival(float seed, float rank, float inner) {
	return step(0.9, rank) * exp2(-54.0 * sq(packet_position(seed) - (1.0 - inner)));
}

float charge(vec3 site) {
	float travel = dot(normalize(site), wave.xyz) - 1.18 + wave.w * 2.65;
	return exp2(-48.0 * travel * travel) + 0.77 * attention(site);
}

// Evaluate exactly the same deformation for spheres, their halos and both
// endpoints of every path. All three forms use continuous maps of the sphere.
vec3 sculpt(vec3 p, float inner) {
	vec3 axis = normalize(vec3(0.27 + 0.19 * sin(motion.x * 0.47), 1.0, 0.19));
	float latitude = dot(normalize(p), axis);
	vec3 pole = axis * dot(p, axis);
	vec3 equator = p - pole;
	float breathe = sin(motion.y * 1.85 + latitude * 3.4);
	float waist = 0.23 * exp2(-6.5 * latitude * latitude);
	float twist = latitude * (0.86 + 0.22 * sin(motion.y * 1.4));
	vec3 dipole = pole * (1.07 + 0.32 * (1.0 - sq(latitude)));
	dipole += spin_about(equator, axis, twist) * (1.06 - waist + 0.045 * breathe);

	// A three-lobed traveling wave rolls along the equator during output.
	vec2 v = p.xz;
	float roll = v.x * (v.x * v.x - 3.0 * v.y * v.y) * cos(motion.y);
	roll += v.y * (3.0 * v.x * v.x - v.y * v.y) * sin(motion.y);
	vec3 plume = spin_about(p, axis, -0.55 * latitude + 0.08 * breathe);
	plume += axis * (0.14 * roll - 0.18 * dot(p, axis));
	plume *= 1.035 + 0.058 * roll;

	// The flattening axis is also the normal of the tool's orbital rails.
	vec3 axle = tool_axis * dot(p, tool_axis);
	vec3 planar = p - axle;
	float radial = length(planar) / length(p);
	vec3 disk = planar * (1.17 * inversesqrt(0.27 + radial * radial)) + axle * 0.30;
	disk = spin_about(disk, tool_axis, 0.38 * sin(motion.y * 0.76));
	return p + (form.x * (dipole - p) + form.y * (plume - p) + form.z * (disk - p)) * (1.0 - 0.73 * inner);
}

vec3 site_position(vec3 site) {
	float inner = 1.0 - smoothstep(0.48, 0.8, length(site));
	float t = motion.x * 0.6 + inner * motion.y * 1.2;
	vec3 drift = sin(site.yzx * 7.1 + t + cos(site.zxy * 5.2 - t * 0.6));
	site += drift * mix(0.027, 0.015 + motion.z * 0.014, inner);
	float twist = inner * (0.35 * sin(motion.y * 0.75) + 0.28 * site.y);
	site.xz = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * site.xz;
	site = sculpt(site, inner);
	// The inner mesh unfolds first, followed by a slight twist in the outer mesh.
	float delay = mix(0.19 + 0.085 * site.y, 0.04, inner);
	float unfold = smoothstep(delay, 0.82 - inner * 0.24, deployment);
	float spin = 1.6 * (1.0 - unfold);
	site.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * site.xy;
	float kick = 0.13 * sin(PI * unfold) + 0.028 * activity.w;
	return contain(site * (1.0 + charge(site) * 0.047 + kick), 1.225, 0.115) * max(unfold, 0.0001);
}

float growth_scale(float start) {
	return start == 0.0 ? 1.0 : smoothstep(0.0, 0.32, motion.x - start);
}

float depth_light(vec3 p) {
	return smoothstep(-0.85, 0.8, p.z / length(p));
}

// Retract passing sites into the core's aperture by changing their geometry.
float clearance(vec3 p) {
	float r = length(p.xy) / (1.0 - p.z / camera_distance);
	return smoothstep(core_radius * 1.04, core_radius * 1.63, r);
}

vec3 site_tint(vec3 p, float seed) {
	float cool = clamp(0.44 - p.y * 0.38 + (seed - 0.5) * 0.62, 0.0, 1.0);
	return mix(primary.rgb, secondary.rgb, cool);
}

vec3 neuron_tint(vec3 p, float seed, float rank) {
	float gold = smoothstep(0.91, 0.96, seed) * smoothstep(0.3, 0.6, rank);
	return mix(site_tint(p, seed), signal_color.rgb, max(gold, attention(p)));
}
