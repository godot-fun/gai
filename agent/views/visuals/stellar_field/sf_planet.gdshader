shader_type canvas_item;
render_mode blend_mix, unshaded, skip_vertex_transform;

#include "res://agent/views/visuals/stellar_field/sf_common.gdshaderinc"

uniform vec3 cam_pos;
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_forward;
uniform vec2 center;
uniform float focal;
uniform float time;
uniform float spin;
uniform float presence;
uniform bool ink;

varying vec3 to_sun;
varying float pixel;
varying float ice;

void vertex() {
	bool inner = INSTANCE_ID == 0;
	ice = inner ? 1.0 : 0.0;
	vec4 body = sf_planet(inner, time);
	vec3 pos = sf_rot_y(body.xyz, spin);
	pos.y += sin(time * 0.65) * 0.008;
	vec3 d = pos - cam_pos;
	float scale = focal / max(0.25, dot(d, cam_forward));
	vec2 projected = center + vec2(dot(d, cam_right), -dot(d, cam_up)) * scale;
	vec3 sun = -normalize(pos);
	to_sun = vec3(dot(sun, cam_right), -dot(sun, cam_up), -dot(sun, cam_forward));
	pixel = 1.0 / max(body.w * scale, 1.0);
	VERTEX = projected + (UV * 2.0 - 1.0) * 1.58 * body.w * scale;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.58;
	float r = length(p);
	float edge = 1.0 - smoothstep(1.0 - pixel * 0.7, 1.0 + pixel * 0.7, r);
	vec3 n = normalize(vec3(p, sqrt(max(0.0, 1.0 - dot(p, p)))));
	float mu = dot(n, to_sun);
	float day = smoothstep(-0.13, 0.89, mu);
	float rim = pow(1.0 - n.z, 2.9);
	float light = smoothstep(-0.29, 0.91, mu + 0.32 * rim);
	vec3 hue = mix(vec3(1.0, 0.49, 0.22), vec3(0.12, 0.66, 1.0), ice);
	vec3 color = vec3(0.0);
	if (edge > 0.0) {
		// Latitude is measured on the rotating sphere. Shear the cloud bands
		// at different speeds, so a storm stays on the surface near the limb.
		vec3 surface = vec3(sf_rotate(n.xy, 0.41 - 0.73 * ice), n.z);
		float lat = surface.y * 0.94 - surface.z * (0.33 - 0.61 * ice);
		vec2 wind = sf_rotate(surface.xz, time * (0.26 + 0.07 * sin(lat * 9.1)));
		float storm = sf_fbm(wind * 3.4 + vec2(lat * 1.7, lat * 3.9));
		float lane = sin(28.0 * lat + 4.7 * storm + 2.1 * sin(lat * 9.1));
		float clouds = sf_fbm(wind * 5.3 + vec2(3.6 * lane, lat * 8.7));
		float pigment = smoothstep(0.16, 0.91, clouds * 0.52 + storm * 0.48 + lane * (0.17 - ice * 0.13));
		vec3 bands = mix(hue * 0.55, mix(hue, vec3(1.0), 0.58), pigment);
		color = bands * (0.066 + 0.96 * day) + vec3(0.012, 0.024, 0.056);
		color += hue * light * rim * 0.91;
		if (!ink) {
			color *= 0.39 + 0.14 * rim;
		}
	}
	float air = exp(-max(0.0, r - 1.0) * 7.2) * (1.0 - smoothstep(1.23, 1.56, r));
	float halo = air * (0.019 + 0.32 * light);
	if (ink) {
		vec3 paint = mix(vec3(0.54, 0.19, 0.09), vec3(0.046, 0.22, 0.55), ice);
		float luminance = dot(color, vec3(0.29, 0.62, 0.09));
		color = mix(paint, vec3(0.99, 0.98, 0.97), smoothstep(0.0, 0.88, luminance));
		hue = paint;
	}
	COLOR = vec4(mix(hue, color, edge), presence * mix(halo, 1.0, edge));
}
