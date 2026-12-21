// Tidal disruption of a rocky body. Each Voronoi plate retains its pivot
// on the original hemisphere and rolls in 3D once the crust separates.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_capture.gdshaderinc"

varying vec4 crust;
varying vec4 fall;
varying vec3 point;
varying vec3 sun;
varying vec3 mantle;

void vertex() {
	vec4 orbit = u_fall[int(INSTANCE_CUSTOM.x + 0.5)];
	float age = orbit.x;
	float spin = COLOR.a;
	vec2 q = VERTEX;
	vec2 pivot = UV;
	float strain = smoothstep(0.19, 0.475, age);
	float tear = smoothstep(0.36, 0.71, age + 0.086 * pivot.x + 0.065 * (spin - 0.5));
	float advance = tear * (0.199 * pivot.x + 0.089 * (spin - 0.5));
	float phase = age + advance;
	vec2 center = fall_point(orbit, phase);
	vec2 tangent = normalize(fall_point(orbit, phase + 0.001) - center + vec2(1e-6));
	vec2 axis = normalize(mix(-normalize(center), tangent, smoothstep(0.37, 0.82, age)));
	vec2 side = vec2(-axis.y, axis.x);

	// Give the inner face a different cross-section. A rigid piece has
	// depth and turns its glowing fracture surface towards the observer.
	float angle = (0.8 + spin * 7.0) * tear;
	float tilt = (spin - 0.5) * 9.0 * tear;
	vec3 plate = vec3((q - pivot) * mix(0.59, 1.0, COLOR.g), (COLOR.g - 1.0) * 0.17);
	mat2 flip = mat2(bearing(tilt), bearing(tilt + PI * 0.5));
	mat2 twist = mat2(bearing(angle), bearing(angle + PI * 0.5));
	plate.xz = flip * plate.xz;
	plate.xy = twist * plate.xy;
	float size = orbit.z * (1.0 - 0.83 * smoothstep(0.72, 1.09, phase));
	// Stretch along the tide and contract in both transverse dimensions.
	// Before release the near hemisphere strains faster than the far one.
	float stretch = 1.0 + strain * (0.54 + 0.58 * (1.0 - tear) * smoothstep(-0.48, 0.9, q.x));
	vec2 intact = vec2(stretch, inversesqrt(stretch));
	vec2 offset = vec2(1.0 - tear, 1.0 - 0.52 * tear) * pivot;
	offset.y += tear * sin(spin * 59.0) * 0.57;
	offset += plate.xy * (1.0 - 0.33 * tear);
	// A single contour displacement keeps the shell watertight before release.
	float rough = sin(q.x * 9.0 + q.y * 4.0) * sin(q.y * 7.0 - q.x * 6.0);
	offset += q * rough * 0.022 * (1.0 - tear);
	vec2 p = center + mat2(axis, side) * (offset * intact * size);
	VERTEX = u_center + p * u_shadow;
	crust = vec4(q, COLOR.r, COLOR.b);
	fall = vec4(age, phase, tear, life(age) * u_gain);
	point = vec3(p, plate.z * size * intact.y);
	sun = normalize(vec3(-dot(axis, center), -dot(side, center), -0.15 * length(center)));
	mantle = vec3(spin, cos(tilt), orbit.w);
}

void fragment() {
	vec2 q = crust.xy;
	float z = sqrt(max(0.0, 1.0 - dot(q, q)));
	float tear = fall.z;
	float phase = fall.y;
	float spin = mantle.x;
	float facing = mantle.y * (0.42 + 0.58 * spin);
	vec3 normal = vec3(q, z);
	float angle = fall.x * 1.9;
	vec3 globe = normal;
	globe.xz = mat2(bearing(angle), bearing(angle + 0.5 * PI)) * globe.xz;
	vec2 rock_uv = globe.xy * 0.69 + globe.z * vec2(0.34, -0.42) + mantle.z * 7.5;
	vec3 stone = textureLod(noise_tex, rock_uv, 1.5).rgb;
	vec3 pocks = textureLod(noise_tex, rock_uv * 1.84 + 0.12 * stone.rg, 1.4).rgb;
	vec3 mineral = textureLod(noise_tex, rock_uv * 0.74 + pocks.gb * 0.12, 1.6).rgb;
	float lava = smoothstep(0.12, 0.71, phase + q.x * 0.15);
	float fault = smoothstep(0.27, 0.77, stone.g + pocks.g * 0.45 + (mineral.r - 0.5) * 0.6);
	float seam = exp(-crust.z * (204.0 - 153.0 * lava) * (0.56 + pocks.g));
	seam *= 1.0 - 0.88 * tear;
	vec2 bump = vec2(pocks.g - 0.36, mineral.g - 0.35) * 0.81;
	vec3 n = normalize(normal + vec3(bump, 0.0));
	// Once separate, the normals of the rolling slabs come directly
	// from their projected front and side triangles.
	vec3 face = cross(dFdx(point), dFdy(point));
	face /= max(length(face), 1e-10);
	vec3 local_sun = normalize(vec3(-point.xy, -0.12));
	float face_light = dot(face, local_sun);
	float light = mix(dot(n, sun), 0.85 * face_light + 0.15 * facing, tear);
	float rim = pow(1.0 - z, 3.3);
	float albedo = (0.14 + 1.12 * pocks.r) * (0.09 + 1.25 * stone.g);
	vec3 basalt = mix(vec3(0.0005, 0.001, 0.003), vec3(0.024, 0.05, 0.093), smoothstep(0.39, 0.8, stone.r + pocks.g * 0.23));
	vec3 tint = fire_color(mantle.z, 0.14 + 0.41 * lava);
	vec3 col = basalt * (0.06 + albedo * 0.89 + 0.9 * rim);
	float crescent = pow(max(light + 0.13, 0.0), 2.2);
	col += albedo * tint * (1.65 * crescent + 0.04 * smoothstep(-0.23, 0.18, light));
	col += vec3(0.08, 0.3, 0.72) * rim * max(-light, 0.0) * (1.0 - tear);
	col += (tint + vec3(0.55, 0.24, 0.09)) * rim * (0.12 + 3.4 * max(0.0, light));
	// The heated hemisphere opens first. Some fissures remain cold,
	// others vent the molten interior before the plates break free.
	float crack = (0.002 + 1.63 * fault * fault) * (0.13 + 2.37 * lava);
	float vein = smoothstep(0.71, 0.91, pocks.g + 0.24 * mineral.b);
	float rupture = exp(-abs(phase + q.x * 0.13 - 0.46) * 14.0);
	float heat = seam * crack + lava * (0.04 + 0.82 * vein) * (0.16 + 0.84 * spin);
	heat += rupture * (0.14 + 1.35 * fault * fault) * (0.22 + 0.78 * pocks.r);
	col += tint * (heat + 0.041 * lava);
	col += vec3(1.0, 0.76, 0.35) * smoothstep(0.96, 3.2, heat) * 2.1;
	float interior = (1.0 - crust.w) * smoothstep(0.0, 0.25, tear);
	col = mix(col, tint * (0.018 + 1.82 * stone.b * stone.b) * (0.18 + max(0.0, face_light)), interior);
	vec2 uv = FRAGCOORD.xy / u_size;
	float radius = length(point.xy);
	float behind = (1.0 - smoothstep(0.47, 0.8, phase)) * step(mantle.z, 0.0);
	vec4 bh = texture(bh_tex, uv);
	float opacity = fall.w * at_horizon(radius) * (1.0 - behind * bh.a) * lane_visibility(bh.rgb, radius);
	opacity *= 1.0 - smoothstep(1.04, 1.15, phase);
	COLOR = vec4(col * opacity, opacity);
}
