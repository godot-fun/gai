shader_type spatial;
render_mode unshaded;

uniform int finish;
uniform bool hub = false;
uniform vec2 light_shift;
uniform float ratchet;
uniform vec3 joint_axis;
uniform vec4 joint;
varying vec3 local_position;
varying vec3 face_normal;
varying vec3 tangent_x;
varying vec3 tangent_y;
varying vec2 face_grid;

float noise_at(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

#include "res://agent/views/visuals/black_rubiks_cube/Obsidian.gdshaderinc"

void vertex() {
	local_position = VERTEX;
	tangent_x = normalize(MODELVIEW_MATRIX[0].xyz);
	tangent_y = normalize(MODELVIEW_MATRIX[1].xyz);
	// Project the plate origin onto its own tangent axes. Saturating at one tile
	// holds the engraving still as the layers lift and the lattice opens.
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 offset = vec2(dot(origin, MODEL_MATRIX[0].xyz), dot(origin, MODEL_MATRIX[1].xyz));
	offset /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	face_grid = sign(offset) * smoothstep(vec2(0.25), vec2(0.75), abs(offset));
	vec2 tile = face_grid + vec2(2.13, 1.77) * float(finish);
	slab_offset = vec2(noise_at(tile + 0.74), noise_at(tile - 1.39));
	float angle = 0.53 + (slab_offset.x - 0.5) * 1.21;
	slab_direction = vec2(cos(angle), sin(angle));
	face_normal = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0));
}

float line(float d, float width, float aa) {
	return smoothstep(-aa, aa, d + width) - smoothstep(-aa, aa, d - width);
}

// The same virtual studio surrounds every piece. Parallax against finite-distance
// cards lets a reflection continue across a row of tiles as a layer turns.
vec3 studio(vec3 ray, vec3 position, float blur) {
	vec3 d = normalize(ray + position * 0.195 + vec3(light_shift, 0.0));
	float penumbra = 0.006 + blur * (0.02 + 0.045 * blur);
	float east = smoothstep(-0.51, 0.73, d.x);
	float north = smoothstep(0.15, 0.74, d.y);
	float window = d.y + 0.46 * d.x + 0.19;
	float horizon = smoothstep(-penumbra, penumbra, window);
	float key = horizon * (1.0 - smoothstep(0.0, 0.38, window));
	float streak = 1.0 - smoothstep(0.004, 0.016 + penumbra, abs(window - 0.052));
	float flag = d.x - 0.46 * d.z + d.y * 0.37 - 0.59;
	float roof = smoothstep(-penumbra, penumbra, flag) * (1.0 - smoothstep(0.01, 0.52, flag));
	float rim = d.z + 0.22 * d.y + 0.36;
	float strip = 1.0 - smoothstep(0.022, 0.058 + penumbra, abs(rim));
	float sunset = d.y - 0.42 * d.x + 0.16;
	float warm = 1.0 - smoothstep(0.012, 0.18 + penumbra, abs(sunset));
	float edge = 1.0 - smoothstep(0.006, 0.017 + penumbra, abs(sunset - 0.04));
	float rail = 1.0 - smoothstep(0.013, 0.094 + penumbra, abs(d.z - 0.42 * d.y - 0.32));
	vec3 sky = vec3(0.64, 0.812, 1.);
	vec3 ice = vec3(0.927, 0.97, 1.);
	vec3 c = sky * (0.033 + 0.066 * smoothstep(-0.6, 0.95, d.y));
	c += sky * (key * (0.458 - blur * 0.21) + roof * north * 0.41);
	c += ice * (0.67 * streak + 0.39 * strip * (0.63 + 0.75 * north) + 0.24 * rail) * (1.0 - 0.68 * blur);
	// Long softbox with a black flag along its edge. A much narrower white
	// return remains visible at grazing angles, above the buried stone.
	float bank = d.z - 0.56 * d.x + 0.37 * d.y + 0.021;
	float blade = line(bank, 0.021, 0.01 + penumbra);
	float return_light = line(bank - 0.059, 0.004, 0.006 + penumbra * 0.3);
	c += ice * (blade * 0.48 + return_light * 0.26) * (1.0 - 0.84 * blur) * smoothstep(-0.72, 0.26, d.y);
	c += vec3(0.538, 0.292, 0.126) * (0.75 * warm + 0.79 * edge) * (1.0 - east) * (1.0 - blur * 0.51);
	// A tall, gridded strip and the dark edge of its reflector. One
	// highlight walks across the complete face, including the screw heads.
	float column = d.z + 0.224 * d.x - 0.31 * d.y - 0.445;
	float cone = smoothstep(-0.49, 0.63, d.x - 0.27 * d.y);
	float blade_edge = line(column, 0.013, penumbra * 0.66 + 0.004);
	float trough = line(column + 0.083, 0.067, penumbra + 0.02);
	c *= 1.0 - 0.56 * trough * cone;
	c += ice * (0.78 * blade_edge + 0.18 * line(column - 0.048, 0.003, 0.006 + penumbra)) * cone;
	// A finite silk diffuser at camera left. Its folded silver edge
	// produces a fine white line beside a much wider, graduated return.
	float soft = d.x + 0.41 * d.y - 0.34 * d.z + 0.24;
	float top = d.y - 0.36 * d.x;
	float wall = smoothstep(-0.45, -0.24, top) * (1.0 - smoothstep(0.51, 0.93, top));
	float cut = smoothstep(-penumbra, penumbra, soft);
	float glow = cut * (1.0 - smoothstep(0.0, 0.32, soft));
	float foil = line(soft - 0.016, 0.006, 0.004 + penumbra);
	float skirt = line(soft + 0.043, 0.039, 0.014 + penumbra);
	c *= 1.0 - 0.56 * skirt * wall;
	c += wall * (sky * 0.33 * glow + ice * 0.68 * foil * (1.0 - 0.67 * blur));
	return c / (1.0 + max(c.b - 0.69, 0.0) * 0.63);
}

// The polished objective is behind the physical diaphragm. The dimmer
// return from the rear element moves in the opposite direction to the key.
vec3 objective(vec2 p, vec2 parallax, float aa) {
	vec2 front = p + parallax * 0.062;
	vec2 rear = p - parallax * 0.021;
	float r = length(p);
	float falloff = 1.0 - smoothstep(0.02, 0.111, r);
	float reflection = 1.0 - smoothstep(0.007, 0.013, abs(length(front + vec2(0.023, -0.008)) - 0.061));
	float arc = smoothstep(-0.036, 0.056, front.y - front.x * 0.42);
	vec3 glass = vec3(0.013, 0.023, 0.04) + vec3(0.036, 0.067, 0.101) * falloff;
	glass += vec3(0.158, 0.25, 0.36) * reflection * arc;
	glass += vec3(0.55, 0.36, 0.18) * line(length(rear) - 0.027, 0.001, aa) * 0.49;
	vec2 spot = front + vec2(0.018, -0.025);
	spot.x += spot.y * 0.48;
	spot.y *= 1.88;
	glass += vec3(0.624, 0.721, 0.787) * exp(-dot(spot, spot) * 8400.0);
	glass += vec3(0.56, 0.4, 0.27) * line(length(rear) - 0.074, 0.0016, aa) * 0.29;
	glass += vec3(0.218, 0.361, 0.47) * exp(-abs(length(rear + vec2(-0.019, 0.022)) - 0.055) * 217.) * 0.4;
	return glass;
}

// The screw, drive socket and countersink use the same studio as the
// polished stone. UV is local to the lathe here, independent of the tile.
vec3 fastener(vec3 stock, vec2 p, vec3 n, vec3 eye, vec3 world, float aa) {
	float r = length(p);
	vec3 h = normalize(eye + vec3(-0.52, 0.71, 0.4));
	vec2 half_plane = vec2(dot(h, tangent_x), dot(h, tangent_y));
	float fan = pow(max(0.0, 1.0 - abs(dot(p / max(0.0001, r), half_plane))), 5.0);
	vec3 reflected = studio(reflect(-eye, n), world, 0.14);
	float lathe = (1.0 - smoothstep(0.0004, 0.002, aa)) * sin(r * 3354.0);
	float heel = smoothstep(0.014, 0.022, r);
	float light = 0.33 + 0.39 * fan + lathe * 0.049;
	float direct = pow(max(0.0, dot(n, h)), 19.0);
	vec3 metal = stock * (light + reflected * 0.74 + 0.45 * direct);
	metal *= 0.50 + 0.50 * heel;
	metal *= 1.0 - 0.52 * line(r - 0.038, 0.0016, aa);
	return metal;
}

// Each plate contains one sector of the same recessed chapter ring.
// The index plate stays fixed and an indexed ratchet passes underneath it.
// A quarter turn preserves the registration of both periodic patterns.
vec3 graduation(vec3 stone, vec2 pos, vec2 through, vec3 reflection, float aa) {
	float surface = length(pos) - 1.231;
	if (abs(surface + 0.047) > 0.118) {
		return stone;
	}
	float detail = 1.0 - smoothstep(0.005, 0.019, aa);
	vec2 bed = pos + through * 0.021;
	float radius = length(bed);
	float arc = radius - 1.231;
	float phase = atan(bed.y, bed.x) * (120.0 / TAU);
	float brass = 0.49 + 0.36 * sin((TAU / 40.0) * phase + 2.3 * reflection.b);
	vec3 silver = vec3(0.53, 0.618, 0.714);
	vec3 bronze = vec3(0.83, 0.51, 0.225);
	float seat = smoothstep(-0.142, -0.113, surface) * (1.0 - smoothstep(-0.008, 0.013, surface));
	float opening = smoothstep(-0.136 - aa, -0.136 + aa, surface) * (1.0 - smoothstep(0.006 - aa, 0.006 + aa, surface));
	float cut = smoothstep(-0.149 - aa, -0.149 + aa, surface) * (1.0 - smoothstep(0.018 - aa, 0.018 + aa, surface));
	vec3 lap = vec3(0.044, 0.051, 0.064);
	lap += (silver * (0.21 + reflection * 0.83) + vec3(0.09, 0.067, 0.045)) * line(surface - 0.016, 0.0021, aa);
	lap += (bronze * (0.21 + 0.32 * brass) + reflection * 0.43) * line(surface + 0.145, 0.002, aa) * detail;
	// A second refraction depth separates the moving teeth from the
	// static divider lip. Every fifth pitch carries a locating pin.
	vec2 wheel = bed + through * 0.015;
	float station = atan(wheel.y, wheel.x) * (120.0 / TAU) - ratchet;
	float tx = (station - round(station)) * 0.059;
	float ty = length(wheel) - 1.119;
	float height = ty + max(0.0, abs(tx) - 0.011) * 2.7;
	float mask = (1.0 - smoothstep(0.009 - aa, 0.009 + aa, height));
	float spec = 0.23 + 0.55 * brass + reflection.b;
	vec3 shelf = vec3(0.041, 0.053, 0.08);
	vec3 click = bronze * (spec + 0.41 * line(height - 0.006, 0.0035, aa));
	click += silver * 0.36 * line(tx + 0.011, 0.0017, aa);
	click *= 0.64 + 0.36 * smoothstep(-0.012, 0.009, ty);
	float contact = line(arc + 0.115, 0.021, aa);
	shelf += mix(vec3(0.13, 0.093, 0.058), click * mask, detail) * contact * 0.68;
	float stud = length(vec2((station - round(station * 0.2) * 5.0) * 0.059, ty + 0.006));
	shelf = mix(shelf, silver * spec, line(stud - 0.006, 0.0025, aa) * detail * contact);
	shelf *= 1.0 - 0.59 * line(arc + 0.092, 0.0055, aa);
	shelf += silver * (0.18 + 0.29 * spec) * line(arc + 0.087, 0.0022, aa);
	// Cut, darkened recess, warm inlay, and the polished upper-left facet.
	float k = round(phase);
	float medium = 1.0 - step(0.5, mod(k, 5.0));
	float major = 1.0 - step(0.5, mod(k, 10.0));
	float mark_length = 0.026 + 0.014 * medium + 0.021 * major;
	float width = 0.0044 + 0.0024 * medium + 0.0057 * major;
	float x = (phase - k) * (TAU * 1.20 / 120.0);
	float y = arc + 0.011 + mark_length * 0.5;
	vec2 d = abs(vec2(x, y)) - vec2(width, 0.5 * mark_length);
	float notch = max(max(d.x, d.y), d.x + d.y + (0.0014 + 0.0034 * major));
	float visible = max(major, detail);
	vec3 inlay = mix(silver * (0.73 + 0.19 * medium), bronze * 1.38, major);
	inlay *= 0.62 + 0.36 * brass + 0.68 * reflection;
	inlay += (vec3(0.42, 0.397, 0.31) * line(x + width * 0.66, 0.002, aa)
		+ vec3(0.54) * line(d.y + 0.0016, 0.0025, aa)) * detail * (0.45 + 0.55 * medium);
	inlay *= 1.0 - 0.56 * line(x - width, 0.0021, aa) * detail;
	shelf *= 1.0 - 0.74 * line(notch - 0.002, 0.0043, aa) * visible;
	shelf = mix(shelf, inlay, visible * (1.0 - smoothstep(-aa, aa, notch)));
	// The top reflection passes uninterrupted over the glazed channel.
	shelf = shelf * (0.47 + 0.53 * seat) + reflection * 0.48;
	return mix(stone, mix(lap, shelf, opening), cut);
}

#include "res://agent/views/visuals/black_rubiks_cube/NearField.gdshaderinc"

void fragment() {
	vec2 p = local_position.xy;
	float aa = clamp(length(fwidth(p)) * 0.48, 0.0005, 0.025);
	vec3 n = normalize(face_normal);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float rough = float(finish) / 6.0;
	vec2 q = abs(p) - 0.344;
	float edge = 0.092 - length(max(q, vec2(0.0))) - min(max(q.x, q.y), 0.0);
	// Roll the polish towards the shoulder before the hard facets start.
	vec2 roll = normalize(max(q, vec2(0.000001))) * sign(p);
	vec2 curve = 0.057 * p + 0.048 * roll * (1.0 - smoothstep(0.034, 0.082, edge));
	vec3 bent = normalize(NORMAL + tangent_x * curve.x + tangent_y * curve.y);
	float bevel = 1.0 - smoothstep(0.025, 0.05, edge);
	vec3 reflected_ray = reflect(-VIEW, bent);
	// Integrate a wider source where a single pixel spans a large arc
	// of the roll. Keep the polished central field perfectly sharp.
	float cone = length(fwidth(reflected_ray));
	float variance = smoothstep(0.011, 0.34, cone);
	float diffusion = mix(rough * (1.0 - bevel), 0.91, variance);
	vec3 reflection = studio(reflected_ray, world, diffusion);
	// The cut edge is a second reflector seen through the polish. Its
	// displaced lip only comes into view through the thickness of glass.
	vec3 ray = refract(-VIEW, bent, 1.0 / 1.51);
	vec2 through = vec2(dot(ray, tangent_x), dot(ray, tangent_y)) / max(0.6, -dot(ray, n));
	if (edge < 0.115 && edge > 0.021) {
		float travel = dot(through, roll);
		float heel = edge - travel * 0.026;
		float path = line(heel - 0.045, 0.014, aa + 0.01) * smoothstep(0.023, 0.043, edge);
		vec3 radial = tangent_x * roll.x + tangent_y * roll.y;
		vec3 inward = normalize(n - radial * 0.57);
		vec3 return_ray = reflect(-VIEW, inward);
		vec3 window = studio(return_ray, world - n * 0.026, 0.27 + 0.32 * diffusion);
		vec3 absorption = mix(vec3(0.51, 0.73, 0.99), vec3(1.0, 0.54, 0.21), smoothstep(-0.42, 0.56, travel));
		reflection += path * window * absorption * (0.38 + 0.41 * abs(travel));
	}
	reflection = slab_reflection(reflection, world, reflected_ray, n, rough, aa);
	vec3 color = polished(p, VIEW, n, bent, reflection, through, rough, edge, aa);
	float rim = pow(max(0.0, dot(bent, normalize(vec3(-0.55, 0.76, 0.41)))), 4.0);
	vec3 cut = vec3(0.078, 0.09, 0.117) + 1.03 * reflection + vec3(0.253, 0.31, 0.38) * rim;
	cut = mix(cut, vec3(0.24, 0.28, 0.33) + 0.36 * reflection, variance * 0.36);
	color = mix(color, cut, bevel * 0.71);
	color *= 1.0 - 0.88 * line(edge - 0.020, 0.005, aa);
	color += vec3(0.87, 0.9, 0.96) * (0.085 + 0.184 * rim) * line(edge - 0.008, 0.004, aa);
	color += vec3(0.51, 0.33, 0.16) * (0.26 + rim) * line(edge - 0.028, 0.003, aa);
	vec3 seat = (vec3(0.096, 0.113, 0.137) + 0.38 * reflection) * (0.61 + 0.47 * rim);
	seat += (vec3(0.34, 0.37, 0.41) * (0.49 + rim) + reflection * 0.70) * line(edge + 0.013, 0.0022, aa);
	seat *= 1.0 - 0.64 * line(edge + 0.004, 0.0025, aa);
	color = mix(seat, color, smoothstep(-aa, aa, edge));
	float socket = length(abs(p) - vec2(0.329));
	if (p.x * p.y > 0.0) {
		color *= 0.34 + 0.66 * smoothstep(0.043, 0.052 + aa, socket);
		color += vec3(0.26, 0.18, 0.076) * line(socket - 0.050, 0.0011, aa) * (0.38 + rim);
	}
	if (COLOR.r < 0.96) {
		color = fastener(COLOR.rgb, UV, normalize(NORMAL), VIEW, world, aa);
	} else if (hub) {
		float radius = length(p);
		color *= 0.32 + 0.68 * smoothstep(0.328, 0.362, radius);
		vec2 offset = vec2(dot(VIEW, tangent_x), dot(VIEW, tangent_y));
		float cast = length(p + offset * 0.022);
		color *= 0.64 + 0.36 * smoothstep(0.326, 0.379, cast);
		color += vec3(0.141, 0.085, 0.041) * exp(-77.0 * abs(cast - 0.342));
		if (radius < 0.141) {
			color = objective(p, offset, aa);
		}
	} else {
		color = mix(color, graduation(color, p + face_grid, through, reflection, aa), smoothstep(0.026, 0.043, edge));
	}
	if (COLOR.r > 0.96) {
		color = lock_contact(color, p, reflected_ray, n, aa, rough);
	}
	// Narrow amber reflection from the surrounding bronze bearing race.
	if (joint.x > 0.001) {
		float z = dot(world, joint_axis) - joint.y;
		float side = z > 0.0 ? joint.z : joint.w;
		float height = abs(z) - (1.0 + joint.x) * 0.5;
		float dz = max(0.0, abs(height) - joint.x * 0.5);
		vec3 bearing = to_shaft * (world - shaft_origin);
		float radial = length(bearing.xz);
		float near_ring = exp(-2.75 * abs(radial - 1.36));
		float hot = side * smoothstep(0.012, 0.19, joint.x) * near_ring;
		float facing = max(0.0, dot(bent, -sign(z * height) * joint_axis));
		color *= 1.0 - side * 0.27 * exp(-8.0 * dz) * (1.0 - near_ring);
		color += vec3(0.77, 0.43, 0.165) * hot * exp(-7.4 * dz) * (0.28 + 0.38 * facing + bevel * 0.22);
		// Small moving returns on the lip are indexed to the actual balls.
		// The cage turns at the mean angular speed of its two races.
		if (dz < 0.28 && hot > 0.001 && radial > 0.1) {
			float cage = 0.5 * (slab_angles.y + (z > 0.0 ? slab_angles.z : slab_angles.x));
			float theta = atan(bearing.x, bearing.z) - cage;
			float band = theta * ball_count;
			float glint = 0.5 + 0.5 * cos(band);
			float rolloff = smoothstep(0.001, 0.071, joint.x) * (1.0 - smoothstep(0.091, 0.275, dz));
			float soft = 1.0 - smoothstep(0.006, 0.024, aa);
			float flux = hot * rolloff * soft * exp(-13.0 * dz);
			vec3 steel = vec3(0.61, 0.78, 1.0) * glint * glint * glint;
			vec3 gold = vec3(1.0, 0.53, 0.19) * (0.5 - 0.5 * cos(band + 0.81));
			color += (0.28 * steel + 0.16 * gold) * flux * (0.24 + 1.43 * facing + 0.47 * bevel);
		}
	}
	ALBEDO = color;
}
